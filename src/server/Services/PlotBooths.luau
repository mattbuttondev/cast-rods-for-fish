--[[
	PlotBooths (server)
	Each lobby Plot model holds owner-only props authored in Studio (so they show in the
	Workspace while editing): the "Booth" market stall and the "UpgradeSign" sign post. On
	start the server moves them out of the Workspace into ReplicatedStorage (same world
	position), each with an ObjectValue "Plot" pointing back at its plot:
		Booth       -> ReplicatedStorage.PlotBooths        (client: PlotBooth controller)
		UpgradeSign     -> ReplicatedStorage.PlotUpgradeSigns      (client: PlotUpgradeSign controller)
		ZoneUpgradeSign -> ReplicatedStorage.PlotZoneUpgradeSigns  (client: PlotUpgradeSign controller)
	The client controllers copy their own plot's prop back into their local Workspace.
]]

local Local = {}
local Shared = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")

Local.Props = {
	{ child = "Booth", folder = "PlotBooths" },
	{ child = "UpgradeSign", folder = "PlotUpgradeSigns", noCollide = true },
	{ child = "ZoneUpgradeSign", folder = "PlotZoneUpgradeSigns" }, -- floor push-button, stand on it
}

function Local.IsPlotModel(instance: Instance): boolean
	return instance:IsA("Model") and (instance.Name == "Plot" or string.match(instance.Name, "^Plot%d+$") ~= nil)
end

function Local.DisableSignCollision(model: Model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
		end
	end
end

function Shared.OnStart()
	local plots = workspace:WaitForChild("World"):WaitForChild("Lobby"):WaitForChild("Plots")

	for _, prop in Local.Props do
		local folder = ReplicatedStorage:FindFirstChild(prop.folder)
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = prop.folder
		end

		for _, plot in plots:GetChildren() do
			if Local.IsPlotModel(plot) then
				local model = plot:FindFirstChild(prop.child)
				if model and model:IsA("Model") then
					if prop.noCollide then
						Local.DisableSignCollision(model)
					end
					local link = Instance.new("ObjectValue")
					link.Name = "Plot"
					link.Value = plot
					link.Parent = model
					model.Parent = folder
				end
			end
		end
		folder.Parent = ReplicatedStorage
	end
end

return Shared
