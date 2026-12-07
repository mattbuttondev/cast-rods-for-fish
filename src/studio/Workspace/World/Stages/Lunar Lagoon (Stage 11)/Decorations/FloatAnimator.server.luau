-- Bobs decorations and turns rings around their planet centers.
-- Optional attributes: FloatAmp (studs, default 1), FloatPeriod (seconds, default 5).
local RunService = game:GetService("RunService")
local decorations = script.Parent

local floaters = {}
for _, m in ipairs(decorations:GetDescendants()) do
	local orbitPeriod = m:GetAttribute("RingOrbitPeriod")
	-- Ringed planets are animated here, outside the shared FloatAnimator.
	if m:IsA("Model") and (orbitPeriod or m:GetAttribute("Float")) then
		local base = m:GetPivot()
		local floater = {
			model = m,
			base = base,
			amp = m:GetAttribute("FloatAmp") or 1,
			period = m:GetAttribute("FloatPeriod") or 5,
			phase = math.random() * math.pi * 2,
		}
		local planet = orbitPeriod and m:FindFirstChild("Planet")
		if planet and planet:IsA("BasePart") then
			floater.orbitPeriod = orbitPeriod
			floater.ringCenter = CFrame.new(base:PointToObjectSpace(planet.Position))
			floater.rings = {}
			local center = base * floater.ringCenter
			for _, part in ipairs(m:GetChildren()) do
				if part:IsA("BasePart") and part.Name == "Ring" then
					table.insert(floater.rings, {
						part = part,
						offset = center:ToObjectSpace(part.CFrame),
					})
				end
			end
		end
		table.insert(floaters, floater)
	end
end

local start = os.clock()
RunService.Heartbeat:Connect(function()
	local t = os.clock()
	for _, f in ipairs(floaters) do
		local w = (t * 2 * math.pi / f.period) + f.phase
		local dy = math.sin(w) * f.amp
		local tilt = math.sin(w * 0.5) * math.rad(3)
		local pivot = f.base * CFrame.new(0, dy, 0) * CFrame.Angles(0, 0, tilt)
		f.model:PivotTo(pivot)

		if f.rings then
			local angle = ((t - start) % f.orbitPeriod) * (2 * math.pi / f.orbitPeriod)
			local ringFrame = pivot * f.ringCenter * CFrame.Angles(0, angle, 0)
			for _, ring in ipairs(f.rings) do
				ring.part.CFrame = ringFrame * ring.offset
			end
		end
	end
end)
