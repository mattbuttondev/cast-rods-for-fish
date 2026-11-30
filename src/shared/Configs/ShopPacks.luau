--[[
	ShopPacks config
	The Robux packs in MainGui.MainFrame.ShopFrame (PacksFrame.Packs: Cash / Power / Worms).
	Each card's PurchaseButton prompts its Developer Product (Controllers/Shop); the receipt is
	granted by Services/Shop.

		Cash   Multiplier x the player's plot income ($/s, Plots.IncomeRate) at purchase time,
		       never less than Multiplier x MinCashRate. The card's Amount label shows the live
		       value.
		Power  TrainingMinutes of training XP on the player's own zone (Configs.TrainingZones:
		       XpFor(zone tier) every XpInterval s; tier 1 if they have no zone yet), awarded
		       through Leveling.AwardXp, but never more than MaxPower power: the XP stops at
		       the level that adds MaxPower (whole levels of Configs.Progression
		       PowerPerLevel). The card's Amount label shows the power it adds for the player
		       right now (MaxPower at most).
		Worms  Worms: added to Data.rainbowWorms.

	Card = the card's name inside its group folder (Group).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TrainingZones = require(script.Parent:WaitForChild("TrainingZones"))
local Progression = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Progression"))

local Shared = {}

-- $/s used for cash packs while the plot earns less than this (e.g. nothing placed yet).
Shared.MinCashRate = 200

Shared.Packs = {
	{ Group = "Cash", Card = "SmallCashCard", ProductId = 3737321562, Multiplier = 140 },
	{ Group = "Cash", Card = "MediumCashCard", ProductId = 3737321674, Multiplier = 900 },
	{ Group = "Cash", Card = "LargeCashCard", ProductId = 3737321851, Multiplier = 1800 },
	{ Group = "Cash", Card = "ExtraLargeCashCard", ProductId = 3737321939, Multiplier = 5400 },

	{ Group = "Power", Card = "SmallPowerCard", ProductId = 3737320750, TrainingMinutes = 5, MaxPower = 50 },
	{ Group = "Power", Card = "MediumPowerCard", ProductId = 3737320821, TrainingMinutes = 15, MaxPower = 150 },
	{ Group = "Power", Card = "LargePowerCard", ProductId = 3737320920, TrainingMinutes = 30, MaxPower = 300 },

	{ Group = "Worms", Card = "SmallWormCard", ProductId = 3737321083, Worms = 3 },
	{ Group = "Worms", Card = "MediumWormCard", ProductId = 3737321160, Worms = 10 },
	{ Group = "Worms", Card = "LargeWormCard", ProductId = 3737321239, Worms = 35 },
	{ Group = "Worms", Card = "ExtraLargeWormCard", ProductId = 3737321334, Worms = 60 },
}

-- Cash a pack pays for a plot earning `rate` $/s.
function Shared.CashFor(pack, rate: number): number
	local r = if typeof(rate) == "number" and rate == rate then rate else 0
	return math.floor((pack.Multiplier or 0) * math.max(r, Shared.MinCashRate))
end

-- XP a power pack gives a player whose training zone is `zoneTier`.
function Shared.XpFor(pack, zoneTier: number?): number
	local tier = if typeof(zoneTier) == "number" and zoneTier >= 1 then zoneTier else 1
	local interval = TrainingZones.XpInterval
	local ticks = (pack.TrainingMinutes or 0) * 60 / (if typeof(interval) == "number" and interval > 0 then interval else 0.5)
	return TrainingZones.XpFor(tier) * ticks
end

-- XP a power pack actually gives a player at `level` with `xp` banked: XpFor, capped at what
-- reaching MaxPower more power takes (that level exactly, leftover XP 0).
function Shared.CappedXpFor(pack, zoneTier: number?, level: number, xp: number): number
	local amount = Shared.XpFor(pack, zoneTier)
	if typeof(pack.MaxPower) ~= "number" then
		return amount
	end
	local levels = math.floor(pack.MaxPower / Progression.PowerPerLevel)
	local toCap = Progression:GetXPBetweenLevels(level, level + levels) - math.max(0, xp)
	return math.max(0, math.min(amount, toCap))
end

return Shared
