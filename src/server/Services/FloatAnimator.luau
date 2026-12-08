local Shared = {}

local STAGE_NAMES = {
	"The Abyss (Stage 10)",
	"Lunar Lagoon (Stage 11)",
	"Future Falls (Stage 12)",
}

local function prepare(model: Model)
	local hasGeometry = false
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			if not descendant.Anchored then
				return
			end
			hasGeometry = true
		end
	end
	if not hasGeometry then
		return
	end

	-- Keep the server's copy stationary. Only the client renders this scenery in motion.
	if model.ModelStreamingMode == Enum.ModelStreamingMode.Default
		or model.ModelStreamingMode == Enum.ModelStreamingMode.Nonatomic
	then
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
		end
	end
	local origin = model:GetPivot()
	local planet = model:GetAttribute("RingOrbitPeriod") and model:FindFirstChild("Planet")
	if planet and planet:IsA("BasePart") then
		local ringCenter = origin:PointToObjectSpace(planet.Position)
		model:SetAttribute("DecorationRingCenter", ringCenter)
		local center = origin * CFrame.new(ringCenter)
		for _, ring in model:GetChildren() do
			if ring:IsA("BasePart") and ring.Name == "Ring" then
				ring:SetAttribute("DecorationRingOffset", center:ToObjectSpace(ring.CFrame))
			end
		end
	end
	model:SetAttribute("DecorationAnimationOrigin", origin)
end

function Shared.OnStart()
	local stages = workspace:WaitForChild("World"):WaitForChild("Stages")
	for _, stageName in STAGE_NAMES do
		local stage = stages:FindFirstChild(stageName)
		local decorations = stage and stage:FindFirstChild("Decorations")
		if not decorations then
			continue
		end
		for _, model in decorations:GetDescendants() do
			if not model:IsA("Model") then
				continue
			end
			if model:GetAttribute("Float") or model:GetAttribute("RingOrbitPeriod")
				or model:GetAttribute("Loop") or model:GetAttribute("Wander") or model:GetAttribute("Patrol")
			then
				prepare(model)
			end
			if model:GetAttribute("Spin") then
				local rotor = model:FindFirstChild("Rotor")
				if rotor and rotor:IsA("Model") then
					prepare(rotor)
				end
			end
		end
	end
end

return Shared
