--[[
	FishingCamera (client only)
	Cinematic camera for the local player's cast. One continuous move, no hard cuts:
	it glides from behind the player round to a side-on view (where the whole body and
	the rod's swing are in frame), then follows the bobber out over the water and settles
	on it. For the catch it then plays two more shots (FishingClient cuts between them):
	a creature's-eye view swimming up to the bobber, and a side-on bank shot of the
	creature being hauled out on the rod.

	Positions are in the caster's frame: a CFrame at the player, facing the water, where
	X = player's right, Y = up, Z = behind the player.

	local cam = FishingCamera.New(frame, character)
	cam:Start()
	cam:PlayPath(clickTime)   -- follows CAST_PATH, timed from the click
	cam:Chase(function() return bobberPosition end)
	cam:Hold(landingPosition)
	cam:Pov(route, getBobber, duration, beatPeriod)
	cam:CatchShot(getCatchPoints)
	cam:Punch(shake, fovKick, duration) -- a hit: shake + zoom that decays, on top of any shot
	cam:Stop(returnCFrame)
]]

local Local = {}
local Shared = {}

local RunService = game:GetService("RunService")

local BIND_NAME = "FishingCinematic"
local V = Vector3.new

-- Camera path, in seconds from the click (the cast animation runs on the same clock).
-- Distances leave room for the letterbox bars (they cover about a quarter of the screen
-- height) so the feet and the raised rod both stay in shot.
local CAST_PATH = {
	{ t = 0.12, pos = V(5.5, 3.0, 14.0), look = V(-0.5, 1.2, -4), fov = 60 }, -- behind, whole body + river
	{ t = 0.70, pos = V(12.0, 3.6, 12.0), look = V(0, 3.4, -1.5), fov = 62 }, -- swinging round as the rod comes up
	{ t = 1.25, pos = V(16.5, 3.4, 3.5), look = V(0, 3.4, 0), fov = 62 }, -- side-on as the player coils
	{ t = 1.65, pos = V(16.5, 3.0, 0.5), look = V(-1.5, 3.0, -4), fov = 62 }, -- the whip, rod swinging in profile
}

-- Following the bobber in flight, and settling on it after it lands.
-- maxLag: on fast casts the follow tightens so the camera trails at most this many studs
-- further back than `behind`.
local CHASE = { behind = 10, right = 3, above = 4, ahead = 3, fov = 60, rate = 5, lookRate = 14, maxLag = 5 }
local HOLD = { behind = 10, right = 3.5, above = 5, fov = 56, rate = 2.2 }

-- Creature's-eye view: fov widens as it darts in; the view sways with each tail beat
-- (sideways studs, yaw and roll degrees), steadying as it lines up the strike.
local POV = { fovFrom = 66, fovTo = 84, sway = 0.3, yaw = 5, roll = 4 }

-- Catch shot: side-on, far enough out to keep the whole player, the rod tip and the
-- creature in frame. Starts a little low (looking up as it breaks the surface) and rises
-- to a little high; `rise` is how long that takes.
-- Camera angles tried for the catch shot, in order: { radians round from side-on toward behind
-- the player, extra height as a fraction of the distance }.
local CATCH_SWINGS = { { 0, 0 }, { 0.5, 0.1 }, { 0.9, 0.2 }, { 1.25, 0.3 } }

local CATCH_SHOT = {
	fov = 58,
	minDistance = 11,
	maxDistance = 34, -- further than this (a huge catch) and it widens the lens instead
	maxFov = 80,
	margin = 1.3, -- studs of room around everything in frame
	playerLow = -3.3, -- feet, relative to the root
	playerHigh = 2.6, -- top of the head
	yankHigh = 9.2, -- the rod tip heaves up to about here, so leave room from the start
	relax = 3, -- studs per second the frame shrinks back (it grows at once)
	lowY = -1.5,
	highY = 1.8,
	rise = 1.4,
	rate = 5,
}

Shared.__index = Shared

-- Catmull-Rom tangents (zero at the ends) for smooth Hermite motion through the path.
function Local.PathTangents(path)
	for i, key in path do
		if i == 1 or i == #path then
			key.mPos, key.mLook, key.mFov = Vector3.zero, Vector3.zero, 0
		else
			local prev, nxt = path[i - 1], path[i + 1]
			local span = nxt.t - prev.t
			key.mPos = (nxt.pos - prev.pos) / span
			key.mLook = (nxt.look - prev.look) / span
			key.mFov = (nxt.fov - prev.fov) / span
		end
	end
end
Local.PathTangents(CAST_PATH)

function Local.Bezier(p0: Vector3, p1: Vector3, p2: Vector3, s: number): Vector3
	local u = 1 - s
	return p0 * (u * u) + p1 * (2 * u * s) + p2 * (s * s)
end

function Local.Smoothstep(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

function Local.SamplePath(path, t: number)
	if t <= path[1].t then
		return path[1].pos, path[1].look, path[1].fov
	end
	local last = path[#path]
	if t >= last.t then
		return last.pos, last.look, last.fov
	end
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		if t < b.t then
			local h = b.t - a.t
			local s = (t - a.t) / h
			local s2, s3 = s * s, s * s * s
			local h00, h10 = 2 * s3 - 3 * s2 + 1, (s3 - 2 * s2 + s) * h
			local h01, h11 = -2 * s3 + 3 * s2, (s3 - s2) * h
			return a.pos * h00 + a.mPos * h10 + b.pos * h01 + b.mPos * h11,
				a.look * h00 + a.mLook * h10 + b.look * h01 + b.mLook * h11,
				a.fov * h00 + a.mFov * h10 + b.fov * h01 + b.mFov * h11
		end
	end
	return last.pos, last.look, last.fov
end

function Shared.New(frame: CFrame, character: Model?)
	local self = setmetatable({}, Shared)
	self.camera = workspace.CurrentCamera
	self.frame = frame
	self.savedFov = self.camera.FieldOfView
	self.current = self.camera.CFrame
	self.mode = nil
	self.rayParams = RaycastParams.new()
	self.rayParams.FilterType = Enum.RaycastFilterType.Exclude
	self.rayParams.FilterDescendantsInstances = if character then { character } else {}
	return self
end

function Shared:Start()
	self.camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
		self:_Update(dt)
	end)
end

-- Follow CAST_PATH, timed from `startClock` (an os.clock() value, normally the click).
function Shared:PlayPath(startClock: number)
	self.mode = "path"
	self.pathStart = startClock
	self:_Update(0)
end

-- Smoothly follow a moving point (the bobber in flight) from behind.
function Shared:Chase(getPosition: () -> Vector3)
	self.mode = "chase"
	self.follow = getPosition
end

-- Smoothly settle on a point (where the bobber landed).
function Shared:Hold(position: Vector3)
	self.mode = "hold"
	self.holdAt = position
end

-- Creature's-eye view: swims along `route` ({ from, control, to }) over `duration`
-- seconds, eyes on getLook(), swaying with a tail beat of `beatPeriod` seconds.
function Shared:Pov(route, getLook: () -> Vector3, duration: number, beatPeriod: number)
	self.mode = "pov"
	self.povRoute = route
	self.povLook = getLook
	self.povDuration = duration
	self.povBeat = math.max(beatPeriod, 0.2)
	self.povStart = os.clock()
	self.povPhase = 0
	self:_Update(0)
end

-- A hit on top of whatever shot is playing: shakes by up to `shake` studs and pushes the
-- fov by `fovKick` degrees (negative zooms in), both easing out over `duration` seconds.
function Shared:Punch(shake: number, fovKick: number, duration: number)
	self.punchStart = os.clock()
	self.punchShake = shake
	self.punchFov = fovKick
	self.punchTime = math.max(duration, 0.05)
	self.punchSeed = math.random() * 100
end

-- Side-on bank shot of the catch, framing the player and getPoints() (the creature's
-- mouth and tail, and the rod tip).
function Shared:CatchShot(getPoints: () -> { Vector3 }?)
	self.mode = "catch"
	self.catchSwing = nil
	self.catchFov = nil
	self.catchPoints = getPoints
	self.catchStart = os.clock()
	self.catchSide = self:_OpenSide()
	self.catchSnap = true
	self.catchBox = nil
	self:_Update(0)
end

-- The player's right (1) unless their left (-1) has clearly more open space for the camera.
function Shared:_OpenSide(): number
	local frame = self.frame
	local from = frame:PointToWorldSpace(Vector3.new(0, 1.5, -5))
	local function room(side: number): number
		local to = frame:PointToWorldSpace(Vector3.new(side * 16, 1.5, -5))
		local hit = workspace:Raycast(from, to - from, self.rayParams)
		return if hit then (hit.Position - from).Magnitude else 16
	end
	return if room(-1) > room(1) + 3 then -1 else 1
end

-- Keeps scenery from blocking the view: pull the camera in front of anything in the way.
function Shared:_Unblock(position: Vector3, look: Vector3): Vector3
	local offset = position - look
	local result = workspace:Raycast(look, offset, self.rayParams)
	if result then
		return result.Position - offset.Unit * 0.5
	end
	return position
end

function Shared:_Update(dt: number)
	local camera = self.camera
	local frame = self.frame
	local cf, fov

	if self.mode == "path" then
		local pos, look, pathFov = Local.SamplePath(CAST_PATH, os.clock() - self.pathStart)
		local lookWorld = frame:PointToWorldSpace(look)
		cf = CFrame.lookAt(self:_Unblock(frame:PointToWorldSpace(pos), lookWorld), lookWorld)
		fov = pathFov
	elseif self.mode == "chase" or self.mode == "hold" then
		local forward, right = frame.LookVector, frame.RightVector
		local pos, look, targetFov, rate
		if self.mode == "chase" then
			local p = self.follow()
			pos = p - forward * CHASE.behind + right * CHASE.right + Vector3.yAxis * CHASE.above
			look = p + forward * CHASE.ahead
			-- Follow tighter the faster the bobber goes (horizontal speed, smoothed).
			if self.lastFollow and dt > 0 then
				local moved = Vector3.new(p.X - self.lastFollow.X, 0, p.Z - self.lastFollow.Z).Magnitude
				self.followSpeed = (self.followSpeed or 0) * 0.8 + (moved / dt) * 0.2
			end
			self.lastFollow = p
			targetFov = CHASE.fov
			rate = math.max(CHASE.rate, (self.followSpeed or 0) / CHASE.maxLag)
		else
			local p = self.holdAt
			pos = p - forward * HOLD.behind + right * HOLD.right + Vector3.yAxis * HOLD.above
			look = p
			targetFov, rate = HOLD.fov, HOLD.rate
		end
		local k = 1 - math.exp(-dt * rate)
		if self.mode == "chase" then
			-- Aim snaps onto the bobber quickly so it never trails out of shot, while the
			-- position still glides along behind it.
			local newPos = self.current.Position:Lerp(self:_Unblock(pos, look), k)
			local aimK = 1 - math.exp(-dt * CHASE.lookRate)
			local aim = self.current.LookVector:Lerp((look - newPos).Unit, aimK)
			cf = CFrame.lookAt(newPos, newPos + aim)
		else
			cf = self.current:Lerp(CFrame.lookAt(self:_Unblock(pos, look), look), k)
		end
		fov = camera.FieldOfView + (targetFov - camera.FieldOfView) * k
	elseif self.mode == "pov" then
		local route = self.povRoute
		local u = math.clamp((os.clock() - self.povStart) / self.povDuration, 0, 1)
		-- Cruise in, then dart at the bait.
		local s = 0.55 * u + 0.45 * u * u * u
		local pos = Local.Bezier(route.from, route.control, route.to, s)
		self.povPhase += dt * (math.pi * 2 / self.povBeat) * (1 + 0.8 * u)
		local wag = math.sin(self.povPhase)
		local steady = 1 - 0.5 * u
		cf = CFrame.lookAt(pos, self.povLook())
		cf = (cf + cf.RightVector * (wag * POV.sway * steady))
			* CFrame.Angles(0, math.rad(wag * POV.yaw * steady), math.rad(math.cos(self.povPhase) * POV.roll * steady))
		fov = POV.fovFrom + (POV.fovTo - POV.fovFrom) * u * u
	elseif self.mode == "catch" then
		-- Box around the player and the catch points, in the caster's frame.
		local low, high = CATCH_SHOT.playerLow, CATCH_SHOT.playerHigh
		local near, far = 1.5, -1.5 -- behind the player / out over the water
		for _, point in self.catchPoints() or { frame:PointToWorldSpace(Vector3.new(0, -4, -12)) } do
			local p = frame:PointToObjectSpace(point)
			low, high = math.min(low, p.Y), math.max(high, p.Y)
			near, far = math.max(near, p.Z), math.min(far, p.Z)
		end
		local m = CATCH_SHOT.margin
		low, high, near, far = low - m, high + m, near + m, far - m
		-- The frame grows at once to fit anything new and shrinks back slowly, so the shot
		-- doesn't pump in and out as the creature swings.
		local box = self.catchBox
		if not box then
			box = { low = low, high = math.max(high, CATCH_SHOT.yankHigh + m), near = near, far = far }
			self.catchBox = box
		end
		local relax = dt * CATCH_SHOT.relax
		box.low, box.high = math.min(low, box.low + relax), math.max(high, box.high - relax)
		box.near, box.far = math.max(near, box.near - relax), math.min(far, box.far + relax)
		low, high, near, far = box.low, box.high, box.near, box.far
		local center = Vector3.new(0, (low + high) / 2, (near + far) / 2)
		-- Far enough out that the player and the catch fit on the full screen.
		local tanV = math.tan(math.rad(CATCH_SHOT.fov) / 2)
		local aspect = camera.ViewportSize.X / math.max(camera.ViewportSize.Y, 1)
		local tanH = math.tan(math.rad(CATCH_SHOT.fov) / 2) * aspect
		local distance = math.max(CATCH_SHOT.minDistance, (high - low) / 2 / tanV, (near - far) / 2 / tanH)
		-- A huge catch: rather than backing off across the river into the far bank or the lobby
		-- walls, stay closer and widen the lens.
		local shotFov = CATCH_SHOT.fov
		if distance > CATCH_SHOT.maxDistance then
			shotFov = math.min(math.deg(2 * math.atan(tanV * distance / CATCH_SHOT.maxDistance)), CATCH_SHOT.maxFov)
			distance *= tanV / math.tan(math.rad(shotFov) / 2)
		end
		local rise = Local.Smoothstep((os.clock() - self.catchStart) / CATCH_SHOT.rise)
		local height = CATCH_SHOT.lowY + (CATCH_SHOT.highY - CATCH_SHOT.lowY) * rise
		-- Side-on if there's room; for a big catch the bank or a wall can be in the way, so it
		-- swings round toward behind the player (and up) until the view is clear. It keeps the
		-- angle it has unless that one gets blocked, so the shot doesn't hop about.
		local lookWorld = frame:PointToWorldSpace(center)
		local function placed(index: number): (Vector3, number)
			local swing = CATCH_SWINGS[index]
			local dir = Vector3.new(self.catchSide * math.cos(swing[1]), 0, math.sin(swing[1]))
			local local_ = center + dir * distance + Vector3.new(0, height + distance * swing[2], 0)
			-- Still a long way out even with the wide lens: drift out over the river (forward), away
			-- from the lobby walls behind the player.
			local_ -= Vector3.new(0, 0, math.max(0, distance - CATCH_SHOT.maxDistance) * 0.9)
			-- Never below the player's feet: a big catch hanging low would otherwise drag the camera
			-- down to the water, skimming along the side of the bank.
			local_ = Vector3.new(local_.X, math.max(local_.Y, CATCH_SHOT.playerLow + 2), local_.Z)
			local want = frame:PointToWorldSpace(local_)
			local got = self:_Unblock(want, lookWorld)
			return got, (got - lookWorld).Magnitude / math.max((want - lookWorld).Magnitude, 1e-3)
		end
		local index = self.catchSwing or 1
		local spot, clear = placed(index)
		if clear < 0.85 then
			local best, bestClear, bestSpot = index, clear, spot
			for i = 1, #CATCH_SWINGS do
				local s2, c2 = placed(i)
				if c2 > bestClear + 0.05 or (c2 >= 0.85 and bestClear < 0.85) then
					best, bestClear, bestSpot = i, c2, s2
					if c2 >= 0.85 then
						break
					end
				end
			end
			index, spot = best, bestSpot
		end
		self.catchSwing = index
		local target = CFrame.lookAt(spot, lookWorld)
		if self.catchSnap then
			self.catchSnap = false
			cf = target
		else
			cf = self.current:Lerp(target, 1 - math.exp(-dt * CATCH_SHOT.rate))
		end
		-- (Eased from its own last value, not the camera's, which a punch zoom has just bent.)
		self.catchFov = if self.catchFov then self.catchFov + (shotFov - self.catchFov) * math.min(dt * CATCH_SHOT.rate, 1) else shotFov
		fov = self.catchFov
	end

	if not cf then
		return
	end
	self.current = cf -- unshaken, so the shots keep easing from where they really are
	if self.punchStart then
		local elapsed = os.clock() - self.punchStart
		local k = 1 - elapsed / self.punchTime
		if k <= 0 then
			self.punchStart = nil
		else
			local decay = k * k
			local n = elapsed * 28 + self.punchSeed
			local amount = self.punchShake * decay
			local offset = Vector3.new(math.noise(n, 0.3), math.noise(n, 7.1), 0) * amount * 2
			cf = cf * CFrame.new(offset) * CFrame.Angles(0, 0, math.rad(math.noise(n, 13.7) * amount * 6))
			-- The zoom snaps in and eases back out.
			fov += self.punchFov * decay
		end
	end
	camera.CFrame = cf
	camera.FieldOfView = math.clamp(fov, 20, 110)
end

-- Hands the camera back to the player, optionally placing it first (e.g. behind them).
function Shared:Stop(returnCFrame: CFrame?)
	pcall(function()
		RunService:UnbindFromRenderStep(BIND_NAME)
	end)
	self.camera.FieldOfView = self.savedFov
	if returnCFrame then
		self.camera.CFrame = returnCFrame
	end
	self.camera.CameraType = Enum.CameraType.Custom
end

return Shared
