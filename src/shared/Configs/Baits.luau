--[[
	Baits
	50 baits sold at your plot's booth, each rarer, pricier and luckier than the last. Bought
	once with money (kept forever); any bait you can afford can be bought at any time. One is
	equipped at a time: it hangs under the bobber when you cast and its Luck boosts the odds
	of rarer fish (FishingCreatures.Pick: a fish of rarity rank r gets Luck^(r / 5) times its
	weight, so Uncommon fish get a little and Mythic fish get the full multiplier).
	Models are built in code by Scripts/BaitModels (keyed by Id).

	Prices: free, then $1K growing x10 every 4 baits (to $1Qa for the 50th).
	Luck: x1 for the Earthworm growing evenly (geometrically) to x100 for the 50th.
]]

local Shared = {}

Shared.Default = "Worm"
Shared.MaxLuck = 100

-- Shop order: { Id, Name, Rarity }. Ids of the original six are kept so owned baits stay owned.
local ORDER = {
	{ "Worm", "Earthworm", "Common" },
	{ "Cricket", "Cricket", "Common" },
	{ "Mealworm", "Mealworm", "Common" },
	{ "RedWiggler", "Red Wiggler", "Common" },
	{ "Grasshopper", "Grasshopper", "Common" },
	{ "Shrimp", "Shrimp", "Common" },
	{ "Waxworm", "Waxworm", "Common" },
	{ "Beetle", "Beetle", "Common" },
	{ "Krill", "Krill", "Common" },
	{ "Minnow", "Minnow", "Common" },
	{ "Nightcrawler", "Nightcrawler", "Uncommon" },
	{ "Ladybug", "Ladybug", "Uncommon" },
	{ "Shiner", "Golden Shiner", "Uncommon" },
	{ "Squid", "Squid", "Uncommon" },
	{ "Firefly", "Firefly", "Uncommon" },
	{ "Prawn", "Tiger Prawn", "Uncommon" },
	{ "Leech", "Leech", "Uncommon" },
	{ "GoldenLure", "Golden Lure", "Uncommon" },
	{ "SilverSpoon", "Silver Spoon", "Uncommon" },
	{ "Dragonfly", "Dragonfly", "Rare" },
	{ "Sardine", "Sardine", "Rare" },
	{ "Crayfish", "Crayfish", "Rare" },
	{ "Spinner", "Spinner", "Rare" },
	{ "Bloodworm", "Bloodworm", "Rare" },
	{ "Goldfish", "Goldfish", "Rare" },
	{ "BabyOctopus", "Baby Octopus", "Rare" },
	{ "Jig", "Pink Jig", "Rare" },
	{ "Moth", "Moon Moth", "Rare" },
	{ "Clownfish", "Clownfish", "Epic" },
	{ "Crab", "Hermit Crab", "Epic" },
	{ "Bee", "Bumblebee", "Epic" },
	{ "GlowSquid", "Glow Squid", "Epic" },
	{ "RubyLure", "Ruby Lure", "Epic" },
	{ "Pufferfish", "Pufferfish", "Epic" },
	{ "Butterfly", "Butterfly", "Epic" },
	{ "EmeraldLure", "Emerald Lure", "Epic" },
	{ "LavaWorm", "Lava Worm", "Legendary" },
	{ "FrostWorm", "Frost Worm", "Legendary" },
	{ "SapphireLure", "Sapphire Lure", "Legendary" },
	{ "KrakenSquid", "Kraken Squid", "Legendary" },
	{ "PhoenixFeather", "Phoenix Feather", "Legendary" },
	{ "DiamondLure", "Diamond Lure", "Legendary" },
	{ "DragonScale", "Dragon Scale", "Legendary" },
	{ "AtlantisPearl", "Atlantis Pearl", "Mythic" },
	{ "RainbowLure", "Rainbow Lure", "Mythic" },
	{ "StarBait", "Star Bait", "Mythic" },
	{ "MoonBait", "Moon Bait", "Mythic" },
	{ "SunBait", "Sun Bait", "Mythic" },
	{ "VoidOrb", "Void Orb", "Secret" },
	{ "GalaxyLure", "Galaxy Lure", "Secret" },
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

-- Round to two significant figures (1_778 -> 1_800, 31_623 -> 32_000).
local function nice(x: number): number
	if x <= 0 then
		return 0
	end
	local magnitude = 10 ^ (math.floor(math.log10(x)) - 1)
	return math.floor(x / magnitude + 0.5) * magnitude
end

Shared.List = {}
local count = #ORDER
for index, row in ORDER do
	local price = if index == 1 then 0 else nice(1000 * 10 ^ ((index - 2) / 4))
	local luck = Shared.MaxLuck ^ ((index - 1) / (count - 1))
	table.insert(Shared.List, {
		Id = row[1],
		Name = row[2],
		Rarity = row[3],
		Price = price,
		Luck = math.floor(luck * 100 + 0.5) / 100,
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

-- Luck multiplier of a bait id (1 for unknown ids).
function Shared.LuckOf(id: any): number
	local bait = Shared.Get(id)
	return if bait then bait.Luck else 1
end

function Shared.RarityColor(rarity: string?): Color3
	return Shared.RarityColors[rarity or "Common"] or Shared.RarityColors.Common
end

return Shared
