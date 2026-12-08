--[[
	TrainingZones
	Per-plot training ponds. Visuals are authored TrainingZone models on the pads
	(ZoneTier 1..MaxTier); harvested into ServerStorage templates at runtime. Catalog and XP
	rates live here. Zone tier is separate from the plot fence tier (Configs.Plots).

	XP and prices match the pull-up bars of Throw Food For Animals, tier for tier (Wooden Bar =
	tier 1): a tick every 0.5 s (120 a minute) worth 1 XP at tier 1, doubling every tier, and the
	bar prices ($1, $50, $2K, $12K, $100K ...).

	With the same XP curve and lane as that game (Configs.Stages PowerStart / PowerLength), a zone
	tier trains exactly like the bar of the same number. Zones are themed for the stage you train
	in while using them, matching the bars' "good until" areas one stage on (Wooden Bar = good
	until Savanna, used in Forest), so stage 5 gets three tiers like their Chrome / Obsidian / Aqua
	Neon bars:
		1 Fishing Pond
		2 River Valley, 3 Grand River Valley
		4 Tropical Ocean, 5 Grand Tropical Ocean
		6 Coral Reef, 7 Grand Coral Reef
		8 Murky Swamp, 9 Grand Murky Swamp, 10 Mega Murky Swamp
		11 Frozen Tundra, 12 Grand Frozen Tundra
		13 Volcanic Waters, 14 Grand Volcanic Waters
		15 Prehistoric World, 16 Grand Prehistoric World
		17 Ancient Atlantis, 18 Grand Ancient Atlantis
		19 The Abyss, 20 Grand Abyss
		21 Lunar Lagoon, 22 Grand Lunar Lagoon
		23 Future Falls, 24 Grand Future Falls
	Grand / Mega zones keep the stage's colours with more and bigger stage props.
	Tiers 21-24 go past the bar list we copied: their prices carry on its ~6-7x step.
	Zone models: five sit on the plots' pads (ZoneTier 1, 4, 11, 13, 17); the rest are in
	ServerStorage.ExtraTrainingZones (ZoneTier + BaseOffset attributes). Plots.EnsureZoneTemplates
	collects both.
]]

local Shared = {}

Shared.MaxTier = 24
-- Tier 0 = no zone yet: the plot shows only the zone's dashed outline (no pond, no pad) until
-- the first zone is bought for UnlockCost from the zone's upgrade button.
Shared.DefaultTier = 0
Shared.UnlockCost = 1

-- XP while standing on your training pad: XpAmount every XpInterval seconds at tier 1, and
-- XpMultiplierPerTier times more for each tier above that (1, 2, 4, 8, 16 ...), like the bars.
Shared.XpAmount = 1
Shared.XpInterval = 0.5
Shared.XpMultiplierPerTier = 2

-- Leave time for a retry before Roblox's 20-minute idle disconnect.
Shared.IdleTransferAfter = 18 * 60
Shared.ResumedPadSession = 0

-- While training, DoubleTapButton appears every BonusDelayMin..BonusDelayMax seconds and
-- times out after BonusShowTime seconds, flashing for the last BonusFlashTime seconds.
-- Tapping it awards BonusTicks training ticks at once and shows that award in purple.
-- The server enforces BonusMinGap as the minimum wait before opening another prompt.
Shared.BonusDelayMin = 4
Shared.BonusDelayMax = 6
Shared.BonusShowTime = 7
Shared.BonusFlashTime = 2.5
Shared.BonusTicks = 2
Shared.BonusMinGap = 2.5

-- Money to upgrade the zone FROM tier N to N+1 (zone UpgradeSign beside the training zone).
-- Tier 0 -> 1 (buying the first zone) is UnlockCost above. Entry N = the price of bar N + 1.
Shared.UpgradeCosts = {
	50, -- -> 2 Steel
	2e3, -- -> 3 Gold
	12e3, -- -> 4 Cyan
	100e3, -- -> 5 Violet
	600e3, -- -> 6 Ruby
	6e6, -- -> 7 Amber
	38e6, -- -> 8 Chrome
	320e6, -- -> 9 Obsidian
	2e9, -- -> 10 Aqua Neon
	15e9, -- -> 11 Pink Neon
	90e9, -- -> 12 Lime Neon
	680e9, -- -> 13 Solar
	4.2e12, -- -> 14 Frost
	28e12, -- -> 15 Magenta
	170e12, -- -> 16 Crimson
	1.2e15, -- -> 17 Emerald
	7e15, -- -> 18 Sapphire
	50e15, -- -> 19 Amethyst
	300e15, -- -> 20 Inferno
	2e18, -- -> 21 Lunar Lagoon
	13e18, -- -> 22 Grand Lunar Lagoon
	90e18, -- -> 23 Future Falls
	600e18, -- -> 24 Grand Future Falls
}

