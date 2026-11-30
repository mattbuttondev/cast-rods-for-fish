local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local FishingZones = require(Scripts:WaitForChild("FishingZones"))
local FishingCreatures = require(Scripts:WaitForChild("FishingCreatures"))
local Progression = require(Scripts:WaitForChild("Progression"))
local CreatureVariants = require(Scripts:WaitForChild("CreatureVariants"))
local Leveling = require(script.Parent:WaitForChild("Leveling"))
local Leaderboards = require(script.Parent:WaitForChild("Leaderboards"))
local Notifications = require(script.Parent:WaitForChild("Notifications"))
local RainbowWorms = require(script.Parent:WaitForChild("RainbowWorms"))
local RainbowWormsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RainbowWorms"))
local VariantsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Variants"))
local AdminConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Admin"))
local StagesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Stages"))
local TutorialConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Tutorial"))
local castRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CastRod")

-- Server-side only. A real cast is busy for much longer than this; the gap stops a
-- remote from firing Cast again the moment the last one was accepted.
local COOLDOWN = 3
-- A catch can't be claimed in the same breath as the cast. Honest clients send it
-- only after the bobber lands and the catch plays out.
local MIN_CATCH_DELAY = 2
local ZONE_MARGIN = 4 -- extra leeway for latency
-- Inside StreamingTargetRadius (1024) so neighboring foci overlap and the route stays loaded.
local FOCUS_SPACING = 600

local lastCast: { [Player]: number } = {}
local lineOut: { [Player]: boolean } = {} -- cast landed and nothing caught yet
local castStage: { [Player]: number } = {} -- stage the current cast landed in
local castDepth: { [Player]: number } = {} -- how far into that stage (0 front .. 1 back)
-- Mutation + size (CreatureVariants.Roll) for the player's next catch. Rolled when a cast is
-- accepted and only replaced once a catch uses it, so reeling in early can't reroll it.
local nextTraits: { [Player]: any } = {}
-- What bites on the player's current cast (variant key), picked here when the cast goes out.
local castCatch: { [Player]: string } = {}
-- Creature the client's catch cutscene picked for the line that's out (Remotes.CastRod "Hook").
local hooked: { [Player]: string } = {}
-- Power bar finished (tapped), before its cast arrives (the rating shows first): when, and the
-- stage that throw reaches. A death / reset in that gap still gets the catch.
local tapped: { [Player]: {
	at: number,
	character: Model,
	zone: BasePart,
	stand: CFrame,
	target: Vector3,
	stage: number,
	depth: number,
	lucky: boolean,
} } = {}
local TAP_WINDOW = 4 -- seconds a tap counts for if its cast never arrives
-- A catch kept when the character died / reset before the throw finished (already in the
-- inventory); on the next spawn it goes to hotbar slot 1 and the player is told.
local respawnCatch: { [Player]: string } = {}
local RESPAWN_NOTICE = "You respawned before your throw finished. Your catch is in your inventory."
local streamFoci: { [Player]: { BasePart } } = {}
-- Catches that arrive before the profile is ready (name -> how many to add).
local pendingCatch: { [Player]: { [string]: number } } = {}

function Local.SaveCatch(player: Player)
	local profile = Data.server.Service:getProfile(player)
	if profile then
		profile:Save()
	end
end

-- Admin panel catches from any stage: Configs.Admin's one account only (Studio included).
function Local.IsAdmin(player: Player): boolean
	return AdminConfig.IsAdmin(player)
end

function Local.TakePending(player: Player): { [string]: number }?
	local pending = pendingCatch[player]
	pendingCatch[player] = nil
	return pending
end

-- Old boolean saves count as 1; missing keys are 0.
function Local.CountOf(value: unknown): number
	if value == true then
		return 1
	end
	if typeof(value) == "number" then
		return math.max(0, math.floor(value))
	end
	return 0
end

function Local.ToolCreatureId(tool: Tool): string?
	local id = tool:GetAttribute("CreatureId")
	if typeof(id) == "string" and id ~= "" then
		return FishingCreatures.ResolveId(id)
	end
	return nil
end

-- Satchel watches Backpack; each owned creature is its own Tool (no stacks).
function Local.FindCreatureTools(player: Player, creatureId: string): { Tool }
	local tools = {}
	local function collect(container: Instance?)
		if not container then
			return
		end
		for _, child in container:GetChildren() do
			if child:IsA("Tool") and Local.ToolCreatureId(child) == creatureId then
				table.insert(tools, child)
			end
		end
	end
	collect(player:FindFirstChildOfClass("Backpack"))
	collect(player.Character)
	return tools
