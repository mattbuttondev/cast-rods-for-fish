--[[
	PlotPetMotion
	Pets placed on plots (Plot.PlacedPets) wander around inside their plot's fence.
	Creatures with legs (Leg... groups) walk on the ground with a stepping gait, the snail (a
	Shell and no legs) creeps along, and everything else swims a little above the ground,
	drifting up and down. They take short trips on gentle curves and pause for a while. They
	stay inside the fence and do not steer around other pets.

	Client only: the server's pet models are anchored and never move, so each client animates
	its own copy. A creature template attribute
	PlotMove = "Walk" | "Float" | "Crawl" overrides the guess.

	PlotPetMotion.LabelAnchor(model) gives an Attachment that glides above the middle of the
	pet: it follows the pet's path and turning but not its bobbing, waddle or flapping parts,
	so overhead labels (PlotPets) stay steady.

	Catch copies of upright creatures are stored lying down (head -X for the hook);
	FishingCreatures.StandUp turns those back to standing for the plot.

	Pets move and turn about the middle of their body, not their pivot (many templates have
	the pivot at the nose, which swung the whole body around the head). Big animals sway and
	breathe more slowly than small ones.
]]

local Local = {}
local Shared = {}

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local FishingCreatures = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("FishingCreatures"))
local PlotsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Plots"))

local TAU = math.pi * 2
local V = Vector3.new

-- speed: studs/s for a 4-stud creature (bigger ones go a little faster); turn: max rad/s;
-- hover: studs off the ground (min, max; a new height each trip); idle: pause at each stop
-- (min, max seconds); trip: how far each wander goes (min, max studs).
local MODES = {
	Walk = { speed = 1.8, turn = 1.8, hover = { 0, 0 }, idle = { 1.2, 4 }, trip = { 4, 12 } },
	Float = { speed = 2.0, turn = 1.2, hover = { 0.9, 2.2 }, idle = { 0.6, 2.5 }, trip = { 5, 14 } },
	Crawl = { speed = 0.5, turn = 0.7, hover = { 0, 0 }, idle = { 2.5, 6 }, trip = { 2, 5 } },
}

local PLACE_LIFT = 0.4 -- PlotPets drops a pet's pivot this far above the clicked ground
local LEG_SWING = 22 -- degrees legs swing fore/aft while walking
local LEG_LIFT = 14 -- degrees a foot lifts as it swings forward
local WADDLE = 2.5 -- degrees four-legged walkers roll side to side with each step
local NEAR = 110
local NEAR_POSE_INTERVAL = 1 / 30
local FAR_POSE_INTERVAL = 1 / 12
local VISIBILITY_INTERVAL = 0.2
local FAR = 220 -- pets further than this hold still
local SCAN_EVERY = 0.75

local PLACED_PET_TAG = "PlacedPlotPet"
local LABEL_GAP = 1.2 -- studs between the top of the pet and its label anchor
local LABEL_FOLLOW = 10 -- how quickly the label anchor catches up (per second)
local TEMPO_SIZE = 6 -- animals bigger than this (studs) sway and breathe slower...
local TEMPO_EXPONENT = 0.4 -- ...by (TEMPO_SIZE / size) ^ this...
local TEMPO_MIN = 0.45 -- ...down to this fraction of the normal pace

type Pet = {
	model: Model,
	creature: any,
	mode: string,
	cfg: any,
	upright: CFrame,
	centre: Vector3, -- middle of the body from the pivot, in the plot frame (X, Z)
	plot: Model,
	pos: Vector3, -- on the ground, under the middle of the body
	yaw: number,
	yawVel: number,
	groundY: number,
	lift: number, -- pivot height above the ground that puts the lowest part on it
	radius: number,
	labelOffset: Vector3, -- label anchor in the pet's frame, from its pivot
	sizeScale: number,
	speed: number,
	stride: number,
	strideRate: number,
	quadruped: boolean,
	target: Vector3?,
	idleUntil: number,
	hover: number,
	hoverTarget: number,
	roll: number,
	pitch: number,
	phase: number,
	nextPose: number,
	nextVisibility: number,
	visible: boolean,
}

local pets: { [Model]: Pet } = {}
local warmingModel: Model? = nil
local nextScan = 0
local anchors: { [Model]: Attachment } = {}
local plotsFolder: Folder? = nil

