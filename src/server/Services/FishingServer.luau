local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local RateLimit = require(script.Parent.Parent.Utils.RateLimit)
local allowRequest = RateLimit.new(6, 1)
local ProfileSaves = require(script.Parent.Parent.Utils.ProfileSaves)
local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local FishingZones = require(Scripts:WaitForChild("FishingZones"))
local FishingMeter = require(Scripts:WaitForChild("FishingMeter"))
local TutorialGate = require(Scripts:WaitForChild("TutorialGate"))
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
local GlobalEffects = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("GlobalEffects"))
local StagesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Stages"))
local TutorialConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Tutorial"))
local castRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CastRod")

-- Every accepted tap starts the cooldown, even if the throw is abandoned.
local COOLDOWN = 5
local MIN_CATCH_DELAY = 2
local ZONE_MARGIN = 4 -- extra leeway for latency
local METER_START_LEAD = 0.25
local MAX_TAP_COMPENSATION = 0.175
local METER_REQUEST_COOLDOWN = 0.35
local COOLDOWN_NOTICE_INTERVAL = 1
-- Inside StreamingTargetRadius (1024) so neighboring foci overlap and the route stays loaded.
local FOCUS_SPACING = 600

type CastReady = {
	at: number,
	character: Model,
	zone: BasePart,
	stand: CFrame,
	target: Vector3,
	stage: number,
	key: string?,
	traits: any,
	lucky: boolean,
}
type PendingCatch = {
	attempt: CastReady,
	reset: boolean,
}
type PlotReturn = {
	character: Model,
	requestId: number,
	returnAt: number,
}
local nextTapAt: { [Player]: number } = {}
local lastCooldownNotice: { [Player]: number } = {}
local tapped: { [Player]: CastReady } = {}
local pendingAwards: { [Player]: PendingCatch } = {}
local respawnNotices: { [Player]: boolean } = {}
local RESPAWN_NOTICE = "You respawned before your throw finished. Your catch is in your inventory."
local plotReturns: { [Player]: PlotReturn } = {}
local TAP_WINDOW = 4
local nextTraits: { [Player]: any } = {}
local streamFoci: { [Player]: { BasePart } } = {}
-- Catches that arrive before the profile is ready (name -> how many to add).
local pendingCatch: { [Player]: { [string]: number } } = {}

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

-- Backpack tools carry the catch ID and a grip. Clients render the equipped creature.
function Local.BuildCreatureTool(creatureId: string): Tool?
	local id = FishingCreatures.ResolveId(creatureId)
	local template = if id then FishingCreatures.Template(id) else nil
	if not id or not template then
		return nil
	end

	local tool = Instance.new("Tool")
	tool.Name = FishingCreatures.DisplayName(id)
	tool:SetAttribute("CreatureId", id) -- variant key
	tool:AddTag("CatchTool")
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

	for _, tool in tools do
		tool.Name = label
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
	ProfileSaves.Request(player)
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
		ProfileSaves.Request(player)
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
local meterSessionId = 0
local meterSessions: { [Player]: { id: number, character: Model, zone: BasePart, startsAt: number } } = {}
local lastMeterRequest: { [Player]: number } = {}

function Local.PaintCasting(player: Player)
	player:SetAttribute("Casting", if planted[player] or cinematic[player] then true else nil)
end

function Local.SetCasting(player: Player, on: boolean)
	cinematic[player] = if on then true else nil
	Local.PaintCasting(player)
end

function Local.SetPlanted(player: Player, on: boolean)
	planted[player] = if on then true else nil
	if not on then
		meterSessions[player] = nil
	end
	RainbowWorms.SetMeterOpen(player, on)
	Local.PaintCasting(player)
end

-- A fractional multiplier adds one more roll with the matching probability.
local function luckRolls(multiplier: number): number
	local whole = math.floor(multiplier)
	local fraction = multiplier - whole
	return if fraction > 0 and math.random() < fraction then whole + 1 else whole
end

