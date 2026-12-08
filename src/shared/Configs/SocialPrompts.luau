--[[
	SocialPrompts config (Controllers/SocialPrompts)
	Roblox's own "Favourite this experience?" and event RSVP prompts, timed from joining.
	The timed prompts wait until the tutorial is complete.
]]

local Shared = {}

-- Offer the Favourite prompt once per session, after 2 minutes.
Shared.FavoriteDelay = 2 * 60

-- Event prompt: standing in the blue floor zone of the lobby WoodenBillboard opens Roblox's
-- "Notify me" (RSVP) prompt for this experience event each time the player enters the zone.
-- Players already going get the error banner EventAlreadyFollowingText instead.
-- The id is the number at the end of the event's page URL on roblox.com
-- (…/events/<id>). "" = no event, no prompt.
Shared.EventId = "7074274632758592135"
Shared.EventAlreadyFollowingText = "You're already following this event!"
-- Offer the same RSVP once per session after 5 minutes if it hasn't already opened.
Shared.EventPromptDelay = 5 * 60

return Shared
