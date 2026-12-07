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

-- Maximum quantity per player in one admin gift.
Shared.MaxGiftQuantity = 1000

function Shared.ValidateGiftQuantity(quantity: any): number?
	if typeof(quantity) == "number" and quantity >= 1 and quantity <= Shared.MaxGiftQuantity and quantity % 1 == 0 then
		return quantity
	end
	return nil
end

function Shared.GiftLabel(quantity: number): string
	return if quantity == 1 then "Rainbow Worm" else "Rainbow Worms"
end

-- Replicated Player attribute for a worm prepared on the current power meter.
Shared.ReadyAttribute = "RainbowWormReady"

-- Power meter result on the boosted throw.
Shared.ForcedPower = 20

-- On its own, a worm uses these rolls for mutation and size. With other luck active,
-- the combined value is the number of complete catches rolled.
Shared.LuckRolls = 100

function Shared.LuckWithBoost(globalLuck: number, rodBonus: number): number
	return Shared.LuckRolls + (if globalLuck > 1 then globalLuck else 0) + rodBonus
end

-- Developer Product that buys one rainbow worm. 0 = the button says it's coming soon.
Shared.ProductId = 3737319782

return Shared
