local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CreatureVariants = require(ReplicatedStorage.Scripts.CreatureVariants)

local Shared = {}
local TAG = CreatureVariants.RainbowGradientTag
local UPDATE_INTERVAL = 1 / 24
local ANIMATION_DISTANCE = 200
local PARTS_PER_UPDATE = 1200
local CYCLE_DURATION = 4
local GRADIENT_AXIS = Vector3.new(1, 0.28, 0.12).Unit
local HUE_SPAN = 0.72

type Sample = { part: BasePart, offset: number, value: number }
type Gradient = {
	model: Model,
	anchor: BasePart?,
	samples: { Sample }?,
	centre: Vector3,
	radius: number,
	lastUpdate: number,
	distance: number,
}

local tracked: { [Model]: Gradient } = {}
local visible: { Gradient } = {}

local function track(instance: Instance)
	if instance:IsA("Model") then
		tracked[instance] = {
			model = instance,
			centre = Vector3.zero,
			radius = 0,
			lastUpdate = 0,
			distance = 0,
		}
	end
end

local function bind(gradient: Gradient, anchor: BasePart)
	local pivot = gradient.model:GetPivot()
	local samples: { Sample } = {}
	local min, max = math.huge, -math.huge
	for _, part in gradient.model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local offset = pivot:PointToObjectSpace(part.Position):Dot(GRADIENT_AXIS)
			local color = part.Color
			local light = color.R * 0.299 + color.G * 0.587 + color.B * 0.114
			min, max = math.min(min, offset), math.max(max, offset)
			table.insert(samples, { part = part, offset = offset, value = 0.36 + math.sqrt(light) * 0.64 })
		end
	end
	if #samples == 0 then
		return
	end

	local span = math.max(max - min, 0.001)
	for _, sample in samples do
		sample.offset = (sample.offset - min) / span * HUE_SPAN
	end
	local bounds, size = gradient.model:GetBoundingBox()
	gradient.centre = anchor.CFrame:PointToObjectSpace(bounds.Position)
	gradient.radius = size.Magnitude * 0.5
	gradient.samples = samples
end

local function collectVisible(camera: Camera)
	table.clear(visible)
	local cameraPosition = camera.CFrame.Position
	local viewport = camera.ViewportSize
	for model, gradient in tracked do
		if not model:IsDescendantOf(Workspace) then
			continue
		end
		-- The catch animation moves part CFrames without moving the model pivot.
		local anchor = gradient.anchor
		if not anchor or not anchor:IsDescendantOf(model) then
			anchor = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
			if not anchor then
				continue
			end
			gradient.anchor = anchor
			gradient.samples = nil
			gradient.centre = Vector3.zero
			gradient.radius = 0
		end
		local position = anchor.CFrame:PointToWorldSpace(gradient.centre)
		local distance = (cameraPosition - position).Magnitude
		if distance > ANIMATION_DISTANCE + gradient.radius then
			continue
		end
		local point = camera:WorldToViewportPoint(position)
		local radius = if gradient.samples then gradient.radius else 24
		if distance > radius then
			local padding = radius * viewport.Y / math.max(1, point.Z)
			if point.Z <= 0 or point.X < -padding or point.X > viewport.X + padding
				or point.Y < -padding or point.Y > viewport.Y + padding
			then
				continue
			end
		end
		if not gradient.samples then
			bind(gradient, anchor)
		end
		if gradient.samples then
			gradient.distance = distance
			table.insert(visible, gradient)
		end
	end
end

local function paint(phase: number, now: number)
	-- A whole animal shares one phase. Spread busy scenes over consecutive ticks without
	-- splitting an individual animal's update or starving models further from the camera.
	table.sort(visible, function(a, b)
		if a.lastUpdate == b.lastUpdate then
			return a.distance < b.distance
		end
		return a.lastUpdate < b.lastUpdate
	end)
	local used = 0
	for _, gradient in visible do
		local samples = gradient.samples
		if not samples then
			continue
		end
		if used > 0 and used + #samples > PARTS_PER_UPDATE then
			break
		end
		gradient.lastUpdate = now
		used += #samples
		for _, sample in samples do
			sample.part.Color = Color3.fromHSV((sample.offset - phase) % 1, 0.72, sample.value)
		end
	end
end

function Shared.OnStart()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(track)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
		if instance:IsA("Model") then
			tracked[instance] = nil
		end
	end)
	for _, instance in CollectionService:GetTagged(TAG) do
		track(instance)
	end

	local nextUpdate = 0
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		local camera = Workspace.CurrentCamera
		if now < nextUpdate or not camera or not next(tracked) then
			return
		end
		nextUpdate = now + UPDATE_INTERVAL
		collectVisible(camera)
		paint((now / CYCLE_DURATION) % 1, now)
	end)
end

return Shared