end

-- Clones the creature onto a Tool so equipping it holds the model (no collision).
function Local.BuildCreatureTool(creatureId: string): Tool?
	local id = FishingCreatures.ResolveId(creatureId)
	local template = if id then FishingCreatures.Template(id) else nil
	if not id or not template then
		return nil
	end

	local tool = Instance.new("Tool")
	tool.Name = FishingCreatures.DisplayName(id)
	tool:SetAttribute("CreatureId", id) -- variant key
	-- Read by the hotbar (Satchel can't require FishingCreatures: it runs sandboxed).
	tool:SetAttribute("Income", FishingCreatures.MoneyPerSecond(id))
	tool.CanBeDropped = false
	tool.RequiresHandle = true

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.2, 0.2, 0.2)
	handle.Transparency = 1
	handle.Anchored = false
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Parent = tool

	local model = template:Clone()
	model.Name = "Creature"
	model:SetAttribute("CreatureId", id)
	-- Normal size grown by its size tier and recoloured for its mutation, then squeezed for
	-- holding so a big animal never swallows the view (FishingCreatures.HeldSize).
	FishingCreatures.ScaleToNormalSize(model, id)
	CreatureVariants.ApplyLook(model, id, true)
	FishingCreatures.FitToHold(model)
	-- Side-on across the front of the player, belly on the palm (FishingCreatures.HoldPivot).
	model:PivotTo(handle.CFrame * FishingCreatures.HoldPivot(model, id))
	model.Parent = tool

	local previewPartCount = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			previewPartCount += 1
			descendant.Anchored = false
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = descendant
			weld.Parent = handle
		elseif descendant:IsA("Script") or descendant:IsA("LocalScript") then
			descendant:Destroy()
		end
	end

	-- Satchel waits for this many parts before cloning the model for its preview.
	tool:SetAttribute("CreaturePreviewPartCount", previewPartCount)
	tool.Grip = CFrame.new(0, -0.15, 0.1)
	return tool
end

-- Ensures the backpack has exactly `count` separate tools for this creature.
-- newCatch: tools added by this call are a fresh catch; the hotbar (Satchel) puts tools
-- tagged NewCatch in slot 1 and shifts the rest along. Restores after respawn aren't tagged.
function Local.SyncCreatureTool(player: Player, creatureId: string, count: number, newCatch: boolean?)
	local id = FishingCreatures.ResolveId(creatureId)
	if not id then
		return
	end
	count = math.max(0, math.floor(count))
	local tools = Local.FindCreatureTools(player, id)
	local label = FishingCreatures.DisplayName(id)

	for index = #tools, 1, -1 do
		local tool = tools[index]
		if not tool:FindFirstChild("Creature") then
			tool:Destroy()
			table.remove(tools, index)
		else
			tool:SetAttribute("Count", nil)
			tool:SetAttribute("CreatureId", id)
			tool.Name = label
		end
	end

	while #tools > count do
		local tool = table.remove(tools)
		if tool then
			tool:Destroy()
		end
	end

	if #tools >= count then
		return
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end
	for _ = #tools + 1, count do
		local tool = Local.BuildCreatureTool(id)
		if tool then
			tool.Name = label
			if newCatch then
				tool:SetAttribute("NewCatch", true)
			end
			tool.Parent = backpack
		end
	end
end

-- Puts every owned fish back into Satchel after respawn (Backpack is emptied on CharacterAdded).
function Local.RestoreInventory(player: Player)
	local data = Data.server[player]
	if not data then
		return
	end
	local inventory = data.inventory()
	if typeof(inventory) ~= "table" then
		return
	end
	for key, value in inventory do
		if typeof(key) == "string" then
			local id = FishingCreatures.ResolveId(key)
			local count = Local.CountOf(value)
			if id and count > 0 then
				Local.SyncCreatureTool(player, id, count)
			end
		end
	end
end

-- Tutorial step 1 (walk to the fishing zone and catch an animal) is done once a catch is recorded.
function Local.FinishFirstCatchStep(data)
	if data.tutorialStep() == TutorialConfig.Steps.FirstCatch then
		data.tutorialCompletedSteps(math.max(data.tutorialCompletedSteps(), TutorialConfig.Steps.FirstCatch))
		data.tutorialStep(TutorialConfig.Steps.FirstCatch + 1)
	end
