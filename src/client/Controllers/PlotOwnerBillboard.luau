--[[
	PlotOwnerBillboard (client)
	The server builds an "OwnerBillboard" (headshot, username, income) over every claimed plot,
	in white for everyone. On this client, the billboard over YOUR plot is restyled locally: a
	light yellow ring round the headshot and a light yellow gradient on the name
	(Configs.Plots.OwnerBillboard.SelfRing / SelfNameGradient). Other players' stay white.
	Re-checked every 0.5s, since the server rebuilds the billboard when a plot is claimed.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PlotsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Plots"))

local CHECK_EVERY = 0.5

function Local.Restyle(anchor: Instance)
	local style = PlotsConfig.OwnerBillboard
	local photo = anchor:FindFirstChild("Headshot", true)
	local ring = photo and photo:FindFirstChild("Ring")
	if ring and ring:IsA("UIStroke") then
		ring.Color = style.SelfRing
	end
	local name = anchor:FindFirstChild("Username", true)
	if name and name:IsA("TextLabel") and not name:FindFirstChild("SelfGradient") then
		local gradient = Instance.new("UIGradient")
		gradient.Name = "SelfGradient"
		gradient.Color = style.SelfNameGradient
		gradient.Rotation = 90
		gradient.Parent = name
	end
end

function Shared.OnStart()
	local player = Players.LocalPlayer
	while true do
		local world = Workspace:FindFirstChild("World")
		local lobby = world and world:FindFirstChild("Lobby")
		local plots = lobby and lobby:FindFirstChild("Plots")
		if plots then
			for _, plot in plots:GetChildren() do
				if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == player.UserId then
					local anchor = plot:FindFirstChild("OwnerBillboard")
					if anchor then
						Local.Restyle(anchor)
					end
				end
			end
		end
		task.wait(CHECK_EVERY)
	end
end

return Shared
