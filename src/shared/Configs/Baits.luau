--[[
	Baits
	50 baits sold at your plot's booth, bought once with money (kept forever); any bait you can
	afford can be bought at any time. One is equipped at a time: it hangs under the bobber when
	you cast. Models are built in code by Scripts/BaitModels (keyed by Id).

	What bites (same rule as the foods in Throw Food For Animals): every bait has a Level (its
	shop position, 1..50) and each stage is tuned for three levels in a row, overlapping with the
	next stage: stage s is made for levels 2s-1, 2s and 2s+1 (its 1st, 2nd and 3rd bait).
	Where the bobber lands in the stage sets the ranks those three aim at (Thirds), and nothing
	above the third's top rank (4, 6, 8) can bite. The aims are fitted to the published odds of
	the Forest foods per third (e.g. Carrot: Frog 56.9% front, Owl 60.5% middle, Kookaburra
	61.9% back), so the Earthworm brings a Pond rank 2 at the front, rank 4 in the middle and
	rank 5 at the back, the Mealworm rank 4 / 6 / 8.
	A bait from an earlier stage aims at rank 1; one made for a later stage does no better than
	that stage's last bait. FishingCreatures.Pick rolls rank r with weight
	exp(-(r - aim)^2 / (2 x Spread^2)), so odds fall off fast away from the aim; CatchWeight only
	says whether a creature is in the pool. Recent catches are less likely (RepeatPenalty).

	Prices: the Throw Food For Animals food prices, food for food (Free, $30, $150, $4K ...).
]]

local Shared = {}

Shared.Default = "Worm"

-- Levels a stage is tuned for (its first bait is level 2s - 1; three baits per stage, see Thirds).
Shared.LevelsPerStage = 2
-- How far either side of the aimed rank still bites (standard deviation, in ranks).
Shared.Spread = 0.65

-- Where the bobber lands inside a stage (as in Throw Food For Animals): { landed fraction of
-- the stage's length up to which this third applies, { ranks the stage's 1st / 2nd / 3rd bait
-- aim at }, highest rank that can bite } (ranks out of 8; scaled for stages with a different
-- count). An aim above the top rank piles the odds onto the top rank.
Shared.Thirds = {
	{ 1 / 3, { 2.25, 3.57, 4.62 }, 4 }, -- front third
	{ 2 / 3, { 4.11, 5.23, 6.5 }, 6 }, -- middle third
	{ math.huge, { 5, 6.68, 8.06 }, 8 }, -- back third
}

-- Your last catch is this many times less likely on the next roll, the one before it this many.
Shared.RepeatPenalty = { 200, 2.5 }

-- Price of bait N = food N in Throw Food For Animals.
local PRICES = {
	0, 30, 150, 4e3, 2e4, 2e5, 1e6, 1.2e7, 6e7, 6.5e8,
	3.2e9, 3e10, 1.5e11, 1.3e12, 6.8e12, 5.7e13, 1.5e15, 5e16, 1.2e17, 4e18,
	1.8e19, 1.2e20, 7e20, 4e21, 2.7e22, 1.8e23, 4.5e23, 1.4e24, 3.5e24, 2.5e27,
	2.8e28, 2.5e29, 7.5e32, 8.5e33, 7.5e34, 1.8e37, 2e38, 1.8e39, 1.2e42, 2e43,
	4e44, 9e45, 3e48, 5.8e49, 9e50, 1.2e52, 5e54, 1.7e56, 3.5e57, 3.1e58,
}

