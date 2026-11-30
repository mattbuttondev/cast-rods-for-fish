--[[
	Announcements (client)
	"You can now buy" announcements (Scripts/Notify.Announce; priority over other messages,
	gone after ANNOUNCE_TIME seconds or the X):

		NewBaitAnnouncement   your money has just reached the price of a bait you don't own
		                      (the dearest one, if several at once): its name, price and model.
		                      SHOP puts you in front of your plot's bait booth (Controllers/
		                      PlotBooth), inside its half circle so the shop opens
		NewZoneAnnouncement   your money has just reached the price of your training zone's next
		                      tier (Configs.TrainingZones), with that zone's model turning in the
		                      picture. UPGRADE puts you in front of the zone,
		                      beside its upgrade press pad (Controllers/PlotUpgradeSign)
		NewPlotAnnouncement   your money has just reached the price of your plot's next tier
		                      (Configs.Plots.UpgradeCost), with that tier's fence turning in the
		                      picture. UPGRADE puts you in front of your plot's upgrade sign

	Each wears its rarity: the picture's frame is the rarity card (Configs.Rarities.Card, as in
	the Index) and the name its rarity gradient. Baits use their own rarity; zone and plot tiers
	climb the ladder from Common (tier 1 = Common, tier 2 = Uncommon, ...).

	"Just reached" means the money went from below the price to at or above it, so nothing is
	announced for what you could already afford when your save loaded. Each kind of banner can
	open once per ANNOUNCE_TIME seconds. A new offer replaces any waiting offer of the same kind.
	Both teleports take you off the training pad first. Buying what's announced closes its announcement.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Configs = ReplicatedStorage:WaitForChild("Configs")
local BaitsConfig = require(Configs:WaitForChild("Baits"))
local TrainingZonesConfig = require(Configs:WaitForChild("TrainingZones"))
local PlotsConfig = require(Configs:WaitForChild("Plots"))
local Rarities = require(Configs:WaitForChild("Rarities"))
local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local Notify = require(Scripts:WaitForChild("Notify"))
local CastGate = require(Scripts:WaitForChild("CastGate"))
local TutorialGate = require(Scripts:WaitForChild("TutorialGate"))
local NumberFormat = require(Scripts:WaitForChild("NumberFormat"))
local BaitModels = require(Scripts:WaitForChild("BaitModels"))
local TrainingPads = require(script.Parent:WaitForChild("TrainingPads"))

local ANNOUNCE_TIME = 10
local BOOTH_STEP_IN = 1.5 -- studs from the half circle's centre towards its open side
local ZONE_STAND_BACK = 4 -- studs from the upgrade press pad, on the side away from the zone
local SIGN_STAND_BACK = 6 -- studs out from the plot upgrade sign's board
local SPIN_SPEED = 0.8 -- radians a second for the bait preview
local ZONE_SPIN_SPEED = 0.35 -- the zone preview turns more slowly (it is wide)

local player = Players.LocalPlayer

type Offer = { kind: "Bait", price: number, bait: any }
	| { kind: "Zone" | "Plot", price: number, tier: number }

Local.LastMoney = nil :: number? -- nil until the save has loaded
type AnnouncementQueue = { pending: Offer?, nextAt: number, waiting: boolean }
Local.Queues = {
	Bait = { nextAt = 0, waiting = false },
	Zone = { nextAt = 0, waiting = false },
	Plot = { nextAt = 0, waiting = false },
} :: { ["Bait" | "Zone" | "Plot"]: AnnouncementQueue }
Local.BaitShown = nil :: { id: string, close: () -> () }? -- bait announcement showing
Local.CloseZone = nil :: (() -> ())? -- zone announcement showing
Local.ClosePlot = nil :: (() -> ())? -- plot announcement showing

function Local.Read(value: any, default: any): any
	local ok, result = pcall(function()
		return value()
	end)
	return if ok and result ~= nil then result else default
end

function Local.Money(): number
	local money = Local.Read(Data.client.money, 0)
	return if typeof(money) == "number" then money else 0
end

function Local.Owned(): { [string]: boolean }
	local raw = Local.Read(Data.client.ownedBaits, {})
	local owned = { [BaitsConfig.Default] = true }
	if typeof(raw) == "table" then
		for id, value in raw do
			if value == true then
				owned[id] = true
			end
		end
	end
	return owned
end

