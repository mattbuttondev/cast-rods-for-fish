--[[
	TrainingZones
	Per-plot training ponds. Visuals are authored TrainingZone models on the pads
	(ZoneTier 1..MaxTier); harvested into ServerStorage templates at runtime. Catalog and XP
	rates live here. Zone tier is separate from the plot fence tier (Configs.Plots).
]]

local Shared = {}

Shared.MaxTier = 5
-- Tier 0 = no zone yet: the plot shows only the zone's dashed outline (no pond, no pad) until
-- the first zone is bought for UnlockCost from the zone's upgrade button.
Shared.DefaultTier = 0
Shared.UnlockCost = 1

-- XP while standing on your training pad: XpAmount every XpInterval seconds at tier 1, and
-- XpMultiplierPerTier times more for each tier above that (1, 4, 16, 64, 256).
Shared.XpAmount = 1
Shared.XpInterval = 0.5
Shared.XpMultiplierPerTier = 4

-- Tap bonus (MainGui LevellingFrame.Zone.DoubleTapButton): while training, the button pops up
-- at a random spot every BonusDelayMin..BonusDelayMax seconds and times out after BonusShowTime
-- seconds, flashing for the last BonusFlashTime of them. Tapping it pays BonusTicks training
-- ticks of XP at once (XpFor(tier) * BonusTicks, before multipliers: 2 = the "x2").
-- The server refuses bonuses closer together than BonusMinGap seconds.
Shared.BonusDelayMin = 3
Shared.BonusDelayMax = 6
Shared.BonusShowTime = 7
Shared.BonusFlashTime = 2.5
Shared.BonusTicks = 2
Shared.BonusMinGap = 2.5

-- Money to upgrade the zone FROM tier N to N+1 (zone UpgradeSign beside the training zone).
-- Tier 0 -> 1 (buying the first zone) is UnlockCost above.
Shared.UpgradeCosts = {
	25e6,
	250e6,
	2.5e9,
	25e9,
}

-- Tier -> display name (matches authored Theme on the zone models).
Shared.List = {
	{ Tier = 1, Id = "FishingPond", DisplayName = "Fishing Pond" },
	{ Tier = 2, Id = "TropicalOcean", DisplayName = "Tropical Ocean" },
	{ Tier = 3, Id = "FrozenTundra", DisplayName = "Frozen Tundra" },
	{ Tier = 4, Id = "VolcanicWaters", DisplayName = "Volcanic Waters" },
	{ Tier = 5, Id = "AncientAtlantis", DisplayName = "Ancient Atlantis" },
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
