--[[
	Donations (server)
	Registers each Configs.Donations card's Developer Product with Services/Purchases. A receipt
	adds the Robux spent to Data.robuxDonated, which gives the "Donator" overhead title
	(Services/Overhead). Cards with ProductId 0 aren't set up yet and are skipped.
]]

local Shared = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Donations"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
local Purchases = require(script.Parent:WaitForChild("Purchases"))
local Notifications = require(script.Parent:WaitForChild("Notifications"))
local Overhead = require(script.Parent:WaitForChild("Overhead"))

-- Adds `robux` to the active player profile. Purchases saves the receipt and reward.
function Shared.Grant(player: Player, robux: number): boolean
	local data = Data.server[player]
	if not data then
		return false
	end
	local total = data.robuxDonated()
	total = if typeof(total) == "number" and total == total then total else 0
	data.robuxDonated(total + math.max(0, math.floor(robux)))
	task.defer(function()
		if player.Parent then
			Overhead.Refresh(player)
			Notifications.Send(player, "Success", "Thank you for supporting the game!", "None")
		end
	end)
	return true
end

function Shared.OnStart()
	for _, card in Config.Cards do
		if card.ProductId ~= 0 then
			Purchases.Register(card.ProductId, function(player, receipt)
				local spent = receipt and receipt.CurrencySpent
				-- Always counts as a donation, even if Roblox reports 0 spent (e.g. a test).
				local granted = Shared.Grant(player, if typeof(spent) == "number" and spent > 0 then spent else 1)
				local announcement = if granted and typeof(spent) == "number" and spent >= 0 and spent < math.huge
					then `donated {NumberFormat.Commas(spent)} Robux`
					else nil
				return granted, announcement
			end)
		end
	end
end

return Shared