function Local.PlotTier(): number
	local tier = Local.Read(Data.client.plotTier, PlotsConfig.DefaultTier)
	return if typeof(tier) == "number" then tier else PlotsConfig.DefaultTier
end

function Local.ZoneTier(): number
	local tier = Local.Read(Data.client.zoneTier, TrainingZonesConfig.DefaultTier)
	return if typeof(tier) == "number" then tier else TrainingZonesConfig.DefaultTier
end

-- The client's Data starts as the template (lastJoined 0) until the save arrives.
function Local.Loaded(): boolean
	local joined = Local.Read(Data.client.lastJoined, 0)
	return typeof(joined) == "number" and joined > 0
end

function Local.Price(amount: number): string
	return `${NumberFormat.Abbreviate(amount)}`
end

function Local.SetText(parent: Instance, name: string, text: string)
	local label = parent:FindFirstChild(name, true)
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

-- Zone / plot tiers have no rarity of their own: tier n wears the n-th rarity (capped).
function Local.TierRarity(tier: number): string
	local entry = Rarities.List[math.clamp(math.floor(tier), 1, #Rarities.List)]
	return entry.Id
end

-- The picture's frame becomes the rarity card and the name wears the rarity gradient (white
-- text under it, as in the plot / sell panels).
function Local.ApplyRarity(banner: Instance, rarity: string)
	local frame = banner:FindFirstChild("BaitImage", true)
	if frame and (frame:IsA("ImageLabel") or frame:IsA("ImageButton")) then
		frame.Image = Rarities.Card(rarity)
		frame.ImageColor3 = Rarities.Tint(rarity)
	end
	local name = banner:FindFirstChild("Name", true)
	if name and name:IsA("TextLabel") then
		local gradient = name:FindFirstChildOfClass("UIGradient")
		if not gradient then
			gradient = Instance.new("UIGradient")
			gradient.Rotation = 90
			gradient.Parent = name
		end
		gradient.Color = Rarities.Gradient(rarity)
		name.TextColor3 = Color3.new(1, 1, 1)
	end
end

------------------------------------------------------------------------
-- Teleports
------------------------------------------------------------------------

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

-- Puts the character at `spot` (ground found below it) facing along `facing`.
function Local.TeleportTo(spot: Vector3, facing: Vector3)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and humanoid and root and root:IsA("BasePart")) or humanoid.Health <= 0 then
		return
	end
	TrainingPads.Stop() -- off the training pad first (no-op if not on it)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = Workspace:Raycast(spot + Vector3.new(0, 8, 0), Vector3.new(0, -20, 0), params)
	local ground = if hit then hit.Position.Y else spot.Y
	local position = Vector3.new(spot.X, ground + humanoid.HipHeight + root.Size.Y / 2, spot.Z)
	local flat = Vector3.new(facing.X, 0, facing.Z)
	local direction = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	character:PivotTo(CFrame.lookAt(position, position + direction))
end

-- Inside the half circle in front of your (local-only) booth, facing it.
function Local.GoToBooth()
	local booth = Workspace:FindFirstChild("PlotBooth")
	local marking = booth and booth:FindFirstChild("FloorMarking")
	local fill = marking and marking:FindFirstChild("Fill")
	local floor = booth and booth:FindFirstChild("FloorFrame", true)
	if not (fill and fill:IsA("BasePart") and floor and floor:IsA("BasePart")) then
		return
	end
	local front = Vector3.new(fill.Position.X - floor.Position.X, 0, fill.Position.Z - floor.Position.Z)
	front = if front.Magnitude > 1e-3 then front.Unit else Vector3.new(0, 0, 1)
	Local.TeleportTo(fill.Position + front * BOOTH_STEP_IN, -front)
end

-- In front of your training zone, beside its upgrade press pad, facing the zone.
function Local.GoToZone()
	local plot = Local.OwnedPlot()
	local zone = plot and plot:FindFirstChild("TrainingZone")
	if not zone then
		return
	end
	local zoneCentre = zone:GetPivot().Position
	local foundation = zone:FindFirstChild("Foundation")
	local terrace = foundation and foundation:FindFirstChild("LowerTerrace")
	if terrace and terrace:IsA("BasePart") then
		zoneCentre = terrace.Position
	end
	local sign = Workspace:FindFirstChild("PlotZoneUpgradeSign")
	local pad = sign and sign:FindFirstChild("PressPad")
	if pad and pad:IsA("BasePart") then
		local towards = Vector3.new(zoneCentre.X - pad.Position.X, 0, zoneCentre.Z - pad.Position.Z)
		towards = if towards.Magnitude > 1e-3 then towards.Unit else Vector3.new(1, 0, 0)
		Local.TeleportTo(pad.Position - towards * ZONE_STAND_BACK, towards)
		return
	end
	-- No press pad loaded: the walkway beside the zone (where jumping off the pad lands).
	local stand = zone:FindFirstChild("TrainingStand")
	if stand and stand:IsA("BasePart") then
		local exit = require(Scripts:WaitForChild("TrainingPadSpots")).GetExit(stand, 0, Vector3.new(1, 0, 0))
		if exit then
			Local.TeleportTo(exit.Position, zoneCentre - exit.Position)
		end
	end
