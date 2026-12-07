local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")

local CreatureThumbnails = require(ReplicatedStorage.Scripts.CreatureThumbnails)
local FishingCreatures = require(ReplicatedStorage.Scripts.FishingCreatures)
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Shared = {}

local function watchPreview(view: Instance)
	if view:IsA("ImageLabel") then
		local id = view:GetAttribute("CreaturePreviewId")
		if typeof(id) == "string" then
			CreatureThumbnails.Show(view, id)
		end
	end
end

local function complete(model: Instance): boolean
	if not model:IsA("Model") then
		return false
	end
	local count = model:GetAttribute("HeldGeometryCount")
	return typeof(count) == "number" and #model:GetDescendants() >= count
end

local function watchCache(cache: Instance)
	if cache.Name ~= FishingCreatures.HeldCacheName then
		return
	end
	local function preload(model: Instance)
		task.spawn(function()
			local deadline = os.clock() + 4
			while model.Parent == cache and not complete(model) and os.clock() < deadline do
				task.wait(0.1)
			end
			if model.Parent == cache and complete(model) then
				ContentProvider:PreloadAsync({ model })
			end
		end)
	end
	cache.ChildAdded:Connect(preload)
	for _, model in cache:GetChildren() do
		preload(model)
	end
end

local function watchHeldAppearance(tool: Tool): () -> ()
	local preview: Model?

	local function clearPreview()
		if preview then
			preview:Destroy()
			preview = nil
		end
	end

	local function refresh(child: Instance?)
		if child and child.Name ~= "Handle" and child.Name ~= "HeldCatch" then
			return
		end
		local live = tool:FindFirstChild("HeldCatch")
		if live and complete(live) then
			clearPreview()
			return
		end
		if preview or tool.Parent ~= player.Character then
			return
		end
		local cache = playerGui:FindFirstChild(FishingCreatures.HeldCacheName)
		local key = tool:GetAttribute("CreatureId")
		local warm = cache and typeof(key) == "string" and cache:FindFirstChild(key)
		local handle = tool:FindFirstChild("Handle")
		if warm and warm:IsA("Model") and complete(warm) and handle and handle:IsA("BasePart") then
			preview = warm:Clone()
			preview.Name = "HeldCatchPreview"
			FishingCreatures.AttachHeldModel(preview, handle)
			preview.Parent = tool
		end
	end

	local added = tool.ChildAdded:Connect(refresh)
	local descendantAdded = tool.DescendantAdded:Connect(function(descendant)
		if preview and descendant:IsA("BasePart") then
			local live = tool:FindFirstChild("HeldCatch")
			if live and descendant:IsDescendantOf(live) and complete(live) then
				clearPreview()
			end
		end
	end)
	refresh()

	return function()
		added:Disconnect()
		descendantAdded:Disconnect()
		clearPreview()
	end
end

local function watchEquippedCreature(remote: RemoteEvent)
	local characterConnections: { RBXScriptConnection } = {}
	local clearHeldAppearance: (() -> ())?

	local function watchCharacter(character: Model)
		if clearHeldAppearance then
			clearHeldAppearance()
			clearHeldAppearance = nil
		end
		for _, connection in characterConnections do
			connection:Disconnect()
		end
		table.clear(characterConnections)

		local lastHeld: Tool?
		local queued = false
		local function sync()
			queued = false
			if player.Character ~= character then
				return
			end
			local held = character:FindFirstChildOfClass("Tool")
			local creature = if held and held:HasTag("CatchTool") then held else nil
			if creature == lastHeld then
				return
			end
			local previous = lastHeld
			lastHeld = creature
			if clearHeldAppearance then
				clearHeldAppearance()
			end
			clearHeldAppearance = if creature then watchHeldAppearance(creature) else nil
			-- Fishing and training can put away a catch locally. The server ignores
			-- this request if that exact tool has already been put away there.
			if previous and not creature then
				remote:FireServer(character, previous, false)
			end
		end

		local function toolChanged(child: Instance)
			if child:IsA("Tool") and not queued then
				queued = true
				task.defer(sync)
			end
		end

		table.insert(characterConnections, character.ChildAdded:Connect(toolChanged))
		table.insert(characterConnections, character.ChildRemoved:Connect(toolChanged))
		sync()
	end

	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end
end

function Shared.OnStart()
	playerGui.ChildAdded:Connect(watchCache)
	for _, child in playerGui:GetChildren() do
		watchCache(child)
	end
	playerGui.DescendantAdded:Connect(watchPreview)
	for _, instance in playerGui:GetDescendants() do
		watchPreview(instance)
	end
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetHeldCreature") :: RemoteEvent
	watchEquippedCreature(remote)
end

return Shared
