-- A receipt is acknowledged once its reward and purchase ID are saved together.
local Shared = {}

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local SAVE_TIMEOUT = 10

-- Handlers update the active profile synchronously. Defer UI work until after receipt bookkeeping.
type GrantHandler = (Player, { [string]: any }) -> boolean
local handlers: { [number]: GrantHandler } = {}
local grantsInProgress = {}

function Shared.Register(productId: number, handler: GrantHandler)
	if handlers[productId] then
		warn(`[Purchases] product {productId} registered twice; keeping the latest`)
	end
	handlers[productId] = handler
end

local function containsReceipt(data, purchaseId: string): boolean
	local receipts = data.processedPurchaseReceipts
	local legacy = data.rainbowWormReceipts
	return (typeof(receipts) == "table" and receipts[purchaseId] == true)
		or (typeof(legacy) == "table" and legacy[purchaseId] == true)
end

local function processReceipt(receipt: { [string]: any }): Enum.ProductPurchaseDecision
	local retry = Enum.ProductPurchaseDecision.NotProcessedYet
	local grantedDecision = Enum.ProductPurchaseDecision.PurchaseGranted
	local purchaseId = receipt.PurchaseId
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local handler = handlers[receipt.ProductId]
	if not player or not handler or typeof(purchaseId) ~= "string" or purchaseId == "" then
		return retry
	end
	local profile = Data.server.Service:getProfile(player)
	if not Data.server[player] or not profile or not profile:IsActive() then
		return retry
	end
	if containsReceipt(profile.LastSavedData, purchaseId) then
		return grantedDecision
	end

	if not containsReceipt(profile.Data, purchaseId) then
		if grantsInProgress[purchaseId] then
			return retry
		end
		grantsInProgress[purchaseId] = true
		local ok, granted = pcall(handler, player, receipt)
		grantsInProgress[purchaseId] = nil
		if not ok then
			warn(`[Purchases] product {receipt.ProductId} handler errored: {granted}`)
			return retry
		end
		if granted ~= true then
			return retry
		end
		local receipts = profile.Data.processedPurchaseReceipts
		if typeof(receipts) ~= "table" then
			receipts = {}
			profile.Data.processedPurchaseReceipts = receipts
		end
		receipts[purchaseId] = true
	end

	profile:Save()
	local deadline = os.clock() + SAVE_TIMEOUT
	while not containsReceipt(profile.LastSavedData, purchaseId) and profile:IsActive() and os.clock() < deadline do
		task.wait(0.2)
	end
	return if containsReceipt(profile.LastSavedData, purchaseId) then grantedDecision else retry
end

function Shared.OnStart()
	MarketplaceService.ProcessReceipt = processReceipt
end

return Shared