end

function Local.RecordCatch(player: Player, creatureId: string)
	local id = FishingCreatures.ResolveId(creatureId)
	if not id then
		return
	end
	FishingCreatures.NoteCatch(player, id) -- for the repeat penalty on the next roll
	local data = Data.server[player]
	if not data then
		local pending = pendingCatch[player]
		if not pending then
			pending = {}
			pendingCatch[player] = pending
		end
		pending[id] = (pending[id] or 0) + 1
		local shown = #Local.FindCreatureTools(player, id)
		Local.SyncCreatureTool(player, id, shown + 1, true)
		Notifications.AnnounceLuckyCatch(player, id)
		return
	end
	data.lastCatch(id) -- for the free repeat upgrade
	local base = FishingCreatures.BaseId(id) :: string
	if data.index[base]() ~= true then
		data.index[base](true)
	end
	local count = Local.CountOf(data.inventory[id]()) + 1
	data.inventory[id](count)
	Leaderboards.NoteCatch(player, id)
	Local.FinishFirstCatchStep(data)
	Local.SaveCatch(player)
	Local.SyncCreatureTool(player, id, count, true)
	Notifications.AnnounceLuckyCatch(player, id)
end

-- Writes catches that landed while the profile was still loading, then saves.
function Local.FlushPending(player: Player)
	local data = Data.server[player]
	local pending = Local.TakePending(player)
	if not data or not pending then
		if pending then
			pendingCatch[player] = pending
		end
		return
	end
	local wrote = false
	for key, amount in pending do
		local id = if typeof(key) == "string" then FishingCreatures.ResolveId(key) else nil
		local add = Local.CountOf(amount)
		if id and add > 0 then
			local base = FishingCreatures.BaseId(id) :: string
			if data.index[base]() ~= true then
				data.index[base](true)
			end
			local count = Local.CountOf(data.inventory[id]()) + add
			data.inventory[id](count)
			Leaderboards.NoteCatch(player, id, add)
			Local.SyncCreatureTool(player, id, count)
			wrote = true
		end
	end
	if wrote then
		Local.FinishFirstCatchStep(data)
		Local.SaveCatch(player)
	end
end

function Local.ClearStreamFoci(player: Player)
	local parts = streamFoci[player]
	if not parts then
		return
	end
	for _, part in parts do
		pcall(function()
			player:RemoveReplicationFocus(part)
		end)
		part:Destroy()
	end
	streamFoci[player] = nil
end

-- Holds the stages along a cast so they stay streamed in until the line is reeled.
function Local.HoldRoute(player: Player, from: Vector3, to: Vector3)
	Local.ClearStreamFoci(player)
	if not workspace.StreamingEnabled then
		return
	end
	local offset = to - from
	local distance = offset.Magnitude
	if distance < 1 then
		return
	end
	local folder = workspace:FindFirstChild("CastStreamFoci")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "CastStreamFoci"
		folder.Parent = workspace
	end
	local parts = {}
	local steps = math.ceil(distance / FOCUS_SPACING)
	for i = 1, steps do
		local part = Instance.new("Part")
		part.Name = "StreamFocus"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Transparency = 1
		part.Size = Vector3.new(1, 1, 1)
		part.CFrame = CFrame.new(from + offset * (i / steps))
		part.Parent = folder
		player:AddReplicationFocus(part)
		table.insert(parts, part)
	end
	streamFoci[player] = parts
end

-- "Casting" (replicated Player attribute): true while planted on a zone with the power meter up
-- ("Plant") and from the throw until the caster's cinematic is over ("Done"), or until the
-- character goes. Controllers/CastHiding hides other players while either side is casting, so
-- other players' casts aren't relayed or played at all.
local planted: { [Player]: boolean } = {}
local cinematic: { [Player]: boolean } = {}

function Local.PaintCasting(player: Player)
	player:SetAttribute("Casting", if planted[player] or cinematic[player] then true else nil)
end

function Local.SetCasting(player: Player, on: boolean)
	cinematic[player] = if on then true else nil
	Local.PaintCasting(player)
end

