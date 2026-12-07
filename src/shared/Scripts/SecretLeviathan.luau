--[[
	SecretLeviathan (client only)
	The voxel leviathan of the Secret Cast (Scripts/FishingSecretCast): a blue-and-gold sea dragon
	built from bevelled blocks in the game's style (Plastic + MaterialVariant "Studs" on the big
	pieces). The route drives the head; every body segment follows the trail the head left behind,
	so it snakes through the air even when the route is straight.

	How it moves:
	- Turns are smoothed (no snapping to the route) and it banks into them like a flying dragon;
	  the bank is stored on the trail, so the roll travels down the body as each part reaches the
	  turn.
	- A swimming wave runs down the body (side to side with a little lift, so it corkscrews), and
	  every segment points along the waved curve, so the body bends rather than wobbling as boxes.
	- The head turns on its neck toward whatever it is told to look at (LookAt) and sways a little;
	  Roar opens the jaws wide, rears the head and bristles the frills and spikes.
	- The dorsal spikes ripple, the fins row, the tail fluke flicks with the wave and the whiskers
	  are little chains that stream out behind when it moves fast.
	- Voxel droplets fly off any part of the body that breaks the water surface (SetWater).

	local lev = SecretLeviathan.new()
	lev:Reset(headCFrame)        -- jump there, body laid out straight behind
	lev:Pose(headCFrame)         -- move the head (only its position and LookVector are used)
	lev:LookAt(position?)        -- the head turns toward a point (nil = straight ahead)
	lev:Roar()                   -- about a second of roaring
	lev:SetWater(y?)             -- water surface height for the droplets (nil = none)
	lev:Hide()                   -- out of sight (parked far below the map)
	lev:FadeNear(camera, near?)  -- see-through near the lens, so the body never blocks the shot
	lev:Dive(direction, waterY, onSplash?) -- swims off along `direction` and down, then destroys itself
	lev:Destroy()
]]

local RunService = game:GetService("RunService")

local V = Vector3.new
local rad = math.rad
local sin, cos, exp = math.sin, math.cos, math.exp

local Shared = {}
Shared.__index = Shared

local SCALE = 1.35
local HEAD = SCALE * 1.2
local SEGMENTS = 20
local SPACING = 1.3 * SCALE
local SEG_LENGTH = SPACING * 1.5 -- neighbours overlap, so a bend never opens a gap
local NECK_PIVOT = 1.5 * HEAD -- the head turns about this point (the back of the skull)
local NECK = 2.0 * HEAD -- head origin to the first body segment
local HIDDEN = CFrame.new(0, -5000, 0)
local WHISKER_LINKS = 5
local WHISKER_LINK = 0.6 * HEAD
local MAX_DROPS = 60
local DROP_LIFE = 0.9
local GRAVITY = 70

-- Royal blue with a navy back, cream belly scutes and warm gold fins: the warm fins and pale belly
-- keep it readable against both the blue sky and the river.
local BODY = Color3.fromRGB(38, 96, 178)
local BACK = Color3.fromRGB(22, 52, 108)
local BELLY = Color3.fromRGB(255, 232, 172)
local SCUTE = Color3.fromRGB(236, 196, 128)
local FIN = Color3.fromRGB(255, 128, 40)
local GOLD = Color3.fromRGB(255, 210, 76)
local HORN = Color3.fromRGB(246, 238, 214)
local WHITE = Color3.fromRGB(250, 250, 242)
local EYE = Color3.fromRGB(255, 214, 60)
local PUPIL = Color3.fromRGB(24, 18, 32)
local NOSTRIL = Color3.fromRGB(12, 28, 64)
local GLOW = Color3.fromRGB(110, 240, 255)
local MOUTH = Color3.fromRGB(140, 28, 56)
local TONGUE = Color3.fromRGB(226, 86, 116)
local DROP_COLORS = { Color3.new(1, 1, 1), Color3.fromRGB(190, 240, 255) } -- as the bobber's splash

-- Body width (in SCALE units) from the neck (first) to the tail (last): a slim neck swelling into
-- the chest, then a long taper.
local WIDTH = { 2.7, 3.35, 3.2, 2.7, 2.05, 1.45, 1.05 }

