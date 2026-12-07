--[[
	FishingSecretCast (client only)
	The 1-in-100 "Secret Cast". FishingServer rolls it and FishingCast plays it like
	any other cast style; this module is that style: poses, timeline, camera path, plus `fx`, the
	screen / sound / world effects that run on the cast's clock (seconds from the click).

	Beats (table T):
		0.0   click: the cast bed drains away, a tremor starts; motes start rising around the player
		0.35  "SECRET CAST" types itself in; heartbeat; the "1 in X" counter creeps off the mark with
		      heavy thuds (1 ... 2 ... 3) and builds into a race up to 96; the camera circles wide.
		      Out on the river the leviathan breaches: arching out and back under left of the player
		      at ~2, then closer on the right in the 97 shot
		97 / 98 / 99 crawl in, each a hard camera cut with a thud, a zoom punch and a glitch flash on
		      the number; then silence: the motes freeze in the air
		T.hundred  "1 in 100" stamps gold: flash, boom, golden aura; the leviathan bursts up out of the
		      river roaring at the camera and circles the player (watching them) through the cast: a
		      spinning leap with the rod raised to the sky, a coiled landing and a huge overhead whip
		T.release  the bobber flies with the leviathan alongside it (Scripts/SecretLeviathan); it dives
		      in when the bobber lands

	The server applies the luck bonus to the catch. The animation reveals it when the counter lands.

	Sounds are all ones the game already uses (SoundService templates), so nothing new is unheard.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local V = Vector3.new
local SecretLeviathan = require(script.Parent:WaitForChild("SecretLeviathan"))

local Shared = {}
local Local = {}

------------------------------------------------------------------------
-- Timing (seconds from the click)
------------------------------------------------------------------------
local H = 5.6 -- "1 in 100": everything after it is timed from here
local T = {
	title = 0.35, -- "SECRET CAST" types itself in, letter by letter
	titleDone = 0.95,
	countStart = 1.0, -- 1 in 1
	countFast = 3.6, -- 1 in 96: the race is over, now it crawls
	slow = { 4.0, 4.5, 5.1 }, -- 97, 98, 99
	breath = 5.25, -- everything drops out
	hundred = H,
	leap = H + 0.35, -- whoosh as they launch
	whip = H + 1.63,
	release = H + 1.77, -- bobber leaves the rod
	titleOut = H + 1.5,
	heartbeat = 1.0,
	riser = 1.2,
}
Shared.T = T
local FAST_COUNT = 96
local FAST_CURVE = 0.45 -- < 1: creeps off the mark (1, 2, 3 ...), then picks up speed toward 96

local GOLD = Color3.fromRGB(255, 211, 92)
local GOLD_DEEP = Color3.fromRGB(255, 150, 40)
local MYSTIC = Color3.fromRGB(170, 110, 255)
local MYSTIC_2 = Color3.fromRGB(90, 210, 255)
local RED = Color3.fromRGB(255, 90, 90)

-- When number n is shown.
function Local.TickTimes(): { number }
	local times = {}
	for n = 1, FAST_COUNT do
		times[n] = T.countStart + (T.countFast - T.countStart) * ((n - 1) / (FAST_COUNT - 1)) ^ FAST_CURVE
	end
	times[97], times[98], times[99] = T.slow[1], T.slow[2], T.slow[3]
	times[100] = T.hundred
	return times
end

------------------------------------------------------------------------
-- The cast itself (FishingCastStyles format)
------------------------------------------------------------------------
Shared.poses = {
	-- Tense: two hands on the rod, sunk low, head down.
	brace = {
		Root = { 0, 0, 0, V(0, -0.45, 0) },
		Waist = { -15, 0, 0 },
		Neck = { -22, 0, 0 },
		RightShoulder = { 60, 0, 10 },
		RightElbow = { 45, 0, 0 },
		RightWrist = { 35, 0, 0 }, -- rod tip up about 60 degrees, clear of the close-ups
		LeftShoulder = { 55, 0, 35 },
		LeftElbow = { 55, 0, 0 },
		RightHip = { 35, 0, 0 },
		RightKnee = { -65, 0, 0 },
		RightAnkle = { 30, 0, 0 },
		LeftHip = { 35, 0, 0 },
		LeftKnee = { -65, 0, 0 },
		LeftAnkle = { 30, 0, 0 },
	},
	-- Deeper still, head coming up to stare out at the water.
	brace2 = {
		Root = { 0, 0, 0, V(0, -0.62, 0) },
		Waist = { -22, 0, 0 },
		Neck = { 14, 0, 0 },
		RightShoulder = { 55, 0, 12 },
		RightElbow = { 55, 0, 0 },
		RightWrist = { 40, 0, 0 },
		LeftShoulder = { 50, 0, 38 },
		LeftElbow = { 62, 0, 0 },
		RightHip = { 45, 0, 0 },
		RightKnee = { -82, 0, 0 },
		RightAnkle = { 37, 0, 0 },
		LeftHip = { 45, 0, 0 },
		LeftKnee = { -82, 0, 0 },
		LeftAnkle = { 37, 0, 0 },
	},
	-- Launching up, rod thrust at the sky.
	leap = {
		Root = { 0, 0, 0, V(0, 2.4, 0) },
		Waist = { 12, 0, 0 },
		Neck = { -12, 0, 0 },
		RightShoulder = { 172, 0, 5 },
		RightElbow = { 6, 0, 0 },
		RightWrist = { -8, 0, 0 },
		LeftShoulder = { 120, 0, -60 },
		LeftElbow = { 10, 0, 0 },
		RightHip = { 55, 0, 0 },
		RightKnee = { -95, 0, 0 },
		RightAnkle = { 20, 0, 0 },
		LeftHip = { 15, 0, 0 },
		LeftKnee = { -35, 0, 0 },
		LeftAnkle = { 15, 0, 0 },
	},
	-- Hanging at the top, arched back, rod straight up.
	apex = {
		Root = { 0, 0, 0, V(0, 3.1, 0) },
		Waist = { 18, 0, 0 },
		Neck = { -22, 0, 0 },
		RightShoulder = { 180, 0, 0 },
		RightElbow = { 0, 0, 0 },
		RightWrist = { -5, 0, 0 },
		LeftShoulder = { 100, 0, -85 },
		LeftElbow = { 5, 0, 0 },
		RightHip = { 70, 0, 0 },
		RightKnee = { -110, 0, 0 },
		RightAnkle = { 20, 0, 0 },
		LeftHip = { 60, 0, 0 },
		LeftKnee = { -100, 0, 0 },
		LeftAnkle = { 20, 0, 0 },
	},
	-- Land low, coiled for the overhead whip.
	hold = {
		Root = { 0, -38, 0, V(0, -0.65, 0) },
		Waist = { 18, -30, 0 },
		Neck = { -5, 62, 0 },
		RightShoulder = { 160, 0, 15 },
		RightElbow = { 10, 0, 0 },
		RightWrist = { -20, 0, 0 },
		LeftShoulder = { 88, 62, 0 },
		LeftElbow = { 8, 0, 0 },
		RightHip = { 50, 0, 0 },
		RightKnee = { -88, 0, 0 },
		RightAnkle = { 38, 0, 0 },
		LeftHip = { 55, 0, 0 },
		LeftKnee = { -25, 0, 0 },
		LeftAnkle = { -30, 0, 0 },
	},
	-- Everything into it: a long, low lunge.
	whip = {
		Root = { 0, 15, 0, V(0, -0.6, -0.5) },
		Waist = { -32, 20, 0 },
		Neck = { 16, -30, 0 },
		RightShoulder = { 72, -10, 0 },
		RightElbow = { 6, 0, 0 },
		RightWrist = { -5, 0, 0 },
		LeftShoulder = { -30, 0, -20 },
		LeftElbow = { 20, 0, 0 },
		LeftHip = { 60, 0, 0 },
		LeftKnee = { -70, 0, 0 },
		LeftAnkle = { 10, 0, 0 },
		RightHip = { -30, 0, 0 },
		RightKnee = { -30, 0, 0 },
		RightAnkle = { 60, 0, 0 },
	},
	-- Fist to the sky as it flies.
	follow = {
		Root = { 0, 10, 0, V(0, -0.15, -0.15) },
		Waist = { -8, 12, 0 },
		Neck = { 12, -20, 0 },
		RightShoulder = { 65, 0, 10 },
		RightElbow = { 28, 0, 0 },
		RightWrist = { 0, 0, 0 },
		LeftShoulder = { 172, 0, -20 },
		LeftElbow = { 8, 0, 0 },
		LeftHip = { 35, 0, 0 },
		LeftKnee = { -35, 0, 0 },
		LeftAnkle = { 0, 0, 0 },
		RightHip = { -10, 0, 0 },
		RightKnee = { -25, 0, 0 },
		RightAnkle = { 35, 0, 0 },
	},
}

Shared.timeline = {
	{ t = 0.40, pose = "brace" },
	{ t = 3.05, pose = "brace", stop = true },
	{ t = 4.60, pose = "brace2" },
	{ t = H, pose = "brace2", stop = true },
	{ t = H + 0.45, pose = "leap" },
	{ t = H + 0.90, pose = "apex", stop = true },
	{ t = H + 1.35, pose = "hold", stop = true },
	{ t = T.whip, pose = "whip" },
	{ t = H + 2.30, pose = "follow" },
	{ t = H + 3.10, pose = "fishing", stop = true },
}
Shared.phases = {
	{ t = 0.00, name = "ready" },
	{ t = H, name = "windup" },
	{ t = H + 0.95, name = "hold" },
	{ t = H + 1.35, name = "whip" },
}
Shared.release = T.release
Shared.castSound = H + 1.55
Shared.spins = {
	{ joint = "Root", channel = "y", from = H + 0.37, to = H + 1.17, degrees = -360 }, -- spinning leap
}

-- Camera, in the caster's frame (X right, Y up from the root, Z behind; -Z is out over the water).
-- Stays wide while the count races (behind, round to the left, side-on), then cuts on each of
-- 97 / 98 / 99 (`cut` = hard cut) to a new angle, trailer-style: low behind the player looking
-- down the river, out over the river looking back at them,
-- then overhead and turning. On 100 it cuts (under the flash) to a low hero angle for the leap,
-- then swings side-on for the whip.
local S1, S2, S3 = T.slow[1], T.slow[2], T.slow[3]
Shared.camera = {
	-- One steady move: straight behind, then a slow push in and down that settles the player on the
	-- right third, the whole body in frame, with the river open ahead for the leviathan glimpses.
	{ t = 0.10, pos = V(0, 4.5, 25), look = V(0, 2, -6), fov = 55 },
	{ t = 1.60, pos = V(-4.5, 4, 23), look = V(-0.5, 2.5, -14), fov = 52 },
	{ t = 3.20, pos = V(-7, 3.4, 21), look = V(-1, 2.5, -16), fov = 50, roll = 1 },
	{ t = S1 - 0.01, pos = V(-7.5, 3.2, 20), look = V(-1, 2.5, -16), fov = 49, roll = 2 },
	{ t = S1, cut = true, pos = V(4, -1.2, 12), look = V(-1, 2.5, -14), fov = 50, roll = 5 }, -- 97: low behind, other side
	{ t = S2 - 0.01, pos = V(3.6, -1.1, 10.8), look = V(-1, 2.5, -14), fov = 47, roll = 6 },
	{ t = S2, cut = true, pos = V(-9, 3, -13), look = V(0, 0.6, -1), fov = 44 }, -- 98: out over the river, looking back
	{ t = S3 - 0.01, pos = V(-8.2, 2.8, -11.8), look = V(0, 0.6, -1), fov = 41, roll = -3 },
	{ t = S3, cut = true, pos = V(2.5, 15, 1.5), look = V(0, -1, -2), fov = 50 }, -- 99: overhead
	{ t = H, pos = V(2, 12.5, 1.2), look = V(0, -1, -2), fov = 46, roll = 28 }, -- sinking, turning
	{ t = H + 0.02, cut = true, pos = V(19, 1.5, -21), look = V(0, 6, -6), fov = 64, roll = -5 }, -- 100: wide, low, the leviathan bursts up
	{ t = H + 0.90, pos = V(21, 3.5, -12), look = V(0, 6, -1), fov = 64, roll = -6 }, -- it circles the player at the apex
	{ t = H + 1.40, pos = V(18, 3.5, 4), look = V(0, 3.5, 0), fov = 60 }, -- side-on for the whip
	{ t = H + 1.95, pos = V(19, 3.5, 1), look = V(-1.5, 3.5, -4), fov = 60 },
}

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------
function Local.Sfx(name: string, parent: Instance?, volume: number?, speed: number?): Sound?
	local template = SoundService:FindFirstChild(name)
	if not (template and template:IsA("Sound")) then
		return nil
	end
	local sound = template:Clone()
	sound.Name = "SecretCast_" .. name
	sound.Looped = false
	sound.Volume = template.Volume * (volume or 1)
	sound.PlaybackSpeed = speed or 1
	local sfx = SoundService:FindFirstChild("SFX")
	if sfx and sfx:IsA("SoundGroup") then
		sound.SoundGroup = sfx
	end
	sound.Parent = parent or SoundService
	sound:Play()
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	return sound
end

function Local.Tween(instance: Instance, time: number, props, style: Enum.EasingStyle?, direction: Enum.EasingDirection?)
	local tween = TweenService:Create(
		instance,
		TweenInfo.new(time, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		props
	)
	tween:Play()
	return tween
end

function Local.Label(parent: Instance, name: string, text: string, position: UDim2, height: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = position
	label.Size = UDim2.fromScale(0.9, height)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextTransparency = 1
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = Color3.fromRGB(20, 8, 40)
	stroke.Transparency = 1
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Parent = label
	label.Parent = parent
	return label
end

function Local.Gradient(parent: Instance, a: Color3, b: Color3): UIGradient
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, a),
		ColorSequenceKeypoint.new(0.5, b),
		ColorSequenceKeypoint.new(1, a),
	})
	gradient.Parent = parent
	return gradient
end

function Local.ShowLabel(label: TextLabel, transparency: number, time: number)
	Local.Tween(label, time, { TextTransparency = transparency })
	Local.Tween(label:FindFirstChildOfClass("UIStroke"), time, { Transparency = transparency })
end

------------------------------------------------------------------------
-- fx: everything around the cast. ctx = { character, start, waterSpot, target }; uses character.
-- Returns { update = function(t), destroy = function() }; FishingCast calls update every frame
-- with seconds since the click and destroy once the cast is over (or cut short).
------------------------------------------------------------------------
function Shared.fx(ctx)
	local character: Model = ctx.character
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = workspace.CurrentCamera
	local alive = true
	local cleanup: { Instance } = {}
	local function own<X>(instance: X): X
		table.insert(cleanup, instance :: any)
		return instance
	end

	------------------------------------------------------------------
	-- Screen
	------------------------------------------------------------------
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local gui = own(Instance.new("ScreenGui"))
	gui.Name = "SecretCastTitle"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BorderSizePixel = 0
	flash.BackgroundColor3 = Color3.fromRGB(255, 244, 214)
	flash.BackgroundTransparency = 1
	flash.ZIndex = 10
	flash.Parent = gui

	local title = Local.Label(gui, "Title", "SECRET CAST", UDim2.fromScale(0.5, 0.25), 0.1)
	local titleGradient = Local.Gradient(title, MYSTIC, MYSTIC_2)
	local counter = Local.Label(gui, "Counter", "1 in 1", UDim2.fromScale(0.5, 0.355), 0.085)
	local counterStroke = counter:FindFirstChildOfClass("UIStroke") :: UIStroke
	counterStroke.LineJoinMode = Enum.LineJoinMode.Miter
	local counterGradient = Local.Gradient(counter, Color3.new(1, 1, 1), Color3.fromRGB(225, 225, 255))
	local titleScale = title:FindFirstChildOfClass("UIScale") :: UIScale
	local counterScale = counter:FindFirstChildOfClass("UIScale") :: UIScale
	-- Red / cyan copies that flash either side of the number on 97, 98, 99 (a glitch hit).
	local ghosts = {}
	for i, color in { Color3.fromRGB(255, 60, 90), Color3.fromRGB(60, 230, 255) } do
		local ghost = Local.Label(gui, "Ghost" .. i, "", counter.Position, 0.085)
		ghost.TextColor3 = color
		ghost.ZIndex = 0
		local ghostStroke = ghost:FindFirstChildOfClass("UIStroke") :: UIStroke
		ghostStroke.Enabled = false
		ghosts[i] = ghost
	end

	------------------------------------------------------------------
	-- Lighting
	------------------------------------------------------------------
	local grade = own(Instance.new("ColorCorrectionEffect"))
	grade.Name = "SecretCastGrade"
	grade.Parent = Lighting

	------------------------------------------------------------------
	-- Music: the cast bed drains out for the count and comes back on 100.
	------------------------------------------------------------------
	local bed = SoundService:FindFirstChild("CastBed") :: Sound?
	local bedVolume = if bed and bed:IsA("Sound") then bed.Volume else nil

	------------------------------------------------------------------
	-- World: motes through the count, aura on 100.
	------------------------------------------------------------------
	local aura = Instance.new("Attachment")
	aura.Name = "SecretCastAura"
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkles.Color = ColorSequence.new(GOLD, GOLD_DEEP)
	sparkles.LightEmission = 0.8
	sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	sparkles.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	sparkles.Lifetime = NumberRange.new(0.6, 1.2)
	sparkles.Speed = NumberRange.new(6, 14)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Drag = 3
	sparkles.Rate = 0
	sparkles.Enabled = false
	sparkles.Parent = aura
	if root then
		aura.Parent = root
		own(aura)
	end

	-- The leviathan: glimpsed out on the river during the count, bursts up on 100, circles the
	-- player through the leap, then flies alongside the bobber and dives when it lands.
	local look = if root then root.CFrame.LookVector else V(0, 0, -1)
	local flat = V(look.X, 0, look.Z)
	flat = if flat.Magnitude > 1e-3 then flat.Unit else V(0, 0, -1)
	local origin = if root then root.Position else V()
	local frame = CFrame.lookAt(origin, origin + flat)
	local waterY = if ctx.waterSpot then ctx.waterSpot.Y else origin.Y - 7.3
	local w = waterY - origin.Y -- the water surface, relative to the root
	local function fp(x: number, y: number, z: number): Vector3
		return frame:PointToWorldSpace(V(x, y, z))
	end
	local lev = SecretLeviathan.new()
	lev:SetWater(waterY) -- voxel droplets fly off it wherever it breaks the surface
	local levPhase: string? = nil
	local levDived = false
	local levLast: Vector3? = nil
	-- Breaches during the count: up out of the river, over in an arch and back under (the body
	-- follows the head's path, so it arches through the surface like a real sea serpent).
	-- `stop` (in u) is when the tail is well under again; passes must not overlap in time, or the
	-- first one hides the next.
	local PASSES = {
		-- In the race: out on the river, left of the player, swimming right to left.
		{ id = "far", t0 = 1.6, dur = 1.6, stop = 1.3, p0 = fp(-2, w - 10, -68), c = fp(-18, w + 30, -57), p1 = fp(-34, w - 10, -46) },
		-- Into 97: closer, on the right of the low shot down the river (the player fills the left).
		{ id = "near", t0 = 3.7, dur = 1.2, stop = 1.7, p0 = fp(2, w - 10, -44), c = fp(15, w + 27, -34), p1 = fp(28, w - 10, -26) },
	}
	local function bezier(p0: Vector3, c: Vector3, p1: Vector3, u: number): Vector3
		local v = 1 - u
		return p0 * (v * v) + c * (2 * v * u) + p1 * (u * u)
	end
	local function cubic(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u: number): Vector3
		local v = 1 - u
		return p0 * (v * v * v) + p1 * (3 * v * v * u) + p2 * (3 * v * u * u) + p3 * (u * u * u)
	end
	-- On 100 it bursts up out of the river (front left, the right of the hero shot), roaring at the
	-- camera, and sweeps round into a circle about the player: front right, round behind, out to the
	-- left, where it leaves heading straight down the river for the chase. Every leg hands over at
	-- the same speed and heading, so the head never stalls or kinks.
	local BURST_TIME = 0.75
	local ORBIT_FROM, ORBIT_TO = T.hundred + BURST_TIME, T.release - 0.02
	local ORBIT_R = 11
	local ORBIT_A0, ORBIT_A1 = math.pi / 4, math.pi * 1.5
	local ORBIT_SPEED = ORBIT_R * (ORBIT_A1 - ORBIT_A0) / (ORBIT_TO - ORBIT_FROM)
	local function orbitAt(t: number): Vector3
		local u = math.clamp((t - ORBIT_FROM) / (ORBIT_TO - ORBIT_FROM), 0, 1)
		local a = ORBIT_A0 + (ORBIT_A1 - ORBIT_A0) * u
		local r = ORBIT_R + 1.2 * math.sin(u * math.pi)
		return fp(r * math.sin(a), 9 - 1.5 * u + 0.8 * math.sin(a * 2), -r * math.cos(a))
	end
	-- Burst: shoots up out of the water (breaking the surface as the flash clears), then curves over
	-- into the orbit's first heading.
	local B0, B1 = fp(-14, w - 18, -21), fp(-13, w + 10, -20)
	local B3 = orbitAt(ORBIT_FROM)
	local B2 = B3 - frame:VectorToWorldSpace(V(math.cos(ORBIT_A0), 0, math.sin(ORBIT_A0))) * (ORBIT_SPEED * BURST_TIME / 3)
	local function followAt(t: number): Vector3
		local caster = ctx.caster
		local bob = (caster and caster:getBobberPosition()) or ctx.target or fp(0, w, -30)
		-- Ahead and to the left of the bobber, skimming the water and weaving. The body and tail run
		-- about 40 studs back from the head and the chase camera sits about 10 behind the bobber, so
		-- this far ahead and out the tail leaves the frame on the left instead of sweeping past
		-- the lens. It also pulls steadily further ahead, so it keeps swimming when the bobber slows
		-- over its last skips (weaving on the spot would coil the body up behind the head).
		return bob
			+ flat * (36 + 10 * math.max(t - T.release, 0))
			+ V(0, 2.5 + math.sin(t * 3.1) * 1, 0)
			+ frame.RightVector * (-10.5 + math.sin(t * 2.4) * 2)
	end
	-- Where the head is at time t, and which leg of its route that is (nil = out of sight).
	local function headAt(t: number): (Vector3?, string?)
		if t >= T.hundred then
			if t < ORBIT_FROM then
				return cubic(B0, B1, B2, B3, (t - T.hundred) / BURST_TIME), "burst"
			elseif t < ORBIT_TO then
				return orbitAt(t), "burst"
			end
			-- Leave the circle (out on the left, heading down the river) and curve out to the
			-- bobber, staying left of its line so it never swings across the chase camera.
			local u = math.clamp((t - ORBIT_TO) / 0.7, 0, 1)
			local last = orbitAt(ORBIT_TO)
			local follow = followAt(t)
			if u >= 1 then
				return follow, "burst"
			end
			-- The control point is set so it leaves at the orbit's speed.
			return bezier(last, last + flat * (ORBIT_SPEED * 0.7 / 2.6), follow, u * (1.3 - 0.3 * u)), "burst"
		end
		for _, pass in PASSES do
			local u = (t - pass.t0) / pass.dur
			if u >= 0 and u < pass.stop then
				-- A gentle sideways sway so the arch isn't a stiff parabola.
				local across = (pass.p1 - pass.p0) * V(1, 0, 1)
				local side = V(-across.Z, 0, across.X).Unit
				return bezier(pass.p0, pass.c, pass.p1, u) + side * (math.sin(u * math.pi * 2) * 3), pass.id
			end
		end
		return nil, nil
	end

	-- Motes rising off the ground around the player; they hang in the air during the silence.
	local motesAt = Instance.new("Attachment")
	motesAt.Name = "SecretCastMotes"
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	motes.Color = ColorSequence.new(MYSTIC_2, MYSTIC)
	motes.LightEmission = 1
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	motes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	motes.Lifetime = NumberRange.new(1.4, 2.2)
	motes.Speed = NumberRange.new(3, 7)
	motes.SpreadAngle = Vector2.new(70, 70)
	motes.Drag = 1.2
	motes.EmissionDirection = Enum.NormalId.Top
	motes.Rate = 0
	motes.Parent = motesAt
	if root then
		motesAt.Position = V(0, -2.6, 0)
		motesAt.Parent = root
		own(motesAt)
	end

	------------------------------------------------------------------
	-- Camera shake (on top of FishingCamera, which keeps its own unshaken CFrame).
	------------------------------------------------------------------
	local shake = 0
	local fovKick = 0
	local boomAt = nil
	local whipAt = nil
	local beatAt = nil
	local bindName = "SecretCastShake"
	RunService:BindToRenderStep(bindName, Enum.RenderPriority.Camera.Value + 2, function()
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			return
		end
		local now = os.clock()
		local amount = shake
		local kick = 0
		if boomAt then
			local k = math.max(0, 1 - (now - boomAt) / 0.9)
			amount += 0.7 * k * k
			kick += fovKick * k * k
		end
		if beatAt then
			-- A slow beat: a quick zoom-in punch on the new shot.
			local k = math.max(0, 1 - (now - beatAt) / 0.4)
			kick -= 7 * k * k
			amount += 0.12 * k * k
		end
		if whipAt then
			local k = math.max(0, 1 - (now - whipAt) / 0.45)
			amount += 0.3 * k * k
		end
		if amount > 0.001 then
			local n = now * 26
			local offset = V(math.noise(n, 0.3), math.noise(n, 7.1), 0) * amount
			camera.CFrame *= CFrame.new(offset) * CFrame.Angles(0, 0, math.rad(math.noise(n, 13.7) * amount * 5))
		end
		if kick ~= 0 then
			camera.FieldOfView = math.clamp(camera.FieldOfView + kick, 20, 110)
		end
	end)

	------------------------------------------------------------------
	-- Timeline
	------------------------------------------------------------------
	local ticks = Local.TickTimes()
	local shown = 0
	local lastTickSound = 0
	local fired = {}
	local heartbeat: Sound? = nil
	local riser: Sound? = nil
	local function once(key: string, t: number, at: number): boolean
		if not fired[key] and t >= at then
			fired[key] = true
			return true
		end
		return false
	end

	local function setCount(n: number)
		counter.Text = "1 in " .. n
		if n >= 97 and n < 100 then
			-- Crawling: each one lands bigger and redder.
			local k = (n - 96) / 3
			counterGradient.Color = ColorSequence.new(Color3.new(1, 1, 1):Lerp(RED, k * 0.7))
			counterScale.Scale = 1.25 + 0.15 * k
			Local.Tween(counterScale, 0.35, { Scale = 1.05 + 0.1 * k }, Enum.EasingStyle.Back)
			Local.Sfx("LuckTick", nil, 2.2, 0.75 - 0.08 * (n - 97))
			Local.Sfx("LuckPulse", nil, 1.6 + 0.5 * k, 0.8)
			Local.Sfx("RevealImpact", nil, 0.5 + 0.15 * (n - 97), 0.75 - 0.05 * (n - 97))
			shake = 0.04 + 0.03 * k
			beatAt = os.clock()
			for i, ghost in ghosts do
				ghost.Text = counter.Text
				ghost.Position = counter.Position + UDim2.fromOffset(if i == 1 then -7 else 7, if i == 1 then 2 else -2)
				ghost.TextTransparency = 0.15
				local ghostScale = ghost:FindFirstChildOfClass("UIScale") :: UIScale
				ghostScale.Scale = counterScale.Scale
				Local.Tween(ghost, 0.25, { TextTransparency = 1, Position = counter.Position })
			end
		elseif n <= 6 then
			-- The first few creep in, each one a heavy thud.
			counterScale.Scale = 1.3
			Local.Tween(counterScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
			Local.Sfx("LuckPulse", nil, 1.5, 0.6 + 0.04 * n)
			Local.Sfx("LuckTick", nil, 1.5, 0.7)
			shake = 0.03
		elseif n < 97 then
			counterScale.Scale = 1.08
			Local.Tween(counterScale, 0.08, { Scale = 1 })
			local now = os.clock()
			if now - lastTickSound > 0.035 then
				lastTickSound = now
				Local.Sfx("LuckTick", nil, 1.2, 0.8 + 0.9 * (n / 96))
			end
		end
	end

	local function hundred()
		-- The stamp.
		counter.Text = "1 in 100"
		if ctx.onSecretReveal then
			ctx.onSecretReveal()
		end
		counterGradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, GOLD_DEEP),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 248, 200)),
			ColorSequenceKeypoint.new(1, GOLD_DEEP),
		})
		titleGradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, GOLD),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 230)),
			ColorSequenceKeypoint.new(1, GOLD),
		})
		counterScale.Scale = 2.1
		Local.Tween(counterScale, 0.45, { Scale = 1.2 }, Enum.EasingStyle.Back)
		titleScale.Scale = 1.3
		Local.Tween(titleScale, 0.45, { Scale = 1.08 }, Enum.EasingStyle.Back)
		flash.BackgroundTransparency = 0.05
		Local.Tween(flash, 0.7, { BackgroundTransparency = 1 })
		-- Golden grade, settling to a richer-than-normal look for the leap.
		grade.TintColor = Color3.fromRGB(255, 225, 160)
		grade.Brightness = 0.3
		grade.Saturation = 0.35
		grade.Contrast = 0.15
		Local.Tween(grade, 1.2, { TintColor = Color3.fromRGB(255, 244, 222), Brightness = 0.04, Saturation = 0.25 })
		-- Sound.
		Local.Sfx("RevealImpact", nil, 1.3)
		Local.Sfx("RevealLegendary", nil, 1.3)
		Local.Sfx("RevealSparkle", nil, 1.2)
		if bed and bed.Parent and bedVolume then
			Local.Tween(bed, 0.6, { Volume = bedVolume * 1.15 })
		end
		boomAt, fovKick, shake = os.clock(), 14, 0
		-- Aura.
		sparkles.Enabled = true
		sparkles:Emit(70)
		sparkles.Rate = 30
		motes.TimeScale = 1
		motes.Rate = 0
	end

	local function update(t: number)
		if not alive then
			return
		end

		-- The cast bed drains away; a low tremor starts.
		if once("drain", t, 0.05) then
			if bed and bed.Parent then
				Local.Tween(bed, 1.2, { Volume = 0 })
			end
			Local.Sfx("RevealWhoosh", nil, 1.2, 0.7)
			shake = 0.015
		end
		-- "SECRET CAST" types itself in, a tick per letter, then lands with a thud.
		if once("title", t, T.title) then
			title.MaxVisibleGraphemes = 0
			title.TextTransparency = 0
			local titleStroke = title:FindFirstChildOfClass("UIStroke") :: UIStroke
			titleStroke.Transparency = 0
			Local.Sfx("RevealWhoosh", nil, 1.2, 0.6)
		end
		if t >= T.title and t < T.titleDone + 0.1 then
			local letters = #title.Text
			local n = math.clamp(math.floor((t - T.title) / (T.titleDone - T.title) * letters) + 1, 0, letters)
			if n > title.MaxVisibleGraphemes and title.MaxVisibleGraphemes >= 0 then
				title.MaxVisibleGraphemes = n
				if title.Text:sub(n, n) ~= " " then
					Local.Sfx("LuckTick", nil, 1.6, 0.55 + 0.03 * n)
				end
			end
		end
		if once("titleDone", t, T.titleDone) then
			title.MaxVisibleGraphemes = -1
			titleScale.Scale = 1.25
			Local.Tween(titleScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
			Local.ShowLabel(counter, 0, 0.25)
			Local.Sfx("RevealImpact", nil, 0.6, 0.8)
			beatAt = os.clock()
		end
		if once("riser", t, T.riser) then
			riser = Local.Sfx("RevealRiser", nil, 1.2, 4.1 / (T.breath - T.riser))
		end
		if once("heartbeat", t, T.heartbeat) then
			heartbeat = Local.Sfx("RevealHeartbeat", nil, 1.1, 0.8)
		end
		if once("breath", t, T.breath) then
			-- Silence and a held breath before the stamp.
			for _, sound in { heartbeat, riser } do
				if sound and sound.Parent then
					Local.Tween(sound, 0.15, { Volume = 0 })
				end
			end
			shake = 0
			motes.TimeScale = 0.03 -- the motes hang in the air
		end

		-- Shimmer the title.
		titleGradient.Offset = Vector2.new(math.sin(t * 2.2) * 0.5, 0)
		counterGradient.Offset = Vector2.new(math.sin(t * 3) * 0.4, 0)

		-- The count.
		local target = 0
		for n = shown + 1, 100 do
			if t >= ticks[n] then
				target = n
			else
				break
			end
		end
		if target > shown then
			shown = target
			if shown == 100 then
				hundred()
			else
				setCount(shown)
			end
		end
		if shown < 97 and shown > 0 and t < T.breath then
			shake = 0.015 + 0.03 * (shown / 96)
		end

		-- Motes thicken as the count climbs and stop in the silence before 100.
		if t >= T.countStart and t < T.hundred then
			local frozen = t >= T.breath
			motes.Rate = if frozen then 0 else 3 + 45 * math.clamp(shown / 96, 0, 1)
		end

		-- Leviathan.
		if not levDived then
			local caster = ctx.caster
			if t > T.release + 0.3 and caster and caster.state == "fishing" then
				-- The bobber has landed: it dives in beside it.
				levDived = true
				lev:Dive(flat, waterY, function()
					Local.Sfx("HeavySplash", nil, 1.2)
				end)
			else
				local position, leg = headAt(t)
				if position then
					-- It glares at the camera as it bursts out, then watches the player it circles.
					if t >= T.hundred and t < ORBIT_FROM then
						lev:LookAt(camera.CFrame.Position)
					elseif t >= ORBIT_FROM and t < ORBIT_TO and root then
						lev:LookAt(root.Position + V(0, 2, 0))
					else
						lev:LookAt(nil)
					end
					local ahead = headAt(t + 0.03)
					local direction = if ahead then ahead - position else (if levLast then position - levLast else flat)
					local cf = SecretLeviathan.Facing(position, direction)
					if leg ~= levPhase then
						levPhase = leg
						lev:Reset(cf)
						if leg == "burst" then
							Local.Sfx("BigSplash", nil, 1.2)
							Local.Sfx("RevealWhoosh", nil, 1.6, 0.45)
						end
					else
						lev:Pose(cf)
					end
					levLast = position
					lev:FadeNear(camera, 11)
				elseif levPhase then
					levPhase = nil
					lev:Hide()
				end
			end
		end
		if once("roar", t, T.hundred + 0.25) then
			lev:Roar()
		end
		for _, pass in PASSES do
			if once("pass" .. pass.id, t, pass.t0 + pass.dur * 0.45) then
				Local.Sfx("RevealWhoosh", nil, 1.5, 0.4)
				Local.Sfx("LuckPulse", nil, 1.4, 0.5)
				shake = math.max(shake, 0.05)
			end
		end
		if once("follow", t, T.release) then
			Local.Sfx("RevealWhoosh", nil, 1.4, 0.55)
		end

		-- The whip lands with a kick of its own.
		if once("whip", t, T.whip) then
			whipAt = os.clock()
			Local.Sfx("RevealWhoosh", nil, 1.6, 0.85)
		end
		if once("leap", t, T.leap) then
			Local.Sfx("RevealWhoosh", nil, 1.4, 0.6)
		end

		-- Clear the screen for the chase.
		if once("out", t, T.titleOut) then
			Local.ShowLabel(title, 1, 0.3)
			Local.ShowLabel(counter, 1, 0.3)
			Local.Tween(titleScale, 0.3, { Scale = 0.8 })
			Local.Tween(grade, 0.9, { TintColor = Color3.new(1, 1, 1), Brightness = 0, Saturation = 0, Contrast = 0 })
		end
		if once("auraOff", t, T.release + 0.4) then
			sparkles.Enabled = false
		end
	end

	local function destroy()
		if not alive then
			return
		end
		alive = false
		pcall(function()
			RunService:UnbindFromRenderStep(bindName)
		end)
		if not levDived then
			levDived = true
			if lev.visible then
				lev:Dive(flat, waterY)
			else
				lev:Destroy()
			end
		end
		if bed and bed.Parent and bedVolume then
			bed.Volume = bedVolume
		end
		for _, sound in { heartbeat, riser } do
			if sound and sound.Parent then
				sound:Destroy()
			end
		end
		-- Ease the grade back rather than popping, then clear everything up.
		Local.Tween(grade, 0.4, { TintColor = Color3.new(1, 1, 1), Brightness = 0, Saturation = 0, Contrast = 0 })
		gui.Enabled = false
		task.delay(0.5, function()
			for _, instance in cleanup do
				instance:Destroy()
			end
		end)
	end

	return { update = update, destroy = destroy }
end

return Shared
