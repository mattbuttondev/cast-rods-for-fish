--[[
	TrainingPads (client)
	Step inside your own training zone's dashed floor border and you're put in the middle of its
	pad, facing the pond, and start fishing: cast into the pond, let the bobber sit, cast again,
	on a loop. You're held on the pad (no walking or turning); the backpack is fully hidden
	while training; press jump (or STOP on the levelling HUD, Shared.Stop) to leave, which puts
	you back on the plot's walkway beside the zone.
	After leaving you have to be outside the border before it will take you again. Other
	players' zones are ignored.

	The server confirms each attach by echoing our request number in the character's
	PadSession attribute, and sets PadTarget; every client plays the fishing loop for any
	character with PadTarget, so other players see you fishing too. Uses FishingCast for the
	animation, rod and bobber.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local FishingCast = require(Scripts:WaitForChild("FishingCast"))
local TrainingPadSpots = require(Scripts:WaitForChild("TrainingPadSpots"))
local BackpackGate = require(Scripts:WaitForChild("BackpackGate"))
local MainGuiLayout = require(Scripts:WaitForChild("MainGuiLayout"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))
local TrainingZonesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("TrainingZones"))

local ATTRIBUTE = "PadTarget"
local SESSION_ATTRIBUTE = "PadSession"
local BONUS_UNTIL_ATTRIBUTE = "PadBonusUntil"
local HOLD_MIN, HOLD_MAX = 1.5, 2.5 -- seconds the bobber sits before the next practice cast
local CAST_RETRY_DELAY = 1 -- the viewer may still be loading this character's rig
local CONFIRM_TIMEOUT = 3 -- give up if the server still hasn't put us on the pad by then
local RESEND_EVERY = 0.5 -- keep asking while we wait (the first ask can arrive mid-jump)
local STEP_OFF_MARGIN = 1.5 -- must be this far past the pad's edge before it can take you again
local JUMP_GRACE = 0.35 -- ignore jump for this long after attaching (landing from a hop onto it)
local PIN_DISTANCE = 0.4 -- snap back to the stand if nudged further than this

local player = Players.LocalPlayer

------------------------------------------------------------------------
-- Fishing loop, for any character on a pad (driven by the PadTarget attribute)
------------------------------------------------------------------------
Local.Casters = {} :: { [Model]: any }
Local.Loops = {} :: { [Model]: { alive: boolean } }
Local.BonusHighlights = {} :: { [Model]: Highlight }

function Local.ClearBonusHighlight(character: Model)
	local highlight = Local.BonusHighlights[character]
	Local.BonusHighlights[character] = nil
	if highlight then
		highlight:Destroy()
	end
end

function Local.RefreshBonusHighlight(character: Model)
	Local.ClearBonusHighlight(character)
	local untilTime = character:GetAttribute(BONUS_UNTIL_ATTRIBUTE)
	local remaining = if typeof(untilTime) == "number" then untilTime - workspace:GetServerTimeNow() else 0
	if not Local.Loops[character] or remaining <= 0 then
		return
	end

	local highlight = Instance.new("Highlight")
	highlight.Name = "TrainingBonusHighlight"
	highlight.Adornee = character
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillColor = Color3.fromRGB(140, 40, 225)
	highlight.OutlineColor = Color3.fromRGB(235, 170, 255)
	highlight.FillTransparency = 1
	highlight.OutlineTransparency = 1
	Local.BonusHighlights[character] = highlight
	highlight.Parent = character

	local tween = TweenService:Create(highlight,
		TweenInfo.new(remaining / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true),
		{ FillTransparency = 0.38, OutlineTransparency = 0.1 })
	tween.Completed:Once(function()
		if Local.BonusHighlights[character] == highlight then
			Local.ClearBonusHighlight(character)
		end
	end)
	tween:Play()
end

function Local.CasterFor(character: Model)
	local caster = Local.Casters[character]
	if not caster then
		caster = FishingCast.new(character)
		Local.Casters[character] = caster
	end
	return caster
end

function Local.StopLoop(character: Model)
	Local.ClearBonusHighlight(character)
	local loop = Local.Loops[character]
	if not loop then
		return
	end
	loop.alive = false
	Local.Loops[character] = nil
	local caster = Local.Casters[character]
	if caster then
		-- Off the pad: rod, line and bobber go immediately (no reel-in), pose handed back.
		caster:destroy()
	end
end

function Local.StartLoop(character: Model, target: Vector3)
	Local.StopLoop(character)
	local caster = Local.CasterFor(character)
	local loop = { alive = true }
	Local.Loops[character] = loop
	Local.RefreshBonusHighlight(character)
	task.spawn(function()
		while loop.alive and character.Parent do
			local landed: boolean? = nil
			caster:cast(target, {
				music = false, -- no cast music on the pads
				defaultStyle = true, -- the normal cast here, whatever rod is equipped (FishingCastStyles)
				onDone = function(ok)
					landed = ok
				end,
			})
			while loop.alive and landed == nil do
				task.wait(0.1)
			end
			if not loop.alive then
				break
			end
			if not landed then
				caster:destroy()
				task.wait(CAST_RETRY_DELAY)
				continue
			end
			local hold = HOLD_MIN + math.random() * (HOLD_MAX - HOLD_MIN)
			local started = os.clock()
			while loop.alive and os.clock() - started < hold do
				task.wait(0.1)
			end
		end
	end)
end

function Local.Forget(character: Model)
	Local.StopLoop(character)
	Local.Casters[character] = nil
end

function Local.WatchCharacter(character: Model)
	local function refresh()
		local target = character:GetAttribute(ATTRIBUTE)
		if typeof(target) == "Vector3" then
			Local.StartLoop(character, target)
		else
			Local.StopLoop(character)
		end
	end
	character:GetAttributeChangedSignal(ATTRIBUTE):Connect(refresh)
	character:GetAttributeChangedSignal(BONUS_UNTIL_ATTRIBUTE):Connect(function()
		Local.RefreshBonusHighlight(character)
	end)
	character.AncestryChanged:Connect(function()
		if not character:IsDescendantOf(game) then
			Local.Forget(character)
		end
	end)
	if character:GetAttribute(ATTRIBUTE) ~= nil then
		refresh()
	end
end

function Local.WatchPlayer(other: Player)
	other.CharacterAdded:Connect(Local.WatchCharacter)
	if other.Character then
		Local.WatchCharacter(other.Character)
	end
end

------------------------------------------------------------------------
-- The local player: step on to train, jump to leave
------------------------------------------------------------------------
Local.State = {
	pad = nil :: BasePart?, -- the pad we're on (server confirmed)
	pending = nil :: BasePart?, -- asked the server, waiting for it to confirm
	pendingAt = 0,
	sentAt = 0,
	session = 0, -- number of our latest Enter request; the server echoes it back
	stand = nil :: CFrame?, -- where the root is held while on the pad
	attachedAt = 0,
	waitRelease = false, -- jump was held when we got on: ignore it until it's let go
	mustStepOff = false,
	saved = nil :: { WalkSpeed: number, AutoRotate: boolean, JumpPower: number, JumpHeight: number }?,
	humanoid = nil :: Humanoid?,
}

-- Is a jump input held right now? (Keyboard / gamepad; touch jumps only send requests.)
function Local.JumpHeld(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.Space)
		or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA)
