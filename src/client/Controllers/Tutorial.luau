--[[
	Tutorial (client)
	Onboarding for new players, driven by player data `tutorialStep` (Configs/Tutorial). The
	server finishes steps; this only shows the way.

	Each step is a guide: a floor point to lead the player to, a check for having arrived, and
	optionally a pinned message. While a step is showing:
		- A big chevron bobs over the target, pointing down at it, and a trail of slightly
		  see-through yellow chevrons on the floor leads from the player to the spot under it.
		  The route comes from PathfindingService (so it bends around plots and fences; a
		  straight line if no path is found), worked out from the target back to the player and
		  cut down to its corners. It is only asked for again when the player wanders off it.
		  The trail itself is laid out every frame: from the player straight to the furthest
		  route corner they can walk to in a line (in the open, the target itself), then along
		  the rest of the route, so it turns smoothly with the player. Its chevrons are spaced
		  back from the target end, so they stay put along the line as the player walks toward
		  it (and ease, rather than jump, when the line changes). Chevrons near the player fade
		  in; a wave runs along the trail toward the target.
		- Once the player has arrived the trail goes (and the marker too, unless the step keeps it).
		- A pinned message (a copy of MessagesGui.MessageFrame.GenericMessage, top of the list)
		  stays up for the whole step.
		- Nothing shows during the fishing cutscenes (the camera is Scriptable then).

	Step 1 (FirstCatch): walk to the fishing zone and cast. Target = the middle of the zone;
		arrived = standing on it (the power meter takes over). Finished by the server when the
		catch is recorded.
	Step 2 (PlaceAnimal): "Place your animal". Target = the middle of the player's plot (inside
		the fence); the trail goes once inside, the marker stays to show where to put it. Finished
		by the server once an animal is on the plot (back to step 1 if they lose the animal).
	Step 3 (BuyZone): "Buy a training zone". Target = the zone's yellow floor purchase button
		(PlotZoneUpgradeSign); the marker stays over it once there.
	Step 4 (StepOnZone): "Step on the training zone". Target = the plot's training pad.
	Step 5 (ReachLevel): "Reach Level 5". Nothing while training; if they step off before level 5,
		the trail leads back to the pad.
	Step 6 (PressStop): "Press STOP". A screen chevron points down at the levelling HUD's STOP.
	Step 7 (BuyBait): "Buy new bait". Target = the half circle in front of the plot's bait booth;
		once the shop is open a screen chevron points at the next bait's buy button.
	Step 8 (ThrowAgain): "Throw again". Target = the fishing zone; while the bait shop is still
		open a screen chevron points at its close button.

	Screen chevrons live in their own ScreenGui "TutorialGui" (KeepWithMenus, so menus that switch
	other GUIs off leave it on) and sit just above the button they point at, bobbing.

	Everything is local (client-only parts in a Workspace folder "TutorialGuide").
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local PathfindingService = game:GetService("PathfindingService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local TutorialConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Tutorial"))
local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local FishingZones = require(Scripts:WaitForChild("FishingZones"))
local MainGuiLayout = require(Scripts:WaitForChild("MainGuiLayout"))
local BaitsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Baits"))

local player = Players.LocalPlayer

-- Floor trail
local SPACING = 3.2 -- studs between chevrons
local FIRST_GAP = 2.5 -- no chevrons closer to the player than this ...
local FADE_IN = 3 -- ... and they fade in over this much further
local MAX_CHEVRONS = 45
local CHEVRON_SIZE = 2.6 -- studs across
local TRANSPARENCY = 0.35 -- trail chevrons are a little see-through
local HOVER = 0.25 -- above the floor
local HOP = 0.45 -- extra height at the top of the wave
local WAVE_SPEED = 7 -- radians per second
local WAVE_STEP = 0.55 -- phase between neighbouring chevrons (wave travels toward the zone)
local OFF_ROUTE = 3 -- work the route out again once the player is this far off it ...
local REPATH_EVERY = 1 -- ... at most this often (seconds)
local CORNER_DOT = math.cos(math.rad(6)) -- waypoints turning less than this are dropped
local SIGHT_HEIGHT = 2.5 -- line-of-sight checks run this far above the floor (over trims/steps) ...
local SIGHT_RADIUS = 1 -- ... as a sphere this wide (so the trail doesn't hug walls)
local EASE = 20 -- chevrons ease to a moved spot at this rate (1/s) instead of snapping ...
local SNAP = 8 -- ... unless it moved further than this (studs)
-- Big chevron over the target (the trail ends under it)
local MARKER_HEIGHT = 7 -- studs above the zone top
local MARKER_SIZE = 5 -- studs
local MARKER_BOB = 0.6
-- Pinned message
local MESSAGE_NAME = "TutorialMessage"
local MESSAGE_ORDER = -2e6 -- Below AdminMessage banners and above other announcements.
local MESSAGE_IN = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local MESSAGE_OUT = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In)
local MESSAGE_BELOW_GAP = 6 -- pixels between the training HUD's LEVEL UP banner and the message
-- Screen chevron over a button
local POINTER_SCALE = 0.9 -- x the button's height ...
local POINTER_MIN, POINTER_MAX = 40, 90 -- ... in pixels
local POINTER_GAP = 4 -- pixels above the button
local POINTER_BOB = 10 -- pixels
local BUTTON_GAP = 6 -- studs: the trail stops this close to a world button (step 3)

