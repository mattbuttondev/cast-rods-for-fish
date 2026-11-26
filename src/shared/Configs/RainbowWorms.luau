--[[
	RainbowWorms config
	MainGui.TopRightFrame.RainbowWormPurchase (Controllers/RainbowWorms, Services/RainbowWorms).

	Players keep a stock of rainbow worms (Data.rainbowWorms). The button USES one (UseCost) when
	they have enough; otherwise it prompts the Developer Product, whose receipt grants a worm and
	uses it straight away. A used worm boosts the player's next throw (Data.rainbowWormActive):
	until that throw is tapped, MainGui shows LuckClaimed in place of the button.

	The luck boost itself isn't in yet; for now the boosted throw's power meter always locks at
	ForcedPower (+20, the top of the TAP TO CAST meter).
]]

local Shared = {}

-- Worms one use costs (shown in Price.UsePrice.Count).
Shared.UseCost = 1

-- Power meter result on the boosted throw.
Shared.ForcedPower = 20

-- Developer Product that buys (and instantly uses) one rainbow worm. 0 = not set up yet: the
-- button says it's coming soon.
Shared.ProductId = 0

return Shared
