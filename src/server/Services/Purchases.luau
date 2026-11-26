--[[
	Purchases (server)
	The one MarketplaceService.ProcessReceipt for the game. Services register a handler per
	Developer Product id:

		Purchases.Register(productId, function(player, receipt): boolean
			-- grant it; return true once granted, false to have Roblox retry later
			-- (receipt is MarketplaceService's receipt table, e.g. receipt.CurrencySpent)
		end)

	A receipt for a player who isn't in the server, or with no handler, is left NotProcessedYet
	(Roblox retries it on their next join).
]]

local Shared = {}

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local handlers: { [number]: (Player, { [string]: any }) -> boolean } = {}

function Shared.Register(productId: number, handler: (Player, { [string]: any }) -> boolean)
	if handlers[productId] then
		warn(`[Purchases] product {productId} registered twice; keeping the latest`)
	end
	handlers[productId] = handler
end

local function processReceipt(receipt: { [string]: any }): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local handler = handlers[receipt.ProductId]
	if not (player and handler) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local ok, granted = pcall(handler, player, receipt)
	if not ok then
		warn(`[Purchases] product {receipt.ProductId} handler errored: {granted}`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return if granted == true
		then Enum.ProductPurchaseDecision.PurchaseGranted
		else Enum.ProductPurchaseDecision.NotProcessedYet
end

function Shared.OnStart()
	MarketplaceService.ProcessReceipt = processReceipt
end

return Shared
