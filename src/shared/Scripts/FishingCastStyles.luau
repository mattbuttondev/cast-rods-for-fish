--[[
	FishingCastStyles
	A library of cast animations (Shared.Library, by name) and which one each rod uses
	(Shared.ByRod, Configs.Rods Id = the character's "Rod" attribute). FishingCast calls
	Shared.For(character); nil (e.g. the Basic rod) keeps FishingCast's own overhead whip (its
	POSES / TIMELINE / PHASES). Training pads always use the normal cast (cast option defaultStyle).

	The server can select a style by name for a cast, including the admin cast picker override
	("Default" = the normal overhead whip). Shared.PickerOrder lists what the picker offers.

	Each style:
		poses     { [name]: pose } in FishingCast's pose format: joint = { pitch, yaw, roll, offset? }
		          (degrees; pitch swings arms/legs forward (+) or tilts torso/head back (+), yaw turns
		          left (+), roll moves a hanging limb toward the body's right (+), offset Root only:
		          +Y lifts the body off the ground (a jump), -Z moves it forward (a lunge)).
		          A timeline key may also name one of FishingCast's POSES (e.g. "fishing").
		          Arm angles are easy to get wrong: an arm pitched forward makes the rod point UP;
		          a wrist pitch of about -45 brings it back level.
		timeline  { t, pose, stop? }: the body passes smoothly through each pose (`stop` = brief rest)
		phases    { t, name }: "ready" "windup" "hold" "whip" for FishingCast's onPhase
		drawTime  optional time to draw the rod and start the reel sound once the pose lifts it clear
		release   seconds from the click the bobber leaves the rod (camera starts chasing it then)
		castSound when the rod whoosh plays (just before release)
		spins     optional { { joint, channel ("p" | "y" | "r"), from, to, degrees } }: full turns
		          of a joint added on top of the spline, eased in and out over [from, to] (Root "y" =
		          the whole body spins; RightWrist "p" = the rod twirls in the hand). Keep degrees a
		          multiple of 360 so there's nothing to unwind afterwards.

	Keep release between ~1.25 and ~1.5 s and the end near 3 s: the cast camera path
	(FishingCamera CAST_PATH) runs to 1.65 s on the same clock.
]]

local V = Vector3.new

local Shared = {}
local Library = {}
Shared.Library = Library

