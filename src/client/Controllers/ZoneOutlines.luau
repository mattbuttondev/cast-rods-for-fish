--[[
	ZoneOutlines (client)
	The dashed floor border around each training zone (TrainingZone.DashedOutline) marks where
	you can step in to train, which only works on your own plot. So on this client the border
	is shown only around the zone of the plot you own; every other zone's border is hidden
	locally. Re-checked twice a second, since zones are swapped when their tier changes and
	plots change owner.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local CHECK_EVERY = 0.5

function Local.PlotsFolder(): Instance?
	local world = Workspace:FindFirstChild("World")
	local lobby = world and world:FindFirstChild("Lobby")
	return lobby and lobby:FindFirstChild("Plots")
end

function Shared.OnStart()
	local player = Players.LocalPlayer
	while true do
		local plots = Local.PlotsFolder()
		if plots then
			for _, plot in plots:GetChildren() do
				local zone = plot:IsA("Model") and plot:FindFirstChild("TrainingZone")
				local outline = zone and zone:FindFirstChild("DashedOutline")
				if outline then
					local visible = plot:GetAttribute("OwnerUserId") == player.UserId
					local transparency = if visible then 0 else 1
					for _, part in outline:GetDescendants() do
						if part:IsA("BasePart") and part.Transparency ~= transparency then
							part.Transparency = transparency
						end
					end
				end
			end
		end
		task.wait(CHECK_EVERY)
	end
end

return Shared
