local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Motion = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("DecorationMotion"))

Motion.Start(script, function(model, origin)
	local orbitPeriod = model:GetAttribute("RingOrbitPeriod")
	if not orbitPeriod and not model:GetAttribute("Float") then
		return nil
	end
	local bob = Motion.Bob(model, origin)
	local ringCenter = model:GetAttribute("DecorationRingCenter")
	if not orbitPeriod or typeof(ringCenter) ~= "Vector3" then
		return function(now)
			model:PivotTo(bob(now))
		end
	end

	local ringOffsets: { [BasePart]: CFrame } = {}
	for _, part in model:GetChildren() do
		local offset = part:GetAttribute("DecorationRingOffset")
		if part:IsA("BasePart") and typeof(offset) == "CFrame" then
			ringOffsets[part] = offset
		end
	end
	return function(now)
		local pivot = bob(now)
		model:PivotTo(pivot)
		local angle = now % orbitPeriod * 2 * math.pi / orbitPeriod
		local ringFrame = pivot * CFrame.new(ringCenter) * CFrame.Angles(0, angle, 0)
		for ring, offset in ringOffsets do
			ring.CFrame = ringFrame * offset
		end
	end
end)
