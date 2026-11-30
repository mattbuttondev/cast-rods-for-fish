--[[
	Donations config
	The donation cards in MainGui.MainFrame.SupportFrame (DonationsFrame.Packs.Donations).
	Each card's PurchaseButton prompts its Developer Product (Controllers/Donations); the receipt
	adds the Robux spent to Data.robuxDonated (Services/Donations), which gives the player the
	"Donator" overhead title (Configs.Titles).

	ProductId 0 = not set up yet: the button says donations are coming soon.
]]

local Shared = {}

Shared.Cards = {
	{ Card = "SmallCashCard", ProductId = 3737320198 },
	{ Card = "MediumCashCard", ProductId = 3737320267 },
	{ Card = "LargeCashCard", ProductId = 3737320412 },
}

return Shared