-- The image points right; Rotation turns it (clockwise, degrees).
local POINT_DOWN = 90
-- On a Top-face SurfaceGui (part built with CFrame.lookAt) the unrotated image already points
-- along the part's LookVector (checked in a playtest).
local POINT_FORWARD = 0

function Local.Read(key: string): any
	local reader = (Data.client :: any)[key]
	if not reader then
		return nil
	end
	local ok, value = pcall(function()
		return reader()
	end)
	return if ok then value else nil
end

function Local.Step(): number?
	local step = Local.Read("tutorialStep")
	return if typeof(step) == "number" then step else nil
end

function Local.FishingZone(): BasePart?
	for _, zone in CollectionService:GetTagged(FishingZones.TAG) do
		if zone:IsA("BasePart") and zone:IsDescendantOf(Workspace) then
			return zone
		end
	end
	return nil
end

-- Where the trail ends: the top of the zone, under the hovering marker.
function Local.ZoneTarget(zone: BasePart): Vector3
	return zone.Position + Vector3.new(0, zone.Size.Y / 2, 0)
end

function Local.OwnedPlot(): Model?
	local world = Workspace:FindFirstChild("World")
	local lobby = world and world:FindFirstChild("Lobby")
	local plots = lobby and lobby:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot
		end
	end
	return nil
end

-- The plot's fenced area (the fence's bounding box), or the plot itself without a fence.
function Local.PlotArea(plot: Model): (CFrame, Vector3)
	local fence = plot:FindFirstChild("StudFence")
	if fence and fence:IsA("Model") then
		return fence:GetBoundingBox()
	end
	return plot:GetBoundingBox()
end

-- The floor in the middle of the plot.
function Local.PlotTarget(plot: Model): Vector3
	local cf, size = Local.PlotArea(plot)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { Local.Folder() }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character) -- someone standing in the middle isn't the floor
		end
	end
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local top = cf.Position + Vector3.new(0, size.Y / 2 + 2, 0)
	local hit = Workspace:Raycast(top, Vector3.new(0, -(size.Y + 30), 0), params)
	return if hit then hit.Position else cf.Position - Vector3.new(0, size.Y / 2, 0)
end

function Local.InPlot(plot: Model, position: Vector3): boolean
	local cf, size = Local.PlotArea(plot)
	local localPos = cf:PointToObjectSpace(position)
	return math.abs(localPos.X) <= size.X / 2 and math.abs(localPos.Z) <= size.Z / 2
end

-- The training zone's floor purchase button on your plot (PlotUpgradeSign moves its billboard
-- into PlayerGui with Adornee = the button part).
function Local.ZoneButton(): BasePart?
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local gui = playerGui and playerGui:FindFirstChild("PlotZoneUpgradeSign")
	local adornee = gui and (gui :: any).Adornee
	return if adornee and adornee:IsA("BasePart") and adornee:IsDescendantOf(Workspace) then adornee else nil
end

-- The top of `part` (where a player would stand on / at it).
function Local.TopOf(part: BasePart): Vector3
	return part.Position + Vector3.new(0, part.Size.Y / 2, 0)
end

-- Your plot's training pad (tagged TrainingPad, inside the plot's TrainingZone).
function Local.TrainingPad(): BasePart?
	local plot = Local.OwnedPlot()
	if not plot then
		return nil
	end
	for _, pad in CollectionService:GetTagged("TrainingPad") do
		if pad:IsA("BasePart") and pad:IsDescendantOf(plot) then
			return pad
		end
	end
	return nil
end

function Local.OnPad(): boolean
	local character = player.Character
	return character ~= nil and character:GetAttribute("PadTarget") ~= nil
end

-- The half circle in front of your bait booth (Controllers/FishingShop opens the shop in it):
-- its centre and radius, and a spot in its front half to lead the player to.
function Local.BoothSpot(): (Vector3?, Vector3?, number?)
	local booth = Workspace:FindFirstChild("PlotBooth")
	local marking = booth and booth:FindFirstChild("FloorMarking")
	local fill = marking and marking:FindFirstChild("Fill")
	local floor = booth and booth:FindFirstChild("FloorFrame", true)
	if not (fill and fill:IsA("BasePart") and floor and floor:IsA("BasePart")) then
		return nil, nil, nil
	end
	local radius = math.max(fill.Size.Y, fill.Size.Z) / 2
	local centre = fill.Position
	local front = Vector3.new(centre.X - floor.Position.X, 0, centre.Z - floor.Position.Z)
	local spot = if front.Magnitude > 1e-3 then centre + front.Unit * radius * 0.5 else centre
	return spot, centre, radius
