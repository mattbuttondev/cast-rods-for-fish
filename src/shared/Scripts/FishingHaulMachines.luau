--[[
	FishingHaulMachines (client only)
	The crane and the helicopter that lift the biggest catches out of the water (see
	FishingHaulStyles). FishingCast makes one per catch, calls update(t, dt) every frame with
	the seconds since the catch, and reads:
		machine.hook      where the catch's mouth hangs (the hook's grip)
		machine.anchor    what the cable hangs from (boom tip / winch), for the catch's tilt
		machine.hookAt    from this time on the catch hangs from the hook
		machine.lowerAt   the hook starts down (the catch stops darting about)
		machine:Points()  extra points the camera should keep in frame
		machine:Destroy()

	"magnet" is the crane with an electromagnet: it stops just above the water and the catch
	flies up and sticks to it. Anything else ("vacuum", "eruption", "godHand", "ufo") is built
	by FishingHaulThemes, which also adds machine.rest / machine.hidden / machine.thrash.

	local machine = FishingHaulMachines.New("crane" | "helicopter" | "magnet" | ..., {
		frame = CFrame,    -- at the player, facing the water
		spot = Vector3,    -- the catch, on the water surface
		depth = number,    -- how far under the surface it is
		length = number,   -- the catch's length (the helicopter hovers high enough to clear it)
		side = 1 | -1,     -- the crane parks on the player's right (1) or left (-1)
		groundY = number,  -- floor under the player
		timing = style.timing,
		splash = function(position, size),
		size = Vector3,    -- the catch's box (themed captures size their props to it)
		tip = function(): Vector3, -- the rod tip (the eruption drops the catch back on the line)
	})
]]

local Local = {}
local Shared = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local PROPS = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Models"):WaitForChild("HaulProps")
local SOUNDS = SoundService

local V = Vector3.new

function Local.Smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- 0 -> 1 eased over span = { start, duration }.
function Local.Progress(t: number, span): number
	return Local.Smooth((t - span[1]) / span[2])
end

function Local.Lerp(a: number, b: number, s: number): number
	return a + (b - a) * s
end

function Local.Flat(v: Vector3): Vector3
	local f = V(v.X, 0, v.Z)
	return if f.Magnitude > 1e-3 then f.Unit else V(0, 0, -1)
end

function Local.Bezier(p0: Vector3, p1: Vector3, p2: Vector3, s: number): Vector3
	local u = 1 - s
	return p0 * (u * u) + p1 * (2 * u * s) + p2 * (s * s)
end

-- Parts with their rest CFrames relative to `origin`, tagged by the group (sub-model) they're in.
function Local.Collect(model: Model, origin: CFrame)
	local parts, rests, groups = {}, {}, {}
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			table.insert(parts, p)
			table.insert(rests, origin:ToObjectSpace(p.CFrame))
			table.insert(groups, p.Parent.Name)
		end
	end
	return parts, rests, groups
end

