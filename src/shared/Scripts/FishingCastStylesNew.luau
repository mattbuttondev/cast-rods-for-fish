--[[
	FishingCastStylesNew
	TEMPORARY: 10 alternative cast animations to choose from with the admin cast picker
	(Controllers/CastPickerTemp). Merged into FishingCastStyles.Library by name; same format as
	the styles there (see its header). Once picked, move the chosen ones into
	FishingCastStyles, point ByRod at them and delete this file.

	Rod direction rule of thumb: the rod's elevation above level-forward is about
	shoulder pitch + wrist pitch - 35 (minus any forward lean), so 35 = level, 125 = straight up,
	> 125 = leaning back over the shoulder. With the hand low, keep it above about -10 or the
	tip goes through the floor.
]]

local V = Vector3.new

local Shared = {}

-- Relaxed knees for poses that don't care about the legs.
local function easyLegs(pose, bend: number?)
	local b = bend or 1
	pose.RightHip = pose.RightHip or { 10 * b, 0, 0 }
	pose.RightKnee = pose.RightKnee or { -18 * b, 0, 0 }
	pose.RightAnkle = pose.RightAnkle or { 8 * b, 0, 0 }
	pose.LeftHip = pose.LeftHip or { 10 * b, 0, 0 }
	pose.LeftKnee = pose.LeftKnee or { -18 * b, 0, 0 }
	pose.LeftAnkle = pose.LeftAnkle or { 8 * b, 0, 0 }
	return pose
end

