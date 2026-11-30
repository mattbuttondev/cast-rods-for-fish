--[[
	Donations (client)
	The donation cards in MainGui.MainFrame.SupportFrame (DonationsFrame.Packs.Donations): each
	card's PurchaseButton (or a second press on the card, see Scripts/CardConfirm) prompts its
	Configs.Donations Developer Product. Services/Donations
	counts the Robux toward the "Donator" overhead title. Cards whose ProductId is still 0 say
	donations are coming soon. The authored Price labels are left as they are.
	DonationsFrame.SupportOverview.DonationFrame.Donated shows the Robux this player has
	donated (Data.robuxDonated): the Robux glyph, then the total with commas.
]]

local Shared = {}

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local MainGuiLayout = require(Scripts:WaitForChild("MainGuiLayout"))
local Notify = require(Scripts:WaitForChild("Notify"))
local CardConfirm = require(Scripts:WaitForChild("CardConfirm"))
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Donations"))
local Data = require(ReplicatedStorage:WaitForChild("Data"))
local NumberFormat = require(Scripts:WaitForChild("NumberFormat"))

function Shared.OnStart()
	local player = Players.LocalPlayer
	local mainGui = player:WaitForChild("PlayerGui"):WaitForChild("MainGui")
	local support = MainGuiLayout.Menu(mainGui, "SupportFrame")
	local donations = support and support:FindFirstChild("DonationsFrame", true)
	local cards = donations and donations:FindFirstChild("Donations", true)
	if not cards then
		warn("[Donations] SupportFrame is missing DonationsFrame.Packs.Donations")
		return
	end

	local overview = donations:FindFirstChild("SupportOverview", true)
	local donated = overview and overview:FindFirstChild("Donated", true)
	if donated and donated:IsA("TextLabel") then
		local function paint()
			local ok, value = pcall(function()
				return Data.client.robuxDonated()
			end)
			local total = if ok and typeof(value) == "number" and value == value then math.max(0, value) else 0
			-- Robux glyph (U+E002) first, as the label was authored.
			donated.Text = utf8.char(0xE002) .. NumberFormat.Commas(total)
		end
		paint()
		Data.client.robuxDonated.Changed(paint)
	else
		warn("[Donations] SupportFrame is missing SupportOverview.DonationFrame.Donated")
	end

	local prompting = false
	local function prompt(productId: number)
		if prompting then
			return
		end
		if productId == 0 then
			Notify.Notice("Donations are coming soon!")
			return
		end
		prompting = true
		MarketplaceService:PromptProductPurchase(player, productId)
	end
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number)
		if userId == player.UserId then
			prompting = false
		end
	end)

	-- PurchaseButton donates at once; pressing the card shows CLICK AGAIN TO DONATE! first.
	local confirm = CardConfirm.new(support)
	for _, entry in Config.Cards do
		local card = cards:FindFirstChild(entry.Card)
		if not (card and card:IsA("GuiButton")) then
			warn(`[Donations] no {entry.Card} card`)
			continue
		end
		confirm:Add(card, function()
			prompt(entry.ProductId)
		end)
	end
end

return Shared
