--[[
	RainbowWorms config
	MainGui.TopRightFrame.RainbowWormPurchase (Controllers/RainbowWorms, Services/RainbowWorms).

	Players keep a stock of rainbow worms (Data.rainbowWorms). The button prepares a worm when
	they have enough; otherwise it prompts the Developer Product. The receipt adds a worm to
	stock and prepares it if the meter is open. The worm is spent when the player taps to cast.

	The boosted throw (MainFrame.SuperLuckyCastDetailsFrame describes it): the power meter locks at
	ForcedPower (+20, the top of the TAP TO CAST meter), and the caught animal's mutation and size
	are each rolled LuckRolls times with the best kept (FishingServer / CreatureVariants.Roll).
]]

local Shared = {}

-- Worms one use costs (shown in Price.UsePrice.Count).
Shared.UseCost = 1

-- Replicated Player attribute for a worm prepared on the current power meter.
Shared.ReadyAttribute = "RainbowWormReady"

-- Power meter result on the boosted throw.
Shared.ForcedPower = 20

-- Mutation and size rolls on the boosted throw (best of each is kept).
Shared.LuckRolls = 100

-- Developer Product that buys one rainbow worm. 0 = the button says it's coming soon.
Shared.ProductId = 3737319782

return Shared