------------------------------------------------------------------------
-- 1. Fly Fisher: two smooth false casts (rod rocking between 11 and 1 o'clock) while the free
-- hand hauls the line, then the rod lays it out over the water.
------------------------------------------------------------------------
do
	local function back(waist)
		return easyLegs({
			Root = { 0, -10, 0, V(0, -0.1, 0) },
			Waist = { waist, -8, 0 },
			Neck = { -4, 15, 0 },
			RightShoulder = { 150, 0, 15 },
			RightElbow = { 30, 0, 0 },
			RightWrist = { -5, 0, 0 },
			LeftShoulder = { 45, 0, -10 },
			LeftElbow = { 70, 0, 0 },
		})
	end
	local function front(waist)
		return easyLegs({
			Root = { 0, -10, 0, V(0, -0.1, 0) },
			Waist = { waist, -8, 0 },
			Neck = { 4, 15, 0 },
			RightShoulder = { 108, 0, 15 },
			RightElbow = { 25, 0, 0 },
			RightWrist = { -10, 0, 0 },
			LeftShoulder = { -15, 0, -15 },
			LeftElbow = { 20, 0, 0 },
		})
	end
	Shared.FlyFisher = {
		name = "Fly Fisher",
		poses = {
			ready = easyLegs({
				Root = { 0, -10, 0, V(0, -0.1, 0) },
				Waist = { 0, -8, 0 },
				Neck = { 0, 15, 0 },
				RightShoulder = { 75, 0, 15 },
				RightElbow = { 30, 0, 0 },
				RightWrist = { 0, 0, 0 },
				LeftShoulder = { 25, 0, -10 },
				LeftElbow = { 50, 0, 0 },
			}),
			back1 = back(6),
			front1 = front(-6),
			back2 = back(8),
			front2 = front(-8),
			lay = easyLegs({
				Root = { 0, -5, 0, V(0, -0.2, -0.1) },
				Waist = { -12, -5, 0 },
				Neck = { 10, 10, 0 },
				RightShoulder = { 70, 0, 10 },
				RightElbow = { 10, 0, 0 },
				RightWrist = { -5, 0, 0 },
				LeftShoulder = { -20, 0, -15 },
				LeftElbow = { 15, 0, 0 },
				LeftHip = { 30, 0, 0 },
				LeftKnee = { -30, 0, 0 },
				LeftAnkle = { 0, 0, 0 },
			}, 1.3),
		},
		timeline = {
			{ t = 0.25, pose = "ready" },
			{ t = 0.52, pose = "back1" },
			{ t = 0.80, pose = "front1" },
			{ t = 1.05, pose = "back2" },
			{ t = 1.32, pose = "front2" },
			{ t = 1.75, pose = "lay" },
			{ t = 2.85, pose = "fishing", stop = true },
		},
		phases = {
			{ t = 0.00, name = "ready" },
			{ t = 0.25, name = "windup" },
			{ t = 1.05, name = "hold" },
			{ t = 1.12, name = "whip" },
		},
		release = 1.3,
		castSound = 1.15,
	}
end

------------------------------------------------------------------------
-- 2. Underhand Lob: crouched pendulum swing, rod scooped up and forward.
------------------------------------------------------------------------
Shared.UnderhandLob = {
	name = "Underhand Lob",
	poses = {
		ready = {
			Root = { 0, -5, 0, V(0, -0.2, 0) },
			Waist = { -10, 0, 0 },
			Neck = { 10, 0, 0 },
			RightShoulder = { 40, 0, 10 },
			RightElbow = { 15, 0, 0 },
			RightWrist = { 15, 0, 0 },
			LeftShoulder = { 30, 0, -15 },
			LeftElbow = { 30, 0, 0 },
			RightHip = { 35, 0, 0 },
			RightKnee = { -55, 0, 0 },
			RightAnkle = { 20, 0, 0 },
			LeftHip = { 35, 0, 0 },
			LeftKnee = { -55, 0, 0 },
			LeftAnkle = { 20, 0, 0 },
		},
		-- Swing the rod back low beside the hip, rod still pointing forward-up.
		backswing = {
			Root = { 0, -15, 0, V(0, -0.3, 0.1) },
			Waist = { -22, -5, 0 },
			Neck = { 22, 10, 0 },
			RightShoulder = { -40, 0, 20 },
			RightElbow = { 10, 0, 0 },
			RightWrist = { 85, 0, 0 },
			LeftShoulder = { 70, 0, -20 },
			LeftElbow = { 15, 0, 0 },
			RightHip = { 45, 0, 0 },
			RightKnee = { -70, 0, 0 },
			RightAnkle = { 25, 0, 0 },
			LeftHip = { 40, 0, 0 },
			LeftKnee = { -50, 0, 0 },
			LeftAnkle = { 10, 0, 0 },
		},
		-- Scoop through, stepping onto the front foot.
		scoop = {
			Root = { 0, 5, 0, V(0, -0.15, -0.3) },
			Waist = { 5, 5, 0 },
			Neck = { -5, -5, 0 },
			RightShoulder = { 100, 0, 10 },
			RightElbow = { 5, 0, 0 },
			RightWrist = { 10, 0, 0 },
			LeftShoulder = { -25, 0, -20 },
			LeftElbow = { 20, 0, 0 },
			LeftHip = { 40, 0, 0 },
			LeftKnee = { -35, 0, 0 },
			LeftAnkle = { 0, 0, 0 },
			RightHip = { -10, 0, 0 },
			RightKnee = { -30, 0, 0 },
			RightAnkle = { 35, 0, 0 },
		},
		follow = easyLegs({
			Root = { 0, 0, 0, V(0, -0.1, -0.15) },
			Waist = { 5, 0, 0 },
			Neck = { -10, 0, 0 },
			RightShoulder = { 85, 0, 10 },
			RightElbow = { 15, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 10, 0, -15 },
			LeftElbow = { 30, 0, 0 },
		}),
	},
	timeline = {
		{ t = 0.30, pose = "ready" },
		{ t = 0.95, pose = "backswing" },
		{ t = 1.10, pose = "backswing", stop = true },
		{ t = 1.42, pose = "scoop" },
		{ t = 2.05, pose = "follow" },
		{ t = 2.80, pose = "fishing", stop = true },
	},
	phases = {
		{ t = 0.00, name = "ready" },
		{ t = 0.30, name = "windup" },
		{ t = 0.95, name = "hold" },
		{ t = 1.10, name = "whip" },
	},
	release = 1.33,
	castSound = 1.2,
}

------------------------------------------------------------------------
-- 3. Backhand Flick: rod wound across the body to the left shoulder, flicked out like a
-- frisbee backhand as the body unwinds.
------------------------------------------------------------------------
Shared.Backhand = {
	name = "Backhand Flick",
	poses = {
		ready = easyLegs({
			Root = { 0, 10, 0, V(0, -0.15, 0) },
			Waist = { 0, 5, 0 },
			Neck = { 0, -10, 0 },
			RightShoulder = { 70, 0, -20 },
			RightElbow = { 40, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 15, 0, -20 },
			LeftElbow = { 30, 0, 0 },
		}),
		-- Wound up: turned left, rod hand by the left shoulder, rod pointing back over it.
		wound = {
			Root = { 0, 45, 0, V(0, -0.3, 0) },
			Waist = { 5, 30, 0 },
			Neck = { 0, -60, 0 },
			RightShoulder = { 110, 0, -70 },
			RightElbow = { 70, 0, 0 },
			RightWrist = { 20, 0, 0 },
			LeftShoulder = { 20, 0, -45 },
			LeftElbow = { 40, 0, 0 },
			LeftHip = { 35, 0, 0 },
			LeftKnee = { -55, 0, 0 },
			LeftAnkle = { 20, 0, 0 },
			RightHip = { 25, 0, 0 },
			RightKnee = { -25, 0, 0 },
			RightAnkle = { 0, 0, 0 },
		},
		-- Unwind: arm snaps out to the right, rod level over the water.
		flick = {
			Root = { 0, -30, 0, V(0, -0.3, -0.2) },
			Waist = { -5, -25, 0 },
			Neck = { 0, 45, 0 },
			RightShoulder = { 80, 0, 55 },
			RightElbow = { 5, 0, 0 },
			RightWrist = { -35, 0, 0 },
			LeftShoulder = { 30, 0, -70 },
			LeftElbow = { 10, 0, 0 },
			RightHip = { 40, 0, 0 },
			RightKnee = { -50, 0, 0 },
			RightAnkle = { 10, 0, 0 },
			LeftHip = { 0, 0, 0 },
			LeftKnee = { -30, 0, 0 },
			LeftAnkle = { 30, 0, 0 },
		},
		follow = easyLegs({
			Root = { 0, -15, 0, V(0, -0.1, -0.1) },
			Waist = { 0, -10, 0 },
			Neck = { 5, 20, 0 },
			RightShoulder = { 70, 0, 35 },
			RightElbow = { 10, 0, 0 },
			RightWrist = { -10, 0, 0 },
			LeftShoulder = { 20, 0, -40 },
			LeftElbow = { 20, 0, 0 },
		}),
	},
	timeline = {
		{ t = 0.25, pose = "ready" },
		{ t = 0.90, pose = "wound" },
		{ t = 1.10, pose = "wound", stop = true },
		{ t = 1.38, pose = "flick" },
		{ t = 2.05, pose = "follow" },
		{ t = 2.80, pose = "fishing", stop = true },
	},
	phases = {
		{ t = 0.00, name = "ready" },
		{ t = 0.25, name = "windup" },
		{ t = 0.90, name = "hold" },
		{ t = 1.10, name = "whip" },
	},
	release = 1.28,
	castSound = 1.15,
}

------------------------------------------------------------------------
-- 4. Javelin: three run-up steps on the spot with the rod held overhead like a spear, plant,
-- and throw.
------------------------------------------------------------------------
do
	local function stride(leftForward: boolean, bob: number)
		local fwd, bk = { 55, 0, 0 }, { -20, 0, 0 }
		return {
			Root = { 0, -10, 0, V(0, bob, 0) },
			Waist = { -8, -10, 0 },
			Neck = { 8, 20, 0 },
			RightShoulder = { 160, 0, 15 },
			RightElbow = { 35, 0, 0 },
			RightWrist = { -65, 0, 0 },
			LeftShoulder = if leftForward then { -30, 0, -10 } else { 60, 0, -10 },
			LeftElbow = { 60, 0, 0 },
			LeftHip = if leftForward then fwd else bk,
			LeftKnee = if leftForward then { -55, 0, 0 } else { -50, 0, 0 },
			LeftAnkle = { 10, 0, 0 },
			RightHip = if leftForward then bk else fwd,
			RightKnee = if leftForward then { -50, 0, 0 } else { -55, 0, 0 },
			RightAnkle = { 10, 0, 0 },
		}
	end
	Shared.Javelin = {
		name = "Javelin",
		poses = {
			step1 = stride(true, 0.15),
			step2 = stride(false, 0.15),
			step3 = stride(true, 0.2),
			-- Plant: front leg braced, leaning back, free arm aimed at the water.
			plant = {
				Root = { 0, -30, 0, V(0, -0.2, 0.2) },
				Waist = { 15, -15, 0 },
				Neck = { -10, 40, 0 },
				RightShoulder = { 165, 0, 20 },
				RightElbow = { 15, 0, 0 },
				RightWrist = { -75, 0, 0 },
				LeftShoulder = { 90, 30, 0 },
				LeftElbow = { 5, 0, 0 },
				LeftHip = { 40, 0, 0 },
				LeftKnee = { -10, 0, 0 },
				LeftAnkle = { -30, 0, 0 },
				RightHip = { 30, 0, 0 },
				RightKnee = { -55, 0, 0 },
				RightAnkle = { 25, 0, 0 },
			},
			throw = {
				Root = { 0, 15, 0, V(0, -0.3, -0.4) },
				Waist = { -25, 15, 0 },
				Neck = { 15, -25, 0 },
				RightShoulder = { 90, -10, 0 },
				RightElbow = { 5, 0, 0 },
				RightWrist = { -20, 0, 0 },
				LeftShoulder = { -30, 0, -20 },
				LeftElbow = { 30, 0, 0 },
				LeftHip = { 45, 0, 0 },
				LeftKnee = { -45, 0, 0 },
				LeftAnkle = { 0, 0, 0 },
				RightHip = { -20, 0, 0 },
				RightKnee = { -50, 0, 0 },
				RightAnkle = { 40, 0, 0 },
			},
			follow = {
				Root = { 0, 5, 0, V(0, -0.2, -0.3) },
				Waist = { -10, 5, 0 },
				Neck = { 8, -10, 0 },
				RightShoulder = { 70, 0, 5 },
				RightElbow = { 15, 0, 0 },
				RightWrist = { 0, 0, 0 },
				LeftShoulder = { 20, 0, -20 },
				LeftElbow = { 30, 0, 0 },
				LeftHip = { 30, 0, 0 },
				LeftKnee = { -35, 0, 0 },
				LeftAnkle = { 5, 0, 0 },
				RightHip = { 15, 0, 0 },
				RightKnee = { -35, 0, 0 },
				RightAnkle = { 20, 0, 0 },
			},
		},
		timeline = {
			{ t = 0.30, pose = "step1" },
			{ t = 0.55, pose = "step2" },
			{ t = 0.80, pose = "step3" },
			{ t = 1.10, pose = "plant", stop = true },
			{ t = 1.40, pose = "throw" },
			{ t = 2.10, pose = "follow" },
			{ t = 2.85, pose = "fishing", stop = true },
		},
		phases = {
			{ t = 0.00, name = "ready" },
			{ t = 0.30, name = "windup" },
			{ t = 0.95, name = "hold" },
			{ t = 1.10, name = "whip" },
		},
		release = 1.3,
		castSound = 1.18,
	}
end

------------------------------------------------------------------------
-- 5. Hammer Spin: both hands low on the rod, one big low turn with the rod swinging round
-- like a hammer throw, then flung up and out.
------------------------------------------------------------------------
Shared.HammerSpin = {
	name = "Hammer Spin",
	poses = {
		ready = {
			Root = { 0, 0, 0, V(0, -0.25, 0) },
			Waist = { -10, 0, 0 },
			Neck = { 5, 0, 0 },
			RightShoulder = { 65, 0, 5 },
			RightElbow = { 10, 0, 0 },
			RightWrist = { -25, 0, 0 },
			LeftShoulder = { 65, 0, 35 },
			LeftElbow = { 10, 0, 0 },
			RightHip = { 30, 0, -8 },
			RightKnee = { -45, 0, 0 },
			RightAnkle = { 15, 0, 0 },
			LeftHip = { 30, 0, 8 },
			LeftKnee = { -45, 0, 0 },
			LeftAnkle = { 15, 0, 0 },
		},
		swing = {
			Root = { 0, 0, 0, V(0, -0.3, 0) },
			Waist = { 8, 0, 0 },
			Neck = { -5, 0, 0 },
			RightShoulder = { 70, 0, 10 },
			RightElbow = { 5, 0, 0 },
			RightWrist = { -25, 0, 0 },
			LeftShoulder = { 70, 0, 40 },
			LeftElbow = { 5, 0, 0 },
			RightHip = { 35, 0, -8 },
			RightKnee = { -50, 0, 0 },
			RightAnkle = { 15, 0, 0 },
			LeftHip = { 35, 0, 8 },
			LeftKnee = { -50, 0, 0 },
			LeftAnkle = { 15, 0, 0 },
		},
		-- Let go: arms heave up and out, leaning back.
		heave = {
			Root = { 0, 10, 0, V(0, -0.15, 0) },
			Waist = { 15, 10, 0 },
			Neck = { -10, -10, 0 },
			RightShoulder = { 125, 0, 10 },
			RightElbow = { 5, 0, 0 },
			RightWrist = { -20, 0, 0 },
			LeftShoulder = { 120, 0, 30 },
			LeftElbow = { 5, 0, 0 },
			RightHip = { 10, 0, 0 },
			RightKnee = { -20, 0, 0 },
			RightAnkle = { 10, 0, 0 },
			LeftHip = { 20, 0, 0 },
			LeftKnee = { -25, 0, 0 },
			LeftAnkle = { 5, 0, 0 },
		},
		follow = easyLegs({
			Root = { 0, 5, 0, V(0, -0.1, 0) },
			Waist = { 0, 5, 0 },
			Neck = { 5, -5, 0 },
			RightShoulder = { 75, 0, 10 },
			RightElbow = { 15, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 30, 0, 10 },
			LeftElbow = { 30, 0, 0 },
		}),
	},
	timeline = {
		{ t = 0.30, pose = "ready" },
		{ t = 0.75, pose = "swing" },
		{ t = 1.12, pose = "swing" },
		{ t = 1.40, pose = "heave" },
		{ t = 2.05, pose = "follow" },
		{ t = 2.85, pose = "fishing", stop = true },
	},
	phases = {
		{ t = 0.00, name = "ready" },
		{ t = 0.30, name = "windup" },
		{ t = 1.00, name = "hold" },
		{ t = 1.12, name = "whip" },
	},
	drawTime = 0.28,
	release = 1.3,
	castSound = 1.18,
	spins = {
		{ joint = "Root", channel = "y", from = 0.3, to = 1.25, degrees = -360 },
	},
}

------------------------------------------------------------------------
-- 6. Lumberjack Chop: crouch, jump with the rod raised overhead in both hands, chop it down
-- on landing.
------------------------------------------------------------------------
Shared.Lumberjack = {
	name = "Lumberjack Chop",
	poses = {
		crouch = {
			Root = { 0, 0, 0, V(0, -0.45, 0) },
			Waist = { -15, 0, 0 },
			Neck = { 12, 0, 0 },
			RightShoulder = { 60, 0, 0 },
			RightElbow = { 40, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 60, 0, 30 },
			LeftElbow = { 40, 0, 0 },
			RightHip = { 50, 0, 0 },
			RightKnee = { -85, 0, 0 },
			RightAnkle = { 35, 0, 0 },
			LeftHip = { 50, 0, 0 },
			LeftKnee = { -85, 0, 0 },
			LeftAnkle = { 35, 0, 0 },
		},
		-- Up: arms high, rod back over the head, legs tucked.
		air = {
			Root = { 0, 0, 0, V(0, 1.3, 0.1) },
			Waist = { 18, 0, 0 },
			Neck = { -10, 0, 0 },
			RightShoulder = { 175, 0, 5 },
			RightElbow = { 15, 0, 0 },
			RightWrist = { -20, 0, 0 },
			LeftShoulder = { 170, 0, 25 },
			LeftElbow = { 20, 0, 0 },
			RightHip = { 45, 0, 0 },
			RightKnee = { -80, 0, 0 },
			RightAnkle = { 20, 0, 0 },
			LeftHip = { 35, 0, 0 },
			LeftKnee = { -70, 0, 0 },
			LeftAnkle = { 20, 0, 0 },
		},
		-- Chop: land low, rod brought down hard in front.
		chop = {
			Root = { 0, 0, 0, V(0, -0.38, -0.2) },
			Waist = { -30, 0, 0 },
			Neck = { 20, 0, 0 },
			RightShoulder = { 85, 0, 0 },
			RightElbow = { 5, 0, 0 },
			RightWrist = { 5, 0, 0 },
			LeftShoulder = { 80, 0, 30 },
			LeftElbow = { 10, 0, 0 },
			RightHip = { 50, 0, 0 },
			RightKnee = { -80, 0, 0 },
			RightAnkle = { 30, 0, 0 },
			LeftHip = { 50, 0, 0 },
			LeftKnee = { -80, 0, 0 },
			LeftAnkle = { 30, 0, 0 },
		},
		follow = easyLegs({
			Root = { 0, 0, 0, V(0, -0.15, -0.1) },
			Waist = { -8, 0, 0 },
			Neck = { 8, 0, 0 },
			RightShoulder = { 75, 0, 5 },
			RightElbow = { 15, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 70, 0, 30 },
			LeftElbow = { 25, 0, 0 },
		}, 1.3),
	},
	timeline = {
		{ t = 0.35, pose = "crouch" },
		{ t = 0.80, pose = "air" },
		{ t = 0.98, pose = "air", stop = true },
		{ t = 1.30, pose = "chop" },
		{ t = 1.95, pose = "follow" },
		{ t = 2.80, pose = "fishing", stop = true },
	},
	phases = {
		{ t = 0.00, name = "ready" },
		{ t = 0.35, name = "windup" },
		{ t = 0.85, name = "hold" },
		{ t = 0.98, name = "whip" },
	},
	drawTime = 0.32,
	release = 1.2,
	castSound = 1.08,
}

------------------------------------------------------------------------
-- 7. Pitcher: baseball wind-up, high knee kick, stride and pitch.
------------------------------------------------------------------------
Shared.Pitcher = {
	name = "Pitcher",
	poses = {
		set = easyLegs({
			Root = { 0, -20, 0, V(0, -0.1, 0) },
			Waist = { 0, -10, 0 },
			Neck = { 0, 30, 0 },
			RightShoulder = { 55, 0, -15 },
			RightElbow = { 85, 0, 0 },
			RightWrist = { 15, 0, 0 },
			LeftShoulder = { 55, 0, 25 },
			LeftElbow = { 85, 0, 0 },
		}),
		-- Knee kick: side-on, front knee up high, hands together.
		kick = {
			Root = { 0, -65, 0, V(0, 0, 0) },
			Waist = { 5, -15, 0 },
			Neck = { 0, 75, 0 },
			RightShoulder = { 80, 0, -10 },
			RightElbow = { 80, 0, 0 },
			RightWrist = { 20, 0, 0 },
			LeftShoulder = { 80, 0, 25 },
			LeftElbow = { 80, 0, 0 },
			LeftHip = { 95, 0, 0 },
			LeftKnee = { -95, 0, 0 },
			LeftAnkle = { 10, 0, 0 },
			RightHip = { 5, 0, 0 },
			RightKnee = { -12, 0, 0 },
			RightAnkle = { 7, 0, 0 },
		},
		-- Stride and cock: rod hand back behind the head, glove arm pointing at the water.
		cock = {
			Root = { 0, -45, 0, V(0, -0.35, 0) },
			Waist = { 10, -20, 0 },
			Neck = { -5, 65, 0 },
			RightShoulder = { 165, 0, 35 },
			RightElbow = { 60, 0, 0 },
			RightWrist = { -10, 0, 0 },
			LeftShoulder = { 90, 60, 0 },
			LeftElbow = { 10, 0, 0 },
			LeftHip = { 55, 0, 0 },
			LeftKnee = { -30, 0, 0 },
			LeftAnkle = { -15, 0, 0 },
			RightHip = { 15, 0, 0 },
			RightKnee = { -60, 0, 0 },
			RightAnkle = { 40, 0, 0 },
		},
		pitch = {
			Root = { 0, 25, 0, V(0, -0.4, -0.3) },
			Waist = { -30, 25, 0 },
			Neck = { 18, -40, 0 },
			RightShoulder = { 85, -15, 0 },
			RightElbow = { 5, 0, 0 },
			RightWrist = { -5, 0, 0 },
			LeftShoulder = { -15, 0, -30 },
			LeftElbow = { 60, 0, 0 },
			LeftHip = { 60, 0, 0 },
			LeftKnee = { -55, 0, 0 },
			LeftAnkle = { -5, 0, 0 },
			RightHip = { -20, 0, 0 },
			RightKnee = { -65, 0, 0 },
			RightAnkle = { 50, 0, 0 },
		},
		follow = {
			Root = { 0, 15, 0, V(0, -0.25, -0.25) },
			Waist = { -20, 15, 0 },
			Neck = { 15, -20, 0 },
			RightShoulder = { 75, -5, 5 },
			RightElbow = { 15, 0, 0 },
			RightWrist = { 10, 0, 0 },
			LeftShoulder = { 0, 0, -25 },
			LeftElbow = { 70, 0, 0 },
			LeftHip = { 45, 0, 0 },
			LeftKnee = { -45, 0, 0 },
			LeftAnkle = { 0, 0, 0 },
			RightHip = { 0, 0, 0 },
			RightKnee = { -40, 0, 0 },
			RightAnkle = { 40, 0, 0 },
		},
	},
	timeline = {
		{ t = 0.25, pose = "set" },
		{ t = 0.75, pose = "kick" },
		{ t = 0.90, pose = "kick", stop = true },
		{ t = 1.15, pose = "cock" },
		{ t = 1.42, pose = "pitch" },
		{ t = 2.10, pose = "follow" },
		{ t = 2.90, pose = "fishing", stop = true },
	},
	phases = {
		{ t = 0.00, name = "ready" },
		{ t = 0.25, name = "windup" },
		{ t = 0.90, name = "hold" },
		{ t = 1.15, name = "whip" },
	},
	release = 1.33,
	castSound = 1.22,
}

------------------------------------------------------------------------
-- 8. Lasso: rod held up and laid flat overhead, whirled round twice like a lasso, then flung.
------------------------------------------------------------------------
Shared.Lasso = {
	name = "Lasso",
	poses = {
		ready = easyLegs({
			Root = { 0, 0, 0, V(0, -0.15, 0) },
			Waist = { 0, 0, 0 },
			Neck = { 10, 0, 0 },
			RightShoulder = { 120, 0, 15 },
			RightElbow = { 20, 0, 0 },
			RightWrist = { 20, 0, 0 },
			LeftShoulder = { 10, 0, -35 },
			LeftElbow = { 90, 0, 0 },
		}, 1.3),
		-- Arm straight up, rod laid back flat over the head (the shoulder spin whirls it round).
		whirl = easyLegs({
			Root = { 0, 0, 0, V(0, -0.2, 0) },
			Waist = { 3, 0, 0 },
			Neck = { -10, 0, 0 },
			RightShoulder = { 165, 0, 10 },
			RightElbow = { 5, 0, 0 },
			RightWrist = { 25, 0, 0 },
			LeftShoulder = { 10, 0, -35 },
			LeftElbow = { 90, 0, 0 },
		}, 1.6),
		fling = {
			Root = { 0, 10, 0, V(0, -0.3, -0.25) },
			Waist = { -20, 10, 0 },
			Neck = { 15, -10, 0 },
			RightShoulder = { 100, 0, 5 },
			RightElbow = { 5, 0, 0 },
			RightWrist = { -15, 0, 0 },
			LeftShoulder = { -15, 0, -30 },
			LeftElbow = { 40, 0, 0 },
			LeftHip = { 40, 0, 0 },
			LeftKnee = { -45, 0, 0 },
			LeftAnkle = { 5, 0, 0 },
			RightHip = { -10, 0, 0 },
			RightKnee = { -35, 0, 0 },
			RightAnkle = { 40, 0, 0 },
		},
		follow = easyLegs({
			Root = { 0, 5, 0, V(0, -0.1, -0.1) },
			Waist = { -5, 5, 0 },
			Neck = { 5, -5, 0 },
			RightShoulder = { 75, 0, 10 },
			RightElbow = { 15, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 10, 0, -35 },
			LeftElbow = { 90, 0, 0 },
		}),
	},
	timeline = {
		{ t = 0.30, pose = "ready" },
		{ t = 0.55, pose = "whirl" },
		{ t = 1.15, pose = "whirl" },
		{ t = 1.42, pose = "fling" },
		{ t = 2.05, pose = "follow" },
		{ t = 2.85, pose = "fishing", stop = true },
	},
	phases = {
		{ t = 0.00, name = "ready" },
		{ t = 0.30, name = "windup" },
		{ t = 1.05, name = "hold" },
		{ t = 1.15, name = "whip" },
	},
	release = 1.32,
	castSound = 1.2,
	spins = {
		{ joint = "RightShoulder", channel = "y", from = 0.45, to = 1.2, degrees = 720 },
	},
}

------------------------------------------------------------------------
-- 9. Golf Swing: address, big backswing over the right shoulder, swing through, finish over
-- the left shoulder.
------------------------------------------------------------------------
Shared.Golf = {
	name = "Golf Swing",
	poses = {
		address = {
			Root = { 0, 0, 0, V(0, -0.25, 0) },
			Waist = { -25, 0, 0 },
			Neck = { 20, 0, 0 },
			RightShoulder = { 35, 0, -10 },
			RightElbow = { 10, 0, 0 },
			RightWrist = { 25, 0, 0 },
			LeftShoulder = { 35, 0, 30 },
			LeftElbow = { 10, 0, 0 },
			RightHip = { 30, 0, -8 },
			RightKnee = { -40, 0, 0 },
			RightAnkle = { 10, 0, 0 },
			LeftHip = { 30, 0, 8 },
			LeftKnee = { -40, 0, 0 },
			LeftAnkle = { 10, 0, 0 },
		},
		backswing = {
			Root = { 0, -35, 0, V(0, -0.25, 0) },
			Waist = { -15, -35, 0 },
			Neck = { 15, 60, 0 },
			RightShoulder = { 150, 0, 30 },
			RightElbow = { 40, 0, 0 },
			RightWrist = { 40, 0, 0 },
			LeftShoulder = { 140, 0, 50 },
			LeftElbow = { 10, 0, 0 },
			RightHip = { 30, 0, -8 },
			RightKnee = { -40, 0, 0 },
			RightAnkle = { 10, 0, 0 },
			LeftHip = { 35, 0, 15 },
			LeftKnee = { -50, 0, 0 },
			LeftAnkle = { 15, 0, 0 },
		},
		impact = {
			Root = { 0, 5, 0, V(0, -0.3, 0) },
			Waist = { -25, 5, 0 },
			Neck = { 20, -5, 0 },
			RightShoulder = { 45, 0, -10 },
			RightElbow = { 5, 0, 0 },
			RightWrist = { 25, 0, 0 },
			LeftShoulder = { 45, 0, 30 },
			LeftElbow = { 5, 0, 0 },
			RightHip = { 30, 0, -8 },
			RightKnee = { -45, 0, 0 },
			RightAnkle = { 15, 0, 0 },
			LeftHip = { 30, 0, 8 },
			LeftKnee = { -40, 0, 0 },
			LeftAnkle = { 10, 0, 0 },
		},
		finish = {
			Root = { 0, 45, 0, V(0, -0.1, 0) },
			Waist = { 0, 35, 0 },
			Neck = { 0, -60, 0 },
			RightShoulder = { 150, 0, -45 },
			RightElbow = { 20, 0, 0 },
			RightWrist = { 30, 0, 0 },
			LeftShoulder = { 140, 0, -10 },
			LeftElbow = { 40, 0, 0 },
			LeftHip = { 15, 0, 0 },
			LeftKnee = { -20, 0, 0 },
			LeftAnkle = { 5, 0, 0 },
			RightHip = { -5, 0, 0 },
			RightKnee = { -45, 0, 0 },
			RightAnkle = { 45, 0, 0 },
		},
	},
	timeline = {
		{ t = 0.30, pose = "address" },
		{ t = 0.95, pose = "backswing" },
		{ t = 1.12, pose = "backswing", stop = true },
		{ t = 1.36, pose = "impact" },
		{ t = 1.75, pose = "finish" },
		{ t = 2.20, pose = "finish", stop = true },
		{ t = 2.95, pose = "fishing", stop = true },
	},
	phases = {
		{ t = 0.00, name = "ready" },
		{ t = 0.30, name = "windup" },
		{ t = 0.95, name = "hold" },
		{ t = 1.12, name = "whip" },
	},
	release = 1.4,
	castSound = 1.25,
}

------------------------------------------------------------------------
-- 10. Lazy Flick: can't be bothered. Free hand on the hip, a yawn, a lazy lift and a flick of
-- the wrist.
------------------------------------------------------------------------
Shared.LazyFlick = {
	name = "Lazy Flick",
	poses = {
		slouch = {
			Root = { 0, -5, 0, V(0, 0, 0) },
			Waist = { -5, -5, 6 },
			Neck = { 0, 10, 8 },
			RightShoulder = { 45, 0, 10 },
			RightElbow = { 25, 0, 0 },
			RightWrist = { 0, 0, 0 },
			LeftShoulder = { 5, 0, -35 },
			LeftElbow = { 95, 0, 0 },
		},
		-- Yawn: head back, rod lifted lazily.
		yawn = {
			Root = { 0, -5, 0, V(0, 0, 0) },
			Waist = { 6, -5, 6 },
			Neck = { 25, 10, 12 },
			RightShoulder = { 80, 0, 10 },
			RightElbow = { 30, 0, 0 },
			RightWrist = { 30, 0, 0 },
			LeftShoulder = { 5, 0, -35 },
			LeftElbow = { 95, 0, 0 },
		},
		-- Flick: just the wrist.
		flick = {
			Root = { 0, -5, 0, V(0, 0, 0) },
			Waist = { -3, -5, 4 },
			Neck = { 5, 10, 6 },
			RightShoulder = { 75, 0, 10 },
			RightElbow = { 25, 0, 0 },
			RightWrist = { -40, 0, 0 },
			LeftShoulder = { 5, 0, -35 },
			LeftElbow = { 95, 0, 0 },
		},
		-- Shrug and watch it go.
		follow = {
			Root = { 0, -5, 0, V(0, 0, 0) },
			Waist = { -5, -5, 6 },
			Neck = { -5, 10, -8 },
			RightShoulder = { 55, 0, 10 },
			RightElbow = { 20, 0, 0 },
			RightWrist = { -5, 0, 0 },
			LeftShoulder = { 5, 0, -35 },
			LeftElbow = { 95, 0, 0 },
		},
	},
	timeline = {
		{ t = 0.40, pose = "slouch" },
		{ t = 1.00, pose = "yawn" },
		{ t = 1.18, pose = "yawn", stop = true },
		{ t = 1.34, pose = "flick" },
		{ t = 2.00, pose = "follow" },
		{ t = 2.90, pose = "fishing", stop = true },
	},
	phases = {
		{ t = 0.00, name = "ready" },
		{ t = 0.40, name = "windup" },
		{ t = 1.00, name = "hold" },
		{ t = 1.18, name = "whip" },
	},
	release = 1.28,
	castSound = 1.2,
}

-- Picker order.
Shared.Order = {
	"FlyFisher",
	"UnderhandLob",
	"Backhand",
	"Javelin",
	"HammerSpin",
	"Lumberjack",
	"Pitcher",
	"Lasso",
	"Golf",
	"LazyFlick",
}

return Shared
