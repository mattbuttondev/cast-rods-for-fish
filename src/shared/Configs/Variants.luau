--[[
	Variants
	Every catch rolls a mutation and a size, independently, on the server
	(Scripts/CreatureVariants). Chances are percentages and each list sums to 100.

	Money (income and sell price) = base x (mutation multiplier + size multiplier - 1),
	so a Ruby HUGE pays x(10 + 3.38 - 1) = x12.38.
	Size also grows the model (plot, catch cutscene), by a gentler visual multiplier:
	size multiplier ^ VisualExponent (BIG x1.22, HUGE x1.84, COSMIC x5.06, INFINITE x6.2+),
	so the biggest tiers still fit the game. Money always uses the full multiplier.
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
	-- "x38.44 or bigger": rolls 38.44 x 1.5^k, k drawn from an exponential with mean
	-- InfiniteMeanSteps (so ~13.5% of INFINITEs pass x57.66, ~1.8% pass x86.5), capped at
	-- InfiniteMax so a model can't grow without limit.
	{ Id = "Infinite", Name = "INFINITE", Chance = 0.005376, Multiplier = 38.44, OpenEnded = true },
}

Shared.VisualExponent = 0.5

Shared.InfiniteStep = 1.5
Shared.InfiniteMeanSteps = 0.5
Shared.InfiniteMax = 150

Shared.MutationById = {}
for _, entry in Shared.Mutations do
	Shared.MutationById[entry.Id] = entry
end
Shared.SizeById = {}
for _, entry in Shared.Sizes do
	Shared.SizeById[entry.Id] = entry
end

return Shared
