--[[
	FishingUnderwater (client only)
	Makes the water around a spot look and sound underwater for the creature's-eye shot:
	blue haze, a cool tint, the surface rippling overhead, drifting specks, muffled sound,
	and bubbles on demand. playSwim() adds the creature's-eye mix: an underwater bed
	and a rush that swells as it darts in. Everything is local and undone by destroy().

	local fx = FishingUnderwater.New(surfacePoint, { character })
	local route = fx:PlanApproach(bobberPosition, distance) -- { from, control, to }
	fx:PlaySwim(duration, beatPeriod)
	fx:Bubbles(position, count)
	fx:Destroy()
]]

local Local = {}
local Shared = {}

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")

local SOUNDS = SoundService -- Underwater, Swim, Bubble

local V = Vector3.new
local TAU = math.pi * 2

local FOG_COLOR = Color3.fromRGB(28, 98, 135)
local FOG_START, FOG_END = 2, 75
local TINT = Color3.fromRGB(170, 222, 240)
local SURFACE_COLOR = Color3.fromRGB(220, 252, 255) -- ripples seen from below
local SURFACE_DRIFT = 1.4 -- studs per second the ripples slide
local MOTE_COUNT = 70
local MOTE_COLOR = Color3.fromRGB(215, 242, 250)
local BUBBLE_COLOR = Color3.fromRGB(230, 252, 255)
local BUBBLE_RISE = 5 -- studs per second
local BUBBLE_LIFE = 1.5

-- Creature's-eye mix. Swim speed (studs/second) is what counts as a full dart.
local SWIM_FADE = 0.3
local SWIM_SPEED = 14

Shared.__index = Shared

function Local.Bezier(p0: Vector3, p1: Vector3, p2: Vector3, s: number): Vector3
	local u = 1 - s
	return p0 * (u * u) + p1 * (2 * u * s) + p2 * (s * s)
end

