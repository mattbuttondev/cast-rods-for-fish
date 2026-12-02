local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data")).server

local SAVE_INTERVAL = 10
local pending = {}

local Shared = {}

-- Routine mutations update the active profile immediately. ProfileStore also saves on session end.
function Shared.Request(player: Player)
	local profile = Data.Service:getProfile(player)
	if not profile or pending[profile] or not profile:IsActive() then
		return
	end

	pending[profile] = true
	task.delay(SAVE_INTERVAL, function()
		pending[profile] = nil
		if profile:IsActive() then
			profile:Save()
		end
	end)
end

return Shared
