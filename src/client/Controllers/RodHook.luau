--[[
	RodHook (client)
	Lobby horseplay (Configs/RodHook, Services/RodHook):
	* Aim: while holding the rod (hotbar slot 1, tool tagged "RodTool") in the lobby, a click / tap
	  on the world picks the other player nearest the pointer on screen (within AimPixels and
	  Range) and asks the server to hook them.
	* Whip: every client poses the hooker's arm through a quick rod whip (wind up, snap, settle);
	  the hooker's own client starts it on the click, so it plays even on a miss.
	* Fishing line: every held rod shows the cast's white line with a bobber dangling from the tip.
	  At the snap the bobber flies out on the line to the hooked player, rides on them for
	  LineTime, then reels back. The server sends the fall once it has arrived.
	* Sound: the cast's rod whoosh (SoundService.Cast) plays on every whip.
	* Fall: on the hooked player's own client (it owns their physics) the humanoid goes into the
	  Physics state, gets yanked toward the hooker and tips over, then gets up after FallTime.
]]

local Local = {}
local Shared = {}

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RodHook"))
local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local CastGate = require(Scripts:WaitForChild("CastGate"))
local MainGuiLayout = require(Scripts:WaitForChild("MainGuiLayout"))

local ROD_TOOL_TAG = "RodTool"
local HELD_ROD = "HeldRod" -- Services/BackRod's rod in the hand
local WHOOSH_SOUND = "Cast" -- SoundService template FishingCast plays for the cast whip
local WHOOSH_VOLUME = 0.8
local WHOOSH_PITCH = 1.15 -- a little higher: a short flick, not a full cast
local WHOOSH_DELAY = 0.06 -- seconds into the whip, so the whoosh peaks at the snap
local LINE_COLOR = Color3.fromRGB(240, 240, 240)
local LINE_WIDTH = 0.07 -- a touch thicker than the cast line (0.06) so it reads from a distance

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RodHook") :: RemoteEvent
local fallToken = 0
local lastClick = 0
local whips = {} :: { [Model]: { start: number, joints: { any } } }
local whipConnection: RBXScriptConnection? = nil

------------------------------------------------------------------------
-- Aim
------------------------------------------------------------------------
function Local.Root(character: Model?): BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

function Local.Alive(character: Model?): boolean
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

function Local.HoldingRod(character: Model): boolean
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:HasTag(ROD_TOOL_TAG) then
			return true
		end
	end
	return false
end

function Local.CanHook(): boolean
	local character = player.Character
	local root = Local.Root(character)
	if not character or not root or not Local.Alive(character) then
		return false
	end
	if character:GetAttribute(Config.HOOKED_ATTR) == true or not Local.HoldingRod(character) then
		return false
	end
	if CastGate.IsCasting() or MainGuiLayout.IsTraining() then
		return false
	end
	return Config.InLobby(root.Position)
end

function Local.PickTarget(screen: Vector2): Player?
	local camera = workspace.CurrentCamera
	local root = Local.Root(player.Character)
	if not camera or not root then
		return nil
	end
	local best, bestDistance = nil, Config.AimPixels
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local otherRoot = Local.Root(character)
		if
			other ~= player
			and character
			and otherRoot
			and Local.Alive(character)
			and other:GetAttribute("Casting") ~= true
			and other:GetAttribute("PreventPlayerHooks") ~= true
			and not Config.Immune(character)
			and Config.InLobby(otherRoot.Position)
			and (otherRoot.Position - root.Position).Magnitude <= Config.Range
		then
			-- Nearest of the root and head on screen.
			local head = character:FindFirstChild("Head")
			for _, part in { otherRoot, head } do
				if part and part:IsA("BasePart") then
					local point, visible = camera:WorldToViewportPoint(part.Position)
					if visible then
						local distance = (Vector2.new(point.X, point.Y) - screen).Magnitude
						if distance < bestDistance then
							best, bestDistance = other, distance
						end
					end
				end
			end
		end
	end
	return best
end

function Local.OnInput(input: InputObject, processed: boolean)
	if processed then
		return
	end
	local kind = input.UserInputType
	if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
		return
	end
	if not Local.CanHook() then
		return
	end
	-- Viewport coordinates (WorldToViewportPoint) include the top bar inset; input positions don't.
	local inset = GuiService:GetGuiInset()
	local screen = Vector2.new(input.Position.X, input.Position.Y) + inset
	local now = os.clock()
	if now - lastClick < Config.Cooldown then
		return
	end
	lastClick = now
	-- Whip straight away (a miss still whips); the server's "Line" reply won't restart it.
	Local.Whip(player.Character :: Model)
	local target = Local.PickTarget(screen)
	if target then
		remote:FireServer(target)
	end
