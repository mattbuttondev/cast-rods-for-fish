--[[
	Variants
	Every catch rolls a mutation and a size, independently, on the server
	(Scripts/CreatureVariants). Chances are percentages and each list sums to 100.

	Money (income and sell price), as in Throw Food For Animals: base x mutation multiplier x
	size multiplier ^ MoneySizeExponent (1.8), rounded to a whole number. So BIG pays x2.07,
	HUGE x8.9, INFINITE x712+, and a Ruby HUGE x89.
	Size also grows the model (plot, catch cutscene), by a gentler visual multiplier:
	size multiplier ^ VisualExponent (BIG x1.22, HUGE x1.84, COSMIC x5.06, INFINITE x6.2+),
	the size counting only up to VisualMaxMultiplier so the biggest tiers still fit the game.
	A mutation recolours the whole model toward Color (Rainbow: bands of every hue).
]]

local Shared = {}

Shared.Mutations = {
	{ Id = "None", Name = "", Chance = 79.5, Multiplier = 1 },
	{ Id = "Gold", Name = "Gold", Chance = 13, Multiplier = 1.5, Color = Color3.fromRGB(255, 196, 40) },
	{ Id = "Diamond", Name = "Diamond", Chance = 4, Multiplier = 3, Color = Color3.fromRGB(120, 225, 255) },
	{ Id = "Emerald", Name = "Emerald", Chance = 2, Multiplier = 5, Color = Color3.fromRGB(40, 205, 95) },
	{ Id = "Ruby", Name = "Ruby", Chance = 1, Multiplier = 10, Color = Color3.fromRGB(225, 30, 60) },
	{ Id = "Rainbow", Name = "Rainbow", Chance = 0.5, Multiplier = 20, Rainbow = true },
}

Shared.Sizes = {
	{ Id = "Normal", Name = "", Chance = 80, Multiplier = 1 },
	{ Id = "Big", Name = "BIG", Chance = 15, Multiplier = 1.5 },
	{ Id = "Large", Name = "LARGE", Chance = 3.5, Multiplier = 2.25 },
	{ Id = "Huge", Name = "HUGE", Chance = 0.975, Multiplier = 3.38 },
	{ Id = "Colossal", Name = "COLOSSAL", Chance = 0.315, Multiplier = 5.06 },
	{ Id = "Gigantic", Name = "GIGANTIC", Chance = 0.126, Multiplier = 7.59 },
	{ Id = "Titanic", Name = "TITANIC", Chance = 0.0504, Multiplier = 11.39 },
	{ Id = "Monstrous", Name = "MONSTROUS", Chance = 0.02016, Multiplier = 17.09 },
	{ Id = "Cosmic", Name = "COSMIC", Chance = 0.008064, Multiplier = 25.63 },
	-- "x38.44 or bigger": after the 9th size-up it keeps rolling, each further size-up
	-- (x InfiniteStep) InfiniteStepChance likely, stopping at the first miss or at
	-- InfiniteMaxSteps size-ups in all (as in Throw Food For Animals: 40% each, up to 40).
	{ Id = "Infinite", Name = "INFINITE", Chance = 0.005376, Multiplier = 38.44, OpenEnded = true },
}

-- Catch-reveal tiers, ordered by the displayed "1 in N" number.
Shared.RevealTiers = {
	{ MinOdds = 20, Label = "LUCKY!", Color = Color3.fromRGB(126, 236, 72) },
	{ MinOdds = 50, Label = "SUPER LUCKY!", Color = Color3.fromRGB(90, 186, 255) },
	{ MinOdds = 100, Label = "INSANE LUCK!", Color = Color3.fromRGB(196, 128, 255) },
	{ MinOdds = 500, Label = "LEGENDARY LUCK!!", Color = Color3.fromRGB(255, 196, 72) },
	{ MinOdds = 5000, Label = "GODLY LUCK!!!", Color = Color3.fromRGB(255, 90, 70) },
	{ MinOdds = 100000, Label = "IMPOSSIBLE!!!", Color = Color3.fromRGB(255, 55, 90) },
}

function Shared.RevealTier(odds: number): number
	for index = #Shared.RevealTiers, 1, -1 do
		if odds >= Shared.RevealTiers[index].MinOdds then
			return index
		end
	end
	return 0
end

Shared.MoneySizeExponent = 1.8

-- Free repeat upgrade (MainFrame.SuperLuckyCastDetailsFrame): on a normal cast (not a rainbow
-- worm throw), if the catch would be an exact repeat of your previous catch (same animal,
-- mutation and size), it becomes the next animal up in that stage's Index (same mutation and
-- size), or, for the stage's top animal, the same animal one size up
-- (FishingCreatures.RepeatUpgrade). RepeatUpgradeChance = how often that happens (1 = always).
Shared.RepeatUpgradeChance = 1
Shared.VisualExponent = 0.5
Shared.VisualMaxMultiplier = 150 -- sizes past this look no bigger (money still counts them)

Shared.InfiniteStep = 1.5
Shared.InfiniteStepChance = 0.4
Shared.InfiniteBaseSteps = 9 -- size-ups INFINITE starts at (1.5^9 = x38.44)
Shared.InfiniteMaxSteps = 40
Shared.InfiniteMax = Shared.InfiniteStep ^ Shared.InfiniteMaxSteps -- largest multiplier a key may carry

Shared.MutationById = {}
for _, entry in Shared.Mutations do
	Shared.MutationById[entry.Id] = entry
end
Shared.SizeById = {}
for _, entry in Shared.Sizes do
	Shared.SizeById[entry.Id] = entry
end

return Shared