------------------------------------------------------------------------
-- Bamboo: laid-back and playful. Twirls the rod in the hand like a baton, turns away, then a
-- flat one-handed sidearm flick (like skipping a stone) with a little skip-hop onto the front foot.
------------------------------------------------------------------------
Library.SkipFlick = {
	poses = {
		-- Easy stance, rod held out to twirl.
		ready = {
			Root = { 0, -5, 0, V(0, -0.1, 0) },
			Waist = { 0, -5, 0 },
			Neck = { 5, 10, 0 },
			RightShoulder = { 70, 0, 25 },
			RightElbow = { 25, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 10, 0, -15 },
			LeftElbow = { 30, 0, 0 },
			RightHip = { 10, 0, 0 },
			RightKnee = { -18, 0, 0 },
			RightAnkle = { 8, 0, 0 },
			LeftHip = { 10, 0, 0 },
			LeftKnee = { -18, 0, 0 },
			LeftAnkle = { 8, 0, 0 },
		},
		-- Turn away and draw the rod back level at the right side; free hand points at the water.
		windup = {
			Root = { 0, -45, 0, V(0, -0.2, 0) },
			Waist = { 0, -25, 0 },
			Neck = { 0, 65, 0 },
			RightShoulder = { -15, 0, 75 },
			RightElbow = { 15, 0, 0 },
			RightWrist = { 35, 0, 10 },
			LeftShoulder = { 75, 45, 0 },
			LeftElbow = { 10, 0, 0 },
			RightHip = { 25, 0, 0 },
			RightKnee = { -40, 0, 0 },
			RightAnkle = { 15, 0, 0 },
			LeftHip = { 30, 0, 0 },
			LeftKnee = { -18, 0, 0 },
			LeftAnkle = { -12, 0, 0 },
		},
		hold = {
			Root = { 0, -55, 0, V(0, -0.25, 0) },
			Waist = { 0, -30, 0 },
			Neck = { 0, 72, 0 },
			RightShoulder = { -20, 0, 80 },
			RightElbow = { 12, 0, 0 },
			RightWrist = { 40, 0, 15 },
			LeftShoulder = { 78, 52, 0 },
			LeftElbow = { 8, 0, 0 },
			RightHip = { 30, 0, 0 },
			RightKnee = { -50, 0, 0 },
			RightAnkle = { 20, 0, 0 },
			LeftHip = { 35, 0, 0 },
			LeftKnee = { -20, 0, 0 },
			LeftAnkle = { -15, 0, 0 },
		},
		-- Sweep flat across the body with a skip: up off the ground, back foot kicked up behind.
		whip = {
			Root = { 0, 25, 0, V(0, 0.45, -0.3) },
			Waist = { -10, 25, 0 },
			Neck = { 5, -45, 0 },
			RightShoulder = { 80, -10, 30 },
			RightElbow = { 5, 0, 0 },
			RightWrist = { -45, 0, -10 },
			LeftShoulder = { -25, 0, -30 },
			LeftElbow = { 35, 0, 0 },
			LeftHip = { 40, 0, 0 },
			LeftKnee = { -35, 0, 0 },
			LeftAnkle = { 0, 0, 0 },
			RightHip = { -30, 0, 0 },
			RightKnee = { -70, 0, 0 },
			RightAnkle = { 30, 0, 0 },
		},
		-- Land light on the front foot, free hand shading the eyes to watch it go.
		follow = {
			Root = { 0, 12, 0, V(0, -0.2, -0.15) },
			Waist = { -5, 10, 0 },
			Neck = { 5, -15, 0 },
			RightShoulder = { 60, -5, 10 },
			RightElbow = { 20, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 140, 30, 0 },
			LeftElbow = { 110, 0, 0 },
			LeftHip = { 25, 0, 0 },
			LeftKnee = { -30, 0, 0 },
			LeftAnkle = { 5, 0, 0 },
			RightHip = { -5, 0, 0 },
			RightKnee = { -20, 0, 0 },
			RightAnkle = { 15, 0, 0 },
		},
	},
	timeline = {
		{ t = 0.30, pose = "ready" },
		{ t = 0.95, pose = "windup" },
		{ t = 1.12, pose = "hold", stop = true },
		{ t = 1.40, pose = "whip" },
		{ t = 2.05, pose = "follow" },
		{ t = 2.80, pose = "fishing", stop = true },
	},
	phases = {
		{ t = 0.00, name = "ready" },
		{ t = 0.30, name = "windup" },
		{ t = 0.95, name = "hold" },
		{ t = 1.12, name = "whip" },
	},
	release = 1.3,
	castSound = 1.16,
	spins = {
		{ joint = "RightWrist", channel = "r", from = 0.22, to = 0.78, degrees = 360 }, -- baton twirl (roll keeps the tip off the floor)
	},
}

