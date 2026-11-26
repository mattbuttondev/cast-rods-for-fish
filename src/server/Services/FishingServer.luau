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
local Notifications = require(script.Parent:WaitForChild("Notifications"))
local RainbowWorms = require(script.Parent:WaitForChild("RainbowWorms"))
local RainbowWormsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RainbowWorms"))
local BaitsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Baits"))
local castRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CastRod")

-- Server-side only. A real cast is busy for much longer than this; the gap stops a
-- remote from firing Cast again the moment the last one was accepted.
local COOLDOWN = 3
-- A catch can't be claimed in the same breath as the cast. Honest clients send it
-- only after the bobber lands and the catch plays out.
local MIN_CATCH_DELAY = 2
local CAST_DISTANCE_SLACK = 30 -- casts may land up to the player's best cast (power + full meter) plus this
local ZONE_MARGIN = 4 -- extra leeway for latency
-- Inside StreamingTargetRadius (1024) so neighboring foci overlap and the route stays loaded.
local FOCUS_SPACING = 600

local lastCast: { [Player]: number } = {}
local lineOut: { [Player]: boolean } = {} -- cast landed and nothing caught yet
local castStage: { [Player]: number } = {} -- stage the current cast landed in
-- Mutation + size (CreatureVariants.Roll) for the player's next catch. Rolled when a cast is
-- accepted and only replaced once a catch uses it, so reeling in early can't reroll it.
local nextTraits: { [Player]: any } = {}
-- Creature the client's catch cutscene picked for the line that's out (Remotes.CastRod "Hook").
local hooked: { [Player]: string } = {}
-- Power bar finished (tapped), before its cast arrives (the rating shows first): when, and the
-- stage that throw reaches. A death / reset in that gap still gets the catch.
local tapped: { [Player]: { at: number, stage: number } } = {}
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

