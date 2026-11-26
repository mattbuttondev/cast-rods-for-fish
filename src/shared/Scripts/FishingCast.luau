--[[
	FishingCast (client only)
	Full-body procedural casting animation for one character: crouch, coil up with the
	rod overhead, whip through into a lunge, fling the bobber out to the water, then hold
	the rod while the bobber floats.

	The body follows one smooth spline through the key POSES (see TIMELINE), so it flows
	from pose to pose instead of stopping at each one. Joints are posed by overriding their
	animation Transform every frame, right after the Animator runs; that gives the same
	pose on every avatar, works for Motor6D and AnimationConstraint rigs and needs no
	uploaded animation. Every client runs this for every caster, so everyone sees the cast.

	The bobber swings on its line (simple rope physics, kept above the ground) until it is
	released mid-whip, then arcs out over the water. Long casts land after one natural-
	looking arc and skip across the water like a stone the rest of the way, each hop
	shorter and lower than the last.

	When something bites, the bobber is tugged under; then the catch: the player yanks the
	rod back, the creature bursts out of the water in front of them, arcs up and dangles
	from the rod tip on the line, thrashing, until the rod is reeled in.

	local caster = FishingCast.new(character)
	caster:cast(targetPosition, {
		onPhase = function(phase) end, -- "ready" "windup" "hold" "whip" "release" "landed"
		onDone = function(landed) end,
		music = false, -- optional: skip the "Running Faster C" bed (training pads)
	})
	caster:bite()
	caster:catch(creatureName)
	caster:reel()
	caster:destroy()
]]

local Local = {}
local Shared = {}

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Models = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Models")
local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local ROD_TEMPLATE = Models:WaitForChild("FishingRod")
local BOBBER_TEMPLATE = Models:WaitForChild("Bobber")
local SOUNDS = SoundService -- Reel, Cast, Flight (loop), Skip, Land
local FishingCreatures = require(Scripts:WaitForChild("FishingCreatures"))
local FishingHaulStyles = require(Scripts:WaitForChild("FishingHaulStyles"))
local FishingHaulMachines = require(Scripts:WaitForChild("FishingHaulMachines"))
local BaitModels = require(Scripts:WaitForChild("BaitModels"))

local V = Vector3.new