end

function Local.CharacterParts(): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and root:IsA("BasePart") then
		return character, humanoid, root
	end
	return nil, nil, nil
end

function Local.Lock(humanoid: Humanoid)
	local state = Local.State
	if not state.saved then
		state.saved = {
			WalkSpeed = humanoid.WalkSpeed,
			AutoRotate = humanoid.AutoRotate,
			JumpPower = humanoid.JumpPower,
			JumpHeight = humanoid.JumpHeight,
		}
		state.humanoid = humanoid
	end
	humanoid.WalkSpeed = 0
	humanoid.AutoRotate = false
end

-- While a held jump is being ignored, stop it from bouncing the player on the pad.
function Local.SetJumpBlocked(blocked: boolean)
	local state = Local.State
	local humanoid = state.humanoid
	if not state.saved or not humanoid or not humanoid.Parent then
		return
	end
	humanoid.JumpPower = if blocked then 0 else state.saved.JumpPower
	humanoid.JumpHeight = if blocked then 0 else state.saved.JumpHeight
end

function Local.Unlock()
	local state = Local.State
	local humanoid = state.humanoid
	if state.saved and humanoid and humanoid.Parent then
		humanoid.WalkSpeed = state.saved.WalkSpeed
		humanoid.AutoRotate = state.saved.AutoRotate
		humanoid.JumpPower = state.saved.JumpPower
		humanoid.JumpHeight = state.saved.JumpHeight
	end
	state.saved = nil
	state.humanoid = nil
	state.waitRelease = false