-- An Attachment (in Terrain) that tracks the spot just above the middle of `model`.
function Shared.LabelAnchor(model: Model): Attachment
	local anchor = anchors[model]
	if anchor and anchor.Parent then
		return anchor
	end
	anchor = Instance.new("Attachment")
	anchor.Name = "PlotPetLabelAnchor"
	anchor.Parent = Workspace.Terrain
	-- Until the pet is picked up by the motion loop, sit over its bounding box.
	local cf, size = model:GetBoundingBox()
	anchor.WorldPosition = cf.Position + V(0, size.Y * 0.5 + LABEL_GAP, 0)
	anchor:SetAttribute("Placed", false)
	anchors[model] = anchor
	model.Destroying:Connect(function()
		Local.DropAnchor(model)
	end)
	return anchor
end

function Local.DropAnchor(model: Model)
	local anchor = anchors[model]
	anchors[model] = nil
	if anchor then
		anchor:Destroy()
	end
end

function Local.CreatureIdOf(model: Model): string?
	return FishingCreatures.IdOf(model)
end

function Local.Mode(model: Model): string
	local creatureId = Local.CreatureIdOf(model)
	local override = if creatureId then FishingCreatures.PlotMove(creatureId) else nil
	if typeof(override) == "string" and MODES[override] then
		return override
	end
	for _, child in model:GetChildren() do
		if child.Name:sub(1, 3) == "Leg" then
			return "Walk"
		end
	end
	if model:FindFirstChild("Shell") then
		return "Crawl"
	end
	return "Float"
end

-- Extents of the creature's rest pose in its plot frame (forward -X, up +Y).
function Local.Extents(creature, upright: CFrame): (Vector3, Vector3)
	local lo, hi = V(math.huge, math.huge, math.huge), V(-math.huge, -math.huge, -math.huge)
	for index, part in creature.parts do
		local rest: CFrame = upright * creature.rests[index]
		local s = part.Size * 0.5
		local half = V(
			math.abs(rest.XVector.X) * s.X + math.abs(rest.YVector.X) * s.Y + math.abs(rest.ZVector.X) * s.Z,
			math.abs(rest.XVector.Y) * s.X + math.abs(rest.YVector.Y) * s.Y + math.abs(rest.ZVector.Y) * s.Z,
			math.abs(rest.XVector.Z) * s.X + math.abs(rest.YVector.Z) * s.Y + math.abs(rest.ZVector.Z) * s.Z
		)
		lo = lo:Min(rest.Position - half)
		hi = hi:Max(rest.Position + half)
	end
	return lo, hi
end

-- Keep each animal's body inside the fence as it turns. Oversized animals can
-- still move along whichever axis has room.
function Local.Clamp(pet: Pet, point: Vector3): Vector3
	local cf, size = PlotsConfig.PlacementFrame(pet.plot)
	local p = cf:PointToObjectSpace(point)
	local rx = math.max(size.X * 0.5 - pet.radius, 0)
	local rz = math.max(size.Z * 0.5 - pet.radius, 0)
	local clamped = cf:PointToWorldSpace(V(math.clamp(p.X, -rx, rx), p.Y, math.clamp(p.Z, -rz, rz)))
	return V(clamped.X, pet.groundY, clamped.Z)
end

function Local.GroundY(model: Model, pivot: CFrame): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { model }
	if plotsFolder then
		for _, plot in plotsFolder:GetChildren() do
			local placed = plot:FindFirstChild("PlacedPets")
			if placed then
				table.insert(exclude, placed)
			end
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(pivot.Position + V(0, 2, 0), V(0, -8, 0), params)
	return if hit then hit.Position.Y else pivot.Y - PLACE_LIFT
end

