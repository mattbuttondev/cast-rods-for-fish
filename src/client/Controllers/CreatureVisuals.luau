local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local FishingCreatures = require(ReplicatedStorage.Scripts.FishingCreatures)
local CreatureVariants = require(ReplicatedStorage.Scripts.CreatureVariants)
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local TAG = "CatchTool"
local watchers = {}
local Shared = {}

local function watchPreview(view: Instance)
	if view:IsA("ViewportFrame") then
		local id = view:GetAttribute("CreaturePreviewId")
		if typeof(id) == "string" then
			FishingCreatures.WatchIcon(view, id)
		end
	end
end

local function buildVisual(handle: BasePart, id: string): Model?
	local template = FishingCreatures.Template(id)
	if not template then
		return nil
	end
	local model = template:Clone()
	model.Name = "HeldCatch"
	FishingCreatures.ScaleToNormalSize(model, id)
	CreatureVariants.ApplyLook(model, id, true)
	FishingCreatures.FitToHold(model)
	model:PivotTo(handle.CFrame * FishingCreatures.HoldPivot(model, id))

	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = part
			weld.Parent = part
		elseif part:IsA("BaseScript") then
			part:Destroy()
		end
	end
	return model
end

local function watchTool(tool: Instance)
	if not tool:IsA("Tool") or watchers[tool] then
		return
	end
	local visual: Model?
	local shownHandle: BasePart?
	local queued = false
	local connections = {}

	local function clear()
		if visual then
			visual:Destroy()
			visual = nil
			shownHandle = nil
		end
	end

	local function refresh()
		queued = false
		local character = tool.Parent
		local handle = tool:FindFirstChild("Handle")
		local id = tool:GetAttribute("CreatureId")
		if not (character and character:IsA("Model") and Players:GetPlayerFromCharacter(character)
			and character:IsDescendantOf(workspace) and handle and handle:IsA("BasePart") and typeof(id) == "string") then
			clear()
			return
		end
		if visual and shownHandle == handle and visual:GetAttribute("CreatureId") == id then
			return
		end
		clear()
		visual = buildVisual(handle, id)
		if visual then
			shownHandle = handle
			visual:SetAttribute("CreatureId", id)
			visual.Parent = tool
		end
	end

	local function schedule()
		if not queued then
			queued = true
			task.defer(function()
				if watchers[tool] then
					refresh()
				end
			end)
		end
	end

	watchers[tool] = function()
		watchers[tool] = nil
		for _, connection in connections do
			connection:Disconnect()
		end
		clear()
	end
	connections[1] = tool.AncestryChanged:Connect(schedule)
	connections[2] = tool:GetAttributeChangedSignal("CreatureId"):Connect(schedule)
	local function handleChanged(child: Instance)
		if child.Name == "Handle" then
			schedule()
		end
	end
	connections[3] = tool.ChildAdded:Connect(handleChanged)
	connections[4] = tool.ChildRemoved:Connect(handleChanged)
	schedule()
end

function Shared.OnStart()
	playerGui.DescendantAdded:Connect(watchPreview)
	for _, instance in playerGui:GetDescendants() do
		watchPreview(instance)
	end

	CollectionService:GetInstanceAddedSignal(TAG):Connect(watchTool)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(tool)
		local stop = watchers[tool]
		if stop then
			stop()
		end
	end)
	for _, tool in CollectionService:GetTagged(TAG) do
		watchTool(tool)
	end
end

return Shared