--[[
	Poses. Each joint entry is { pitch, yaw, roll, offset? } in degrees, rotating the joint
	inside its parent part:
		pitch  arms/legs swing forward (+) or back (-); torso and head tilt back (+) or forward (-)
		yaw    turn left (+) or right (-)
		roll   tip sideways; + moves a hanging limb toward the body's right
		offset moves the joint (Root only: lowers the hips for a crouch)
	Joints left out of a pose follow the player's own animation.
	For a flat foot, ankle = -(hip + knee).
]]
local POSES = {
	-- Sink into a crouch with the rod raised in front.
	ready = {
		Root = { 0, -15, 0, V(0, -0.2, 0) },
		Waist = { -5, -10, 0 },
		Neck = { 0, 22, 0 },
		RightShoulder = { 75, 0, 10 },
		RightElbow = { 30, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftShoulder = { 40, 0, 0 },
		LeftElbow = { 40, 0, 0 },
		RightHip = { 20, 0, 0 },
		RightKnee = { -35, 0, 0 },
		RightAnkle = { 15, 0, 0 },
		LeftHip = { 20, 0, 0 },
		LeftKnee = { -35, 0, 0 },
		LeftAnkle = { 15, 0, 0 },
	},
	-- Coil: twist away and lean back, rod up over the shoulder, free arm aimed at the water.
	windup = {
		Root = { 0, -35, 0, V(0, -0.3, 0) },
		Waist = { 12, -25, 0 },
		Neck = { -5, 55, 0 },
		RightShoulder = { 145, 0, 15 },
		RightElbow = { 10, 0, 0 },
		RightWrist = { -15, 0, 0 },
		LeftShoulder = { 85, 55, 0 },
		LeftElbow = { 10, 0, 0 },
		RightHip = { 35, 0, 0 },
		RightKnee = { -60, 0, 0 },
		RightAnkle = { 25, 0, 0 },
		LeftHip = { 30, 0, 0 },
		LeftKnee = { -15, 0, 0 },
		LeftAnkle = { -15, 0, 0 },
	},
	-- Fully loaded, the instant before the whip.
	hold = {
		Root = { 0, -38, 0, V(0, -0.35, 0) },
		Waist = { 15, -30, 0 },
		Neck = { -5, 62, 0 },
		RightShoulder = { 150, 0, 15 },
		RightElbow = { 10, 0, 0 },
		RightWrist = { -15, 0, 0 },
		LeftShoulder = { 88, 62, 0 },
		LeftElbow = { 8, 0, 0 },
		RightHip = { 38, 0, 0 },
		RightKnee = { -66, 0, 0 },
		RightAnkle = { 28, 0, 0 },
		LeftHip = { 32, 0, 0 },
		LeftKnee = { -14, 0, 0 },
		LeftAnkle = { -18, 0, 0 },
	},
	-- Whipped through, lunging onto the front foot.
	whip = {
		Root = { 0, 15, 0, V(0, -0.45, 0) },
		Waist = { -25, 20, 0 },
		Neck = { 12, -30, 0 },
		RightShoulder = { 40, -10, 0 },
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
	-- Follow-through while the bobber flies.
	follow = {
		Root = { 0, 10, 0, V(0, -0.3, 0) },
		Waist = { -15, 12, 0 },
		Neck = { 8, -20, 0 },
		RightShoulder = { 50, -5, 0 },
		RightElbow = { 10, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftShoulder = { -10, 0, -10 },
		LeftElbow = { 15, 0, 0 },
		LeftHip = { 35, 0, 0 },
		LeftKnee = { -40, 0, 0 },
		LeftAnkle = { 5, 0, 0 },
		RightHip = { -15, 0, 0 },
		RightKnee = { -20, 0, 0 },
		RightAnkle = { 35, 0, 0 },
	},
	-- Waiting for a bite: rod held out, everything else back to normal.
	fishing = {
		RightShoulder = { 50, 0, 0 },
		RightElbow = { 12, 0, 0 },
		RightWrist = { 0, 0, 0 },
	},
	-- Something's on the line: lean back and heave the rod up.
	yank = {
		Root = { 0, 8, 0, V(0, -0.25, 0) },
		Waist = { 14, 8, 0 },
		Neck = { 6, -6, 0 },
		RightShoulder = { 92, 0, 12 },
		RightElbow = { 22, 0, 0 },
		RightWrist = { -10, 0, 0 },
		LeftShoulder = { 70, 25, 0 },
		LeftElbow = { 55, 0, 0 },
		LeftHip = { 28, 0, 0 },
		LeftKnee = { -22, 0, 0 },
		LeftAnkle = { -6, 0, 0 },
		RightHip = { -14, 0, 0 },
		RightKnee = { -28, 0, 0 },
		RightAnkle = { 42, 0, 0 },
	},
	-- Holding the catch up to look at it.
	admire = {
		Root = { 0, 4, 0, V(0, -0.1, 0) },
		Waist = { 5, 4, 0 },
		Neck = { 12, -10, 0 },
		RightShoulder = { 80, 0, 10 },
		RightElbow = { 20, 0, 0 },
		RightWrist = { -5, 0, 0 },
		LeftShoulder = { 35, 15, -10 },
		LeftElbow = { 35, 0, 0 },
	},
	-- Quick yank up when reeling in.
	reel = {
		RightShoulder = { 80, 0, 0 },
		RightElbow = { 25, 0, 0 },
		RightWrist = { 0, 0, 0 },
	},
	-- Hauling against something big: low, leaning back, both hands on the rod, front foot braced.
	strain = {
		Root = { 0, 5, 0, V(0, -0.5, 0.2) },
		Waist = { 22, 5, 0 },
		Neck = { -14, -4, 0 },
		RightShoulder = { 74, 0, 12 },
		RightElbow = { 35, 0, 0 },
		RightWrist = { -10, 0, 0 },
		LeftShoulder = { 74, 28, 0 },
		LeftElbow = { 48, 0, 0 },
		LeftHip = { 36, 0, 0 },
		LeftKnee = { -30, 0, 0 },
		LeftAnkle = { -6, 0, 0 },
		RightHip = { -10, 0, 0 },
		RightKnee = { -40, 0, 0 },
		RightAnkle = { 50, 0, 0 },
	},
	-- Heaving the rod up high, leaning right back.
	strainHeave = {
		Root = { 0, 6, 0, V(0, -0.55, 0.35) },
		Waist = { 25, 6, 0 },
		Neck = { -16, -4, 0 },
		RightShoulder = { 95, 0, 14 },
		RightElbow = { 25, 0, 0 },
		RightWrist = { -10, 0, 0 },
		LeftShoulder = { 88, 30, 0 },
		LeftElbow = { 40, 0, 0 },
		LeftHip = { 42, 0, 0 },
		LeftKnee = { -28, 0, 0 },
		LeftAnkle = { -14, 0, 0 },
		RightHip = { -12, 0, 0 },
		RightKnee = { -42, 0, 0 },
		RightAnkle = { 54, 0, 0 },
	},
	-- Yanked forward by the catch: bent over, arms dragged out but the rod still held up.
	lurch = {
		Root = { 0, -5, 0, V(0, -0.35, -0.45) },
		Waist = { -20, -5, 0 },
		Neck = { 14, 6, 0 },
		RightShoulder = { 66, 0, 6 },
		RightElbow = { 14, 0, 0 },
		RightWrist = { -12, 0, 0 },
		LeftShoulder = { 66, 22, 0 },
		LeftElbow = { 22, 0, 0 },
		LeftHip = { 48, 0, 0 },
		LeftKnee = { -52, 0, 0 },
		LeftAnkle = { 4, 0, 0 },
		RightHip = { -22, 0, 0 },
		RightKnee = { -18, 0, 0 },
		RightAnkle = { 40, 0, 0 },
	},
	-- Dragged toward the edge, teetering, free arm flung out for balance.
	stumble = {
		Root = { 0, -10, -6, V(0, -0.25, -0.7) },
		Waist = { -24, -8, 6 },
		Neck = { 18, 10, 0 },
		RightShoulder = { 64, 0, 4 },
		RightElbow = { 12, 0, 0 },
		RightWrist = { -12, 0, 0 },
		LeftShoulder = { 130, -20, -30 },
		LeftElbow = { 20, 0, 0 },
		LeftHip = { 60, 0, 0 },
		LeftKnee = { -45, 0, 0 },
		LeftAnkle = { -10, 0, 0 },
		RightHip = { -30, 0, 0 },
		RightKnee = { -10, 0, 0 },
		RightAnkle = { 35, 0, 0 },
	},
	-- Teetering the other way, windmilling, nearly in.
	stumble2 = {
		Root = { 0, 8, 6, V(0, -0.3, -0.75) },
		Waist = { -26, 8, -6 },
		Neck = { 20, -8, 0 },
		RightShoulder = { 62, 0, 4 },
		RightElbow = { 10, 0, 0 },
		RightWrist = { -12, 0, 0 },
		LeftShoulder = { 70, 30, -70 },
		LeftElbow = { 10, 0, 0 },
		LeftHip = { 66, 0, 0 },
		LeftKnee = { -40, 0, 0 },
		LeftAnkle = { -14, 0, 0 },
		RightHip = { -34, 0, 0 },
		RightKnee = { -6, 0, 0 },
		RightAnkle = { 36, 0, 0 },
	},
	-- Recovered: wide, low stance, heels dug in.
	dig = {
		Root = { 0, 10, 0, V(0, -0.7, 0.3) },
		Waist = { 20, 8, 0 },
		Neck = { -10, -6, 0 },
		RightShoulder = { 80, 0, 12 },
		RightElbow = { 30, 0, 0 },
		RightWrist = { -12, 0, 0 },
		LeftShoulder = { 78, 30, 0 },
		LeftElbow = { 45, 0, 0 },
		LeftHip = { 50, 0, -8 },
		LeftKnee = { -55, 0, 0 },
		LeftAnkle = { 5, 0, 0 },
		RightHip = { -20, 0, 8 },
		RightKnee = { -45, 0, 0 },
		RightAnkle = { 65, 0, 0 },
	},
	-- The last heave lands them on their backside, rod still up, a hand behind them.
	fallBack = {
		Root = { 0, 0, 0, V(0, -1.75, 0.5) },
		Waist = { 16, 0, 0 },
		Neck = { -4, 0, 0 },
		RightShoulder = { 120, 0, 10 },
		RightElbow = { 20, 0, 0 },
		RightWrist = { -10, 0, 0 },
		LeftShoulder = { -35, 0, -20 },
		LeftElbow = { 5, 0, 0 },
		LeftHip = { 80, 0, -6 },
		LeftKnee = { -20, 0, 0 },
		LeftAnkle = { -20, 0, 0 },
		RightHip = { 75, 0, 6 },
		RightKnee = { -35, 0, 0 },
		RightAnkle = { -10, 0, 0 },
	},
	-- Still sitting, gazing up at what they caught.
	sitAdmire = {
		Root = { 0, 0, 0, V(0, -1.75, 0.5) },
		Waist = { 10, 0, 0 },
		Neck = { 16, -10, 0 },
		RightShoulder = { 105, 0, 10 },
		RightElbow = { 22, 0, 0 },
		RightWrist = { -6, 0, 0 },
		LeftShoulder = { -30, 0, -20 },
		LeftElbow = { 5, 0, 0 },
		LeftHip = { 80, 0, -6 },
		LeftKnee = { -25, 0, 0 },
		LeftAnkle = { -15, 0, 0 },
		RightHip = { 72, 0, 6 },
		RightKnee = { -40, 0, 0 },
		RightAnkle = { -5, 0, 0 },
	},
	-- Waving the crane over (it's on their left / right); "2" is the other end of the wave.
	waveLeft = {
		Root = { 0, 10, 0, V(0, -0.15, 0) },
		Waist = { 6, 18, 0 },
		Neck = { 8, 40, 0 },
		RightShoulder = { 60, 0, 10 },
		RightElbow = { 30, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftShoulder = { 160, 0, -40 },
		LeftElbow = { 20, 0, 0 },
	},
	waveLeft2 = {
		Root = { 0, 10, 0, V(0, -0.15, 0) },
		Waist = { 6, 18, 0 },
		Neck = { 8, 40, 0 },
		RightShoulder = { 60, 0, 10 },
		RightElbow = { 30, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftShoulder = { 150, 0, -10 },
		LeftElbow = { 70, 0, 0 },
	},
	waveRight = {
		Root = { 0, -10, 0, V(0, -0.15, 0) },
		Waist = { 6, -18, 0 },
		Neck = { 8, -40, 0 },
		RightShoulder = { 60, 0, 10 },
		RightElbow = { 30, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftShoulder = { 165, -25, 15 },
		LeftElbow = { 20, 0, 0 },
	},
	waveRight2 = {
		Root = { 0, -10, 0, V(0, -0.15, 0) },
		Waist = { 6, -18, 0 },
		Neck = { 8, -40, 0 },
		RightShoulder = { 60, 0, 10 },
		RightElbow = { 30, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftShoulder = { 150, -25, 40 },
		LeftElbow = { 70, 0, 0 },
	},
	-- Arms up, rod and all: got it!
	cheer = {
		Root = { 0, 0, 0, V(0, 0.15, 0) },
		Waist = { 10, 0, 0 },
		Neck = { 20, 0, 0 },
		RightShoulder = { 160, 0, 15 },
		RightElbow = { 10, 0, 0 },
		RightWrist = { -10, 0, 0 },
		LeftShoulder = { 165, 0, -25 },
		LeftElbow = { 15, 0, 0 },
	},
	cheer2 = {
		Root = { 0, 0, 0, V(0, -0.25, 0) },
		Waist = { 4, 0, 0 },
		Neck = { 14, 0, 0 },
		RightShoulder = { 140, 0, 20 },
		RightElbow = { 30, 0, 0 },
		RightWrist = { -10, 0, 0 },
		LeftShoulder = { 145, 0, -35 },
		LeftElbow = { 40, 0, 0 },
	},
	-- Craning up at the helicopter, shading their eyes.
	lookUp = {
		Root = { 0, 0, 0, V(0, -0.2, 0) },
		Waist = { 14, 0, 0 },
		Neck = { 35, 0, 0 },
		RightShoulder = { 65, 0, 10 },
		RightElbow = { 28, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftShoulder = { 130, 35, 0 },
		LeftElbow = { 105, 0, 0 },
	},
	-- Everything back to the player's own animation.
	none = {},
}

-- The cast, in seconds from the click. The body passes smoothly through each pose;
-- `stop` poses come to a brief rest (the top of the back-cast, and the end).
local TIMELINE = {
	{ t = 0.35, pose = "ready" },
	{ t = 1.05, pose = "windup" },
	{ t = 1.30, pose = "hold", stop = true },
	{ t = 1.62, pose = "whip" },
	{ t = 2.25, pose = "follow" },
	{ t = 2.95, pose = "fishing", stop = true },
}
local PHASES = {
	{ t = 0.00, name = "ready" },
	{ t = 0.35, name = "windup" },
	{ t = 1.05, name = "hold" },
	{ t = 1.30, name = "whip" },
}
local ROD_SPAWN_TIME = 0.2 -- rod appears once the arm has lifted it clear of the ground
local RELEASE_TIME = 1.47 -- mid-whip, while the rod still points up and forward
-- Flight: one main arc, then (for long casts) skips across the water.
-- The main arc is always the biggest hop: this share of the whole cast, within limits.
local MAIN_ARC_SHARE = 0.3
local MAIN_ARC_MIN, MAIN_ARC_MAX = 180, 750
local MAIN_ARC_HEIGHT = 0.3 -- main arc peaks about this fraction of its length above the line...
local MAIN_ARC_HEIGHT_MAX = 26 -- ...capped at this many studs
local SKIP_LENGTH = 250 -- rough length of a skip; sets how many skips a long cast gets
local SKIP_MAX_COUNT = 7
local SKIP_SHRINK = 0.8 -- each skip is this much shorter (and lower) than the one before
local SKIP_HEIGHT = 0.07 -- skip peaks at this fraction of its length...
local SKIP_HEIGHT_MIN, SKIP_HEIGHT_MAX = 2, 25 -- ...within these limits
local HOP_TIME_BASE = 0.3 -- each hop takes base + length / speed seconds
local HOP_SPEED = 170 -- studs per second near the rod
local SPEEDUP_FROM = 300 -- further out than this, the bobber flies a little faster
local SPEEDUP_POWER = 0.45 -- gentle climb: a far hop is quicker, not a blur
local RECAST_REEL_TIME = 0.45 -- recasting: pull the bobber back to the rod first
local REEL_SOUND_TIME = 0.2 -- reel winding up as the rod comes out (runs through the wind-up)
local CAST_SOUND_TIME = 1.32 -- rod whoosh, timed so it peaks as the rod whips through
local FLIGHT_SOUND_FADE = 0.25 -- seconds to fade the flight wind in/out
local SKIP_SOUND_GAIN = 2.5 -- loud enough to cut through the cast music
local SKIP_SOUND_FALLOFF = 0.96 -- each skip splash is this much quieter than the last

local REEL_TIME = 0.35
local LOWER_TIME = 0.35

-- Bite: the bobber bobs up a touch, then is tugged under.
local BITE_TIME = 0.25
local BITE_DEPTH = 1.4

-- Catch, in seconds from the yank. The body heaves back and settles holding the rod up;
-- the creature rises from below, breaks the surface, arcs up to the rod and swings there.
local CATCH_TIMELINE = {
	{ t = 0.18, pose = "yank" },
	{ t = 0.7, pose = "yank" },
	{ t = 1.6, pose = "admire", stop = true },
}
local CATCH_RISE_TIME = 0.06 -- starts up from below...
local CATCH_BREACH_TIME = 0.26 -- ...breaks the surface...
local CATCH_ARC_TIME = 0.95 -- ...and reaches the rod, then swings on the line
local CATCH_DEPTH = 3 -- starts this far under the surface
local CATCH_ARC_HEIGHT = 4 -- the arc to the rod bulges about this far above a straight line
local CATCH_WATER_GAP = 4 -- comes up this far out past where the water starts
local CATCH_LINE_MAX = 2.6 -- rod tip to mouth while dangling...
local CATCH_LINE_MIN = 1.2 -- ...shortened so long catches clear the floor
local CATCH_HOOK_GAP = 0.9 -- the bobber rides this far up the line from the mouth
local CATCH_GRAVITY = V(0, -70, 0)
local CATCH_DAMPING = 0.985
local CATCH_CALM_TIME = 2.2 -- seconds for the frantic thrashing out of the water to ease off
local CATCH_DRIP_TIME = 1.2 -- drips water this long after leaving the water

local ROD_TILT = 35 -- rod angle below the hand's forward axis
-- While a catch is on, the rod tip is kept this far above the water: both arms are lifted
-- just enough (measured from last frame's tip), and let back down slowly once it's clear.
local TIP_CLEARANCE = 1.2 -- studs above the water surface
local TIP_SLACK = 0.6 -- the lift only relaxes once the tip is this much higher again
local TIP_LIFT_GAIN = 160 -- degrees per second per stud the tip is too low
local TIP_LIFT_RELAX = 25 -- degrees per second
local TIP_LIFT_MAX = 70
local LINE_LENGTH = 1.2 -- how far the bobber dangles below the rod tip
local BOBBER_RADIUS = 0.35
local ROPE_GRAVITY = V(0, -90, 0)
local ROPE_DAMPING = 0.985
local SPLASH_COLOR = Color3.fromRGB(190, 240, 255)

local JOINT_NAMES = {
	"Root",
	"Waist",
	"Neck",
	"RightShoulder",
	"RightElbow",
	"RightWrist",
	"LeftShoulder",
	"LeftElbow",
	"RightHip",
	"RightKnee",
	"RightAnkle",
	"LeftHip",
	"LeftKnee",
	"LeftAnkle",
}

type JointMap = { [string]: { string } }

local R15_JOINTS: JointMap = {
	Root = { "LowerTorso", "Root" },
	Waist = { "UpperTorso", "Waist" },
	Neck = { "Head", "Neck" },
	RightShoulder = { "RightUpperArm", "RightShoulder" },
	RightElbow = { "RightLowerArm", "RightElbow" },
	RightWrist = { "RightHand", "RightWrist" },
	LeftShoulder = { "LeftUpperArm", "LeftShoulder" },
	LeftElbow = { "LeftLowerArm", "LeftElbow" },
	RightHip = { "RightUpperLeg", "RightHip" },
	RightKnee = { "RightLowerLeg", "RightKnee" },
	RightAnkle = { "RightFoot", "RightAnkle" },
	LeftHip = { "LeftUpperLeg", "LeftHip" },
	LeftKnee = { "LeftLowerLeg", "LeftKnee" },
	LeftAnkle = { "LeftFoot", "LeftAnkle" },
}

-- R6 has no elbows or knees, so only the body, head and arms are posed.
local R6_JOINTS: JointMap = {
	Root = { "HumanoidRootPart", "RootJoint" },
	Neck = { "Torso", "Neck" },
	RightShoulder = { "Torso", "Right Shoulder" },
	LeftShoulder = { "Torso", "Left Shoulder" },
}

Shared.__index = Shared

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

-- Runs step(alpha) every frame for `duration` seconds. Returns false if `alive()` turns false.
function Local.Run(duration, style, direction, step, alive)
	local start = os.clock()
	while true do
		if not alive() then
			return false
		end
		local alpha = if duration > 0 then math.min((os.clock() - start) / duration, 1) else 1
		step(TweenService:GetValue(alpha, style, direction))
		if alpha >= 1 then
			return true
		end
		RunService.RenderStepped:Wait()
	end
end

function Local.Lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function Local.Bezier(p0: Vector3, p1: Vector3, p2: Vector3, s: number): Vector3
	local u = 1 - s
	return p0 * (u * u) + p1 * (2 * u * s) + p2 * (s * s)
end

-- Faster the further the hop lands from where the cast left the rod.
function Local.CastSpeed(distanceOut: number): number
	return HOP_SPEED * math.max(1, distanceOut / SPEEDUP_FROM) ^ SPEEDUP_POWER
end

-- A hop from `a` to `b` peaking `height` studs above the straight line between them.
-- (A quadratic curve peaks halfway to its control point, so the control sits at 2x.)
function Local.MakeHop(a: Vector3, b: Vector3, height: number, startTime: number, speed: number)
	local length = (V(b.X, 0, b.Z) - V(a.X, 0, a.Z)).Magnitude
	return {
		from = a,
		to = b,
		control = a:Lerp(b, 0.5) + V(0, height * 2, 0),
		start = startTime,
		duration = HOP_TIME_BASE + length / speed,
	}
end

-- Plans the bobber's flight from the rod tip to the target: a main arc onto the water,
-- then skips that shrink in length and height until they reach the target.
function Local.PlanFlight(from: Vector3, target: Vector3)
	local flatFrom = V(from.X, target.Y, from.Z)
	local total = (target - flatFrom).Magnitude
	local direction = if total > 1e-3 then (target - flatFrom).Unit else V(0, 0, -1)
	local function distanceOut(point: Vector3): number
		return (V(point.X, 0, point.Z) - V(flatFrom.X, 0, flatFrom.Z)).Magnitude
	end

	local mainLength = math.min(total, math.clamp(total * MAIN_ARC_SHARE, MAIN_ARC_MIN, MAIN_ARC_MAX))
	local mainEnd = flatFrom + direction * mainLength
	local mainHeight = math.min(mainLength * MAIN_ARC_HEIGHT, MAIN_ARC_HEIGHT_MAX)
	local hops = { Local.MakeHop(from, mainEnd, mainHeight, 0, Local.CastSpeed(mainLength)) }

	local remaining = total - mainLength
	if remaining > 1 then
		local count = math.clamp(math.round(remaining / SKIP_LENGTH), 1, SKIP_MAX_COUNT)
		-- First skip length so the shrinking series adds up exactly to what's left.
		local length = remaining * (1 - SKIP_SHRINK) / (1 - SKIP_SHRINK ^ count)
		local at = mainEnd
		for i = 1, count do
			local nextPoint = if i == count then target else at + direction * length
			local height = math.clamp(length * SKIP_HEIGHT, SKIP_HEIGHT_MIN, SKIP_HEIGHT_MAX)
			local prev = hops[#hops]
			table.insert(
				hops,
				Local.MakeHop(
					at,
					nextPoint,
					height,
					prev.start + prev.duration,
					Local.CastSpeed(distanceOut(nextPoint))
				)
			)
			at = nextPoint
			length *= SKIP_SHRINK
		end
	else
		hops[1] = Local.MakeHop(from, target, mainHeight, 0, Local.CastSpeed(total))
	end
	return hops
end

-- Top of the stage's water part for a riverbed hit: a BasePart named "Water" beside the
-- hit part or one of its ancestors (stages keep Water and Riverbed in one folder).
function Local.WaterTopAbove(hit: RaycastResult): number?
	local node = hit.Instance
	while node and node.Parent and node ~= workspace do
		local water = node.Parent:FindFirstChild("Water")
		if water and water:IsA("BasePart") and water ~= hit.Instance then
			return water.Position.Y + water.Size.Y / 2
		end
		node = node.Parent
	end
	return nil
end

-- Rotation of the joint's frame inside its parent part (C0, or Attachment0 on newer rigs).
function Local.JointRotation(joint: Instance): CFrame?
	if joint:IsA("Motor6D") then
		return joint.C0.Rotation
	elseif joint:IsA("AnimationConstraint") and joint.Attachment0 then
		return joint.Attachment0.CFrame.Rotation
	end
	return nil
end

------------------------------------------------------------------------
-- Pose spline. Each key holds 7 channels per joint: pitch, yaw, roll, offset x/y/z, weight.
-- Cubic Hermite between keys with Catmull-Rom tangents, so speed carries through poses.
------------------------------------------------------------------------
function Local.ChannelsFromPose(pose)
	local out = {}
	for _, name in JOINT_NAMES do
		local e = pose[name]
		if e then
			local o = e[4] or Vector3.zero
			out[name] = { e[1], e[2], e[3], o.X, o.Y, o.Z, 1 }
		else
			out[name] = { 0, 0, 0, 0, 0, 0, 0 }
		end
	end
	return out
end

function Local.AddTangents(keys)
	for i, key in keys do
		key.tangents = {}
		for _, name in JOINT_NAMES do
			local m = {}
			for c = 1, 7 do
				if key.stop or i == 1 or i == #keys then
					m[c] = 0
				else
					local prev, nxt = keys[i - 1], keys[i + 1]
					m[c] = (nxt.values[name][c] - prev.values[name][c]) / (nxt.t - prev.t)
				end
			end
			key.tangents[name] = m
		end
	end
end

function Local.SamplePose(keys, t: number)
	local last = keys[#keys]
	local a, b = last, last
	if t < last.t then
		for i = 1, #keys - 1 do
			if t < keys[i + 1].t then
				a, b = keys[i], keys[i + 1]
				break
			end
		end
	end
	local pose = {}
	if a == b then
		for _, name in JOINT_NAMES do
			local v = a.values[name]
			pose[name] = { p = v[1], y = v[2], r = v[3], o = V(v[4], v[5], v[6]), w = v[7] }
		end
		return pose
	end

	local h = b.t - a.t
	local s = math.clamp((t - a.t) / h, 0, 1)
	local s2, s3 = s * s, s * s * s
	local h00 = 2 * s3 - 3 * s2 + 1
	local h10 = (s3 - 2 * s2 + s) * h
	local h01 = -2 * s3 + 3 * s2
	local h11 = (s3 - s2) * h
	for _, name in JOINT_NAMES do
		local va, vb = a.values[name], b.values[name]
		local ma, mb = a.tangents[name], b.tangents[name]
		local v = {}
		for c = 1, 7 do
			v[c] = h00 * va[c] + h10 * ma[c] + h01 * vb[c] + h11 * mb[c]
		end
		pose[name] = { p = v[1], y = v[2], r = v[3], o = V(v[4], v[5], v[6]), w = v[7] }
	end
	return pose
end

------------------------------------------------------------------------
-- Splash effect
------------------------------------------------------------------------
function Local.MakeFxPart(name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	return part
end

------------------------------------------------------------------------
-- Sounds (3D, so every player hears casts from where they happen)
------------------------------------------------------------------------

-- Plays a copy of SOUNDS[name] on `parent`; it cleans itself up when done.
function Local.PlayOn(name: string, parent: Instance, volumeScale: number?, pitch: number?): Sound?
	local template = SOUNDS:FindFirstChild(name)
	if not template then
		return nil
	end
	local sound = template:Clone()
	sound.Volume = template.Volume * (volumeScale or 1)
	sound.PlaybackSpeed = pitch or 1
	sound.Parent = parent
	sound:Play()
	if not sound.Looped then
		sound.Ended:Once(function()
			sound:Destroy()
		end)
		Debris:AddItem(sound, 6)
	end
	return sound
end

-- Plays a one-shot sound at a point in the world.
function Local.PlayAt(name: string, position: Vector3, volumeScale: number?, pitch: number?)
	local holder = Instance.new("Attachment")
	holder.Name = "FishingSound"
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	Debris:AddItem(holder, 6)
	Local.PlayOn(name, holder, volumeScale, pitch)
end

function Local.FadeSound(sound: Sound?, volume: number, duration: number, destroyAfter: boolean?)
	if not sound then
		return
	end
	local tween = TweenService:Create(sound, TweenInfo.new(duration), { Volume = volume })
	if destroyAfter then
		tween.Completed:Once(function()
			sound:Destroy()
		end)
	end
	tween:Play()
end

-- `size` 1 = full splash (landing); smaller for the touches while skipping.
function Local.Splash(position: Vector3, size: number?)
	local scale = size or 1
	-- Ripple disc that spreads and fades.
	local ring = Local.MakeFxPart(
		"SplashRing",
		V(0.1, 1, 1),
		CFrame.new(position + V(0, 0.05, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color3.new(1, 1, 1)
	)
	ring.Shape = Enum.PartType.Cylinder
	ring.Transparency = 0.2
	ring.Parent = workspace
	TweenService:Create(ring, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = V(0.1, 9 * scale, 9 * scale),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.8)

	-- Voxel droplets that burst up and fall back.
	local drops = {}
	local dropCount = math.max(4, math.round(14 * scale))
	for i = 1, dropCount do
		local angle = (i / dropCount) * math.pi * 2 + math.random() * 0.4
		local color = if i % 2 == 0 then Color3.new(1, 1, 1) else SPLASH_COLOR
		local drop =
			Local.MakeFxPart("SplashDrop", Vector3.one * (0.25 + math.random() * 0.2), CFrame.new(position), color)
		drop.Parent = workspace
		table.insert(drops, {
			part = drop,
			velocity = (
				V(math.cos(angle), 0, math.sin(angle)) * (2.5 + math.random() * 3) + V(0, 9 + math.random() * 6, 0)
			) * math.sqrt(scale),
			spin = V(math.random(), math.random(), math.random()) * 10,
		})
	end
	task.spawn(function()
		local start = os.clock()
		local duration = 0.75
		Local.Run(duration, Enum.EasingStyle.Linear, Enum.EasingDirection.In, function()
			local t = os.clock() - start
			for _, d in drops do
				local pos = position + d.velocity * t + V(0, -22 * t * t, 0)
				d.part.CFrame = CFrame.new(pos) * CFrame.Angles(d.spin.X * t, d.spin.Y * t, d.spin.Z * t)
				d.part.Transparency = math.clamp(t / duration, 0, 1)
			end
		end, function()
			return true
		end)
		for _, d in drops do
			d.part:Destroy()
		end
	end)
end

------------------------------------------------------------------------
-- Caster
------------------------------------------------------------------------
function Shared.new(character: Model)
	local self = setmetatable({}, Shared)
	self.character = character
	self.state = "idle" -- "idle" | "casting" | "fishing" | "reeling"
	self.token = 0
	self.joints = {}
	-- Current pose: [jointName] = { p, y, r, o (Vector3), w (0 = own animation, 1 = ours) }
	self.pose = {}
	self.rayParams = RaycastParams.new()
	self.rayParams.FilterType = Enum.RaycastFilterType.Exclude
	self.rayParams.FilterDescendantsInstances = { character }
	return self
end

function Shared:_bindRig(): boolean
	local character = self.character
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or not character:IsDescendantOf(workspace) then
		return false
	end
	local isR15 = humanoid.RigType == Enum.HumanoidRigType.R15
	self.joints = {}
	for name, path in (if isR15 then R15_JOINTS else R6_JOINTS) do
		local part = character:FindFirstChild(path[1])
		local joint = part and part:FindFirstChild(path[2])
		local rotation = joint and Local.JointRotation(joint)
		if rotation then
			self.joints[name] = { joint = joint, rotation = rotation }
		end
	end
	self.hand = character:FindFirstChild(if isR15 then "RightHand" else "Right Arm")
	return self.joints.RightShoulder ~= nil and self.hand ~= nil
end

-- Called every frame after the Animator, so our pose wins (blended per joint by weight).
function Shared:_writePose()
	-- Keep the rod tip out of the water while a catch is on (tipFloor): lift both arms by
	-- however much last frame's tip was too low, and ease the lift off once it's well clear.
	local now = os.clock()
	local dt = math.clamp(now - (self.liftClock or now), 0, 0.1)
	self.liftClock = now
	local lift = self.tipLift or 0
	local tipY = if self.tip and self.tip.Parent then self.tip.WorldPosition.Y else nil
	if self.tipFloor and tipY then
		local gap = self.tipFloor - tipY
		if gap > 0 then
			lift = math.min(lift + gap * TIP_LIFT_GAIN * dt, TIP_LIFT_MAX)
		elseif gap < -TIP_SLACK then
			lift = math.max(lift - TIP_LIFT_RELAX * dt, 0)
		end
	else
		lift = math.max(lift - TIP_LIFT_RELAX * dt, 0)
	end
	self.tipLift = lift

	for name, s in self.pose do
		local entry = self.joints[name]
		local w = math.clamp(s.w, 0, 1)
		if entry and w > 0 and entry.joint.Parent then
			local pitch = s.p
			if lift > 0 and (name == "RightShoulder" or name == "LeftShoulder") then
				pitch += lift
			end
			local m = CFrame.new(s.o) * CFrame.fromEulerAnglesYXZ(math.rad(pitch), math.rad(s.y), math.rad(s.r))
			local target = entry.rotation:Inverse() * m * entry.rotation
			entry.joint.Transform = if w >= 1 then target else entry.joint.Transform:Lerp(target, w)
		end
	end
end

function Shared:_startPosing()
	if not self.poseConnection then
		self.poseConnection = RunService.Stepped:Connect(function()
			self:_writePose()
		end)
	end
end

function Shared:_stopPosing()
	if self.poseConnection then
		self.poseConnection:Disconnect()
		self.poseConnection = nil
	end
	-- Hand the joints back to the Animator from a neutral pose.
	for _, entry in self.joints do
		if entry.joint.Parent then
			entry.joint.Transform = CFrame.identity
		end
	end
	self.pose = {}
end

function Shared:_dropUnusedJoints()
	for name, s in self.pose do
		if s.w <= 0.001 then
			self.pose[name] = nil
		end
	end
end

-- Simple eased blend to a pose (used for reeling in).
function Shared:_tweenTo(name: string, duration: number, style, direction, token: number, onStep)
	local from = self:_currentChannels()
	local target = Local.ChannelsFromPose((POSES :: any)[name])
	local ok = Local.Run(duration, style, direction, function(a)
		local pose = {}
		for _, joint in JOINT_NAMES do
			local f, t = from[joint], target[joint]
			-- A joint handing back to the animation keeps its angle while it fades out.
			local keepAngle = t[7] == 0
			local v = {}
			for c = 1, 7 do
				v[c] = if keepAngle and c < 7 then f[c] else Local.Lerp(f[c], t[c], a)
			end
			pose[joint] = { p = v[1], y = v[2], r = v[3], o = V(v[4], v[5], v[6]), w = v[7] }
		end
		self.pose = pose
		if onStep then
			onStep(a)
		end
	end, function()
		return self.token == token
	end)
	if ok then
		self:_dropUnusedJoints()
	end
	return ok
end

function Shared:_currentChannels()
	local out = {}
	for _, name in JOINT_NAMES do
		local s = self.pose[name]
		out[name] = if s then { s.p, s.y, s.r, s.o.X, s.o.Y, s.o.Z, s.w } else { 0, 0, 0, 0, 0, 0, 0 }
	end
	return out
end

------------------------------------------------------------------------
-- Rod, line and bobber
------------------------------------------------------------------------
function Shared:_spawnProps()
	if not self.rod then
		local rod = ROD_TEMPLATE:Clone()
		local grip = rod.PrimaryPart
		local gripAttachment = self.hand:FindFirstChild("RightGripAttachment")
		local gripPos = if gripAttachment then gripAttachment.Position else V(0, -self.hand.Size.Y / 2, 0)
		local weld = Instance.new("Weld")
		weld.Name = "RodWeld"
		weld.Part0 = self.hand
		weld.Part1 = grip
		weld.C0 = CFrame.new(gripPos) * CFrame.Angles(math.rad(-ROD_TILT), 0, 0)
		weld.Parent = grip
		rod:PivotTo(self.hand.CFrame * weld.C0)
		rod.Parent = self.character
		self.rod = rod
		self.tip = grip:FindFirstChild("LineAttachment")
	end
	if not self.bobber then
		local bobber = BOBBER_TEMPLATE:Clone()
		bobber.Name = "FishingBobber"
		local body = bobber.PrimaryPart
		local line = Instance.new("Beam")
		line.Name = "FishingLine"
		line.Attachment0 = self.tip
		line.Attachment1 = body:FindFirstChild("LineAttachment")
		line.Color = ColorSequence.new(Color3.new(1, 1, 1))
		line.Transparency = NumberSequence.new(0.1)
		line.Width0 = 0.06
		line.Width1 = 0.06
		line.FaceCamera = true
		line.Segments = 16
		line.Parent = bobber

		-- White streak behind the bobber while it flies.
		local top = Instance.new("Attachment")
		top.Name = "TrailTop"
		top.Position = V(0, 0.35, 0)
		top.Parent = body
		local bottom = Instance.new("Attachment")
		bottom.Name = "TrailBottom"
		bottom.Position = V(0, -0.35, 0)
		bottom.Parent = body
		local trail = Instance.new("Trail")
		trail.Attachment0 = top
		trail.Attachment1 = bottom
		trail.Lifetime = 0.4
		trail.Color = ColorSequence.new(Color3.new(1, 1, 1))
		trail.Transparency = NumberSequence.new(0.15, 1)
		trail.WidthScale = NumberSequence.new(1, 0.2)
		trail.FaceCamera = true
		trail.LightEmission = 0.4
		trail.Enabled = false
		trail.Parent = body

		-- Start right at the rod tip, at rest.
		local start = self:_tipPosition() - V(0, 0.15, 0)
		bobber:PivotTo(CFrame.new(start))
		bobber.Parent = workspace
		self.bobber, self.line, self.trail = bobber, line, trail
		self.bobPos, self.bobPrev = start, start
		self.rayParams.FilterDescendantsInstances = { self.character, bobber }
		-- The caster's equipped bait (set by the server as a character attribute) swings below.
		self:_startBait(self.character:GetAttribute("Bait"))
	end
end

-- The bait hangs from the bottom of the float on its own short line and swings like a
-- pendulum: a scripted swing (not Roblox physics), so it looks the same for every client.
local BAIT_GRAVITY = V(0, -55, 0) -- softer than real gravity so the swing reads at this scale
local BAIT_DAMPING = 0.985 -- per 1/60 s
local BAIT_MAX_ANGLE = math.rad(70) -- furthest it may swing from hanging straight down
local BAIT_MAX_COS = math.cos(BAIT_MAX_ANGLE)

function Shared:_startBait(id: any)
	self:_stopBait()
	if not self.bobber or not BaitModels.Exists(id) then
		return
	end
	local bait = BaitModels.CreateHanging(id)
	if not bait then
		return
	end
	bait.model.Parent = workspace
	self.bait = bait
	local bobber = self.bobber
	local function hangPoint(): Vector3
		return bobber:GetPivot() * V(0, BaitModels.FloatBottom, 0)
	end
	local eye = hangPoint() - V(0, BaitModels.LineLength, 0)
	local prev = eye
	local last = os.clock()
	BaitModels.Pose(bait, hangPoint(), eye, bobber:GetPivot())
	self.baitConnection = RunService.RenderStepped:Connect(function()
		if not bobber.Parent then
			return
		end
		local now = os.clock()
		local dt = math.clamp(now - last, 1 / 240, 1 / 20)
		last = now
		local hang = hangPoint()
		local nextEye = eye + (eye - prev) * (BAIT_DAMPING ^ (dt * 60)) + BAIT_GRAVITY * dt * dt
		local span = nextEye - hang
		local down = if span.Magnitude > 1e-4 then span.Unit else V(0, -1, 0)
		local limited = false
		if -down.Y < BAIT_MAX_COS then
			-- swung too far (a fast whip would flip it over the float): hold it at the limit
			local flat = V(down.X, 0, down.Z)
			flat = if flat.Magnitude > 1e-4 then flat.Unit else V(1, 0, 0)
			down = flat * math.sin(BAIT_MAX_ANGLE) + V(0, -BAIT_MAX_COS, 0)
			limited = true
		end
		nextEye = hang + down * BaitModels.LineLength -- the line stays taut
		prev, eye = if limited then nextEye else eye, nextEye
		BaitModels.Pose(bait, hang, eye, bobber:GetPivot())
	end)
end

function Shared:_stopBait()
	if self.baitConnection then
		self.baitConnection:Disconnect()
		self.baitConnection = nil
	end
	if self.bait then
		self.bait.model:Destroy()
		self.bait = nil
	end
end

function Shared:_stopFlightSound()
	if self.flightSound then
		Local.FadeSound(self.flightSound, 0, FLIGHT_SOUND_FADE, true)
		self.flightSound = nil
	end
end

function Shared:_clearProps()
	self.flightSound = nil -- lives on the bobber, destroyed with it
	self:_stopBait()
	if self.rod then
		self.rod:Destroy()
	end
	if self.bobber then
		self.bobber:Destroy()
	end
	self.rod, self.tip, self.bobber, self.line, self.trail = nil, nil, nil, nil, nil
end

function Shared:_tipPosition(): Vector3
	if self.tip and self.tip.Parent then
		return self.tip.WorldPosition
	end
	return self.hand.Position
end

function Shared:_hangPosition(): Vector3
	return self:_tipPosition() - V(0, LINE_LENGTH, 0)
end

function Shared:_placeBobber(position: Vector3)
	if self.bobber then
		self.bobber:PivotTo(CFrame.new(position))
	end
end

-- Where the bobber is right now (the camera chases this).
function Shared:getBobberPosition(): Vector3?
	return self.bobber and self.bobber:GetPivot().Position
end

-- Lowest the bobber may go here: the ground (or riverbed / water surface) below it.
function Shared:_groundBelow(position: Vector3): number?
	local result = workspace:Raycast(position + V(0, 3, 0), V(0, -10, 0), self.rayParams)
	return result and result.Position.Y
end

-- One step of rope physics: the bobber swings on a line of LINE_LENGTH under the tip.
function Shared:_swingBobber(dt: number)
	local tip = self:_tipPosition()
	local pos, prev = self.bobPos, self.bobPrev
	local nextPos = pos + (pos - prev) * ROPE_DAMPING + ROPE_GRAVITY * dt * dt
	local offset = nextPos - tip
	if offset.Magnitude > LINE_LENGTH then
		nextPos = tip + offset.Unit * LINE_LENGTH
	end
	local ground = self:_groundBelow(nextPos)
	if ground and nextPos.Y < ground + BOBBER_RADIUS then
		nextPos = V(nextPos.X, ground + BOBBER_RADIUS, nextPos.Z)
	end
	self.bobPrev, self.bobPos = pos, nextPos
	self:_placeBobber(nextPos)
end

function Shared:_stopBobbing()
	if self.bobConnection then
		self.bobConnection:Disconnect()
		self.bobConnection = nil
	end
end

function Shared:_startBobbing(surface: Vector3)
	self:_stopBobbing()
	local start = os.clock()
	self.bobConnection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		-- Plunk under, then float with a gentle bob and wobble.
		local dip = -0.45 * math.exp(-t * 6)
		local y = surface.Y + 0.05 + dip + math.sin(t * 2.4) * 0.07
		local wobble = math.sin(t * 1.7) * 0.12
		if self.bobber then
			self.bobber:PivotTo(CFrame.new(surface.X, y, surface.Z) * CFrame.Angles(wobble, 0, wobble * 0.6))
		end
		-- Slight rod sway once the body has settled.
		local shoulder = self.pose.RightShoulder
		if shoulder and self.state == "fishing" and self.settled then
			shoulder.p = POSES.fishing.RightShoulder[1] + math.sin((os.clock() - self.settled) * 1.3) * 1.5
		end
	end)

	if self.line then
		TweenService:Create(self.line, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CurveSize0 = 2.5,
		}):Play()
	end
end

------------------------------------------------------------------------
-- Cast / reel
------------------------------------------------------------------------

-- Plays the full cast toward `target` (a point on the water surface). Doesn't yield.
-- callbacks.onPhase(name) fires at each beat; callbacks.onDone(landed) when the bobber
-- lands, or if the cast is cut short.
function Shared:cast(target: Vector3, callbacks)
	callbacks = callbacks or {}
	local function phase(name)
		if callbacks.onPhase then
			callbacks.onPhase(name)
		end
	end
	local finished = false
	local function done(landed)
		if not finished then
			finished = true
			if callbacks.onDone then
				callbacks.onDone(landed)
			end
		end
	end

	-- "Running Faster C" until the bobber lands. The power bar starts this bed when it
	-- appears; adopt that copy so it doesn't restart. A cast with no bar starts it here.
	-- 2D, and only for the local caster, so other people's casts don't play it.
	local castBed: Sound? = nil
	local function stopCastBed()
		local sound = castBed
		castBed = nil
		if sound and sound.Parent then
			sound:Stop()
			sound:Destroy()
		end
	end
	local localPlayer = Players.LocalPlayer
	if localPlayer and self.character == localPlayer.Character and callbacks.music ~= false then
		local existing = SoundService:FindFirstChild("CastBed")
		if existing and existing:IsA("Sound") then
			existing.Looped = true
			if not existing.Playing then
				existing:Play()
			end
			castBed = existing
		else
			local template = SoundService:FindFirstChild("Running Faster C")
			if template and template:IsA("Sound") then
				local sound = template:Clone()
				sound.Name = "CastBed"
				sound.Looped = true
				sound.Parent = SoundService
				sound:Play()
				castBed = sound
			end
		end
	end

	self.token += 1
	local token = self.token
	if not self:_bindRig() then
		stopCastBed()
		done(false)
		return
	end
	self:_stopBobbing()
	self:_stopFlightSound()
	self:_clearCatch()
	self.state = "casting"
	self.settled = nil
	if self.line then
		self.line.CurveSize0 = 0
	end
	self:_startPosing()

	-- Spline keys: start from whatever pose the body is in now.
	local keys = { { t = 0, values = self:_currentChannels(), stop = true } }
	for _, key in TIMELINE do
		table.insert(keys, { t = key.t, values = Local.ChannelsFromPose(POSES[key.pose]), stop = key.stop })
	end
	Local.AddTangents(keys)
	local endTime = keys[#keys].t

	local function sequence()
		local start = os.clock()
		local lastClock = start
		local nextPhase = 1
		-- Recasting with the bobber still out: reel it back to the rod during the crouch.
		local reelFrom = if self.bobber then self:getBobberPosition() else nil
		local released, landed = false, false
		local hops, hopIndex
		local reelSoundPlayed, castSoundPlayed = false, false

		while true do
			if self.token ~= token then
				stopCastBed()
				return done(false)
			end
			local now = os.clock()
			local t = now - start
			local dt = math.clamp(now - lastClock, 1 / 240, 1 / 20)
			lastClock = now

			self.pose = Local.SamplePose(keys, t)
			while nextPhase <= #PHASES and t >= PHASES[nextPhase].t do
				phase(PHASES[nextPhase].name)
				nextPhase += 1
			end

			if not self.rod and t >= ROD_SPAWN_TIME then
				self:_spawnProps()
			end
			if not reelSoundPlayed and t >= REEL_SOUND_TIME then
				reelSoundPlayed = true
				Local.PlayOn("Reel", self.hand)
			end
			if not castSoundPlayed and t >= CAST_SOUND_TIME then
				castSoundPlayed = true
				Local.PlayOn("Cast", self.hand, 1, 0.95 + math.random() * 0.1)
			end

			if self.bobber and not released then
				if reelFrom and t < RECAST_REEL_TIME then
					local a =
						TweenService:GetValue(t / RECAST_REEL_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
					local pos = reelFrom:Lerp(self:_hangPosition(), a) + V(0, 4 * 4 * a * (1 - a), 0)
					self.bobPrev, self.bobPos = self.bobPos or pos, pos
					self:_placeBobber(pos)
				else
					self:_swingBobber(dt)
				end

				if t >= RELEASE_TIME then
					-- Fling: arc out onto the water, then skip the rest of the way.
					released = true
					hops, hopIndex = Local.PlanFlight(self.bobPos, target), 1
					-- Wind rushing past while it flies (attached to the bobber, fades in).
					if self.bobber then
						local flight = Local.PlayOn("Flight", self.bobber.PrimaryPart, 0, 1)
						if flight then
							Local.FadeSound(flight, SOUNDS.Flight.Volume, FLIGHT_SOUND_FADE)
							self.flightSound = flight
						end
					end
					if self.trail then
						self.trail.Enabled = true
					end
					phase("release")
				end
			elseif released and not landed then
				local flightT = t - RELEASE_TIME
				-- Touch the water (small splash) at the end of each hop but the last.
				while hopIndex < #hops and flightT >= hops[hopIndex].start + hops[hopIndex].duration do
					Local.Splash(hops[hopIndex].to, 0.45)
					Local.PlayAt(
						"Skip",
						hops[hopIndex].to,
						SKIP_SOUND_GAIN * SKIP_SOUND_FALLOFF ^ (hopIndex - 1),
						1 + math.random() * 0.25
					)
					hopIndex += 1
				end
				local hop = hops[hopIndex]
				local s = math.clamp((flightT - hop.start) / hop.duration, 0, 1)
				self:_placeBobber(Local.Bezier(hop.from, hop.control, hop.to, s))
				if hopIndex == #hops and s >= 1 then
					-- Splash down and wait for a bite.
					landed = true
					if self.trail then
						self.trail.Enabled = false
					end
					Local.Splash(target)
					Local.PlayAt("Land", target)
					self:_stopFlightSound()
					stopCastBed()
					self.state = "fishing"
					self:_startBobbing(target)
					phase("landed")
					done(true)
				end
			end

			if t >= endTime and (landed or not self.bobber) then
				break
			end
			RunService.RenderStepped:Wait()
		end

		self:_dropUnusedJoints()
		self.settled = os.clock()
		if not landed then
			done(false)
		end
	end

	task.spawn(function()
		-- If anything goes wrong mid-cast, put everything away so the player isn't left frozen.
		local ok, err = xpcall(sequence, debug.traceback)
		stopCastBed()
		if not ok then
			warn("FishingCast: cast failed:", err)
			if self.token == token then
				self:destroy()
			end
			done(false)
		end
	end)
end

------------------------------------------------------------------------
-- Bite and catch
------------------------------------------------------------------------

-- Something takes the bait: the bobber bobs up a touch and is tugged under. Doesn't yield.
function Shared:bite()
	if self.state ~= "fishing" or not self.bobber then
		return
	end
	self:_stopBobbing()
	local from = self:getBobberPosition()
	Local.Splash(from, 0.6)
	Local.PlayAt("Skip", from, 1, 0.85)
	local start = os.clock()
	self.bobConnection = RunService.RenderStepped:Connect(function()
		local a = math.min((os.clock() - start) / BITE_TIME, 1)
		local drop = TweenService:GetValue(a, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		self:_placeBobber(from - V(0, BITE_DEPTH * drop, 0))
	end)
end

-- Where the creature comes up: on the water a little way past the edge in front of the
-- player (the ray passes through water parts, so open water is a big drop to the bed).
function Shared:_catchSpot(): Vector3
	local root = self.character:FindFirstChild("HumanoidRootPart")
	local origin = if root then root.Position else self.hand.Position
	local look = if root then root.CFrame.LookVector else self.hand.CFrame.LookVector
	local forward = V(look.X, 0, look.Z)
	forward = if forward.Magnitude > 1e-3 then forward.Unit else V(0, 0, -1)
	for d = 2, 40 do
		local p = origin + forward * d
		local hit = workspace:Raycast(p + V(0, 2, 0), V(0, -80, 0), self.rayParams)
		if hit and hit.Position.Y < origin.Y - 6 then
			local spot = origin + forward * (d + CATCH_WATER_GAP)
			return V(spot.X, Local.WaterTopAbove(hit) or origin.Y - 5.5, spot.Z)
		end
	end
	local spot = origin + forward * 12
	return V(spot.X, origin.Y - 5.5, spot.Z)
end

-- Dangling line length: as long as allowed, but short enough for the creature to clear
-- the floor under the rod tip.
function Shared:_catchLineLength(creature, tip: Vector3): number
	local hit = workspace:Raycast(tip, V(0, -40, 0), self.rayParams)
	local room = if hit then tip.Y - hit.Position.Y else 40
	return math.clamp(room - creature.length - 0.6, CATCH_LINE_MIN, CATCH_LINE_MAX)
end

function Shared:_clearCatch()
	self.catchPoints = nil
	self.creatureHidden = false
	self.tipFloor = nil -- the tip lift eases off by itself
	if self.strainSound then
		self.strainSound:Destroy()
		self.strainSound = nil
	end
	if self.machine then
		self.machine:Destroy()
		self.machine = nil
	end
	if self.creature then
		self.creature:Destroy()
		self.creature = nil
	end
	if self.hookTop then
		self.hookTop:Destroy() -- takes the hook line with it
		self.hookTop = nil
	end
end

-- Points the catch camera keeps in frame: the creature's mouth and tail (or, before it
-- comes up, where it will break the surface), and the rod tip.
function Shared:getCatchPoints(): { Vector3 }?
	return if self.creature then self.catchPoints else nil
end

-- The player's frame for the catch: at their root, facing the catch spot.
function Shared:_frame(spot: Vector3): CFrame
	local root = self.character:FindFirstChild("HumanoidRootPart")
	local origin = if root then root.Position else self.hand.Position
	local flat = V(spot.X - origin.X, 0, spot.Z - origin.Z)
	if flat.Magnitude < 1e-3 then
		flat = V(0, 0, -1)
	end
	return CFrame.lookAt(origin, origin + flat)
end

-- The side (1 = player's right) with more open space; the catch camera picks the same one,
-- so a crane parks on the other side, out of its way.
function Shared:_openSide(frame: CFrame): number
	local from = frame:PointToWorldSpace(V(0, 1.5, -5))
	local function room(side: number): number
		local to = frame:PointToWorldSpace(V(side * 16, 1.5, -5))
		local hit = workspace:Raycast(from, to - from, self.rayParams)
		return if hit then (hit.Position - from).Magnitude else 16
	end
	return if room(-1) > room(1) + 3 then -1 else 1
end

-- While it fights under the water the camera frames it, but never dips far below the surface
-- (that would sink the shot behind the bank).
function Shared:_aboveWater(point: Vector3, surfaceY: number): Vector3
	return V(point.X, math.max(point.Y, surfaceY - 1), point.Z)
end

function Shared:_groundY(): number
	local root = self.character:FindFirstChild("HumanoidRootPart")
	local origin = if root then root.Position else self.hand.Position
	local hit = workspace:Raycast(origin, V(0, -20, 0), self.rayParams)
	return if hit then hit.Position.Y else origin.Y - 3
end

-- Something's hooked: haul it out of the water in front of the player, the way its haul style
-- says (FishingHaulStyles: a quick yank for common catches, up to a struggle, a crane or a
-- helicopter for the rarest), and leave it dangling, thrashing. Doesn't yield. It goes away
-- on reel().
function Shared:catch(creatureName: string)
	self.token += 1
	local token = self.token
	if not self:_bindRig() then
		return
	end
	self:_stopBobbing()
	self:_stopFlightSound()
	self:_clearCatch()
	self.state = "catching"
	self:_startPosing()
	self:_spawnProps() -- already out, unless this player's cast was missed
	-- The bait (and its own line) isn't shown in the catch / reveal: only the fish on the line.
	self:_stopBait()
	if self.trail then
		self.trail.Enabled = false
	end
	if self.line then
		self.line.CurveSize0 = 0
	end

	local creature = FishingCreatures.Spawn(creatureName)
	if not creature then
		return
	end
	self.creature = creature
	-- creatureName may be a variant key: Spawn grows / recolours it, and the haul goes by its size.
	local style = FishingCreatures.HaulStyle(creatureName)
	local spot = self:_catchSpot()

	-- The biggest catches get help (a crane, a helicopter), and themed ones their own capture
	-- (a vacuum, a geyser, a god's hand, a UFO...).
	local craneSide = 1
	if style.machine then
		local frame = self:_frame(spot)
		craneSide = -self:_openSide(frame)
		self.machine = FishingHaulMachines.New(style.machine, {
			frame = frame,
			spot = spot,
			depth = style.depth,
			length = creature.length,
			size = creature.size, -- model-space box (X nose to tail, Y height, Z width)
			side = craneSide,
			groundY = self:_groundY(),
			timing = style.timing,
			splash = Local.Splash,
			tip = function(): Vector3
				return self:_tipPosition()
			end,
		})
	end

	-- Short line from the bobber down to the hook in its mouth.
	local body = self.bobber.PrimaryPart
	local hookTop = Instance.new("Attachment")
	hookTop.Name = "HookTop"
	hookTop.Position = V(0, -body.Size.Y / 2, 0)
	hookTop.Parent = body
	local hookBottom = Instance.new("Attachment")
	hookBottom.Name = "Hook"
	hookBottom.Position = creature.mouthPart.CFrame:PointToObjectSpace(creature.mouth)
	hookBottom.Parent = creature.mouthPart
	local hookLine = self.line:Clone()
	hookLine.Name = "HookLine"
	hookLine.Attachment0 = hookTop
	hookLine.Attachment1 = hookBottom
	hookLine.CurveSize0 = 0
	hookLine.Parent = hookTop
	self.hookTop = hookTop

	local keys = { { t = 0, values = self:_currentChannels(), stop = true } }
	for _, key in style.poses do
		local name = key[2]
		if name == "wave" or name == "wave2" then
			name = (if craneSide < 0 then "waveLeft" else "waveRight") .. (if name == "wave2" then "2" else "")
		end
		table.insert(
			keys,
			{ t = key[1], values = Local.ChannelsFromPose((POSES :: any)[name] or POSES.yank), stop = key[3] }
		)
	end
	Local.AddTangents(keys)

	task.spawn(function()
		local ok, err = xpcall(self._haul, debug.traceback, self, token, creature, keys, spot, style)
		if not ok then
			warn("FishingCast: catch failed:", err)
			if self.token == token then
				self:_clearCatch()
			end
		end
	end)
end

-- Runs the catch until the rod is reeled in (the token changes). First it fights under the
-- water (dragging the bobber about, with jolts and the odd leap), then it's either hauled up
-- to the rod tip, or hooked and lifted out by the style's machine.
function Shared:_haul(token: number, creature, keys, spot: Vector3, style)
	local camera = workspace.CurrentCamera
	local start = os.clock()
	local lastClock = start
	local machine = self.machine
	local struggle = if machine then math.huge else (style.struggle or 0)
	local arcTime = CATCH_ARC_TIME - CATCH_BREACH_TIME
	local breachedAt -- seconds since the catch it broke the surface
	local lineLength -- set on leaving the water, from how much room there is under the rod
	local pos, prev -- mouth, while it swings on the line
	local nextKick, kickUntil = math.huge, 0
	local drips, nextDrip = {}, 0
	local depth = style.depth or CATCH_DEPTH
	local wiggle = style.wiggle or 0
	local impacts, nextImpact = style.impacts or {}, 1
	local jumpState = {}
	local nextRipple = 0.3
	local dip = 0
	local lifted = false
	-- How long a machine takes to raise it clear (the helicopter's lift, the crane's winch).
	local liftSpan = style.timing and (style.timing.lift or style.timing.winch)
	-- Big fights (any style with a struggle or a machine): a heavy, steady fight rather than a
	-- frantic one. It thrashes a little under full strength, moves slower the bigger it is, and
	-- every few seconds rolls up to the surface and sinks back.
	local bigFight = machine ~= nil or (style.struggle or 0) > 0
	local fightThrash = if bigFight then 0.75 else 1
	local lastSurge, nextSurge = -math.huge, 2.0
	local smoothHead -- which way it faces, eased so it never snaps round
	local root = self.character:FindFirstChild("HumanoidRootPart")
	local fwd = spot - (if root then root.Position else self.hand.Position)
	fwd = V(fwd.X, 0, fwd.Z)
	fwd = if fwd.Magnitude > 1e-3 then fwd.Unit else V(0, 0, -1)
	local across = fwd:Cross(Vector3.yAxis)
	local bigness = math.clamp(creature.length / 5, 0.6, 2.2) -- bigger catches make bigger splashes
	self.tipFloor = spot.Y + TIP_CLEARANCE -- however hard it pulls, the rod tip stays out of the water
	Local.PlayOn("Reel", self.hand, 1, 1.2)
	-- A big fight: the reel strains against it for as long as it fights, louder and faster on
	-- each jolt (faded in and out in the loop below).
	local strainTemplate = SOUNDS:FindFirstChild("ReelStrain")
	if bigFight and strainTemplate then
		local strain = strainTemplate:Clone()
		strain.Looped = true
		strain.Volume = 0
		strain.Parent = self.hand
		strain:Play()
		self.strainSound = strain
	end

	-- Under the water, fighting: weaves about below the bobber, slower the bigger it is (and
	-- settling as a machine's hook comes down).
	local pace = 1 / math.sqrt(bigness)
	local function fighting(t: number): Vector3
		local w = wiggle
		if machine then
			w *= 1 - math.clamp((t - machine.lowerAt) / 1.0, 0, 1)
		end
		return spot
			+ across * (math.sin(t * 2.6 * pace) * w)
			+ fwd * (math.cos(t * 1.7 * pace) * w * 0.6)
			- V(0, depth + 0.3 * math.sin(t * 5 * pace), 0)
	end

	local function breach(at: Vector3, t: number)
		breachedAt = t
		if self.onBreach then
			task.spawn(self.onBreach) -- the local player's cinematic hooks this for its hit
		end
		Local.Splash(at, 1.3 * bigness)
		Local.PlayAt("Land", at, 1, math.max(0.55, 0.9 - 0.04 * creature.length))
		-- A big one comes out with a rush of water pouring off it.
		if machine or bigness >= 1.2 then
			Local.PlayAt("BigSplash", at, 1, 1)
		end
		Local.PlayOn("Cast", self.hand, 0.8, 1.2)
	end

	while self.token == token do
		local now = os.clock()
		local t = now - start
		local dt = math.clamp(now - lastClock, 1 / 240, 1 / 20)
		lastClock = now

		self.pose = Local.SamplePose(keys, t)
		-- While a big one fights: the arms tremble with the strain (harder on a jolt), and each
		-- jolt jerks the body toward the water for a moment. The tip lift keeps the rod up.
		if bigFight and (if machine then t < machine.hookAt else t < struggle) then
			local shake = 1.2 + 3 * dip
			for i, name in { "RightShoulder", "LeftShoulder" } do
				local s = self.pose[name]
				if s then
					s.p += math.sin(t * 31 + i) * shake + math.sin(t * 19 + 2 * i) * shake * 0.6
				end
			end
			local waist, body = self.pose.Waist, self.pose.Root
			if waist then
				waist.p -= 12 * dip
			end
			if body then
				body.o += V(0, -0.1 * dip, -0.35 * dip)
			end
		end
		local tip = self:_tipPosition()

		-- Jolts: the line snaps taut, the water bursts, the camera takes a hit.
		while impacts[nextImpact] and t >= impacts[nextImpact][1] do
			local im = impacts[nextImpact]
			nextImpact += 1
			dip = 0.9
			if self.onImpact then
				task.spawn(self.onImpact, im[2], im[3], 0.3 + im[2])
			end
			local at = self:getBobberPosition() or spot
			Local.Splash(V(at.X, spot.Y, at.Z), im[4] * math.sqrt(bigness))
			Local.PlayAt("HeavySplash", at, 0.9, 0.85 + math.random() * 0.15)
		end
		dip = math.max(0, dip - dt * 2.5)

		if machine then
			machine:Update(t, dt)
			-- The winch has finished: the catch is hanging clear, fully lifted.
			if not lifted and liftSpan and t >= liftSpan[1] + liftSpan[2] then
				lifted = true
				if self.onLifted then
					task.spawn(self.onLifted)
				end
			end
		end

		local mouth, anchor, under
		if machine then
			if t < machine.hookAt then
				mouth, anchor, under = fighting(t), tip, true
			else
				mouth, anchor = machine.hook, machine.anchor
				if not breachedAt and mouth.Y > spot.Y - 0.3 then
					breach(V(mouth.X, spot.Y, mouth.Z), t)
				end
				under = breachedAt == nil
			end
		else
			anchor = tip
			local u = t - struggle
			if u < 0 then
				mouth, under = fighting(t), true
				-- It leaps clear of the water and crashes back in.
				for i, j in style.jumps or {} do
					if t >= j.at and t < j.at + j.dur then
						local s = (t - j.at) / j.dur
						local state = jumpState[i] or {}
						jumpState[i] = state
						mouth = fighting(j.at):Lerp(fighting(j.at + j.dur) + fwd * 1.5, s)
							+ V(0, (depth + j.height) * math.sin(math.pi * s), 0)
						under = mouth.Y < spot.Y
						if not state.out and not under then
							state.out = true
							Local.Splash(V(mouth.X, spot.Y, mouth.Z), 1.2 * bigness)
							Local.PlayAt("Land", mouth, 0.9, 1)
						elseif state.out and not state.back and under then
							state.back = true
							Local.Splash(V(mouth.X, spot.Y, mouth.Z), 1.6 * bigness)
							Local.PlayAt("Land", mouth, 1, 0.8)
						end
					end
				end
			elseif u < CATCH_BREACH_TIME then
				-- Up from where it was fighting, faster and faster.
				local a = math.clamp((u - CATCH_RISE_TIME) / (CATCH_BREACH_TIME - CATCH_RISE_TIME), 0, 1)
				mouth, under = fighting(struggle):Lerp(spot, a * a), true
			elseif u < CATCH_ARC_TIME then
				if not breachedAt then
					breach(spot, t)
					lineLength = self:_catchLineLength(creature, tip)
				end
				-- Arc up to the rod, easing off near the end (it arrives still moving, so it swings).
				local s = (u - CATCH_BREACH_TIME) / arcTime
				s = s * (1.5 - 0.5 * s)
				local hang = tip - V(0, lineLength, 0)
				mouth = Local.Bezier(spot, spot:Lerp(hang, 0.5) + V(0, CATCH_ARC_HEIGHT, 0), hang, s)
			else
				lineLength = lineLength or self:_catchLineLength(creature, tip)
				if not pos then
					local hang = tip - V(0, lineLength, 0)
					local control = spot:Lerp(hang, 0.5) + V(0, CATCH_ARC_HEIGHT, 0)
					local velocity = (hang - control) * (2 * 0.3 / arcTime) -- some of the arc's end speed
					pos, prev = hang, hang - velocity * dt
					nextKick = t + 1.2
				end
				-- Swing on the line (rope physics, like the bobber's before a cast).
				local nextPos = pos + (pos - prev) * CATCH_DAMPING + CATCH_GRAVITY * dt * dt
				local offset = nextPos - tip
				if offset.Magnitude > lineLength then
					nextPos = tip + offset.Unit * lineLength
				end
				prev, pos = pos, nextPos
				mouth = pos
			end
		end

		-- Fighting: every few seconds it rolls up to the surface and slowly sinks back.
		local fightingNow = if machine then t < machine.hookAt else t < struggle
		if self.strainSound and strainTemplate then
			local goal = if fightingNow then strainTemplate.Volume * (0.6 + 0.4 * dip) else 0
			self.strainSound.Volume += (goal - self.strainSound.Volume) * math.min(dt * 4, 1)
			self.strainSound.PlaybackSpeed = 1 + 0.45 * dip
			if not fightingNow and self.strainSound.Volume < 0.01 then
				self.strainSound:Destroy()
				self.strainSound = nil
			end
		end
		local leaping = false
		for _, j in style.jumps or {} do
			if t >= j.at and t < j.at + j.dur then
				leaping = true
			end
		end
		if fightingNow and under and bigFight and not leaping then
			if t >= nextSurge then
				lastSurge = t
				nextSurge = t + 2.4 + math.random() * 0.8
				Local.Splash(V(mouth.X, spot.Y, mouth.Z), 0.6 * math.sqrt(bigness))
				Local.PlayAt("HeavySplash", mouth, 0.45, 1.1 + math.random() * 0.1)
			end
			local since = t - lastSurge
			if since < 1.6 then
				mouth += V(0, math.sin(since / 1.6 * math.pi) * (depth * 0.55 + 0.04 * creature.length), 0)
			end
		end

		-- Head toward what holds it (the line pulls it by the mouth), side turned to the camera
		-- with a slow twist on the line.
		local head = anchor - mouth
		head = if head.Magnitude > 1e-3 then head.Unit else Vector3.yAxis
		-- Turn smoothly toward the line: slowly while a big one fights under the water (the rod tip
		-- is close, so every drift would swing it right round), quickly once it's on the line.
		if smoothHead then
			local eased = smoothHead:Lerp(head, 1 - math.exp(-dt * (if under and bigFight then 2.5 else 12)))
			head = if eased.Magnitude > 1e-3 then eased.Unit else head
		end
		smoothHead = head
		local toCamera = camera.CFrame.Position - mouth
		local side = toCamera - head * toCamera:Dot(head)
		if side.Magnitude < 1e-3 then
			side = head:Cross(Vector3.xAxis)
		end
		-- (rolling hard while it fights, a slow twist on the line after)
		local twist = if fightingNow and bigFight then math.sin(t * 1.5) * 0.35 else math.sin(t * 1.6) * 0.45
		side = CFrame.fromAxisAngle(head, twist):VectorToWorldSpace(side.Unit)
		local back = head:Cross(side)

		-- Fighting flat out until it's out of the water, calmer after, with the odd burst that
		-- jerks the line.
		local thrash = if breachedAt
			then 1 - 0.6 * math.clamp((t - breachedAt) / CATCH_CALM_TIME, 0, 1)
			else fightThrash
		if pos and t >= nextKick then
			kickUntil = t + 0.4
			nextKick = t + 1.2 + math.random() * 1.3
			prev -= back * (if math.random() < 0.5 then 1 else -1) * 0.08
		end
		if t < kickUntil then
			thrash = 0.95
		end
		-- A themed capture can hold it somewhere other than on a line (in a tank, on a palm, in
		-- a beam: machine.rest), take over how hard it fights, or swallow it (machine.hidden).
		local holding = machine and t >= machine.hookAt and machine or nil
		if holding and holding.thrash then
			thrash = holding.thrash
		end
		local rest = holding and holding.rest
		local restRight, restUp
		if rest then
			-- Side-on to the camera, its back along rest.up, tumbled in the picture by rest.roll
			-- and turned about its back by rest.yaw.
			restUp = rest.up or Vector3.yAxis
			local r = camera.CFrame.RightVector
			r -= restUp * r:Dot(restUp)
			restRight = if r.Magnitude > 1e-3 then r.Unit else across
			local frame = CFrame.fromMatrix(rest.center, restRight, restUp)
				* CFrame.Angles(0, 0, rest.roll or 0)
				* CFrame.Angles(0, rest.yaw or 0, 0)
			creature:Pose(frame * CFrame.new(-creature.center), thrash)
		else
			creature:Place(CFrame.lookAt(mouth, mouth + head, back), thrash)
		end
		-- (machine.hideBefore keeps it out of sight until the machine takes it, e.g. under a
		-- volcano that hasn't erupted yet.)
		local hide = (holding ~= nil and holding.hidden == true)
			or (machine ~= nil and machine.hideBefore == true and t < machine.hookAt)
		if hide ~= (self.creatureHidden == true) then
			self.creatureHidden = hide
			for _, part in creature.parts do
				part.LocalTransparencyModifier = if hide then 1 else 0
			end
		end
		-- Off the line (resting, swallowed, or the machine let go of it): no hook line, and the
		-- bobber hangs just under the rod tip.
		local offLine = holding ~= nil and (rest ~= nil or hide or holding.released == true)
		local hookLine = self.hookTop and self.hookTop:FindFirstChild("HookLine")
		if hookLine and hookLine:IsA("Beam") then
			hookLine.Enabled = not offLine
		end

		-- The bobber is dragged about on the surface while it fights, then rides the line just
		-- above its mouth.
		local bobber
		if offLine then
			bobber = tip - V(0, 2.2, 0)
		elseif under then
			bobber = V(mouth.X, spot.Y - 0.15 - dip, mouth.Z)
			if t >= nextRipple then
				nextRipple = t + 0.45
				Local.Splash(V(bobber.X, spot.Y, bobber.Z), 0.45 * math.sqrt(bigness))
			end
		else
			local toRod = tip - mouth
			bobber = mouth + (if toRod.Magnitude > 1e-3 then toRod.Unit else head) * CATCH_HOOK_GAP
		end
		self:_placeBobber(bobber)

		local points = if rest
			then {
				rest.center + restRight * (creature.size.X * 0.5),
				rest.center - restRight * (creature.size.X * 0.5),
				rest.center + restUp * (creature.size.Y * 0.5),
				tip,
			}
			elseif breachedAt or pos
			then { mouth, mouth - head * creature.length, tip }
			else {
				V(mouth.X, spot.Y, mouth.Z),
				tip,
				self:_aboveWater(mouth - head * creature.length * 0.7, spot.Y),
			}
		if machine then
			for _, p in machine:Points() do
				table.insert(points, p)
			end
		end
		self.catchPoints = points

		-- Water dripping off it after it leaves the water.
		if breachedAt and not hide and t < breachedAt + CATCH_DRIP_TIME * bigness and t >= nextDrip then
			nextDrip = t + 0.05 / math.sqrt(bigness)
			local from = mouth - head * (math.random() * creature.length)
			local drop = Local.MakeFxPart(
				"Drip",
				Vector3.one * (0.15 + math.random() * 0.12),
				CFrame.new(from),
				if math.random() < 0.5 then SPLASH_COLOR else Color3.new(1, 1, 1)
			)
			drop.Transparency = 0.2
			drop.Parent = workspace
			table.insert(drips, { part = drop, from = from, born = t })
		end
		for i = #drips, 1, -1 do
			local d = drips[i]
			local age = t - d.born
			if age > 0.6 then
				d.part:Destroy()
				table.remove(drips, i)
			else
				d.part.CFrame = CFrame.new(d.from + V(0, -24 * age * age, 0))
				d.part.Transparency = 0.2 + 0.8 * age / 0.6
			end
		end

		RunService.RenderStepped:Wait()
	end
	for _, d in drips do
		d.part:Destroy()
	end
end

-- Reels the bobber back in, puts the rod away and returns to normal. Doesn't yield.
function Shared:reel()
	if self.state == "idle" or self.state == "reeling" then
		return
	end
	self.token += 1
	local token = self.token
	self.state = "reeling"
	self:_stopBobbing()
	self:_stopFlightSound()
	self:_clearCatch()

	task.spawn(function()
		if self.bobber and self.tip then
			if self.trail then
				self.trail.Enabled = false
			end
			local from = self:getBobberPosition()
			if
				not self:_tweenTo("reel", REEL_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, token, function(a)
					self:_placeBobber(from:Lerp(self:_hangPosition(), a) + V(0, 3 * 4 * a * (1 - a), 0))
				end)
			then
				return
			end
		end
		self:_clearProps()
		if not self:_tweenTo("none", LOWER_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, token) then
			return
		end
		self:_stopPosing()
		self.state = "idle"
	end)
end

function Shared:destroy()
	self.token += 1
	self:_stopBobbing()
	self:_clearCatch()
	self:_clearProps()
	self:_stopPosing()
	self.state = "idle"
end

return Shared
