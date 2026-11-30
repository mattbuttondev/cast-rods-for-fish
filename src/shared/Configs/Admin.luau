--[[
	Admin config
	The admin panel (FishingClient's top-bar "Admin" icon: catch picker, plot/zone tiers, music)
	and the server remotes behind it (FishingServer catch picker, Plots SetPlotTier/SetZoneTier,
	FishingServer SetMusicEnabled) are for this one account only, in Studio and live alike.
	The client check only hides the UI; the server checks are what keep everyone else out.
]]

local Shared = {}

Shared.UserId = 11216452326

function Shared.IsAdmin(player: Player?): boolean
	return player ~= nil and player.UserId == Shared.UserId
end

return Shared
