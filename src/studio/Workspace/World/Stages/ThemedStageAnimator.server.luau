-- Motion for the themed stages (StageNumber 13+: Viking Fjords, Pirates Paradise, Samurai Springs).
-- Older stages keep their own Decorations.FloatAnimator. Attributes on decoration models:
--   Float (FloatAmp, FloatPeriod): gentle bob and sway
--   Spin (rad/s) + SpinAxis "X" | "Y" | "Z" (default "Z"): turn the model's "Rotor" model
--   Rock (RockAngle degrees, RockPeriod seconds): rock about the local Z axis (rocking horse)
--   Sail: travel a stadium loop round the river, nose = local -X
--     SailEast, SailWest (x of the two turn centres), SailZ (river centre), SailR (turn radius),
--     SailSpeed (studs/s), SailPhase (0..1 of the loop), SailY (pivot height), SailBob (studs)
local RunService = game:GetService("RunService")

local stages = script.Parent
local MIN_STAGE = 13

local floaters, spinners, rockers, sailors = {}, {}, {}, {}

local function scan(stage: Instance)
	if (stage:GetAttribute("StageNumber") or 0) < MIN_STAGE then
		return
	end
	local deco = stage:FindFirstChild("Decorations")
	if not deco then
		return
	end
	for _, m in ipairs(deco:GetDescendants()) do
		if not m:IsA("Model") then
			continue
		end
		if m:GetAttribute("Sail") then
			local east, west, r = m:GetAttribute("SailEast"), m:GetAttribute("SailWest"), m:GetAttribute("SailR") or 18
			local straight = east - west
			local loop = 2 * straight + 2 * math.pi * r
			table.insert(sailors, {
				model = m,
				east = east, west = west, r = r, straight = straight, loop = loop,
				zc = m:GetAttribute("SailZ") or -236,
				y = m:GetAttribute("SailY") or 0,
				bob = m:GetAttribute("SailBob") or 0.3,
				speed = m:GetAttribute("SailSpeed") or 8,
				phase = (m:GetAttribute("SailPhase") or 0) * loop,
				seed = math.random() * 10,
			})
		elseif m:GetAttribute("Float") then
			table.insert(floaters, {
				model = m, base = m:GetPivot(),
				amp = m:GetAttribute("FloatAmp") or 1,
				period = m:GetAttribute("FloatPeriod") or 5,
				phase = math.random() * math.pi * 2,
			})
		end
		if m:GetAttribute("Rock") then
			table.insert(rockers, {
				model = m, base = m:GetPivot(),
				angle = math.rad(m:GetAttribute("RockAngle") or 9),
				period = m:GetAttribute("RockPeriod") or 2.4,
				phase = math.random() * math.pi * 2,
			})
		end
		local rotor = m:FindFirstChild("Rotor")
		if m:GetAttribute("Spin") and rotor and rotor:IsA("Model") then
			table.insert(spinners, {
				model = m, rotor = rotor,
				offset = m:GetPivot():ToObjectSpace(rotor:GetPivot()),
				speed = m:GetAttribute("Spin"),
				axis = m:GetAttribute("SpinAxis") or "Z",
			})
		end
	end
end

for _, stage in ipairs(stages:GetChildren()) do
	scan(stage)
end

-- stadium loop: west along the north lane, round the west turn, east along the south lane, round the east turn
local function track(s: number, a)
	local r = a.r
	s %= a.loop
	if s < a.straight then
		return Vector3.new(a.east - s, 0, a.zc - r), Vector3.new(-1, 0, 0), 0
	end
	s -= a.straight
	if s < math.pi * r then
		local t = s / r
		return Vector3.new(a.west - r * math.sin(t), 0, a.zc - r * math.cos(t)), Vector3.new(-math.cos(t), 0, math.sin(t)), 1
	end
	s -= math.pi * r
	if s < a.straight then
		return Vector3.new(a.west + s, 0, a.zc + r), Vector3.new(1, 0, 0), 0
	end
	s -= a.straight
	local t = s / r
	return Vector3.new(a.east + r * math.sin(t), 0, a.zc + r * math.cos(t)), Vector3.new(math.cos(t), 0, -math.sin(t)), 1
end

local function spinRot(axis: string, angle: number): CFrame
	if axis == "X" then
		return CFrame.Angles(angle, 0, 0)
	elseif axis == "Y" then
		return CFrame.Angles(0, angle, 0)
	end
	return CFrame.Angles(0, 0, angle)
end

RunService.Heartbeat:Connect(function()
	local t = os.clock()
	for _, a in ipairs(sailors) do
		local pos, dir, turn = track(t * a.speed + a.phase, a)
		pos += Vector3.new(0, a.y + math.sin(t * 1.4 + a.seed) * a.bob, 0)
		-- nose is local -X; lean a little into the turns and roll on the swell
		local cf = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, -math.pi / 2, 0)
		a.model:PivotTo(cf * CFrame.Angles(math.rad(6) * turn + math.sin(t * 1.1 + a.seed) * math.rad(2), 0, 0))
	end
	for _, f in ipairs(floaters) do
		local w = (t * 2 * math.pi / f.period) + f.phase
		f.model:PivotTo(f.base * CFrame.new(0, math.sin(w) * f.amp, 0) * CFrame.Angles(0, 0, math.sin(w * 0.5) * math.rad(3)))
	end
	for _, r in ipairs(rockers) do
		r.model:PivotTo(r.base * CFrame.Angles(0, 0, math.sin(t * 2 * math.pi / r.period + r.phase) * r.angle))
	end
	for _, s in ipairs(spinners) do
		s.rotor:PivotTo(s.model:GetPivot() * s.offset * spinRot(s.axis, t * s.speed))
	end
end)