end

------------------------------------------------------------------------
-- Whip: wind the rod up over the shoulder, snap it forward with a wrist flick, settle back to
-- the tool-hold pose. Played on every client for the hooker's character, written to the arm's
-- joint Transforms after the Animator each frame (same method as FishingCast's poses).
------------------------------------------------------------------------
-- { t, RightShoulder, RightElbow, RightWrist, Waist } pitches in degrees (+ = forward; waist + = lean back)
local WHIP_KEYS = {
	{ 0, 90, 10, 0, 0 },
	{ 0.13, 168, 45, -35, 10 }, -- wound up: rod back over the shoulder
	{ Config.WhipSnap, 50, 0, 55, -16 }, -- snap: arm down-forward, wrist flicks the tip out
	{ 0.29, 96, 8, 0, -4 }, -- recoil
	{ 0.38, 84, 12, 14, -2 },
	{ 0.55, 90, 10, 0, 0 },
}
local WHIP_JOINTS = {
	{ name = "RightShoulder", part = "RightUpperArm" },
	{ name = "RightElbow", part = "RightLowerArm" },
	{ name = "RightWrist", part = "RightHand" },
	{ name = "Waist", part = "UpperTorso" },
}
local WHIP_BLEND = 0.05 -- seconds to blend in / out of the player's own animation

function Local.Smooth(x: number): number
	return x * x * (3 - 2 * x)
end

function Local.WhipSample(t: number): { number }
	for i = 1, #WHIP_KEYS - 1 do
		local a, b = WHIP_KEYS[i], WHIP_KEYS[i + 1]
		if t < b[1] then
			local s = Local.Smooth(math.clamp((t - a[1]) / (b[1] - a[1]), 0, 1))
			local out = {}
			for c = 2, #a do
				out[c - 1] = a[c] + (b[c] - a[c]) * s
			end
			return out
		end
	end
	local last = WHIP_KEYS[#WHIP_KEYS]
	return { last[2], last[3], last[4], last[5] }
end

function Local.JointRotation(joint: Instance): CFrame?
	if joint:IsA("Motor6D") then
		return joint.C0.Rotation
	elseif joint:IsA("AnimationConstraint") and joint.Attachment0 then
		return joint.Attachment0.CFrame.Rotation
	end
	return nil
end

function Local.Whip(character: Model?)
	if not character then
		return
	end
	local joints = {}
	for i, info in WHIP_JOINTS do
		local part = character:FindFirstChild(info.part)
		local joint = part and part:FindFirstChild(info.name)
		local rotation = joint and Local.JointRotation(joint)
		if joint and rotation then
			joints[i] = { joint = joint, rotation = rotation }
		end
	end
	if not joints[1] then
		return -- R6 or no arm: no whip
	end
	whips[character] = { start = os.clock(), joints = joints }
	task.delay(WHOOSH_DELAY, Local.PlayWhoosh, character)
	if not whipConnection then
		whipConnection = RunService.Stepped:Connect(Local.StepWhips)
	end
end

function Local.StepWhips()
	local now = os.clock()
	local finish = WHIP_KEYS[#WHIP_KEYS][1]
	for character, whip in whips do
		local t = now - whip.start
		if t >= finish or not character.Parent then
			whips[character] = nil
			continue
		end
		local w = math.min(t / WHIP_BLEND, (finish - t) / WHIP_BLEND, 1)
		local angles = Local.WhipSample(t)
		for i, entry in whip.joints do
			if entry.joint.Parent then
				local m = CFrame.Angles(math.rad(angles[i]), 0, 0)
				local target = entry.rotation:Inverse() * m * entry.rotation
				entry.joint.Transform = entry.joint.Transform:Lerp(target, w)
			end
		end
	end
	if next(whips) == nil and whipConnection then
		whipConnection:Disconnect()
		whipConnection = nil
	end
end

------------------------------------------------------------------------
-- Fishing line: every held rod (Services/BackRod's "HeldRod", on any character) gets the cast's
-- white line with a bobber dangling and swinging under the tip. Client-side on every client.
-- On a hook the bobber flies out on the line to the target, rides on them while they fall, then
-- reels back in.
------------------------------------------------------------------------
local DANGLE_LENGTH = 1.2 -- line below the tip at rest (FishingCast LINE_LENGTH)
local ROPE_GRAVITY = Vector3.new(0, -60, 0)
-- Swing damping per second. Only the swing (motion relative to the rod tip) is damped, so the
-- bobber hangs straight down while the player runs at a steady speed and swings a little when
-- they start, stop or turn.
local SWING_DAMPING = 5
local MAX_SWING = math.rad(40) -- furthest the line may lean from hanging straight down
local ROD_LOAD_TIMEOUT = 5 -- seconds to wait for a replicated rod's parts
local HOOK_ARC = 2 -- studs the bobber arcs up on its way out
local REEL_TIME = 0.25 -- seconds to reel the bobber back to the tip

local bobberTemplate = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Models"):WaitForChild("Bobber") :: Model

type Line = {
	rod: Model,
	tip: Attachment,
	bobber: Model,
	pos: Vector3, -- end of the line (the bobber's LineAttachment)
	vel: Vector3,
	tipPrev: Vector3,
	attach: Vector3, -- LineAttachment offset in the bobber body
	mode: string, -- "swing" | "fly" | "on" | "reel"
	target: BasePart?,
	modeStart: number,
	from: Vector3,
}
local lines = {} :: { [Model]: Line } -- character -> its dangling line
-- Bound as late as possible before the frame draws: a RenderStepped connection still sees the
-- character where it was before it turned this frame, so on quick turns (the rod tip sweeps
-- ~100 studs/s) the line stretched several studs past its length.
local LINE_STEP = "RodHookLines"
local lineBound = false

-- A rod replicating in from the server can arrive before its parts do; wait for the tip.
function Local.RodTip(rod: Instance): Attachment?
	if not rod:IsA("Model") then
		return nil
	end
	local deadline = os.clock() + ROD_LOAD_TIMEOUT
	while os.clock() < deadline and rod.Parent do
		local grip = rod.PrimaryPart
		local tip = grip and grip:FindFirstChild("LineAttachment")
		if tip and tip:IsA("Attachment") then
			return tip
		end
		task.wait(0.1)
	end
	return nil
end

function Local.AddLine(character: Model, rod: Instance)
	Local.RemoveLine(character)
	local tip = Local.RodTip(rod)
	if not tip or rod.Parent ~= character or lines[character] then
		return
	end
	local bobber = bobberTemplate:Clone()
	bobber.Name = "HeldRodBobber"
	for _, part in bobber:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	local body = bobber.PrimaryPart :: BasePart
	local bobberEnd = body:FindFirstChild("LineAttachment") :: Attachment
	local line = Instance.new("Beam")
	line.Name = "FishingLine"
	line.Attachment0 = tip
	line.Attachment1 = bobberEnd
	line.Color = ColorSequence.new(LINE_COLOR)
	line.Transparency = NumberSequence.new(0.1)
	line.Width0 = LINE_WIDTH
	line.Width1 = LINE_WIDTH
	line.FaceCamera = true
	line.Segments = 1
	line.Parent = bobber

	local start = tip.WorldPosition - Vector3.yAxis * DANGLE_LENGTH
	local attach = bobber:GetPivot():PointToObjectSpace(bobberEnd.WorldPosition)
	bobber:PivotTo(CFrame.new(start - attach))
	bobber.Parent = workspace
	lines[character] = {
		rod = rod :: Model,
		tip = tip,
		bobber = bobber,
		pos = start,
		vel = Vector3.zero,
		tipPrev = tip.WorldPosition,
		attach = attach,
		mode = "swing",
		target = nil,
		modeStart = os.clock(),
		from = start,
	}
	if not lineBound then
		lineBound = true
		RunService:BindToRenderStep(LINE_STEP, Enum.RenderPriority.Last.Value, Local.StepLines)
	end
end

function Local.RemoveLine(character: Model)
	local entry = lines[character]
	if entry then
		entry.bobber:Destroy()
		lines[character] = nil
	end
end

function Local.StepLines(dt: number)
	local now = os.clock()
	for character, entry in lines do
		if not entry.rod.Parent or not entry.tip.Parent or not character.Parent then
			Local.RemoveLine(character)
			continue
		end
		-- Hidden with the rod (Controllers/BackRod hides it while the cast rod is out, marking
		-- each hidden part with a BackRodTransparency attribute).
		local hidden = (entry.rod.PrimaryPart :: BasePart):GetAttribute("BackRodTransparency") ~= nil
		local tip = entry.tip.WorldPosition
		local t = now - entry.modeStart
		local target = entry.target
		if entry.mode == "fly" and target and target.Parent then
			local s = math.clamp(t / Config.LineTravel, 0, 1)
			entry.pos = entry.from:Lerp(target.Position, s) + Vector3.yAxis * (HOOK_ARC * 4 * s * (1 - s))
			if s >= 1 then
				entry.mode, entry.modeStart = "on", now
			end
		elseif entry.mode == "on" and target and target.Parent then
			entry.pos = target.Position
			if t >= Config.LineTime then
				entry.mode, entry.modeStart, entry.from = "reel", now, entry.pos
			end
		elseif entry.mode ~= "swing" then
			if entry.mode ~= "reel" then -- target vanished mid-hook
				entry.mode, entry.modeStart, entry.from, t = "reel", now, entry.pos, 0
			end
			local s = math.clamp(t / REEL_TIME, 0, 1)
			local rest = tip - Vector3.yAxis * DANGLE_LENGTH
			entry.pos = entry.from:Lerp(rest, s * s * (3 - 2 * s)) + Vector3.yAxis * (1.5 * 4 * s * (1 - s))
			if s >= 1 then
				entry.mode, entry.target = "swing", nil
			end
		end
		if entry.mode == "swing" then
			Local.Swing(entry, tip, dt)
		else
			entry.vel = Vector3.zero
		end
		entry.tipPrev = tip
		Local.PlaceBobber(entry, tip)
		for _, part in entry.bobber:GetDescendants() do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = if hidden then 1 else 0
			elseif part:IsA("Beam") then
				part.Enabled = not hidden
			end
		end
	end
	if next(lines) == nil and lineBound then
		lineBound = false
		RunService:UnbindFromRenderStep(LINE_STEP)
	end
end

-- One step of the dangling bobber: a pendulum under the moving rod tip.
function Local.Swing(entry: Line, tip: Vector3, dt: number)
	local step = math.clamp(dt, 1 / 240, 1 / 20)
	local tipVel = (tip - entry.tipPrev) / step
	if tipVel.Magnitude > 200 then -- teleported: drop it straight under the tip
		entry.pos, entry.vel = tip - Vector3.yAxis * DANGLE_LENGTH, Vector3.zero
		return
	end
	-- Damp the swing only (velocity relative to the tip), the same at any frame rate.
	local relative = (entry.vel - tipVel) * math.exp(-SWING_DAMPING * step)
	local vel = tipVel + relative + ROPE_GRAVITY * step
	local pos = entry.pos + vel * step

	-- Keep it on the line: at the line's length, and no further out than MAX_SWING.
	local offset = pos - tip
	local distance = offset.Magnitude
	local dir = if distance > 1e-3 then offset / distance else -Vector3.yAxis
	if math.acos(math.clamp(-dir.Y, -1, 1)) > MAX_SWING then
		local flat = Vector3.new(dir.X, 0, dir.Z)
		flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.xAxis
		dir = flat * math.sin(MAX_SWING) - Vector3.yAxis * math.cos(MAX_SWING)
	end
	if distance >= DANGLE_LENGTH or distance < 1e-3 then
		pos = tip + dir * DANGLE_LENGTH
		-- Drop the velocity pulling away from the tip (the line is taut).
		local relativeVel = vel - tipVel
		local outward = relativeVel:Dot(dir)
		if outward > 0 then
			vel -= dir * outward
		end
	else
		pos = tip + dir * distance
	end
	entry.pos, entry.vel = pos, vel
end

-- The bobber hangs from its top along the line, its LineAttachment at the line's end.
function Local.PlaceBobber(entry: Line, tip: Vector3)
	local toTip = tip - entry.pos
	local up = if toTip.Magnitude > 1e-3 then toTip.Unit else Vector3.yAxis
	if entry.mode ~= "swing" then
		up = Vector3.yAxis
	end
	local right = up:Cross(Vector3.zAxis)
	if right.Magnitude < 1e-3 then
		right = up:Cross(Vector3.xAxis)
	end
	right = right.Unit
	local rotation = CFrame.fromMatrix(Vector3.zero, right, up)
	entry.bobber:PivotTo(rotation + (entry.pos - rotation:VectorToWorldSpace(entry.attach)))
end

function Local.WatchCharacter(character: Model)
	character.ChildAdded:Connect(function(child)
		if child.Name == HELD_ROD then
			task.spawn(Local.AddLine, character, child)
		end
	end)
	character.ChildRemoved:Connect(function(child)
		if child.Name == HELD_ROD then
			local entry = lines[character]
			if entry and entry.rod == child then
				Local.RemoveLine(character)
			end
		end
	end)
	character.AncestryChanged:Connect(function()
		if not character.Parent then
			Local.RemoveLine(character)
		end
	end)
	local held = character:FindFirstChild(HELD_ROD)
	if held then
		task.spawn(Local.AddLine, character, held)
	end
end

function Local.WatchPlayer(other: Player)
	other.CharacterAdded:Connect(Local.WatchCharacter)
	if other.Character then
		Local.WatchCharacter(other.Character)
	end
end

-- Rod whoosh (the cast's own "Cast" sound), timed to peak as the rod snaps forward.
function Local.PlayWhoosh(character: Model)
	local template = SoundService:FindFirstChild(WHOOSH_SOUND)
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not (template and template:IsA("Sound") and hand) then
		return
	end
	local sound = template:Clone()
	sound.Volume = template.Volume * WHOOSH_VOLUME
	sound.PlaybackSpeed = WHOOSH_PITCH * (0.95 + math.random() * 0.1)
	sound.Parent = hand
	sound:Play()
	Debris:AddItem(sound, 3)
end

-- The hook: at the whip's snap, the dangling bobber flies out on its line to the target.
function Local.HookLine(attacker: Player, target: Player)
	local from, to = attacker.Character, target.Character
	if not from or not to then
		return
	end
	-- Our own click already started the whip; everyone else starts it now.
	local whip = whips[from]
	if not whip then
		Local.Whip(from)
		whip = whips[from]
	end
	local snapAt = (if whip then whip.start else os.clock()) + Config.WhipSnap
	local wait = snapAt - os.clock()
	if wait > 0 then
		task.wait(wait)
	end
	local body = to:FindFirstChild("UpperTorso") or to:FindFirstChild("Torso") or Local.Root(to)
	local entry = lines[from]
	if not from.Parent or not entry or not (body and body:IsA("BasePart")) then
		return
	end
	entry.mode, entry.modeStart, entry.from, entry.target = "fly", os.clock(), entry.pos, body
end

------------------------------------------------------------------------
-- Fall (we're the one hooked)
------------------------------------------------------------------------
function Local.FloorBelow(character: Model, from: Vector3): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.IgnoreWater = true
	local hit = workspace:Raycast(from + Vector3.yAxis * 2, Vector3.yAxis * -12, params)
	return hit and hit.Position
end

function Local.Fall(pull: Vector3)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = Local.Root(character)
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	if typeof(pull) ~= "Vector3" or pull.Magnitude < 0.01 then
		pull = -root.CFrame.LookVector
	end
	pull = Vector3.new(pull.X, 0, pull.Z).Unit

	fallToken += 1
	local token = fallToken
	humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	-- Yanked toward the hooker, tipping face-first toward them.
	root.AssemblyLinearVelocity = pull * Config.PullSpeed + Vector3.yAxis * Config.PopSpeed
	root.AssemblyAngularVelocity = Vector3.yAxis:Cross(pull) * Config.TipSpeed

	task.delay(Config.FallTime, function()
		if token ~= fallToken or player.Character ~= character or humanoid.Health <= 0 then
			return
		end
		-- Stand back up where we lie, facing the same way. (The GettingUp state on its own
		-- launches a lying character several studs into the air.)
		local look = root.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 0.1 then
			flat = Vector3.new(root.CFrame.UpVector.X, 0, root.CFrame.UpVector.Z)
		end
		if flat.Magnitude < 0.1 then
			flat = -pull
		end
		local height = humanoid.HipHeight + root.Size.Y / 2
		local feet = Local.FloorBelow(character, root.Position) or (root.Position - Vector3.yAxis * 1)
		local position = feet + Vector3.yAxis * height
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.CFrame = CFrame.lookAt(position, position + flat.Unit)
		humanoid:ChangeState(Enum.HumanoidStateType.Running)
	end)
end

function Shared.OnStart()
	UserInputService.InputBegan:Connect(Local.OnInput)
	Players.PlayerAdded:Connect(Local.WatchPlayer)
	for _, other in Players:GetPlayers() do
		task.spawn(Local.WatchPlayer, other)
	end
	remote.OnClientEvent:Connect(function(kind: string, a: any, b: any)
		if kind == "Line" then
			if typeof(a) == "Instance" and typeof(b) == "Instance" then
				task.spawn(Local.HookLine, a :: Player, b :: Player)
			end
		elseif kind == "Fall" then
			Local.Fall(a)
		end
	end)
end

return Shared