end

function Local.FlatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- Whether a GUI object is actually on screen (it and every ancestor visible, its ScreenGui on).
function Local.Shown(object: Instance?): boolean
	if not object or not object:IsA("GuiObject") then
		return false
	end
	local current: Instance? = object
	while current do
		if current:IsA("GuiObject") then
			if not current.Visible then
				return false
			end
		elseif current:IsA("LayerCollector") then
			return current.Enabled and current:IsDescendantOf(player)
		end
		current = current.Parent
	end
	return false
end

function Local.MainGui(): Instance?
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	return playerGui and playerGui:FindFirstChild("MainGui")
end

-- MainGui.MainFrame.<menu>, if it's open.
function Local.OpenMenu(name: string): GuiObject?
	local mainGui = Local.MainGui()
	local menu = mainGui and MainGuiLayout.Menu(mainGui, name)
	return if menu and Local.Shown(menu) then menu else nil
end

-- Guide the first non-starter purchase. Ownership can replicate before the next tutorial step.
function Local.NextBaitButton(): GuiObject?
	local owned = Local.Read("ownedBaits")
	if typeof(owned) ~= "table" then
		return nil
	end
	for id, hasBait in owned do
		if id ~= BaitsConfig.Default and hasBait == true then
			return nil
		end
	end
	local shop = Local.OpenMenu("FishingShopFrame")
	local items = shop and shop:FindFirstChild("Baits", true)
	if not items or not items:IsA("ScrollingFrame") then
		return nil
	end
	if not items.Visible then
		local tab = shop:FindFirstChild("BaitsTab", true)
		return if tab and tab:IsA("GuiButton") and Local.Shown(tab) then tab else nil
	end
	for _, bait in BaitsConfig.List do
		if bait.Id ~= BaitsConfig.Default then
			local card = items:FindFirstChild(bait.Id)
			if not card then
				return nil
			end
			for _, name in { "PurchaseButton", "InsufficientFundsButton" } do
				local button = card:FindFirstChild(name)
				if button and Local.Shown(button) then
					return button :: GuiObject
				end
			end
			return nil
		end
	end
	return nil
end

-- While the training HUD is up: the bottom (absolute pixels) of its LEVEL UP banner area
-- (MainGui.MainFrame.LevellingFrame.Announcement and the lines in it), which the pinned message
-- is moved below. This is where the banner sits at rest: TrainingHud pops it with a UIScale
-- (0.4 -> 1 with an overshoot, then down to 0 when it goes), which grows it from its top edge
-- (AnchorPoint Y 0), so the scale is divided out and the message doesn't bounce with it. While
-- it's scaled to (almost) nothing the last measurement is kept.
Local.BannerRest = nil :: { top: number, extent: number }?

function Local.TrainingBannerBottom(): number?
	local levelling = Local.OpenMenu("LevellingFrame")
	local banner = levelling and levelling:FindFirstChild("Announcement")
	if not (banner and banner:IsA("GuiObject")) then
		return nil
	end
	local top = banner.AbsolutePosition.Y
	local uiScale = banner:FindFirstChildOfClass("UIScale")
	local scale = if uiScale then uiScale.Scale else 1
	if scale >= 0.05 then
		local bottom = top + banner.AbsoluteSize.Y
		for _, descendant in banner:GetDescendants() do
			if descendant:IsA("GuiObject") then
				bottom = math.max(bottom, descendant.AbsolutePosition.Y + descendant.AbsoluteSize.Y)
			end
		end
		Local.BannerRest = { top = top, extent = (bottom - top) / scale }
	end
	local rest = Local.BannerRest
	return if rest then rest.top + rest.extent else nil
end

-- The fishing cutscenes (cast, catch, power meter) take the camera.
function Local.InCutscene(): boolean
	local camera = Workspace.CurrentCamera
	return camera ~= nil and camera.CameraType == Enum.CameraType.Scriptable
end

function Local.Character(): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		return character, root, humanoid
	end
	return nil, nil, nil
end

-- The player's feet: the floor under the root (so a jump doesn't lift the trail), or where
-- the feet would be if there's no floor in reach.
function Local.Feet(root: BasePart, humanoid: Humanoid, params: RaycastParams): Vector3
	local hit = Workspace:Raycast(root.Position, Vector3.new(0, -20, 0), params)
	if hit then
		return hit.Position
	end
	return root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
