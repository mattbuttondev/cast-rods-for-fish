--[[
	PlotBooth (client)
	Shows the booth beside your own plot (across the walkway from the training zone). Booths
	are authored as a "Booth" model in each Plot in Studio; the server moves them into
	ReplicatedStorage.PlotBooths on start (each with an ObjectValue "Plot"), and this client
	copies its own plot's booth back into its local Workspace. Only the plot's owner sees it
	(and only they can bump into it).
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CHECK_EVERY = 0.5

function Local.OwnedPlot(player: Player): Model?
	local world = Workspace:FindFirstChild("World")
	local lobby = world and world:FindFirstChild("Lobby")
	local plots = lobby and lobby:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot
		end
	end
	return nil
end

function Local.BoothFor(folder: Folder, plot: Model): Model?
	for _, booth in folder:GetChildren() do
		local link = booth:FindFirstChild("Plot")
		if booth:IsA("Model") and link and link:IsA("ObjectValue") and link.Value == plot then
			return booth
		end
	end
	return nil
end

function Shared.OnStart()
	local player = Players.LocalPlayer
	local folder = ReplicatedStorage:WaitForChild("PlotBooths")

	local shown: Model? = nil
	local shownFor: Model? = nil
	while true do
		local plot = Local.OwnedPlot(player)
		if plot ~= shownFor or (shown and not shown.Parent) then
			if shown then
				shown:Destroy()
				shown = nil
			end
			shownFor = nil
			local source = plot and Local.BoothFor(folder, plot)
			if source then
				local copy = source:Clone()
				local link = copy:FindFirstChild("Plot")
				if link then
					link:Destroy()
				end
				copy.Name = "PlotBooth"
				copy.Parent = Workspace
				shown, shownFor = copy, plot
			end
		end
		task.wait(CHECK_EVERY)
	end
end

return Shared
