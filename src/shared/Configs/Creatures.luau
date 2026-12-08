--[[
	Creatures
	Catchable animals. Catalog data lives here; templates are in ServerStorage.Creatures, keyed by Id
	(model name = Id). MouthPoint and joint/swing setup stay on the model.

	Everything shares one catch pool. Stage (an index into Shared.Stages) says which stage a
	creature belongs to; the admin catch picker groups by it. Creatures from later stages sit
	at the rare end of their rarity's CatchWeight band and pay more, so a Stage 10 Common is
	still a Common but turns up less often than a Stage 1 one.

	Size is the species' base largest dimension in studs. NormalSize adds a small stage bonus.
	Size mutations (Configs.Variants) grow a creature from its normal size.

	How it's hauled out goes by its size (Configs.HaulStyles.SizeLadder). HaulStyle overrides
	that: vacuum for slimes, slugs and ghosts, magnet for metal ones.

	CatchWeight = 0 takes a creature out of the catch pool: it's never rolled and isn't in the
	admin picker, but keep its entry so copies players already own still work.

	Boss = true marks a stage's boss: a rare extra animal listed last in its stage's Index. It
	sits outside the bait's rank ladder (Configs.Baits), so the stage's other animals keep their
	odds; instead any cast that lands in the back third of its stage has a BossChance of it
	biting. Bosses: Fenrir (13), Powder Kong (14), Orochi (15), added 2026-12-08 one rarity above
	their stage's top animal, at twice its income. Stages 13-15 have 7 ranked animals + the boss
	(Storm Eagle, Ghost Albatross and Mandarin Duck were cut the same day).
]]

local Shared = {}

-- Stage names in world order. The stage list itself lives in Configs.Stages.
Shared.Stages = require(script.Parent:WaitForChild("Stages")).Names