end

-- Whether a player could walk straight from `a` to `b` (nothing solid in between).
function Local.CanSee(a: Vector3, b: Vector3, params: RaycastParams): boolean
	local lift = Vector3.new(0, SIGHT_HEIGHT, 0)
	local offset = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	if offset.Magnitude < 0.1 then
		return true
	end
	return Workspace:Spherecast(a + lift, SIGHT_RADIUS, offset, params) == nil
end

------------------------------------------------------------------------
-- Instances
------------------------------------------------------------------------

function Local.Folder(): Folder
	local folder = Workspace:FindFirstChild("TutorialGuide")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "TutorialGuide"
		folder.Parent = Workspace
	end
	return folder :: Folder
end

function Local.NewChevron(): (BasePart, ImageLabel)
	local part = Instance.new("Part")
	part.Name = "Chevron"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(CHEVRON_SIZE, 0.05, CHEVRON_SIZE)

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(128, 128)
	gui.ClipsDescendants = false
	gui.Parent = part

	local image = Instance.new("ImageLabel")
	image.Name = "Image"
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.fromScale(1, 1)
	image.Image = TutorialConfig.ChevronImage
	image.ImageTransparency = TRANSPARENCY
	image.Rotation = POINT_FORWARD
	image.Parent = gui

	return part, image
end

function Local.NewMarker(): (BasePart, BillboardGui)
	local anchor = Instance.new("Part")
	anchor.Name = "ZoneMarker"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromScale(MARKER_SIZE, MARKER_SIZE)
	billboard.LightInfluence = 0
	billboard.AlwaysOnTop = false -- AlwaysOnTop didn't render in a playtest capture
	billboard.MaxDistance = 1000
	billboard.Parent = anchor

	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = TutorialConfig.ChevronImage
	image.Rotation = POINT_DOWN
	image.Parent = billboard

	anchor.Parent = Local.Folder()
	return anchor, billboard
end

-- A message pinned to the top of MessagesGui.MessageFrame (a copy of its GenericMessage
-- template) until :Destroy(). Re-made if the GUI resets on respawn.
function Local.PinnedMessage(text: string)
	local pinned = { visible = true, clone = nil :: GuiObject? }

	local function frame(): Instance?
		local playerGui = player:FindFirstChildOfClass("PlayerGui")
		local gui = playerGui and playerGui:FindFirstChild("MessagesGui")
		return gui and gui:FindFirstChild("MessageFrame")
	end

	-- `belowY` (absolute pixels): instead of the top of the message list, pin the message on its
	-- own just below this line (the training HUD's LEVEL UP banner would cover it otherwise).
	function pinned.Update(_self, visible: boolean, belowY: number?)
		pinned.visible = visible
		local holder = frame()
		local template = holder and holder:FindFirstChild("GenericMessage")
		local gui = holder and holder.Parent
		if not holder or not gui or not template or not template:IsA("GuiObject") then
			return
		end
		local clone = pinned.clone
		if not clone or (clone.Parent ~= holder and clone.Parent ~= gui) then
			if clone then
				clone:Destroy()
			end
			clone = template:Clone() :: GuiObject
			clone.Name = MESSAGE_NAME
			clone.LayoutOrder = MESSAGE_ORDER
			local label = clone:FindFirstChild("Message")
			if label and label:IsA("TextLabel") then
				label.Text = text
			end
			local scale = Instance.new("UIScale")
			scale.Scale = 0
			scale.Parent = clone
			clone.Visible = visible
			clone.Parent = holder
			TweenService:Create(scale, MESSAGE_IN, { Scale = 1 }):Play()
			pinned.clone = clone
		end
		local guiObject = gui :: GuiBase2d
		if belowY then
			-- Out of the list, as wide as the list, its top just under `belowY`.
			if clone.Parent ~= gui then
				clone.Parent = gui
			end
			clone.AnchorPoint = Vector2.new(0.5, 0)
			clone.Size = UDim2.new(0, holder.AbsoluteSize.X, template.Size.Y.Scale, template.Size.Y.Offset)
			clone.Position = UDim2.new(0.5, 0, 0, belowY + MESSAGE_BELOW_GAP - guiObject.AbsolutePosition.Y)
		elseif clone.Parent ~= holder then
			clone.AnchorPoint = template.AnchorPoint
			clone.Size = template.Size
			clone.Position = template.Position
			clone.Parent = holder
		end
		if clone.Visible ~= visible then
			clone.Visible = visible
		end
	end

	function pinned.Destroy(_self)
		local clone = pinned.clone
		pinned.clone = nil
		if not clone then
			return
		end
		local scale = clone:FindFirstChildOfClass("UIScale")
		if scale and clone.Visible then
			local tween = TweenService:Create(scale, MESSAGE_OUT, { Scale = 0 })
			tween.Completed:Once(function()
				clone:Destroy()
			end)
			tween:Play()
		else
			clone:Destroy()
		end
	end

	return pinned
end

-- A chevron on screen pointing down at a button. :Update(target) each frame (nil hides it).
function Local.ScreenPointer()
	local gui = Instance.new("ScreenGui")
	gui.Name = "TutorialGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 100
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui:SetAttribute("KeepWithMenus", true) -- Scripts/MenuMovement.KeepScreenGui

	local image = Instance.new("ImageLabel")
	image.Name = "Pointer"
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 1)
	image.Image = TutorialConfig.ChevronImage
	image.Rotation = POINT_DOWN
	image.Visible = false
	image.Active = false
	image.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")

	local pointer = {}
	function pointer.Update(_self, target: GuiObject?, now: number)
		if not target then
			image.Visible = false
			return
		end
		-- Absolute positions share one space; take our own origin off to get an offset in ours.
		local origin = gui.AbsolutePosition
		local size = math.clamp(target.AbsoluteSize.Y * POINTER_SCALE, POINTER_MIN, POINTER_MAX)
		local bob = POINTER_BOB * (0.5 + 0.5 * math.sin(now * 6))
		image.Size = UDim2.fromOffset(size, size)
		image.Position = UDim2.fromOffset(
			target.AbsolutePosition.X + target.AbsoluteSize.X / 2 - origin.X,
			target.AbsolutePosition.Y - POINTER_GAP - bob - origin.Y
		)
		image.Visible = true
	end
	function pointer.Destroy(_self)
		gui:Destroy()
	end
	return pointer