function Local.MakeSpeck(name: string, size: number, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.one * size
	part.Color = color
	part.Transparency = transparency
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	return part
end

-- The stage's water part for a riverbed hit: a BasePart named "Water" beside the hit part
-- or beside one of its ancestors (stages keep Water and Riverbed in one folder).
function Local.FindWaterPart(hit: Instance): BasePart?
	local node = hit
	while node and node.Parent and node ~= workspace do
		local water = node.Parent:FindFirstChild("Water")
		if water and water:IsA("BasePart") and water ~= hit then
			return water
		end
		node = node.Parent
	end
	return nil
end

function Local.SoundTemplate(name: string): Sound?
	local template = SOUNDS:FindFirstChild(name)
	if template and template:IsA("Sound") then
		return template
	end
	return nil
end

-- 2D copy of a Sounds template. This shot is only the local player's, so the mix stays
-- in their ears instead of out at the bobber where the cast sounds play.
function Local.PlaySound(name: string, volumeScale: number?, pitch: number?): Sound?
	local template = Local.SoundTemplate(name)
	if not template then
		return nil
	end
	local sound = template:Clone()
	sound.Volume = template.Volume * (volumeScale or 1)
	sound.PlaybackSpeed = pitch or 1
	sound.Parent = SoundService
	sound:Play()
	if not sound.Looped then
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	end
	return sound
end

function Shared.New(surface: Vector3, ignore: { Instance }?)
	local self = setmetatable({}, Shared)
	self.instances = {}
	self.motes = {}
	self.bubbleList = {}
	self.ripples = {}
	self.sounds = {}
	self.oneShots = {}
	self.surfaceY = surface.Y
	self.folder = Instance.new("Folder")
	self.folder.Name = "FishingUnderwater"
	self.folder.Parent = workspace

	self.rayParams = RaycastParams.new()
	self.rayParams.FilterType = Enum.RaycastFilterType.Exclude
	self.rayParams.FilterDescendantsInstances = { self.folder, table.unpack(ignore or {}) }

	-- Riverbed below (water parts aren't queryable, so the ray goes through to it).
	local hit = workspace:Raycast(V(surface.X, surface.Y + 1, surface.Z), V(0, -200, 0), self.rayParams)
	self.bedY = if hit then hit.Position.Y else surface.Y - 12
	local water = hit and Local.FindWaterPart(hit.Instance)

	-- Haze, tint and muffled sound.
	self.saved = {
		FogColor = Lighting.FogColor,
		FogStart = Lighting.FogStart,
		FogEnd = Lighting.FogEnd,
		Reverb = SoundService.AmbientReverb,
	}
	Lighting.FogColor = FOG_COLOR
	Lighting.FogStart = FOG_START
	Lighting.FogEnd = FOG_END
	SoundService.AmbientReverb = Enum.ReverbType.UnderWater

	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "FishingUnderwaterTint"
	tint.TintColor = TINT
	tint.Saturation = 0.15
	tint.Contrast = 0.08
	tint.Parent = workspace.CurrentCamera
	table.insert(self.instances, tint)

	-- The surface from below: the water's ripple textures, copied onto its underside.
	if water then
		for _, texture in water:GetChildren() do
			if texture:IsA("Texture") and texture.Face == Enum.NormalId.Top then
				local under = texture:Clone()
				under.Name = "FishingUnderside"
				under.Face = Enum.NormalId.Bottom
				under.Color3 = SURFACE_COLOR
				under.Transparency = math.clamp(texture.Transparency - 0.1, 0, 1)
				under.Parent = water
				table.insert(self.instances, under)
				table.insert(self.ripples, { texture = under, speed = SURFACE_DRIFT * (0.6 + 0.8 * #self.ripples) })
			end
		end
	end

	self.start = os.clock()
	self.connection = RunService.RenderStepped:Connect(function(dt)
		self:_Update(dt)
	end)
	return self
end

-- A clear route for the creature to swim up to the bobber from below: tries a ring of
-- directions and keeps the one with the most open water. It cruises in deep, then rises
-- to strike from just under and short of the bobber. Also scatters specks along it.
function Shared:PlanApproach(bobber: Vector3, distance: number)
	local depth = math.max(self.surfaceY - self.bedY, 2)
	local cruiseY = self.surfaceY - math.clamp(depth * 0.4, 1.2, 8)
	local strikeDrop = math.min(2.4, depth * 0.5)

	local function clearance(a: Vector3, b: Vector3): number
		local hit = workspace:Raycast(a, b - a, self.rayParams)
		return if hit then (hit.Position - a).Magnitude / (b - a).Magnitude else 1
	end

	local best, bestScore = nil, -math.huge
	for _, reach in { distance, distance * 0.6 } do
		local offset = math.random() * TAU
		for i = 0, 11 do
			local angle = offset + i / 12 * TAU
			local out = V(math.cos(angle), 0, math.sin(angle)) -- bobber -> start
			local to = bobber + out * 1.6 - V(0, strikeDrop, 0)
			local from = V(bobber.X, cruiseY, bobber.Z) + out * reach
			local control = V(bobber.X, cruiseY, bobber.Z) + out * reach * 0.35
			local score = clearance(to, control) + clearance(control, from) + clearance(from, bobber - V(0, 1, 0)) + math.random() * 0.05
			if score > bestScore then
				best, bestScore = { from = from, control = control, to = to }, score
			end
		end
		if bestScore >= 3 then
			break
		end
	end

	-- Specks in the water around the route give a sense of speed as it swims past them.
	for _ = 1, MOTE_COUNT do
		local along = Local.Bezier(best.from, best.control, best.to, math.random())
		local offset = V(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 16
		local p = along + offset
		-- Shallow water can put the bed margin above the surface margin; clamp would then error.
		local low = self.bedY + 0.3
		local high = math.max(low, self.surfaceY - 0.4)
		p = V(p.X, math.clamp(p.Y, low, high), p.Z)
		local speck = Local.MakeSpeck("Speck", 0.05 + math.random() * 0.08, MOTE_COLOR, 0.3 + math.random() * 0.4)
		speck.CFrame = CFrame.new(p)
		speck.Parent = self.folder
		table.insert(self.motes, { part = speck, base = p, phase = math.random() * TAU })
	end

	self.route = best
	return best
end

function Shared:_StopSounds()
	self.swim = nil
	for _, sound in self.sounds do
		sound:Destroy()
	end
	for _, sound in self.oneShots do
		sound:Destroy()
	end
	table.clear(self.sounds)
	table.clear(self.oneShots)
end

-- Underwater bed, and a rush that swells with camera speed. `duration` and `beatPeriod`
-- are the same ones passed to FishingCamera:pov, and the beat quickens the same way,
-- so the rush still pulses with the sway.
function Shared:PlaySwim(duration: number, beatPeriod: number)
	self:_StopSounds()
	local bedTemplate = Local.SoundTemplate("Underwater")
	local rushTemplate = Local.SoundTemplate("Swim")
	local bed = Local.PlaySound("Underwater", 0)
	local rush = Local.PlaySound("Swim", 0)
	self.swim = {
		start = os.clock(),
		duration = math.max(duration, 0.2),
		beat = math.max(beatPeriod, 0.2),
		phase = 0,
		speed = 0,
		lastPos = workspace.CurrentCamera.CFrame.Position,
		bed = bed,
		rush = rush,
		bedVolume = if bedTemplate then bedTemplate.Volume else 0,
		rushVolume = if rushTemplate then rushTemplate.Volume else 0,
	}
	if bed then
		table.insert(self.sounds, bed)
	end
	if rush then
		table.insert(self.sounds, rush)
	end
end

-- A few bubbles that wobble up to the surface and pop. `scale` sizes them (default 1).
function Shared:Bubbles(position: Vector3, count: number, scale: number?)
	scale = scale or 1
	for _ = 1, count do
		local size = scale * (0.05 + math.random() * 0.09)
		local bubble = Local.MakeSpeck("Bubble", size, BUBBLE_COLOR, 0.5)
		local start = position + V(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 0.6
		bubble.CFrame = CFrame.new(start)
		bubble.Parent = self.folder
		table.insert(self.bubbleList, {
			part = bubble,
			start = start,
			born = os.clock(),
			rise = BUBBLE_RISE * (0.7 + math.random() * 0.6),
			phase = math.random() * TAU,
		})
	end
	-- One gurgle for the whole puff. Breaths stay quiet; the bite's burst is loud.
	local loud = math.clamp(count / 6 * scale, 0.45, 1.15)
	local sound = Local.PlaySound("Bubble", loud, 0.9 + math.random() * 0.35)
	if sound then
		table.insert(self.oneShots, sound)
	end
end

function Shared:_Update(dt: number)
	local now = os.clock()
	local t = now - self.start

	local swim = self.swim
	if swim then
		local u = math.clamp((now - swim.start) / swim.duration, 0, 1)
		local fade = math.clamp((now - swim.start) / SWIM_FADE, 0, 1)
		local rate = 1 + 0.8 * u -- same quickening as FishingCamera's sway
		swim.phase += dt * (TAU / swim.beat) * rate

		local camera = workspace.CurrentCamera
		local camPos = camera.CFrame.Position
		if dt > 0 then
			local speed = (camPos - swim.lastPos).Magnitude / dt
			swim.speed += (speed - swim.speed) * math.min(1, dt * 4)
		end
		swim.lastPos = camPos
		local speedNorm = math.clamp(swim.speed / SWIM_SPEED, 0, 1)
		local steady = 1 - 0.5 * u

		if swim.bed then
			swim.bed.Volume = swim.bedVolume * fade
		end
		if swim.rush then
			-- A soft swell each way the tail wags, flattening out as it lines up the strike.
			local pulse = 1 + 0.36 * steady * (math.abs(math.sin(swim.phase)) - 0.5)
			swim.rush.Volume = swim.rushVolume * (0.2 + 0.8 * speedNorm) * pulse * fade
			swim.rush.PlaybackSpeed = 0.9 + 0.32 * speedNorm
		end
	end

	for _, ripple in self.ripples do
		ripple.texture.OffsetStudsU += ripple.speed * dt
		ripple.texture.OffsetStudsV += ripple.speed * 0.6 * dt
	end

	local parts, cframes = {}, {}
	for _, mote in self.motes do
		local p = mote.base + V(math.sin(t * 0.6 + mote.phase) * 0.25, t * 0.3, math.cos(t * 0.5 + mote.phase) * 0.25)
		table.insert(parts, mote.part)
		table.insert(cframes, CFrame.new(p))
	end

	for i = #self.bubbleList, 1, -1 do
		local b = self.bubbleList[i]
		local age = now - b.born
		local y = b.start.Y + b.rise * age
		if age >= BUBBLE_LIFE or y >= self.surfaceY - 0.1 then
			b.part:Destroy()
			table.remove(self.bubbleList, i)
		else
			local wobble = math.sin(age * 9 + b.phase) * 0.15
			table.insert(parts, b.part)
			table.insert(cframes, CFrame.new(b.start.X + wobble, y, b.start.Z + math.cos(age * 7 + b.phase) * 0.15))
			b.part.Transparency = 0.5 + 0.5 * (age / BUBBLE_LIFE) ^ 2
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Shared:Destroy()
	if self.connection then
		self.connection:Disconnect()
		self.connection = nil
	end
	self:_StopSounds()
	if self.saved then
		Lighting.FogColor = self.saved.FogColor
		Lighting.FogStart = self.saved.FogStart
		Lighting.FogEnd = self.saved.FogEnd
		SoundService.AmbientReverb = self.saved.Reverb
		self.saved = nil
	end
	for _, instance in self.instances do
		instance:Destroy()
	end
	self.instances = {}
	self.folder:Destroy()
	self.motes, self.bubbleList, self.ripples = {}, {}, {}
end

task.spawn(function()
	local list = {}
	for _, name in { "Underwater", "Swim", "Bubble" } do
		local sound = SOUNDS:FindFirstChild(name)
		if sound then
			table.insert(list, sound)
		end
	end
	if #list > 0 then
		ContentProvider:PreloadAsync(list)
	end
end)

return Shared
