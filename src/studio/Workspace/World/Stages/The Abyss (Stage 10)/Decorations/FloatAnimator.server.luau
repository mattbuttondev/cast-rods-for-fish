-- Gently bobs decoration models tagged with the "Float" attribute.
-- Optional attributes: FloatAmp (studs, default 1), FloatPeriod (seconds, default 5).
local RunService = game:GetService("RunService")
local decorations = script.Parent

local floaters = {}
for _, m in ipairs(decorations:GetDescendants()) do
	if m:IsA("Model") and m:GetAttribute("Float") then
		table.insert(floaters, {
			model = m,
			base = m:GetPivot(),
			amp = m:GetAttribute("FloatAmp") or 1,
			period = m:GetAttribute("FloatPeriod") or 5,
			phase = math.random() * math.pi * 2,
		})
	end
end

RunService.Heartbeat:Connect(function()
	local t = os.clock()
	for _, f in ipairs(floaters) do
		local w = (t * 2 * math.pi / f.period) + f.phase
		local dy = math.sin(w) * f.amp
		local tilt = math.sin(w * 0.5) * math.rad(3)
		f.model:PivotTo(f.base * CFrame.new(0, dy, 0) * CFrame.Angles(0, 0, tilt))
	end
end)