local function block(model: Model, size: Vector3, color: Color3, studs: boolean?, neon: boolean?): BasePart
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if neon then
		part.Material = Enum.Material.Neon
	else
		part.Material = Enum.Material.Plastic
		if studs then
			part.MaterialVariant = "Studs"
		end
	end
	part.CFrame = HIDDEN
	part.Parent = model
	return part
end

-- A piece is a part placed at owner * rig(anim) * offset (-Z = forward); rig is nil for pieces fixed
-- to their owner, or a function of the shared animation state for moving ones.
local function add(list, part: BasePart, offset: CFrame, rig: ((any) -> CFrame)?)
	table.insert(list, { part = part, offset = offset, rig = rig })
end

-- A bevelled block: a full-width core plus a narrower full-height spine (coloured `top`), so the
-- cross-section is an octagon rather than a plain box.
local function bevel(model: Model, list, size: Vector3, color: Color3, top: Color3, offset: CFrame, rig: ((any) -> CFrame)?)
	add(list, block(model, V(size.X, size.Y * 0.7, size.Z), color, true), offset, rig)
	add(list, block(model, V(size.X * 0.74, size.Y, size.Z * 0.97), top, true), offset, rig)
end

local function widthAt(i: number): number
	local u = (i - 1) / (SEGMENTS - 1)
	local x = u * (#WIDTH - 1)
	local k = math.min(math.floor(x), #WIDTH - 2)
	local f = x - k
	f = f * f * (3 - 2 * f)
	local w = WIDTH[k + 1] + (WIDTH[k + 2] - WIDTH[k + 1]) * f
	-- Every other segment a touch wider: reads as rings.
	return SCALE * (w + (i % 2) * 0.07)
end

-- A forward-facing frame along `direction` with `up` as near as it can be.
local function frameAlong(position: Vector3, direction: Vector3, up: Vector3): CFrame
	if direction.Magnitude < 1e-4 then
		direction = -Vector3.zAxis
	end
	direction = direction.Unit
	if up.Magnitude < 1e-4 or math.abs(direction:Dot(up.Unit)) > 0.98 then
		up = if math.abs(direction.Y) > 0.9 then Vector3.zAxis else Vector3.yAxis
	end
	return CFrame.lookAt(position, position + direction, up)
end

-- A pectoral fin each side: three stepped plates swept back into a wing shape, a gold spine down
-- the leading edge and a shoulder knob; they row through the air.
local function addFin(model: Model, pieces, w: number, ht: number, size: number, phase: number)
	local s = SCALE * size
	for _, side in { -1, 1 } do
		local function rig(a): CFrame
			local beat = a.clock * 4.2 + phase
			local flap = 4 + 30 * sin(beat)
			local sweep = 20 + 12 * cos(beat)
			return CFrame.new(side * w * 0.38, -ht * 0.16, 0) * CFrame.Angles(0, rad(-side * sweep), rad(side * flap))
		end
		local spans = { 1.3 * s, 1.1 * s, 0.85 * s }
		local chords = { 1.9 * s, 1.35 * s, 0.8 * s }
		local back = 0.75 * s -- the trailing edge, level behind the shoulder
		local x = 0
		for k = 1, 3 do
			if k > 1 then
				x -= 0.15 * s
			end
			add(pieces, block(model, V(spans[k], (0.2 - 0.02 * k) * s, chords[k]), FIN), CFrame.new(side * (x + spans[k] / 2), 0, back - chords[k] / 2), rig)
			x += spans[k]
		end
		local from = V(0, 0, back - chords[1])
		local to = V(side * x, 0, back - chords[3])
		add(pieces, block(model, V(0.26 * s, 0.26 * s, (to - from).Magnitude + 0.2 * s), GOLD), CFrame.lookAt((from + to) / 2, to), rig)
		add(pieces, block(model, V(0.8, 0.8, 1.1) * s, BODY, true), CFrame.new(side * 0.1 * s, 0, 0), rig)
	end
end

function Shared.new()
	local self = setmetatable({}, Shared)
	local model = Instance.new("Model")
	model.Name = "SecretLeviathan"
	self.model = model
	local s = SCALE
	local h = HEAD
	local function P(x: number, y: number, z: number): CFrame
		return CFrame.new(x * h, y * h, z * h)
	end

	------------------------------------------------------------------
	-- Head (h units; the snout points along -Z)
	------------------------------------------------------------------
	local head = {}
	bevel(model, head, V(3.0, 2.3, 3.2) * h, BODY, BACK, P(0, 0.35, 0.45)) -- skull
	bevel(model, head, V(2.3, 1.35, 3.4) * h, BODY, BACK, P(0, 0.05, -2.7)) -- snout
	add(head, block(model, V(2.6, 0.45, 2.4) * h, BELLY, true), P(0, -0.75, 0.9)) -- throat
	add(head, block(model, V(1.4, 0.45, 1.1) * h, BACK, true), P(0, 0.85, -3.6)) -- nose bump
	add(head, block(model, V(2.0, 0.12, 3.2) * h, MOUTH), P(0, -0.66, -2.6)) -- roof of the mouth
	for _, side in { -1, 1 } do
		add(head, block(model, V(0.26, 0.16, 0.1) * h, NOSTRIL), P(side * 0.4, 0.9, -4.18))
		-- Heavy brow, low at the front: gives it a glare.
		add(head, block(model, V(1.15, 0.5, 1.7) * h, BACK, true), P(side * 1.0, 1.45, -0.6) * CFrame.Angles(rad(-12), 0, rad(side * 10)))
		-- Eye on the front corner of the skull, turned half forward so it reads from the front and
		-- the side: white rim, gold iris, slit pupil.
		local eye = P(side * 1.32, 0.95, -0.98) * CFrame.Angles(0, rad(side * 35), 0)
		add(head, block(model, V(0.5, 0.9, 1.1) * h, WHITE), eye)
		add(head, block(model, V(0.6, 0.72, 0.78) * h, EYE, false, true), eye * P(0, -0.02, -0.06))
		add(head, block(model, V(0.7, 0.62, 0.2) * h, PUPIL), eye * P(0, -0.02, -0.08))
		-- Upper teeth, with a long fang at the front.
		for _, z in { -1.7, -2.55, -3.4 } do
			add(head, block(model, V(0.26, 0.45, 0.26) * h, WHITE), P(side * 0.8, -0.85, z))
		end
		add(head, block(model, V(0.3, 0.8, 0.3) * h, WHITE), P(side * 0.72, -1.0, -4.0))
		-- Horns: three blocks curling back and up, gold tipped.
		local frame = P(side * 0.95, 1.4, 0.9) * CFrame.Angles(0, rad(side * 15), 0) * CFrame.Angles(rad(-25), 0, 0)
		for _, spec in { { 0.75, 1.4, HORN }, { 0.58, 1.3, HORN }, { 0.42, 1.15, GOLD } } do
			local thick, length, color = spec[1], spec[2], spec[3]
			add(head, block(model, V(thick, thick, length) * h, color), frame * CFrame.new(0, 0, length * h / 2))
			frame = frame * CFrame.new(0, 0, length * h * 0.88) * CFrame.Angles(rad(-20), 0, 0)
		end
		-- Ear frills behind the cheeks: a membrane on three gold rays, flaring.
		local function frill(a): CFrame
			return P(side * 1.4, 0.35, 1.1) * CFrame.Angles(0, rad(side * a.flare), 0)
		end
		add(head, block(model, V(0.12, 1.9, 1.7) * h, FIN), P(0, 0, 0.85), frill)
		for k = -1, 1 do
			add(head, block(model, V(0.2, 0.2, 2.1) * h, GOLD), CFrame.Angles(rad(k * 24), 0, 0) * P(0, 0, 1.05), frill)
		end
	end
	-- Crest spikes down the back of the skull, leading into the body's spikes.
	for _, spec in { { 1.15, 1.1 }, { 0.9, 1.75 } } do
		local height, z = spec[1], spec[2]
		local function crest(a): CFrame
			return P(0, 1.45, z) * CFrame.Angles(rad(30 - 16 * a.roar), 0, 0)
		end
		add(head, block(model, V(0.34, height, 0.6) * h, FIN), P(0, height / 2, 0), crest)
		add(head, block(model, V(0.22, height * 0.55, 0.36) * h, GOLD), P(0, height * 1.15, 0.04), crest)
	end
	-- Lower jaw on a hinge at the back of the mouth, with its own teeth and tongue.
	local function jaw(a): CFrame
		return P(0, -0.55, 0.3) * CFrame.Angles(rad(-a.jaw), 0, 0)
	end
	bevel(model, head, V(2.1, 0.7, 3.9) * h, BODY, BODY, P(0, -0.3, -2.0), jaw)
	add(head, block(model, V(1.7, 0.2, 3.5) * h, BELLY, true), P(0, -0.66, -1.9), jaw) -- chin
	add(head, block(model, V(1.7, 0.1, 3.4) * h, MOUTH), P(0, 0.06, -1.9), jaw)
	add(head, block(model, V(1.0, 0.18, 2.4) * h, TONGUE), P(0, 0.12, -1.5), jaw)
	for _, side in { -1, 1 } do
		for _, z in { -1.5, -2.4, -3.2 } do
			add(head, block(model, V(0.24, 0.42, 0.24) * h, WHITE), P(side * 0.72, 0.22, z), jaw)
		end
	end
	self.head = head

	-- Whiskers: gold chains from the sides of the snout, simulated so they trail behind.
	local whiskers = {}
	for _, side in { -1, 1 } do
		local links, rest = {}, {}
		local anchor = V(side * 1.1, 0.2, -3.8) * h
		local p = anchor
		for k = 1, WHISKER_LINKS do
			local thick = (0.26 - 0.03 * k) * h
			links[k] = block(model, V(thick, thick, WHISKER_LINK * 1.15), GOLD)
			local f = (k - 1) / (WHISKER_LINKS - 1)
			p += V(side * (0.6 - 0.45 * f), -0.2 - 0.15 * f, 0.8 + 0.2 * f).Unit * WHISKER_LINK
			rest[k] = p
		end
		table.insert(whiskers, { side = side, anchor = anchor, rest = rest, links = links, points = nil })
	end
	self.whiskers = whiskers

	------------------------------------------------------------------
	-- Body
	------------------------------------------------------------------
	local segments = {}
	for i = 1, SEGMENTS do
		local u = (i - 1) / (SEGMENTS - 1)
		local w = widthAt(i)
		local ht = w * 0.92
		local L = SEG_LENGTH
		local pieces = {}
		bevel(model, pieces, V(w, ht, L), BODY, BACK, CFrame.new())
		-- Belly scutes, alternately wider and a shade darker, so the underside reads as rings
		-- rather than one flat cream wall when it passes overhead.
		local bw = if i % 2 == 0 then 0.86 else 0.8
		add(pieces, block(model, V(w * bw, ht * 0.24, L * 0.9), if i % 2 == 0 then BELLY else SCUTE, true), CFrame.new(0, -ht * 0.41, 0))
		-- Glowing spots down each flank.
		if i % 2 == 0 and i <= SEGMENTS - 3 then
			for _, side in { -1, 1 } do
				add(pieces, block(model, V(0.12, w * 0.17, w * 0.17), GLOW, false, true), CFrame.new(side * (w / 2 + 0.03), ht * 0.02, 0))
			end
		end
		-- A dorsal spike (gold tipped), raked back, shrinking toward the tail; a ripple runs down them.
		if i < SEGMENTS then
			local sh = s * (1.35 - 1.0 * u)
			local function spike(a): CFrame
				local rake = 32 + 9 * sin(a.clock * 5 - i * 0.7) - 16 * a.roar
				return CFrame.new(0, ht * 0.45, 0) * CFrame.Angles(rad(rake), 0, 0)
			end
			add(pieces, block(model, V(w * 0.2, sh, L * 0.5), FIN), CFrame.new(0, sh / 2, 0), spike)
			add(pieces, block(model, V(w * 0.12, sh * 0.6, L * 0.3), GOLD), CFrame.new(0, sh * 1.2, L * 0.06), spike)
		end
		if i == 3 or i == 11 then
			addFin(model, pieces, w, ht, if i == 3 then 1 else 0.7, if i == 3 then 0 else 1.6)
		end
		if i == SEGMENTS then
			-- Tail fluke: a crescent of two lobes with gold leading edges, flicking with the wave.
			local function tail(a): CFrame
				return CFrame.new(0, 0, L * 0.4) * CFrame.Angles(0, rad(a.tailFlick), 0)
			end
			local f = s * 0.85
			add(pieces, block(model, V(0.5, 0.9, 1.0) * f, GOLD), CFrame.new(0, 0, 0.3 * f), tail)
			add(pieces, block(model, V(0.22, 1.7, 1.1) * f, FIN), CFrame.new(0, 0, 0.8 * f), tail)
			for _, lobe in { -1, 1 } do
				local frame = CFrame.Angles(rad(lobe * 36), 0, 0)
				add(pieces, block(model, V(0.24, 1.4, 2.2) * f, FIN), frame * CFrame.new(0, 0, 1.3 * f), tail)
				add(pieces, block(model, V(0.2, 0.8, 1.5) * f, FIN), frame * CFrame.new(0, -lobe * 0.2 * f, 2.9 * f), tail)
				add(pieces, block(model, V(0.3, 0.3, 3.4) * f, GOLD), frame * CFrame.new(0, -lobe * 0.66 * f, 1.95 * f), tail)
			end
		end
		segments[i] = { pieces = pieces, width = w }
	end
	self.segments = segments

	self.all = {}
	for _, piece in head do
		table.insert(self.all, piece.part)
	end
	for _, whisker in whiskers do
		for _, link in whisker.links do
			table.insert(self.all, link)
		end
	end
	for _, segment in segments do
		for _, piece in segment.pieces do
			table.insert(self.all, piece.part)
		end
	end

	-- Droplet pool.
	self.freeDrops = {}
	for k = 1, MAX_DROPS do
		local drop = block(model, Vector3.one * 0.45, DROP_COLORS[k % 2 + 1])
		drop.Material = Enum.Material.SmoothPlastic
		table.insert(self.freeDrops, drop)
	end
	self.drops = {}

	self.anim = { clock = 0, roar = 0, jaw = 8, flare = 22, tailFlick = 0 }
	self.trail = {} -- { p = head position, u = head up vector }, newest first
	self.segmentCFrames = {}
	self.parts, self.cframes = {}, {}
	self.lastY = {}
	self.visible = false
	model.Parent = workspace
	return self
end

-- Looking along `direction` (the route uses this to build head CFrames).
local function facing(position: Vector3, direction: Vector3): CFrame
	return frameAlong(position, direction, Vector3.yAxis)
end
Shared.Facing = facing

function Shared:Reset(headCFrame: CFrame)
	-- Lay the body out straight behind the head.
	self.trail = {}
	local back = headCFrame.LookVector
	local up = headCFrame.UpVector
	for i = 0, SEGMENTS + 6 do
		table.insert(self.trail, { p = headCFrame.Position - back * (i * SPACING), u = up })
	end
	self.heading = headCFrame.Rotation
	self.bank = 0
	self.lookYaw, self.lookPitch = 0, 0
	self.lastY = {}
	self.lastPose = nil
	for _, whisker in self.whiskers do
		whisker.points = nil
	end
	self.visible = true
	self:Pose(headCFrame)
end

function Shared:LookAt(position: Vector3?)
	self.lookTarget = position
end

function Shared:Roar()
	self.roarAt = os.clock()
end

function Shared:SetWater(y: number?)
	self.waterY = y
end

function Shared:Hide()
	for _, drop in self.drops do
		table.insert(self.freeDrops, drop.part)
	end
	self.drops = {}
	if not self.visible then
		return
	end
	self.visible = false
	local parts = table.clone(self.all)
	for _, drop in self.freeDrops do
		table.insert(parts, drop)
	end
	workspace:BulkMoveTo(parts, table.create(#parts, HIDDEN), Enum.BulkMoveMode.FireCFrameChanged)
end

-- Throws a few voxel droplets up from `at` (where the body broke the surface).
function Shared:_spray(at: Vector3, count: number, carry: Vector3)
	for _ = 1, count do
		local part = table.remove(self.freeDrops)
		if not part then
			return
		end
		local angle = math.random() * math.pi * 2
		part.Size = Vector3.one * (0.35 + math.random() * 0.35)
		part.Transparency = 0
		table.insert(self.drops, {
			part = part,
			born = os.clock(),
			position = at + V(math.cos(angle), 0, math.sin(angle)) * math.random() * 1.5,
			velocity = V(math.cos(angle), 0, math.sin(angle)) * (3 + math.random() * 4)
				+ V(0, 12 + math.random() * 10, 0)
				+ carry * 0.2,
			spin = V(math.random(), math.random(), math.random()) * 10,
		})
	end
end

function Shared:Pose(headCFrame: CFrame)
	if not self.visible then
		self:Reset(headCFrame)
		return
	end
	local clock = os.clock()
	local dt = math.clamp(clock - (self.lastPose or clock), 0, 0.1)
	self.lastPose = clock

	-- Roar: up in 0.15 s, held, then let go.
	local roar = 0
	if self.roarAt then
		local t = clock - self.roarAt
		roar = if t < 0.15 then t / 0.15 elseif t < 0.8 then 1 elseif t < 1.15 then 1 - (t - 0.8) / 0.35 else 0
		roar = roar * roar * (3 - 2 * roar)
	end
	local anim = self.anim
	anim.clock = clock
	anim.roar = roar
	anim.jaw = 8 + 4 * sin(clock * 2.1) + 40 * roar
	anim.flare = 22 + 8 * sin(clock * 2.6) + 28 * roar

	-- Turn toward the route's direction by the shortest rotation (never flips, even pointing
	-- straight up), roll back toward level, and bank into the turn.
	local heading: CFrame = self.heading
	local look = heading.LookVector
	local want = headCFrame.LookVector
	local axis = look:Cross(want)
	local sinA = axis.Magnitude
	local turn = 1 - exp(-dt * 12)
	if sinA > 1e-6 then
		heading = CFrame.fromAxisAngle(axis / sinA, math.atan2(sinA, look:Dot(want)) * turn) * heading
	elseif look:Dot(want) < 0 then
		heading = CFrame.fromAxisAngle(heading.UpVector, math.pi * turn) * heading
	end
	look = heading.LookVector
	local level = Vector3.yAxis - look * look.Y
	if level.Magnitude > 0.15 then
		level = level.Unit
		local up = heading.UpVector
		local roll = math.atan2(up:Cross(level):Dot(look), up:Dot(level))
		heading = CFrame.fromAxisAngle(look, roll * (1 - exp(-dt * 4))) * heading
	end
	local yawRate = 0
	if dt > 0 then
		local a, b = self.heading.LookVector, heading.LookVector
		a, b = V(a.X, 0, a.Z), V(b.X, 0, b.Z)
		if a.Magnitude > 0.2 and b.Magnitude > 0.2 then
			yawRate = math.atan2(a:Cross(b).Y, a:Dot(b)) / dt
		end
	end
	self.heading = heading
	self.bank += (math.clamp(yawRate * 0.3, -1, 1) - self.bank) * (1 - exp(-dt * 5))
	local position = headCFrame.Position
	local root = CFrame.new(position) * heading * CFrame.Angles(0, 0, self.bank)

	local trail = self.trail
	if (position - trail[1].p).Magnitude > 0.15 then
		table.insert(trail, 1, { p = position, u = root.UpVector })
	else
		trail[1] = { p = position, u = root.UpVector }
	end

	-- The head turns on its neck toward its target (if it's in front), with a slow idle sway; a
	-- roar rears it up and makes it tremble.
	local pivot = root * CFrame.new(0, 0, NECK_PIVOT)
	local yaw, pitch = 0, 0
	if self.lookTarget then
		local d = pivot:VectorToObjectSpace(self.lookTarget - pivot.Position)
		if d.Magnitude > 2 and d.Z < 0 then
			yaw = math.clamp(math.atan2(-d.X, -d.Z), -0.8, 0.8)
			pitch = math.clamp(math.atan2(d.Y, math.sqrt(d.X * d.X + d.Z * d.Z)), -0.5, 0.5)
		end
	end
	local ease = 1 - exp(-dt * 6)
	self.lookYaw += (yaw - self.lookYaw) * ease
	self.lookPitch += (pitch - self.lookPitch) * ease
	local headCF = pivot
		* CFrame.Angles(
			self.lookPitch + rad(sin(clock * 1.7) * 4 + 16 * roar),
			self.lookYaw + rad(sin(clock * 1.2) * 6 + sin(clock * 43) * 2.5 * roar),
			rad(sin(clock * 1.5) * 3)
		)
		* CFrame.new(0, 0, -NECK_PIVOT)

	local parts, cframes = self.parts, self.cframes
	table.clear(parts)
	table.clear(cframes)
	local n = 0
	local function put(part: BasePart, cf: CFrame)
		n += 1
		parts[n] = part
		cframes[n] = cf
	end
	for _, piece in self.head do
		put(piece.part, if piece.rig then headCF * piece.rig(anim) * piece.offset else headCF * piece.offset)
	end

	-- Whiskers: each link is pulled toward its rest shape but kept a fixed length from the one
	-- before, so at speed they stream out behind and at rest they curl back.
	local pull = 1 - exp(-dt * 7)
	for _, whisker in self.whiskers do
		local points = whisker.points
		if not points then
			points = {}
			for k = 1, WHISKER_LINKS do
				points[k] = headCF:PointToWorldSpace(whisker.rest[k])
			end
			whisker.points = points
		end
		local previous = headCF:PointToWorldSpace(whisker.anchor)
		for k = 1, WHISKER_LINKS do
			local sway = V(0, sin(clock * 3.1 + k * 0.8 + whisker.side) * 0.12 * k, 0) * HEAD
			local rest = headCF:PointToWorldSpace(whisker.rest[k] + sway)
			local d = points[k]:Lerp(rest, pull) - previous
			if d.Magnitude < 1e-3 then
				d = rest - previous
			end
			local point = previous + d.Unit * WHISKER_LINK
			points[k] = point
			put(whisker.links[k], frameAlong((previous + point) / 2, point - previous, headCF.UpVector))
			previous = point
		end
	end

	-- Body: a point every SPACING studs back along the trail (with the bank it had there)...
	local bases, ups = table.create(SEGMENTS), table.create(SEGMENTS)
	local index, along = 1, 0
	local count = #trail
	for i = 1, SEGMENTS do
		local target = NECK + (i - 1) * SPACING
		while index < count and along + (trail[index].p - trail[index + 1].p).Magnitude < target do
			along += (trail[index].p - trail[index + 1].p).Magnitude
			index += 1
		end
		if index < count then
			local a, b = trail[index], trail[index + 1]
			local gap = (a.p - b.p).Magnitude
			local f = if gap > 1e-4 then math.clamp((target - along) / gap, 0, 1) else 0
			bases[i] = a.p:Lerp(b.p, f)
			ups[i] = a.u:Lerp(b.u, f)
		else
			-- Ran off the end of the trail: carry on straight.
			local last, before = trail[count], trail[math.max(count - 1, 1)]
			local dir = if (before.p - last.p).Magnitude > 1e-4 then (last.p - before.p).Unit else -root.LookVector
			bases[i] = last.p + dir * (target - along)
			ups[i] = last.u
		end
	end
	-- ...pushed out by a wave that grows toward the tail...
	local displaced = table.create(SEGMENTS)
	for i = 1, SEGMENTS do
		local u = i / SEGMENTS
		local ahead = if i == 1 then position else bases[i - 1]
		local frame = frameAlong(bases[i], ahead - bases[i], ups[i])
		local phase = clock * 5.5 - i * 0.55
		displaced[i] = bases[i]
			+ frame.RightVector * (sin(phase) * SCALE * (0.1 + 1.25 * u ^ 1.3))
			+ frame.UpVector * (cos(phase) * SCALE * 0.4 * sin(math.pi * u))
	end
	anim.tailFlick = cos(clock * 5.5 - SEGMENTS * 0.55 - 0.6) * 24
	-- ...and each segment pointed along the waved curve.
	local neck = pivot.Position
	local segmentCFrames = self.segmentCFrames
	for i = 1, SEGMENTS do
		local ahead = if i == 1 then neck else displaced[i - 1]
		local behind = if i < SEGMENTS then displaced[i + 1] else displaced[i] * 2 - displaced[i - 1]
		local cf = frameAlong(displaced[i], ahead - behind, ups[i])
		segmentCFrames[i] = cf
		for _, piece in self.segments[i].pieces do
			put(piece.part, if piece.rig then cf * piece.rig(anim) * piece.offset else cf * piece.offset)
		end
	end
	self.headCFrame = headCF
	-- Trim what nothing follows any more.
	while #trail > index + 4 do
		table.remove(trail)
	end

	-- Droplets where the body breaks the surface (head and every other segment), then the ones
	-- already flying.
	local waterY = self.waterY
	if waterY and dt > 0 then
		local last = self.lastY -- [i] = where that point was last frame
		for i = 0, SEGMENTS, 2 do
			local p = if i == 0 then position else displaced[i]
			local was = last[i]
			if was and (was.Y < waterY) ~= (p.Y < waterY) then
				self:_spray(V(p.X, waterY + 0.2, p.Z), if i == 0 then 5 else 3, (p - was) / dt)
			end
			last[i] = p
		end
	end
	local drops = self.drops
	for k = #drops, 1, -1 do
		local drop = drops[k]
		local age = clock - drop.born
		if age > DROP_LIFE then
			put(drop.part, HIDDEN)
			table.remove(drops, k)
			table.insert(self.freeDrops, drop.part)
		else
			drop.velocity += V(0, -GRAVITY * dt, 0)
			drop.position += drop.velocity * dt
			drop.part.Transparency = (age / DROP_LIFE) ^ 2
			put(drop.part, CFrame.new(drop.position) * CFrame.Angles(drop.spin.X * age, drop.spin.Y * age, drop.spin.Z * age))
		end
	end

	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Anything within `near` studs of the camera fades out (the body sweeps right past the lens).
function Shared:FadeNear(camera: Camera, near: number?)
	if not self.visible or not self.headCFrame then
		return
	end
	local eye = camera.CFrame.Position
	local radius = near or 6
	local function amount(position: Vector3): number
		return math.clamp((radius + 2 - (position - eye).Magnitude) / 2, 0, 1)
	end
	local k = amount(self.headCFrame.Position)
	for _, piece in self.head do
		piece.part.LocalTransparencyModifier = k
	end
	for _, whisker in self.whiskers do
		for _, link in whisker.links do
			link.LocalTransparencyModifier = k
		end
	end
	for i, segment in self.segments do
		local f = amount(self.segmentCFrames[i].Position)
		for _, piece in segment.pieces do
			piece.part.LocalTransparencyModifier = f
		end
	end
end

-- Swims off along `direction` and down under the water, then cleans itself up.
function Shared:Dive(direction: Vector3, waterY: number, onSplash: (() -> ())?)
	if self.diving or not self.visible or not self.headCFrame then
		self:Destroy()
		return
	end
	self.diving = true
	local flat = V(direction.X, 0, direction.Z)
	flat = if flat.Magnitude > 1e-3 then flat.Unit else V(0, 0, -1)
	local start = os.clock()
	local position = self.trail[1].p
	local velocity = self.heading.LookVector * 30
	local splashed = false
	local connection
	connection = RunService.RenderStepped:Connect(function(dt)
		local t = os.clock() - start
		local want = (flat + V(0, -2, 0)).Unit * 48
		velocity = velocity:Lerp(want, math.min(dt * 6, 1))
		position += velocity * dt
		if not splashed and position.Y < waterY then
			splashed = true
			if onSplash then
				task.spawn(onSplash)
			end
		end
		self:Pose(facing(position, velocity))
		local camera = workspace.CurrentCamera
		if camera then
			self:FadeNear(camera)
		end
		if t > 1.4 then
			connection:Disconnect()
			self:Destroy()
		end
	end)
	self.diveConnection = connection
end

function Shared:Destroy()
	if self.diveConnection then
		self.diveConnection:Disconnect()
		self.diveConnection = nil
	end
	self.destroyed = true
	self.model:Destroy()
end

return Shared