-- Shop order: { Id, Name, Rarity, ShopTier }. Ids of the original six are kept so owned baits stay owned.
-- Rarities and shop tiers follow the Throw Food For Animals food of the same number (3 Common, 3 Uncommon ... 5
-- Celestial, 6 Eternal, 3 Cosmic, 8 Supreme, 4 Sovereign).
local ORDER = {
	{ "Worm", "Earthworm", "Common", 1 },
	{ "Cricket", "Cricket", "Common", 1 },
	{ "Mealworm", "Mealworm", "Common", 1 },
	{ "RedWiggler", "Red Wiggler", "Uncommon", 2 },
	{ "Grasshopper", "Grasshopper", "Uncommon", 2 },
	{ "Shrimp", "Shrimp", "Uncommon", 3 },
	{ "Waxworm", "Waxworm", "Rare", 3 },
	{ "Beetle", "Beetle", "Rare", 4 },
	{ "Krill", "Krill", "Rare", 4 },
	{ "Minnow", "Minnow", "Epic", 5 },
	{ "Nightcrawler", "Nightcrawler", "Epic", 5 },
	{ "Ladybug", "Ladybug", "Epic", 6 },
	{ "Shiner", "Golden Shiner", "Legendary", 6 },
	{ "Squid", "Squid", "Legendary", 7 },
	{ "Firefly", "Firefly", "Legendary", 7 },
	{ "Prawn", "Tiger Prawn", "Mythic", 8 },
	{ "Leech", "Leech", "Mythic", 8 },
	{ "GoldenLure", "Golden Lure", "Mythic", 9 },
	{ "SilverSpoon", "Silver Spoon", "Secret", 9 },
	{ "Dragonfly", "Dragonfly", "Secret", 10 },
	{ "Sardine", "Sardine", "Secret", 10 },
	{ "Crayfish", "Crayfish", "Divine", 11 },
	{ "Spinner", "Spinner", "Divine", 11 },
	{ "Bloodworm", "Bloodworm", "Divine", 12 },
	{ "Goldfish", "Goldfish", "Celestial", 12 },
	{ "BabyOctopus", "Baby Octopus", "Celestial", 13 },
	{ "Jig", "Pink Jig", "Celestial", 13 },
	{ "Moth", "Moon Moth", "Celestial", 13 },
	{ "Clownfish", "Clownfish", "Celestial", 13 },
	{ "Crab", "Hermit Crab", "Eternal", 14 },
	{ "Bee", "Bumblebee", "Eternal", 14 },
	{ "GlowSquid", "Glow Squid", "Eternal", 14 },
	{ "RubyLure", "Ruby Lure", "Eternal", 15 },
	{ "Pufferfish", "Pufferfish", "Eternal", 15 },
	{ "Butterfly", "Butterfly", "Eternal", 15 },
	{ "EmeraldLure", "Emerald Lure", "Cosmic", 16 },
	{ "LavaWorm", "Lava Worm", "Cosmic", 16 },
	{ "FrostWorm", "Frost Worm", "Cosmic", 16 },
	{ "SapphireLure", "Sapphire Lure", "Supreme", 17 },
	{ "KrakenSquid", "Kraken Squid", "Supreme", 17 },
	{ "PhoenixFeather", "Phoenix Feather", "Supreme", 17 },
	{ "DiamondLure", "Diamond Lure", "Supreme", 17 },
	{ "DragonScale", "Dragon Scale", "Supreme", 18 },
	{ "AtlantisPearl", "Atlantis Pearl", "Supreme", 18 },
	{ "RainbowLure", "Rainbow Lure", "Supreme", 18 },
	{ "StarBait", "Star Bait", "Supreme", 18 },
	{ "MoonBait", "Moon Bait", "Sovereign", 19 },
	{ "SunBait", "Sun Bait", "Sovereign", 19 },
	{ "VoidOrb", "Void Orb", "Sovereign", 19 },
	{ "GalaxyLure", "Galaxy Lure", "Sovereign", 19 },
}

-- Name colours per rarity (same palette as the fish).
Shared.RarityColors = {
	Common = Color3.fromRGB(236, 240, 246),
	Uncommon = Color3.fromRGB(126, 220, 86),
	Rare = Color3.fromRGB(88, 176, 255),
	Epic = Color3.fromRGB(196, 120, 255),
	Legendary = Color3.fromRGB(255, 196, 72),
	Mythic = Color3.fromRGB(255, 84, 96),
	Secret = Color3.fromRGB(255, 96, 196),
}

Shared.List = {}
for index, row in ORDER do
	table.insert(Shared.List, {
		Id = row[1],
		Name = row[2],
		Rarity = row[3],
		ShopTier = row[4],
		Price = PRICES[index] or PRICES[#PRICES],
		Level = index,
		Order = index,
	})
end

Shared.ById = {}
for _, bait in Shared.List do
	Shared.ById[bait.Id] = bait
end

function Shared.Get(id: any)
	return if typeof(id) == "string" then Shared.ById[id] else nil
end

-- Level of a bait id (1 = the Earthworm, also for unknown ids).
function Shared.LevelOf(id: any): number
	local bait = Shared.Get(id)
	return if bait then bait.Level else 1
end

-- The third a landing `depth` (0 = front .. 1 = back; nil = back) falls in.
function Shared.ThirdAt(depth: number?)
	local d = if typeof(depth) == "number" then depth else 1
	for _, third in Shared.Thirds do
		if d < third[1] then
			return third
		end
	end
	return Shared.Thirds[#Shared.Thirds]
end

-- The Index rank (1 .. `count`, may be fractional) bait `id` aims at in stage `stage` when it
-- lands `depth` of the way in.
function Shared.AimRank(id: any, stage: number, count: number, depth: number?): number
	local first = Shared.LevelsPerStage * (stage - 1) + 1
	local level = Shared.LevelOf(id)
	if level < first then
		return 1
	end
	local aims = Shared.ThirdAt(depth)[2]
	local aim = aims[math.min(level - first + 1, #aims)] * math.max(count, 1) / 8
	return math.max(aim, 1)
end

-- Highest Index rank (1 .. `count`) a cast landing `depth` of the way into a stage can catch.
function Shared.RankCap(depth: number?, count: number): number
	return math.clamp(math.round(Shared.ThirdAt(depth)[3] * count / 8), 1, math.max(count, 1))
end

-- Relative chance of rank `rank` biting when the bait aims at `aim`.
function Shared.RankWeight(rank: number, aim: number): number
	local d = (rank - aim) / Shared.Spread
	return math.exp(-0.5 * d * d)
end

function Shared.RarityColor(rarity: string?): Color3
	return Shared.RarityColors[rarity or "Common"] or Shared.RarityColors.Common
end

return Shared