-- By stage, in Index order (rarest last); creatures out of the pool after them.
-- Rarity and CatchWeight follow Configs.Rarities (CatchWeight rule). MoneyPerSecond of in-pool animals = the
-- Throw Food For Animals animal at the same area + Index rank (stage 1 rank 1 = Snail $1/s ... stage 10
-- rank 8 = Plesiosaur $6.2Qa/s); out-of-pool entries keep their old values.
Shared.List = {
	-- 1. Fishing Pond
	{ Id = "Tadpole", DisplayName = "Tadpole", Rarity = "Common", Stage = 1, Size = 3.5, CatchWeight = 1.58e+03, MoneyPerSecond = 1, TailPeriod = 0.7 },
	{ Id = "Lilyfin", DisplayName = "Lilyfin", Rarity = "Common", Stage = 1, Size = 3.5, CatchWeight = 1.12e+03, MoneyPerSecond = 2, TailPeriod = 0.85 },
	{ Id = "PebblebackSnail", DisplayName = "Snail", Rarity = "Common", Stage = 1, Size = 4, CatchWeight = 794, MoneyPerSecond = 3, TailPeriod = 1.4 },
	{ Id = "StreamSkipper", DisplayName = "Skipper", Rarity = "Uncommon", Stage = 1, Size = 4, CatchWeight = 708, MoneyPerSecond = 5, TailPeriod = 0.95 },
	{ Id = "PondCrystalAxolotl", DisplayName = "Axolotl", Rarity = "Uncommon", Stage = 1, Size = 4.75, CatchWeight = 501, MoneyPerSecond = 8, TailPeriod = 1 },
	{ Id = "LotusKoi", DisplayName = "Koi", Rarity = "Uncommon", Stage = 1, Size = 5.5, CatchWeight = 355, MoneyPerSecond = 12, TailPeriod = 1.1 },
	{ Id = "Mudbristle", DisplayName = "Mudbristle", Rarity = "Rare", Stage = 1, Size = 8, CatchWeight = 1.41, MoneyPerSecond = 18, TailPeriod = 1.05 },
	{ Id = "ElderMossback", DisplayName = "Mossback", Rarity = "Epic", Stage = 1, Size = 11, CatchWeight = 0.00355, MoneyPerSecond = 25, TailPeriod = 1.6 },
	{ Id = "Bubblebelly", DisplayName = "Bubblebelly", Rarity = "Common", Stage = 1, Size = 3.5, CatchWeight = 0, MoneyPerSecond = 6, TailPeriod = 0.75 }, -- out of the catch pool (was 1900)
	{ Id = "MossbackTurtle", DisplayName = "Turtle", Rarity = "Uncommon", Stage = 1, Size = 5.5, CatchWeight = 0, MoneyPerSecond = 30, TailPeriod = 1.3 }, -- out of the catch pool (was 820); not in the pond index

	-- 2. River Valley
	{ Id = "Ripplefin", DisplayName = "Ripplefin", Rarity = "Common", Stage = 2, Size = 4.5, CatchWeight = 1.33e+03, MoneyPerSecond = 40, TailPeriod = 0.95 },
	{ Id = "RockjawCrayfish", DisplayName = "Rockjaw", Rarity = "Common", Stage = 2, Size = 5, CatchWeight = 938, MoneyPerSecond = 80, TailPeriod = 0.85 },
	{ Id = "WaterfallOtter", DisplayName = "Otter", Rarity = "Uncommon", Stage = 2, Size = 7.5, CatchWeight = 584, MoneyPerSecond = 120, TailPeriod = 1.2 },
	{ Id = "RiverCapybara", DisplayName = "Capybara", Rarity = "Uncommon", Stage = 2, Size = 8, CatchWeight = 414, MoneyPerSecond = 200, TailPeriod = 0.95 },
	{ Id = "PondWaterSnake", DisplayName = "Watersnake", Rarity = "Uncommon", Stage = 2, Size = 9, CatchWeight = 293, MoneyPerSecond = 320, TailPeriod = 1 },
	{ Id = "RiverCrocodile", DisplayName = "Crocodile", Rarity = "Rare", Stage = 2, Size = 15, CatchWeight = 0.903, MoneyPerSecond = 480, TailPeriod = 1 },
	{ Id = "GiantRiverRay", DisplayName = "Giant Ray", Rarity = "Rare", Stage = 2, Size = 16, CatchWeight = 0.639, MoneyPerSecond = 720, TailPeriod = 1.45 },
	{ Id = "RiverBehemoth", DisplayName = "Behemoth", Rarity = "Epic", Stage = 2, Size = 25, CatchWeight = 0.00245, MoneyPerSecond = 1000, TailPeriod = 1.25 },
	{ Id = "RiverSalamander", DisplayName = "Salamander", Rarity = "Rare", Stage = 2, Size = 6, CatchWeight = 0, MoneyPerSecond = 200, TailPeriod = 1.05 }, -- out of the catch pool (was 0.903)
	{ Id = "RiverNarwhal", DisplayName = "River Narwhal", Rarity = "Epic", Stage = 2, Size = 18, CatchWeight = 0, MoneyPerSecond = 680, TailPeriod = 1.05 }, -- out of the catch pool (was 0.00245)

	-- 3. Tropical Ocean
	{ Id = "PineapplePuffer", DisplayName = "Pine Puffer", Rarity = "Common", Stage = 3, Size = 4, CatchWeight = 1.11e+03, MoneyPerSecond = 1500, TailPeriod = 0.95 },
	{ Id = "CoconutCrab", DisplayName = "Crab", Rarity = "Uncommon", Stage = 3, Size = 5.5, CatchWeight = 482, MoneyPerSecond = 3000, TailPeriod = 0.95 },
	{ Id = "RainbowSeahorse", DisplayName = "Seahorse", Rarity = "Uncommon", Stage = 3, Size = 4.5, CatchWeight = 341, MoneyPerSecond = 4500, TailPeriod = 1 },
	{ Id = "Shellserpent", DisplayName = "Shell Serpent", Rarity = "Uncommon", Stage = 3, Size = 13, CatchWeight = 242, MoneyPerSecond = 7500, TailPeriod = 1.1 },
	{ Id = "TikiSquid", DisplayName = "Tiki Squid", Rarity = "Rare", Stage = 3, Size = 12, CatchWeight = 0.577, MoneyPerSecond = 12000, TailPeriod = 1.1 },
	{ Id = "ClamshellMimic", DisplayName = "Clam", Rarity = "Rare", Stage = 3, Size = 7, CatchWeight = 0.408, MoneyPerSecond = 18000, TailPeriod = 1.15 },
	{ Id = "Parrotwing", DisplayName = "Parrot Wing", Rarity = "Epic", Stage = 3, Size = 10, CatchWeight = 0.00169, MoneyPerSecond = 27000, TailPeriod = 0.9 },
	{ Id = "HibiscusDragon", DisplayName = "Bloom Dragon", Rarity = "Epic", Stage = 3, Size = 25, CatchWeight = 0.0012, MoneyPerSecond = 38000, TailPeriod = 1.25 },

	-- 4. Coral Reef
	{ Id = "EchoConch", DisplayName = "Conch", Rarity = "Uncommon", Stage = 4, Size = 4, CatchWeight = 398, MoneyPerSecond = 60000, TailPeriod = 0.95 },
	{ Id = "BarnacleBiter", DisplayName = "Barnacler", Rarity = "Uncommon", Stage = 4, Size = 5, CatchWeight = 282, MoneyPerSecond = 120000, TailPeriod = 0.95 },
	{ Id = "CoralSentinel", DisplayName = "Coral Guard", Rarity = "Uncommon", Stage = 4, Size = 11, CatchWeight = 200, MoneyPerSecond = 180000, TailPeriod = 1 },
	{ Id = "CoralLanterkin", DisplayName = "Lanterkin", Rarity = "Rare", Stage = 4, Size = 6, CatchWeight = 0.369, MoneyPerSecond = 300000, TailPeriod = 1 },
	{ Id = "LuminreefWisp", DisplayName = "Reef Wisp", Rarity = "Rare", Stage = 4, Size = 5, CatchWeight = 0.261, MoneyPerSecond = 480000, TailPeriod = 1.05, HaulStyle = "vacuum" },
	{ Id = "StarcoralPegasus", DisplayName = "Pegasus", Rarity = "Epic", Stage = 4, Size = 15, CatchWeight = 0.00117, MoneyPerSecond = 720000, TailPeriod = 1.1 },
	{ Id = "CoralChimera", DisplayName = "Chimera", Rarity = "Epic", Stage = 4, Size = 20, CatchWeight = 0.000825, MoneyPerSecond = 1.1e6, TailPeriod = 1.15 },
	{ Id = "AbyssalCorallisk", DisplayName = "Corallisk", Rarity = "Legendary", Stage = 4, Size = 21.5, CatchWeight = 8.58e-06, MoneyPerSecond = 1.5e6, TailPeriod = 1.2 },

	-- 5. Murky Swamp
	{ Id = "AlgaeSlime", DisplayName = "Algae Slime", Rarity = "Uncommon", Stage = 5, Size = 6.5, CatchWeight = 329, MoneyPerSecond = 2.5e6, TailPeriod = 0.95, HaulStyle = "vacuum" },
	{ Id = "MushroomToad", DisplayName = "Mushroom Toad", Rarity = "Uncommon", Stage = 5, Size = 5, CatchWeight = 233, MoneyPerSecond = 5e6, TailPeriod = 0.95 },
	{ Id = "MossBeetle", DisplayName = "Moss Beetle", Rarity = "Rare", Stage = 5, Size = 6, CatchWeight = 0.236, MoneyPerSecond = 7.5e6, TailPeriod = 1 },
	{ Id = "BogSnapper", DisplayName = "Bog Snapper", Rarity = "Rare", Stage = 5, Size = 9, CatchWeight = 0.167, MoneyPerSecond = 1.2e7, TailPeriod = 1 },
	{ Id = "BogWraith", DisplayName = "Bog Wraith", Rarity = "Epic", Stage = 5, Size = 8, CatchWeight = 0.000805, MoneyPerSecond = 2e7, TailPeriod = 1.05, HaulStyle = "vacuum" },
	{ Id = "MireBloom", DisplayName = "Mire Bloom", Rarity = "Epic", Stage = 5, Size = 10, CatchWeight = 0.00057, MoneyPerSecond = 3e7, TailPeriod = 1.05 },
	{ Id = "LanternSlug", DisplayName = "Lantern Slug", Rarity = "Legendary", Stage = 5, Size = 9, CatchWeight = 3.78e-06, MoneyPerSecond = 4.5e7, TailPeriod = 1.2, HaulStyle = "vacuum" },
	{ Id = "BogGolem", DisplayName = "Bog Golem", Rarity = "Legendary", Stage = 5, Size = 23, CatchWeight = 2.68e-06, MoneyPerSecond = 6.2e7, TailPeriod = 1.15 },

	-- 6. Frozen Tundra
	{ Id = "FrostSeal", DisplayName = "Frost Seal", Rarity = "Uncommon", Stage = 6, Size = 10, CatchWeight = 271, MoneyPerSecond = 1e8, TailPeriod = 0.95 },
	{ Id = "FrostCrab", DisplayName = "Frost Crab", Rarity = "Rare", Stage = 6, Size = 7, CatchWeight = 0.151, MoneyPerSecond = 2e8, TailPeriod = 0.95 },
	{ Id = "FrostWalrus", DisplayName = "Frost Walrus", Rarity = "Rare", Stage = 6, Size = 15, CatchWeight = 0.107, MoneyPerSecond = 3e8, TailPeriod = 1 },
	{ Id = "FrostRay", DisplayName = "Frost Ray", Rarity = "Epic", Stage = 6, Size = 18, CatchWeight = 0.000555, MoneyPerSecond = 5e8, TailPeriod = 1 },
	{ Id = "FrostNarwhal", DisplayName = "Frost Narwhal", Rarity = "Epic", Stage = 6, Size = 22, CatchWeight = 0.000393, MoneyPerSecond = 8e8, TailPeriod = 1.1 },
	{ Id = "FrostMammoth", DisplayName = "Frost Mammoth", Rarity = "Legendary", Stage = 6, Size = 27, CatchWeight = 1.67e-06, MoneyPerSecond = 1.2e9, TailPeriod = 1.1 },
	{ Id = "FrostGolem", DisplayName = "Frost Golem", Rarity = "Legendary", Stage = 6, Size = 29, CatchWeight = 1.18e-06, MoneyPerSecond = 1.8e9, TailPeriod = 1.2 },
	{ Id = "FrostWhale", DisplayName = "Frost Whale", Rarity = "Mythic", Stage = 6, Size = 42, CatchWeight = 3.33e-10, MoneyPerSecond = 2.5e9, TailPeriod = 1.3 },
	{ Id = "FrostmawPolarBear", DisplayName = "Polar Bear", Rarity = "Epic", Stage = 6, Size = 15, CatchWeight = 0, MoneyPerSecond = 1600, TailPeriod = 1.2 }, -- out of the catch pool (2026-11-24, not in the Index)

	-- 7. Volcanic Waters
	{ Id = "Pyrogel", DisplayName = "Pyrogel", Rarity = "Rare", Stage = 7, Size = 7, CatchWeight = 0.0962, MoneyPerSecond = 4e9, TailPeriod = 0.95, HaulStyle = "vacuum" },
	{ Id = "MagmaCoil", DisplayName = "Magma Coil", Rarity = "Rare", Stage = 7, Size = 15.5, CatchWeight = 0.0681, MoneyPerSecond = 8e9, TailPeriod = 0.95 },
	{ Id = "EmberMoth", DisplayName = "Ember Moth", Rarity = "Epic", Stage = 7, Size = 7, CatchWeight = 0.000383, MoneyPerSecond = 1.2e10, TailPeriod = 1 },
	{ Id = "MagmaCrawler", DisplayName = "Magma Crawler", Rarity = "Epic", Stage = 7, Size = 10, CatchWeight = 0.000271, MoneyPerSecond = 2e10, TailPeriod = 1 },
	{ Id = "LivingVolcano", DisplayName = "Volcanoid", Rarity = "Legendary", Stage = 7, Size = 26, CatchWeight = 7.36e-07, MoneyPerSecond = 3.2e10, TailPeriod = 1.1 },
	{ Id = "Magmasaur", DisplayName = "Magmasaur", Rarity = "Legendary", Stage = 7, Size = 25, CatchWeight = 5.21e-07, MoneyPerSecond = 4.8e10, TailPeriod = 1.1 },
	{ Id = "MagmaSerpent", DisplayName = "Lava Basilisk", Rarity = "Mythic", Stage = 7, Size = 30, CatchWeight = 1.85e-10, MoneyPerSecond = 7.2e10, TailPeriod = 1.2 },
	{ Id = "MagmaDrake", DisplayName = "Magma Drake", Rarity = "Mythic", Stage = 7, Size = 34, CatchWeight = 1.31e-10, MoneyPerSecond = 1e11, TailPeriod = 1.3 },

	-- 8. Prehistoric World
	{ Id = "CrestfinSaurus", DisplayName = "Crestsaur", Rarity = "Rare", Stage = 8, Size = 22, CatchWeight = 0.0615, MoneyPerSecond = 1.5e11, TailPeriod = 1.6 },
	{ Id = "PlateFinSaur", DisplayName = "Platesaur", Rarity = "Epic", Stage = 8, Size = 19, CatchWeight = 0.000264, MoneyPerSecond = 3e11, TailPeriod = 0.95 },
	{ Id = "FrillHornSaur", DisplayName = "Frillsaur", Rarity = "Epic", Stage = 8, Size = 21, CatchWeight = 0.000187, MoneyPerSecond = 4.5e11, TailPeriod = 1 },
	{ Id = "ClubtailSaur", DisplayName = "Clubsaur", Rarity = "Legendary", Stage = 8, Size = 23, CatchWeight = 3.24e-07, MoneyPerSecond = 7.5e11, TailPeriod = 1 },
	{ Id = "SpinebackSaur", DisplayName = "Spinesaur", Rarity = "Legendary", Stage = 8, Size = 28, CatchWeight = 2.3e-07, MoneyPerSecond = 1.2e12, TailPeriod = 1.1 },
	{ Id = "LongneckPlesio", DisplayName = "Plesiosaur", Rarity = "Mythic", Stage = 8, Size = 32, CatchWeight = 1.03e-10, MoneyPerSecond = 1.8e12, TailPeriod = 1.1 },
	{ Id = "CrestwingPtero", DisplayName = "Pterosaur", Rarity = "Mythic", Stage = 8, Size = 24, CatchWeight = 7.26e-11, MoneyPerSecond = 2.7e12, TailPeriod = 1.2 },
	{ Id = "SailjawSpino", DisplayName = "Sailjaw Spino", Rarity = "Secret", Stage = 8, Size = 37, CatchWeight = 2.78e-13, MoneyPerSecond = 3.8e12, TailPeriod = 1.3 },

	-- 9. Ancient Atlantis
	{ Id = "RuinbackCrab", DisplayName = "Ruinback Crab", Rarity = "Epic", Stage = 9, Size = 12, CatchWeight = 0.000182, MoneyPerSecond = 6e12, TailPeriod = 0.95 },
	{ Id = "RuneShark", DisplayName = "Rune Shark", Rarity = "Epic", Stage = 9, Size = 20, CatchWeight = 0.000129, MoneyPerSecond = 1.2e13, TailPeriod = 0.95 },
	{ Id = "KrakenAnchor", DisplayName = "Kraken Anchor", Rarity = "Legendary", Stage = 9, Size = 16, CatchWeight = 1.43e-07, MoneyPerSecond = 1.8e13, TailPeriod = 1, HaulStyle = "magnet" },
	{ Id = "RuinwingManta", DisplayName = "Ruin Manta", Rarity = "Legendary", Stage = 9, Size = 22, CatchWeight = 1.01e-07, MoneyPerSecond = 3e13, TailPeriod = 1 },
	{ Id = "CitadelOrb", DisplayName = "Citadel Orb", Rarity = "Mythic", Stage = 9, Size = 14, CatchWeight = 5.7e-11, MoneyPerSecond = 4.8e13, TailPeriod = 1.1 },
	{ Id = "PlumeSerpent", DisplayName = "Plume Serpent", Rarity = "Mythic", Stage = 9, Size = 30, CatchWeight = 4.03e-11, MoneyPerSecond = 7.2e13, TailPeriod = 1.1 },
	{ Id = "TempleTurtle", DisplayName = "Temple Turtle", Rarity = "Secret", Stage = 9, Size = 25, CatchWeight = 1.67e-13, MoneyPerSecond = 1.1e14, TailPeriod = 1.2 },
	{ Id = "AtlanteanGuardian", DisplayName = "Sea Guardian", Rarity = "Secret", Stage = 9, Size = 24, CatchWeight = 1.18e-13, MoneyPerSecond = 1.5e14, TailPeriod = 1.6 },
	{ Id = "TideKing", DisplayName = "Tide King", Rarity = "Legendary", Stage = 9, Size = 19, CatchWeight = 0, MoneyPerSecond = 11000, TailPeriod = 1.3 }, -- out of the catch pool (was 1.43e-07); replaced by the Atlantean Guardian

	-- 10. The Abyss
	{ Id = "AbyssAngler", DisplayName = "Abyss Angler", Rarity = "Epic", Stage = 10, Size = 10.5, CatchWeight = 0.000126, MoneyPerSecond = 2.5e14, TailPeriod = 0.95 },
	{ Id = "MimicChest", DisplayName = "Mimic Chest", Rarity = "Legendary", Stage = 10, Size = 11, CatchWeight = 6.31e-08, MoneyPerSecond = 5e14, TailPeriod = 0.95, HaulStyle = "magnet", PlotMove = "Crawl" },
	{ Id = "IronNautilus", DisplayName = "Iron Nautilus", Rarity = "Legendary", Stage = 10, Size = 15.5, CatchWeight = 4.47e-08, MoneyPerSecond = 7.5e14, TailPeriod = 1, HaulStyle = "magnet" },
	{ Id = "VoidCubeMaw", DisplayName = "Void Maw", Rarity = "Mythic", Stage = 10, Size = 14, CatchWeight = 3.16e-11, MoneyPerSecond = 1.2e15, TailPeriod = 1 },
	{ Id = "VoidMoth", DisplayName = "Void Moth", Rarity = "Mythic", Stage = 10, Size = 11, CatchWeight = 2.24e-11, MoneyPerSecond = 2e15, TailPeriod = 1.1 },
	{ Id = "VoidScorpion", DisplayName = "Void Scorpion", Rarity = "Secret", Stage = 10, Size = 14, CatchWeight = 1e-13, MoneyPerSecond = 3e15, TailPeriod = 1.1 },
	{ Id = "HaloSentinel", DisplayName = "Halo Sentinel", Rarity = "Secret", Stage = 10, Size = 24, CatchWeight = 7.08e-14, MoneyPerSecond = 4.5e15, TailPeriod = 1.2 },
	{ Id = "KrakenLord", DisplayName = "Kraken Lord", Rarity = "Divine", Stage = 10, Size = 32.20339, CatchWeight = 1e-15, MoneyPerSecond = 6.2e15, TailPeriod = 1.3 },

	-- 11. Lunar Lagoon (rarities + incomes = Throw Food For Animals area 11, ranks 1-8)
	{ Id = "MoonRabbitSeal", DisplayName = "Moon Rabbit Seal", Rarity = "Legendary", Stage = 11, Size = 13, CatchWeight = 2.78e-08, MoneyPerSecond = 1e16, TailPeriod = 0.95 },
	{ Id = "AstroGuppy", DisplayName = "Astro Guppy", Rarity = "Legendary", Stage = 11, Size = 8, CatchWeight = 1.97e-08, MoneyPerSecond = 2e16, TailPeriod = 0.95 },
	{ Id = "MoonCrab", DisplayName = "Moon Crab", Rarity = "Mythic", Stage = 11, Size = 10, CatchWeight = 1.76e-11, MoneyPerSecond = 3e16, TailPeriod = 1 },
	{ Id = "CrescentEel", DisplayName = "Crescent Eel", Rarity = "Mythic", Stage = 11, Size = 14, CatchWeight = 1.24e-11, MoneyPerSecond = 5e16, TailPeriod = 1 },
	{ Id = "RocketShark", DisplayName = "Rocket Shark", Rarity = "Secret", Stage = 11, Size = 22, CatchWeight = 6.0e-14, MoneyPerSecond = 8e16, TailPeriod = 1.1 },
	{ Id = "OrbitJelly", DisplayName = "Orbit Jelly", Rarity = "Secret", Stage = 11, Size = 12, CatchWeight = 4.25e-14, MoneyPerSecond = 1.2e17, TailPeriod = 1.1 },
	{ Id = "MoonDragon", DisplayName = "Moon Dragon", Rarity = "Divine", Stage = 11, Size = 35, CatchWeight = 6.81e-16, MoneyPerSecond = 1.8e17, TailPeriod = 1.2 },
	{ Id = "LunarWhale", DisplayName = "Lunar Whale", Rarity = "Divine", Stage = 11, Size = 44, CatchWeight = 4.82e-16, MoneyPerSecond = 2.5e17, TailPeriod = 1.3 },

	-- 12. Future Falls (cyber; rarities + incomes = Throw Food For Animals area 12, ranks 1-8)
	{ Id = "ByteBass", DisplayName = "Byte Bass", Rarity = "Legendary", Stage = 12, Size = 11, CatchWeight = 1.23e-08, MoneyPerSecond = 4e17, TailPeriod = 0.95 },
	{ Id = "CyberWolf", DisplayName = "Cyber Wolf", Rarity = "Mythic", Stage = 12, Size = 12, CatchWeight = 9.75e-12, MoneyPerSecond = 8e17, TailPeriod = 1 },
	{ Id = "MechScorpion", DisplayName = "Mech Scorpion", Rarity = "Mythic", Stage = 12, Size = 15, CatchWeight = 6.9e-12, MoneyPerSecond = 1.2e18, TailPeriod = 1.1, PlotMove = "Crawl" },
	{ Id = "DronePhoenix", DisplayName = "Drone Phoenix", Rarity = "Secret", Stage = 12, Size = 18, CatchWeight = 3.59e-14, MoneyPerSecond = 2e18, TailPeriod = 1 },
	{ Id = "MechaOctopus", DisplayName = "Mecha Octopus", Rarity = "Secret", Stage = 12, Size = 23, CatchWeight = 2.54e-14, MoneyPerSecond = 3.2e18, TailPeriod = 1.2 },
	{ Id = "RoboTitan", DisplayName = "Robo Titan", Rarity = "Divine", Stage = 12, Size = 28, CatchWeight = 4.64e-16, MoneyPerSecond = 4.8e18, TailPeriod = 1.2 },
	{ Id = "MechaRex", DisplayName = "Mecha Rex", Rarity = "Divine", Stage = 12, Size = 36, CatchWeight = 3.29e-16, MoneyPerSecond = 7.2e18, TailPeriod = 1.3 },
	{ Id = "CyberDragon", DisplayName = "Cyber Dragon", Rarity = "Celestial", Stage = 12, Size = 40, CatchWeight = 1.47e-18, MoneyPerSecond = 1e19, TailPeriod = 1.3 },
	-- replaced 2026-12-04 by the roster above; kept so copies players already own still work
	{ Id = "CyberAxolotl", DisplayName = "Cyber Axolotl", Rarity = "Mythic", Stage = 12, Size = 5, CatchWeight = 0, MoneyPerSecond = 8e17, TailPeriod = 1 }, -- out of the catch pool (was 9.75e-12)
	{ Id = "CircuitRay", DisplayName = "Circuit Ray", Rarity = "Mythic", Stage = 12, Size = 18, CatchWeight = 0, MoneyPerSecond = 1.2e18, TailPeriod = 1.1 }, -- out of the catch pool (was 6.9e-12)
	{ Id = "LaserSwordfish", DisplayName = "Laser Swordfish", Rarity = "Secret", Stage = 12, Size = 20, CatchWeight = 0, MoneyPerSecond = 2e18, TailPeriod = 1 }, -- out of the catch pool (was 3.59e-14)
	{ Id = "HoverTurtle", DisplayName = "Hover Turtle", Rarity = "Secret", Stage = 12, Size = 10, CatchWeight = 0, MoneyPerSecond = 3.2e18, TailPeriod = 1.2 }, -- out of the catch pool (was 2.54e-14)
	{ Id = "RoboOrca", DisplayName = "Robo Orca", Rarity = "Divine", Stage = 12, Size = 28, CatchWeight = 0, MoneyPerSecond = 7.2e18, TailPeriod = 1.3 }, -- out of the catch pool (was 3.29e-16)
	{ Id = "CircuitLeviathan", DisplayName = "Circuit Leviathan", Rarity = "Celestial", Stage = 12, Size = 45, CatchWeight = 0, MoneyPerSecond = 1e19, TailPeriod = 1.3 }, -- out of the catch pool (was 1.47e-18)

	-- 13. Viking Fjords (2026-12-08; rarities + incomes = Throw Food For Animals area 13, ranks 1-8)
	{ Id = "HornedPuffin", DisplayName = "Horned Puffin", Rarity = "Mythic", Stage = 13, Size = 12, CatchWeight = 5.41e-12, MoneyPerSecond = 1.5e19, TailPeriod = 0.95 },
	{ Id = "SkogLynx", DisplayName = "Skog Lynx", Rarity = "Mythic", Stage = 13, Size = 14, CatchWeight = 3.83e-12, MoneyPerSecond = 3e19, TailPeriod = 1 },
	{ Id = "RuneRaven", DisplayName = "Rune Raven", Rarity = "Secret", Stage = 13, Size = 19, CatchWeight = 2.15e-14, MoneyPerSecond = 4.5e19, TailPeriod = 1 },
	{ Id = "Ratatoskr", DisplayName = "Ratatoskr", Rarity = "Secret", Stage = 13, Size = 18, CatchWeight = 1.53e-14, MoneyPerSecond = 7.5e19, TailPeriod = 0.95 },
	{ Id = "ThunderGoat", DisplayName = "Thunder Goat", Rarity = "Divine", Stage = 13, Size = 28, CatchWeight = 3.16e-16, MoneyPerSecond = 1.2e20, TailPeriod = 1.1 },
	{ Id = "GoldenBoar", DisplayName = "Golden Boar", Rarity = "Divine", Stage = 13, Size = 30, CatchWeight = 2.24e-16, MoneyPerSecond = 1.8e20, TailPeriod = 1.1 },
	{ Id = "YggdrasilStag", DisplayName = "Yggdrasil Stag", Rarity = "Celestial", Stage = 13, Size = 40, CatchWeight = 1e-18, MoneyPerSecond = 2.7e20, TailPeriod = 1.2 },
	{ Id = "Fenrir", DisplayName = "Fenrir", Rarity = "Eternal", Stage = 13, Size = 60, CatchWeight = 3.16e-21, MoneyPerSecond = 7.6e20, TailPeriod = 1.3, Boss = true },

	-- 14. Pirates Paradise (2026-12-08; Throw Food For Animals area 14)
	{ Id = "BilgeRat", DisplayName = "Bilge Rat", Rarity = "Mythic", Stage = 14, Size = 14, CatchWeight = 3e-12, MoneyPerSecond = 2.5e23, TailPeriod = 0.95 },
	{ Id = "PlunderPelican", DisplayName = "Plunder Pelican", Rarity = "Secret", Stage = 14, Size = 19, CatchWeight = 1.29e-14, MoneyPerSecond = 5e23, TailPeriod = 1 },
	{ Id = "CutlassLobster", DisplayName = "Cutlass Lobster", Rarity = "Secret", Stage = 14, Size = 22, CatchWeight = 9.14e-15, MoneyPerSecond = 1e24, TailPeriod = 1, PlotMove = "Crawl" },
	{ Id = "BuccaneerLionfish", DisplayName = "Buccaneer Lionfish", Rarity = "Divine", Stage = 14, Size = 26, CatchWeight = 2.15e-16, MoneyPerSecond = 2e24, TailPeriod = 0.95 },
	{ Id = "SeaDog", DisplayName = "Sea Dog", Rarity = "Divine", Stage = 14, Size = 30, CatchWeight = 1.53e-16, MoneyPerSecond = 4e24, TailPeriod = 1.1 },
	{ Id = "DoubloonSunfish", DisplayName = "Doubloon Sunfish", Rarity = "Celestial", Stage = 14, Size = 40, CatchWeight = 6.81e-19, MoneyPerSecond = 8e24, TailPeriod = 1.3 },
	{ Id = "Megalodon", DisplayName = "Megalodon", Rarity = "Eternal", Stage = 14, Size = 56, CatchWeight = 2.15e-21, MoneyPerSecond = 3.2e25, TailPeriod = 1.4 },
	{ Id = "PowderKong", DisplayName = "Powder Kong", Rarity = "Cosmic", Stage = 14, Size = 64, CatchWeight = 6.81e-24, MoneyPerSecond = 6.4e25, TailPeriod = 1.3, Boss = true },

	-- 15. Samurai Springs (2026-12-08; Throw Food For Animals area 15)
	{ Id = "Tanuki", DisplayName = "Tanuki", Rarity = "Secret", Stage = 15, Size = 20, CatchWeight = 7.74e-15, MoneyPerSecond = 2.5e28, TailPeriod = 1 },
	{ Id = "SnowMonkey", DisplayName = "Snow Monkey", Rarity = "Divine", Stage = 15, Size = 26, CatchWeight = 1.47e-16, MoneyPerSecond = 1e29, TailPeriod = 1.05 },
	{ Id = "Kitsune", DisplayName = "Kitsune", Rarity = "Divine", Stage = 15, Size = 32, CatchWeight = 1.04e-16, MoneyPerSecond = 2e29, TailPeriod = 1.1 },
	{ Id = "SacredCrane", DisplayName = "Sacred Crane", Rarity = "Celestial", Stage = 15, Size = 42, CatchWeight = 4.64e-19, MoneyPerSecond = 4e29, TailPeriod = 1.2 },
	{ Id = "Baku", DisplayName = "Baku", Rarity = "Celestial", Stage = 15, Size = 44, CatchWeight = 3.29e-19, MoneyPerSecond = 8e29, TailPeriod = 1.2 },
	{ Id = "Komainu", DisplayName = "Komainu", Rarity = "Eternal", Stage = 15, Size = 50, CatchWeight = 1.47e-21, MoneyPerSecond = 1.6e30, TailPeriod = 1.3 },
	{ Id = "Byakko", DisplayName = "Byakko", Rarity = "Eternal", Stage = 15, Size = 54, CatchWeight = 1.04e-21, MoneyPerSecond = 3.2e30, TailPeriod = 1.3 },
	{ Id = "Orochi", DisplayName = "Orochi", Rarity = "Cosmic", Stage = 15, Size = 66, CatchWeight = 4.64e-24, MoneyPerSecond = 6.4e30, TailPeriod = 1.4, Boss = true },
}