-- Admin panel catches from any stage: in Studio, or the game's owner.
function Local.IsAdmin(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	end
	local ok, rank = pcall(player.GetRankInGroup, player, game.CreatorId)
	return ok and rank >= 255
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

	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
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

function Local.RecordCatch(player: Player, creatureId: string)
	local id = FishingCreatures.ResolveId(creatureId)
	if not id then
		return
	end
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
		return
	end
	local base = FishingCreatures.BaseId(id) :: string
	if data.index[base]() ~= true then
		data.index[base](true)
	end
	local count = Local.CountOf(data.inventory[id]()) + 1
	data.inventory[id](count)
	Local.SaveCatch(player)
	Local.SyncCreatureTool(player, id, count, true)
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
			Local.SyncCreatureTool(player, id, count)
			wrote = true
		end
	end
	if wrote then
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

function Local.Relay(sender: Player, ...)
	for _, other in Players:GetPlayers() do
		if other ~= sender then
			castRemote:FireClient(other, ...)
		end
	end
end

function Local.OnCastRequest(player: Player, action: unknown, data: unknown)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end

	if action == "Tap" then
		-- The power bar was tapped: remember the throw it makes (stage from the same distance
		-- the client's cast will fly).
		local power = data
		if typeof(power) ~= "number" or power ~= power or power < 0 or power > Progression.CastMeterMaxPower then
			return
		end
		if lineOut[player] or not FishingZones.GetZoneAt(root.Position, ZONE_MARGIN) then
			return
		end
		-- Same pace as casts.
		local now = os.clock()
		local last = math.max(lastCast[player] or -math.huge, tapped[player] and tapped[player].at or -math.huge)
		if now - last < COOLDOWN then
			return
		end
		-- A used rainbow worm is spent on this throw, which always gets the forced meter result.
		if RainbowWorms.Consume(player) then
			power = RainbowWormsConfig.ForcedPower
		end
		local data = Data.server[player]
		local chosen = data and data.throwPower()
		local distance = Progression:GetCastDistance(Leveling.GetLevel(player), power, if typeof(chosen) == "number" then chosen else nil)
		tapped[player] = { at = os.clock(), stage = FishingCreatures.StageAt(distance) }
	elseif action == "Cast" then
		local target = data
		if typeof(target) ~= "Vector3" or target ~= target then -- type + NaN check
			return
		end
		local now = os.clock()
		if lastCast[player] and now - lastCast[player] < COOLDOWN then
			return
		end
		local zone = FishingZones.GetZoneAt(root.Position, ZONE_MARGIN)
		if not zone then
			return
		end
		-- Same spot the client casts from: middle of the zone, on the water's edge.
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			local hip = humanoid.HipHeight + root.Size.Y / 2
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.CFrame = FishingZones.GetCastStand(zone, hip)
		end
		-- Casts fly base power + the meter's bonus (Progression:GetCastDistance).
		local maxDistance = Progression:GetCastDistance(Leveling.GetLevel(player), Progression.CastMeterMaxPower) + CAST_DISTANCE_SLACK
		local flat = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z).Magnitude
		if (target - root.Position).Magnitude > maxDistance then
			return
		end
		lastCast[player] = now
		lineOut[player] = true
		tapped[player] = nil -- the line is out now; that takes over
		castStage[player] = FishingCreatures.StageAt(flat)
		if not nextTraits[player] then
			nextTraits[player] = CreatureVariants.Roll()
		end
		-- Only the caster hears its roll (the reveal and the hooked creature show it).
		castRemote:FireClient(player, "Traits", player, nextTraits[player])
		Local.HoldRoute(player, root.Position, target)
		Local.Relay(player, "Cast", player, target)
	elseif action == "Catch" then
		-- One catch per cast, only a creature that exists, and not before the throw
		-- could have reached the water.
		-- The client names the creature; the mutation and size are the server's own roll.
		local id = if typeof(data) == "string" then FishingCreatures.BaseId(data) else nil
		local castAt = lastCast[player]
		if not lineOut[player] or not id or not castAt or os.clock() - castAt < MIN_CATCH_DELAY then
			return
		end
		-- Only creatures from the stage the bobber landed in (admins may pick any).
		if FishingCreatures.StageOf(id) ~= castStage[player] and not Local.IsAdmin(player) then
			return
		end
		lineOut[player] = nil
		hooked[player] = nil
		local key = CreatureVariants.Key(id, nextTraits[player])
		nextTraits[player] = nil
		Local.RecordCatch(player, key)
		Local.Relay(player, "Catch", player, key)
	elseif action == "Hook" then
		-- The cutscene picked what bites; kept in case the character is gone before "Catch".
		local id = if typeof(data) == "string" then FishingCreatures.BaseId(data) else nil
		if lineOut[player] and id and FishingCreatures.Exists(id)
			and (FishingCreatures.StageOf(id) == castStage[player] or Local.IsAdmin(player)) then
			hooked[player] = id
		end
	elseif action == "Reel" then
		lineOut[player] = nil
		hooked[player] = nil
		tapped[player] = nil
		Local.ClearStreamFoci(player)
		Local.Relay(player, "Reel", player)
	end
end

-- The character went away after the power bar was tapped (died, reset, respawned): the catch is
-- theirs anyway. Nothing is kept if they hadn't tapped yet. What bites is what the cutscene
-- picked, or, if it hadn't got that far, a roll the same way (the throw's stage and the equipped
-- bait's luck), with the cast's mutation + size roll.
function Local.KeepCatch(player: Player)
	local tap = tapped[player]
	tapped[player] = nil
	local stage: number?
	if lineOut[player] then
		stage = castStage[player]
	elseif tap and os.clock() - tap.at <= TAP_WINDOW then
		stage = tap.stage -- tapped, but died before the cast went out
	else
		return
	end
	lineOut[player] = nil
	local id = hooked[player]
	hooked[player] = nil
	if not id then
		local data = Data.server[player]
		local luck = BaitsConfig.LuckOf(data and data.equippedBait())
		id = FishingCreatures.Pick(luck, stage)
	end
	if not id then
		return
	end
	local key = CreatureVariants.Key(id, nextTraits[player] or CreatureVariants.Roll())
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
	nextTraits[player] = nil
	hooked[player] = nil
	tapped[player] = nil
	respawnCatch[player] = nil
	Local.ClearStreamFoci(player)
end

function Local.Hook(player: Player)
	player.CharacterRemoving:Connect(function()
		Local.KeepCatch(player)
		Local.ClearStreamFoci(player)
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
	if typeof(enabled) ~= "boolean" then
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