-- Roll complete candidates from the cast's bait pool and award its highest rarity score.
function Local.RollCatch(player: Player, stage: number, depth: number, lucky: boolean)
	local luck = GlobalEffects.GetMultiplier("Luck")
	local reserved = nextTraits[player]
	local candidates
	if not lucky and reserved and reserved.luck == luck then
		candidates = reserved.candidates
	else
		local stacked = lucky and luck > 1
		local count = luckRolls(if stacked then RainbowWormsConfig.LuckWithBoost(luck) else luck)
		-- A worm on its own uses the trait odds shown in the lucky-cast panel.
		local traitRolls = if lucky and not stacked then RainbowWormsConfig.LuckRolls else 1
		local rng = Random.new()
		candidates = table.create(count)
		for index = 1, count do
			candidates[index] = CreatureVariants.Roll(rng, traitRolls)
		end
		if not lucky then
			nextTraits[player] = { luck = luck, candidates = candidates }
		end
	end

	local data = Data.server[player]
	local bite = FishingCreatures.BaitRoller(data and data.equippedBait(), stage, depth, player)
	local key, traits = nil, candidates[1]
	local bestScore = 0
	for _, candidate in candidates do
		local id = bite()
		if not id then
			break
		end
		local candidateKey = CreatureVariants.Key(id, candidate)
		local score = if #candidates == 1 then 1 else FishingCreatures.CatchOdds(candidateKey)
		if score > bestScore then
			key, traits, bestScore = candidateKey, candidate, score
		end
	end
	if key and not lucky and data then
		local upgradeRoll = math.random()
		local repeatFrom = FishingCreatures.ResolveId(data.lastCatch())
		local repeatTo = repeatFrom and FishingCreatures.RepeatUpgrade(repeatFrom, repeatFrom)
		if key == repeatFrom and repeatTo and upgradeRoll < VariantsConfig.RepeatUpgradeChance then
			key = repeatTo
		end
	end
	return key, traits, luck
end

function Local.FinishCatch(player: Player, key: string)
	nextTraits[player] = nil
	Local.RecordCatch(player, key)
end

