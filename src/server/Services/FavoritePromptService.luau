local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data")).server
local RateLimit = require(script.Parent.Parent.Utils.RateLimit)
local allowRequest = RateLimit.new(2, 5)

local Shared = {}

function Shared.OnStart()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = "MarkGameFavorited"
	remote.OnServerEvent:Connect(function(player: Player)
		-- This client report only suppresses reminders for the sender.
		local data = Data[player]
		if data and player.Parent == Players and allowRequest(player) and data.gameFavorited() ~= true then
			data.gameFavorited(true)
		end
	end)
	remote.Parent = remotes
end

return Shared
