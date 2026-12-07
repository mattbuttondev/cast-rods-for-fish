-- Future Falls motion. Attributes on decoration models:
--   Float (FloatAmp, FloatPeriod): gentle bob      Spin: turn the model's "Rotor"
--   Loop (LoopPhase 0..1, LoopHeight): hover car circling the river on a stadium track
--   Wander: drone drifting round its start point   Patrol (PatrolMin, PatrolMax): robot walking along X
local RunService = game:GetService("RunService")
local decorations = script.Parent

local TRACK = { east = -3125, west = -3330, zc = -236, r = 26, speed = 28 }
local LS = TRACK.east - TRACK.west
local LOOP = 2 * LS + 2 * math.pi * TRACK.r
local ROBOT_SPEED, ROBOT_TURN, ROBOT_WAIT = 4, 0.8, 1.2

local floaters, spinners, loopers, wanderers, robots = {}, {}, {}, {}, {}
for _, m in ipairs(decorations:GetDescendants()) do
	if not m:IsA("Model") then continue end
	if m:GetAttribute("Float") then
		table.insert(floaters, { model = m, base = m:GetPivot(), amp = m:GetAttribute("FloatAmp") or 1,
			period = m:GetAttribute("FloatPeriod") or 5, phase = math.random() * math.pi * 2 })
	end
	if m:GetAttribute("Spin") and m:FindFirstChild("Rotor") then
		table.insert(spinners, { rotor = m.Rotor, base = m.Rotor:GetPivot(), speed = m:GetAttribute("Spin") })
	end
	if m:GetAttribute("Loop") then
		table.insert(loopers, { model = m, phase = (m:GetAttribute("LoopPhase") or 0) * LOOP, y = m:GetAttribute("LoopHeight") or 28, bob = math.random() * 6 })
	end
	if m:GetAttribute("Wander") then
		table.insert(wanderers, { model = m, base = m:GetPivot().Position, seed = math.random() * 100, last = m:GetPivot().LookVector })
	end
	if m:GetAttribute("Patrol") then
		local p = m:GetPivot().Position
		local mn, mx = m:GetAttribute("PatrolMin"), m:GetAttribute("PatrolMax")
		local walk = (mx - mn) / ROBOT_SPEED
		table.insert(robots, { model = m, y = p.Y, z = p.Z, min = mn, max = mx, walk = walk,
			period = 2 * (walk + ROBOT_WAIT + ROBOT_TURN), phase = math.random() * 20 })
	end
end

-- stadium track: s (studs) -> position, direction, turn (-1..1 for banking)
local function track(s)
	local r, e, w, zc = TRACK.r, TRACK.east, TRACK.west, TRACK.zc
	s %= LOOP
	if s < LS then return Vector3.new(e - s, 0, zc - r), Vector3.new(-1, 0, 0), 0 end
	s -= LS
	if s < math.pi * r then
		local a = s / r
		return Vector3.new(w - r * math.sin(a), 0, zc - r * math.cos(a)), Vector3.new(-math.cos(a), 0, math.sin(a)), 1
	end
	s -= math.pi * r
	if s < LS then return Vector3.new(w + s, 0, zc + r), Vector3.new(1, 0, 0), 0 end
	s -= LS
	local a = s / r
	return Vector3.new(e + r * math.sin(a), 0, zc + r * math.cos(a)), Vector3.new(math.cos(a), 0, -math.sin(a)), 1
end

local function face(pos, dir) return CFrame.lookAt(pos, pos + dir) end

RunService.Heartbeat:Connect(function()
	local t = os.clock()
	for _, f in ipairs(floaters) do
		local w = (t * 2 * math.pi / f.period) + f.phase
		f.model:PivotTo(f.base * CFrame.new(0, math.sin(w) * f.amp, 0) * CFrame.Angles(0, 0, math.sin(w * 0.5) * math.rad(3)))
	end
	for _, s in ipairs(spinners) do
		s.rotor:PivotTo(s.base * CFrame.Angles(0, 0, t * s.speed))
	end
	for _, c in ipairs(loopers) do
		local pos, dir, turn = track(t * TRACK.speed + c.phase)
		pos += Vector3.new(0, c.y + math.sin(t * 1.3 + c.bob) * 0.8, 0)
		-- nose is local +X; lean into the turns
		c.model:PivotTo(face(pos, dir) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(math.rad(-14) * turn, 0, 0))
	end
	for _, d in ipairs(wanderers) do
		local k = t * 0.35 + d.seed
		local off = Vector3.new(math.sin(k) * 14, math.sin(k * 2.3) * 2, math.sin(k * 1.7 + 1) * 9)
		local vel = Vector3.new(math.cos(k) * 14, 0, math.cos(k * 1.7 + 1) * 9 * 1.7)
		local dir = vel.Magnitude > 0.1 and vel.Unit or d.last
		d.last = d.last:Lerp(dir, 0.08)
		local look = Vector3.new(d.last.X, 0, d.last.Z)
		if look.Magnitude < 0.05 then look = Vector3.new(1, 0, 0) end
		d.model:PivotTo(face(d.base + off, look.Unit) * CFrame.Angles(math.rad(-8), 0, 0))
	end
	for _, r in ipairs(robots) do
		-- walk min->max, wait, turn, walk back, wait, turn (front is local -Z)
		local u = (t + r.phase) % r.period
		local half = r.period / 2
		local leg = u < half and 1 or -1
		local v = u < half and u or u - half
		local x, yaw, walking
		local from, to = (leg == 1) and r.min or r.max, (leg == 1) and r.max or r.min
		local dirYaw = (leg == 1) and -math.pi / 2 or math.pi / 2
		if v < r.walk then
			x = from + (to - from) * (v / r.walk); yaw = dirYaw; walking = true
		elseif v < r.walk + ROBOT_WAIT then
			x = to; yaw = dirYaw
		else
			x = to
			local a = (v - r.walk - ROBOT_WAIT) / ROBOT_TURN
			yaw = dirYaw + math.pi * (a * a * (3 - 2 * a))
		end
		local step = walking and t * 9 or 0
		local cf = CFrame.new(x, r.y + (walking and math.abs(math.sin(step)) * 0.25 or 0), r.z)
			* CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, walking and math.sin(step) * math.rad(4) or 0)
		r.model:PivotTo(cf)
	end
end)