end

function Local.Pin(humanoid: Humanoid, root: BasePart)
	local stand = Local.State.stand
	if not stand or humanoid.FloorMaterial == Enum.Material.Air then
		return
	end
	-- Keep movement locked (in case anything else resets it) and hold the root on the stand.
	humanoid.WalkSpeed = 0
	humanoid.AutoRotate = false
	local offset = root.Position - stand.Position
	if Vector3.new(offset.X, 0, offset.Z).Magnitude > PIN_DISTANCE then
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = stand
	end
end

function Local.SendEnter(pad: BasePart)
	local state = Local.State
	state.sentAt = os.clock()
	Local.Remote:FireServer("Enter", pad, state.session)
end

function Local.Enter(pad: BasePart, humanoid: Humanoid, root: BasePart, resumed: boolean?)
	local state = Local.State
	humanoid:UnequipTools()
	BackpackGate.Hide("training")
	MainGuiLayout.SetTrainingActive(true)
	Local.Lock(humanoid)
	state.waitRelease = Local.JumpHeld()
	Local.SetJumpBlocked(state.waitRelease)
	local hip = humanoid.HipHeight + root.Size.Y / 2
	state.stand = TrainingPadSpots.GetStand(pad, hip)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = state.stand
	state.attachedAt = os.clock()
	if resumed then
		state.session = TrainingZonesConfig.ResumedPadSession
		state.pad = pad
	else
		state.session += 1
		state.pending = pad
		state.pendingAt = os.clock()
		Local.SendEnter(pad)
	end
end

-- `toPath`: jumped off, so put the player back on the plot's walkway beside the zone.
function Local.Leave(toPath: boolean?)
	local state = Local.State
	if not state.pad and not state.pending then
		return
	end
	local pad = state.pad or state.pending
	if toPath and pad then
		local _, humanoid, root = Local.CharacterParts()
		if humanoid and root then
			local exit = TrainingPadSpots.GetExit(pad, humanoid.HipHeight + root.Size.Y / 2, root.CFrame.LookVector)
			if exit then
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				root.CFrame = exit
			end
		end
	end
	state.pad = nil
	state.pending = nil
	state.stand = nil
	state.mustStepOff = true
	Local.Unlock()
	BackpackGate.Show("training")
	MainGuiLayout.SetTrainingActive(false)
	Local.Remote:FireServer("Leave")
	local character = player.Character
	if character then
		Local.StopLoop(character)
	end
end

function Local.OnJumpRequest()
	local state = Local.State
	if not state.pad and not state.pending then
		return
	end
	-- A jump held from getting on doesn't count (holding it re-jumps on every landing); only a
	-- new press after letting go leaves, and never in the first moment after attaching.
	if state.waitRelease or os.clock() - state.attachedAt <= JUMP_GRACE then
		return
	end
	Local.Leave(true)
end

