--[[
	BaitModels
	Small blocky models for each bait in Configs.Baits (each threaded on a little metal hook),
	built in code so the shop previews and the cast use exactly the same thing.

	BaitModels.Build(id) -> Model          one of the 50 baits (Configs.Baits), built from a few
	                                       archetypes (Local.Kinds) with per-bait palettes; the bait hanging below its hook eye at the pivot (0,0,0)
	BaitModels.CreateHanging(id) -> bait   bait + its own short line, posed with
	BaitModels.Pose(bait, hang, eye, facing) each frame (FishingCast swings it like a pendulum)
]]

local Local = {}
local Shared = {}

local C = Color3.fromRGB
local V = Vector3.new

local METAL = C(78, 80, 88)
local HOOK_DROP = 0.5 -- line length between the bottom of the bobber and the bait's hook eye

function Local.Setup(part: BasePart, color: Color3, material: Enum.Material?)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = material or Enum.Material.Plastic
	part.Color = color
end

function Local.Part(model: Model, name: string, size: Vector3, cframe: CFrame, color: Color3, shape: Enum.PartType?, material: Enum.Material?)
	local part = Instance.new("Part")
	part.Name = name
	Local.Setup(part, color, material)
	if shape then
		part.Shape = shape
	end
	part.Size = size
	part.CFrame = cframe
	part.Parent = model
	return part
end

function Local.Ball(m: Model, name: string, centre: Vector3, diameter: number, color: Color3, material: Enum.Material?)
	return Local.Part(m, name, V(diameter, diameter, diameter), CFrame.new(centre), color, Enum.PartType.Ball, material)
end

-- A square stick from a to b.
function Local.Stick(m: Model, name: string, a: Vector3, b: Vector3, thickness: number, color: Color3, material: Enum.Material?)
	local length = math.max((b - a).Magnitude, 0.01)
	return Local.Part(m, name, V(thickness, thickness, length), CFrame.lookAt((a + b) / 2, b), color, nil, material)
end

-- Polyline of sticks through points (antennae, legs, tentacles, the hook).
function Local.Strand(m: Model, name: string, points: { Vector3 }, thickness: number, color: Color3, material: Enum.Material?)
	for i = 1, #points - 1 do
		Local.Stick(m, name, points[i], points[i + 1], thickness, color, material)
	end
end

function Local.Wedge(m: Model, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?)
	local wedge = Instance.new("WedgePart")
	wedge.Name = name
	Local.Setup(wedge, color, material)
	wedge.Size = size
	wedge.CFrame = cframe
	wedge.Parent = m
	return wedge
end

-- The hook every bait (bar the lure) is threaded on: eye at the origin, shank down, J-bend,
-- barbed point curling back up on the +X side.
function Local.Hook(m: Model, depth: number, width: number)
	local t = 0.028
	local e = 0.035
	local metal = Enum.Material.Metal
	-- eye: a small square ring just below the origin
	Local.Strand(m, "Hook", { V(-e, 0, 0), V(e, 0, 0), V(e, -2 * e, 0), V(-e, -2 * e, 0), V(-e, 0, 0) }, t, METAL, metal)
	local bottom = -depth
	Local.Strand(m, "Hook", {
		V(0, -2 * e, 0),
		V(0, bottom + 0.06, 0),
		V(width * 0.35, bottom, 0),
		V(width * 0.85, bottom + 0.04, 0),
		V(width, bottom + 0.16, 0),
	}, t, METAL, metal)
	Local.Stick(m, "Barb", V(width, bottom + 0.16, 0), V(width - 0.045, bottom + 0.11, 0), t * 0.9, METAL, metal)
end

local GLASS = Enum.Material.Glass
local METALM = Enum.Material.Metal
local SMOOTH = Enum.Material.SmoothPlastic

-- Lure hardware: a swivel and ring at the top (eye at the origin).
function Local.Swivel(m: Model)
	Local.Stick(m, "Swivel", V(0, 0, 0), V(0, -0.08, 0), 0.03, METAL, METALM)
	Local.Ball(m, "Ring", V(0, -0.095, 0), 0.05, METAL, METALM)
end

-- A treble hook hanging from a ring at height y, with an optional tuft colour.
function Local.Treble(m: Model, y: number, tuft: Color3?)
	Local.Ball(m, "Ring", V(0, y, 0), 0.04, METAL, METALM)
	Local.Stick(m, "Shank", V(0, y - 0.01, 0), V(0, y - 0.13, 0), 0.025, METAL, METALM)
	for k = 0, 2 do
		local a = k / 3 * math.pi * 2
		local dir = V(math.cos(a), 0, math.sin(a))
		Local.Strand(m, "Treble", { V(0, y - 0.13, 0), dir * 0.05 + V(0, y - 0.16, 0), dir * 0.075 + V(0, y - 0.09, 0) }, 0.02, METAL, METALM)
		if tuft then
			Local.Stick(m, "Tuft", V(0, y - 0.03, 0), dir * 0.045 + V(0, y - 0.13, 0), 0.03, tuft)
		end
	end
end

------------------------------------------------------------------------
-- Archetypes (palette tables; the original six pass their original colours)
------------------------------------------------------------------------
Local.Kinds = {}

-- Worm: banded segments wrapped round the hook. p = { a, b, band, count?, size?, wiggle?, material? }
function Local.Kinds.Worm(m: Model, p)
	Local.Hook(m, 0.5, 0.17)
	local count = p.count or 14
	local base = p.size or 0.105
	local wiggle = p.wiggle or 0.14
	for i = 0, count - 1 do
		local s = i / (count - 1)
		local phase = s * math.pi * 2.2 + 0.4
		local centre = V(math.sin(phase) * wiggle, -0.09 - s * 0.6, math.cos(phase) * 0.05)
		local size = base + math.sin(s * math.pi) * base * 0.33
		local isBand = i == 4 or i == 5
		local color = if isBand and p.band then p.band elseif i % 2 == 0 then p.a else p.b
		Local.Ball(m, "Segment", centre, if isBand and p.band then size + 0.02 else size, color, p.material)
	end
