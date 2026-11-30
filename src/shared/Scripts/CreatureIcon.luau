--[[
	CreatureIcon
	One way to picture an animal in a ViewportFrame, shared by every GUI (Index, plot panel,
	sell shop, admin catch picker, hotbar) so they all match.

		CreatureIcon.Mount(view, creatureId or creatureModel, decorate?)   -- replaces what the view showed
		CreatureIcon.Clear(view)

	The look:
	  - Side-on three-quarter view with the head toward the right of the frame (templates
	    face -X, so the camera sits on their -Z side, turned YAW toward the head and raised
	    PITCH). Flat creatures (rays, starfish...) are seen more from above so they aren't
	    a sliver.
	  - Framed on the creature's actual parts as seen from that angle (not its axis box),
	    centred, filling FILL of the frame's shorter side; refits when the frame resizes.
	  - A warm key light from the camera's upper left plus a cool ambient, so the voxel
	    blocks read with distinct lit / shaded sides.
]]

local Local = {}
local Shared = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- No requires on purpose: the hotbar (Satchel package, sandboxed, can't require this) carries
-- a copy of this file's source. After changing this file, re-copy it into Satchel
-- (see the BEGIN/END CreatureIcon markers in its source).

local RunService = game:GetService("RunService")

local MODEL_NAME = "CreatureIcon"
local CAMERA_NAME = "CreatureIconCamera"

local YAW = math.rad(32) -- turned from side-on toward the head
local PITCH = math.rad(14) -- looking down a little
local FLAT_PITCH = math.rad(42) -- for creatures much wider than they are tall
local FLAT_RATIO = 0.5 -- height / sideways width below this counts as flat...
local FLAT_SPAN = 0.6 -- ...when the sideways width is at least this much of the length
local FOV = 20 -- narrow, so there's little perspective distortion
local FILL = 0.86 -- the creature spans this much of the frame

local AMBIENT = Color3.fromRGB(122, 128, 142)
local LIGHT_COLOR = Color3.fromRGB(255, 246, 232)

-- view -> what's mounted, for refits on resize
Local.Mounted = setmetatable({}, { __mode = "k" }) :: { [ViewportFrame]: { model: Model, conn: RBXScriptConnection } }

function Local.Strip(model: Model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("JointInstance") or descendant:IsA("WeldConstraint") then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
		elseif
			descendant:IsA("ParticleEmitter")
			or descendant:IsA("Trail")
			or descendant:IsA("Beam")
			or descendant:IsA("Light")
		then
			descendant.Enabled = false
		end
	end
end

-- Every corner of every part, relative to the model's pivot.
function Local.Corners(model: Model): { Vector3 }
	local corners = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 0.99 then
			local half = part.Size / 2
			local cf = part.CFrame
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						table.insert(corners, cf:PointToWorldSpace(Vector3.new(sx * half.X, sy * half.Y, sz * half.Z)))
					end
				end
			end
		end
	end
	return corners
end

-- Direction from the creature to the camera.
function Local.ViewDirection(corners: { Vector3 }): Vector3
	local min, max = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in corners do
		min, max = min:Min(p), max:Max(p)
	end
	local size = max - min
	-- Flat = thin compared with its sideways span, and that span is a real wingspan / coil
	-- (not just fins on a long body): rays, coiled snakes, moths.
	local flat = size.Y < FLAT_RATIO * size.Z and size.Z >= FLAT_SPAN * size.X
	local pitch = if flat then FLAT_PITCH else PITCH
	-- Side-on from -Z puts -X (the head) on the right; turn toward -X by YAW.
	local horizontal = Vector3.new(-math.sin(YAW), 0, -math.cos(YAW))
	return (horizontal * math.cos(pitch) + Vector3.yAxis * math.sin(pitch)).Unit
end

function Local.Fit(view: ViewportFrame, model: Model)
	local camera = view:FindFirstChild(CAMERA_NAME) :: Camera?
	if not camera then
		return
	end
	local corners = Local.Corners(model)
	if #corners == 0 then
		return
	end
	local toCamera = Local.ViewDirection(corners)
	local basis = CFrame.lookAt(Vector3.zero, -toCamera)
	local right, up = basis.RightVector, basis.UpVector

	-- Extents across the screen, then how far back the camera must sit to fit them.
	local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
	local sumDepth = 0
	for _, p in corners do
		local x, y = p:Dot(right), p:Dot(up)
		minX, maxX = math.min(minX, x), math.max(maxX, x)
		minY, maxY = math.min(minY, y), math.max(maxY, y)
		sumDepth += p:Dot(toCamera)
	end
	local cx, cy = (minX + maxX) / 2, (minY + maxY) / 2
	local centre = right * cx + up * cy + toCamera * (sumDepth / #corners)

	local size = view.AbsoluteSize
	local aspect = if size.X > 0 and size.Y > 0 then size.X / size.Y else 1
	local tanV = math.tan(math.rad(FOV) / 2) * FILL
	local tanH = tanV * aspect
	local distance = 0
	for _, p in corners do
		local towards = (p - centre):Dot(toCamera) -- how much nearer the camera this corner is
		local dx = math.abs(p:Dot(right) - cx)
		local dy = math.abs(p:Dot(up) - cy)
		distance = math.max(distance, towards + dx / tanH, towards + dy / tanV)
	end

	camera.FieldOfView = FOV
	camera.CFrame = CFrame.lookAt(centre + toCamera * distance, centre)
	-- Key light from the camera's upper left, travelling down-right into the scene.
	local camCf = camera.CFrame
	view.LightDirection = (camCf.LookVector - camCf.UpVector * 0.9 + camCf.RightVector * 0.55).Unit
end

local watched: { [ViewportFrame]: { source: string, decorate: ((Model) -> ())?, loaded: boolean } } = {}
local scanConnection: RBXScriptConnection?

local function clearModel(view: ViewportFrame)
	local mounted = Local.Mounted[view]
	if mounted then
		mounted.conn:Disconnect()
		Local.Mounted[view] = nil
	end
	for _, child in view:GetChildren() do
		if child.Name == MODEL_NAME or child.Name == CAMERA_NAME then
			child:Destroy()
		end
	end
	view.CurrentCamera = nil
end

function Shared.Clear(view: ViewportFrame)
	watched[view] = nil
	clearModel(view)
end

-- Shows creature `id` in `view`. Returns the model (or nil for an unknown id).
-- `source`: a catalog id (its template is used), or a creature Model built from a template
-- (e.g. the one on a hotbar tool, already recoloured for its mutation; its pivot carries the
-- template's orientation). `decorate(model)` runs on the clone before framing (recolouring).
local function mount(view: ViewportFrame, source: string | Model, decorate: ((Model) -> ())?): Model?
	clearModel(view)
	local template: Instance? = nil
	if typeof(source) == "Instance" then
		template = source
	elseif typeof(source) == "string" then
		local models = ReplicatedStorage:FindFirstChild("Assets")
		models = models and models:FindFirstChild("Models")
		local creatures = models and models:FindFirstChild("Creatures")
		template = creatures and creatures:FindFirstChild(source)
	end
	if not (template and template:IsA("Model")) then
		return nil
	end
	local model = template:Clone()
	model.Name = MODEL_NAME
	Local.Strip(model)
	model:PivotTo(CFrame.new()) -- templates are axis-aligned, head toward -X
	if decorate then
		decorate(model)
	end
	model.Parent = view

	local camera = Instance.new("Camera")
	camera.Name = CAMERA_NAME
	camera.Parent = view
	view.CurrentCamera = camera
	view.Ambient = AMBIENT
	view.LightColor = LIGHT_COLOR

	Local.Fit(view, model)
	Local.Mounted[view] = {
		model = model,
		conn = view:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			Local.Fit(view, model)
		end),
	}
	return model
end

function Shared.Mount(view: ViewportFrame, source: string | Model, decorate: ((Model) -> ())?): Model?
	watched[view] = nil
	return mount(view, source, decorate)
end

local function isVisible(view: ViewportFrame): boolean
	local camera = workspace.CurrentCamera
	if not camera then
		return false
	end
	local topLeft = view.AbsolutePosition:Max(Vector2.zero)
	local bottomRight = (view.AbsolutePosition + view.AbsoluteSize):Min(camera.ViewportSize)
	local item: Instance? = view
	while item do
		if item:IsA("GuiObject") then
			if not item.Visible then
				return false
			end
			if item.ClipsDescendants or item:IsA("ScrollingFrame") then
				topLeft = topLeft:Max(item.AbsolutePosition)
				bottomRight = bottomRight:Min(item.AbsolutePosition + item.AbsoluteSize)
			end
		elseif item:IsA("LayerCollector") then
			return item.Enabled and bottomRight.X > topLeft.X and bottomRight.Y > topLeft.Y
		end
		item = item.Parent
	end
	return false
end

function Shared.Watch(view: ViewportFrame, id: string, decorate: ((Model) -> ())?)
	Shared.Clear(view)
	watched[view] = { source = id, decorate = decorate, loaded = false }
	if scanConnection then
		return
	end

	local elapsed = 0.08
	scanConnection = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.08 then
			return
		end
		elapsed = 0
		local mounted = 0
		for frame, preview in watched do
			if not frame.Parent or not frame:IsDescendantOf(game) then
				Shared.Clear(frame)
			elseif isVisible(frame) then
				if not preview.loaded and mounted < 4 then
					preview.loaded = mount(frame, preview.source, preview.decorate) ~= nil
					mounted += 1
				end
			elseif preview.loaded then
				clearModel(frame)
				preview.loaded = false
			end
		end
		if not next(watched) then
			scanConnection:Disconnect()
			scanConnection = nil
		end
	end)
end

return Shared
