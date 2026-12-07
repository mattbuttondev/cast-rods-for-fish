--[[
	PurchaseSounds (client)
	Plays the Purchase sound (Scripts/UiSounds) whenever a Robux purchase prompt finishes with a
	purchase: developer products (donations, rainbow worms, 2x offline claim, shop packs) and
	game passes. Money purchases play it where they happen (Fishing Shop baits and rods, OfflineEarnings claim,
	PlotUpgradeSign upgrades).
]]

local PurchaseSounds = {}

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiSounds = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("UiSounds"))

function PurchaseSounds.OnStart()
	local player = Players.LocalPlayer
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, _productId: number, isPurchased: boolean)
		if userId == player.UserId and isPurchased then
			UiSounds.Play("Purchase")
		end
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(who: Player, _passId: number, wasPurchased: boolean)
		if who == player and wasPurchased then
			UiSounds.Play("Purchase")
		end
	end)
end

return PurchaseSounds