end

-- Cricket / grasshopper. p = { body, wing, leg, dark }
function Local.Kinds.Cricket(m: Model, p)
	Local.Hook(m, 0.42, 0.15)
	local body, wing, legC, dark = p.body, p.wing, p.leg, p.dark
	local y = -0.3
	Local.Part(m, "Abdomen", V(0.26, 0.15, 0.15), CFrame.new(0.13, y, 0), body)
	Local.Part(m, "Tail", V(0.1, 0.11, 0.11), CFrame.new(0.3, y + 0.01, 0), body)
	Local.Part(m, "Wing", V(0.3, 0.04, 0.13), CFrame.new(0.13, y + 0.085, 0) * CFrame.Angles(0, 0, math.rad(-5)), wing)
	Local.Part(m, "Thorax", V(0.12, 0.15, 0.15), CFrame.new(-0.05, y + 0.005, 0), wing)
	Local.Ball(m, "Head", V(-0.16, y + 0.02, 0), 0.15, dark)
	for _, s in { -1, 1 } do
		Local.Ball(m, "Eye", V(-0.2, y + 0.05, s * 0.06), 0.045, C(20, 18, 16))
		Local.Stick(m, "Thigh", V(0.08, y - 0.02, s * 0.085), V(0.27, y + 0.13, s * 0.1), 0.05, legC)
		Local.Strand(m, "Shin", { V(0.27, y + 0.13, s * 0.1), V(0.36, y - 0.08, s * 0.11), V(0.42, y - 0.1, s * 0.11) }, 0.025, dark)
		Local.Strand(m, "Leg", { V(-0.07, y - 0.06, s * 0.06), V(-0.12, y - 0.13, s * 0.1), V(-0.17, y - 0.15, s * 0.11) }, 0.022, dark)
		Local.Strand(m, "Leg", { V(0.03, y - 0.06, s * 0.06), V(0.04, y - 0.14, s * 0.11), V(0.09, y - 0.16, s * 0.12) }, 0.022, dark)
		Local.Strand(m, "Antenna", {
			V(-0.21, y + 0.06, s * 0.03),
			V(-0.3, y + 0.16, s * 0.07),
			V(-0.36, y + 0.2, s * 0.12),
			V(-0.4, y + 0.16, s * 0.17),
		}, 0.014, dark)
	end
end

-- Shrimp / krill / prawn / crayfish. p = { shell, light, stripe, scale?, claws? }
function Local.Kinds.Shrimp(m: Model, p)
	Local.Hook(m, 0.5, 0.17)
	local shell, light, stripe = p.shell, p.light, p.stripe
	local k = p.scale or 1
	local centre = V(0.02, -0.32, 0)
	local radius = 0.17 * k
	local count = 7
	local last = centre
	for i = 0, count - 1 do
		local s = i / (count - 1)
		local a = math.rad(140 - s * 230)
		local pos = centre + V(math.cos(a) * radius, math.sin(a) * radius, 0)
		local size = (0.15 - s * 0.06) * k
		local frame = CFrame.new(pos) * CFrame.Angles(0, 0, a + math.pi / 2)
		Local.Part(m, "Segment", V(size, size * 0.9, size * 0.95), frame, if i % 2 == 0 then shell else light)
		Local.Part(m, "Band", V(size * 0.35, size * 0.95, size * 1.02), frame * CFrame.new(0, size * 0.12, 0), stripe)
		last = pos
	end
	local head = centre + V(math.cos(math.rad(150)), math.sin(math.rad(150)), 0) * radius * 1.05
	Local.Part(m, "Carapace", V(0.17, 0.15, 0.15) * k, CFrame.new(head) * CFrame.Angles(0, 0, math.rad(-30)), shell)
	Local.Stick(m, "Rostrum", head + V(-0.05, 0.05, 0) * k, head + V(-0.16, 0.1, 0) * k, 0.03, stripe)
	for _, s in { -1, 1 } do
		Local.Ball(m, "Eye", head + V(-0.07, 0.07, s * 0.06) * k, 0.05, C(20, 18, 16))
		Local.Strand(m, "Antenna", { head + V(-0.08, 0.04, s * 0.04) * k, head + V(-0.2, 0.18, s * 0.08) * k, head + V(-0.28, 0.36, s * 0.1) * k }, 0.012, stripe)
		if p.claws then
			-- arm forward and a big two-part pincer
			local elbow = head + V(-0.14, -0.08, s * 0.1) * k
			local hand = head + V(-0.26, -0.02, s * 0.12) * k
			Local.Stick(m, "Arm", head + V(-0.04, -0.05, s * 0.06) * k, elbow, 0.035 * k, shell)
			Local.Stick(m, "Arm", elbow, hand, 0.04 * k, shell)
			Local.Part(m, "Claw", V(0.13, 0.06, 0.06) * k, CFrame.new(hand + V(-0.06, 0.03, 0) * k), stripe)
			Local.Part(m, "Claw", V(0.11, 0.04, 0.05) * k, CFrame.new(hand + V(-0.05, -0.03, 0) * k), shell)
		end
	end
	for i = 1, 4 do
		local a = math.rad(150 - i * 35)
		local base = centre + V(math.cos(a), math.sin(a), 0) * radius * 0.55
		Local.Stick(m, "Leg", base, base - (base - centre).Unit * 0.06 + V(0, -0.02, 0), 0.016, stripe)
	end
	for idx, spread in { -35, 0, 35 } do
		Local.Part(m, "Fan", V(0.12, 0.025, 0.06) * k, CFrame.new(last) * CFrame.Angles(0, 0, math.rad(-80 + spread)) * CFrame.new(0.07 * k, 0, 0), if idx == 2 then light else shell)
	end