-- Chance of a stage's Boss biting on a cast that lands in the back third of that stage.
Shared.BossChance = 1 / 400

-- Sell booth: an animal sells for this many seconds of its MoneyPerSecond.
Shared.SellMultiplier = 20

-- Fallback size in studs for unknown creatures or entries missing a size.
Shared.BaseSize = 4.5

-- Each stage adds 2% of the species' base size, up to a 25% bonus.
local SIZE_GAIN_PER_STAGE = 0.02
local MAX_STAGE_SIZE_GAIN = 0.25

-- Held in the hand (the hotbar tool), sizes are squeezed so big animals don't fill the screen
-- but still look bigger than small ones: up to HoldKnee studs an animal is held at its real
-- size; above that, held = HoldKnee x (size / HoldKnee)^HoldExponent, never above HoldMaxSize.
Shared.HoldKnee = 6
Shared.HoldExponent = 0.6
Shared.HoldMaxSize = 30

Shared.ById = {}
for index, entry in Shared.List do
	entry.Order = index
	Shared.ById[entry.Id] = entry
end

function Shared.Get(id: any)
	return if typeof(id) == "string" then Shared.ById[id] else nil
end

-- Normal size of a catalog entry: its largest dimension in studs before size mutations.
function Shared.NormalSize(entry: any): number
	if typeof(entry) ~= "table" then
		return Shared.BaseSize
	end
	if typeof(entry.Size) == "number" and entry.Size > 0 then
		local stage = if typeof(entry.Stage) == "number" then math.max(1, entry.Stage) else 1
		local stageBonus = math.min((stage - 1) * SIZE_GAIN_PER_STAGE, MAX_STAGE_SIZE_GAIN)
		return entry.Size * (1 + stageBonus)
	end
	return Shared.BaseSize
end

return Shared