end

-- In front of your plot's upgrade sign (the client's local copy, Workspace.PlotUpgradeSign),
-- facing its board.
function Local.GoToPlotSign()
	local sign = Workspace:FindFirstChild("PlotUpgradeSign")
	local board = sign and sign:FindFirstChild("Board", true)
	if not (board and board:IsA("BasePart")) then
		return
	end
	-- The board's SurfaceGui is moved into PlayerGui (Adornee = board) by PlotUpgradeSign.
	local face = Enum.NormalId.Left -- as authored
	local gui = board:FindFirstChildWhichIsA("SurfaceGui")
	if not gui then
		for _, item in player:WaitForChild("PlayerGui"):GetDescendants() do
			if item:IsA("SurfaceGui") and item.Adornee == board then
				gui = item
				break
			end
		end
	end
	if gui then
		face = gui.Face
	end
	local normal = board.CFrame:VectorToWorldSpace(Vector3.fromNormalId(face))
	normal = Vector3.new(normal.X, 0, normal.Z)
	normal = if normal.Magnitude > 1e-3 then normal.Unit else Vector3.new(-1, 0, 0)
	Local.TeleportTo(board.Position + normal * SIGN_STAND_BACK, -normal)
end

------------------------------------------------------------------------
-- Announcements
------------------------------------------------------------------------

-- Spinning bait model in the announcement's viewport (stops when the banner goes).
function Local.MountBait(banner: GuiObject, id: string)
	local view = banner:FindFirstChild("BaitModel", true)
	if not (view and view:IsA("ViewportFrame")) then
		return
	end
	local model = BaitModels.Build(id)
	if not model then
		return
	end
	model.Parent = view
	local cf, size = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local distance = math.max(size.X, size.Y, size.Z) * 2.6 + 0.4
	camera.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, 0.08, distance), cf.Position)
	camera.Parent = view
	view.CurrentCamera = camera
	local start = model:GetPivot()
	local centre = cf.Position
	local angle = 0
	local spin: RBXScriptConnection
	spin = RunService.RenderStepped:Connect(function(dt)
		if not banner:IsDescendantOf(player) then
			spin:Disconnect()
			return
		end
		angle += dt * SPIN_SPEED
		model:PivotTo(CFrame.new(centre) * CFrame.Angles(0, angle, 0) * CFrame.new(-centre) * start)
	end)
end

-- The zone template for `tier` (Plots puts them in ReplicatedStorage.TrainingZoneTemplates as
-- Tier<n>); like the server, the highest authored tier at or below it.
function Local.ZoneTemplate(tier: number): Model?
	local folder = ReplicatedStorage:FindFirstChild("TrainingZoneTemplates")
	if not folder then
		return nil
	end
	for t = math.max(tier, 1), 1, -1 do
		local template = folder:FindFirstChild("Tier" .. t)
		if template and template:IsA("Model") then
			return template
		end
	end
	return nil
end

-- The plot fence for `tier` (Plots publishes ReplicatedStorage.PlotFenceTemplates as Tier<n>).
function Local.FenceTemplate(tier: number): Model?
	local folder = ReplicatedStorage:FindFirstChild("PlotFenceTemplates")
	local template = folder and folder:FindFirstChild("Tier" .. math.floor(tier))
	return if template and template:IsA("Model") then template else nil
end

-- The next zone, seen from above at an angle and slowly turning, in the picture's viewport.
function Local.MountZone(banner: GuiObject, tier: number)
	Local.MountModel(banner, Local.ZoneTemplate(tier))
end