-- Tier -> display name (matches authored Theme on the zone models).
Shared.List = {
	{ Tier = 1, Id = "FishingPond", DisplayName = "Fishing Pond" },
	{ Tier = 2, Id = "RiverValley", DisplayName = "River Valley" },
	{ Tier = 3, Id = "GrandRiverValley", DisplayName = "Grand River Valley" },
	{ Tier = 4, Id = "TropicalOcean", DisplayName = "Tropical Ocean" },
	{ Tier = 5, Id = "GrandTropicalOcean", DisplayName = "Grand Tropical Ocean" },
	{ Tier = 6, Id = "CoralReef", DisplayName = "Coral Reef" },
	{ Tier = 7, Id = "GrandCoralReef", DisplayName = "Grand Coral Reef" },
	{ Tier = 8, Id = "MurkySwamp", DisplayName = "Murky Swamp" },
	{ Tier = 9, Id = "GrandMurkySwamp", DisplayName = "Grand Murky Swamp" },
	{ Tier = 10, Id = "MegaMurkySwamp", DisplayName = "Mega Murky Swamp" },
	{ Tier = 11, Id = "FrozenTundra", DisplayName = "Frozen Tundra" },
	{ Tier = 12, Id = "GrandFrozenTundra", DisplayName = "Grand Frozen Tundra" },
	{ Tier = 13, Id = "VolcanicWaters", DisplayName = "Volcanic Waters" },
	{ Tier = 14, Id = "GrandVolcanicWaters", DisplayName = "Grand Volcanic Waters" },
	{ Tier = 15, Id = "PrehistoricWorld", DisplayName = "Prehistoric World" },
	{ Tier = 16, Id = "GrandPrehistoricWorld", DisplayName = "Grand Prehistoric World" },
	{ Tier = 17, Id = "AncientAtlantis", DisplayName = "Ancient Atlantis" },
	{ Tier = 18, Id = "GrandAncientAtlantis", DisplayName = "Grand Ancient Atlantis" },
	{ Tier = 19, Id = "TheAbyss", DisplayName = "The Abyss" },
	{ Tier = 20, Id = "GrandAbyss", DisplayName = "Grand Abyss" },
	{ Tier = 21, Id = "LunarLagoon", DisplayName = "Lunar Lagoon" },
	{ Tier = 22, Id = "GrandLunarLagoon", DisplayName = "Grand Lunar Lagoon" },
	{ Tier = 23, Id = "FutureFalls", DisplayName = "Future Falls" },
	{ Tier = 24, Id = "GrandFutureFalls", DisplayName = "Grand Future Falls" },
}

Shared.ByTier = {}
Shared.ById = {}
for index, entry in Shared.List do
	entry.Order = index
	Shared.ByTier[entry.Tier] = entry
	Shared.ById[entry.Id] = entry
end

function Shared.ClampTier(tier: number): number
	return math.clamp(math.floor(tier), 0, Shared.MaxTier)
end

function Shared.Get(tier: any)
	if typeof(tier) ~= "number" then
		return nil
	end
	return Shared.ByTier[Shared.ClampTier(tier)]
end

-- XP per tick on a pad of this tier (0 with no zone).
function Shared.XpFor(tier: any): number
	local t = if typeof(tier) == "number" then Shared.ClampTier(tier) else Shared.DefaultTier
	if t < 1 then
		return 0
	end
	return Shared.XpAmount * Shared.XpMultiplierPerTier ^ (t - 1)
end

-- nil when already at max tier.
function Shared.UpgradeCost(tier: number): number?
	local t = Shared.ClampTier(tier)
	if t >= Shared.MaxTier then
		return nil
	end
	if t == 0 then
		return Shared.UnlockCost
	end
	return Shared.UpgradeCosts[t]
end

function Shared.DisplayName(tier: number): string
	local entry = Shared.Get(tier)
	return if entry then entry.DisplayName else `Tier {tier}`
end

return Shared
