--[[
	Gamepasses config
	The pass cards in MainGui.MainFrame.ShopFrame (GamepassesFrame.Gamepasses.Gamepasses).
	Each card's PurchaseButton prompts its pass (Controllers/Shop); owners see its OwnedButton.
	Ownership is checked by Services/Gamepasses and shown to clients as the player attribute
	"Owns" .. key (e.g. OwnsDoubleCash).

		DoubleCash  CashMultiplier x plot income ($/s, Plots.PayIncome) and offline earnings
		DoubleXP    XpMultiplier x every XP award (Leveling.SetXpMultiplier), so power grows
		            twice as fast

	Badge = the MainGui HUD element (path below MainGui) shown only to owners.
	PassId 0 = not set up yet: the card says it's coming soon.
]]

local Shared = {}

Shared.Passes = {
	DoubleCash = {
		PassId = 2098555919,
		LeaderboardRobux = 90,
		Card = "DoubleCash",
		CashMultiplier = 2,
		Badge = { "BottomLeftFrame", "Stats", "Cash", "Content", "Multiplier" },
	},
	DoubleXP = {
		PassId = 2099527773,
		LeaderboardRobux = 135,
		Card = "DoubleXP",
		XpMultiplier = 2,
		Badge = { "BottomLeftFrame", "Stats", "Strength", "Content", "Multiplier" },
	},
}

local DOUBLE_CASH_COLOR = "#FFDC45"
Shared.DoubleCashSuffix = ` <font color="{DOUBLE_CASH_COLOR}">(x2)</font>`

function Shared.PaintCashIncome(label: TextLabel, rate: string, ownsDoubleCash: boolean)
	-- Use the template's green on the rate without tinting the yellow multiplier.
	local gradient = label:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Enabled = not ownsDoubleCash
	end
	label.RichText = ownsDoubleCash
	if ownsDoubleCash then
		local green = if gradient then gradient.Color.Keypoints[1].Value:ToHex() else "78E65A"
		label.Text = `<font color="#{green}">{rate}</font>` .. Shared.DoubleCashSuffix
	else
		label.Text = rate
	end
end

-- Player attribute the server sets to true once the player owns `key`.
function Shared.Attribute(key: string): string
	return "Owns" .. key
end

return Shared