-- A wide model (zone / fence) seen from above at an angle and slowly turning.
function Local.MountModel(banner: GuiObject, template: Model?)
	local view = banner:FindFirstChild("BaitModel", true)
	if not (view and view:IsA("ViewportFrame")) then
		return
	end
	if not template then
		view.Visible = false
		return
	end
	view.Visible = true
	local model = template:Clone()
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("ProximityPrompt") or descendant:IsA("LayerCollector") then
			descendant:Destroy()
		end
	end
	local cf, size = model:GetBoundingBox()
	-- Turn about the zone's own centre, level with the ground.
	local centre = cf.Position
	local start = model:GetPivot()
	model.Parent = view
	view.Ambient = Color3.fromRGB(170, 170, 170)
	view.LightColor = Color3.fromRGB(255, 255, 255)
	view.LightDirection = Vector3.new(-1, -2, -0.5)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local reach = math.max(size.X, size.Z, size.Y * 1.5)
	local distance = reach / (2 * math.tan(math.rad(camera.FieldOfView / 2))) * 1.05
	local look = Vector3.new(0, math.sin(math.rad(38)), math.cos(math.rad(38))) * distance
	camera.CFrame = CFrame.lookAt(centre + look, centre)
	camera.Parent = view
	view.CurrentCamera = camera
	local angle = 0
	local spin: RBXScriptConnection
	spin = RunService.RenderStepped:Connect(function(dt)
		if not banner:IsDescendantOf(player) then
			spin:Disconnect()
			return
		end
		angle += dt * ZONE_SPIN_SPEED
		model:PivotTo(CFrame.new(centre) * CFrame.Angles(0, angle, 0) * CFrame.new(-centre) * start)
	end)
end

function Local.AnnounceBait(bait: any)
	local close = Notify.Announce("NewBaitAnnouncement", ANNOUNCE_TIME, function(banner, close)
		Local.SetText(banner, "Name", string.upper(bait.Name))
		Local.SetText(banner, "Price", Local.Price(bait.Price))
		Local.ApplyRarity(banner, bait.Rarity)
		Local.MountBait(banner, bait.Id)
		local button = banner:FindFirstChild("ShopButton", true)
		if button and button:IsA("GuiButton") then
			button.Activated:Connect(function()
				close()
				Local.GoToBooth()
			end)
		end
	end)
	Local.BaitShown = if close then { id = bait.Id, close = close } else nil
end

function Local.AnnounceZone(tier: number, cost: number)
	Local.CloseZone = Notify.Announce("NewZoneAnnouncement", ANNOUNCE_TIME, function(banner, close)
		Local.SetText(banner, "Name", string.upper(TrainingZonesConfig.DisplayName(tier)))
		Local.SetText(banner, "Price", Local.Price(cost))
		Local.ApplyRarity(banner, Local.TierRarity(tier))
		Local.MountZone(banner, tier)
		-- Zone template's action button is authored as "ShopButton" (labelled UPGRADE).
		local button = banner:FindFirstChild("ShopButton", true) or banner:FindFirstChild("UpgradeButton", true)
		if button and button:IsA("GuiButton") then
			button.Activated:Connect(function()
				close()
				Local.GoToZone()
			end)
		end
	end)
end

function Local.AnnouncePlot(tier: number, cost: number)
	Local.ClosePlot = Notify.Announce("NewPlotAnnouncement", ANNOUNCE_TIME, function(banner, close)
		Local.SetText(banner, "Name", `PLOT {tier}`)
		Local.SetText(banner, "Price", Local.Price(cost))
		Local.ApplyRarity(banner, Local.TierRarity(tier))
		Local.MountModel(banner, Local.FenceTemplate(tier))
		local button = banner:FindFirstChild("ShopButton", true) or banner:FindFirstChild("UpgradeButton", true)
		if button and button:IsA("GuiButton") then
			button.Activated:Connect(function()
				close()
				Local.GoToPlotSign()
			end)
		end
	end)
end

function Local.ShowPending(queue: AnnouncementQueue)
	local offer = queue.pending
	queue.pending = nil
	if not offer or TutorialGate.InTutorial() or Local.Money() < offer.price then
		return
	end

	local shown
	if offer.kind == "Bait" then
		if Local.Owned()[offer.bait.Id] then
			return
		end
		Local.AnnounceBait(offer.bait)
		shown = Local.BaitShown
	elseif offer.kind == "Zone" then
		if offer.tier ~= Local.ZoneTier() + 1 then
			return
		end
		Local.AnnounceZone(offer.tier, offer.price)
		shown = Local.CloseZone
	else
		if offer.tier ~= Local.PlotTier() + 1 then
			return
		end
		Local.AnnouncePlot(offer.tier, offer.price)
		shown = Local.ClosePlot
	end

	if shown then
		queue.nextAt = os.clock() + ANNOUNCE_TIME
	end