------------------------------------------------------------------------
-- Carbon: a two-handed power cast. Deep, slow load with the rod laid back over the head, a
-- leaping step forward, and a long low landing lunge that drives the rod out.
------------------------------------------------------------------------
Library.PowerLeap = {
	poses = {
		-- Athletic stance, both hands on the rod.
		ready = {
			Root = { 0, 0, 0, V(0, -0.3, 0) },
			Waist = { -10, 0, 0 },
			Neck = { 8, 0, 0 },
			RightShoulder = { 70, 0, 0 },
			RightElbow = { 35, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 65, 0, 30 },
			LeftElbow = { 50, 0, 0 },
			RightHip = { 30, 0, 0 },
			RightKnee = { -55, 0, 0 },
			RightAnkle = { 25, 0, 0 },
			LeftHip = { 30, 0, 0 },
			LeftKnee = { -55, 0, 0 },
			LeftAnkle = { 25, 0, 0 },
		},
		-- Load up: both arms high, rod laid back over the head, sinking onto the back foot.
		windup = {
			Root = { 0, -8, 0, V(0, -0.35, 0.2) },
			Waist = { 20, -5, 0 },
			Neck = { -12, 8, 0 },
			RightShoulder = { 168, 0, 5 },
			RightElbow = { 25, 0, 0 },
			RightWrist = { -25, 0, 0 },
			LeftShoulder = { 160, 0, 25 },
			LeftElbow = { 35, 0, 0 },
			RightHip = { 50, 0, 0 },
			RightKnee = { -75, 0, 0 },
			RightAnkle = { 25, 0, 0 },
			LeftHip = { 40, 0, 0 },
			LeftKnee = { -12, 0, 0 },
			LeftAnkle = { -28, 0, 0 },
		},
		-- Fully loaded: as deep and as far back as it goes.
		hold = {
			Root = { 0, -12, 0, V(0, -0.5, 0.3) },
			Waist = { 28, -6, 0 },
			Neck = { -18, 10, 0 },
			RightShoulder = { 178, 0, 5 },
			RightElbow = { 22, 0, 0 },
			RightWrist = { -32, 0, 0 },
			LeftShoulder = { 170, 0, 25 },
			LeftElbow = { 30, 0, 0 },
			RightHip = { 58, 0, 0 },
			RightKnee = { -85, 0, 0 },
			RightAnkle = { 27, 0, 0 },
			LeftHip = { 48, 0, 0 },
			LeftKnee = { -15, 0, 0 },
			LeftAnkle = { -33, 0, 0 },
		},
		-- Leap: springs forward off the back foot, front knee driving up, rod coming over.
		leap = {
			Root = { 0, -4, 0, V(0, 0.55, -0.5) },
			Waist = { -5, -2, 0 },
			Neck = { 5, 4, 0 },
			RightShoulder = { 150, 0, 3 },
			RightElbow = { 12, 0, 0 },
			RightWrist = { -15, 0, 0 },
			LeftShoulder = { 140, 0, 28 },
			LeftElbow = { 20, 0, 0 },
			LeftHip = { 75, 0, 0 },
			LeftKnee = { -70, 0, 0 },
			LeftAnkle = { 10, 0, 0 },
			RightHip = { -25, 0, 0 },
			RightKnee = { -55, 0, 0 },
			RightAnkle = { 40, 0, 0 },
		},
		-- Land in a long low lunge, both arms punching the rod out over the water.
		whip = {
			Root = { 0, 0, 0, V(0, -0.62, -0.9) },
			Waist = { -32, 0, 0 },
			Neck = { 18, 0, 0 },
			RightShoulder = { 100, 0, 0 },
			RightElbow = { 5, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 95, 0, 30 },
			LeftElbow = { 15, 0, 0 },
			LeftHip = { 70, 0, 0 },
			LeftKnee = { -75, 0, 0 },
			LeftAnkle = { 5, 0, 0 },
			RightHip = { -35, 0, 0 },
			RightKnee = { -30, 0, 0 },
			RightAnkle = { 60, 0, 0 },
		},
		-- Hold the lunge a moment, both hands still on the rod, pointing it after the bobber.
		follow = {
			Root = { 0, 0, 0, V(0, -0.28, -0.6) },
			Waist = { -15, 0, 0 },
			Neck = { 10, 0, 0 },
			RightShoulder = { 80, 0, 5 },
			RightElbow = { 20, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 75, 0, 30 },
			LeftElbow = { 30, 0, 0 },
			LeftHip = { 50, 0, 0 },
			LeftKnee = { -50, 0, 0 },
			LeftAnkle = { 5, 0, 0 },
			RightHip = { -20, 0, 0 },
			RightKnee = { -25, 0, 0 },
			RightAnkle = { 40, 0, 0 },
		},
	},
	timeline = {
		{ t = 0.25, pose = "ready" },
		{ t = 0.85, pose = "windup" },
		{ t = 1.15, pose = "hold", stop = true },
		{ t = 1.30, pose = "leap" },
		{ t = 1.48, pose = "whip" },
		{ t = 2.15, pose = "follow" },
		{ t = 2.90, pose = "fishing", stop = true },
	},
	phases = {
		{ t = 0.00, name = "ready" },
		{ t = 0.25, name = "windup" },
		{ t = 0.85, name = "hold" },
		{ t = 1.15, name = "whip" },
	},
	release = 1.38,
	castSound = 1.26,
}

