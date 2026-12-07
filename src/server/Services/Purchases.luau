-- A receipt is acknowledged once its reward and purchase ID are saved together.
local Shared = {}

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local PurchaseAnnouncements = require(script.Parent:WaitForChild("PurchaseAnnouncements"))
local SAVE_TIMEOUT = 10

-- Handlers update the active profile synchronously. Defer UI work until after receipt bookkeeping.
-- The optional second return describes the reward for the chat announcement.
type GrantHandler = (Player, { [string]: any }) -> (boolean, string?)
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
		local ok, granted, announcement = pcall(handler, player, receipt)
		grantsInProgress[purchaseId] = nil
		if not ok then
			warn(`[Purchases] product {receipt.ProductId} handler errored: {granted}`)
			return retry
		end
		if granted ~= true then
			return retry
		end
		-- Use the actual developer-product charge, including a donation's receipt.
		local spent = receipt.CurrencySpent
		if typeof(spent) == "number" and spent > 0 and spent < math.huge then
			profile.Data.robuxSpent += math.floor(spent)
		end
		local receipts = profile.Data.processedPurchaseReceipts
		if typeof(receipts) ~= "table" then
			receipts = {}
			profile.Data.processedPurchaseReceipts = receipts
		end
		receipts[purchaseId] = true

		-- Only a newly granted receipt registers an announcement, even if Roblox retries it
		-- or the save completes after this callback has timed out.
		local connection
		connection = profile.OnAfterSave:Connect(function(savedData)
			if connection and containsReceipt(savedData, purchaseId) then
				connection:Disconnect()
				connection = nil
				PurchaseAnnouncements.Broadcast(
					`product:{purchaseId}`, player.Name, receipt.ProductId, Enum.InfoType.Product, announcement
				)
			end
		end)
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