function Local.Add(model: Model, plot: Model)
	local creatureId = Local.CreatureIdOf(model)
	local creature = FishingCreatures.Wrap(model, creatureId)
	if #creature.parts == 0 then
		return
	end
	local mode = Local.Mode(model)
	local cfg = MODES[mode]
	local upright = if creatureId then FishingCreatures.StandUp(creatureId) else CFrame.identity
	local lo, hi = Local.Extents(creature, upright)
	local length = hi.X - lo.X
	local centre = V((lo.X + hi.X) * 0.5, 0, (lo.Z + hi.Z) * 0.5)
	local pivot = model:GetPivot()
	local standing = pivot * upright:Inverse()
	local look = standing:VectorToWorldSpace(V(-1, 0, 0))
	local middle = standing:PointToWorldSpace(centre)
	local groundY = Local.GroundY(model, pivot)
	local biggest = math.max(length, hi.Y - lo.Y, hi.Z - lo.Z)
	creature.tempo = math.clamp((TEMPO_SIZE / math.max(biggest, 1e-3)) ^ TEMPO_EXPONENT, TEMPO_MIN, 1)

	-- Leg length (hip to the ground) sets the stride: about 0.75 leg lengths per step cycle.
	local legLength = 0
	for _, leg in creature.legs do
		legLength += leg.joint.Position.Y - lo.Y
	end
	legLength = if #creature.legs > 0 then legLength / #creature.legs else -lo.Y
	local hover = cfg.hover[1] + math.random() * (cfg.hover[2] - cfg.hover[1])

	local pet: Pet = {
		model = model,
		creature = creature,
		mode = mode,
		cfg = cfg,
		upright = upright,
		centre = centre,
		plot = plot,
		pos = V(middle.X, groundY, middle.Z),
		yaw = math.atan2(look.Z, -look.X),
		yawVel = 0,
		groundY = groundY,
		lift = -lo.Y,
		radius = math.max(hi.X - lo.X, hi.Z - lo.Z) * 0.5,
		labelOffset = V(0, hi.Y + LABEL_GAP, 0),
		sizeScale = math.clamp(length / 4, 0.8, 1.5),
		speed = 0,
		stride = 0,
		strideRate = TAU / math.max(0.75 * legLength, 0.3),
		quadruped = #creature.legs == 4,
		target = nil,
		idleUntil = os.clock() + 1 + math.random() * 4,
		hover = hover,
		hoverTarget = hover,
		roll = 0,
		pitch = 0,
		phase = math.random() * TAU,
		nextPose = os.clock() + math.random() * NEAR_POSE_INTERVAL,
		nextVisibility = 0,
		visible = false,
	}
	-- Start inside the roaming area (a pet placed near the fence would jump on its first step).
	pet.pos = Local.Clamp(pet, pet.pos)
	pets[model] = pet
end

local function unionsAreReady(unions: { PartOperation }): boolean
	for _, union in unions do
		local expected = union:GetAttribute("PlotPetMeshSize")
		-- MeshSize is computed from local geometry. Size itself arrives with the instance.
		if typeof(expected) ~= "Vector3" or expected.Magnitude == 0
			or (union.MeshSize - expected).Magnitude > math.max(0.0001, expected.Magnitude * 0.0001) then
			return false
		end
	end
	return true
end

