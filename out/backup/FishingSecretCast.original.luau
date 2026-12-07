--[[
	FishingSecretCast (client only)
	The rare secret cast: on 1 in CHANCE casts (FishingCastStyles.For) the player's normal
	cast is swapped for this one. Only the caster sees it (casts are hidden from other players).

	"Tidal Serpent", about 7 s from the tap to the throw:
	  1. Something's wrong: the cast music drops out under a low rumble, the ground trembles
	     (camera tremors, water hopping out of the dock), water seeps up round the player's
	     feet and they look round, uneasy. "1 in 1" appears and starts counting.
	  2. A whirlpool spins up on the river in front; the player crouches to peer at it.
	  3. A voxel water serpent bursts out of the river and rears up over them, roaring;
	     they recoil. "SECRET CAST" stamps in over the counter.
	  4. A water spout lifts the player into a slow spin while the serpent coils round them.
	  5. At the top time nearly stops: low dutch-angle push-in, cool colour grade, heartbeat,
	     and the counter creeps 97... 98... 99... Then a beat of silence.
	  6. "1 in 100" slams down, time snaps back, they slam into a lunge and throw; the serpent
	     flies out spiralling round the bobber and dives with it into a geyser.
	Everything is plain voxel blocks in the game's splash style (no neon, beams or glow).

	Same pose/timeline format as FishingCastStyles (see its header), plus:
		camera            FishingCamera path (caster frame, real seconds from the click, optional roll)
		animTime(real)    real seconds since the click -> animation seconds (the slow motion)
		speedAt(anim)     playback speed at an animation time (1 = normal)
		musicAt(anim)     cast music (volume scale, playback speed)
		fx(ctx) -> handle FishingCast calls this at the click. ctx: character, start (os.clock of
		                  the click), groundY, waterSpot, tipPosition(), bobberPosition(),
		                  splash(pos, size), makePart(name, size, cframe, color),
		                  impact(shake, fov, duration)?
		handle:Release()  the bobber leaves the rod
		handle:Land(pos)  the bobber hits the water
		handle:Destroy()  cast cut short (cleans up at once)
	All beat times are animation time; camera keys and counter ticks are converted to real time
	when this module loads.

	Sounds: SoundSlots lists the candidates for each sound (loudness-matched `volume`s, measured
	with PlaybackLoudness). DEFAULT_PICK is what plays; SoundPick overrides it (set by the
	temporary admin picker, Controllers/SecretSoundPickerTemp).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local V = Vector3.new

local Shared = {}

Shared.CHANCE = 100 -- 1 in this many casts

local DEEP = Color3.fromRGB(28, 92, 185)
local MID = Color3.fromRGB(55, 150, 230)
local LIGHT = Color3.fromRGB(130, 210, 250)
local FOAM = Color3.fromRGB(230, 248, 255)
local EYE = Color3.fromRGB(255, 200, 60)
local DARK = Color3.fromRGB(20, 28, 45)
local WATER = Color3.fromRGB(70, 170, 235)
local TITLE_GOLD = Color3.fromRGB(255, 214, 90)
local GRAVITY = 60

-- Beats (animation seconds from the click).
local T = {
	tremor = 0.1, -- rumble + camera tremors start
	seep = 0.5, -- water seeps up round the feet
	seepFull = 2.4,
	whirl = 1.5, -- whirlpool spins up on the river in front
	emerge = 2.6, -- serpent bursts out
	lift = 3.35, -- spout starts lifting the player
	coil = 3.45, -- serpent leaves its rear and coils round them
	slowIn = 4.25, -- time starts to slow
	gather = 4.3, -- whirlpool pulls into the raised rod
	top = 4.35, -- serpent circles overhead
	hundred = 4.66, -- "1 in 100" lands (still in slow motion), the music comes back
	slam = 4.98, -- feet hit the ground
}
local BREATH = 0.5 -- real seconds of silence before "1 in 100"

-- Slow motion: playback speed at animation times (linear between keys, 1 outside them).
local SPEED_KEYS = {
	{ 4.25, 1 },
	{ 4.40, 0.12 }, -- reaching the top of the spout
	{ 4.72, 0.12 },
	{ 4.80, 1 }, -- snaps back for the slam
}

local ORBITERS = 26
local SPOUT_BLOCKS = 8
local SEGMENTS = 18
local SERPENT_SCALE = 1.35 -- every serpent block and offset
local SEGMENT_GAP = 0.85 * SERPENT_SCALE
local EMERGE_OUT = 11 -- studs out from the player the serpent comes up (at least; clear of the dock edge so the whirlpool shows)
local REAR_HEIGHT = 14 -- head height over the water while rearing
local STREAKS = 8 -- foam arms on the whirlpool

------------------------------------------------------------------------
-- Sounds
------------------------------------------------------------------------
-- volume: loudness-matched within the slot (loops by average, one-shots by peak).
-- alignEnd: started early so it ends on its beat (reverses / risers); len = its length.
Shared.SoundSlots = {
	{
		id = "rumble",
		name = "Rumble (build-up loop)",
		loop = true,
		gain = 0.8,
		candidates = {
			{ id = 9112775181, volume = 0.35, name = "Earthquake Rumble 2" },
			{ id = 9112775165, volume = 0.35, name = "Earthquake Rumble 1" },
			{ id = 9112795463, volume = 1.06, name = "Hollow Rumble" },
			{ id = 9114353261, volume = 0.69, name = "Evil Drone Deep" },
			{ id = 9112775629, volume = 0.63, name = "Eerie Presence" },
			{ id = 9114353038, volume = 2.38, name = "Evil Drone Airy Swell" },
			{ id = 1841012392, volume = 0.19, name = "Dramatic Drone 3" },
			{ id = 9039690945, volume = 0.26, name = "Tectonic Shifts" },
		},
	},
	{
		id = "churn",
		name = "Whirlpool water (loop)",
		loop = true,
		gain = 0.6,
		candidates = {
			{ id = 9114492663, volume = 0.65, name = "Flood Bubbling Water 2" },
			{ id = 9114492495, volume = 0.56, name = "Flood Bubbling Water 1" },
			{ id = 9112781121, volume = 0.89, name = "Boat Bow Wash" },
			{ id = 9112737853, volume = 0.98, name = "Active Water Lap" },
		},
	},
	{
		id = "tick",
		name = "Counter tick",
		gain = 0.5,
		candidates = {
			{ id = 127634741885020, volume = 0.35, name = "LuckTick (current)" },
			{ id = 88442833509532, volume = 0.6, name = "PowerClick" },
			{ id = 9120310416, volume = 1.29, name = "Bubble" },
			{ id = 103505858980751, volume = 0.4, name = "Bubble Hit" },
			{ id = 70918770809209, volume = 0.59, name = "Water Shoot" },
			{ id = 109817248409742, volume = 1.01, name = "Water Splash Small" },
		},
	},
	{
		id = "emerge",
		name = "Serpent bursts out",
		gain = 1,
		candidates = {
			{ id = 9113973164, volume = 0.55, name = "Creature Growl Lion 9" },
			{ id = 9125471073, volume = 0.97, name = "Creature Growl Deep Guttural" },
			{ id = 9113971531, volume = 1.44, name = "Creature Growl Lion 4" },
			{ id = 130316465772004, volume = 0.58, name = "Deep Sea Monster Roar" },
			{ id = 5786242867, volume = 0.25, name = "Sea Monster Roar" },
			{ id = 73853387149127, volume = 0.96, name = "Dragon Roar" },
			{ id = 9120352486, volume = 1.01, name = "Underwater Splash" },
			{ id = 9116324604, volume = 0.75, name = "Huge Splash" },
		},
	},
	{
		id = "slowmo",
		name = "Time slows",
		gain = 0.9,
		candidates = {
			{ id = 1837834264, volume = 0.88, len = 4.0, alignEnd = true, name = "Reverse Hard Stop Noise" },
			{ id = 1837834352, volume = 2.42, len = 4.0, alignEnd = true, name = "Reverse Hard Stop Metal" },
			{ id = 9043344250, volume = 0.57, len = 2.3, alignEnd = true, name = "Reverse Noise Hard End" },
			{ id = 9125404340, volume = 0.58, name = "Boom Deep Distant" },
			{ id = 1842491457, volume = 0.42, name = "Deep Hit 10" },
			{ id = 1841354134, volume = 1.36, name = "Atom Smasher Breathy Pass" },
			{ id = 9043343295, volume = 1.39, len = 4.1, alignEnd = true, name = "RevealRiser (current)" },
		},
	},
	{
		id = "heartbeat",
		name = "Heartbeat (slow motion loop)",
		loop = true,
		gain = 0.8,
		candidates = {
			{ id = 1839090417, volume = 0.26, name = "RevealHeartbeat (current)" },
			{ id = 121385626721128, volume = 0.63, name = "Heart Beat" },
		},
	},
	{
		id = "stinger",
		name = "1 in 100 lands",
		gain = 1,
		candidates = {
			{ id = 9113436052, volume = 0.63, name = "Big Low-End Impact" },
			{ id = 9125484367, volume = 0.41, name = "Deep Reverberant Boom 2" },
			{ id = 9125484743, volume = 0.3, name = "Deep Reverberant Boom 3" },
			{ id = 9038135122, volume = 0.36, name = "Rattling The Cage Hit" },
			{ id = 9042882482, volume = 0.56, name = "Thunder Mountain Sting" },
			{ id = 71706612264071, volume = 0.29, name = "Boom Dark Matter" },
			{ id = 1837831061, volume = 0.33, name = "Whoosh Bang Flutter" },
			{ id = 9125484526, volume = 0.33, name = "RevealImpact (current)" },
			{ id = 9042844527, volume = 0.38, name = "Cyber Attack Sting" },
		},
	},
	{
		id = "slam",
		name = "Player slams down",
		gain = 1,
		candidates = {
			{ id = 9119481927, volume = 0.73, name = "HeavySplash (current)" },
			{ id = 9116324604, volume = 0.75, name = "Huge Splash" },
			{ id = 1842491439, volume = 0.53, name = "Deep Hit 8" },
			{ id = 9125484359, volume = 0.36, name = "Deep Reverberant Boom 1" },
			{ id = 9114221034, volume = 1.3, name = "Earthquake Debris" },
			{ id = 137573785508524, volume = 0.36, name = "Water Splash Fall" },
			{ id = 77037334008419, volume = 0.3, name = "Water Splash Loud" },
			{ id = 9120352486, volume = 1.01, name = "Underwater Splash" },
		},
	},
	{
		id = "geyser",
		name = "Bobber lands (geyser)",
		gain = 1,
		candidates = {
			{ id = 9126173160, volume = 1.88, name = "BigSplash (current)" },
			{ id = 9116324604, volume = 0.75, name = "Huge Splash" },
			{ id = 124999076401500, volume = 0.23, name = "Water Dive Large" },
			{ id = 116056913634233, volume = 0.48, name = "Water Splash 2" },
			{ id = 94551686813628, volume = 0.36, name = "Medium Water" },
			{ id = 9120352486, volume = 1.01, name = "Underwater Splash" },
			{ id = 9125366799, volume = 0.44, name = "Avalanche Crash" },
		},
	},
}
local SLOTS = {}
for _, slot in Shared.SoundSlots do
	SLOTS[slot.id] = slot
end
-- What plays (index into each slot's candidates) until sounds are picked.
local DEFAULT_PICK = {
	rumble = 1,
	churn = 1,
	tick = 1,
	emerge = 4,
	slowmo = 3,
	heartbeat = 1,
	stinger = 2,
	slam = 1,
	geyser = 1,
}
Shared.DefaultPick = DEFAULT_PICK
Shared.SoundPick = {} -- [slot id] = candidate index (temporary admin picker)

function Shared.SoundChoice(slotId: string)
	local slot = SLOTS[slotId]
	local index = Shared.SoundPick[slotId] or DEFAULT_PICK[slotId] or 1
	return slot, slot.candidates[index] or slot.candidates[1], index
end

-- A 2D sound for the slot's chosen candidate (not playing yet); parented to SoundService so
-- Settings puts it in the SFX group.
function Shared.MakeSound(slotId: string, volumeScale: number?, speed: number?, index: number?): Sound
	local slot, choice = Shared.SoundChoice(slotId)
	if index then
		choice = slot.candidates[index] or choice
	end
	local sound = Instance.new("Sound")
	sound.Name = "SecretCast_" .. slotId
	sound.SoundId = "rbxassetid://" .. choice.id
	sound.Volume = choice.volume * slot.gain * (volumeScale or 1)
	sound.PlaybackSpeed = speed or 1
	sound.Looped = slot.loop == true
	sound.Parent = SoundService
	return sound
end

------------------------------------------------------------------------
-- Time warp
------------------------------------------------------------------------
function Shared.speedAt(anim: number): number
	for i = 1, #SPEED_KEYS - 1 do
		local a, b = SPEED_KEYS[i], SPEED_KEYS[i + 1]
		if anim >= a[1] and anim < b[1] then
			return a[2] + (b[2] - a[2]) * (anim - a[1]) / (b[1] - a[1])
		end
	end
	return 1
end

-- Integrated once: animation time at each real-time step until the slow motion is over.
local WARP_STEP = 1 / 480
local warp = { 0 }
do
	local anim = 0
	while anim < SPEED_KEYS[#SPEED_KEYS][1] + 0.05 do
		anim += Shared.speedAt(anim) * WARP_STEP
		table.insert(warp, anim)
	end
end
local WARP_END_REAL = (#warp - 1) * WARP_STEP
local WARP_END_ANIM = warp[#warp]

function Shared.animTime(real: number): number
	if real >= WARP_END_REAL then
		return WARP_END_ANIM + (real - WARP_END_REAL)
	elseif real <= 0 then
		return real
	end
	local f = real / WARP_STEP
	local i = math.floor(f)
	return warp[i + 1] + (warp[i + 2] - warp[i + 1]) * (f - i)
end

function Shared.realTime(anim: number): number
	if anim >= WARP_END_ANIM then
		return WARP_END_REAL + (anim - WARP_END_ANIM)
	elseif anim <= 0 then
		return anim
	end
	-- Binary search for the first step at or past `anim` (warp only ever increases).
	local lo, hi = 2, #warp
	while lo < hi do
		local mid = (lo + hi) // 2
		if warp[mid] >= anim then
			hi = mid
		else
			lo = mid + 1
		end
	end
	local a, b = warp[lo - 1], warp[lo]
	return ((lo - 2) + (anim - a) / math.max(b - a, 1e-9)) * WARP_STEP
end

local function smooth(a: number): number
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

-- Cast music: fades out for the build-up, comes back with "1 in 100".
local HUNDRED_REAL = Shared.realTime(T.hundred)

function Shared.musicAt(anim: number): (number, number)
	if anim >= T.hundred then
		return smooth((Shared.realTime(anim) - HUNDRED_REAL) / 0.4), 1 -- real seconds: time is frozen here
	end
	return 1 - smooth((anim - T.tremor) / 0.7), 1
end

------------------------------------------------------------------------
-- Poses
------------------------------------------------------------------------
local function legs(pose, hip: number, knee: number, ankle: number)
	pose.RightHip = pose.RightHip or { hip, 0, 0 }
	pose.RightKnee = pose.RightKnee or { knee, 0, 0 }
	pose.RightAnkle = pose.RightAnkle or { ankle, 0, 0 }
	pose.LeftHip = pose.LeftHip or { hip, 0, 0 }
	pose.LeftKnee = pose.LeftKnee or { knee, 0, 0 }
	pose.LeftAnkle = pose.LeftAnkle or { ankle, 0, 0 }
	return pose
end

-- Uneasy stance, rod held low in front; the head turns to look round.
local function uneasy(neckYaw: number, waistYaw: number, neckPitch: number)
	return legs({
		Root = { 0, 0, 0, V(0, -0.25, 0) },
		Waist = { -5, waistYaw, 0 },
		Neck = { neckPitch, neckYaw, 0 },
		RightShoulder = { 38, 0, 15 },
		RightElbow = { 30, 0, 0 },
		RightWrist = { 10, 0, 0 },
		LeftShoulder = { 25, 0, -18 },
		LeftElbow = { 35, 0, 0 },
	}, 25, -45, 20)
end

Shared.poses = {
	brace = uneasy(15, 5, -18), -- looking down at the trembling ground
	lookRight = uneasy(-50, -15, 0),
	lookLeft = uneasy(45, 12, 2),
	-- Deep crouch peering at the whirlpool in front.
	peer = {
		Root = { 0, 0, 0, V(0, -0.6, -0.1) },
		Waist = { -20, 0, 0 },
		Neck = { -10, 0, 0 },
		RightShoulder = { 45, 0, 30 },
		RightElbow = { 25, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftShoulder = { 30, 0, -35 },
		LeftElbow = { 25, 0, 0 },
		RightHip = { 50, 0, 0 },
		RightKnee = { -85, 0, 0 },
		RightAnkle = { 35, 0, 0 },
		LeftHip = { 50, 0, 0 },
		LeftKnee = { -85, 0, 0 },
		LeftAnkle = { 35, 0, 0 },
	},
	-- Startle the instant it breaks the surface: shoulders jerk up, head snaps up, free arm
	-- flies up to shield the face, weight pops back onto the heels (a fast hit, then the recoil).
	startle = {
		Root = { 0, 0, 0, V(0, -0.1, 0.35) },
		Waist = { 12, 0, 0 },
		Neck = { 38, 0, 0 },
		RightShoulder = { 60, 0, 30 },
		RightElbow = { 50, 0, 0 },
		RightWrist = { 15, 0, 0 },
		LeftShoulder = { 95, 0, 10 },
		LeftElbow = { 110, 0, 0 },
		RightHip = { 10, 0, 0 },
		RightKnee = { -40, 0, 0 },
		RightAnkle = { 30, 0, 0 },
		LeftHip = { 25, 0, 0 },
		LeftKnee = { -50, 0, 0 },
		LeftAnkle = { 25, 0, 0 },
	},
	-- Knocked back by the serpent: leaning away, looking up, free arm raised, one foot back.
	recoil = {
		Root = { 0, 0, 0, V(0, -0.2, 0.55) },
		Waist = { 18, 0, 0 },
		Neck = { 30, 0, 0 },
		RightShoulder = { 70, 0, 25 },
		RightElbow = { 40, 0, 0 },
		RightWrist = { 20, 0, 0 },
		LeftShoulder = { 65, 0, -30 },
		LeftElbow = { 85, 0, 0 },
		RightHip = { -12, 0, 0 },
		RightKnee = { -30, 0, 0 },
		RightAnkle = { 25, 0, 0 },
		LeftHip = { 40, 0, 0 },
		LeftKnee = { -60, 0, 0 },
		LeftAnkle = { 20, 0, 0 },
	},
	-- Carried up on the spout: arms spread wide, rod high, toes pointed, looking up.
	rise = {
		Root = { 0, 0, 0, V(0, 2.6, 0) },
		Waist = { 8, 0, 0 },
		Neck = { 14, 0, 0 },
		RightShoulder = { 100, 0, 80 },
		RightElbow = { 5, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftShoulder = { 80, 0, -80 },
		LeftElbow = { 10, 0, 0 },
		RightHip = { 12, 0, 0 },
		RightKnee = { -25, 0, 0 },
		RightAnkle = { -25, 0, 0 },
		LeftHip = { 8, 0, 0 },
		LeftKnee = { -15, 0, 0 },
		LeftAnkle = { -25, 0, 0 },
	},
	-- Top of the lift: both hands on the rod laid back over the head, knees tucked.
	top = {
		Root = { 0, 0, 0, V(0, 3.4, 0.15) },
		Waist = { 24, 0, 0 },
		Neck = { -14, 0, 0 },
		RightShoulder = { 176, 0, 5 },
		RightElbow = { 20, 0, 0 },
		RightWrist = { -30, 0, 0 },
		LeftShoulder = { 166, 0, 25 },
		LeftElbow = { 30, 0, 0 },
		RightHip = { 60, 0, 0 },
		RightKnee = { -90, 0, 0 },
		RightAnkle = { 20, 0, 0 },
		LeftHip = { 55, 0, 0 },
		LeftKnee = { -85, 0, 0 },
		LeftAnkle = { 20, 0, 0 },
	},
	-- Slam down into a long low lunge, both arms driving the rod out over the water.
	slam = {
		Root = { 0, 0, 0, V(0, -0.65, -0.9) },
		Waist = { -32, 0, 0 },
		Neck = { 18, 0, 0 },
		RightShoulder = { 100, 0, 0 },
		RightElbow = { 5, 0, 0 },
		RightWrist = { -45, 0, 0 }, -- rod level out over the water, not pointing at the sky
		LeftShoulder = { 95, 0, 30 },
		LeftElbow = { 15, 0, 0 },
		LeftHip = { 70, 0, 0 },
		LeftKnee = { -75, 0, 0 },
		LeftAnkle = { 5, 0, 0 },
		RightHip = { -35, 0, 0 },
		RightKnee = { -30, 0, 0 },
		RightAnkle = { 60, 0, 0 },
	},
	-- The landing compresses: a touch lower and further over the front knee, then holds.
	slamSquash = {
		Root = { 0, 0, 0, V(0, -0.85, -1.0) },
		Waist = { -38, 0, 0 },
		Neck = { 22, 0, 0 },
		RightShoulder = { 95, 0, 0 },
		RightElbow = { 8, 0, 0 },
		RightWrist = { -40, 0, 0 },
		LeftShoulder = { 88, 0, 30 },
		LeftElbow = { 20, 0, 0 },
		LeftHip = { 80, 0, 0 },
		LeftKnee = { -90, 0, 0 },
		LeftAnkle = { 10, 0, 0 },
		RightHip = { -35, 0, 0 },
		RightKnee = { -42, 0, 0 },
		RightAnkle = { 65, 0, 0 },
	},
	-- Rise out of the lunge, free fist punched up as the bobber flies.
	follow = {
		Root = { 0, 8, 0, V(0, -0.2, -0.35) },
		Waist = { -10, 8, 0 },
		Neck = { 12, -15, 0 },
		RightShoulder = { 70, 0, 10 },
		RightElbow = { 25, 0, 0 },
		RightWrist = { -20, 0, 0 },
		LeftShoulder = { 170, 0, -20 },
		LeftElbow = { 10, 0, 0 },
		LeftHip = { 40, 0, 0 },
		LeftKnee = { -40, 0, 0 },
		LeftAnkle = { 0, 0, 0 },
		RightHip = { -10, 0, 0 },
		RightKnee = { -25, 0, 0 },
		RightAnkle = { 35, 0, 0 },
	},
}

Shared.timeline = {
	{ t = 0.35, pose = "brace" },
	{ t = 0.95, pose = "lookRight" },
	{ t = 1.55, pose = "lookLeft" },
	{ t = 2.2, pose = "peer" },
	{ t = 2.55, pose = "peer", stop = true },
	{ t = 2.68, pose = "startle" }, -- snaps up 0.08 s after it breaks the surface
	{ t = 2.9, pose = "recoil" },
	{ t = 3.3, pose = "recoil", stop = true },
	{ t = 4.0, pose = "rise" },
	{ t = 4.35, pose = "top", stop = true },
	{ t = 4.98, pose = "slam" },
	{ t = 5.08, pose = "slamSquash", stop = true }, -- stick the landing
	{ t = 5.3, pose = "slamSquash", stop = true },
	{ t = 5.85, pose = "follow" },
	{ t = 6.54, pose = "fishing", stop = true },
}
Shared.phases = {
	{ t = 0.00, name = "ready" },
	{ t = 2.6, name = "windup" },
	{ t = 4.25, name = "hold" },
	{ t = 4.80, name = "whip" },
}
Shared.release = 4.92
Shared.castSound = 4.82
Shared.spins = {
	{ joint = "Root", channel = "y", from = 3.45, to = 4.3, degrees = 360 }, -- turns once on the spout
}

------------------------------------------------------------------------
-- Camera (caster frame: X = player's right, Y = up from the root, Z = behind the player; the
-- river is in front, about 5 studs down). Behind the player watching the river while it
-- trembles, over the shoulder at the whirlpool, wide as the serpent rears, round the front as
-- they rise, a slow push-in with a dutch tilt in the slow motion, then side-on for the slam.
------------------------------------------------------------------------
local CAMERA_KEYS = {
	{ t = 0.05, pos = V(4, 2, 13), look = V(0, 0.5, -3), fov = 60 },
	{ t = 0.9, pos = V(5, 3, 10), look = V(0, -0.5, -5), fov = 58, roll = 2 }, -- creeping in behind
	{ t = 1.8, pos = V(7.5, 5.5, 5), look = V(-0.5, -5, -10), fov = 58, roll = -3 }, -- high over the right shoulder, down at the whirlpool
	{ t = 2.55, pos = V(7, 0.5, 10.5), look = V(0, 4.5, -7.5), fov = 68 }, -- pulls back wide as it erupts
	{ t = 3.3, pos = V(5.5, -1, 8.5), look = V(0, 6, -6.5), fov = 64, roll = -3 }, -- low, up at the serpent
	{ t = 4.0, pos = V(15, 0, -6), look = V(0, 5, 0), fov = 60, roll = 4 }, -- round the front as they rise
	{ t = 4.4, pos = V(9.5, -3.5, -5.5), look = V(0, 6.8, 0), fov = 56, roll = -7 }, -- slow motion: low from the front-right, up at the sky
	{ t = 4.72, pos = V(8, -3, -4.5), look = V(0, 7, 0.2), fov = 46, roll = -9 }, -- creeping in
	{ t = 4.84, pos = V(16.5, 3, 1.5), look = V(0, 3.2, -1), fov = 60 }, -- swing out side-on for the slam
	{ t = 5.03, pos = V(17, 2.5, 0.5), look = V(-1.5, 2.5, -4), fov = 64 },
}
Shared.camera = {}
for _, key in CAMERA_KEYS do
	table.insert(Shared.camera, {
		t = Shared.realTime(key.t),
		pos = key.pos,
		look = key.look,
		fov = key.fov,
		roll = key.roll or 0,
	})
end

------------------------------------------------------------------------
-- "1 in X" counter: real-time ticks from 1 up to 100.
------------------------------------------------------------------------
local COUNTER = {}
do
	local last = 0
	local function add(real: number, value: number, heavy: boolean?)
		if value > last then
			table.insert(COUNTER, { at = real, value = value, heavy = heavy })
			last = value
		end
	end
	-- Through the tremors: slow at first, then faster.
	for k = 0, 22 do
		local u = k / 22
		add(Shared.realTime(0.15 + 2.35 * u ^ 0.6), math.floor(1 + 23 * u ^ 1.4 + 0.5))
	end
	-- The serpent: a jump, then a rush while they rise.
	add(Shared.realTime(T.emerge + 0.02), 40, true)
	for k = 1, 25 do
		local u = k / 25
		add(Shared.realTime(2.85 + 1.4 * u ^ 0.85), 40 + math.floor(50 * u + 0.5))
	end
	-- Slow motion: 91..99 with widening gaps, the last three heavy, then a breath.
	local gaps = { 0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.45, 0.6, 0.75 }
	local from = Shared.realTime(4.31)
	local hundred = Shared.realTime(T.hundred)
	local total = 0
	for _, g in gaps do
		total += g
	end
	local scale = (hundred - BREATH - from) / total
	local at = from
	for i, g in gaps do
		at += g * scale
		add(at, 90 + i, i >= 7)
	end
	add(hundred, 100, true)
end
Shared.counter = COUNTER

------------------------------------------------------------------------
-- Effects
------------------------------------------------------------------------
local Fx = {}
Fx.__index = Fx

local function block(ctx, size: Vector3, color: Color3, transparency: number?): Part
	local part = ctx.makePart("SecretCastFx", size, CFrame.new(0, -1000, 0), color)
	part.Transparency = transparency or 0
	part.Parent = workspace
	return part
end

function Shared.fx(ctx)
	local self = setmetatable({
		ctx = ctx,
		parts = {}, -- everything to clean up
		sounds = {},
		connections = {},
		drops = {}, -- free-flying blocks
		orbiters = {},
		spout = {},
		history = {}, -- serpent head positions, newest first
		released = false,
		slammed = false,
		dead = false,
		lastAnim = 0,
		nextTick = 1,
		beats = {},
	}, Fx)

	local root = ctx.character:FindFirstChild("HumanoidRootPart")
	self.center = if root then root.Position else ctx.tipPosition()
	local look = if root then root.CFrame.LookVector else V(0, 0, -1)
	self.look = V(look.X, 0, look.Z).Unit
	self.right = self.look:Cross(V(0, 1, 0)).Unit
	-- Where the serpent comes up: on the river in front (or a little out from the feet).
	local spot = ctx.waterSpot or (self.center + self.look * EMERGE_OUT - V(0, 5.5, 0))
	local out = math.max(V(spot.X - self.center.X, 0, spot.Z - self.center.Z).Magnitude, EMERGE_OUT)
	local waterY = math.min(spot.Y, ctx.groundY)
	spot = self.center + self.look * out
	self.emergeAt = V(spot.X, waterY, spot.Z)
	self.isLocal = Players.LocalPlayer ~= nil and Players.LocalPlayer.Character == ctx.character

	for i = 1, ORBITERS do
		local color = if i % 3 == 0 then FOAM elseif i % 3 == 1 then WATER else DEEP
		local size = 0.6 + math.random() * 0.5
		local part = block(ctx, Vector3.one * size, color, 1)
		table.insert(self.parts, part)
		table.insert(self.orbiters, {
			part = part,
			size = size,
			angle = (i / ORBITERS) * math.pi * 2,
			level = (i - 1) / (ORBITERS - 1), -- 0 = by the feet, 1 = above the head
			speed = 5 + math.random() * 2,
			spin = V(math.random(), math.random(), math.random()) * 6,
		})
	end
	for i = 1, SPOUT_BLOCKS do
		local part = block(ctx, Vector3.one, if i % 2 == 0 then FOAM else WATER, 1)
		table.insert(self.parts, part)
		table.insert(self.spout, part)
	end
	-- Water seeping up round the feet: a pool with a foam rim.
	self.pool = block(ctx, V(0.1, 1, 1), WATER, 1)
	self.pool.Shape = Enum.PartType.Cylinder
	self.rim = block(ctx, V(0.1, 1, 1), FOAM, 1)
	self.rim.Shape = Enum.PartType.Cylinder
	table.insert(self.parts, self.pool)
	table.insert(self.parts, self.rim)
	-- Whirlpool on the river: a dark eye with a foam rim and spiral arms.
	self.vortex = block(ctx, V(0.1, 1, 1), DEEP, 1)
	self.vortex.Shape = Enum.PartType.Cylinder
	self.vortexRim = block(ctx, V(0.1, 1, 1), FOAM, 1)
	self.vortexRim.Shape = Enum.PartType.Cylinder
	table.insert(self.parts, self.vortex)
	table.insert(self.parts, self.vortexRim)
	self.streaks = {}
	for i = 1, STREAKS do
		local part = block(ctx, V(0.35, 0.16, 1.8), if i % 2 == 0 then FOAM else LIGHT, 1)
		table.insert(self.parts, part)
		table.insert(self.streaks, part)
	end

	self:_buildSerpent()
	if self.isLocal then
		self:_buildTitle()
		self:_grade()
		self:_scheduleSounds()
	end

	self.connection = RunService.RenderStepped:Connect(function()
		local ok, err = pcall(self._step, self)
		if not ok then
			warn("FishingSecretCast:", err)
			self:Destroy()
		end
	end)
	-- Never outlive a cast that stalls.
	task.delay(30, function()
		self:Destroy()
	end)
	return self
end

------------------------------------------------------------------------
-- Sound beats
------------------------------------------------------------------------
function Fx:_sound(slotId: string, volumeScale: number?, speed: number?): Sound?
	if self.dead or not self.isLocal then
		return nil
	end
	local sound = Shared.MakeSound(slotId, volumeScale, speed)
	table.insert(self.sounds, sound)
	sound:Play()
	if not sound.Looped then
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	end
	return sound
end

function Fx:_fade(sound: Sound?, volume: number, duration: number, destroy: boolean?)
	if not sound or not sound.Parent then
		return
	end
	local tween = TweenService:Create(sound, TweenInfo.new(duration), { Volume = volume })
	if destroy then
		tween.Completed:Once(function()
			sound:Destroy()
		end)
	end
	tween:Play()
end

-- Runs fn at `real` seconds after the click (once), from the frame loop.
function Fx:_at(real: number, fn)
	table.insert(self.beats, { at = real, fn = fn })
end

function Fx:_scheduleSounds()
	local R = Shared.realTime
	self:_at(R(T.tremor), function()
		local rumble = self:_sound("rumble")
		if rumble then
			local full = rumble.Volume
			rumble.Volume = 0
			self:_fade(rumble, full, 1.5)
			self.rumble, self.rumbleFull = rumble, full
		end
	end)
	self:_at(R(T.whirl), function()
		local churn = self:_sound("churn")
		if churn then
			local full = churn.Volume
			churn.Volume = 0
			self:_fade(churn, full, 0.8)
			self.churn = churn
		end
	end)
	self:_at(R(T.emerge), function()
		self:_sound("emerge")
		if self.rumble then
			self:_fade(self.rumble, self.rumbleFull * 1.4, 0.3)
		end
	end)
	-- Time slows: one-shots hit as it starts; reverses/risers are started early to end there.
	local _, slowChoice = Shared.SoundChoice("slowmo")
	local slowAt = R(T.slowIn + 0.12)
	self:_at(if slowChoice.alignEnd then slowAt - (slowChoice.len or 0) else slowAt, function()
		self:_sound("slowmo")
	end)
	self:_at(slowAt + 0.1, function()
		self.heartbeat = self:_sound("heartbeat")
	end)
	-- Breath: everything cuts out before "1 in 100".
	self:_at(R(T.hundred) - BREATH, function()
		self:_fade(self.rumble, 0, 0.15, true)
		self:_fade(self.churn, 0, 0.15, true)
		self:_fade(self.heartbeat, 0, 0.2, true)
		self.rumble, self.churn, self.heartbeat = nil, nil, nil
	end)
	self:_at(R(T.hundred), function()
		self:_sound("stinger")
	end)
	-- Camera tremors building up to the eruption.
	for _, tremor in { { 0.4, 0.08 }, { 0.9, 0.1 }, { 1.3, 0.12 }, { 1.7, 0.16 }, { 2.0, 0.18 }, { 2.25, 0.22 }, { 2.45, 0.26 } } do
		self:_at(R(tremor[1]), function()
			if self.ctx.impact then
				self.ctx.impact(tremor[2], 0, 0.35)
			end
		end)
	end
end

------------------------------------------------------------------------
-- Serpent: a chain of blocks following the head's path. Head with horns, brows, gold slit
-- eyes, teeth, a hinged jaw, cheek frills and whiskers; a crest down the back, pale belly,
-- side scales, front fins and a tail fan.
------------------------------------------------------------------------
local JAW_HINGE = CFrame.new(V(0, -0.45, -0.2) * SERPENT_SCALE)

local function segmentSize(i: number): number
	local u = (i - 1) / (SEGMENTS - 1)
	return 1.45 * (1 - 0.62 * u) * (1 + 0.15 * math.sin(math.pi * math.min(u * 3, 1)))
end

function Fx:_buildSerpent()
	local ctx = self.ctx
	self.segments = {}
	self.allSerpent = {}
	local function piece(list, size: Vector3, color: Color3, offset: CFrame, tag: string?)
		local part = block(ctx, size * SERPENT_SCALE, color, 1)
		table.insert(self.parts, part)
		table.insert(self.allSerpent, part)
		table.insert(list, { part = part, offset = offset.Rotation + offset.Position * SERPENT_SCALE, tag = tag })
	end
	for i = 2, SEGMENTS do
		local s = segmentSize(i)
		local pieces = {}
		piece(pieces, V(s, s * 0.85, s * 1.2), MID, CFrame.new())
		piece(pieces, V(s * 0.8, 0.2, s * 1.1), DEEP, CFrame.new(0, s * 0.45, 0)) -- back plate
		piece(pieces, V(s * 0.7, 0.18, s * 1.05), FOAM, CFrame.new(0, -s * 0.44, 0)) -- belly
		if i % 2 == 0 then -- side scales
			piece(pieces, V(0.16, s * 0.4, s * 0.6), LIGHT, CFrame.new(s * 0.52, 0, 0))
			piece(pieces, V(0.16, s * 0.4, s * 0.6), LIGHT, CFrame.new(-s * 0.52, 0, 0))
		end
		if i <= SEGMENTS - 3 then -- crest, alternating tall and short
			local h = s * (if i % 2 == 1 then 0.75 else 0.45)
			piece(pieces, V(0.22, h, s * 0.55), FOAM, CFrame.new(0, s * 0.45 + h / 2, 0.1) * CFrame.Angles(math.rad(-20), 0, 0))
		end
		if i == 3 then -- front fins
			for _, side in { 1, -1 } do
				piece(
					pieces,
					V(1.5 * s, 0.15, 0.8 * s),
					FOAM,
					CFrame.new(side * (s * 0.5 + 0.6), -s * 0.2, 0.2) * CFrame.Angles(0, side * math.rad(-20), side * math.rad(-25))
				)
			end
		end
		if i == SEGMENTS then -- tail fan
			for _, side in { 1, -1 } do
				piece(pieces, V(0.2, 1.5, 1.1), FOAM, CFrame.new(0, side * 0.45, s * 0.6 + 0.45) * CFrame.Angles(side * math.rad(35), 0, 0))
			end
		end
		table.insert(self.segments, { size = s, pieces = pieces })
	end

	-- Head (forward = -Z). The jaw pieces hinge at JAW_HINGE.
	local head, jaw = {}, {}
	piece(head, V(1.75, 1.35, 1.7), MID, CFrame.new(0, 0.1, 0)) -- skull
	piece(head, V(1.45, 0.2, 1.5), DEEP, CFrame.new(0, 0.8, 0.05)) -- skull plate
	piece(head, V(1.3, 0.75, 1.3), MID, CFrame.new(0, 0.05, -1.35)) -- upper snout
	piece(head, V(1.05, 0.16, 1.15), DEEP, CFrame.new(0, 0.48, -1.35)) -- snout plate
	for _, side in { 1, -1 } do
		piece(head, V(0.2, 0.14, 0.2), DARK, CFrame.new(side * 0.35, 0.47, -1.85)) -- nostril
		piece(head, V(0.16, 0.26, 0.16), FOAM, CFrame.new(side * 0.48, -0.42, -1.55)) -- teeth
		piece(head, V(0.16, 0.26, 0.16), FOAM, CFrame.new(side * 0.4, -0.42, -1.9))
		piece(head, V(0.42, 0.42, 0.42), EYE, CFrame.new(side * 0.82, 0.38, -0.55)) -- eye
		piece(head, V(0.1, 0.36, 0.14), DARK, CFrame.new(side * 1.0, 0.38, -0.55)) -- slit pupil
		piece(head, V(0.5, 0.22, 0.62), DEEP, CFrame.new(side * 0.72, 0.72, -0.55) * CFrame.Angles(0, 0, side * math.rad(-15))) -- brow
		piece(head, V(0.32, 0.32, 0.8), LIGHT, CFrame.new(side * 0.5, 0.95, 0.55) * CFrame.Angles(math.rad(35), 0, 0)) -- horn
		piece(head, V(0.2, 0.2, 0.7), FOAM, CFrame.new(side * 0.5, 1.33, 1.12) * CFrame.Angles(math.rad(50), 0, 0)) -- horn tip
		piece(head, V(0.14, 0.95, 0.95), FOAM, CFrame.new(side * 0.95, 0.05, 0.45) * CFrame.Angles(0, side * math.rad(25), 0)) -- frill
		piece(head, V(0.1, 0.1, 1.4), LIGHT, CFrame.new(side * 0.62, -0.05, -1.75) * CFrame.Angles(0, side * math.rad(-35), 0), "whisker")
		piece(jaw, V(0.15, 0.22, 0.15), FOAM, CFrame.new(side * 0.42, 0.12, -1.25)) -- lower teeth
	end
	piece(jaw, V(1.2, 0.38, 1.6), FOAM, CFrame.new(0, -0.15, -0.85)) -- lower jaw
	self.head, self.jaw = head, jaw
end

function Fx:_serpentVisible(on: boolean)
	for _, part in self.allSerpent do
		part.Transparency = if on then 0 else 1
	end
end

function Fx:_moveHead(pos: Vector3)
	local h = self.history
	if #h == 0 or (h[1] - pos).Magnitude > 0.05 then
		table.insert(h, 1, pos)
	end
	-- Keep only as much path as the body needs.
	local total, keep = 0, #h
	for i = 2, #h do
		total += (h[i] - h[i - 1]).Magnitude
		if total > SEGMENTS * SEGMENT_GAP + 4 then
			keep = i
			break
		end
	end
	for i = #h, keep + 1, -1 do
		h[i] = nil
	end
end

-- Point `distance` studs back along the head's path, and the way the body faces there.
function Fx:_alongPath(distance: number): (Vector3, Vector3)
	local h = self.history
	local walked = 0
	for i = 2, #h do
		local a, b = h[i - 1], h[i]
		local len = (b - a).Magnitude
		if walked + len >= distance and len > 1e-4 then
			return a:Lerp(b, (distance - walked) / len), (a - b).Unit
		end
		walked += len
	end
	local last = h[#h]
	local dir = if #h >= 2 and (h[#h - 1] - last).Magnitude > 1e-4 then (h[#h - 1] - last).Unit else V(0, 1, 0)
	return last - dir * (distance - walked), dir
end

-- Places every serpent block. `faceAt` turns the head to look at a point (rearing up).
function Fx:_placeSerpent(t: number, faceAt: Vector3?, jawOpen: number)
	local parts, cframes = {}, {}
	local function put(part, cf)
		table.insert(parts, part)
		table.insert(cframes, cf)
	end
	local camera = workspace.CurrentCamera.CFrame.Position
	for i, seg in self.segments do
		local pos, dir = self:_alongPath(i * SEGMENT_GAP)
		local near = (pos - camera).Magnitude < 3 + seg.size * SERPENT_SCALE
		if near ~= seg.hidden then
			seg.hidden = near
			for _, p in seg.pieces do
				p.part.LocalTransparencyModifier = if near then 1 else 0
			end
		end
		local up = if math.abs(dir.Y) > 0.95 then self.look else V(0, 1, 0)
		local cf = CFrame.lookAt(pos, pos + dir, up) * CFrame.Angles(0, 0, math.sin(t * 9 - i * 0.7) * 0.12)
		for _, p in seg.pieces do
			put(p.part, cf * p.offset)
		end
	end
	local headPos, dir = self:_alongPath(0)
	if faceAt and (faceAt - headPos).Magnitude > 1e-3 then
		dir = dir:Lerp((faceAt - headPos).Unit, 0.85).Unit
	end
	local up = if math.abs(dir.Y) > 0.95 then self.look else V(0, 1, 0)
	local headCf = CFrame.lookAt(headPos, headPos + dir, up)
	local sway = CFrame.Angles(math.sin(t * 5) * 0.25, math.cos(t * 4) * 0.2, 0)
	for _, h in self.head do
		put(h.part, if h.tag == "whisker" then headCf * h.offset * sway else headCf * h.offset)
	end
	local jawCf = headCf * JAW_HINGE * CFrame.Angles(math.rad(jawOpen), 0, 0) * JAW_HINGE:Inverse()
	for _, j in self.jaw do
		put(j.part, jawCf * j.offset)
	end
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Where the head wants to be while coiling round the rising player.
function Fx:_coilPoint(t: number, feet: number): Vector3
	local ground = self.ctx.groundY
	local rise = smooth((t - T.coil) / (T.top - T.coil))
	local angle = self.coilAngle + (t - T.coil) * 5.2
	local radius = 5.8
	local height = ground + 2 + rise * (feet - ground + 4)
	if t > T.top then
		height = feet + 6.5 + math.sin((t - T.top) * 6) * 0.4 -- circling overhead
	end
	return V(self.center.X + math.cos(angle) * radius, height, self.center.Z + math.sin(angle) * radius)
end

------------------------------------------------------------------------
-- Title + counter (local caster only)
------------------------------------------------------------------------
function Fx:_buildTitle()
	local playerGui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	if not playerGui then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "SecretCastTitle"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 7 -- over the letterbox bars
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.fromScale(0.5, 0.12)
	holder.Size = UDim2.fromOffset(900, 170)
	holder.Parent = gui
	local fit = Instance.new("UIScale")
	fit.Parent = holder
	local function refit()
		local size = workspace.CurrentCamera.ViewportSize
		fit.Scale = math.clamp(math.min(size.X / 1500, size.Y / 900), 0.4, 1.4)
	end
	refit()
	table.insert(self.connections, workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refit))

	local function label(name: string, y: number, height: number, color: Color3, stroke: number): (TextLabel, UIScale)
		local text = Instance.new("TextLabel")
		text.Name = name
		text.BackgroundTransparency = 1
		text.AnchorPoint = Vector2.new(0.5, 0.5)
		text.Position = UDim2.new(0.5, 0, 0, y)
		text.Size = UDim2.fromOffset(900, height)
		text.Font = Enum.Font.FredokaOne
		text.TextSize = height
		text.TextColor3 = color
		text.TextTransparency = 1
		text.Parent = holder
		local outline = Instance.new("UIStroke")
		outline.Color = Color3.new(0, 0, 0)
		outline.Thickness = stroke
		outline.Transparency = 1
		outline.Parent = text
		local scale = Instance.new("UIScale")
		scale.Parent = text
		return text, scale
	end
	self.title, self.titleScale = label("Title", 40, 76, TITLE_GOLD, 5)
	self.title.Text = "SECRET CAST"
	self.odds, self.oddsScale = label("Odds", 118, 56, Color3.new(1, 1, 1), 4)
	gui.Parent = playerGui
	self.titleGui = gui
end

local function show(text: TextLabel?, visible: boolean, duration: number)
	if not text then
		return
	end
	local goal = if visible then 0 else 1
	TweenService:Create(text, TweenInfo.new(duration), { TextTransparency = goal }):Play()
	local stroke = text:FindFirstChildOfClass("UIStroke")
	if stroke then
		TweenService:Create(stroke, TweenInfo.new(duration), { Transparency = goal }):Play()
	end
end

local function pop(scale: UIScale?, from: number, duration: number, style: Enum.EasingStyle?)
	if not scale then
		return
	end
	scale.Scale = from
	TweenService:Create(scale, TweenInfo.new(duration, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

function Fx:_tick(entry)
	if not self.odds then
		return
	end
	if entry.value == 1 then
		show(self.odds, true, 0.25)
	end
	self.odds.Text = "1 in " .. entry.value
	if entry.value >= 100 then
		-- Lands: gold, slammed down big, the title stamps again.
		self.odds.TextColor3 = TITLE_GOLD
		pop(self.oddsScale, 2.2, 0.45, Enum.EasingStyle.Back)
		pop(self.titleScale, 1.5, 0.4, Enum.EasingStyle.Back)
		self.title.Rotation = -4
		TweenService:Create(self.title, TweenInfo.new(0.5, Enum.EasingStyle.Elastic), { Rotation = 0 }):Play()
		-- Cleared as the throw goes out (Release), or soon after if it never does.
		task.delay(1.6, function()
			self:_hideTitle()
		end)
		return
	end
	local ratio = entry.value / 100
	self.odds.TextColor3 = Color3.new(1, 1, 1):Lerp(TITLE_GOLD, ratio * ratio * 0.6)
	if entry.heavy then
		pop(self.oddsScale, 1.45, 0.35)
		self:_sound("tick", 1.6, 0.75 + ratio * 0.2)
	else
		pop(self.oddsScale, 1.15, 0.12)
		self:_sound("tick", 1, 0.9 + ratio * 0.5)
	end
end

function Fx:_hideTitle()
	if self.dead or self.titleHidden or not self.title then
		return
	end
	self.titleHidden = true
	show(self.title, false, 0.25)
	show(self.odds, false, 0.25)
end

function Fx:_grade()
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "SecretCastGrade"
	grade.Parent = workspace.CurrentCamera
	table.insert(self.parts, grade)
	self.grade = grade
end

------------------------------------------------------------------------
-- Free blocks
------------------------------------------------------------------------
function Fx:_fling(pos: Vector3, vel: Vector3, size: number, color: Color3, life: number, gravity: number?)
	local part = block(self.ctx, Vector3.one * size, color, 0.05)
	part.CFrame = CFrame.new(pos)
	table.insert(self.drops, {
		part = part,
		pos = pos,
		vel = vel,
		spin = V(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 14,
		age = 0,
		life = life,
		size = size,
		gravity = gravity or GRAVITY,
	})
end

function Fx:_feetY(): number
	local y = math.huge
	for _, name in { "LeftFoot", "RightFoot", "Left Leg", "Right Leg" } do
		local foot = self.ctx.character:FindFirstChild(name)
		if foot then
			y = math.min(y, foot.Position.Y - foot.Size.Y / 2)
		end
	end
	return if y == math.huge then self.ctx.groundY else y
end

------------------------------------------------------------------------
-- Per frame
------------------------------------------------------------------------
function Fx:_step()
	if self.dead then
		return
	end
	local ctx = self.ctx
	local now = os.clock()
	local real = now - ctx.start
	local t = Shared.animTime(real)
	local dt = math.clamp(t - self.lastAnim, 0, 1 / 20) -- animation time: slows with the cast
	self.lastAnim = t
	local ground = ctx.groundY
	local feet = math.max(self:_feetY(), ground)
	local lift = feet - ground -- how high the spout has carried them

	-- Timed beats (sounds, tremors) and the counter.
	for i = #self.beats, 1, -1 do
		local beat = self.beats[i]
		if real >= beat.at then
			table.remove(self.beats, i)
			beat.fn()
		end
	end
	while COUNTER[self.nextTick] and real >= COUNTER[self.nextTick].at do
		self:_tick(COUNTER[self.nextTick])
		self.nextTick += 1
	end
	if self.title and not self.titleShown and t >= T.emerge then
		self.titleShown = true
		show(self.title, true, 0.15)
		pop(self.titleScale, 2.4, 0.4, Enum.EasingStyle.Back)
	end

	-- Tremors: water hops out of the ground round the feet, more and more often.
	if t >= T.tremor and t < T.emerge then
		local rate = 4 + 30 * smooth((t - T.tremor) / (T.emerge - T.tremor))
		self.hopClock = (self.hopClock or 0) + dt * rate
		while self.hopClock >= 1 do
			self.hopClock -= 1
			local angle, r = math.random() * math.pi * 2, 1 + math.random() * 5
			self:_fling(
				V(self.center.X + math.cos(angle) * r, ground + 0.15, self.center.Z + math.sin(angle) * r),
				V(math.random() - 0.5, 5 + math.random() * 6, math.random() - 0.5),
				0.22 + math.random() * 0.18,
				if math.random() < 0.5 then FOAM else WATER,
				0.55
			)
		end
	end

	-- The pool round the feet, drained after the slam.
	local seep = smooth((t - T.seep) / (T.seepFull - T.seep))
	if seep > 0 and not self.poolGone then
		local d = 11 * seep
		local flat = CFrame.Angles(0, 0, math.pi / 2)
		self.pool.Size = V(0.1, d, d)
		self.pool.CFrame = CFrame.new(self.center.X, ground + 0.06, self.center.Z) * flat
		self.pool.Transparency = 0.3
		self.rim.Size = V(0.1, d + 0.8, d + 0.8)
		self.rim.CFrame = CFrame.new(self.center.X, ground + 0.04, self.center.Z) * flat
		self.rim.Transparency = 0.45
	end

	-- The whirlpool's eye on the river: opens up, spins faster, closes as the serpent bursts out.
	if not self.vortexGone then
		local open = smooth((t - T.whirl) / 0.9) * (1 - smooth((t - T.emerge - 0.1) / 0.4))
		if t > T.emerge + 0.5 then
			self.vortexGone = true
			open = 0
		end
		local at = self.emergeAt
		local flat = CFrame.Angles(0, 0, math.pi / 2)
		local d = 8 * open
		self.vortex.Size = V(0.1, d, d)
		self.vortex.CFrame = CFrame.new(at.X, at.Y + 0.08, at.Z) * flat
		self.vortex.Transparency = if open > 0.01 then 0.15 else 1
		self.vortexRim.Size = V(0.1, d + 1.2, d + 1.2)
		self.vortexRim.CFrame = CFrame.new(at.X, at.Y + 0.05, at.Z) * flat
		self.vortexRim.Transparency = if open > 0.01 then 0.25 else 1
		self.swirl = (self.swirl or 0) + dt * (2 + 7 * smooth((t - T.whirl) / 1.1))
		for i, part in self.streaks do
			local u = (i - 1) / (STREAKS - 1)
			local r = (0.8 + 3.2 * u) * open
			local a = self.swirl * (1.6 - u * 0.8) + i * 2.4
			local p = V(at.X + math.cos(a) * r, at.Y + 0.14, at.Z + math.sin(a) * r)
			local tangent = V(-math.sin(a), 0, math.cos(a))
			part.CFrame = CFrame.lookAt(p, p + tangent)
			part.Transparency = if open > 0.05 then 0.1 else 1
		end
	end

	-- Whirlpool: blocks spin up on the river, then gather round the player, climb with them
	-- and pull into the rod.
	if not self.released then
		local appear = smooth((t - T.whirl) / 0.5)
		local speedUp = 0.3 + 0.7 * smooth((t - T.whirl) / 1.1)
		local move = smooth((t - T.emerge) / 0.8) -- from the river to round the player
		local gather = smooth((t - T.gather) / (Shared.release - T.gather))
		local tip = ctx.tipPosition()
		local hub = self.emergeAt:Lerp(V(self.center.X, ground, self.center.Z), move)
		for i, o in self.orbiters do
			o.angle += o.speed * dt * speedUp * (1 + gather * 2)
			local radius = (3.9 + 0.9 * move - 1.4 * smooth((t - T.lift) / 0.7)) * (0.8 + 0.2 * math.sin(t * 3 + i))
			local height = hub.Y + 0.45 + o.level * move * (lift + 5.5) + math.sin(t * 4 + i * 0.7) * 0.25
			local ring = V(hub.X + math.cos(o.angle) * radius, height, hub.Z + math.sin(o.angle) * radius)
			local pos = ring:Lerp(tip + V(math.cos(o.angle), math.sin(o.angle * 1.3) * 0.6, math.sin(o.angle)) * 1.7, gather)
			o.part.Size = Vector3.one * o.size * (1 - 0.45 * gather)
			o.part.CFrame = CFrame.new(pos) * CFrame.Angles(o.spin.X * t, o.spin.Y * t, o.spin.Z * t)
			o.part.Transparency = 1 - appear * 0.9
		end
	end

	-- Spout: a wobbling column of blocks from the ground up to the feet while they're lifted.
	local spoutOn = t >= T.lift and not self.slammed and lift > 0.15
	for i, part in self.spout do
		if spoutOn then
			local a = (i - 0.5) / SPOUT_BLOCKS
			local width = 3.4 - a * 1.2 + math.sin(t * 9 + i) * 0.25
			part.Size = V(width, lift / SPOUT_BLOCKS + 0.5, width)
			part.CFrame = CFrame.new(
				self.center.X + math.sin(t * 7 + i) * 0.15,
				ground + a * lift,
				self.center.Z + math.cos(t * 6 + i) * 0.15
			) * CFrame.Angles(0, t * 4 + i * 0.6, 0)
			part.Transparency = 0.12
		else
			part.Transparency = 1
		end
	end
	if spoutOn then
		self.sprayClock = (self.sprayClock or 0) + dt
		while self.sprayClock > 0.025 do
			self.sprayClock -= 0.025
			local angle = math.random() * math.pi * 2
			self:_fling(
				V(self.center.X, feet, self.center.Z),
				V(math.cos(angle) * 7, 6 + math.random() * 6, math.sin(angle) * 7),
				0.3 + math.random() * 0.3,
				if math.random() < 0.5 then FOAM else WATER,
				0.8
			)
		end
	end

	-- Serpent.
	if t >= T.emerge and not self.serpentGone then
		if not self.serpentOut then
			self.serpentOut = true
			self:_emerge()
		end
		local head, faceAt, jawOpen = nil, nil, 8 + math.sin(t * 7) * 8
		local playerHead = V(self.center.X, feet + 4.5, self.center.Z)
		local rearAt = self.emergeAt
			+ V(0, REAR_HEIGHT + math.sin(t * 2.3) * 0.5, 0)
			- self.look * 1.5
			+ self.right * math.sin(t * 1.7) * 0.9
		if self.diveFrom then
			-- Dive into the water after the bobber, then vanish.
			local u = (now - self.diveFrom) / 0.7
			head = self.diveAt + self.diveDir * (u * 6) - V(0, u * u * 14, 0)
			if u >= 1 then
				self.serpentGone = true
				self:_serpentVisible(false)
			end
		elseif self.released and self.releasedAt then
			local bob = ctx.bobberPosition()
			if bob then
				local vel = if self.lastBob then (bob - self.lastBob) else V(0, 0, 0)
				self.lastBob = bob
				if vel.Magnitude > 0.05 then
					self.flyDir = if self.flyDir then self.flyDir:Lerp(vel.Unit, 0.3).Unit else vel.Unit
				end
				local dir = self.flyDir or self.look
				local side = dir:Cross(V(0, 1, 0))
				side = if side.Magnitude > 1e-3 then side.Unit else V(1, 0, 0)
				local up = side:Cross(dir).Unit
				local a = (now - self.releasedAt) * 9
				local fly = bob + dir * 3 + (side * math.cos(a) + up * math.sin(a)) * 1.9
				head = self.releaseHead:Lerp(fly, smooth((now - self.releasedAt) / 0.25))
			end
		elseif t < T.coil then
			-- Bursts up out of the river and rears over the player, roaring.
			local up = smooth((t - T.emerge) / 0.4)
			head = (self.emergeAt - V(0, 4, 0)):Lerp(rearAt, up)
			faceAt = if up >= 1 then playerHead else nil
			jawOpen = 20 + math.abs(math.sin(t * 5)) * 22
		else
			if not self.coilAngle then
				local offset = rearAt - self.center
				self.coilAngle = math.atan2(offset.Z, offset.X)
			end
			head = rearAt:Lerp(self:_coilPoint(t, feet), smooth((t - T.coil) / 0.45))
		end
		if head and not self.serpentGone then
			self:_moveHead(head)
			self:_placeSerpent(t, faceAt, jawOpen)
		end
	end

	-- Slam: feet hit the ground, the spout collapses and water bursts out along the floor.
	if not self.slammed and t >= T.slam then
		self:_slam()
	end

	-- Bobber in flight: a few drops shed behind it.
	if self.released and not self.landed then
		local pos = ctx.bobberPosition()
		if pos then
			self.trailClock = (self.trailClock or 0) + dt
			while self.trailClock > 0.05 do
				self.trailClock -= 0.05
				self:_fling(
					pos + V(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 0.6,
					V(math.random() - 0.5, 1 + math.random(), math.random() - 0.5) * 3,
					0.25 + math.random() * 0.2,
					if math.random() < 0.5 then FOAM else WATER,
					0.45
				)
			end
		end
	end

	-- Colour grade: a little drained through the build-up, cool and contrasty in the slow motion.
	if self.grade then
		local tense = smooth((t - T.tremor) / 2) * (1 - smooth((t - T.hundred) / 0.2))
		local slow = math.clamp(1 - (Shared.speedAt(t) - 0.12) / 0.88, 0, 1)
		self.grade.Contrast = 0.06 * tense + 0.14 * slow
		self.grade.Saturation = -0.15 * tense - 0.15 * slow
		self.grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(205, 225, 255), slow)
	end

	-- Free blocks (animation time, so they hang in the air during the slow motion).
	for i = #self.drops, 1, -1 do
		local d = self.drops[i]
		d.age += dt
		if d.age >= d.life then
			d.part:Destroy()
			table.remove(self.drops, i)
		else
			d.vel += V(0, -d.gravity * dt, 0)
			d.pos += d.vel * dt
			local fade = d.age / d.life
			d.part.Size = Vector3.one * d.size * (1 - fade * 0.6)
			d.part.CFrame = CFrame.new(d.pos) * CFrame.Angles(d.spin.X * d.age, d.spin.Y * d.age, d.spin.Z * d.age)
			d.part.Transparency = 0.05 + fade * fade * 0.95
		end
	end

	-- Done once everything has settled after the landing (or long after the slam if it never lands).
	if #self.drops == 0 and ((self.landed and now - self.landed > 2.5) or t > 25) then
		self:Destroy()
	end
end

function Fx:_emerge()
	local ctx = self.ctx
	local at = self.emergeAt
	self:_serpentVisible(true)
	ctx.splash(at, 2.2)
	if ctx.impact then
		ctx.impact(0.7, 8, 0.6)
	end
	-- A column of water thrown up with it.
	for i = 1, 30 do
		local angle = math.random() * math.pi * 2
		local out = 2 + math.random() * 5
		self:_fling(
			at + V(math.cos(angle), 0, math.sin(angle)) * math.random(),
			V(math.cos(angle) * out, 18 + math.random() * 16, math.sin(angle) * out),
			0.5 + math.random() * 0.6,
			if i % 3 == 0 then FOAM elseif i % 3 == 1 then WATER else DEEP,
			1.4
		)
	end
end

function Fx:_slam()
	self.slammed = true
	local ctx = self.ctx
	local base = V(self.center.X, ctx.groundY + 0.3, self.center.Z)
	self:_sound("slam")
	ctx.splash(base, 2.2)
	if ctx.impact then
		ctx.impact(0.5, 7, 0.5)
	end
	-- Shockwave: two rings of blocks skidding out along the ground, plus the spout falling apart.
	for ringIndex = 1, 2 do
		local count = 30
		for i = 1, count do
			local angle = (i / count) * math.pi * 2 + ringIndex * 0.1
			local dir = V(math.cos(angle), 0, math.sin(angle))
			self:_fling(
				base + dir * 1.5,
				dir * (if ringIndex == 1 then 22 else 12) * (0.85 + math.random() * 0.3)
					+ V(0, 4 + ringIndex * 3 + math.random() * 4, 0),
				0.55 + math.random() * 0.45,
				if i % 2 == 0 then FOAM else WATER,
				0.8
			)
		end
	end
	for _, part in self.spout do
		for _ = 1, 3 do
			self:_fling(
				part.Position + V(math.random() - 0.5, 0, math.random() - 0.5) * 2,
				V(math.random() - 0.5, 0.5 + math.random(), math.random() - 0.5) * 8,
				0.4 + math.random() * 0.4,
				WATER,
				0.8
			)
		end
		part.Transparency = 1
	end
	for _, o in self.orbiters do
		o.part.Transparency = 1
	end
	-- The pool drains away.
	self.poolGone = true
	for _, part in { self.pool, self.rim } do
		TweenService:Create(part, TweenInfo.new(0.8), { Transparency = 1 }):Play()
	end
end

function Fx:Release()
	if self.dead or self.released then
		return
	end
	self.released = true
	self.releasedAt = os.clock()
	self:_hideTitle()
	self.releaseHead = self.history[1] or self.ctx.tipPosition()
	-- The gathered whirlpool bursts off the rod tip after the bobber.
	local tip = self.ctx.tipPosition()
	for _, o in self.orbiters do
		self:_fling(
			o.part.Position,
			(o.part.Position - tip + V(0, 0.01, 0)).Unit * 6 + self.look * 14 + V(0, 6, 0),
			o.part.Size.X,
			o.part.Color,
			0.6
		)
		o.part.Transparency = 1
	end
end

-- Geyser where it lands, and the serpent dives in after the bobber.
function Fx:Land(target: Vector3)
	if self.dead or self.landed then
		return
	end
	self.landed = os.clock()
	local ctx = self.ctx
	if self.serpentOut and not self.serpentGone then
		self.diveFrom = os.clock()
		self.diveAt = self.history[1] or target
		self.diveDir = if self.flyDir then V(self.flyDir.X, 0, self.flyDir.Z).Unit else self.look
	end
	self:_sound("geyser")
	ctx.splash(target, 2.6)
	for i = 1, 44 do
		local angle = math.random() * math.pi * 2
		local out = math.random() * 4
		self:_fling(
			target + V(math.cos(angle), 0, math.sin(angle)) * math.random() * 1.2,
			V(math.cos(angle) * out, 28 + math.random() * 22, math.sin(angle) * out),
			0.7 + math.random() * 0.8,
			if i % 3 == 0 then FOAM elseif i % 3 == 1 then WATER else DEEP,
			2 + math.random() * 0.6,
			34
		)
	end
	task.delay(0.35, function()
		if not self.dead then
			ctx.splash(target, 1.8)
		end
	end)
end

function Fx:Destroy()
	if self.dead then
		return
	end
	self.dead = true
	if self.connection then
		self.connection:Disconnect()
	end
	for _, connection in self.connections do
		connection:Disconnect()
	end
	-- Loops stop at once; one-shots still playing are left to finish after a natural end.
	local cutShort = not self.landed
	for _, sound in self.sounds do
		if sound.Parent and (cutShort or sound.Looped) then
			sound:Destroy()
		end
	end
	for _, part in self.parts do
		part:Destroy()
	end
	for _, d in self.drops do
		d.part:Destroy()
	end
	table.clear(self.drops)
	if self.titleGui then
		self.titleGui:Destroy()
	end
end

return Shared