-- Only settle a reserved catch once, with the same deadline whether the character resets or stays.
function Local.QueueCatch(player: Player, tap: CastReady, key: string?, requestId: number?, rewardAt: number)
	local pending = { attempt = tap, reset = requestId == nil }
	pendingAwards[player] = pending
	local function finish()
		if pendingAwards[player] ~= pending or player.Parent ~= Players then
			return
		end
		pendingAwards[player] = nil
		local data = Data.server[player]
		local isNew = false
		if key then
			local base = FishingCreatures.BaseId(key)
			isNew = base ~= nil and data ~= nil and data.index[base]() ~= true
			if data then
				local best = data.bestStage()
				local reached = math.min(tap.stage, #StagesConfig.List)
				if typeof(best) ~= "number" or reached > best then
					data.bestStage(reached)
				end
				if data.tutorialStep() == TutorialConfig.Steps.ThrowAgain then
					data.tutorialCompletedSteps(TutorialConfig.Steps.ThrowAgain)
					data.tutorialStep(TutorialConfig.Complete)
				end
			end
			Local.FinishCatch(player, key)
		end

		if not pending.reset and player.Character == tap.character and requestId then
			if key then
				plotReturns[player] = { character = tap.character, requestId = requestId, returnAt = rewardAt }
			end
			castRemote:FireClient(player, "CatchReady", player, { requestId = requestId, catch = key, isNew = isNew })
		elseif key then
			if player.Character and player.Character ~= tap.character then
				Notifications.Send(player, "Notice", RESPAWN_NOTICE)
			else
				respawnNotices[player] = true
			end
		end
	end
	local waitForReward = rewardAt - os.clock()
	if waitForReward > 0 then
		task.delay(waitForReward, finish)
	else
		finish()
	end
end

function Local.OnCastRequest(player: Player, action: unknown, data: unknown)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root and action ~= "Cast" and action ~= "Plant" then
		return
	end

	if action == "Tap" then
		-- An explicit tap while the meter is hidden can show feedback. Automatic meter requests stay silent.
		if data == nil then
			local now = os.clock()
			local remaining = (nextTapAt[player] or -math.huge) - now
			if remaining > 0 and now - (lastCooldownNotice[player] or -math.huge) >= COOLDOWN_NOTICE_INTERVAL
				and root and root:IsA("BasePart") and humanoid and humanoid.Health > 0
				and FishingZones.GetZoneAt(root.Position, ZONE_MARGIN)
			then
				lastCooldownNotice[player] = now
				local seconds = math.ceil(remaining)
				local unit = if seconds == 1 then "second" else "seconds"
				Notifications.Send(player, "Error", `Wait {seconds} more {unit} before casting again.`)
			end
			return
		end
		local meter = meterSessions[player]
		if not meter or meter.id ~= data then
			return
		end
		local castData = Data.server[player]
		local elapsed = workspace:GetServerTimeNow() - math.clamp(player:GetNetworkPing() * 0.5, 0, MAX_TAP_COMPENSATION) - meter.startsAt
		if elapsed < FishingMeter.TapGrace or meter.character ~= character
			or not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0
			or not planted[player] or cinematic[player] or pendingAwards[player]
			or not castData or not TutorialGate.Allowed("Fishing", player)
			or FishingZones.GetZoneAt(root.Position, ZONE_MARGIN) ~= meter.zone
		then
			castRemote:FireClient(player, "MeterTapResult", player, { id = meter.id })
			return
		end
		local zone = meter.zone
		local now = os.clock()
		if now < (nextTapAt[player] or -math.huge) then
			castRemote:FireClient(player, "MeterTapResult", player, { id = meter.id })
			return
		end
		meterSessions[player] = nil
		nextTapAt[player] = now + COOLDOWN
		local lucky = RainbowWorms.IsPrepared(player)
		RainbowWorms.SetMeterOpen(player, false)
		local power = if lucky then RainbowWormsConfig.ForcedPower else math.round(FishingMeter.PowerAt(elapsed))
		local chosen = castData.throwPower()
		local distance = Progression:GetCastDistance(Leveling.GetLevel(player), power, if typeof(chosen) == "number" then chosen else nil)
		local stand = FishingZones.GetCastStand(zone, humanoid.HipHeight + root.Size.Y / 2)
		local target = FishingZones.GetCastTarget(zone, stand.Position, { character }, distance)
		local flat = Vector3.new(target.X - stand.X, 0, target.Z - stand.Z).Magnitude
		local stage = FishingCreatures.StageAt(flat)
		local key, traits, globalLuck = Local.RollCatch(player, stage, FishingCreatures.DepthAt(flat), lucky)
		tapped[player] = {
			at = now, character = character, zone = zone, stand = stand, target = target,
			stage = stage, key = key, traits = traits, lucky = lucky,
		}
		castRemote:FireClient(player, "MeterTapResult", player, {
			id = meter.id, power = power,
			globalLuck = if not lucky and globalLuck > 1 then globalLuck else nil,
		})
	elseif action == "Cast" then
		if typeof(data) ~= "table" or typeof(data.id) ~= "number"
			or data.id % 1 ~= 0 or data.id < 1 then
			return
		end
		local requestId = data.id
		local now = os.clock()
		local tap = tapped[player]
		local castData = Data.server[player]
		if not tap
			or now - tap.at > TAP_WINDOW
			or tap.character ~= character
			or not root or not root:IsA("BasePart")
			or not humanoid or humanoid.Health <= 0
			or not planted[player] or cinematic[player] or pendingAwards[player]
			or not castData or not TutorialGate.Allowed("Fishing", player)
			or FishingZones.GetZoneAt(root.Position, ZONE_MARGIN) ~= tap.zone
			or (tap.lucky and not RainbowWorms.Consume(player))
		then
			tapped[player] = nil
			castRemote:FireClient(player, "CastRejected", player, requestId)
			return
		end
		tapped[player] = nil
		plotReturns[player] = nil
		Local.SetCasting(player, true)
		local key, traits = tap.key, tap.traits
		if Local.IsAdmin(player) and key then
			local chosenCatch = if typeof(data.creature) == "string" and #data.creature <= 128 then FishingCreatures.ResolveId(data.creature) else nil
			local mutation = if typeof(data.mutation) == "string" and VariantsConfig.MutationById[data.mutation] then data.mutation else traits.mutation
			local size = if typeof(data.size) == "string" and VariantsConfig.SizeById[data.size] then VariantsConfig.SizeById[data.size] else nil
			if chosenCatch or mutation ~= traits.mutation or size then
				key = FishingCreatures.WithTraits(FishingCreatures.BaseId(chosenCatch or key), {
					mutation = mutation,
					size = if size then size.Id else traits.size,
					sizeMultiplier = if size then size.Multiplier else traits.sizeMultiplier,
				}) or key
			end
		end

		local stand, target = tap.stand, tap.target
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.CFrame = stand
		Local.HoldRoute(player, stand.Position, target)
		castRemote:FireClient(player, "CastAccepted", player, {
			requestId = requestId, stand = stand, target = target, stage = tap.stage,
		})
		local rewardAt = math.max(tap.at + FishingMeter.ResultHold, now) + MIN_CATCH_DELAY
		Local.QueueCatch(player, tap, key, requestId, rewardAt)
	elseif action == "Reel" then
		tapped[player] = nil
		Local.ClearStreamFoci(player)
	elseif action == "Done" then
		Local.ClearStreamFoci(player)
		Local.SetCasting(player, false)
	elseif action == "Plant" then
		if data == false then
			Local.SetPlanted(player, false)
			return
		end
		if data ~= true or meterSessions[player] or pendingAwards[player] or cinematic[player] then
			return
		end
		local now = os.clock()
		local pending = tapped[player]
		if now < (nextTapAt[player] or -math.huge)
			or (pending and now - pending.at <= TAP_WINDOW)
			or now - (lastMeterRequest[player] or -math.huge) < METER_REQUEST_COOLDOWN
		then
			return
		end
		lastMeterRequest[player] = now
		if not character or not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0
			or not TutorialGate.Allowed("Fishing", player)
		then
			return
		end
		local zone = FishingZones.GetZoneAt(root.Position, ZONE_MARGIN)
		if not zone then
			return
		end
		meterSessionId += 1
		local meter = {
			id = meterSessionId,
			character = character,
			zone = zone,
			startsAt = workspace:GetServerTimeNow() + METER_START_LEAD,
		}
		meterSessions[player] = meter
		Local.SetPlanted(player, true)
		castRemote:FireClient(player, "MeterOpened", player, {
			id = meter.id,
			startsAt = meter.startsAt,
			character = meter.character,
			zone = meter.zone,
		})
	end
end

function Local.Unhook(player: Player)
	nextTapAt[player] = nil
	lastCooldownNotice[player] = nil
	plotReturns[player] = nil
	pendingAwards[player] = nil
	respawnNotices[player] = nil
	FishingCreatures.ForgetCatches(player)
	nextTraits[player] = nil
	tapped[player] = nil
	planted[player] = nil
	meterSessions[player] = nil
	lastMeterRequest[player] = nil
	cinematic[player] = nil
	Local.ClearStreamFoci(player)
end

function Local.Hook(player: Player)
	player.CharacterRemoving:Connect(function(character)
		local tap = tapped[player]
		tapped[player] = nil
		local pending = pendingAwards[player]
		if pending and pending.attempt.character == character then
			pending.reset = true
		elseif not pending and tap and tap.character == character and tap.key and os.clock() - tap.at <= TAP_WINDOW
			and (not tap.lucky or RainbowWorms.Consume(player))
		then
			Local.QueueCatch(player, tap, tap.key, nil, tap.at + FishingMeter.ResultHold + MIN_CATCH_DELAY)
		end
		plotReturns[player] = nil
		Local.ClearStreamFoci(player)
		Local.SetCasting(player, false)
		Local.SetPlanted(player, false)
	end)
	player.CharacterAdded:Connect(function()
		task.defer(function()
			Local.RestoreInventory(player)
			if respawnNotices[player] then
				respawnNotices[player] = nil
				Notifications.Send(player, "Notice", RESPAWN_NOTICE)
			end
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
	if not allowRequest(player) then
		return
	end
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

function Shared.ConsumePlotReturn(player: Player, requestId: unknown): boolean
	local result = plotReturns[player]
	if not result or result.character ~= player.Character or result.requestId ~= requestId
		or os.clock() < result.returnAt then
		return false
	end
	plotReturns[player] = nil
	return true
end

-- Used by Plots when moving creatures between Satchel and the plot.
Shared.SyncCreatureTool = Local.SyncCreatureTool
Shared.CountOf = Local.CountOf

return Shared