function Local.SetPlanted(player: Player, on: boolean)
	planted[player] = if on then true else nil
	RainbowWorms.SetMeterOpen(player, on)
	Local.PaintCasting(player)
end

function Local.OnCastRequest(player: Player, action: unknown, data: unknown)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root and action ~= "Cast" and action ~= "Plant" then
		return
	end

	if action == "Tap" then
		local power = data
		if typeof(power) ~= "number" or power ~= power or power < 0 or power > Progression.CastMeterMaxPower then
			return
		end
		if not root or not humanoid or humanoid.Health <= 0 or not planted[player] or lineOut[player] then
			return
		end
		local zone = FishingZones.GetZoneAt(root.Position, ZONE_MARGIN)
		if not zone then
			return
		end
		-- Same pace as casts.
		local now = os.clock()
		local last = math.max(lastCast[player] or -math.huge, tapped[player] and tapped[player].at or -math.huge)
		if now - last < COOLDOWN then
			return
		end
		-- A confirmed tap spends the prepared worm and locks in the lucky throw.
		local lucky = RainbowWorms.Consume(player)
		RainbowWorms.SetMeterOpen(player, false)
		if lucky then
			power = RainbowWormsConfig.ForcedPower
		end
		local data = Data.server[player]
		local chosen = data and data.throwPower()
		local distance = Progression:GetCastDistance(Leveling.GetLevel(player), power, if typeof(chosen) == "number" then chosen else nil)
		local stand = FishingZones.GetCastStand(zone, humanoid.HipHeight + root.Size.Y / 2)
		local target = FishingZones.GetCastTarget(zone, stand.Position, { character }, distance)
		local flat = Vector3.new(target.X - stand.X, 0, target.Z - stand.Z).Magnitude
		tapped[player] = {
			at = now,
			character = character,
			zone = zone,
			stand = stand,
			target = target,
			stage = FishingCreatures.StageAt(flat),
			depth = FishingCreatures.DepthAt(flat),
			lucky = lucky,
		}
	elseif action == "Cast" then
		if typeof(data) ~= "number" then
			return
		end
		local requestId = data
		local now = os.clock()
		local tap = tapped[player]
		if not tap
			or now - tap.at > TAP_WINDOW
			or tap.character ~= character
			or not root
			or not humanoid
			or humanoid.Health <= 0
			or not planted[player]
			or lineOut[player]
			or (lastCast[player] and now - lastCast[player] < COOLDOWN)
			or FishingZones.GetZoneAt(root.Position, ZONE_MARGIN) ~= tap.zone
		then
			castRemote:FireClient(player, "CastRejected", player, requestId)
			return
		end
		tapped[player] = nil
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.CFrame = tap.stand
		lastCast[player] = now
		lineOut[player] = true
		castStage[player] = tap.stage
		castDepth[player] = tap.depth
		-- Furthest stage reached (Services/Funnels' Stage Progression funnel).
		local castData = Data.server[player]
		if castData then
			local best = castData.bestStage()
			local reached = math.min(castStage[player], #StagesConfig.List)
			if typeof(best) ~= "number" or reached > best then
				castData.bestStage(reached)
			end
		end
		-- Mutation + size: kept until something is caught (reeling in doesn't reroll it); a rainbow
		-- worm throw always gets a fresh best-of-LuckRolls roll.
		if tap.lucky then
			nextTraits[player] = CreatureVariants.Roll(nil, RainbowWormsConfig.LuckRolls)
		elseif not nextTraits[player] then
			nextTraits[player] = CreatureVariants.Roll()
		end
		local traits = nextTraits[player]
		-- What bites is picked here, from the landing stage and depth, the equipped bait and the
		-- repeat penalty (the client only plays it), with the free repeat upgrade on normal casts.
		local data = Data.server[player]
		local id = FishingCreatures.Pick(data and data.equippedBait(), castStage[player], castDepth[player], player)
		local key = if id then CreatureVariants.Key(id, traits) else nil
		local upgraded = false
		if key and not tap.lucky and data then
			local upgradeRoll = math.random()
			local repeatFrom = FishingCreatures.ResolveId(data.lastCatch())
			local repeatTo = repeatFrom and FishingCreatures.RepeatUpgrade(repeatFrom, repeatFrom)
			if key == repeatFrom and repeatTo and upgradeRoll < VariantsConfig.RepeatUpgradeChance then
				key, upgraded = repeatTo, true
			end
		end
		castCatch[player] = key
		-- Only the caster hears it (the reveal and the hooked creature show it).
		Local.HoldRoute(player, tap.stand.Position, tap.target)
		Local.SetCasting(player, true)
		castRemote:FireClient(player, "CastAccepted", player, {
			requestId = requestId,
			target = tap.target,
			stand = tap.stand,
			stage = tap.stage,
			mutation = traits.mutation,
			size = traits.size,
			sizeMultiplier = traits.sizeMultiplier,
			catch = key,
			upgraded = upgraded,
		})
		-- Tutorial step 8 ("Throw again") ends the tutorial with this throw.
		if data and data.tutorialStep() == TutorialConfig.Steps.ThrowAgain then
			data.tutorialCompletedSteps(TutorialConfig.Steps.ThrowAgain)
			data.tutorialStep(TutorialConfig.Complete)
		end
	elseif action == "Catch" then
		-- One catch per cast, and not before the throw could have reached the water. What is
		-- caught is the server's own pick for this cast (castCatch); only an admin's catch picker
		-- may name something else.
		local castAt = lastCast[player]
		local key = castCatch[player]
		if Local.IsAdmin(player) and typeof(data) == "string" and FishingCreatures.ResolveId(data) then
			key = FishingCreatures.ResolveId(data)
		end
		if not lineOut[player] or not key or not castAt or os.clock() - castAt < MIN_CATCH_DELAY then
			return
		end
		lineOut[player] = nil
		hooked[player] = nil
		castCatch[player] = nil
		nextTraits[player] = nil
		Local.RecordCatch(player, key)
	elseif action == "Hook" then
		-- An admin's catch picker names what bites (kept in case the character is gone before
		-- "Catch"); everyone else's catch is the server's own pick (castCatch).
		local key = if typeof(data) == "string" then FishingCreatures.ResolveId(data) else nil
		if lineOut[player] and key and Local.IsAdmin(player) and FishingCreatures.Exists(key) then
			hooked[player] = key
		end
	elseif action == "Reel" then
		lineOut[player] = nil
		hooked[player] = nil
		castCatch[player] = nil
		tapped[player] = nil
		Local.ClearStreamFoci(player)
	elseif action == "Done" then
		-- The caster's cinematic is over (camera handed back).
		Local.SetCasting(player, false)
	elseif action == "Plant" then
		-- Power meter up / let go. Not zone-checked: the client plants and teleports in the same
		-- frame, so the server can still have the old position. It only hides the sender.
		Local.SetPlanted(player, data == true and root ~= nil and humanoid ~= nil and humanoid.Health > 0)
	end
end

-- The character went away after the power bar was tapped (died, reset, respawned): the catch is
-- theirs anyway. Nothing is kept if they hadn't tapped yet. What bites is what the cutscene
-- picked, or, if it hadn't got that far, a roll the same way (the throw's stage and the equipped
-- bait's aim), with the cast's mutation + size roll.
function Local.KeepCatch(player: Player)
	local tap = tapped[player]
	tapped[player] = nil
	local stage: number?, depth: number?
	if lineOut[player] then
		stage, depth = castStage[player], castDepth[player]
	elseif tap and os.clock() - tap.at <= TAP_WINDOW then
		stage, depth = tap.stage, tap.depth -- tapped, but died before the cast went out
	else
		return
	end
	lineOut[player] = nil
	-- The cast's own pick (or an admin's hooked choice); if the cast hadn't gone out yet, a
	-- pick and roll the same way.
	local key = hooked[player] or castCatch[player]
	hooked[player] = nil
	castCatch[player] = nil
	if not key then
		local data = Data.server[player]
		local id = FishingCreatures.Pick(data and data.equippedBait(), stage, depth, player)
		if not id then
			return
		end
		local rolls = if tap and tap.lucky then RainbowWormsConfig.LuckRolls else nil
		key = CreatureVariants.Key(id, CreatureVariants.Roll(nil, rolls))
	end
	nextTraits[player] = nil
	-- Saved now, so it's kept even if they leave instead of respawning.
	Local.RecordCatch(player, key)
	respawnCatch[player] = key
end

-- After the new character's hotbar is rebuilt: the kept catch moves to slot 1 (re-added as a
-- new catch) and the player is told what happened.
function Local.GiveRespawnCatch(player: Player)
	local key = respawnCatch[player]
	if not key then
		return
	end
	respawnCatch[player] = nil
	local id = FishingCreatures.ResolveId(key)
	local tools = if id then Local.FindCreatureTools(player, id) else {}
	if id and #tools > 0 then
		tools[#tools]:Destroy()
		Local.SyncCreatureTool(player, id, #tools, true)
	end
	Notifications.Send(player, "Notice", RESPAWN_NOTICE)
end

function Local.Unhook(player: Player)
	lastCast[player] = nil
	lineOut[player] = nil
	castStage[player] = nil
	castDepth[player] = nil
	castCatch[player] = nil
	FishingCreatures.ForgetCatches(player)
	nextTraits[player] = nil
	hooked[player] = nil
	tapped[player] = nil
	respawnCatch[player] = nil
	planted[player] = nil
	cinematic[player] = nil
	Local.ClearStreamFoci(player)
end

function Local.Hook(player: Player)
	player.CharacterRemoving:Connect(function()
		Local.KeepCatch(player)
		Local.ClearStreamFoci(player)
		Local.SetCasting(player, false)
		Local.SetPlanted(player, false)
	end)
	player.CharacterAdded:Connect(function()
		task.defer(function()
			Local.RestoreInventory(player)
			Local.GiveRespawnCatch(player)
		end)
	end)
	task.spawn(function()
		while player.Parent and Data.server[player] == nil do
			task.wait()
		end
		if player.Parent then
			-- The saved previous catch counts for the repeat penalty from the first cast.
			local saved = Data.server[player]
			local last = saved and saved.lastCatch()
			if typeof(last) == "string" and last ~= "" then
				FishingCreatures.NoteCatch(player, last)
			end
			Local.FlushPending(player)
			Local.RestoreInventory(player)
		end
	end)
end

function Local.EnsureRemote(name: string): RemoteEvent
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	local remote = remotes:FindFirstChild(name)
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	if remote then
		remote:Destroy()
	end
	remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = remotes
	return remote
end

function Local.OnSetMusicEnabled(player: Player, enabled: any)
	if not Local.IsAdmin(player) or typeof(enabled) ~= "boolean" then
		return
	end
	local data = Data.server[player]
	if not data then
		return
	end
	data.musicEnabled(enabled)
end

-- Power slider (Controllers/PowerSlider): the throw power casts use. 0 = full power; anything
-- at or above the player's power is stored as 0 so it keeps up as they level.
function Local.OnSetThrowPower(player: Player, power: any)
	if typeof(power) ~= "number" or power ~= power or math.abs(power) == math.huge then
		return
	end
	local data = Data.server[player]
	if not data then
		return
	end
	local full = Progression:GetPower(Leveling.GetLevel(player))
	local value = if power <= 0 or power >= full then 0 else math.floor(Progression:GetThrowPower(Leveling.GetLevel(player), power) + 0.5)
	if data.throwPower() ~= value then
		data.throwPower(value)
	end
end

function Shared.OnStart()
	Data.server.Service:addPlayerRemovingCallback(function(player: Player, data)
		local pending = Local.TakePending(player)
		if not pending then
			return
		end
		for name, amount in pending do
			local add = Local.CountOf(amount)
			if add > 0 then
				data.index[FishingCreatures.BaseId(name) or name] = true
				data.inventory[name] = Local.CountOf(data.inventory[name]) + add
				if data.tutorialStep == TutorialConfig.Steps.FirstCatch then
					data.tutorialCompletedSteps = math.max(data.tutorialCompletedSteps, TutorialConfig.Steps.FirstCatch)
					data.tutorialStep = TutorialConfig.Steps.FirstCatch + 1
				end
			end
		end
	end)

	castRemote.OnServerEvent:Connect(Local.OnCastRequest)
	Local.EnsureRemote("SetMusicEnabled").OnServerEvent:Connect(Local.OnSetMusicEnabled)
	Local.EnsureRemote("SetThrowPower").OnServerEvent:Connect(Local.OnSetThrowPower)

	Players.PlayerRemoving:Connect(Local.Unhook)
	Players.PlayerAdded:Connect(Local.Hook)
	for _, player in Players:GetPlayers() do
		Local.Hook(player)
	end
end

-- Used by Plots when moving creatures between Satchel and the plot.
Shared.SyncCreatureTool = Local.SyncCreatureTool
Shared.CountOf = Local.CountOf

return Shared
