--[[
	FishingHaulThemes (client only)
	Themed captures, made through FishingHaulMachines.New for the styles in Configs.HaulStyles:
		vacuum    a vacuum cart rolls up and sucks the catch up its hose into a glass tank
		ufo       a flying saucer's tractor beam floats it up out of the water

	Same interface as the crane and helicopter (hook, anchor, hookAt, lowerAt, Update(t, dt),
	Points(), Destroy()), plus what FishingCast reads once the catch is captured (t >= hookAt):
		machine.rest    { center, up?, yaw?, roll? }: hold it there (the middle of its box),
		                side-on to the camera, instead of hanging it by the mouth
		machine.hidden  true while it's out of sight (inside the vacuum's hose)
		machine.thrash  how hard it fights while it's held

	Props are built here from blocks: Studs on the solid parts, plain on thin details, no Neon.
]]

local Local = {}
local Shared = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

-- Prop models built in Studio in the crane/helicopter style (chunky Studs blocks in flat
-- colours), each with WorldPivot at its origin and sub-models for its moving groups.
local PROPS = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Models"):WaitForChild("HaulProps")

local SOUNDS = SoundService
local V = Vector3.new
local C = Color3.fromRGB
local CYLINDER = Enum.PartType.Cylinder
local BALL = Enum.PartType.Ball
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder's axis is X; this stands it up
local WATER = C(150, 205, 235)

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------
function Local.Smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- 0 -> 1 over span = { start, duration }: linear, and eased.
function Local.Raw(t: number, span): number
	return math.clamp((t - span[1]) / span[2], 0, 1)
end

function Local.Progress(t: number, span): number
	return Local.Smooth(Local.Raw(t, span))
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

function Local.Cubic(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, s: number): Vector3
	local u = 1 - s
	return p0 * (u * u * u) + p1 * (3 * u * u * s) + p2 * (3 * u * s * s) + p3 * (s * s * s)
end

function Local.MaxDim(size: Vector3): number
	return math.max(size.X, size.Y, size.Z)
end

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

