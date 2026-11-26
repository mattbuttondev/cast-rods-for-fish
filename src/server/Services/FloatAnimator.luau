local Local = {}
local Shared = {}

local RunService = game:GetService("RunService")

type Floater = {
	model: Model,
	base: CFrame,
	amp: number,
	period: number,
	phase: number,
}

local floaters: { Floater } = {}
local seen: { [Model]: boolean } = {}

function Local.Track(model: Model)
	local enabled = model:GetAttribute("Float")
	if seen[model] or enabled == nil or enabled == false then
		return
	end
	seen[model] = true
	local amp = model:GetAttribute("FloatAmp")
	local period = model:GetAttribute("FloatPeriod")
	table.insert(floaters, {
		model = model,
		base = model:GetPivot(),
		amp = if typeof(amp) == "number" then amp else 1,
		period = if typeof(period) == "number" then period else 5,
		phase = math.random() * math.pi * 2,
	})
end

function Shared.OnStart()
	for _, descendant in workspace:GetDescendants() do
		if descendant:IsA("Model") then
			Local.Track(descendant)
		end
	end

	workspace.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("Model") then
			Local.Track(descendant)
		end
	end)

	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for index = #floaters, 1, -1 do
			local floater = floaters[index]
			if not floater.model.Parent then
				table.remove(floaters, index)
				seen[floater.model] = nil
				continue
			end
			local w = (now * 2 * math.pi / floater.period) + floater.phase
			local dy = math.sin(w) * floater.amp
			local tilt = math.sin(w * 0.5) * math.rad(3)
			floater.model:PivotTo(floater.base * CFrame.new(0, dy, 0) * CFrame.Angles(0, 0, tilt))
		end
	end)
end

return Shared