end

-- Small fish. p = { silver, back, belly, stripe, fin, bands?, round?, material? }
function Local.Kinds.Minnow(m: Model, p)
	Local.Hook(m, 0.3, 0.12)
	local y = -0.34
	local tall = if p.round then 1.35 else 1
	local mat = p.material
	Local.Part(m, "Head", V(0.16, 0.15 * tall, 0.1), CFrame.new(-0.2, y, 0), p.silver, nil, mat)
	Local.Part(m, "Snout", V(0.07, 0.1, 0.08), CFrame.new(-0.3, y + 0.005, 0), p.silver, nil, mat)
	Local.Part(m, "Body", V(0.24, 0.17 * tall, 0.11), CFrame.new(0, y, 0), p.silver, nil, mat)
	Local.Part(m, "TailRoot", V(0.14, 0.1, 0.07), CFrame.new(0.18, y, 0), p.silver, nil, mat)
	Local.Part(m, "Back", V(0.5, 0.05, 0.105), CFrame.new(-0.03, y + 0.07 * tall, 0), p.back)
	Local.Part(m, "Belly", V(0.36, 0.04, 0.1), CFrame.new(-0.06, y - 0.07 * tall, 0), p.belly)
	if p.bands then
		-- vertical bands (clownfish), edged in black
		for _, x in { -0.17, 0.02, 0.17 } do
			Local.Part(m, "BandEdge", V(0.065, 0.165 * tall, 0.112), CFrame.new(x, y, 0), C(24, 22, 24))
			Local.Part(m, "Band", V(0.045, 0.17 * tall, 0.116), CFrame.new(x, y, 0), p.bands)
		end
	else
		Local.Part(m, "Stripe", V(0.42, 0.02, 0.115), CFrame.new(-0.02, y + 0.01, 0), p.stripe)
	end
	Local.Stick(m, "Tail", V(0.24, y, 0), V(0.34, y + 0.09, 0), 0.05, p.fin).Size = V(0.05, 0.02, 0.13)
	Local.Stick(m, "Tail", V(0.24, y, 0), V(0.34, y - 0.09, 0), 0.05, p.fin).Size = V(0.05, 0.02, 0.13)
	Local.Part(m, "Dorsal", V(0.12, 0.06, 0.02), CFrame.new(0.02, y + 0.11 * tall, 0) * CFrame.Angles(0, 0, math.rad(-12)), p.back)
	for _, s in { -1, 1 } do
		Local.Part(m, "Pectoral", V(0.07, 0.04, 0.015), CFrame.new(-0.13, y - 0.04, s * 0.06) * CFrame.Angles(0, 0, math.rad(25)), p.fin)
		Local.Ball(m, "Eye", V(-0.24, y + 0.025, s * 0.045), 0.055, C(250, 250, 250))
		Local.Ball(m, "Pupil", V(-0.25, y + 0.025, s * 0.062), 0.032, C(16, 16, 20))
	end
end

-- Squid / octopus. p = { main, light, spot, dark, octopus?, material? }
function Local.Kinds.Squid(m: Model, p)
	Local.Hook(m, 0.36, 0.13)
	local main, light, spot, dark = p.main, p.light, p.spot, p.dark
	local mat = p.material
	if p.octopus then
		Local.Ball(m, "Head", V(0, -0.2, 0), 0.26, main, mat)
		Local.Ball(m, "Head", V(0, -0.3, 0), 0.22, main, mat)
	else
		Local.Part(m, "Mantle", V(0.2, 0.2, 0.18), CFrame.new(0, -0.24, 0), main, nil, mat)
		Local.Part(m, "Mantle", V(0.15, 0.1, 0.14), CFrame.new(0, -0.09, 0), main, nil, mat)
		Local.Part(m, "Tip", V(0.08, 0.06, 0.08), CFrame.new(0, -0.02, 0), main, nil, mat)
		for _, s in { -1, 1 } do
			Local.Part(m, "Fin", V(0.11, 0.08, 0.03), CFrame.new(s * 0.12, -0.08, 0) * CFrame.Angles(0, 0, s * math.rad(-30)), light)
		end
	end
	local spotZ = if p.octopus then 0.125 else 0.091
	for _, pos in { V(0.05, -0.2, spotZ), V(-0.04, -0.28, spotZ), V(0.02, -0.12, spotZ - 0.02), V(-0.05, -0.17, spotZ) } do
		Local.Part(m, "Spot", V(0.035, 0.035, 0.01), CFrame.new(pos), spot)
	end
	Local.Part(m, "Head", V(0.17, 0.09, 0.16), CFrame.new(0, -0.385, 0), light, nil, mat)
	for _, s in { -1, 1 } do
		Local.Ball(m, "Eye", V(s * 0.06, -0.38, 0.07), 0.07, C(250, 250, 250))
		Local.Ball(m, "Pupil", V(s * 0.06, -0.38, 0.1), 0.04, dark)
	end
	local reach = if p.octopus then 1.25 else 1
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		local dir = V(math.cos(a), 0, math.sin(a))
		local base = V(0, -0.43, 0) + dir * 0.055
		Local.Strand(m, "Arm", {
			base,
			base + dir * 0.03 * reach + V(0, -0.1 * reach, 0),
			base + dir * (if p.octopus then 0.09 else 0.015) + V(0, -0.18 * reach, 0),
		}, 0.03, if i % 2 == 0 then light else main)
	end
	if not p.octopus then
		for _, s in { -1, 1 } do
			local base = V(s * 0.03, -0.43, 0.02)
			Local.Strand(m, "Tentacle", { base, base + V(s * 0.03, -0.14, 0.02), base + V(s * 0.02, -0.27, 0) }, 0.02, light)
			Local.Part(m, "Club", V(0.045, 0.07, 0.045), CFrame.new(base + V(s * 0.02, -0.3, 0)), main)
		end
	end
