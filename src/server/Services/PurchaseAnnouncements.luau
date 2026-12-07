local Shared = {}

local MarketplaceService = game:GetService("MarketplaceService")
local ChatAnnouncements = require(script.Parent:WaitForChild("ChatAnnouncements"))

local function describePurchase(itemId: number, infoType: Enum.InfoType): string
	local ok, info = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, itemId, infoType)
	local name = if ok and typeof(info) == "table" then info.Name else nil
	if typeof(name) ~= "string" or #name > 200 or not name:find("%S") then
		name = if infoType == Enum.InfoType.GamePass then "a game pass" else "a developer product"
	end
	return "purchased " .. name:gsub("%c", " ")
end

function Shared.Broadcast(id: string, username: string, itemId: number, infoType: Enum.InfoType, announcement: string?)
	-- Marketplace requests can yield independently of purchase processing.
	task.defer(function()
		local action = announcement or describePurchase(itemId, infoType)
		ChatAnnouncements.Broadcast(`@{username} {action}!`, id)
	end)
end

return Shared
