--[[
	SocialPrompts config (Controllers/SocialPrompts)
	Roblox's own "Favourite this experience?" and "Join group?" prompts, shown on a timer after
	joining. Times are seconds of play this session. Neither prompt shows during the tutorial
	(it waits until the tutorial is complete).
]]

local Shared = {}

-- Favourite prompt: first after FavoriteFirstDelay, then every FavoriteInterval. Stops once the
-- player has favourited the game.
Shared.FavoriteFirstDelay = 2 * 60
Shared.FavoriteInterval = 5 * 60

-- Join group prompt, once per session. Set to 8 minutes so it falls between the favourite
-- prompts (2, 7, 12 ...) and the offline earnings reminders (5, 10, 15 ...).
-- Skipped if the player is already in the group.
Shared.GroupDelay = 8 * 60

-- The group to join. 0 = the group that owns the game (game.CreatorId when it is
-- group-owned); with a user-owned game and 0 here, there is no group prompt.
Shared.GroupId = 0

return Shared