end

-- Teardrop spoon lure. p = { main, shine, eye, material?, reflect?, bands?, dots?, blade?, tuft? }
function Local.Kinds.Spoon(m: Model, p)
	Local.Swivel(m)
	local mat = p.material or METALM
	local rows = { { -0.14, 0.08 }, { -0.19, 0.14 }, { -0.25, 0.19 }, { -0.31, 0.22 }, { -0.37, 0.22 }, { -0.43, 0.19 }, { -0.48, 0.13 } }
	for i, r in rows do
		local color = if p.bands then p.bands[(i - 1) % #p.bands + 1] else p.main
		local part = Local.Part(m, "Spoon", V(r[2], 0.065, 0.045), CFrame.new(0, r[1], 0), color, nil, mat)
		part.Reflectance = p.reflect or 0.3
		if mat == GLASS then
			part.Transparency = 0.2
		end
	end
	Local.Part(m, "Shine", V(0.07, 0.24, 0.01), CFrame.new(-0.04, -0.29, 0.025), p.shine, nil, SMOOTH)
	if p.dots then
		for _, d in { V(0.05, -0.2, 0.025), V(0.07, -0.33, 0.025), V(-0.02, -0.41, 0.025), V(0.03, -0.45, 0.025), V(0.08, -0.25, 0.025) } do
			Local.Part(m, "Star", V(0.025, 0.025, 0.01), CFrame.new(d), p.dots, nil, SMOOTH)
		end
	end
	if p.eye then
		Local.Ball(m, "EyeSpot", V(0.04, -0.37, 0.025), 0.07, p.eye)
		Local.Ball(m, "EyeDot", V(0.045, -0.36, 0.055), 0.025, C(250, 250, 250))
	end
	if p.blade then
		-- spinner: a small blade on its own clevis beside the top of the body
		local blade = Local.Part(m, "Blade", V(0.12, 0.18, 0.02), CFrame.new(0.08, -0.14, 0.04) * CFrame.Angles(0, math.rad(35), math.rad(-20)), p.blade, nil, METALM)
		blade.Reflectance = 0.4
	end
	Local.Treble(m, -0.53, p.tuft or C(214, 40, 40))
end

-- Beetle / ladybug / firefly. p = { shell, under, head, spots?, glow?, line? }
function Local.Kinds.Beetle(m: Model, p)
	Local.Hook(m, 0.36, 0.13)
	local y = -0.3
	Local.Part(m, "Under", V(0.3, 0.1, 0.2), CFrame.new(0.02, y - 0.03, 0), p.under)
	Local.Part(m, "Shell", V(0.3, 0.12, 0.22), CFrame.new(0.03, y + 0.04, 0), p.shell)
	Local.Part(m, "ShellTop", V(0.22, 0.05, 0.16), CFrame.new(0.03, y + 0.11, 0), p.shell)
	Local.Part(m, "Line", V(0.3, 0.13, 0.012), CFrame.new(0.03, y + 0.045, 0), p.line or p.under)
	Local.Part(m, "Head", V(0.09, 0.09, 0.13), CFrame.new(-0.16, y, 0), p.head)
	if p.spots then
		for _, s in { -1, 1 } do
			for _, x in { -0.05, 0.09 } do
				Local.Part(m, "Spot", V(0.05, 0.02, 0.05), CFrame.new(x, y + 0.135, s * 0.05), p.spots)
			end
		end
	end
	if p.glow then
		Local.Ball(m, "Lantern", V(0.2, y - 0.01, 0), 0.13, p.glow, SMOOTH)
	end
	for _, s in { -1, 1 } do
		Local.Ball(m, "Eye", V(-0.2, y + 0.02, s * 0.045), 0.035, C(20, 18, 16))
		Local.Strand(m, "Antenna", { V(-0.19, y + 0.03, s * 0.03), V(-0.27, y + 0.09, s * 0.07), V(-0.3, y + 0.08, s * 0.1) }, 0.014, p.head)
		for _, x in { -0.08, 0.02, 0.12 } do
			Local.Strand(m, "Leg", { V(x, y - 0.06, s * 0.08), V(x - 0.02, y - 0.1, s * 0.15), V(x - 0.04, y - 0.16, s * 0.16) }, 0.02, p.head)
		end
	end
end

-- Winged bug: dragonfly ("long") or a round body with broad wings (moth, bee, butterfly).
-- p = { body, wings, stripe?, head?, wingShape?, wingsLower?, wingSpot?, solidWings?, size? }
function Local.Kinds.Flyer(m: Model, p)
	Local.Hook(m, 0.36, 0.13)
	local y = -0.3
	local k = p.size or 1
	if p.wingShape == "long" then
		for i = 0, 5 do
			Local.Part(m, "Abdomen", V(0.07, 0.05, 0.05), CFrame.new(0.06 + i * 0.065, y, 0), if i % 2 == 0 then p.body else (p.stripe or p.body))
		end
		Local.Part(m, "Thorax", V(0.1, 0.09, 0.09), CFrame.new(-0.03, y + 0.01, 0), p.body)
		Local.Ball(m, "Head", V(-0.12, y + 0.02, 0), 0.1, p.body)
		for _, s in { -1, 1 } do
			Local.Ball(m, "Eye", V(-0.14, y + 0.04, s * 0.04), 0.06, p.stripe or C(20, 18, 16))
			for _, x in { -0.05, 0.02 } do
				local wing = Local.Part(m, "Wing", V(0.07, 0.01, 0.36), CFrame.new(x, y + 0.06, s * 0.21) * CFrame.Angles(0, s * math.rad(8), 0), p.wings, nil, GLASS)
				wing.Transparency = 0.35
			end
		end
	else
		Local.Ball(m, "Body", V(0.06, y, 0), 0.2 * k, p.body)
		Local.Ball(m, "Tail", V(0.18 * k, y - 0.01, 0), 0.15 * k, p.stripe or p.body)
		if p.stripe then
			Local.Part(m, "Band", V(0.04, 0.2 * k, 0.2 * k), CFrame.new(0.06, y, 0), p.stripe)
		end
		Local.Ball(m, "Head", V(-0.1 * k, y + 0.01, 0), 0.12 * k, p.head or p.body)
		for _, s in { -1, 1 } do
			Local.Ball(m, "Eye", V(-0.14 * k, y + 0.03, s * 0.04), 0.045, C(20, 18, 16))
			Local.Strand(m, "Antenna", { V(-0.13 * k, y + 0.06, s * 0.03), V(-0.2 * k, y + 0.15, s * 0.07), V(-0.22 * k, y + 0.18, s * 0.1) }, 0.014, C(30, 26, 22))
			-- wings hinge at the back and lift by wingTilt degrees (butterflies hold theirs high)
			local tilt = math.rad(p.wingTilt or 25)
			local hinge = V(0.02, y + 0.07 * k, s * 0.05)
			local wingFrame = CFrame.new(hinge) * CFrame.Angles(s * -tilt, 0, 0) * CFrame.new(0, 0, s * 0.13 * k)
			local wing = Local.Part(m, "Wing", V(0.22 * k, 0.012, 0.26 * k), wingFrame, p.wings, nil, if p.solidWings then nil else GLASS)
			wing.Transparency = if p.solidWings then 0 else 0.3
			if p.wingsLower then
				local lower = CFrame.new(hinge + V(0.09 * k, -0.02, 0)) * CFrame.Angles(s * -(tilt + math.rad(10)), 0, 0) * CFrame.new(0, 0, s * 0.09 * k)
				Local.Part(m, "Wing", V(0.15 * k, 0.012, 0.18 * k), lower, p.wingsLower)
			end
			if p.wingSpot then
				Local.Part(m, "WingSpot", V(0.06 * k, 0.016, 0.06 * k), wingFrame * CFrame.new(0, 0.004, s * 0.04 * k), p.wingSpot)
			end
		end
	end
end

-- Jig: weighted ball head on the hook with a flared rubber skirt. p = { head, skirt, skirt2, eye }
function Local.Kinds.Jig(m: Model, p)
	Local.Ball(m, "Head", V(0, -0.1, 0), 0.17, p.head, SMOOTH)
	for _, s in { -1, 1 } do
		Local.Ball(m, "Eye", V(-0.05, -0.08, s * 0.065), 0.06, p.eye or C(250, 250, 250))
		Local.Ball(m, "Pupil", V(-0.06, -0.08, s * 0.085), 0.03, C(16, 16, 20))
	end
	Local.Part(m, "Collar", V(0.12, 0.04, 0.12), CFrame.new(0, -0.2, 0), p.skirt2)
	for i = 0, 11 do
		local a = i / 12 * math.pi * 2
		local dir = V(math.cos(a), 0, math.sin(a))
		Local.Strand(m, "Skirt", { V(0, -0.21, 0) + dir * 0.04, V(0, -0.36, 0) + dir * 0.09, V(0, -0.5, 0) + dir * 0.12 }, 0.022, if i % 2 == 0 then p.skirt else p.skirt2)
	end
	Local.Stick(m, "Shank", V(0, -0.18, 0), V(0, -0.46, 0), 0.028, METAL, METALM)
	Local.Strand(m, "Hook", { V(0, -0.46, 0), V(0.06, -0.52, 0), V(0.13, -0.47, 0), V(0.14, -0.38, 0) }, 0.028, METAL, METALM)
end

-- Hermit crab: spiral shell, peeking body and two claws. p = { shell, shell2, body, claw }
function Local.Kinds.Crab(m: Model, p)
	Local.Hook(m, 0.3, 0.12)
	local y = -0.36
	for i = 0, 4 do
		local s = i / 4
		local size = 0.22 - s * 0.12
		Local.Ball(m, "Shell", V(0.04 + s * 0.08, y + 0.02 + s * 0.12, 0), size, if i % 2 == 0 then p.shell else p.shell2)
	end
	Local.Part(m, "Body", V(0.12, 0.09, 0.13), CFrame.new(-0.1, y - 0.05, 0), p.body)
	for _, s in { -1, 1 } do
		Local.Stick(m, "Stalk", V(-0.12, y, s * 0.03), V(-0.14, y + 0.07, s * 0.04), 0.018, p.body)
		Local.Ball(m, "Eye", V(-0.14, y + 0.08, s * 0.04), 0.04, C(20, 18, 16))
		Local.Part(m, "Claw", V(0.1, 0.07, 0.06), CFrame.new(-0.2, y - 0.07, s * 0.06), p.claw)
		Local.Part(m, "Pincer", V(0.05, 0.03, 0.05), CFrame.new(-0.26, y - 0.05, s * 0.06), p.claw)
		for _, z in { 0.04, 0.08 } do
			Local.Strand(m, "Leg", { V(-0.08, y - 0.08, s * z), V(-0.1, y - 0.14, s * (z + 0.04)), V(-0.06, y - 0.19, s * (z + 0.06)) }, 0.02, p.claw)
		end
	end
end

-- Pufferfish: a spiky ball with fins. p = { body, belly, spike }
function Local.Kinds.Puffer(m: Model, p)
	Local.Hook(m, 0.22, 0.1)
	local c = V(0, -0.38, 0)
	Local.Ball(m, "Body", c, 0.34, p.body)
	Local.Ball(m, "Belly", c + V(0, -0.05, 0.02), 0.28, p.belly)
	for i = 0, 11 do
		local a = i / 12 * math.pi * 2
		for _, tilt in { -0.6, 0.6 } do
			local dir = V(math.cos(a) * math.cos(tilt), math.sin(tilt), math.sin(a) * math.cos(tilt))
			Local.Stick(m, "Spike", c + dir * 0.15, c + dir * 0.23, 0.02, p.spike)
		end
	end
	Local.Part(m, "Tail", V(0.06, 0.12, 0.03), CFrame.new(c + V(0.2, 0, 0)), p.spike)
	for _, s in { -1, 1 } do
		Local.Ball(m, "Eye", c + V(-0.1, 0.06, s * 0.12), 0.08, C(250, 250, 250))
		Local.Ball(m, "Pupil", c + V(-0.12, 0.06, s * 0.15), 0.04, C(16, 16, 20))
	end
	Local.Part(m, "Mouth", V(0.03, 0.03, 0.05), CFrame.new(c + V(-0.17, -0.02, 0)), C(214, 92, 62))
end

-- Feather fly: a quill with layered barbs. p = { quill, colors = {..} }
function Local.Kinds.Feather(m: Model, p)
	Local.Swivel(m)
	Local.Stick(m, "Quill", V(0, -0.1, 0), V(0, -0.62, 0), 0.025, p.quill)
	for i = 0, 9 do
		local y = -0.14 - i * 0.05
		local width = 0.06 + math.sin((i + 1) / 11 * math.pi) * 0.1
		local color = p.colors[(i % #p.colors) + 1]
		for _, s in { -1, 1 } do
			Local.Part(m, "Barb", V(width, 0.035, 0.02), CFrame.new(s * width / 2, y, 0) * CFrame.Angles(0, 0, s * math.rad(-25)), color)
		end
	end
	Local.Treble(m, -0.63, nil)
end

-- Charm on a ring with a treble below. p.shape: "Scale" | "Star" | "Moon" | "Sun" | "Orb" | "Pearl"
function Local.Kinds.Charm(m: Model, p)
	Local.Swivel(m)
	local c = V(0, -0.3, 0)
	local mat = p.material
	if p.shape == "Scale" then
		for i, r in { { -0.14, 0.12 }, { -0.2, 0.2 }, { -0.27, 0.24 }, { -0.34, 0.24 }, { -0.41, 0.18 }, { -0.47, 0.1 } } do
			Local.Part(m, "Scale", V(r[2], 0.07, 0.05), CFrame.new(0, r[1], 0), if i % 2 == 0 then p.main else p.edge, nil, mat).Reflectance = 0.2
		end
		Local.Part(m, "Ridge", V(0.03, 0.34, 0.06), CFrame.new(0, -0.3, 0), p.edge, nil, mat)
		Local.Ball(m, "Gem", V(0, -0.27, 0.03), 0.07, p.gem, GLASS)
	elseif p.shape == "Star" then
		for k = 0, 4 do
			local a = math.rad(90 + k * 72)
			local tip = c + V(math.cos(a), math.sin(a), 0) * 0.2
			Local.Stick(m, "Point", c, tip, 0.09, p.main, mat).Reflectance = 0.25
		end
		Local.Ball(m, "Core", c, 0.14, p.edge, mat)
	elseif p.shape == "Moon" then
		for k = 0, 8 do
			local a = math.rad(60 + k * 30)
			local pos = c + V(math.cos(a), math.sin(a), 0) * 0.15
			Local.Ball(m, "Crescent", pos, 0.1 - math.abs(k - 4) * 0.012, p.main, mat)
		end
		Local.Ball(m, "Glint", c + V(-0.14, 0.04, 0.04), 0.04, p.edge, SMOOTH)
	elseif p.shape == "Sun" then
		Local.Ball(m, "Core", c, 0.22, p.main, mat)
		for k = 0, 11 do
			local a = math.rad(k * 30)
			local dir = V(math.cos(a), math.sin(a), 0)
			Local.Stick(m, "Ray", c + dir * 0.11, c + dir * 0.2, 0.04, if k % 2 == 0 then p.edge else p.main)
		end
	elseif p.shape == "Orb" then
		local orb = Local.Ball(m, "Orb", c, 0.24, p.main, GLASS)
		orb.Transparency = 0.15
		Local.Ball(m, "Core", c, 0.12, p.gem, SMOOTH)
		for k = 0, 11 do
			local a = k / 12 * math.pi * 2
			Local.Part(m, "Ring", V(0.045, 0.02, 0.045), CFrame.new(c + V(math.cos(a) * 0.19, 0, math.sin(a) * 0.19)), p.edge, nil, SMOOTH)
			Local.Part(m, "Ring", V(0.04, 0.04, 0.02), CFrame.new(c + V(math.cos(a) * 0.17, math.sin(a) * 0.17, 0)), p.edge2 or p.edge, nil, SMOOTH)
		end
	elseif p.shape == "Pearl" then
		for _, s in { -1, 1 } do
			for i = 0, 3 do
				local a = math.rad(-60 + i * 40)
				Local.Part(m, "Shell", V(0.22, 0.03, 0.09), CFrame.new(c + V(0, -0.02, s * 0.06)) * CFrame.Angles(s * math.rad(28), 0, a), if i % 2 == 0 then p.main else p.edge)
			end
		end
		Local.Ball(m, "Pearl", c, 0.14, p.gem, SMOOTH).Reflectance = 0.35
	end
	Local.Treble(m, -0.53, p.tuft)
end

------------------------------------------------------------------------
-- The 50 baits (keyed by Configs.Baits Id)
------------------------------------------------------------------------
Local.Builders = {}

local function def(id: string, kind: string, palette)
	Local.Builders[id] = function(m: Model)
		Local.Kinds[kind](m, palette)
	end
end

-- Common
def("Worm", "Worm", { a = C(226, 120, 140), b = C(196, 92, 114), band = C(240, 168, 160) })
def("Cricket", "Cricket", { body = C(130, 94, 56), wing = C(92, 66, 40), leg = C(154, 116, 70), dark = C(62, 46, 30) })
def("Mealworm", "Worm", { a = C(196, 150, 86), b = C(162, 116, 58), count = 12, size = 0.09, wiggle = 0.06 })
def("RedWiggler", "Worm", { a = C(196, 54, 62), b = C(160, 36, 48), band = C(226, 110, 110) })
def("Grasshopper", "Cricket", { body = C(110, 170, 62), wing = C(74, 128, 44), leg = C(140, 196, 80), dark = C(52, 88, 34) })
def("Shrimp", "Shrimp", { shell = C(242, 128, 84), light = C(252, 184, 142), stripe = C(214, 92, 62) })
def("Waxworm", "Worm", { a = C(246, 236, 210), b = C(226, 212, 182), band = C(120, 92, 66), size = 0.12, count = 12, wiggle = 0.08 })
def("Beetle", "Beetle", { shell = C(96, 62, 38), under = C(52, 36, 24), head = C(38, 28, 20) })
def("Krill", "Shrimp", { shell = C(250, 150, 170), light = C(255, 204, 214), stripe = C(222, 96, 124), scale = 0.8 })
def("Minnow", "Minnow", { silver = C(204, 212, 222), back = C(84, 108, 130), belly = C(240, 244, 248), stripe = C(150, 168, 186), fin = C(176, 190, 206) })
-- Uncommon
def("Nightcrawler", "Worm", { a = C(132, 74, 96), b = C(104, 54, 76), band = C(176, 110, 126), size = 0.115, count = 16 })
def("Ladybug", "Beetle", { shell = C(214, 40, 40), under = C(30, 26, 26), head = C(26, 24, 24), spots = C(24, 22, 22), line = C(26, 24, 24) })
def("Shiner", "Minnow", { silver = C(240, 204, 92), back = C(178, 128, 40), belly = C(255, 238, 180), stripe = C(222, 170, 60), fin = C(250, 180, 80) })
def("Squid", "Squid", { main = C(164, 88, 196), light = C(214, 160, 234), spot = C(124, 58, 156), dark = C(40, 20, 50) })
def("Firefly", "Beetle", { shell = C(58, 50, 40), under = C(214, 120, 52), head = C(214, 70, 52), glow = C(255, 236, 120) })
def("Prawn", "Shrimp", { shell = C(120, 150, 176), light = C(186, 206, 222), stripe = C(52, 70, 90), scale = 1.12 })
def("Leech", "Worm", { a = C(52, 70, 50), b = C(36, 52, 36), band = C(196, 150, 60), size = 0.12, wiggle = 0.1, count = 11 })
def("GoldenLure", "Spoon", { main = C(255, 192, 48), shine = C(255, 232, 140), eye = C(214, 40, 40) })
def("SilverSpoon", "Spoon", { main = C(214, 220, 230), shine = C(250, 252, 255), eye = C(40, 90, 200), reflect = 0.45, tuft = C(250, 250, 250) })
-- Rare
def("Dragonfly", "Flyer", { body = C(40, 160, 170), wings = C(210, 240, 255), stripe = C(24, 70, 110), wingShape = "long" })
def("Sardine", "Minnow", { silver = C(196, 214, 230), back = C(40, 84, 150), belly = C(246, 250, 255), stripe = C(70, 130, 200), fin = C(150, 180, 210) })
def("Crayfish", "Shrimp", { shell = C(178, 62, 40), light = C(214, 104, 70), stripe = C(120, 36, 26), claws = true })
def("Spinner", "Spoon", { main = C(220, 226, 236), shine = C(255, 255, 255), eye = C(30, 30, 34), blade = C(255, 210, 70), tuft = C(255, 120, 30), reflect = 0.4 })
def("Bloodworm", "Worm", { a = C(170, 20, 34), b = C(130, 10, 24), size = 0.085, count = 16, wiggle = 0.17 })
def("Goldfish", "Minnow", { silver = C(255, 140, 40), back = C(232, 96, 24), belly = C(255, 196, 120), stripe = C(255, 170, 80), fin = C(255, 186, 110), round = true })
def("BabyOctopus", "Squid", { main = C(236, 110, 76), light = C(255, 168, 136), spot = C(196, 70, 50), dark = C(40, 24, 20), octopus = true })
def("Jig", "Jig", { head = C(255, 92, 170), skirt = C(255, 140, 200), skirt2 = C(255, 240, 250), eye = C(255, 236, 80) })
def("Moth", "Flyer", { body = C(214, 206, 180), wings = C(176, 230, 214), wingSpot = C(120, 150, 200), head = C(190, 180, 150), solidWings = true })
-- Epic
def("Clownfish", "Minnow", { silver = C(255, 120, 30), back = C(255, 140, 50), belly = C(255, 170, 90), stripe = C(255, 255, 255), fin = C(255, 130, 40), bands = C(255, 255, 255), round = true })
def("Crab", "Crab", { shell = C(236, 196, 140), shell2 = C(200, 150, 96), body = C(214, 80, 60), claw = C(230, 100, 70) })
def("Bee", "Flyer", { body = C(255, 200, 30), stripe = C(30, 26, 22), head = C(36, 30, 26), wings = C(230, 245, 255) })
def("GlowSquid", "Squid", { main = C(40, 210, 230), light = C(160, 250, 255), spot = C(20, 120, 200), dark = C(10, 30, 60), material = SMOOTH })
def("RubyLure", "Spoon", { main = C(214, 24, 60), shine = C(255, 150, 170), eye = C(255, 220, 90), material = GLASS, reflect = 0.2, tuft = C(255, 220, 90) })
def("Pufferfish", "Puffer", { body = C(236, 210, 110), belly = C(252, 244, 214), spike = C(140, 110, 50) })
def("Butterfly", "Flyer", { body = C(40, 36, 40), wings = C(255, 140, 30), wingsLower = C(255, 90, 40), wingSpot = C(30, 26, 26), solidWings = true, size = 1.35, wingTilt = 62 })
def("EmeraldLure", "Spoon", { main = C(30, 190, 100), shine = C(170, 255, 200), eye = C(255, 230, 120), material = GLASS, reflect = 0.2, tuft = C(250, 250, 250) })
-- Legendary
def("LavaWorm", "Worm", { a = C(255, 110, 20), b = C(50, 30, 26), band = C(255, 220, 80), size = 0.12, material = SMOOTH })
def("FrostWorm", "Worm", { a = C(190, 236, 255), b = C(120, 190, 240), band = C(255, 255, 255), size = 0.12, material = GLASS })
def("SapphireLure", "Spoon", { main = C(30, 80, 220), shine = C(160, 200, 255), eye = C(255, 255, 255), material = GLASS, reflect = 0.25, tuft = C(160, 200, 255) })
def("KrakenSquid", "Squid", { main = C(120, 20, 40), light = C(200, 70, 90), spot = C(60, 10, 20), dark = C(255, 210, 60) })
def("PhoenixFeather", "Feather", { quill = C(255, 220, 120), colors = { C(255, 70, 30), C(255, 140, 30), C(255, 210, 60), C(255, 100, 40) } })
def("DiamondLure", "Spoon", { main = C(220, 250, 255), shine = C(255, 255, 255), eye = C(120, 220, 255), material = GLASS, reflect = 0.5, tuft = C(200, 245, 255) })
def("DragonScale", "Charm", { shape = "Scale", main = C(40, 150, 80), edge = C(220, 180, 60), gem = C(255, 60, 60), tuft = C(220, 180, 60) })
-- Mythic
def("AtlantisPearl", "Charm", { shape = "Pearl", main = C(80, 200, 210), edge = C(230, 200, 120), gem = C(250, 246, 255), tuft = C(80, 200, 210) })
def("RainbowLure", "Spoon", { main = C(255, 255, 255), shine = C(255, 255, 255), eye = C(30, 30, 34), bands = { C(255, 60, 60), C(255, 160, 40), C(255, 230, 60), C(80, 210, 90), C(60, 140, 255), C(150, 80, 230), C(255, 90, 200) }, material = SMOOTH, reflect = 0.15, tuft = C(255, 255, 255) })
def("StarBait", "Charm", { shape = "Star", main = C(255, 210, 60), edge = C(255, 245, 190), material = METALM, tuft = C(255, 240, 160) })
def("MoonBait", "Charm", { shape = "Moon", main = C(200, 214, 240), edge = C(255, 255, 255), material = METALM, tuft = C(120, 140, 220) })
def("SunBait", "Charm", { shape = "Sun", main = C(255, 170, 30), edge = C(255, 236, 120), material = SMOOTH, tuft = C(255, 120, 30) })
-- Secret
def("VoidOrb", "Charm", { shape = "Orb", main = C(60, 20, 90), gem = C(200, 120, 255), edge = C(150, 80, 255), edge2 = C(40, 10, 60), tuft = C(120, 50, 200) })
def("GalaxyLure", "Spoon", { main = C(30, 20, 70), shine = C(120, 90, 230), eye = C(255, 120, 230), dots = C(255, 255, 255), material = SMOOTH, reflect = 0.1, tuft = C(160, 110, 255) })

function Shared.Exists(id: any): boolean
	return typeof(id) == "string" and Local.Builders[id] ~= nil
end

-- The bait on its own, hook eye at the model pivot (world origin).
function Shared.Build(id: string): Model?
	local builder = Local.Builders[id]
	if not builder then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "Bait_" .. id
	builder(model)
	model.WorldPivot = CFrame.new()
	return model
end

Shared.LineLength = HOOK_DROP
Shared.FloatBottom = -0.32 -- underside of the bobber's float, in the bobber's space

-- A bait that swings on its own short line under a bobber (FishingCast moves it each frame).
-- Returns { model, line, body, offsets } for Pose; parent `model` to the workspace yourself.
function Shared.CreateHanging(id: string)
	local body = Shared.Build(id)
	if not body then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "FishingBait"
	-- white, like the fishing line itself (a white Beam, 0.06 wide)
	local line = Local.Part(model, "Line", V(0.04, 0.04, HOOK_DROP), CFrame.new(), Color3.new(1, 1, 1), nil, Enum.Material.SmoothPlastic)
	body.Parent = model
	local offsets = {}
	for _, part in body:GetDescendants() do
		if part:IsA("BasePart") then
			offsets[part] = part.CFrame -- relative to the hook eye (the bait was built at the origin)
		end
	end
	return { model = model, line = line, body = body, offsets = offsets }
end

-- Place a hanging bait: line from `hang` (bottom of the float) to `eye` (the hook eye), bait
-- body hanging along that line, turned to face like `facing` (the bobber's frame).
function Shared.Pose(bait, hang: Vector3, eye: Vector3, facing: CFrame)
	local span = eye - hang
	local length = span.Magnitude
	local down = if length > 1e-4 then span / length else V(0, -1, 0)
	bait.line.Size = V(0.04, 0.04, math.max(length, 0.01))
	bait.line.CFrame = CFrame.lookAt((hang + eye) / 2, eye)
	-- the bait's "up" points back along the line; keep the bobber's heading for its sideways axis
	local up = -down
	local right = facing.RightVector - up * facing.RightVector:Dot(up)
	if right.Magnitude < 1e-3 then
		right = facing.LookVector:Cross(up)
	end
	local frame = CFrame.fromMatrix(eye, right.Unit, up)
	for part, offset in bait.offsets do
		part.CFrame = frame * offset
	end
end

return Shared
