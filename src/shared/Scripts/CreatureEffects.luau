local Shared = {}

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local TAU = 2 * math.pi
local GLOW_INTERVAL = 1 / 24

type Appearance = { color: Color3, size: Vector3, transparency: number }
type Glow = {
	part: BasePart,
	phase: number,
	dark: Color3,
	bright: Color3,
	speed: number,
	transparency: number,
	fade: number,
}
type Orbit = { index: number, center: CFrame, inverse: CFrame }
type Float = { index: number, phase: number, lift: Vector3 }
type Flow = { index: number, part: BasePart, phase: number, travel: Vector3 }
type Effects = {
	glows: { Glow },
	orbits: { Orbit },
	floats: { Float },
	flows: { Flow },
	nextGlow: number,
	animateGlowColor: boolean,
}

-- A rebind can see a model with effects already applied, so retain its original look.
local appearances: { [BasePart]: Appearance } = setmetatable({}, { __mode = "k" })

local function appearanceOf(part: BasePart): Appearance
	local appearance = appearances[part]
	if not appearance then
		appearance = { color = part.Color, size = part.Size, transparency = part.Transparency }
		appearances[part] = appearance
	end
	return appearance
end

local function addGlow(effects: Effects, part: BasePart, phase: number, speed: number, fade: number)
	local appearance = appearanceOf(part)
	part.Material = Enum.Material.Neon
	table.insert(effects.glows, {
		part = part,
		phase = phase,
		dark = appearance.color:Lerp(BLACK, 0.42),
		bright = appearance.color:Lerp(WHITE, 0.4),
		speed = speed,
		transparency = appearance.transparency,
		fade = fade,
	})
end

function Shared.Bind(model: Model, id: string, frame: CFrame, parts: { BasePart }, rests: { CFrame }): Effects?
	if id ~= "VoidScorpion" and id ~= "TempleTurtle" then
		return nil
	end
	local effects: Effects = {
		glows = {},
		orbits = {},
		floats = {},
		flows = {},
		nextGlow = 0,
		animateGlowColor = model:GetAttribute("Mutation") ~= "Rainbow",
	}
	local scale = model:GetScale()
	local crest = model:FindFirstChild("Crest")
	local vortexCore = crest and crest:FindFirstChild("galaxy")
	local orbit = if vortexCore and vortexCore:IsA("BasePart")
		then CFrame.new(frame:PointToObjectSpace(vortexCore.Position))
		else nil
	local bits = model:FindFirstChild("Bits")
	local body = model:FindFirstChild("Body")

	for index, part in parts do
		local rest = rests[index]
		local p = rest.Position / scale
		local name = part.Name
		if id == "VoidScorpion" then
			if part.Parent == crest and name:sub(1, 6) == "vortex" and orbit then
				local center = rest:ToObjectSpace(orbit)
				table.insert(effects.orbits, { index = index, center = center, inverse = center:Inverse() })
				addGlow(effects, part, p.X * 1.3 + p.Y, 3.1, 0.12)
			elseif name == "glyph" then
				addGlow(effects, part, -p.X * 0.9, 2.8, 0.16)
			elseif name == "star" then
				addGlow(effects, part, p.X * 3.7 + p.Y * 1.8 + p.Z * 2.5, 5.4, 0.6)
			elseif part.Parent == bits then
				local size = math.max(part.Size.X, part.Size.Y, part.Size.Z)
				table.insert(effects.floats, {
					index = index,
					phase = p.X * 1.6 + p.Z * 1.3,
					lift = rest:VectorToObjectSpace(Vector3.yAxis * size * 0.55),
				})
			end
		elseif name == "crystal" or name == "crystalLight" then
			addGlow(effects, part, -p.X * 0.7 + p.Z * 0.3, 2.4, 0.12)
		elseif part.Parent == body and name == "waterLight" then
			local size = appearanceOf(part).size
			local vertical = size.Y > size.Z
			local axis = if vertical then Vector3.yAxis else Vector3.zAxis
			local length = if vertical then size.Y else size.Z
			local travel = axis * length * 0.72
			part.Size = size - travel
			table.insert(effects.flows, { index = index, part = part, phase = p.X * 0.12, travel = travel })
		end
	end
	return effects
end

-- Apply local offsets after the creature is posed so effects follow moving limbs.
function Shared.Step(effects: Effects, frames: { CFrame }, time: number)
	if time >= effects.nextGlow then
		effects.nextGlow = time + GLOW_INTERVAL
		for _,glow in effects.glows do
			local pulse = 0.5 + 0.5 * math.sin(time * glow.speed + glow.phase)
			if effects.animateGlowColor then
				glow.part.Color = glow.dark:Lerp(glow.bright, pulse)
			end
			glow.part.Transparency = glow.transparency + (1 - glow.transparency) * glow.fade * (1 - pulse)
		end
	end
	local spin = CFrame.Angles(0, 0, (time * 1.15) % TAU)
	for _,orbit in effects.orbits do
		frames[orbit.index] *= orbit.center * spin * orbit.inverse
	end
	for _,float in effects.floats do
		local phase = time * 2 + float.phase
		frames[float.index] *= CFrame.new(float.lift * math.sin(phase))
			* CFrame.Angles(0, math.sin(phase * 0.8) * 0.6, math.cos(phase) * 0.28)
	end
	for _,flow in effects.flows do
		local progress = (time * 0.85 + flow.phase) % 1
		frames[flow.index] *= CFrame.new(flow.travel * (0.5 - progress))
		flow.part.Transparency = 1 - 0.94 * math.sin(progress * math.pi)
	end
end

return Shared