------------------------------------------------------------------------
-- Golden: show-off. Crouch, leap into a tucked double spin (720) with the rod held high, land
-- low straight into the overhead coil, whip, and punch a fist up as the bobber flies.
------------------------------------------------------------------------
Library.SpinJump = {
	poses = {
		-- Crouch to spring, rod out to the side.
		ready = {
			Root = { 0, 15, 0, V(0, -0.55, 0) },
			Waist = { -10, 10, 0 },
			Neck = { 5, -5, 0 },
			RightShoulder = { 80, 0, 45 },
			RightElbow = { 20, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 20, 0, -35 },
			LeftElbow = { 25, 0, 0 },
			RightHip = { 45, 0, 0 },
			RightKnee = { -80, 0, 0 },
			RightAnkle = { 35, 0, 0 },
			LeftHip = { 45, 0, 0 },
			LeftKnee = { -80, 0, 0 },
			LeftAnkle = { 35, 0, 0 },
		},
		-- In the air: knees tucked up, arms flung wide, rod held high.
		air = {
			Root = { 0, 0, 0, V(0, 1.7, 0) },
			Waist = { 5, 0, 0 },
			Neck = { -5, 0, 0 },
			RightShoulder = { 100, 0, 80 },
			RightElbow = { 5, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 80, 0, -80 },
			LeftElbow = { 10, 0, 0 },
			RightHip = { 75, 0, 0 },
			RightKnee = { -100, 0, 0 },
			RightAnkle = { 20, 0, 0 },
			LeftHip = { 65, 0, 0 },
			LeftKnee = { -95, 0, 0 },
			LeftAnkle = { 20, 0, 0 },
		},
		-- Land low, already coiled for the overhead whip.
		hold = {
			Root = { 0, -38, 0, V(0, -0.6, 0) },
			Waist = { 15, -30, 0 },
			Neck = { -5, 62, 0 },
			RightShoulder = { 150, 0, 15 },
			RightElbow = { 10, 0, 0 },
			RightWrist = { -15, 0, 0 },
			LeftShoulder = { 88, 62, 0 },
			LeftElbow = { 8, 0, 0 },
			RightHip = { 50, 0, 0 },
			RightKnee = { -85, 0, 0 },
			RightAnkle = { 35, 0, 0 },
			LeftHip = { 55, 0, 0 },
			LeftKnee = { -25, 0, 0 },
			LeftAnkle = { -30, 0, 0 },
		},
		whip = {
			Root = { 0, 15, 0, V(0, -0.45, -0.3) },
			Waist = { -25, 20, 0 },
			Neck = { 12, -30, 0 },
			RightShoulder = { 70, -10, 0 },
			RightElbow = { 8, 0, 0 },
			RightWrist = { -5, 0, 0 },
			LeftShoulder = { -25, 0, -15 },
			LeftElbow = { 20, 0, 0 },
			LeftHip = { 45, 0, 0 },
			LeftKnee = { -55, 0, 0 },
			LeftAnkle = { 10, 0, 0 },
			RightHip = { -20, 0, 0 },
			RightKnee = { -30, 0, 0 },
			RightAnkle = { 50, 0, 0 },
		},
		-- Flourish: free fist punched up high while the bobber flies.
		follow = {
			Root = { 0, 10, 0, V(0, -0.15, -0.15) },
			Waist = { -8, 12, 0 },
			Neck = { 12, -20, 0 },
			RightShoulder = { 65, 0, 10 },
			RightElbow = { 28, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 170, 0, -20 },
			LeftElbow = { 10, 0, 0 },
			LeftHip = { 35, 0, 0 },
			LeftKnee = { -35, 0, 0 },
			LeftAnkle = { 0, 0, 0 },
			RightHip = { -10, 0, 0 },
			RightKnee = { -25, 0, 0 },
			RightAnkle = { 35, 0, 0 },
		},
	},
	timeline = {
		{ t = 0.28, pose = "ready" },
		{ t = 0.72, pose = "air" },
		{ t = 1.12, pose = "hold", stop = true },
		{ t = 1.45, pose = "whip" },
		{ t = 2.15, pose = "follow" },
		{ t = 2.95, pose = "fishing", stop = true },
	},
	phases = {
		{ t = 0.00, name = "ready" },
		{ t = 0.28, name = "windup" },
		{ t = 1.00, name = "hold" },
		{ t = 1.12, name = "whip" },
	},
	release = 1.32,
	castSound = 1.2,
	spins = {
		{ joint = "Root", channel = "y", from = 0.36, to = 1.08, degrees = -720 }, -- jumping double spin
	},
}

------------------------------------------------------------------------
-- TEMPORARY: the 10 alternatives being picked from (Scripts/FishingCastStylesNew).
------------------------------------------------------------------------
local Alternatives = require(script.Parent:WaitForChild("FishingCastStylesNew"))
Shared.PickerOrder = {}
for _, name in Alternatives.Order do
	Library[name] = Alternatives[name]
	table.insert(Shared.PickerOrder, { Id = name, Name = Alternatives[name].name })
end

------------------------------------------------------------------------
-- Secret Cast: selected by FishingServer, regardless of the equipped rod.
------------------------------------------------------------------------
Library.Secret = require(script.Parent:WaitForChild("FishingSecretCast"))
table.insert(Shared.PickerOrder, 1, { Id = "Secret", Name = "Secret Cast (1/100)" })

------------------------------------------------------------------------
-- Which style each rod uses (a rod not listed keeps the normal overhead whip).
------------------------------------------------------------------------
Shared.ByRod = {
	Bamboo = "Pitcher",
	Carbon = "Lumberjack",
	Golden = "HammerSpin",
	Titanium = "FlyFisher",
}

-- The style for a character's next cast, or nil for FishingCast's own overhead whip.
function Shared.For(character: Model, castStyle: string?)
	if castStyle == "Default" then
		return nil
	elseif castStyle and Library[castStyle] then
		return Library[castStyle]
	end
	local name = Shared.ByRod[character:GetAttribute("Rod")]
	return name and Library[name]
end

return Shared