local function prepareUnionDraws(unions: { PartOperation }, playerGui: PlayerGui)
	-- Keep one small render target alive through two frames to prime union draws.
	-- Only one pixel of its faint image intersects the edge of the screen.
	local screen = Instance.new("ScreenGui")
	screen.Name = "PlotPetGeometryWarmup"
	screen.ScreenInsets = Enum.ScreenInsets.None
	screen.ClipToDeviceSafeArea = false
	screen.DisplayOrder = -100
	local viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.fromOffset(128, 128)
	viewport.Position = UDim2.new(1, -1, 1, -1)
	viewport.BackgroundTransparency = 1
	viewport.ImageTransparency = 0.98
	viewport.Parent = screen

	local columns = math.ceil(math.sqrt(#unions))
	local center = (columns - 1) / 2
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	camera.CFrame = CFrame.new(0, 0, columns * 1.7 + 2)
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	for index, union in unions do
		local copy = union:Clone()
		if not copy then
			continue
		end
		copy:ClearAllChildren()
		copy.Size = copy.Size * (0.8 / math.max(copy.Size.X, copy.Size.Y, copy.Size.Z))
		local x = (index - 1) % columns
		local y = math.floor((index - 1) / columns)
		copy.CFrame = CFrame.new(x - center, center - y, 0) * CFrame.Angles(0.3, 0.4, 0)
		copy.Transparency = 0
		copy.Anchored = true
		copy.Parent = viewport
	end
	screen.Parent = playerGui
	RunService.PreRender:Wait()
	RunService.PreRender:Wait()
	RunService.PreRender:Wait()
	screen:Destroy()
end

function Local.TryAdd(model: Model, plot: Model)
	if pets[model] or warmingModel then
		return
	end
	local expected = model:GetAttribute("PlotPetDescendantCount")
	if typeof(expected) ~= "number" then
		Local.Add(model, plot)
		return
	end

	local descendants = model:GetDescendants()
	if #descendants < expected then
		return
	end
	local unions: { PartOperation } = {}
	for _, descendant in descendants do
		if descendant:IsA("PartOperation") then
			table.insert(unions, descendant)
		end
	end

	local function reveal()
		local folder = model.Parent
		if not folder or folder.Parent ~= plot or not model:IsDescendantOf(Workspace) then
			return
		end
		for _, descendant in descendants do
			if not descendant:IsDescendantOf(model) then
				return
			end
		end
		if not unionsAreReady(unions) then
			return
		end
		for _, descendant in descendants do
			if descendant:IsA("BasePart") then
				descendant.Transparency = descendant:GetAttribute("PlotPetTransparency") or 0
			end
		end
		-- Wrap reads the authored transparency for animated creature effects.
		Local.Add(model, plot)
		model:SetAttribute("PlotPetReady", true)
	end

	if #unions == 0 then
		reveal()
		return
	end
	if not unionsAreReady(unions) then
		return
	end
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	warmingModel = model
	task.defer(function()
		prepareUnionDraws(unions, playerGui)
		warmingModel = nil
		if CollectionService:HasTag(model, PLACED_PET_TAG) then
			reveal()
		end
		nextScan = 0
	end)
end

function Local.Scan()
	if not plotsFolder then
		local world = Workspace:FindFirstChild("World")
		local lobby = world and world:FindFirstChild("Lobby")
		local found = lobby and lobby:FindFirstChild("Plots")
		plotsFolder = if found and found:IsA("Folder") then found else nil
		if not plotsFolder then
			return
		end
	end
	for model, _pet in pets do
		if not model:IsDescendantOf(Workspace) then
			pets[model] = nil
			Local.DropAnchor(model)
		end
	end
	for _, plot in (plotsFolder :: Folder):GetChildren() do
		local placed = plot:IsA("Model") and plot:FindFirstChild("PlacedPets")
		if placed then
			for _, model in placed:GetChildren() do
				if model:IsA("Model") then
					Local.TryAdd(model, plot :: Model)
				end
			end
		end
	end
end

-- A short trip from where the pet is, mostly ahead of it. Other pets are ignored.
function Local.PickTarget(pet: Pet)
	local cfg = pet.cfg
	local best, bestScore = nil, -math.huge
	for _ = 1, 10 do
		local turn = (math.random() * 2 - 1) * math.pi * 0.75
		local heading = pet.yaw + turn
		local distance = cfg.trip[1] + math.random() * (cfg.trip[2] - cfg.trip[1])
		local p = Local.Clamp(pet, pet.pos + V(-math.cos(heading), 0, math.sin(heading)) * distance)
		local travel = (p - pet.pos).Magnitude
		-- A real trip (not squashed against the fence), and a gentle turn.
		local score = math.min(travel, cfg.trip[1]) - math.abs(turn) * 0.8
		if score > bestScore then
			best, bestScore = p, score
		end
	end
	pet.target = best
	pet.hoverTarget = cfg.hover[1] + math.random() * (cfg.hover[2] - cfg.hover[1])
end

function Local.WrapAngle(a: number): number
	return (a + math.pi) % TAU - math.pi
end

function Local.Step(pet: Pet, dt: number, now: number)
	local cfg = pet.cfg
	local maxSpeed = cfg.speed * pet.sizeScale

	local desiredSpeed = 0
	local desiredYawVel = 0
	if pet.target then
		local to = pet.target - pet.pos
		local distance = to.Magnitude
		if distance < 0.4 then
			pet.target = nil
			pet.idleUntil = now + cfg.idle[1] + math.random() * (cfg.idle[2] - cfg.idle[1])
		else
			local dir = to / distance
			local diff = Local.WrapAngle(math.atan2(dir.Z, -dir.X) - pet.yaw)
			desiredYawVel = math.clamp(diff * 1.2, -cfg.turn, cfg.turn)
			-- Keep moving through turns (a curve, not a spin on the spot), slower when the
			-- turn is sharp, and ease in to the stop.
			desiredSpeed = maxSpeed * (0.3 + 0.7 * math.max(0, math.cos(diff))) * math.min(1, distance / 1.5)
		end
	elseif now >= pet.idleUntil then
		Local.PickTarget(pet)
	end

	pet.yawVel += (desiredYawVel - pet.yawVel) * math.min(1, dt * 3)
	pet.yaw += pet.yawVel * dt
	pet.speed += (desiredSpeed - pet.speed) * math.min(1, dt * 1.5)

	local forward = V(-math.cos(pet.yaw), 0, math.sin(pet.yaw))
	pet.pos = Local.Clamp(pet, pet.pos + forward * pet.speed * dt)
	pet.stride += pet.speed * dt * pet.strideRate

	if pet.mode == "Float" then
		local climb = (pet.hoverTarget - pet.hover) * math.min(1, dt * 0.6)
		pet.hover += climb
		-- Bank gently into turns and tip the nose with the climb.
		pet.roll += (math.clamp(-pet.yawVel * 0.18, -0.15, 0.15) - pet.roll) * math.min(1, dt * 2)
		pet.pitch += (math.clamp(climb / math.max(dt, 1e-3) * 0.25, -0.15, 0.15) - pet.pitch) * math.min(1, dt * 2)
	end
end

-- Glide the label anchor to above the pet's middle (path and heading only, no bob or tilt).
function Local.MoveAnchor(pet: Pet, dt: number)
	local anchor = anchors[pet.model]
	if not anchor then
		return
	end
	local hover = if pet.mode == "Float" then pet.hover else 0
	local goal = (CFrame.new(pet.pos.X, pet.groundY + pet.lift + hover, pet.pos.Z) * CFrame.Angles(0, pet.yaw, 0))
		:PointToWorldSpace(pet.labelOffset)
	if anchor:GetAttribute("Placed") then
		anchor.WorldPosition = anchor.WorldPosition:Lerp(goal, math.min(1, dt * LABEL_FOLLOW))
	else
		anchor.WorldPosition = goal
		anchor:SetAttribute("Placed", true)
	end
end

function Local.Pose(pet: Pet, now: number)
	local cfg = pet.cfg
	local pace = math.clamp(pet.speed / (cfg.speed * pet.sizeScale), 0, 1)
	local height = pet.groundY + pet.lift
	local thrash = 0
	local gait = nil
	local roll, pitch = pet.roll, pet.pitch
	if pet.mode == "Float" then
		height += pet.hover + math.sin(now * 0.9 + pet.phase) * 0.12
		thrash = 0.15 * pace
	elseif pet.mode == "Walk" then
		-- Legs step at full size once moving and settle as the pet stops.
		local step = math.clamp(pace * 2.5, 0, 1)
		gait = { stride = pet.stride, swing = LEG_SWING * step, lift = LEG_LIFT * step }
		-- The body rises a touch mid-step and four-legged walkers waddle.
		height += math.abs(math.sin(pet.stride)) * 0.03 * pet.lift * step
		if pet.quadruped then
			roll += math.rad(WADDLE) * math.sin(pet.stride) * step
		end
	end
	local frame = CFrame.new(pet.pos.X, height, pet.pos.Z)
		* CFrame.Angles(0, pet.yaw, 0)
		* CFrame.Angles(roll, 0, -pitch)
		* CFrame.new(-pet.centre)
	pet.creature:Pose(frame * pet.upright, thrash, gait)
end

function Shared.OnStart()
	CollectionService:GetInstanceAddedSignal(PLACED_PET_TAG):Connect(function()
		nextScan = 0
	end)
	CollectionService:GetInstanceRemovedSignal(PLACED_PET_TAG):Connect(function(model)
		if not model:IsA("Model") then
			return
		end
		pets[model] = nil
		Local.DropAnchor(model)
		-- Streaming can reuse the same client instance when it comes back.
		if model:GetAttribute("PlotPetReady") then
			model:SetAttribute("PlotPetReady", nil)
			for _, descendant in model:GetDescendants() do
				if descendant:IsA("BasePart") then
					descendant.Transparency = 1
				end
			end
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		if now >= nextScan then
			nextScan = now + SCAN_EVERY
			Local.Scan()
		end
		dt = math.min(dt, 0.1)
		local camera = Workspace.CurrentCamera
		local eye = if camera then camera.CFrame.Position else Vector3.zero
		for model, pet in pets do
			if not model.Parent then
				pets[model] = nil
				Local.DropAnchor(model)
				continue
			end
			local distance = (pet.pos - eye).Magnitude
			if distance > FAR then
				continue
			end
			if camera and now >= pet.nextVisibility then
				pet.nextVisibility = now + VISIBILITY_INTERVAL
				local point = camera:WorldToViewportPoint(pet.pos + V(0, pet.lift + pet.hover, 0))
				local padding = math.clamp(pet.radius * camera.ViewportSize.Y / math.max(1, point.Z), 60, 250)
				local size = camera.ViewportSize
				pet.visible = distance < pet.radius * 2 or (point.Z > 0
					and point.X >= -padding and point.X <= size.X + padding
					and point.Y >= -padding and point.Y <= size.Y + padding)
			end
			Local.Step(pet, dt, now)
			if pet.visible and now >= pet.nextPose then
				local interval = if distance <= NEAR then NEAR_POSE_INTERVAL else FAR_POSE_INTERVAL
				pet.nextPose = math.max(pet.nextPose + interval, now)
				Local.Pose(pet, now)
			end
			if pet.visible then
				Local.MoveAnchor(pet, dt)
			end
		end
	end)
end

return Shared
