--[[
	HaulStyles
	Timings for bringing a hooked creature out of the water. FishingHaulStyles picks which
	one a creature gets. All times are seconds from the catch (the cut back to the bank).
		struggle   it fights under the water this long before it starts up (rod styles)
		breachAt   about when it breaks the surface (the reveal lands then)
		shotTime   how long the bank shot lasts before the camera is handed back
		depth      how far under the surface it fights
		wiggle     how far it darts about while it fights
		poses      body keys { t, pose, stop? } (pose names are in FishingCast; "wave" and
		           "wave2" become waveLeft/waveRight toward the crane)
		impacts    { t, shake, fovKick, splash } jolts: a camera hit for the local player and
		           a splash at the bobber
		jumps      { at, dur, height } it leaps clear of the water and falls back
		machine    "crane" | "helicopter" | "cargoHelicopter" | "magnet" (FishingHaulMachines) or
		           "vacuum" | "ufo" (FishingHaulThemes), with `timing`. Every
		           machine has timing.hookAt and timing.lift = { start, duration }: the reveal
		           lands when the lift ends.

	FishingHaulStyles picks by size (SizeLadder below); vacuum and magnet only through a
	creature's HaulStyle in Configs.Creatures.
]]

local Local = {}
local Shared = {}

Local.Styles = {
	flick = {
		struggle = 0, breachAt = 0.26, shotTime = 6.5, depth = 3, wiggle = 0,
		poses = { { 0.18, "yank" }, { 0.7, "yank" }, { 1.6, "admire", true } },
		impacts = {},
	},
	tugOfWar = {
		struggle = 2.8, breachAt = 3.06, shotTime = 9.4, depth = 2.0, wiggle = 1.4,
		poses = {
			{ 0.25, "strain" }, { 0.65, "lurch" }, { 1.05, "strainHeave" }, { 1.45, "stumble" },
			{ 1.85, "dig" }, { 2.3, "strain" }, { 2.68, "strainHeave" },
			{ 3.0, "yank" }, { 3.55, "yank" }, { 4.5, "admire", true },
		},
		impacts = { { 0.65, 0.25, -4, 1.0 }, { 1.45, 0.35, -5, 1.3 }, { 2.68, 0.28, -4, 1.1 } },
	},
	crane = {
		machine = "crane", breachAt = 5.1, shotTime = 12.5, depth = 2.2, wiggle = 1.0,
		timing = {
			arrive = { 1.0, 1.7 }, -- drives in behind the player
			swing = { 2.7, 1.2 }, -- boom swings out over the water
			lower = { 3.9, 0.8 }, -- hook drops into the water
			hookAt = 4.7, -- hooked
			winch = { 4.7, 2.8 }, -- winched up out of the water
			hang = 3.2, -- cable left below the boom tip
		},
		poses = {
			{ 0.25, "strain" }, { 0.65, "lurch" }, { 1.05, "strainHeave" }, { 1.5, "stumble" }, { 1.9, "dig" },
			{ 2.4, "strain" }, { 2.85, "wave" }, { 3.2, "wave2" }, { 3.55, "wave" }, { 4.0, "strain" },
			{ 4.7, "strainHeave" }, { 5.3, "cheer" }, { 5.7, "cheer2" }, { 6.1, "cheer" }, { 7.0, "admire", true },
		},
		impacts = { { 0.65, 0.3, -4, 1.2 }, { 1.5, 0.4, -5, 1.4 }, { 4.7, 0.35, -4, 1.4 } },
	},
	helicopter = {
		machine = "helicopter", breachAt = 6.0, shotTime = 13.5, depth = 2.4, wiggle = 1.1,
		timing = {
			arrive = { 1.4, 3.0 }, -- flies in and settles into a hover over the catch
			lower = { 4.4, 1.0 }, -- cable drops into the water
			hookAt = 5.4, -- hooked: the big jolt
			lift = { 5.4, 3.6 }, -- climbs, winching it out and up
			hang = 4.5, -- cable left below the winch
		},
		poses = {
			{ 0.25, "strain" }, { 0.6, "lurch" }, { 0.95, "stumble" }, { 1.35, "dig" }, { 1.75, "strainHeave" },
			{ 2.15, "lurch" }, { 2.55, "stumble2" }, { 2.95, "dig" }, { 3.4, "lookUp" }, { 4.2, "lookUp" },
			{ 4.7, "strain" }, { 5.4, "strainHeave" }, { 6.2, "cheer" }, { 6.6, "cheer2" }, { 7.0, "cheer" },
			{ 8.0, "admire", true },
		},
		impacts = {
			{ 0.6, 0.35, -5, 1.3 }, { 0.95, 0.5, -6, 1.6 }, { 2.15, 0.4, -5, 1.4 }, { 2.55, 0.55, -7, 1.8 },
			{ 5.4, 0.7, -9, 2.4 },
		},
	},
	-- Extra large: a twin-rotor cargo helicopter. Comes in slower and heavier.
	cargoHelicopter = {
		machine = "cargoHelicopter", breachAt = 6.6, shotTime = 14.5, depth = 2.6, wiggle = 1.2,
		timing = {
			arrive = { 1.4, 3.4 }, -- flies in and settles into a hover over the catch
			lower = { 4.8, 1.1 }, -- cable drops into the water
			hookAt = 5.9, -- hooked: the big jolt
			lift = { 5.9, 4.0 }, -- climbs, winching it out and up
			hang = 5,
		},
		poses = {
			{ 0.25, "strain" }, { 0.6, "lurch" }, { 0.95, "stumble" }, { 1.35, "dig" }, { 1.75, "strainHeave" },
			{ 2.15, "lurch" }, { 2.55, "stumble2" }, { 2.95, "dig" }, { 3.6, "lookUp" }, { 4.6, "lookUp" },
			{ 5.2, "strain" }, { 5.9, "strainHeave" }, { 6.8, "cheer" }, { 7.2, "cheer2" }, { 7.6, "cheer" },
			{ 8.6, "admire", true },
		},
		impacts = {
			{ 0.6, 0.4, -5, 1.4 }, { 0.95, 0.55, -6, 1.7 }, { 2.15, 0.45, -5, 1.5 }, { 2.55, 0.6, -7, 1.9 },
			{ 5.9, 0.8, -10, 2.6 },
		},
	},
	-- Themed captures (only through a creature's HaulStyle).

	-- A vacuum cart rolls up, swings its hose out over the water and sucks the catch up into
	-- its glass tank. Quick: slimes are common.
	vacuum = {
		machine = "vacuum", breachAt = 2.7, shotTime = 9, depth = 2, wiggle = 0.8,
		timing = {
			arrive = { 0.2, 1.3 }, -- rolls in beside the player
			aim = { 1.3, 0.9 }, -- the hose swings out over the catch
			lowerAt = 1.8, -- it stops darting about
			hookAt = 2.4, -- suction on: it lifts out of the water
			suck = { 2.4, 1.5 }, -- up through the air into the nozzle (gone)
			lift = { 2.4, 2.3 }, -- ... down the hose and plop into the tank
		},
		poses = {
			{ 0.2, "strain" }, { 0.7, "lurch" }, { 1.3, "wave" }, { 1.75, "wave2" }, { 2.4, "strain" },
			{ 3.4, "lookUp" }, { 4.7, "cheer" }, { 5.1, "cheer2" }, { 5.5, "cheer" }, { 6.3, "admire", true },
		},
		impacts = { { 0.7, 0.2, -3, 0.9 }, { 2.4, 0.25, -3, 1.0 } },
	},

	-- The crane again, with an electromagnet: it hovers over the water and the catch shoots up
	-- out of it and sticks fast. Quicker than the hook.
	magnet = {
		machine = "magnet", breachAt = 3.5, shotTime = 10, depth = 2.2, wiggle = 1.0,
		timing = {
			arrive = { 0.3, 1.4 },
			swing = { 1.7, 1.0 },
			lower = { 2.7, 0.6 }, -- the magnet drops to just above the water
			hookAt = 3.4, -- switched on: the catch flies up and clangs on
			winch = { 3.7, 2.2 },
			lift = { 3.4, 2.5 },
			hang = 2.4,
		},
		poses = {
			{ 0.25, "strain" }, { 0.65, "lurch" }, { 1.05, "strainHeave" }, { 1.5, "dig" },
			{ 2.0, "wave" }, { 2.4, "wave2" }, { 2.8, "strain" }, { 3.4, "lurch" },
			{ 4.0, "cheer" }, { 4.4, "cheer2" }, { 4.8, "cheer" }, { 5.8, "admire", true },
		},
		impacts = { { 0.65, 0.25, -3, 1.0 }, { 1.5, 0.3, -4, 1.2 }, { 3.4, 0.45, -5, 1.2 } },
	},

	-- A flying saucer swoops in, hovers, and a tractor beam lifts the catch slowly up out of the
	-- water, turning, to float under it.
	ufo = {
		machine = "ufo", breachAt = 3.5, shotTime = 12.5, depth = 2.2, wiggle = 1.1,
		timing = {
			arrive = { 0.3, 2.3 }, -- swoops in and settles into a hover
			beam = { 2.5, 0.5 }, -- the beam switches on
			lowerAt = 2.5,
			hookAt = 3.0, -- it starts to float up
			lift = { 3.0, 3.3 }, -- up the beam to just under the saucer
		},
		poses = {
			{ 0.25, "strain" }, { 0.6, "lurch" }, { 1.1, "lookUp" }, { 2.5, "lookUp" }, { 3.0, "strain" },
			{ 3.6, "lookUp" }, { 5.4, "lookUp" }, { 6.3, "cheer" }, { 6.7, "cheer2" }, { 7.1, "cheer" },
			{ 8.0, "admire", true },
		},
		impacts = { { 0.6, 0.2, -3, 0.9 }, { 3.0, 0.3, -3, 1.0 } },
	},
}

function Local.StampNames()
	for name, style in Local.Styles do
		style.name = name
	end
end

Local.StampNames()

-- By size (largest dimension in studs, at catch size): the first step the creature is
-- smaller than. A creature's HaulStyle (vacuum, magnet) wins over this.
Shared.Styles = Local.Styles
Shared.SizeLadder = {
	{ 7, "flick" }, -- Cast Pull
	{ 9, "tugOfWar" }, -- Struggle Cast Pull (bigger than this swings into the player on the rod)
	{ 18, "crane" },
	{ 28, "helicopter" },
	{ 38, "cargoHelicopter" },
	{ math.huge, "ufo" },
}

return Shared