function Local.Update()
	local state = Local.State
	local character, humanoid, root = Local.CharacterParts()
	if not character or not humanoid or not root then
		return
	end
	local confirmed = character:GetAttribute(SESSION_ATTRIBUTE) == state.session
	if state.waitRelease and not Local.JumpHeld() then
		state.waitRelease = false
		Local.SetJumpBlocked(false)
	end

	if state.pad then
		-- The server let us go (moved away, lost the plot, ...).
		if not confirmed then
			Local.Leave()
			return
		end
		Local.Pin(humanoid, root)
		return
	end
	if state.pending then
		Local.Pin(humanoid, root)
		if confirmed then
			state.pad = state.pending
			state.pending = nil
			state.attachedAt = os.clock()
		elseif os.clock() - state.pendingAt > CONFIRM_TIMEOUT then
			Local.Leave()
		elseif os.clock() - state.sentAt > RESEND_EVERY and state.pending.Parent then
			Local.SendEnter(state.pending)
		end
		return
	end

	if state.mustStepOff then
		if not TrainingPadSpots.GetPadAt(root.Position, STEP_OFF_MARGIN, player.UserId) then
			state.mustStepOff = false
		end
		return
	end
	if character:GetAttribute(SESSION_ATTRIBUTE) == TrainingZonesConfig.ResumedPadSession then
		local pad = TrainingPadSpots.GetPadAt(root.Position, nil, player.UserId)
		if pad then
			Local.Enter(pad, humanoid, root, true)
		end
		return
	end

	if humanoid.Health <= 0 or humanoid.FloorMaterial == Enum.Material.Air then
		return
	end
	local pad = TrainingPadSpots.GetPadAt(root.Position, nil, player.UserId)
	if pad then
		-- During the tutorial the pad only works in its training steps: one error, then they
		-- have to step off before it's checked again.
		if not TutorialGate.Check("Training") then
			state.mustStepOff = true
			return
		end
		Local.Enter(pad, humanoid, root)
	end
end

function Local.OnCharacterAdded()
	local state = Local.State
	state.pad = nil
	state.pending = nil
	state.stand = nil
	state.mustStepOff = false
	state.waitRelease = false
	state.saved = nil
	state.humanoid = nil
	BackpackGate.Show("training")
	MainGuiLayout.SetTrainingActive(false)
end

-- Leave the pad as if jumping off (the levelling HUD's STOP button).
function Shared.Stop()
	if Local.Remote then
		Local.Leave(true)
	end
end

-- Ask the server for the tap bonus (levelling HUD); it checks we're on the pad.
function Shared.RequestBonus(window: number)
	if Local.Remote and Local.State.pad then
		Local.Remote:FireServer("Bonus", window)
	end
end

-- callback(xp, isBonus) on every training XP gain the server pays (ticks and tap bonuses).
Local.XpCallbacks = {} :: { (number, boolean) -> () }
function Shared.OnXp(callback: (number, boolean) -> ())
	table.insert(Local.XpCallbacks, callback)
end

function Shared.OnStart()
	Local.Remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TrainingPad")
	Local.Remote.OnClientEvent:Connect(function(action, amount)
		if (action == "Xp" or action == "Bonus") and typeof(amount) == "number" then
			for _, callback in Local.XpCallbacks do
				task.spawn(callback, amount, action == "Bonus")
			end
		end
	end)

	Players.PlayerAdded:Connect(Local.WatchPlayer)
	for _, other in Players:GetPlayers() do
		Local.WatchPlayer(other)
	end

	player.CharacterAdded:Connect(Local.OnCharacterAdded)
	player.Idled:Connect(function(idleSeconds)
		if idleSeconds >= TrainingZonesConfig.IdleTransferAfter then
			Local.Remote:FireServer("IdleTransfer", idleSeconds)
		end
	end)
	UserInputService.JumpRequest:Connect(Local.OnJumpRequest)
	RunService.Heartbeat:Connect(Local.Update)
end

return Shared
