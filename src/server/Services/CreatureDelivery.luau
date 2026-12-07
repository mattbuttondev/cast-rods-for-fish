local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FishingCreatures = require(ReplicatedStorage.Scripts.FishingCreatures)
local Shared = {}
local TOOL_TAG = "CatchTool"
local tracked: { [Tool]: () -> () } = {}

function Shared.ClearCatch(player: Player)
	local gui = player:FindFirstChildOfClass("PlayerGui")
	local delivery = gui and gui:FindFirstChild(FishingCreatures.CatchDeliveryName)
	if delivery then
		delivery:Destroy()
	end
end

-- This copy goes only to the player whose cast the server accepted.
function Shared.PrepareCatch(player: Player, key: string)
	local gui = player:FindFirstChildOfClass("PlayerGui")
	local template = FishingCreatures.Template(key)
	if not gui or not template then
		return
	end
	Shared.ClearCatch(player)
	local delivery = Instance.new("Folder")
	delivery.Name = FishingCreatures.CatchDeliveryName
	local model = template:Clone()
	for _, instance in model:GetDescendants() do
		if instance:IsA("LuaSourceContainer") then
			instance:Destroy()
		end
	end
	model:SetAttribute("DeliverySize", #model:GetDescendants())
	model.Parent = delivery
	delivery.Parent = gui
	task.delay(45, function()
		if delivery.Parent then
			delivery:Destroy()
		end
	end)
end

local function getCache(player: Player): Folder?
	local gui = player:FindFirstChildOfClass("PlayerGui")
	local cache = gui and gui:FindFirstChild(FishingCreatures.HeldCacheName)
	return if cache and cache:IsA("Folder") then cache else nil
end

local function prepareHeldModel(key: string): Model?
	local template = FishingCreatures.Template(key)
	if not template then
		return nil
	end
	local model = template:Clone()
	model.Name = key
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("CreatureId", key)
	FishingCreatures.ScaleToNormalSize(model, key)
	FishingCreatures.ApplyLook(model, key, true)
	FishingCreatures.FitToHold(model)
	model:PivotTo(CFrame.identity)
	model:SetAttribute("HeldOffset", FishingCreatures.HoldPivot(model, key))
	for _, instance in model:GetDescendants() do
		if instance:IsA("BasePart") then
			instance.Anchored = false
			instance.CanCollide = false
			instance.CanQuery = false
			instance.CanTouch = false
			instance.Massless = true
		elseif instance:IsA("LuaSourceContainer") then
			instance:Destroy()
		end
	end
	model:SetAttribute("HeldGeometryCount", #model:GetDescendants())
	return model
end

local function buildHeldModel(player: Player, tool: Tool, handle: BasePart, key: string): Model?
	local cache = getCache(player)
	local ready = cache and cache:FindFirstChild(key)
	local model = if ready and ready:IsA("Model") then ready:Clone() else prepareHeldModel(key)
	if not model then
		return nil
	end
	model.Name = "HeldCatch"
	FishingCreatures.AttachHeldModel(model, handle)
	model.Parent = tool
	return model
end

local function watchTool(instance: Instance)
	if not instance:IsA("Tool") or tracked[instance] then
		return
	end
	local tool = instance
	local held: Model?
	local currentHandle: BasePart?
	local connections: { RBXScriptConnection } = {}

	local function removeVisual()
		if held then
			held:Destroy()
			held = nil
		end
		currentHandle = nil
	end

	local function refresh()
		local character = tool.Parent
		local handle = tool:FindFirstChild("Handle")
		local key = tool:GetAttribute("CreatureId")
		local player = if character and character:IsA("Model") then Players:GetPlayerFromCharacter(character) else nil
		if not (character and character:IsDescendantOf(workspace)
			and player and handle and handle:IsA("BasePart")
			and typeof(key) == "string")
		then
			removeVisual()
			return
		end
		if held and currentHandle == handle and held:GetAttribute("CreatureId") == key then
			return
		end
		removeVisual()
		currentHandle = handle
		held = buildHeldModel(player, tool, handle, key)
	end

	local function handleChanged(child: Instance)
		if child.Name == "Handle" then
			refresh()
		end
	end

	tracked[tool] = function()
		tracked[tool] = nil
		for _, connection in connections do
			connection:Disconnect()
		end
		removeVisual()
	end
	table.insert(connections, tool.AncestryChanged:Connect(refresh))
	table.insert(connections, tool:GetAttributeChangedSignal("CreatureId"):Connect(refresh))
	table.insert(connections, tool.ChildAdded:Connect(handleChanged))
	table.insert(connections, tool.ChildRemoved:Connect(handleChanged))
	refresh()
end

type EquipRequest = { character: Model, tool: Tool, equipped: boolean }
local pendingEquip: { [Player]: EquipRequest } = {}
local nextEquipAt: { [Player]: number } = {}

local function ownsTool(player: Player, character: Model, tool: Tool): boolean
	local backpack = player:FindFirstChildOfClass("Backpack")
	return tool.Parent == character or (backpack ~= nil and tool.Parent == backpack)
end

local MAX_WARM_TOOLS = 6
local MAX_WARM_DESCENDANTS = 850
local pendingWarm: { [Player]: { Tool } } = {}

local function updateWarmCache(player: Player, tools: { Tool })
	local gui = player:FindFirstChildOfClass("PlayerGui")
	local character = player.Character
	if not gui or not character then
		return
	end
	local cache = getCache(player)
	if not cache then
		cache = Instance.new("Folder")
		cache.Name = FishingCreatures.HeldCacheName
		cache.Parent = gui
	end

	local count = 0
	local wanted: { [string]: boolean } = {}
	for _, tool in tools do
		if not tool:HasTag(TOOL_TAG) or not ownsTool(player, character, tool) then
			continue
		end
		local key = tool:GetAttribute("CreatureId")
		if typeof(key) ~= "string" or wanted[key] then
			continue
		end
		local template = FishingCreatures.Template(key)
		if template then
			local size = #template:GetDescendants()
			if count + size <= MAX_WARM_DESCENDANTS then
				count += size
				wanted[key] = true
			end
		end
	end

	for _, model in cache:GetChildren() do
		if not wanted[model.Name] then
			model:Destroy()
		end
	end
	for key in wanted do
		if not cache:FindFirstChild(key) then
			local model = prepareHeldModel(key)
			if model then
				model.Parent = cache
			end
		end
	end
end

local function onWarmRequest(player: Player, selection: unknown)
	if typeof(selection) ~= "table" then
		return
	end
	local tools: { Tool } = {}
	for i = 1, MAX_WARM_TOOLS do
		local tool = selection[i]
		if typeof(tool) == "Instance" and tool:IsA("Tool") then
			table.insert(tools, tool)
		end
	end
	local queued = pendingWarm[player] ~= nil
	pendingWarm[player] = tools
	if not queued then
		task.delay(0.3, function()
			local latest = pendingWarm[player]
			pendingWarm[player] = nil
			if latest and player.Parent == Players then
				updateWarmCache(player, latest)
			end
		end)
	end
end

local function onEquipRequest(player: Player, character: unknown, tool: unknown, equipped: unknown)
	if typeof(character) ~= "Instance" or not character:IsA("Model") or character ~= player.Character
		or typeof(tool) ~= "Instance" or not tool:IsA("Tool") or not tool:HasTag(TOOL_TAG)
		or typeof(equipped) ~= "boolean" or not ownsTool(player, character, tool)
	then
		return
	end

	local alreadyQueued = pendingEquip[player] ~= nil
	pendingEquip[player] = { character = character, tool = tool, equipped = equipped }
	if alreadyQueued then
		return
	end

	-- Apply the first selection immediately. Coalesce rapid switching during the cooldown.
	local function apply()
		local request = pendingEquip[player]
		pendingEquip[player] = nil
		if not request or player.Parent ~= Players or player.Character ~= request.character
			or not ownsTool(player, request.character, request.tool) or not request.tool:HasTag(TOOL_TAG)
		then
			return
		end
		local humanoid = request.character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			return
		end
		nextEquipAt[player] = os.clock() + 0.08
		if request.equipped then
			if request.tool.Parent ~= request.character then
				humanoid:EquipTool(request.tool)
			end
		elseif request.tool.Parent == request.character then
			humanoid:UnequipTools()
		end
	end
	local delay = (nextEquipAt[player] or 0) - os.clock()
	if delay > 0 then
		task.delay(delay, apply)
	else
		apply()
	end
end

function Shared.OnStart()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetHeldCreature") :: RemoteEvent
	remote.OnServerEvent:Connect(onEquipRequest)
	local warmRemote = remote.Parent:WaitForChild("WarmHeldCreatures") :: RemoteEvent
	warmRemote.OnServerEvent:Connect(onWarmRequest)
	Players.PlayerRemoving:Connect(function(player)
		pendingWarm[player] = nil
		nextEquipAt[player] = nil
		pendingEquip[player] = nil
	end)
	CollectionService:GetInstanceAddedSignal(TOOL_TAG):Connect(watchTool)
	CollectionService:GetInstanceRemovedSignal(TOOL_TAG):Connect(function(instance)
		local stop = if instance:IsA("Tool") then tracked[instance] else nil
		if stop then
			stop()
		end
	end)
	for _, instance in CollectionService:GetTagged(TOOL_TAG) do
		watchTool(instance)
	end
end

return Shared