-- Eases a looping sound toward a volume (a fraction of its template's) and pitch.
function Local.Drive(sound: Sound?, name: string, volume: number, pitch: number?, dt: number)
	if not sound then
		return
	end
	local template = SOUNDS:FindFirstChild(name)
	local base = if template and template:IsA("Sound") then template.Volume else 0.5
	sound.Volume = Local.Lerp(sound.Volume, base * volume, math.min(dt * 3, 1))
	if pitch then
		sound.PlaybackSpeed = pitch
	end
end

-- An invisible anchored part to play sounds from.
function Local.Emitter(parent: Instance, at: Vector3): BasePart
	local p = Instance.new("Part")
	p.Name = "SoundEmitter"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one
	p.CFrame = CFrame.new(at)
	p.Parent = parent
	return p
end

function Local.NewPart(size: Vector3, color: Color3, opts): BasePart
	local o = opts or {}
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if o.shape then
		p.Shape = o.shape
	end
	p.Size = size
	p.Color = color
	p.Material = o.material or Enum.Material.Plastic
	if o.transparency then
		p.Transparency = o.transparency
		p.CastShadow = false
	end
	if not o.plain and p.Material == Enum.Material.Plastic and math.min(size.X, size.Y, size.Z) >= 0.8 then
		p.MaterialVariant = "Studs"
	end
	return p
end

-- Painted text on one face of a part (a name plate).
function Local.Label(part: BasePart, face: Enum.NormalId, text: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 1
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
end

------------------------------------------------------------------------
-- Rig: blocks grouped by name, each posed at a rest CFrame in its group's frame, moved
-- together with BulkMoveTo.
------------------------------------------------------------------------
local Rig = {}
Rig.__index = Rig

function Rig.New(name: string)
	local model = Instance.new("Model")
	model.Name = name
	return setmetatable({ model = model, parts = {}, rests = {}, groups = {} }, Rig)
end

function Rig:Add(group: string, size: Vector3, rest: CFrame, color: Color3, opts): BasePart
	local p = Local.NewPart(size, color, opts)
	p.CFrame = rest
	p.Parent = self.model
	table.insert(self.parts, p)
	table.insert(self.rests, rest)
	table.insert(self.groups, group)
	return p
end

-- A rig from a prop model: each part's group is the name of the model's child it sits under.
function Rig.FromModel(model: Model)
	local rig = setmetatable({ model = model, parts = {}, rests = {}, groups = {} }, Rig)
	local pivot = model:GetPivot()
	for _, child in model:GetChildren() do
		for _, p in (if child:IsA("BasePart") then { child } else child:GetDescendants()) do
			if p:IsA("BasePart") then
				table.insert(rig.parts, p)
				table.insert(rig.rests, pivot:ToObjectSpace(p.CFrame))
				table.insert(rig.groups, child.Name)
			end
		end
	end
	return rig
end

-- Adds every part under `container` (posed relative to the origin) to `group`, and parents it
-- into this rig's model.
function Rig:Adopt(container: Instance, group: string)
	for _, p in container:GetDescendants() do
		if p:IsA("BasePart") then
			table.insert(self.parts, p)
			table.insert(self.rests, p.CFrame)
			table.insert(self.groups, group)
		end
	end
	container.Parent = self.model
end

-- frames: group name -> CFrame. Groups not given stay where they are.
function Rig:Move(frames: { [string]: CFrame })
	local parts, cframes = {}, {}
	for i, p in self.parts do
		local f = frames[self.groups[i]]
		if f then
			table.insert(parts, p)
			table.insert(cframes, f * self.rests[i])
		end
	end
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

------------------------------------------------------------------------
-- Fx: short-lived blocks (spray, steam, lava, sparkles) that fly, grow and fade.
------------------------------------------------------------------------
local Fx = {}
Fx.__index = Fx

function Fx.New(parent: Instance)
	return setmetatable({ items = {}, parent = parent }, Fx)
end

-- opts: gravity (studs/s^2 down, default 30), grow (size multiple by the end), alpha (start
-- transparency), spin (radians/s), drag (0..1 per second), onWater = { y, fn } called once it
-- falls through that height.
function Fx:Spawn(size: number, color: Color3, pos: Vector3, vel: Vector3, life: number, opts)
	local o = opts or {}
	local p = Local.NewPart(Vector3.one * size, color, { plain = true })
	p.CastShadow = false
	p.Transparency = o.alpha or 0
	p.CFrame = CFrame.new(pos)
	p.Parent = self.parent
	table.insert(self.items, {
		part = p,
		pos = pos,
		vel = vel,
		age = 0,
		life = life,
		size = size,
		grow = o.grow or 1,
		alpha = o.alpha or 0,
		gravity = o.gravity or 30,
		spin = o.spin or 0,
		axis = V(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5),
		drag = o.drag or 0,
		onWater = o.onWater,
	})
end

function Fx:Update(dt: number)
	local items = self.items
	for i = #items, 1, -1 do
		local it = items[i]
		it.age += dt
		local a = it.age / it.life
		if a >= 1 then
			it.part:Destroy()
			table.remove(items, i)
		else
			it.vel -= V(0, it.gravity * dt, 0)
			if it.drag > 0 then
				it.vel *= math.max(0, 1 - it.drag * dt)
			end
			it.pos += it.vel * dt
			if it.onWater and it.vel.Y < 0 and it.pos.Y < it.onWater.y then
				it.onWater.fn(it.pos)
				it.part:Destroy()
				table.remove(items, i)
				continue
			end
			local axis = if it.axis.Magnitude > 1e-3 then it.axis.Unit else Vector3.yAxis
			it.part.Size = Vector3.one * (it.size * Local.Lerp(1, it.grow, a))
			it.part.CFrame = CFrame.new(it.pos) * CFrame.fromAxisAngle(axis, it.spin * it.age)
			it.part.Transparency = Local.Lerp(it.alpha, 1, a * a)
		end
	end
end

function Fx:Destroy()
	for _, it in self.items do
		it.part:Destroy()
	end
	table.clear(self.items)
end

------------------------------------------------------------------------
-- Vacuum: a yellow vacuum cart rolls in beside the player, swings its hose out over the
-- water and sucks the catch up into the nozzle; a bulge runs down the hose and it plops into
-- the glass tank on the cart, where it bobs in green goo.
------------------------------------------------------------------------
local Vacuum = {}
Vacuum.__index = Vacuum

local HOSE_SEGMENTS = 28

function Vacuum.New(o)
	local self = setmetatable({}, Vacuum)
	self.o = o
	self.timing = o.timing
	self.hookAt = o.timing.hookAt
	self.lowerAt = o.timing.lowerAt
	self.t = 0
	local size = o.size or V(4, 3, 2)
	self.size = size

	-- The vacuum truck (Assets.Models.HaulProps.VacuumCart) is scaled so its tank fits the catch
	-- turning inside it; vs = studs per voxel.
	local cartModel = PROPS:WaitForChild("VacuumCart"):Clone()
	local nozzleModel = PROPS:WaitForChild("VacuumNozzle"):Clone()
	local r = math.sqrt(size.X * size.X + size.Z * size.Z) * 0.5 + 0.3
	-- The tank is a glass capsule lying along the truck: the catch lies along it, side-on.
	local tankR = cartModel:GetAttribute("TankRadius") or 7
	local tankL = cartModel:GetAttribute("TankLength") or 22
	local vs = math.max(size.X * 1.08 / tankL, math.max(size.Y, size.Z) * 1.1 / (2 * tankR))
	local s = vs * 4 -- the old "cart size" unit, for the hose and effects
	self.r, self.s, self.vs = r, s, vs

	local forward = Local.Flat(o.frame.LookVector)
	local right = forward:Cross(Vector3.yAxis)
	local park = o.frame.Position + right * (o.side * ((cartModel:GetAttribute("HalfWidth") or 12) * vs + 3)) + forward * 0.5
	park = V(park.X, o.groundY, park.Z)
	self.parked = CFrame.lookAt(park, park + forward)
	self.travel = 18
	self.start = self.parked - forward * self.travel
	self.forward = forward

	cartModel:ScaleTo(vs)
	cartModel:PivotTo(CFrame.new())
	nozzleModel:ScaleTo(vs)
	nozzleModel:PivotTo(CFrame.new())
	local nozzleTop = (nozzleModel:GetAttribute("Top") or 11.5) * vs
	for _, child in nozzleModel:GetChildren() do
		child.Parent = cartModel -- the "Nozzle" group, posed about its mouth
	end
	nozzleModel:Destroy()
	cartModel.Name = "VacuumCart"
	local rig = Rig.FromModel(cartModel)
	self.rig = rig
	local function at(name: string): Vector3
		local v = cartModel:GetAttribute(name)
		return (if typeof(v) == "Vector3" then v else Vector3.zero) * vs
	end
	self.wheelR = 4 * vs
	self.wheels = {}
	for i = 1, 4 do
		local wheel = cartModel:FindFirstChild("Wheel" .. i)
		local axle = wheel and wheel:GetAttribute("Axle")
		if typeof(axle) == "Vector3" then
			table.insert(self.wheels, { group = wheel.Name, at = CFrame.new(axle * vs) })
		end
	end
	self.gauges = {}
	for _, name in { "NeedleL", "NeedleR" } do
		local needle = cartModel:FindFirstChild(name)
		local pivot = needle and needle:GetAttribute("At")
		if typeof(pivot) == "Vector3" then
			table.insert(self.gauges, { group = name, at = CFrame.new(pivot * vs) })
		end
	end
	self.tankCenter = CFrame.new(at("TankCenter")) -- middle of the capsule tank
	self.tankR, self.tankL = tankR * vs, tankL * vs
	self.port = at("Port")
	self.restNozzle = CFrame.new(at("NozzleRest")) -- parked on top of the motor drum
	self.exhaust = CFrame.new(at("Exhaust"))
	self.height = (cartModel:GetAttribute("Height") or 28) * vs
	self.nozzleTop = nozzleTop

	-- The hose: corrugated (alternating wide dark and narrow light rings), laid along a curve
	-- every frame.
	self.hose = {}
	for i = 1, HOSE_SEGMENTS do
		local wide = i % 2 == 1
		local seg = Local.NewPart(V(1, 1, 1), if wide then C(66, 70, 78) else C(104, 108, 118), { shape = CYLINDER, plain = true })
		seg.Parent = rig.model
		table.insert(self.hose, { part = seg, d = (if wide then 3.4 else 2.9) * vs })
	end

	rig.model.Parent = workspace
	self.fx = Fx.New(rig.model)
	self.emitter = Local.Emitter(rig.model, o.spot)
	self.whine = Local.LoopSound("Flight", self.emitter, 2.2)
	self.motor = Local.LoopSound("CraneEngine", self.emitter, 1.6)
	self.nextSpray, self.nextRipple, self.nextPuff, self.nextBubble = 0, 0, 0, 0
	self.needle = 0
	self:Update(0, 0)
	return self
end

function Vacuum:Update(t: number, dt: number)
	self.t = t
	local tm, o, s = self.timing, self.o, self.s
	local arrivedAt = tm.arrive[1] + tm.arrive[2]
	local cart = self.start:Lerp(self.parked, Local.Progress(t, tm.arrive))
	-- Rocks as it brakes.
	local brake = math.clamp((t - arrivedAt + 0.15) / 0.5, 0, 1)
	cart *= CFrame.Angles(-math.sin(brake * math.pi) * math.rad(3), 0, 0)
	local suckEnd = tm.suck[1] + tm.suck[2]
	local liftEnd = tm.lift[1] + tm.lift[2]
	local sucking = t >= tm.hookAt and t < suckEnd

	-- Nozzle: parked on the motor, swung out over the water, back again once it's in the tank.
	local rest = cart * self.restNozzle
	local aimMouth = o.spot + V(0, self.size.Y * 0.6 + 3.2, 0)
	local out = Local.Progress(t, tm.aim) * (1 - Local.Progress(t, { liftEnd + 0.4, 1.1 }))
	local mouth = Local.Bezier(rest.Position, (rest.Position + aimMouth) / 2 + V(0, 5 * s, 0), aimMouth, out)
	if sucking then
		mouth += V(math.sin(t * 61) * 0.06, -0.4 * Local.Progress(t, { tm.hookAt, 0.4 }), math.cos(t * 53) * 0.06)
	end
	local nozzle = CFrame.new(mouth) * (cart - cart.Position)
	local frames = { Cart = cart, Nozzle = nozzle }
	-- Wheels: voxel discs only look right square to the grid, so they ride along unturned.
	for _, w in self.wheels do
		frames[w.group] = cart
	end
	-- Gauge needles swing up to the red while it sucks.
	local power = if sucking then 1 elseif out > 0.9 and t < liftEnd then 0.35 else 0
	self.needle += (power - self.needle) * math.min(dt * 4, 1)
	local angle = Local.Lerp(-1.1, 1.15, self.needle) + math.sin(t * 43) * 0.07 * self.needle
	for _, g in self.gauges do
		frames[g.group] = cart * g.at * CFrame.Angles(angle, 0, 0) * g.at:Inverse()
	end
	self.rig:Move(frames)
	self.mouth = mouth
	self.cart = cart

	-- Hose from the tank's port up and over to the top of the nozzle; a bulge runs down it
	-- while the catch travels to the tank.
	local p0 = (cart * CFrame.new(self.port)).Position
	local p3 = mouth + V(0, self.nozzleTop, 0)
	local p1 = p0 + V(0, 3.5 * s, 0)
	local p2 = p3 + V(0, 3 * s, 0)
	local bulgeAt = nil
	if t >= suckEnd and t < liftEnd then
		bulgeAt = HOSE_SEGMENTS * (1 - Local.Raw(t, { suckEnd, liftEnd - suckEnd }))
	end
	local prev = p0
	for i, seg in self.hose do
		local p = Local.Cubic(p0, p1, p2, p3, i / HOSE_SEGMENTS)
		local len = (p - prev).Magnitude
		local d = seg.d
		if bulgeAt then
			d *= 1 + 1.4 * math.exp(-((i - bulgeAt) / 2.2) ^ 2)
		end
		seg.part.Size = V(len + 0.05, d, d)
		seg.part.CFrame = CFrame.lookAt((p + prev) / 2, p) * CFrame.Angles(0, math.pi / 2, 0)
		prev = p
	end

	-- The catch: lifts out of the water, spinning and stretching toward the nozzle, vanishes
	-- into it, and plops into the tank.
	if t >= tm.hookAt then
		local size = self.size
		if t < suckEnd then
			local u = Local.Raw(t, tm.suck) ^ 2.2
			local from = o.spot - V(0, o.depth, 0)
			local to = mouth - V(0, size.Y * 0.3, 0)
			local center = from:Lerp(to, u) + V(math.sin(t * 9) * 0.4, 0, math.cos(t * 7) * 0.4) * (1 - u)
			self.rest = { center = center, yaw = (t - tm.hookAt) * (4 + 10 * u), roll = math.sin(t * 11) * 0.35 }
			self.hidden = false
			self.thrash = 1.3
		elseif t < liftEnd then
			if not self.popped then
				self.popped = true
				Local.OneShot("Bubble", self.emitter, 1, 0.55)
				Local.OneShot("Cast", self.emitter, 0.8, 1.5)
				for _ = 1, 10 do
					local a = math.random() * math.pi * 2
					self.fx:Spawn(0.35, WATER, mouth, V(math.cos(a) * 6, 2 + math.random() * 4, math.sin(a) * 6), 0.5, { gravity = 25 })
				end
			end
			self.hidden = true
		else
			if not self.plopped then
				self.plopped = true
				Local.OneShot("Land", self.emitter, 1, 1.35)
				Local.OneShot("Bubble", self.emitter, 1, 0.9)
				local gooTop = (cart * self.tankCenter * CFrame.new(0, -self.tankR * 0.5, 0)).Position
				for _ = 1, 12 do
					local a = math.random() * math.pi * 2
					self.fx:Spawn(0.3, C(150, 224, 140), gooTop, V(math.cos(a) * 3, 5 + math.random() * 3, math.sin(a) * 3), 0.6, { gravity = 30 })
				end
			end
			self.hidden = false
			local tank = cart * self.tankCenter
			local bob = math.sin(t * 1.7) * 0.15
			self.rest = {
				center = (tank * CFrame.new(0, bob, 0)).Position,
				up = tank.UpVector,
				yaw = math.sin(t * 0.6) * 0.12,
			}
			self.thrash = 0.35
		end
		local center = if self.rest then self.rest.center else mouth
		self.hook, self.anchor = center, center + V(0, 2, 0)
	else
		self.hook, self.anchor = o.spot - V(0, o.depth, 0), o.spot
	end

	-- Spray swirling up into the nozzle, and the water rippling under it.
	if sucking and t >= self.nextSpray then
		self.nextSpray = t + 0.025
		local a = math.random() * math.pi * 2
		local rr = 1 + math.random() * 2.5
		local from = o.spot + V(math.cos(a) * rr, 0.1, math.sin(a) * rr)
		self.fx:Spawn(0.22 + math.random() * 0.15, if math.random() < 0.5 then WATER else Color3.new(1, 1, 1), from, (mouth - from) / 0.45, 0.45, { gravity = 0 })
	end
	if sucking and t >= self.nextRipple then
		self.nextRipple = t + 0.22
		o.splash(o.spot, 0.55)
	end
	-- Exhaust puffs while the motor runs; bubbles in the goo once something's in the tank.
	if t >= tm.arrive[1] and t < liftEnd + 1.5 and t >= self.nextPuff then
		self.nextPuff = t + (if sucking then 0.09 else 0.2)
		local at = (cart * self.exhaust).Position
		self.fx:Spawn(0.35 * s, if math.random() < 0.5 then C(110, 110, 118) else C(150, 150, 158), at, V((math.random() - 0.5) * 1.5, 3 + math.random() * 2, 0) - self.forward * 1.5, 1.1, { gravity = -1, grow = 2.4, alpha = 0.3, spin = 1.5 })
	end
	if t >= liftEnd and t >= self.nextBubble then
		self.nextBubble = t + 0.16
		local a = math.random() * math.pi * 2
		local at = (cart * self.tankCenter * CFrame.new(math.cos(a) * self.tankR * 0.5, -self.tankR * 0.7, (math.random() - 0.5) * self.tankL * 0.8)).Position
		self.fx:Spawn(0.18 + math.random() * 0.15, C(190, 250, 170), at, V(0, 1.6 + math.random(), 0), 1.0, { gravity = 0, alpha = 0.25 })
	end
	self.fx:Update(dt)

	Local.Drive(self.whine, "Flight", if sucking then 0.9 elseif t >= suckEnd and t < liftEnd then 0.45 elseif out > 0.9 then 0.25 else 0, 2 + (if sucking then 0.6 * Local.Raw(t, tm.suck) else 0), dt)
	Local.Drive(self.motor, "CraneEngine", if t >= tm.arrive[1] and t < liftEnd + 1.5 then 0.35 else 0, 1.6, dt)
end

function Vacuum:Points(): { Vector3 }
	if self.t < self.timing.arrive[1] + self.timing.arrive[2] * 0.5 then
		return {}
	end
	local cart = self.cart or self.parked
	return { cart.Position, (cart * CFrame.new(0, self.height, 0)).Position, self.mouth }
end

function Vacuum:Destroy()
	self.fx:Destroy()
	self.rig.model:Destroy()
end

------------------------------------------------------------------------
-- UFO: a silver saucer (glass dome, a little green pilot, chasing rim lights) swoops in,
-- hovers over the catch, and its tractor beam floats it up out of the water, slowly turning,
-- to hang under the saucer.
------------------------------------------------------------------------
local Ufo = {}
Ufo.__index = Ufo

local UFO_LIGHTS = 12
local BEAM_RINGS = 6
local BEAM_SLICES = 7

function Ufo.New(o)
	local self = setmetatable({}, Ufo)
	self.o = o
	self.timing = o.timing
	self.hookAt = o.timing.hookAt
	self.lowerAt = o.timing.lowerAt
	self.t = 0
	self.spin = 0
	local size = o.size or V(4, 3, 2)
	self.size = size
	local R = math.max(Local.MaxDim(size) * 0.55, 6.5)
	self.R = R

	local forward = Local.Flat(o.frame.LookVector)
	local across = forward:Cross(Vector3.yAxis)
	self.forward = forward
	self.hover = o.spot - forward * 0.5 + V(0, size.Y + 10 + R * 0.6, 0)
	self.start = o.spot + forward * 110 - across * (o.side * 50) + V(0, 70, 0)
	self.control = o.spot + forward * 25 + V(0, self.hover.Y - o.spot.Y + 18, 0)

	-- The saucer: the prop model (Body spins with the rim lights, Hull holds the landing legs,
	-- Dome the glass and the pilot), scaled so its rim radius is R.
	local model = PROPS:WaitForChild("Ufo"):Clone()
	local radius = model:GetAttribute("Radius") or 20
	local scale = R / radius
	model:ScaleTo(scale)
	model:PivotTo(CFrame.new())
	self.bellyY = (model:GetAttribute("Belly") or -6.5) * scale
	self.topY = (model:GetAttribute("Top") or 19) * scale
	local rig = Rig.FromModel(model)
	self.rig = rig
	self.lights = {}
	for _, p in rig.parts do
		if p.Name == "Light" then
			table.insert(self.lights, p)
		end
	end
	-- Beam: a cone of soft slices widening down to the water, a thin core, and rings that
	-- travel up it.
	local beamColor = C(196, 255, 186)
	self.beamWidth = math.max(size.X, size.Z) * 0.3 + 1.2
	self.beamTop = R * 0.24
	self.slices = {}
	for _ = 1, BEAM_SLICES do
		local p = Local.NewPart(V(1, 1, 1), beamColor, { shape = CYLINDER, transparency = 1, material = Enum.Material.SmoothPlastic, plain = true })
		p.Parent = rig.model
		table.insert(self.slices, p)
	end
	self.core = Local.NewPart(V(1, 1, 1), C(236, 255, 228), { shape = CYLINDER, transparency = 1, material = Enum.Material.SmoothPlastic, plain = true })
	self.core.Parent = rig.model
	self.rings = {}
	for _ = 1, BEAM_RINGS do
		local ring = Local.NewPart(V(0.25, 1, 1), beamColor, { shape = CYLINDER, transparency = 1, material = Enum.Material.SmoothPlastic, plain = true })
		ring.Parent = rig.model
		table.insert(self.rings, ring)
	end
	rig.model.Parent = workspace

	self.fx = Fx.New(rig.model)
	self.emitter = Local.Emitter(rig.model, self.start)
	self.hum = Local.LoopSound("Flight", self.emitter, 0.3)
	self.beamSound = Local.LoopSound("Winch", self.emitter, 2.4)
	self.nextDrop, self.nextRipple = 0, 0
	self.hook, self.anchor = o.spot - V(0, o.depth, 0), o.spot
	self:Update(0, 0)
	return self
end

-- The pilot looks at this player's camera (flat), so it's seen face-on in the side shot.
function Ufo:_facing(): Vector3
	local camera = workspace.CurrentCamera
	local to = if camera and self.lastPos then Local.Flat(camera.CFrame.Position - self.lastPos) else -self.forward
	self.face = if self.face then Local.Flat(self.face:Lerp(to, 0.1)) else to
	return self.face
end

function Ufo:Update(t: number, dt: number)
	self.t = t
	local tm, o = self.timing, self.o
	local arrivedAt = tm.arrive[1] + tm.arrive[2]

	local pos = if t < arrivedAt then Local.Bezier(self.start, self.control, self.hover, Local.Progress(t, tm.arrive)) else self.hover
	local settle = math.clamp((t - arrivedAt + 0.8) / 1.0, 0, 1)
	pos += V(math.sin(t * 1.7) * 0.3, math.sin(t * 2.3) * 0.4, math.cos(t * 1.3) * 0.3) * settle
	-- Banks into its flight, levels out to hover.
	local velocity = if self.lastPos and dt > 0 then (pos - self.lastPos) / dt else Vector3.zero
	self.lastPos = pos
	local flat = V(velocity.X, 0, velocity.Z)
	local tilt = CFrame.identity
	if flat.Magnitude > 1 then
		local axis = flat.Unit:Cross(Vector3.yAxis)
		tilt = CFrame.fromAxisAngle(axis, -math.clamp(flat.Magnitude * 0.006, 0, 0.35))
	end
	local wobble = CFrame.Angles(math.sin(t * 1.9) * 0.04, 0, math.cos(t * 1.6) * 0.04)
	self.spin += dt * (if t < arrivedAt then 4 else 2.2)
	local base = CFrame.new(pos) * tilt * wobble
	self.rig:Move({ Body = base * CFrame.Angles(0, self.spin, 0), Hull = base, Dome = base * CFrame.lookAt(Vector3.zero, self:_facing()) })
	self.base = base
	self.emitter.CFrame = base

	-- Rim lights chase round.
	local palette = { C(255, 96, 96), C(255, 214, 72), C(96, 206, 255) }
	for i, light in self.lights do
		light.Color = palette[(i + math.floor(t * 8)) % #palette + 1]
	end

	-- Tractor beam from the belly down to the water.
	local beamOn = Local.Progress(t, tm.beam)
	local belly = (base * CFrame.new(0, self.bellyY - 0.2, 0)).Position
	local surface = o.spot.Y
	local length = math.max(belly.Y - surface + 0.5, 1)
	local mid = V(belly.X, belly.Y - length / 2, belly.Z)
	local w = self.beamWidth
	local n = #self.slices
	for i, slice in self.slices do
		-- i = 1 at the belly, widening toward the water.
		local radius = Local.Lerp(self.beamTop, w, (i - 0.5) / n)
		slice.Size = V(length / n + 0.02, radius * 2, radius * 2)
		slice.CFrame = CFrame.new(V(belly.X, belly.Y - length * (i - 0.5) / n, belly.Z)) * UPRIGHT
		slice.Transparency = Local.Lerp(1, 0.8, beamOn)
	end
	self.core.Size = V(length, w * 0.7, w * 0.7)
	self.core.CFrame = CFrame.new(mid) * UPRIGHT
	self.core.Transparency = Local.Lerp(1, 0.88, beamOn)
	for i, ring in self.rings do
		local f = ((t * 0.8 + i / BEAM_RINGS) % 1)
		local radius = Local.Lerp(w, self.beamTop, f) * 1.06
		ring.Size = V(0.25, radius * 2, radius * 2)
		ring.CFrame = CFrame.new(V(belly.X, surface + length * f, belly.Z)) * UPRIGHT
		ring.Transparency = Local.Lerp(1, 0.45 + 0.5 * f, beamOn)
	end

	-- The catch floats up the beam, turning.
	if t >= tm.hookAt then
		local size = self.size
		local top = belly - V(0, size.Y / 2 + 1.4, 0)
		local u = Local.Progress(t, tm.lift)
		local center = (o.spot - V(0, o.depth, 0)):Lerp(top, u)
		center += V(0, math.sin(t * 1.4) * 0.25 * u, 0)
		self.rest = {
			center = center,
			yaw = (t - tm.hookAt) * 0.9,
			roll = math.sin(t * 1.3) * 0.12,
		}
		self.thrash = Local.Lerp(0.8, 0.2, u)
		self.hook, self.anchor = center, center + V(0, 2, 0)
	end

	-- Water rippling and droplets rising in the beam.
	if beamOn > 0.5 then
		if t >= self.nextRipple then
			self.nextRipple = t + 0.35
			o.splash(o.spot, 0.6)
		end
		if t >= self.nextDrop then
			self.nextDrop = t + 0.06
			local a = math.random() * math.pi * 2
			local rr = math.random() * w * 0.8
			self.fx:Spawn(0.25, if math.random() < 0.5 then C(220, 255, 210) else Color3.new(1, 1, 1), V(o.spot.X + math.cos(a) * rr, surface, o.spot.Z + math.sin(a) * rr), V(0, 5 + math.random() * 3, 0), 2.2, { gravity = 0, spin = 2 })
		end
	end
	self.fx:Update(dt)

	local near = 1 - math.clamp(((pos - o.spot).Magnitude - 30) / 70, 0, 1)
	Local.Drive(self.hum, "Flight", 0.8 * near, 0.28 + 0.05 * math.sin(t * 6), dt)
	Local.Drive(self.beamSound, "Winch", 0.4 * beamOn, 2.4, dt)
	if not self.zapped and t >= tm.hookAt then
		self.zapped = true
		Local.OneShot("Bubble", self.emitter, 1, 0.45)
	end
end

function Ufo:Points(): { Vector3 }
	if not self.base or self.t < self.timing.arrive[1] + self.timing.arrive[2] * 0.6 then
		return {}
	end
	local R = self.R
	return {
		(self.base * CFrame.new(R, self.topY + 3, 0)).Position,
		(self.base * CFrame.new(-R, self.bellyY - 1, 0)).Position,
	}
end

function Ufo:Destroy()
	self.fx:Destroy()
	self.rig.model:Destroy()
end

------------------------------------------------------------------------

local KINDS = {
	vacuum = Vacuum,
	ufo = Ufo,
}

function Shared.New(kind: string, options)
	local class = KINDS[kind]
	return if class then class.New(options) else nil
end

return Shared