end

------------------------------------------------------------------------
-- Route
------------------------------------------------------------------------

-- Drops waypoints that only continue a straight line (PathfindingService puts one every few
-- studs), keeping the corners, steps and both ends.
function Local.Corners(points: { Vector3 }): { Vector3 }
	local kept = { points[1] }
	for i = 2, #points - 1 do
		local before = points[i] - kept[#kept]
		local after = points[i + 1] - points[i]
		local flatBefore = Vector3.new(before.X, 0, before.Z)
		local flatAfter = Vector3.new(after.X, 0, after.Z)
		local turn = if flatBefore.Magnitude > 1e-3 and flatAfter.Magnitude > 1e-3
			then flatBefore.Unit:Dot(flatAfter.Unit)
			else 1
		if turn < CORNER_DOT or math.abs(after.Y) > 0.5 then
			table.insert(kept, points[i])
		end
	end
	table.insert(kept, points[#points])
	return kept
end

-- The walk from `from` to `to` (floor height), as a polyline of corners. The path is worked
-- out from the zone back to the player, so its corners near the zone don't depend on where the
-- player stood when it was asked for, and stay put across refreshes.
function Local.ComputeRoute(from: Vector3, to: Vector3): { Vector3 }
	local path = PathfindingService:CreatePath({
		AgentRadius = 2,
		AgentHeight = 5,
		AgentCanJump = true,
		WaypointSpacing = 4,
	})
	local ok = pcall(function()
		path:ComputeAsync(to, from)
	end)
	if ok and path.Status == Enum.PathStatus.Success then
		local waypoints = path:GetWaypoints()
		if #waypoints >= 2 then
			local points = {}
			for i = #waypoints, 1, -1 do
				table.insert(points, waypoints[i].Position)
			end
			points[#points] = to
			return Local.Corners(points)
		end
	end
	return { from, to }
end

-- The route as walked from `feet` this frame: straight to the furthest route corner the player
-- can walk to in a line, then along the rest of the route. Worked out every frame, so in the
-- open the trail is one straight line that turns with the player, and it only follows the
-- route's corners where something is in the way. Also returns how far the player is from the
-- route (for knowing when to ask for a new one).
function Local.LiveRoute(route: { Vector3 }, feet: Vector3, params: RaycastParams): ({ Vector3 }, number)
	local flatFeet = Vector3.new(feet.X, 0, feet.Z)
	local nearestIndex, nearestDistance, nearestPoint = 1, math.huge, route[1]
	for i = 1, #route - 1 do
		local a, b = route[i], route[i + 1]
		local flatA = Vector3.new(a.X, 0, a.Z)
		local ab = Vector3.new(b.X, 0, b.Z) - flatA
		local lengthSq = ab:Dot(ab)
		local t = if lengthSq > 1e-6 then math.clamp((flatFeet - flatA):Dot(ab) / lengthSq, 0, 1) else 0
		local distance = (flatA + ab * t - flatFeet).Magnitude
		if distance < nearestDistance then
			nearestIndex, nearestDistance, nearestPoint = i, distance, a:Lerp(b, t)
		end
	end

	local points = { feet }
	-- Furthest corner in a straight line (the end first: in the open that's the whole trail).
	for i = #route, nearestIndex + 1, -1 do
		if Local.CanSee(feet, route[i], params) then
			for k = i, #route do
				table.insert(points, route[k])
			end
			return points, nearestDistance
		end
	end
	-- Nothing in sight (tucked behind something): step onto the route, then follow it.
	if nearestDistance > 0.05 then
		table.insert(points, nearestPoint)
	end
	for i = nearestIndex + 1, #route do
		table.insert(points, route[i])
	end
	return points, nearestDistance
end

-- Chevron spots spaced SPACING apart back from the END of `points`: spot j (0 = at the end)
-- sits j * SPACING from it, so spots don't slide as the start moves. Each has its distance
-- from the start (for the fade) and the direction of travel there.
function Local.SpotsFromEnd(points: { Vector3 })
	local cumulative = { 0 }
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		cumulative[i] = cumulative[i - 1] + Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
	end
	local total = cumulative[#points]
	local spots = {}
	local segment = #points - 1
	for j = 0, MAX_CHEVRONS - 1 do
		local along = total - j * SPACING
		if along < FIRST_GAP then
			break
		end
		while segment > 1 and cumulative[segment] > along do
			segment -= 1
		end
		local a, b = points[segment], points[segment + 1]
		local length = cumulative[segment + 1] - cumulative[segment]
		local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		if length > 1e-3 then
			local alpha = math.clamp((along - cumulative[segment]) / length, 0, 1)
			table.insert(spots, { j = j, along = along, position = a:Lerp(b, alpha), direction = flat.Unit })
		end
	end
	return spots
end

------------------------------------------------------------------------
-- Guides
------------------------------------------------------------------------

export type Guide = {
	-- The floor point to lead the player to; nil = nothing to show right now.
	target: () -> Vector3?,
	-- Whether the player is there (the trail goes; the marker too unless keepMarker).
	arrived: (root: BasePart) -> boolean,
	keepMarker: boolean?,
	message: string?,
	-- A button to point at on screen (nil = none right now).
	pointAt: (() -> GuiObject?)?,
}

function Local.RunGuide(isActive: () -> boolean, guide: Guide)
	-- Chevrons by spot index j (from the zone end), so each keeps its place on the floor.
	local chevrons: { [number]: { part: BasePart, image: ImageLabel, position: Vector3?, direction: Vector3? } } = {}
	local marker, billboard = Local.NewMarker()
	local route: { Vector3 }? = nil
	local routeTarget: Vector3? = nil
	local routeAt = 0
	local routing = false
	local message = if guide.message then Local.PinnedMessage(guide.message) else nil
	local pointer = if guide.pointAt then Local.ScreenPointer() else nil

	local function hideTrail()
		for _, chevron in chevrons do
			chevron.part.Parent = nil
			chevron.position = nil
		end
	end

	local function reroute(feet: Vector3, target: Vector3)
		routing = true
		routeAt = os.clock()
		task.spawn(function()
			local points = Local.ComputeRoute(feet, target)
			routing = false
			if isActive() then
				route, routeTarget = points, target
			end
		end)
	end

	-- Returns how far the player is from the route (math.huge with no route yet).
	local function placeTrail(now: number, dt: number, feet: Vector3, params: RaycastParams): number
		local folder = Local.Folder()
		local used = {}
		local offRoute = math.huge
		if route then
			local points
			points, offRoute = Local.LiveRoute(route, feet, params)
			local ease = 1 - math.exp(-EASE * dt)
			for _, spot in Local.SpotsFromEnd(points) do
				local chevron = chevrons[spot.j]
				if not chevron then
					local part, image = Local.NewChevron()
					chevron = { part = part, image = image }
					chevrons[spot.j] = chevron
				end
				used[spot.j] = true
				-- Ease toward the spot, so a refreshed route glides rather than jumps.
				local position, direction = chevron.position, chevron.direction
				if position == nil or direction == nil or (spot.position - position).Magnitude > SNAP then
					position, direction = spot.position, spot.direction
				else
					position = position:Lerp(spot.position, ease)
					local turned = direction:Lerp(spot.direction, ease)
					direction = if turned.Magnitude > 1e-3 then turned.Unit else spot.direction
				end
				chevron.position, chevron.direction = position, direction
				-- Crests move toward the zone: the phase leads the further a chevron is from it.
				local wave = math.max(0, math.sin(now * WAVE_SPEED + spot.j * WAVE_STEP))
				local size = CHEVRON_SIZE * (0.85 + 0.25 * wave)
				chevron.part.Size = Vector3.new(size, 0.05, size)
				local lifted = position + Vector3.new(0, HOVER + HOP * wave, 0)
				chevron.part.CFrame = CFrame.lookAt(lifted, lifted + direction)
				local fade = math.clamp((spot.along - FIRST_GAP) / FADE_IN, 0, 1)
				chevron.image.ImageTransparency = 1 - (1 - TRANSPARENCY) * fade
				if chevron.part.Parent ~= folder then
					chevron.part.Parent = folder
				end
			end
		end
		for j, chevron in chevrons do
			if not used[j] then
				chevron.part.Parent = nil
				chevron.position = nil
			end
		end
		return offRoute
	end

	local connection
	connection = RunService.RenderStepped:Connect(function(dt: number)
		if not isActive() then
			connection:Disconnect()
			for _, chevron in chevrons do
				chevron.part:Destroy()
			end
			marker:Destroy()
			if message then
				message:Destroy()
			end
			if pointer then
				pointer:Destroy()
			end
			return
		end

		local now = os.clock()
		local character, root, humanoid = Local.Character()
		local cutscene = Local.InCutscene()
		local target = if character and not cutscene then guide.target() else nil
		if message then
			message:Update(not cutscene, Local.TrainingBannerBottom())
		end
		if pointer then
			local button = if cutscene or not guide.pointAt then nil else guide.pointAt()
			pointer:Update(button, now)
		end

		if not (character and root and humanoid and target) then
			hideTrail()
			route, routeTarget = nil, nil
			billboard.Enabled = false
			return
		end
		-- A different target (e.g. another plot) needs a new route.
		if routeTarget and (routeTarget - target).Magnitude > 1 then
			route, routeTarget = nil, nil
		end

		local arrived = guide.arrived(root)
		if arrived then
			hideTrail()
			route, routeTarget = nil, nil
		else
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local ignore: { Instance } = { Local.Folder() }
			for _, other in Players:GetPlayers() do
				if other.Character then
					table.insert(ignore, other.Character) -- people don't block the trail
				end
			end
			params.FilterDescendantsInstances = ignore
			params.IgnoreWater = true
			params.RespectCanCollide = true
			local feet = Local.Feet(root, humanoid, params)
			local offRoute = placeTrail(now, dt, feet, params)
			-- Only ask for a new route when there is none or the player has left this one.
			if not routing and (route == nil or (offRoute > OFF_ROUTE and now - routeAt >= REPATH_EVERY)) then
				reroute(feet, target)
			end
		end

		marker.Position = target + Vector3.new(0, MARKER_HEIGHT, 0)
		billboard.StudsOffset = Vector3.new(0, MARKER_BOB * math.sin(now * 4), 0)
		billboard.Enabled = not arrived or guide.keepMarker == true
	end)
end

-- Step 1: walk to the fishing zone and cast.
function Local.FirstCatchGuide(): Guide
	return {
		target = function()
			local zone = Local.FishingZone()
			return if zone then Local.ZoneTarget(zone) else nil
		end,
		arrived = function(root)
			return FishingZones.GetZoneAt(root.Position) ~= nil
		end,
		message = TutorialConfig.Messages[TutorialConfig.Steps.FirstCatch],
	}
end

-- Step 2: place the animal on your plot.
function Local.PlaceAnimalGuide(): Guide
	return {
		target = function()
			local plot = Local.OwnedPlot()
			return if plot then Local.PlotTarget(plot) else nil
		end,
		arrived = function(root)
			local plot = Local.OwnedPlot()
			return plot ~= nil and Local.InPlot(plot, root.Position)
		end,
		keepMarker = true,
		message = TutorialConfig.Messages[TutorialConfig.Steps.PlaceAnimal],
	}
end

-- Step 3: buy the training zone at its floor button.
function Local.BuyZoneGuide(): Guide
	return {
		target = function()
			local button = Local.ZoneButton()
			return if button then Local.TopOf(button) else nil
		end,
		arrived = function(root)
			local button = Local.ZoneButton()
			return button ~= nil and Local.FlatDistance(root.Position, button.Position) <= BUTTON_GAP
		end,
		keepMarker = true,
		message = TutorialConfig.Messages[TutorialConfig.Steps.BuyZone],
	}
end

-- Steps 4 and 5: get on the training pad (step 5 only shows the way if they've stepped off).
function Local.TrainingPadGuide(step: number): Guide
	return {
		target = function()
			local pad = Local.TrainingPad()
			return if pad then Local.TopOf(pad) else nil
		end,
		arrived = function()
			return Local.OnPad()
		end,
		message = TutorialConfig.Messages[step],
	}
end

-- Step 6: press STOP on the levelling HUD.
function Local.PressStopGuide(): Guide
	return {
		target = function()
			return nil
		end,
		arrived = function()
			return true
		end,
		message = TutorialConfig.Messages[TutorialConfig.Steps.PressStop],
		pointAt = function()
			local levelling = Local.OpenMenu("LevellingFrame")
			local stop = levelling and levelling:FindFirstChild("StopButton", true)
			return if stop and Local.Shown(stop) then stop :: GuiObject else nil
		end,
	}
end

-- Step 7: walk to the bait booth and buy the next bait.
function Local.BuyBaitGuide(): Guide
	return {
		target = function()
			if Local.OpenMenu("FishingShopFrame") then
				return nil -- the shop is open: the screen chevron takes over
			end
			local spot = Local.BoothSpot()
			return spot
		end,
		arrived = function(root)
			local _, centre, radius = Local.BoothSpot()
			return centre ~= nil and radius ~= nil and Local.FlatDistance(root.Position, centre) <= radius
		end,
		message = TutorialConfig.Messages[TutorialConfig.Steps.BuyBait],
		pointAt = Local.NextBaitButton,
	}
end

-- Step 8: close the bait shop (if it's still open), go back to the fishing zone and throw.
function Local.ThrowAgainGuide(): Guide
	local guide = Local.FirstCatchGuide()
	guide.message = TutorialConfig.Messages[TutorialConfig.Steps.ThrowAgain]
	guide.pointAt = function()
		local shop = Local.OpenMenu("FishingShopFrame")
		local close = shop and shop:FindFirstChild("CloseButton", true)
		return if close and Local.Shown(close) then close :: GuiObject else nil
	end
	return guide
end

local Steps = TutorialConfig.Steps
Local.Guides = {
	[Steps.FirstCatch] = Local.FirstCatchGuide,
	[Steps.PlaceAnimal] = Local.PlaceAnimalGuide,
	[Steps.BuyZone] = Local.BuyZoneGuide,
	[Steps.StepOnZone] = function()
		return Local.TrainingPadGuide(Steps.StepOnZone)
	end,
	[Steps.ReachLevel] = function()
		return Local.TrainingPadGuide(Steps.ReachLevel)
	end,
	[Steps.PressStop] = Local.PressStopGuide,
	[Steps.BuyBait] = Local.BuyBaitGuide,
	[Steps.ThrowAgain] = Local.ThrowAgainGuide,
}

------------------------------------------------------------------------

-- Align once after the spawn arrives and Roblox's camera has attached to this character.
function Local.WatchSpawnCamera(character: Model)
	local attribute = TutorialConfig.SpawnPoseAttribute
	local function align(pose: CFrame)
		if player.Character ~= character then
			return
		end
		local binding = "TutorialSpawnCamera"
		local deadline = os.clock() + 5
		RunService:UnbindFromRenderStep(binding)
		RunService:BindToRenderStep(binding, Enum.RenderPriority.Camera.Value + 1, function()
			if player.Character ~= character or player:GetAttribute("CastingHere") or os.clock() >= deadline then
				RunService:UnbindFromRenderStep(binding)
				return
			end
			local camera = Workspace.CurrentCamera
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local root = character:FindFirstChild("HumanoidRootPart")
			if not (camera and camera.CameraType == Enum.CameraType.Custom and humanoid
				and camera.CameraSubject == humanoid and root and root:IsA("BasePart")
				and (root.Position - pose.Position).Magnitude <= 6)
			then
				return
			end

			local focus = root.Position + Vector3.new(0, 2, 0)
			local eye = focus - pose.LookVector * 12 + Vector3.new(0, 3, 0)
			camera.Focus = CFrame.new(focus)
			camera.CFrame = CFrame.lookAt(eye, focus)
			RunService:UnbindFromRenderStep(binding)
		end)
	end

	local pose = character:GetAttribute(attribute)
	if typeof(pose) == "CFrame" then
		align(pose)
	else
		character:GetAttributeChangedSignal(attribute):Once(function()
			local spawnPose = character:GetAttribute(attribute)
			if typeof(spawnPose) == "CFrame" then
				align(spawnPose)
			end
		end)
	end
end

function Shared.OnStart()
	player.CharacterAdded:Connect(Local.WatchSpawnCamera)
	if player.Character then
		Local.WatchSpawnCamera(player.Character)
	end

	local running: number? = nil -- the step currently being shown

	local function refresh()
		local step = Local.Step()
		if step == running then
			return
		end
		running = nil
		local makeGuide = if step then Local.Guides[step] else nil
		if makeGuide then
			running = step
			Local.RunGuide(function()
				return running == step and Local.Step() == step
			end, makeGuide())
		end
	end

	-- Data arrives a little after start; poll until then, then follow changes.
	while Local.Step() == nil do
		task.wait(0.5)
	end
	refresh()
	pcall(function()
		(Data.client :: any).tutorialStep.Changed(refresh)
	end)
	-- In case Changed doesn't fire for a value set before we listened.
	while true do
		task.wait(1)
		refresh()
	end
end

return Shared