function Local.MoveGroups(self, transforms)
	local cframes = self.cframes
	for i = 1, #self.parts do
		cframes[i] = transforms[self.groups[i]] * self.rests[i]
	end
	workspace:BulkMoveTo(self.parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

-- A one-shot sound on `parent` (e.g. a chain rattle on the hook).
function Local.OneShot(name: string, parent: Instance, volume: number, pitch: number)
	local template = SOUNDS:FindFirstChild(name)
	if not template or not template:IsA("Sound") then
		return
	end
	local sound = template:Clone()
	sound.Looped = false
	sound.Volume = template.Volume * volume
	sound.PlaybackSpeed = pitch
	sound.Parent = parent
	sound:Play()
	sound.Ended:Once(function()
		sound:Destroy()
	end)
end

function Local.LoopSound(name: string, parent: Instance, pitch: number): Sound?
	local template = SOUNDS:FindFirstChild(name)
	if not template or not template:IsA("Sound") then
		return nil
	end
	local sound = template:Clone()
	sound.Looped = true
	sound.Volume = 0
	sound.PlaybackSpeed = pitch
	sound.Parent = parent
	sound:Play()
	return sound
end

------------------------------------------------------------------------
-- Hook on a cable: hangs straight down while the cable pays out or winches in, and
-- swings on it (rope physics) once the cable stops.
------------------------------------------------------------------------
local Hook = {}
Hook.__index = Hook

-- `head` (optional): a model to hang instead of the crane hook. Its PrimaryPart needs
-- CableTop and Grip attachments.
function Hook.New(parent: Instance, cableAttachment: Attachment, head: Model?, scale: number?)
	local model = head or PROPS.CraneHook:Clone()
	if scale and scale ~= 1 and not head then
		model:ScaleTo(scale)
	end
	local block = model.PrimaryPart
	local beam = Instance.new("Beam")
	beam.Name = "Cable"
	beam.Attachment0 = cableAttachment
	beam.Attachment1 = block:FindFirstChild("CableTop")
	beam.Width0, beam.Width1 = 0.2, 0.2
	beam.Color = ColorSequence.new(Color3.fromRGB(40, 40, 44))
	beam.Transparency = NumberSequence.new(0)
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Parent = block
	model.Parent = parent
	local self = setmetatable({}, Hook)
	self.model = model
	self.topOffset = block:FindFirstChild("CableTop").Position
	self.gripOffset = block:FindFirstChild("Grip").Position
	return self
end

-- Puts the hook `length` below `top`; returns where its grip is.
function Hook:Place(top: Vector3, length: number, swinging: boolean, dt: number): Vector3
	if not swinging or not self.pos then
		local pos = top - V(0, length, 0)
		if swinging then
			self.prev = pos + V(0.05, 0, 0.03) -- a nudge so it starts to swing
		else
			self.prev = pos
		end
		self.pos = pos
	else
		local nextPos = self.pos + (self.pos - self.prev) * 0.985 + V(0, -60, 0) * dt * dt
		local offset = nextPos - top
		if offset.Magnitude > length then
			nextPos = top + offset.Unit * length
		end
		self.prev, self.pos = self.pos, nextPos
	end
	local up = top - self.pos
	up = if up.Magnitude > 1e-3 then up.Unit else Vector3.yAxis
	self.up = up
	local right = up:Cross(Vector3.zAxis)
	right = if right.Magnitude > 1e-3 then right.Unit else Vector3.xAxis
	local cf = CFrame.fromMatrix(self.pos, right, up) * CFrame.new(-self.topOffset)
	self.model:PivotTo(cf)
	return cf:PointToWorldSpace(self.gripOffset)
end

-- An electromagnet to hang on the crane: a thick dark disc with a red band, a shackle on top.
-- The electromagnet to hang on the crane: the block model Assets.Models.HaulProps.MagnetHead
-- (yellow top, hazard-striped drum, grey pole face, shank), scaled with the catch. Its
-- PrimaryPart is an unrotated core with the CableTop and Grip attachments.
function Local.MagnetHead(scale: number): Model
	local model = PROPS:WaitForChild("MagnetHead"):Clone()
	local radius = model:GetAttribute("Radius") or 9.8
	local vs = 1.8 * scale / radius
	local core = model.PrimaryPart
	local top = core and core:FindFirstChild("CableTop")
	local grip = core and core:FindFirstChild("Grip")
	local topY = if top then top.Position.Y else 16.5
	local gripY = if grip then grip.Position.Y else -4.6
	model:ScaleTo(vs)
	if top then
		top.Position = V(0, topY * vs, 0)
	end
	if grip then
		grip.Position = V(0, gripY * vs, 0)
	end
	return model
end

-- A burst of little spark cubes (the magnet clanging on).
function Local.Sparks(at: Vector3, count: number, size: number)
	local sparks = {}
	for i = 1, count do
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = Vector3.one * (0.18 + math.random() * 0.14) * size
		p.Color = if i % 3 == 0 then Color3.new(1, 1, 1) else Color3.fromRGB(255, 214, 90)
		p.CFrame = CFrame.new(at)
		p.Parent = workspace
		local a = math.random() * math.pi * 2
		table.insert(sparks, { part = p, v = V(math.cos(a), 0.6 + math.random(), math.sin(a)) * (6 + math.random() * 6) * size })
	end
	task.spawn(function()
		local start = os.clock()
		while os.clock() - start < 0.5 do
			local t = os.clock() - start
			for _, sp in sparks do
				sp.part.CFrame = CFrame.new(at + sp.v * t + V(0, -30 * t * t, 0))
				sp.part.Transparency = t / 0.5
			end
			task.wait()
		end
		for _, sp in sparks do
			sp.part:Destroy()
		end
	end)
end

-- How much to scale the crane up for this catch: enough that the boom tip, aimed over the
-- catch, stands high enough for the catch (its length, the cable left hanging and `extra`)
-- to hang clear of the water.
function Local.CraneScale(model: Model, o, extra: number): number
	local pivot = model:GetPivot()
	local hinge0 = pivot:PointToObjectSpace(model.Boom.Hinge.Position)
	local tipPart = model.Boom.Tip
	local tip0 = (pivot:ToObjectSpace(tipPart.CFrame) * CFrame.new(0, -tipPart.Size.Y / 2, 0)).Position
	local forward = Local.Flat(o.frame.LookVector)
	local water = o.spot.Y - o.groundY + 1.5
	for scale = 1, 4, 0.1 do
		local hinge, tip = hinge0 * scale, tip0 * scale
		local park = o.frame:PointToWorldSpace(V(o.side * 7 * scale, 0, 2.5 * scale))
		park = V(park.X, o.groundY, park.Z)
		local sp = CFrame.lookAt(park, park + forward):PointToObjectSpace(o.spot)
		local reach = math.max(V(sp.X, 0, sp.Z).Magnitude - math.abs(hinge.Z), 2)
		local pitch = math.acos(math.clamp(reach / math.abs(tip.Z - hinge.Z), 0, 0.98))
		local tipY = (CFrame.new(hinge) * CFrame.Angles(pitch, 0, 0) * CFrame.new(tip - hinge)).Position.Y
		if tipY - o.timing.hang * scale - (o.length or 4) - extra >= water then
			return scale
		end
	end
	return 4
end

------------------------------------------------------------------------
-- Crane: drives in behind the player, swings its boom out over the catch, drops the hook
-- into the water and winches the catch up out of it.
------------------------------------------------------------------------
local Crane = {}
Crane.__index = Crane

function Crane.New(o, magnet: boolean?)
	local self = setmetatable({}, Crane)
	self.o = o
	self.timing = o.timing
	self.hookAt = o.timing.hookAt
	self.lowerAt = o.timing.lower[1]
	self.t = 0
	self.magnet = magnet == true
	self.magnetScale = math.clamp((o.length or 4) / 6, 1, 2.2)

	local model = PROPS.Crane:Clone()
	-- Scaled up for a big catch so it hangs clear of the water.
	local scale = Local.CraneScale(model, o, if self.magnet then 4 * self.magnetScale else 0)
	if scale > 1 then
		model:ScaleTo(scale)
	end
	self.scale = scale
	self.hang = o.timing.hang * scale
	local pivot = model:GetPivot()
	self.parts, self.rests, self.groups = Local.Collect(model, pivot)
	self.cframes = table.create(#self.parts)
	self.hinge = pivot:PointToObjectSpace(model.Boom.Hinge.Position)
	local tipPart = model.Boom.Tip
	self.tipRest = pivot:ToObjectSpace(tipPart.CFrame) * CFrame.new(0, -tipPart.Size.Y / 2, 0)
	self.boomLength = math.abs(self.tipRest.Position.Z - self.hinge.Z)

	-- Parks beside and a little behind the player, facing the water; drives in from behind.
	local forward = Local.Flat(o.frame.LookVector)
	local park = o.frame:PointToWorldSpace(V(o.side * 7 * scale, 0, 2.5 * scale))
	park = V(park.X, o.groundY, park.Z)
	self.parked = CFrame.lookAt(park, park + forward)
	self.start = self.parked + forward * (-20 * scale)

	-- Aim: turn the cab toward the catch and lower the boom until the tip is over it.
	local sp = self.parked:PointToObjectSpace(o.spot)
	self.aimYaw = math.atan2(-sp.X, -sp.Z)
	local reach = math.max(V(sp.X, 0, sp.Z).Magnitude - math.abs(self.hinge.Z), 2)
	self.aimPitch = math.acos(math.clamp(reach / self.boomLength, 0, 0.98))
	self.restPitch = math.rad(68)

	model.Parent = workspace
	self.model = model
	self.hookObj = Hook.New(
		model,
		tipPart:FindFirstChild("CableAttachment"),
		if self.magnet then Local.MagnetHead(self.magnetScale) else nil,
		scale
	)
	-- Diesel engine (or, if that sound is missing, the wind loop pitched right down), and the
	-- winch at the boom tip.
	self.diesel = SOUNDS:FindFirstChild("CraneEngine") ~= nil
	self.sound = if self.diesel then Local.LoopSound("CraneEngine", model.Cab.CabBody, 1) else Local.LoopSound("Flight", model.Cab.CabBody, 0.4)
	self.winchSound = Local.LoopSound("Winch", tipPart, 1)
	self:Update(0, 0)
	return self
end

function Crane:Update(t: number, dt: number)
	self.t = t
	local tm = self.timing
	local arrived = tm.arrive[1] + tm.arrive[2]
	local base = self.start:Lerp(self.parked, Local.Progress(t, tm.arrive))
	-- Rocks forward as it brakes.
	local brake = math.clamp((t - arrived + 0.15) / 0.6, 0, 1)
	base = base * CFrame.Angles(-math.sin(brake * math.pi) * math.rad(3), 0, 0)
	local swing = Local.Progress(t, tm.swing)
	local cab = base * CFrame.Angles(0, self.aimYaw * swing, 0)
	local pitch = Local.Lerp(self.restPitch, self.aimPitch, swing)
	local boom = cab * CFrame.new(self.hinge) * CFrame.Angles(pitch, 0, 0) * CFrame.new(-self.hinge)
	Local.MoveGroups(self, { Base = base, Cab = cab, Boom = boom })

	local tip = (boom * self.tipRest).Position
	self.anchor = tip
	-- Hook: short while driving, pays out down to the catch, then winches it up. The magnet
	-- stops just above the water instead.
	local reachDown = if self.magnet
		then math.max(tip.Y - (self.o.spot.Y + 3.4) - 2.6 * self.magnetScale, 2)
		else math.max(tip.Y - (self.o.spot.Y - self.o.depth) - 1.75, 2)
	local cable, swinging
	if t < tm.lower[1] then
		cable, swinging = 2, false
	elseif t < tm.hookAt then
		cable, swinging = Local.Lerp(2, reachDown, Local.Progress(t, tm.lower)), false
	else
		local w = Local.Progress(t, tm.winch)
		cable, swinging = Local.Lerp(reachDown, self.hang, w), w >= 1
	end
	if not self.splashed and not self.magnet and t >= tm.lower[1] + tm.lower[2] * 0.7 then
		self.splashed = true
		self.o.splash(self.o.spot, 1.1) -- hook hits the water
	end
	self.hook = self.hookObj:Place(tip, cable, swinging, dt)
	if self.magnet then
		self:_arcs(t >= tm.hookAt - 0.4 and t < tm.hookAt + 0.2, t)
	end
	if self.magnet and t >= tm.hookAt then
		-- Switched on: the catch shoots up out of the water and clangs onto the magnet, stuck
		-- by its back to the magnet's face (machine.rest: held off the line).
		local zip = math.clamp((t - tm.hookAt) / 0.3, 0, 1)
		local from = self.o.spot - V(0, self.o.depth, 0)
		local up = self.hookObj.up or Vector3.yAxis
		local height = if self.o.size then self.o.size.Y else 2
		local stuck = self.hook - up * (height / 2 + 0.05)
		local center = from:Lerp(stuck, zip * zip)
		self.rest = { center = center, up = up }
		self.thrash = if zip < 1 then 1.2 else 0.55
		self.hook, self.anchor = center, center + up * 2
		if not self.clanged and zip >= 1 then
			self.clanged = true
			Local.Sparks(stuck + up * (height / 2), 14, self.magnetScale)
			Local.OneShot("Chain", self.hookObj.model.PrimaryPart, 1, 1.25)
			Local.OneShot("Land", self.hookObj.model.PrimaryPart, 1, 0.55)
		end
	end

	local winching = t >= tm.hookAt and t < tm.winch[1] + tm.winch[2]
	local lowering = t >= tm.lower[1] and t < tm.hookAt
	local driving = t >= tm.arrive[1] and t < arrived
	local k = math.min(dt * 3, 1)
	if self.sound then
		-- The engine revs as it drives in and again as it takes the weight.
		local target = if t < tm.arrive[1] then 0 elseif winching then 0.7 elseif driving then 0.6 else 0.4
		self.sound.Volume = Local.Lerp(self.sound.Volume, target, k)
		self.sound.PlaybackSpeed = if self.diesel
			then (if winching then 1.2 elseif driving then 1.1 else 1)
			else (if winching then 0.52 else 0.4)
	end
	if self.winchSound then
		-- Pays out quickly, hauls in slow and heavy.
		self.winchSound.Volume = Local.Lerp(self.winchSound.Volume, if lowering or winching then 0.55 else 0, k)
		self.winchSound.PlaybackSpeed = if lowering then 1.15 else 0.85
	end
	-- Chain rattles: the hook let go, and the hook biting.
	local block = self.hookObj.model.PrimaryPart
	if not self.rattledDown and t >= tm.lower[1] then
		self.rattledDown = true
		Local.OneShot("Chain", block, 0.7, 1)
	end
	if not self.rattledHook and t >= tm.hookAt then
		self.rattledHook = true
		Local.OneShot("Chain", block, 1, 0.8)
	end
end

-- The magnet switching on: a few zigzag arcs crackle down from its face to the water,
-- re-drawn every few frames.
function Crane:_arcs(on: boolean, t: number)
	if not self.arcParts then
		if not on then
			return
		end
		self.arcParts = {}
		for i = 1, 18 do
			local p = Instance.new("Part")
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Color = if i % 3 == 0 then Color3.new(1, 1, 1) else Color3.fromRGB(255, 236, 120)
			p.Parent = self.model
			table.insert(self.arcParts, p)
		end
		self.nextArc = 0
	end
	if not on then
		for _, p in self.arcParts do
			p.Transparency = 1
		end
		return
	end
	if t < self.nextArc then
		return
	end
	self.nextArc = t + 0.05
	local face = self.hook - V(0, 0.15, 0)
	local index = 1
	for _ = 1, 3 do
		local a = math.random() * math.pi * 2
		local target = V(self.o.spot.X + math.cos(a) * 1.5, self.o.spot.Y, self.o.spot.Z + math.sin(a) * 1.5)
		local prev = face + V((math.random() - 0.5) * 1.5, 0, (math.random() - 0.5) * 1.5) * self.magnetScale
		for k = 1, 6 do
			local p = prev:Lerp(target, 1 / (7 - k))
			if k < 6 then
				p += V((math.random() - 0.5) * 1.2, 0, (math.random() - 0.5) * 1.2)
			end
			local part = self.arcParts[index]
			index += 1
			local len = (p - prev).Magnitude
			part.Size = V(0.14, 0.14, len + 0.1)
			part.CFrame = CFrame.lookAt((p + prev) / 2, p)
			part.Transparency = if math.random() < 0.15 then 1 else 0
			prev = p
		end
	end
end

-- The camera only makes room for the crane once it's arriving.
function Crane:Points(): { Vector3 }
	if self.t < self.timing.arrive[1] + self.timing.arrive[2] * 0.4 then
		return {}
	end
	local points = { self.anchor, self.model.Cab.Roof.Position, self.model.Base.Deck.Position }
	if self.magnet then
		-- The magnet itself, above what's stuck to it.
		table.insert(points, self.hookObj.model:GetPivot().Position + V(0, 2 * self.magnetScale, 0))
	end
	return points
end

function Crane:Destroy()
	self.model:Destroy()
end

------------------------------------------------------------------------
-- Helicopter: flies in from behind the player, settles into a hover over the catch,
-- drops a cable into the water, then climbs and winches the catch up out of it.
------------------------------------------------------------------------
local Helicopter = {}
Helicopter.__index = Helicopter

-- kind "helicopter", or "cargoHelicopter" for the twin-rotor HaulProps.CargoHelicopter. Scaled
-- up with the catch. Rotor groups: "Rotor..." spin about Y round their "RotorHub", "TailRotor"
-- about X round its "TailHub".
function Helicopter.New(o, kind: string?)
	local self = setmetatable({}, Helicopter)
	self.o = o
	self.timing = o.timing
	self.hookAt = o.timing.hookAt
	self.lowerAt = o.timing.lower[1]
	self.t = 0
	self.spin = 0
	self.nextWash = 0

	local cargo = kind == "cargoHelicopter"
	local model = (if cargo then PROPS.CargoHelicopter else PROPS.Helicopter):Clone()
	local size = o.size or V(o.length or 4, 2, 2)
	local scale = math.clamp(math.max(size.X, size.Y, size.Z) / (if cargo then 30 else 18), 1, 2.5)
	if scale > 1 then
		model:ScaleTo(scale)
	end
	self.scale = scale
	self.hang = o.timing.hang * scale
	local pivot = model:GetPivot()
	self.parts, self.rests, self.groups = Local.Collect(model, pivot)
	self.cframes = table.create(#self.parts)
	self.rotors = {}
	for _, group in model:GetChildren() do
		local tail = group.Name:sub(1, 9) == "TailRotor"
		local hub = group:IsA("Model") and group:FindFirstChild(if tail then "TailHub" else "RotorHub")
		if hub and (tail or group.Name:sub(1, 5) == "Rotor") then
			table.insert(self.rotors, {
				group = group.Name,
				hub = pivot:PointToObjectSpace(hub.Position),
				tail = tail,
				dir = if #self.rotors % 2 == 0 then 1 else -1, -- twin rotors turn opposite ways
			})
		end
	end
	local winch = model.Body.Winch
	self.winchRest = pivot:ToObjectSpace(winch.CFrame) * CFrame.new(0, -winch.Size.Y / 2, 0)
	-- Its top (rotors included), for the camera.
	self.top = 0
	for i, rest in self.rests do
		self.top = math.max(self.top, rest.Position.Y + self.parts[i].Size.Y / 2)
	end

	local forward = Local.Flat(o.frame.LookVector)
	local right = forward:Cross(Vector3.yAxis)
	self.forward = forward
	self.nose = forward
	-- High enough that the catch hangs clear of the water under the winch and hook.
	local clearance = o.length + self.hang + 2.5 + 6 * scale
	self.hover = o.spot + forward * 1.5 + V(0, clearance - self.winchRest.Position.Y, 0)
	self.start = o.spot - forward * 70 + right * o.side * 30 + V(0, clearance + 35, 0)
	self.control = o.spot - forward * 16 + V(0, clearance + 14, 0)
	self.climb = V(0, 6, 0)

	model.Parent = workspace
	self.model = model
	self.hookObj = Hook.New(model, winch:FindFirstChild("CableAttachment"), nil, scale)
	-- Rotor thump (or, if that sound is missing, the wind loop pitched down), and the winch.
	self.rotor = SOUNDS:FindFirstChild("HeliRotor") ~= nil
	self.sound = if self.rotor then Local.LoopSound("HeliRotor", model.Body.Cabin, 1) else Local.LoopSound("Flight", model.Body.Cabin, 0.55)
	self.winchSound = Local.LoopSound("Winch", winch, 1.3)
	self:Update(0, 0)
	return self
end

function Helicopter:Update(t: number, dt: number)
	self.t = t
	local tm = self.timing
	local arrivedAt = tm.arrive[1] + tm.arrive[2]
	local pos = if t < arrivedAt then Local.Bezier(self.start, self.control, self.hover, Local.Progress(t, tm.arrive)) else self.hover
	-- Hooked: it sags under the load, then climbs.
	if t >= tm.hookAt then
		local sag = math.sin(math.clamp((t - tm.hookAt) / 0.7, 0, 1) * math.pi) * 2
		pos += self.climb * Local.Progress(t, tm.lift) - V(0, sag, 0)
	end
	-- Hovering never quite holds still.
	local hover = math.clamp((t - arrivedAt + 0.6) / 0.8, 0, 1)
	pos += V(math.sin(t * 1.3) * 0.45, math.sin(t * 1.9) * 0.35, math.cos(t * 1.1) * 0.35) * hover

	-- Nose into the flight, tipped forward with speed; levels out (facing the water) to hover.
	local velocity = if self.lastPos and dt > 0 then (pos - self.lastPos) / dt else Vector3.zero
	self.lastPos = pos
	local speed = V(velocity.X, 0, velocity.Z).Magnitude
	local heading = if speed > 3 then Local.Flat(velocity) else self.forward
	self.nose = Local.Flat(self.nose:Lerp(heading, math.min(dt * 2.5, 1)))
	local tilt = -math.clamp(speed * 0.012, 0, 0.32)
	local cf = CFrame.lookAt(pos, pos + self.nose) * CFrame.Angles(tilt, 0, 0)

	self.spin += dt
	local frames = { Body = cf }
	for _, r in self.rotors do
		local angle = self.spin * r.dir * (if r.tail then 44 else 26 / math.sqrt(self.scale))
		local turn = if r.tail then CFrame.Angles(angle, 0, 0) else CFrame.Angles(0, angle, 0)
		frames[r.group] = cf * CFrame.new(r.hub) * turn * CFrame.new(-r.hub)
	end
	Local.MoveGroups(self, frames)
	self.cf = cf

	local winch = (cf * self.winchRest).Position
	self.anchor = winch
	local cable, swinging
	if t < tm.lower[1] then
		cable, swinging = 1.2, false
	elseif t < tm.hookAt then
		cable, swinging = Local.Lerp(1.2, math.max(winch.Y - (self.o.spot.Y - self.o.depth) - 1.75, 2), Local.Progress(t, tm.lower)), false
		self.reachDown = cable
	else
		local w = Local.Progress(t, tm.lift)
		cable, swinging = Local.Lerp(self.reachDown or self.hang, self.hang, w), w >= 1
	end
	self.hook = self.hookObj:Place(winch, cable, swinging, dt)

	-- Rotor wash: the water ripples and sprays under it once it's close.
	local close = (V(pos.X, self.o.spot.Y, pos.Z) - self.o.spot).Magnitude < 30 and pos.Y - self.o.spot.Y < 60
	if close and t >= self.nextWash then
		self.nextWash = t + 0.24
		local r = 3 + math.random() * 4
		local a = math.random() * math.pi * 2
		self.o.splash(V(self.o.spot.X + math.cos(a) * r, self.o.spot.Y, self.o.spot.Z + math.sin(a) * r), 0.55)
	end
	local lifting = t >= tm.hookAt and t < tm.lift[1] + tm.lift[2]
	local lowering = t >= tm.lower[1] and t < tm.hookAt
	local k = math.min(dt * 3, 1)
	if self.sound then
		-- Swells as it comes in; the rotor labours under the load.
		local near = 1 - math.clamp(((pos - self.o.spot).Magnitude - 30) / 60, 0, 1)
		self.sound.Volume = Local.Lerp(self.sound.Volume, 0.9 * near, k)
		self.sound.PlaybackSpeed = if self.rotor
			then (if lifting then 1.08 else 1)
			else (if lifting then 0.62 else 0.55)
	end
	if self.winchSound then
		self.winchSound.Volume = Local.Lerp(self.winchSound.Volume, if lowering or lifting then 0.45 else 0, k)
		self.winchSound.PlaybackSpeed = if lowering then 1.35 else 1.15
	end
	if not self.rattledHook and t >= tm.hookAt then
		self.rattledHook = true
		Local.OneShot("Chain", self.hookObj.model.PrimaryPart, 1, 0.8)
	end
end

-- The camera only makes room for the helicopter as it comes in close.
function Helicopter:Points(): { Vector3 }
	if self.t < self.timing.arrive[1] + self.timing.arrive[2] * 0.65 then
		return {}
	end
	local body = self.model.Body.Cabin
	local top = if self.cf then (self.cf * CFrame.new(0, self.top + 1, 0)).Position else body.Position + V(0, 6 * self.scale, 0)
	return { top, body.Position - V(0, 4 * self.scale, 0), self.anchor }
end

function Helicopter:Destroy()
	self.model:Destroy()
end


function Shared.New(kind: string, options)
	if kind == "crane" then
		return Crane.New(options)
	elseif kind == "magnet" then
		return Crane.New(options, true)
	elseif kind == "helicopter" or kind == "cargoHelicopter" then
		return Helicopter.New(options, kind)
	end
	return require(script.Parent:WaitForChild("FishingHaulThemes")).New(kind, options)
end

return Shared