end

function Local.Queue(offer: Offer)
	local queue = Local.Queues[offer.kind]
	queue.pending = offer
	if queue.waiting then
		return
	end

	local delay = queue.nextAt - os.clock()
	if delay <= 0 and not CastGate.IsCasting() then
		Local.ShowPending(queue)
		return
	end

	queue.waiting = true
	task.delay(math.max(0, delay), function()
		CastGate.WaitClear()
		queue.waiting = false
		Local.ShowPending(queue)
	end)
end

function Local.Check(before: number, now: number)
	local owned = Local.Owned()
	local bestBait = nil
	local bestBaitPrice = before
	for _, bait in BaitsConfig.List do
		if bait.Price > 0 and not owned[bait.Id] and bait.Price > bestBaitPrice and bait.Price <= now then
			bestBait = bait
			bestBaitPrice = bait.Price
		end
	end
	if bestBait then
		Local.Queue({ kind = "Bait", price = bestBaitPrice, bait = bestBait })
	end

	local zoneTier = Local.ZoneTier()
	local zoneCost = TrainingZonesConfig.UpgradeCost(zoneTier)
	if zoneCost and zoneCost > before and zoneCost <= now then
		Local.Queue({ kind = "Zone", price = zoneCost, tier = zoneTier + 1 })
	end

	local plotTier = Local.PlotTier()
	local plotCost = PlotsConfig.UpgradeCost(plotTier)
	if plotCost and plotCost > before and plotCost <= now then
		Local.Queue({ kind = "Plot", price = plotCost, tier = plotTier + 1 })
	end
end

function Local.OnMoneyChanged()
	if not Local.Loaded() then
		return
	end
	local now = Local.Money()
	local before = Local.LastMoney
	Local.LastMoney = now
	if before == nil or now <= before or TutorialGate.InTutorial() then
		return
	end

	Local.Check(before, now)
end

function Shared.OnStart()
	-- Baseline once the save has loaded, so money you already had isn't "new".
	task.spawn(function()
		while not Local.Loaded() do
			task.wait(0.25)
		end
		if Local.LastMoney == nil then
			Local.LastMoney = Local.Money()
		end
	end)
	Data.client.money.Changed(Local.OnMoneyChanged)

	-- Bought what's announced: close it.
	Data.client.ownedBaits.Changed(function()
		local shown = Local.BaitShown
		if shown and Local.Owned()[shown.id] then
			Local.BaitShown = nil
			shown.close()
		end
	end)
	Data.client.zoneTier.Changed(function()
		local close = Local.CloseZone
		Local.CloseZone = nil
		if close then
			close()
		end
	end)
	Data.client.plotTier.Changed(function()
		local close = Local.ClosePlot
		Local.ClosePlot = nil
		if close then
			close()
		end
	end)

	-- Studio only: set the LocalPlayer's "TestAnnouncement" attribute to "bait" / "zone" /
	-- "plot" (or "bait:<id>") to show one (the command bar can't reach this module's state).
	if RunService:IsStudio() then
		player:GetAttributeChangedSignal("TestAnnouncement"):Connect(function()
			local value = player:GetAttribute("TestAnnouncement")
			if typeof(value) == "string" and value ~= "" then
				local kind, id = string.match(value, "^(%a+):?(.*)$")
				Shared.Test(kind or value, if id and id ~= "" then id else nil)
			end
		end)
	end
end

-- For testing in Studio: Shared.Test("bait" | "zone" | "plot", baitId?).
function Shared.Test(kind: string, baitId: string?)
	if kind == "plot" then
		local tier = math.min(Local.PlotTier(), PlotsConfig.MaxTier - 1)
		Local.AnnouncePlot(tier + 1, PlotsConfig.UpgradeCost(tier) or 0)
	elseif kind == "zone" then
		local tier = Local.ZoneTier()
		Local.AnnounceZone(tier + 1, TrainingZonesConfig.UpgradeCost(tier) or 0)
	else
		local bait = (baitId and BaitsConfig.Get(baitId)) or BaitsConfig.List[math.random(2, #BaitsConfig.List)]
		Local.AnnounceBait(bait)
	end
end

return Shared
