local Local = {}
local Shared = {}
local TutorialGate = require(game:GetService("ReplicatedStorage"):WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local CollectionService = game:GetService("CollectionService")
local FishingZones = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("FishingZones"))
local TutorialConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Tutorial"))
local ProfileSaves = require(script.Parent.Parent.Utils.ProfileSaves)
local RateLimit = require(script.Parent.Parent.Utils.RateLimit)
local PlotsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Plots"))
local TrainingZonesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("TrainingZones"))
local TrainingPads = require(script.Parent:WaitForChild("TrainingPads"))
local AdminConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Admin"))
local FishingServer = require(ServerScriptService:WaitForChild("Services"):WaitForChild("FishingServer"))
local FishingCreatures = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("FishingCreatures"))
local CreatureVariants = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("CreatureVariants"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
local Notifications = require(ServerScriptService:WaitForChild("Services"):WaitForChild("Notifications"))
local Gamepasses = require(ServerScriptService:WaitForChild("Services"):WaitForChild("Gamepasses"))
local GamepassesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Gamepasses"))
local GlobalEffects = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("GlobalEffects"))

local lobby = workspace:WaitForChild("World"):WaitForChild("Lobby")
local plotsFolder = lobby:WaitForChild("Plots")
local lobbyGround = lobby:WaitForChild("Ground")

local PLACE_COOLDOWN = 0.35
local MENU_COOLDOWN = 0.2
local SPOT_GAP = 4
local PLACEMENT_HEIGHT_TOLERANCE = 2
local FIRST_CATCH_RUN_UP = 14 -- studs back from the landward edge of the fishing zone
local lastPlaceAt: { [Player]: number } = {}
local allowPickup = RateLimit.new(8, 1)
local lastMenuAt: { [Player]: number } = {}
local lastIncomeAt: { [Player]: number } = {}

-- plot index -> { model, base, owner }
Local.Slots = {} :: {
	{
		model: Model,
		base: BasePart,
		owner: Player?,
	}
}

-- player -> slot index
Local.Assigned = {} :: { [Player]: number }

function Local.PartCount(model: Model): number
	local count = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			count += 1
		end
	end
	return count
end

function Local.ClampTier(tier: number): number
	return math.clamp(math.floor(tier), 1, PlotsConfig.MaxTier)
end

function Local.IsPlotModel(instance: Instance): boolean
	return instance:IsA("Model") and (instance.Name == "Plot" or string.match(instance.Name, "^Plot%d+$") ~= nil)
end

-- Prefer pad Bases for facing; plot model pivots can differ if a pad was authored mirrored.
function Local.NearestBase(position: Vector3): BasePart?
	local nearest: BasePart? = nil
	local nearestDist = math.huge
	for _, child in plotsFolder:GetChildren() do
		local base: BasePart? = nil
		if child:IsA("BasePart") and child.Name == "Base" then
			base = child
		elseif Local.IsPlotModel(child) then
			local nested = child:FindFirstChild("Base")
			if nested and nested:IsA("BasePart") then
				base = nested
			end
		end
		if base then
			local flat = Vector3.new(base.Position.X - position.X, 0, base.Position.Z - position.Z).Magnitude
			if flat < nearestDist then
				nearestDist = flat
				nearest = base
			end
		end
	end
	return nearest
end

function Local.CaptureBaseOffset(template: Model, fencePivot: CFrame): boolean
	local base = Local.NearestBase(fencePivot.Position)
	if not base then
		return false
	end
	template:SetAttribute("BaseOffset", base.CFrame:ToObjectSpace(fencePivot))
	template:SetAttribute("PlotOffset", nil)
	Local.NormalizeGateTowardPath(template, base)
	return true
end

-- Opening/gate must face the path (-X). One authored pad had it spun 180°.
function Local.MaxEdgeGap(points: { number }): number
	table.sort(points)
	local best = 0
	for index = 2, #points do
		best = math.max(best, points[index] - points[index - 1])
	end
	return best
end

function Local.GateFacesAwayFromPath(model: Model): boolean
	local minX, minZ = math.huge, math.huge
	local maxX, maxZ = -math.huge, -math.huge
	local parts = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			local position = descendant.Position
			table.insert(parts, position)
			minX = math.min(minX, position.X)
			maxX = math.max(maxX, position.X)
			minZ = math.min(minZ, position.Z)
			maxZ = math.max(maxZ, position.Z)
		end
	end
	if #parts == 0 then
		return false
	end

	local sizeX = maxX - minX
	local towardPath = {}
	local awayPath = {}
	for _, position in parts do
		if position.X < minX + sizeX * 0.08 then
			table.insert(towardPath, position.Z)
		end
		if position.X > maxX - sizeX * 0.08 then
			table.insert(awayPath, position.Z)
		end
	end
	return Local.MaxEdgeGap(awayPath) > Local.MaxEdgeGap(towardPath) + 1
end

function Local.NormalizeGateTowardPath(template: Model, base: BasePart)
	local offset = template:GetAttribute("BaseOffset")
	if typeof(offset) ~= "CFrame" then
		return
	end
	if template:GetAttribute("GateNormalized") == true then
		return
	end

	local probe = template:Clone()
	probe.Parent = workspace
	probe:PivotTo(base.CFrame * offset)
	if Local.GateFacesAwayFromPath(probe) then
		local boundsCf = probe:GetBoundingBox()
		local pivot = probe:GetPivot()
		local rotated = CFrame.new(boundsCf.Position)
			* CFrame.Angles(0, math.pi, 0)
			* CFrame.new(boundsCf.Position):Inverse()
			* pivot
		template:SetAttribute("BaseOffset", base.CFrame:ToObjectSpace(rotated))
	end
	probe:Destroy()
	template:SetAttribute("GateNormalized", true)
end

function Local.EnsureBaseOffsets(folder: Folder)
	for _, child in folder:GetChildren() do
		if child:IsA("Model") then
			if typeof(child:GetAttribute("BaseOffset")) ~= "CFrame" then
				-- Templates keep their authored world pivot from harvest time.
				Local.CaptureBaseOffset(child, child:GetPivot())
			else
				local base = Local.NearestBase(child:GetPivot().Position)
				if base then
					Local.NormalizeGateTowardPath(child, base)
				end
			end
		end
	end
end

Local.TemplateRevision = 4

function Local.ApplyFenceRankSwaps(fences: { any })
	local swaps = PlotsConfig.FenceRankSwap
	if typeof(swaps) ~= "table" then
		return
	end
	for _, pair in swaps do
		local a = pair[1]
		local b = pair[2]
		if typeof(a) == "number" and typeof(b) == "number" and fences[a] and fences[b] then
			fences[a], fences[b] = fences[b], fences[a]
		end
	end
end

function Local.EnsureTemplates(): Folder
	local folder = ServerStorage:FindFirstChild("PlotFenceTemplates")
	if folder and folder:IsA("Folder") and #folder:GetChildren() >= PlotsConfig.MaxTier then
		if folder:GetAttribute("Revision") == Local.TemplateRevision then
			Local.EnsureBaseOffsets(folder)
			return folder
		end
		folder:Destroy()
		folder = nil
	end
	if folder then
		folder:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "PlotFenceTemplates"

	local fences = {}
	for _, child in plotsFolder:GetChildren() do
		if Local.IsPlotModel(child) then
			local fence = child:FindFirstChild("StudFence")
			if fence and fence:IsA("Model") then
				table.insert(fences, {
					fence = fence,
					parts = Local.PartCount(fence),
				})
			end
		end
	end
	table.sort(fences, function(a, b)
		return a.parts < b.parts
	end)
	Local.ApplyFenceRankSwaps(fences)

	for index, entry in fences do
		if index > PlotsConfig.MaxTier then
			break
		end
		local clone = entry.fence:Clone()
		clone.Name = "Tier" .. index
		-- Anchor to the pad Base (shared facing), not the Plot pivot.
		Local.CaptureBaseOffset(clone, entry.fence:GetPivot())
		clone.Parent = folder
	end

	-- Tiers beyond the five pads (tier 6 Diamond...) are authored in ServerStorage.ExtraPlotFences,
	-- each with a FenceTier attribute and left where it would stand on its plot.
	local extra = ServerStorage:FindFirstChild("ExtraPlotFences")
	if extra then
		for _, fence in extra:GetChildren() do
			local tier = fence:GetAttribute("FenceTier")
			if fence:IsA("Model") and typeof(tier) == "number" and tier <= PlotsConfig.MaxTier
				and not folder:FindFirstChild("Tier" .. tier) then
				local clone = fence:Clone()
				clone.Name = "Tier" .. tier
				Local.CaptureBaseOffset(clone, fence:GetPivot())
				clone.Parent = folder
			end
		end
	end

	folder:SetAttribute("Revision", Local.TemplateRevision)
	folder.Parent = ServerStorage
	return folder
end

-- Copies of the fence tiers in ReplicatedStorage.PlotFenceTemplates, for clients to preview
-- (the NewPlot announcement shows the next tier's fence). The real templates stay in
-- ServerStorage.
function Local.PublishFencePreviews(templates: Folder)
	local old = ReplicatedStorage:FindFirstChild("PlotFenceTemplates")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "PlotFenceTemplates"
	for _, template in templates:GetChildren() do
		if template:IsA("Model") then
			template:Clone().Parent = folder
		end
	end
	folder.Parent = ReplicatedStorage
end

function Local.CollectSlots()
	table.clear(Local.Slots)

	local plots = {}
	local bases = {}
	for _, child in plotsFolder:GetChildren() do
		if Local.IsPlotModel(child) then
			table.insert(plots, child)
			-- If a previous session parented a Base under the plot, put it back in the folder.
			local nested = child:FindFirstChild("Base")
			if nested and nested:IsA("BasePart") then
				nested.Parent = plotsFolder
				table.insert(bases, nested)
			end
		elseif child:IsA("BasePart") and child.Name == "Base" then
			table.insert(bases, child)
		end
	end
	table.sort(plots, function(a, b)
		return a:GetPivot().Position.Z > b:GetPivot().Position.Z
	end)

	for index, plot in plots do
		local pivot = plot:GetPivot().Position
		local nearestIndex = nil
		local nearestDist = math.huge
		for baseIndex, base in bases do
			local flat = Vector3.new(base.Position.X - pivot.X, 0, base.Position.Z - pivot.Z).Magnitude
			if flat < nearestDist then
				nearestDist = flat
				nearestIndex = baseIndex
			end
		end
		if nearestIndex == nil then
			continue
		end

		local nearest = table.remove(bases, nearestIndex) :: BasePart
		-- Path stays a sibling under Plots — not part of the plot model, not resized by tier.
		nearest.Name = "Base"
		nearest:SetAttribute("PlotIndex", index)
		if nearest.Parent ~= plotsFolder then
			nearest.Parent = plotsFolder
		end
		local authored = nearest:GetAttribute("AuthoredSize")
		if typeof(authored) ~= "Vector3" then
			authored = Vector3.new(18, 1, 12)
			nearest:SetAttribute("AuthoredSize", authored)
		end
		if nearest.Size ~= authored then
			local topY = nearest.Position.Y + nearest.Size.Y * 0.5
			nearest.Size = authored
			nearest.Position = Vector3.new(nearest.Position.X, topY - authored.Y * 0.5, nearest.Position.Z)
		end
		plot:SetAttribute("PlotIndex", index)
		plot.Name = "Plot" .. index

		-- Clear authored fences; vacant plots still show the default (tier 1) fence.
		local fence = plot:FindFirstChild("StudFence")
		if fence then
			fence:Destroy()
		end

		local slot = {
			model = plot,
			base = nearest,
			owner = nil,
		}
		table.insert(Local.Slots, slot)
		plot:SetAttribute("PlotTier", PlotsConfig.DefaultTier)
		Local.ApplyTier(slot, PlotsConfig.DefaultTier)
		-- Vacant plots do not show a training zone until a player is assigned.
		Local.ClearTrainingZone(slot)
	end
end

-- Training zones: authored TrainingZone models (ZoneTier) are harvested once, then shown only
-- while a player owns the plot. Catalog / XP: Configs.TrainingZones (not fence tier).
-- The templates sit in ReplicatedStorage so clients can preview a tier (the NewZone
-- announcement shows the next zone's model).
function Local.EnsureZoneTemplates(): Folder?
	local folder = ReplicatedStorage:FindFirstChild("TrainingZoneTemplates")
	if folder and folder:IsA("Folder") then
		return folder
	end
	local found = {}
	for _, child in plotsFolder:GetChildren() do
		if Local.IsPlotModel(child) then
			local zone = child:FindFirstChild("TrainingZone")
			local tier = zone and zone:GetAttribute("ZoneTier")
			if zone and zone:IsA("Model") and typeof(tier) == "number" and not found[tier] then
				local base = Local.NearestBase(zone:GetPivot().Position)
				if base then
					local clone = zone:Clone()
					clone.Name = "Tier" .. tier
					clone:SetAttribute("BaseOffset", base.CFrame:ToObjectSpace(zone:GetPivot()))
					local entry = TrainingZonesConfig.Get(tier)
					if entry then
						clone:SetAttribute("Theme", entry.DisplayName)
					end
					found[tier] = clone
				end
			end
		end
	end
	-- Tiers beyond the plots' own pads (there are only 5 plots) are authored in
	-- ServerStorage.ExtraTrainingZones, each carrying ZoneTier and its BaseOffset from a stub.
	local extra = ServerStorage:FindFirstChild("ExtraTrainingZones")
	if extra then
		for _, zone in extra:GetChildren() do
			local tier = zone:GetAttribute("ZoneTier")
			if zone:IsA("Model") and typeof(tier) == "number" and not found[tier]
				and typeof(zone:GetAttribute("BaseOffset")) == "CFrame" then
				local clone = zone:Clone()
				clone.Name = "Tier" .. tier
				local entry = TrainingZonesConfig.Get(tier)
				if entry then
					clone:SetAttribute("Theme", entry.DisplayName)
				end
				found[tier] = clone
			end
		end
	end
	if next(found) == nil then
		return nil
	end
	folder = Instance.new("Folder")
	folder.Name = "TrainingZoneTemplates"
	for _, clone in found do
		clone.Parent = folder
	end
	folder.Parent = ReplicatedStorage
	return folder
end

function Local.ClearTrainingZone(slot)
	local old = slot.model:FindFirstChild("TrainingZone")
	if old then
		old:Destroy()
	end
	slot.model:SetAttribute("ZoneTier", nil)
end

function Local.ApplyZoneTier(slot, tier: number)
	local templates = ReplicatedStorage:FindFirstChild("TrainingZoneTemplates")
	if not templates then
		return
	end
	tier = TrainingZonesConfig.ClampTier(tier)
	-- Highest authored zone tier at or below the requested tier (tier 0 uses the lowest one,
	-- stripped down to its outline below).
	local template = nil
	for t = math.max(tier, 1), 1, -1 do
		template = templates:FindFirstChild("Tier" .. t)
		if template then
			break
		end
	end
	if not (template and template:IsA("Model")) then
		return
	end
	local offset = template:GetAttribute("BaseOffset")
	if typeof(offset) ~= "CFrame" then
		return
	end
	Local.ClearTrainingZone(slot)
	local zone = template:Clone()
	zone.Name = "TrainingZone"
	local entry = TrainingZonesConfig.Get(tier)
	if entry then
		zone:SetAttribute("ZoneTier", tier)
		zone:SetAttribute("Theme", entry.DisplayName)
	end
	zone:PivotTo(slot.base.CFrame * offset)
	if tier < 1 then
		-- No zone yet: only the dashed floor outline stays (no pond, deck or training pad).
		zone:SetAttribute("ZoneTier", 0)
		zone:SetAttribute("Theme", nil)
		for _, child in zone:GetChildren() do
			if child.Name ~= "DashedOutline" then
				child:Destroy()
			end
		end
	end
	zone.Parent = slot.model
	slot.model:SetAttribute("ZoneTier", tier)
end

function Local.StoredZoneTier(data): number
	local stored = data.zoneTier()
	if typeof(stored) == "number" then
		return TrainingZonesConfig.ClampTier(stored)
	end
	data.zoneTier(TrainingZonesConfig.DefaultTier)
	return TrainingZonesConfig.DefaultTier
end

function Local.ApplyTier(slot, tier: number)
	tier = Local.ClampTier(tier)
	local plot = slot.model
	local base = slot.base

	local old = plot:FindFirstChild("StudFence")
	if old then
		old:Destroy()
	end

	local templates = ServerStorage:FindFirstChild("PlotFenceTemplates")
	local template = templates and templates:FindFirstChild("Tier" .. tier)
	if not (template and template:IsA("Model")) then
		return
	end

	local fence = template:Clone()
	fence.Name = "StudFence"
	local offset = template:GetAttribute("BaseOffset")
	if typeof(offset) ~= "CFrame" then
		Local.CaptureBaseOffset(template, template:GetPivot())
		offset = template:GetAttribute("BaseOffset")
	end
	if typeof(offset) ~= "CFrame" then
		offset = CFrame.new()
	end
	-- Use the nearby path only as a stable world frame for fence placement.
	fence:PivotTo(base.CFrame * offset)
	fence.Parent = plot
end

------------------------------------------------------------------------
-- Owner billboard: headshot, username and plot income over a claimed plot.
------------------------------------------------------------------------
function Local.FormatRate(rate: number): string
	if rate <= 0 then
		return "$0/s"
	end
	if rate >= 1000 then
		return `${NumberFormat.Abbreviate(rate)}/s`
	end
	local text = string.format("%.1f", rate):gsub("%.0$", "")
	return `${text}/s`
end

function Local.ClearOwnerBillboard(slot)
	local old = slot.model:FindFirstChild("OwnerBillboard")
	if old then
		old:Destroy()
	end
end

-- Keeps the anchor centred over the current fence (it grows with tier).
function Local.PlaceOwnerBillboard(slot)
	local anchor = slot.model:FindFirstChild("OwnerBillboard")
	if not (anchor and anchor:IsA("BasePart")) then
		return
	end
	local fence = slot.model:FindFirstChild("StudFence")
	local center: Vector3
	if fence and fence:IsA("Model") then
		local cf, size = fence:GetBoundingBox()
		center = cf.Position + Vector3.new(0, size.Y * 0.5, 0)
	else
		center = slot.base.Position
	end
	anchor.CFrame = CFrame.new(center + Vector3.new(0, PlotsConfig.OwnerBillboard.Height, 0))
end

function Local.BuildOwnerBillboard(slot, player: Player)
	Local.ClearOwnerBillboard(slot)
	local style = PlotsConfig.OwnerBillboard

	local anchor = Instance.new("Part")
	anchor.Name = "OwnerBillboard"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false

	local gui = Instance.new("BillboardGui")
	gui.Name = "Billboard"
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromScale(style.StudWidth, style.StudHeight)
	gui.LightInfluence = 0
	gui.MaxDistance = style.MaxDistance
	gui.Adornee = anchor
	gui.Parent = anchor

	-- Round headshot on the left with a white ring.
	local photo = Instance.new("ImageLabel")
	photo.Name = "Headshot"
	photo.AnchorPoint = Vector2.new(0, 0.5)
	photo.Position = UDim2.fromScale(0, 0.5)
	photo.Size = UDim2.fromScale(1, 1)
	photo.SizeConstraint = Enum.SizeConstraint.RelativeYY
	photo.BackgroundColor3 = Color3.fromRGB(40, 46, 60)
	photo.Image = `rbxthumb://type=AvatarHeadShot&id={player.UserId}&w=420&h=420`
	photo.Parent = gui
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = photo
	local ring = Instance.new("UIStroke")
	ring.Name = "Ring"
	ring.Color = style.Ring
	ring.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	ring.Thickness = style.RingThickness
	ring.Parent = photo

	-- Name + income to the right of the headshot.
	local textLeft = style.StudHeight / style.StudWidth + 0.04
	local function label(name: string, text: string, y: number, h: number, color: Color3): TextLabel
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromScale(textLeft, y)
		t.Size = UDim2.fromScale(1 - textLeft, h)
		t.FontFace = style.Font
		t.TextScaled = true
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.TextColor3 = color
		t.Text = text
		local stroke = Instance.new("UIStroke")
		stroke.Color = style.Stroke
		stroke.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
		stroke.Thickness = style.TextThickness
		stroke.Parent = t
		t.Parent = gui
		return t
	end
	label("Username", player.Name, 0.06, 0.46, style.NameColor)
	local income = label("Income", "$0/s", 0.54, 0.38, style.IncomeColor)
	income.RichText = true

	anchor.Parent = slot.model
	Local.PlaceOwnerBillboard(slot)
	Local.UpdateOwnerIncome(player)
end

function Local.UpdateOwnerIncome(player: Player)
	local index = Local.Assigned[player]
	local slot = index and Local.Slots[index]
	local data = Data.server[player]
	if not slot or not data then
		return
	end
	local anchor = slot.model:FindFirstChild("OwnerBillboard")
	local income = anchor and anchor:FindFirstChild("Income", true)
	if income and income:IsA("TextLabel") then
		local rate = Local.IncomeRate(data) * Gamepasses.CashMultiplier(player) * GlobalEffects.GetMultiplier("Cash")
		local suffix = if Gamepasses.Owns(player, "DoubleCash") then GamepassesConfig.DoubleCashSuffix else ""
		income.Text = Local.FormatRate(rate) .. suffix
	end
end

function Local.ClearSlot(slot)
	Local.ClearOwnerBillboard(slot)
	slot.owner = nil
	slot.model:SetAttribute("OwnerUserId", nil)
	slot.model:SetAttribute("PlotTier", PlotsConfig.DefaultTier)
	Local.ClearPlacedPets(slot.model)
	Local.ApplyTier(slot, PlotsConfig.DefaultTier)
	Local.ClearTrainingZone(slot)
end

function Local.PetsFolder(plot: Model): Folder
	local folder = plot:FindFirstChild("PlacedPets")
	if folder and folder:IsA("Folder") then
		return folder
	end
	if folder then
		folder:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "PlacedPets"
	folder.Parent = plot
	return folder
end

function Local.ClearPlacedPets(plot: Model)
	local folder = plot:FindFirstChild("PlacedPets")
	if folder then
		folder:Destroy()
	end
end

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) ~= math.huge
end

function Local.ReadPets(data): { any }
	local raw = data.plotPets()
	local list = {}
	if typeof(raw) ~= "table" then
		return list
	end
	for _, entry in raw do
		if typeof(entry) ~= "table" then
			continue
		end
		local creatureId = if typeof(entry.creatureId) == "string"
			then FishingCreatures.ResolveId(entry.creatureId)
			else nil
		if not creatureId then
			continue
		end
		table.insert(list, {
			id = if typeof(entry.id) == "string" then entry.id else HttpService:GenerateGUID(false),
			creatureId = creatureId,
			x = if finite(entry.x) then entry.x else 0,
			y = if finite(entry.y) then entry.y else 0,
			z = if finite(entry.z) then entry.z else 0,
			yaw = if finite(entry.yaw) then math.fmod(entry.yaw, 2 * math.pi) else 0,
		})
	end
	return list
end

function Local.WritePets(data, list: { any })
	data.plotPets(list)
end

function Local.InPlacementBounds(plot: Model, worldPos: Vector3): boolean
	local frame, size = PlotsConfig.PlacementFrame(plot)
	return PlotsConfig.InPlacementBounds(frame, size, worldPos)
end

-- Resolve a point on the stable plot floor, excluding decorative and player-owned objects.
function Local.PlacementSurface(slot, worldPos: Vector3): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { lobbyGround, slot.base }
	local origin = Vector3.new(worldPos.X, slot.base.Position.Y + 12, worldPos.Z)
	local hit = workspace:Raycast(origin, Vector3.new(0, -24, 0), params)
	if hit and hit.Normal.Y > 0.45 then
		return hit.Position + Vector3.new(0, 0.4, 0)
	end
	return nil
end

-- Large pets approach their tier's display limit smoothly.
function Local.PetDisplaySize(size: number, sizeId: string?): number
	local tierLimit = sizeId and PlotsConfig.PetDisplayMaxBySize[sizeId]
	local limit = tierLimit or PlotsConfig.PetDisplayMax
	local softness = PlotsConfig.PetDisplaySoftness or 2
	return size / (1 + (size / limit) ^ softness) ^ (1 / softness)
end

function Local.BuildPlacedPet(creatureId: string): Model?
	local template = FishingCreatures.Template(creatureId)
	if not template then
		return nil
	end
	local id = creatureId
	local model = template:Clone()
	model.Name = id
	model:SetAttribute("CreatureId", id)
	-- Keep the rig together. PlotPetMotion reveals it after its geometry arrives.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	FishingCreatures.ScaleToNormalSize(model, id)
	-- Variant keys: recolour for the mutation (sizing is done below, squeezed to fit the plot).
	FishingCreatures.ApplyLook(model, id, false)
	local normal = FishingCreatures.NormalSize(id)
	if normal > 1e-3 then
		local variant = CreatureVariants.Parse(id)
		local sizeId = if variant then variant.size.Id else nil
		local shown = Local.PetDisplaySize(normal * PlotsConfig.PetScale * CreatureVariants.VisualMultiplier(id), sizeId)
		model:ScaleTo(model:GetScale() * shown / normal)
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = true
			descendant.Massless = true
			if descendant.Transparency > 0 then
				descendant:SetAttribute("PlotPetTransparency", descendant.Transparency)
			end
			if descendant:IsA("PartOperation") then
				descendant:SetAttribute("PlotPetMeshSize", descendant.MeshSize)
			end
			descendant.Transparency = 1
		elseif descendant:IsA("Script") or descendant:IsA("LocalScript") then
			descendant:Destroy()
		end
	end
	model:SetAttribute("PlotPetDescendantCount", #model:GetDescendants())
	return model
end

function Local.SpawnPetOnPlot(slot, entry, ownerUserId: number)
	local model = Local.BuildPlacedPet(entry.creatureId)
	if not model then
		return
	end
	local plot = slot.model
	local world = plot:GetPivot() * CFrame.new(entry.x, entry.y, entry.z) * CFrame.Angles(0, entry.yaw, 0)
	model:PivotTo(world)
	model:SetAttribute("PetId", entry.id)
	model:SetAttribute("CreatureId", entry.creatureId)
	model:SetAttribute("OwnerUserId", ownerUserId)
	CollectionService:AddTag(model, "PlacedPlotPet")
	model.Parent = Local.PetsFolder(plot)
end

function Local.RebuildPets(player: Player, slot)
	Local.ClearPlacedPets(slot.model)
	local data = Data.server[player]
	if not data then
		return
	end
	local pets = Local.ReadPets(data)
	local stored = data.plotPets()
	local pivot = slot.model:GetPivot()
	local changed = false
	for i, entry in pets do
		local worldPos = pivot:PointToWorldSpace(Vector3.new(entry.x, entry.y, entry.z))
		local old = if typeof(stored) == "table" then stored[i] else nil
		local hadInvalidPosition = typeof(old) == "table"
			and (not finite(old.x) or not finite(old.y) or not finite(old.z))
		if typeof(old) ~= "table" or old.yaw ~= entry.yaw then
			changed = true
		end
		local distance = (worldPos - pivot.Position).Magnitude
		local nearPlot = finite(distance) and distance <= 120
		-- Repair malformed legacy transforms before spawning the existing pet.
		if hadInvalidPosition or not nearPlot or math.abs(worldPos.Y - slot.base.Position.Y) > 12 then
			local horizontal = Vector3.new(worldPos.X, slot.base.Position.Y, worldPos.Z)
			local floor = if Local.InPlacementBounds(slot.model, horizontal)
				then Local.PlacementSurface(slot, horizontal)
				else nil
			if not floor then
				local frame = PlotsConfig.PlacementFrame(slot.model)
				floor = Local.PlacementSurface(slot, frame.Position) or slot.base.Position
			end
			local localPos = pivot:PointToObjectSpace(floor)
			entry.x, entry.y, entry.z = localPos.X, localPos.Y, localPos.Z
			changed = true
		end
		Local.SpawnPetOnPlot(slot, entry, player.UserId)
	end
	if changed then
		Local.WritePets(data, pets)
	end
	slot.model:SetAttribute("PetCount", #pets)
end

function Local.OwnedSlot(player: Player)
	local index = Local.Assigned[player]
	if not index then
		return nil
	end
	local slot = Local.Slots[index]
	if not slot or slot.owner ~= player then
		return nil
	end
	return slot
end

function Local.TierOf(data): number
	local storedTier = data.plotTier()
	if typeof(storedTier) == "number" then
		return Local.ClampTier(storedTier)
	end
	return PlotsConfig.DefaultTier
end

function Local.NotifyFull(player: Player, count: number)
	Notifications.Send(player, "Error", `Your plot is full! ({count} animals)`)
end

-- Puts one backpack animal on the plot. No cooldown and no save; callers own both.
function Local.CommitPlace(player: Player, creatureId: any, worldPos: any, yaw: any): boolean
	if typeof(creatureId) ~= "string" or typeof(worldPos) ~= "Vector3" then
		return false
	end
	local slot = Local.OwnedSlot(player)
	local data = Data.server[player]
	if not slot or not data then
		return false
	end
	local id = FishingCreatures.ResolveId(creatureId)
	if not id then
		return false
	end
	if not Local.InPlacementBounds(slot.model, worldPos) then
		return false
	end

	local pets = Local.ReadPets(data)
	if #pets >= PlotsConfig.PetCap(Local.TierOf(data)) then
		Local.NotifyFull(player, #pets)
		return false
	end

	local owned = FishingServer.CountOf(data.inventory[id]())
	if owned < 1 then
		return false
	end

	local nextCount = owned - 1
	data.inventory[id](nextCount)
	FishingServer.SyncCreatureTool(player, id, nextCount)

	local pivot = slot.model:GetPivot()
	local localPos = pivot:PointToObjectSpace(worldPos)
	local lookYaw = if finite(yaw) then math.fmod(yaw, 2 * math.pi) else 0
	local entry = {
		id = HttpService:GenerateGUID(false),
		creatureId = id,
		x = localPos.X,
		y = localPos.Y,
		z = localPos.Z,
		yaw = lookYaw,
	}
	table.insert(pets, entry)
	Local.WritePets(data, pets)
	Local.SpawnPetOnPlot(slot, entry, player.UserId)
	slot.model:SetAttribute("PetCount", #pets)
	Local.UpdateOwnerIncome(player)
	return true
end

function Local.PlacePet(player: Player, creatureId: any, worldPos: any, yaw: any)
	if typeof(creatureId) ~= "string" or typeof(worldPos) ~= "Vector3"
		or not finite(worldPos.X) or not finite(worldPos.Y) or not finite(worldPos.Z)
		or not finite(yaw) or math.abs(yaw) > math.pi + 0.000001
	then
		return
	end
	local now = os.clock()
	if (lastPlaceAt[player] or 0) + PLACE_COOLDOWN > now then
		return
	end
	lastPlaceAt[player] = now
	local slot = Local.OwnedSlot(player)
	if not slot or not Local.InPlacementBounds(slot.model, worldPos) then
		return
	end
	local floor = Local.PlacementSurface(slot, worldPos)
	if not floor or math.abs(worldPos.Y - floor.Y) > PLACEMENT_HEIGHT_TOLERANCE then
		return
	end
	if Local.CommitPlace(player, creatureId, floor, yaw) then
		ProfileSaves.Request(player)
	end
end

-- A floor point inside the fence, away from pets already placed. Nil when the plot is full
-- or no ground is free.
function Local.FindSpot(slot, pets): Vector3?
	local plot = slot.model
	local cf, size = PlotsConfig.PlacementFrame(plot)
	-- Keep automatic placements grouped inside the fence.
	local fill = if plot:FindFirstChild("StudFence") then 0.72 * 0.82 else 0.82
	local halfX = size.X * 0.5 * fill
	local halfZ = size.Z * 0.5 * fill
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = {}
	local placed = plot:FindFirstChild("PlacedPets")
	if placed then
		table.insert(exclude, placed)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	params.FilterDescendantsInstances = exclude

	local function free(worldPos: Vector3): boolean
		if not Local.InPlacementBounds(plot, worldPos) then
			return false
		end
		local localPos = plot:GetPivot():PointToObjectSpace(worldPos)
		for _, pet in pets do
			local dx = pet.x - localPos.X
			local dz = pet.z - localPos.Z
			if dx * dx + dz * dz < SPOT_GAP * SPOT_GAP then
				return false
			end
		end
		return true
	end

	local function axis(span: number): { number }
		local points = { 0 }
		local cursor = SPOT_GAP
		while cursor <= span + 0.01 do
			table.insert(points, cursor)
			table.insert(points, -cursor)
			cursor += SPOT_GAP
		end
		return points
	end

	local best: Vector3? = nil
	local bestDist = math.huge
	local anyHit = false
	for _, x in axis(halfX) do
		for _, z in axis(halfZ) do
			local origin = (cf * CFrame.new(x, size.Y * 0.5 + 30, z)).Position
			local hit = workspace:Raycast(origin, Vector3.new(0, -size.Y - 60, 0), params)
			if hit and hit.Normal.Y > 0.45 then
				anyHit = true
				local pos = hit.Position + Vector3.new(0, 0.4, 0)
				if free(pos) then
					local dist = x * x + z * z
					if dist < bestDist then
						best = pos
						bestDist = dist
					end
				end
			end
		end
	end
	if best then
		return best
	end
	if anyHit then
		return nil
	end
	local fallback = cf.Position + Vector3.new(0, -size.Y * 0.5 + 1, 0)
	if free(fallback) then
		return fallback
	end
	return nil
end

function Local.AutoPlace(player: Player, creatureId: any): boolean
	local slot = Local.OwnedSlot(player)
	local data = Data.server[player]
	if not slot or not data then
		return false
	end
	local pets = Local.ReadPets(data)
	if #pets >= PlotsConfig.PetCap(Local.TierOf(data)) then
		Local.NotifyFull(player, #pets)
		return false
	end
	local spot = Local.FindSpot(slot, pets)
	if not spot then
		return false
	end
	return Local.CommitPlace(player, creatureId, spot, 0)
end

function Local.BestBackpackId(data): string?
	local inventory = data.inventory()
	if typeof(inventory) ~= "table" then
		return nil
	end
	local bestId = nil
	local bestRate = -1
	for key, value in inventory do
		local id = if typeof(key) == "string" then FishingCreatures.ResolveId(key) else nil
		if id and FishingServer.CountOf(value) > 0 then
			local rate = FishingCreatures.MoneyPerSecond(id)
			if rate > bestRate or (rate == bestRate and (bestId == nil or id < bestId)) then
				bestRate = rate
				bestId = id
			end
		end
	end
	return bestId
end

-- Fills empty plot spots with the highest-earning backpack animals, then swaps the weakest
-- placed pets (back to the backpack) for better backpack animals on the same spot.
function Local.EquipBest(player: Player)
	local data = Data.server[player]
	if not data or not Local.OwnedSlot(player) then
		return
	end
	local cap = PlotsConfig.PetCap(Local.TierOf(data))
	local placed = false
	for _ = 1, cap do
		if #Local.ReadPets(data) >= cap then
			break
		end
		local id = Local.BestBackpackId(data)
		if not id then
			break
		end
		if not Local.AutoPlace(player, id) then
			break
		end
		placed = true
	end
	-- Plot full: swap the weakest placed earners for better backpack animals, in place.
	local slot = Local.OwnedSlot(player)
	for _ = 1, cap do
		local bestId = Local.BestBackpackId(data)
		if not bestId or not slot then
			break
		end
		local weakest = nil
		local weakestRate = math.huge
		for _, pet in Local.ReadPets(data) do
			local rate = FishingCreatures.MoneyPerSecond(pet.creatureId)
			if rate < weakestRate then
				weakestRate = rate
				weakest = pet
			end
		end
		if not weakest or FishingCreatures.MoneyPerSecond(bestId) <= weakestRate then
			break
		end
		local removedData, entry = Local.RemovePlaced(player, weakest.id)
		if not removedData or not entry then
			break
		end
		local count = FishingServer.CountOf(data.inventory[entry.creatureId]()) + 1
		data.inventory[entry.creatureId](count)
		FishingServer.SyncCreatureTool(player, entry.creatureId, count)
		local worldPos = (slot.model:GetPivot() * CFrame.new(entry.x, entry.y, entry.z)).Position
		if not Local.CommitPlace(player, bestId, worldPos, entry.yaw) then
			-- Put the old pet back where it was rather than leave a gap.
			Local.CommitPlace(player, entry.creatureId, worldPos, entry.yaw)
			placed = true
			break
		end
		placed = true
	end
	if placed then
		ProfileSaves.Request(player)
	end
end

-- Takes a placed pet off the plot. Does not return it to the backpack and does not save.
function Local.RemovePlaced(player: Player, petId: any): (any?, any?)
	if typeof(petId) ~= "string" then
		return nil, nil
	end
	local slot = Local.OwnedSlot(player)
	local data = Data.server[player]
	if not slot or not data then
		return nil, nil
	end

	local pets = Local.ReadPets(data)
	local index = nil
	local entry = nil
	for i, pet in pets do
		if pet.id == petId then
			index = i
			entry = pet
			break
		end
	end
	if not index or not entry then
		return nil, nil
	end

	table.remove(pets, index)
	Local.WritePets(data, pets)

	local folder = slot.model:FindFirstChild("PlacedPets")
	if folder then
		for _, child in folder:GetChildren() do
			if child:GetAttribute("PetId") == petId then
				child:Destroy()
				break
			end
		end
	end

	slot.model:SetAttribute("PetCount", #pets)
	Local.UpdateOwnerIncome(player)
	return data, entry
end

function Local.PickupPet(player: Player, petId: any)
	local data, entry = Local.RemovePlaced(player, petId)
	if not data or not entry then
		return
	end
	local count = FishingServer.CountOf(data.inventory[entry.creatureId]()) + 1
	data.inventory[entry.creatureId](count)
	FishingServer.SyncCreatureTool(player, entry.creatureId, count)
	ProfileSaves.Request(player)
end

function Local.SellPlaced(player: Player, petId: any)
	local data, entry = Local.RemovePlaced(player, petId)
	if not data or not entry then
		return
	end
	local money = data.money()
	if typeof(money) ~= "number" then
		money = 0
	end
	local price = FishingCreatures.SellPrice(entry.creatureId) * GlobalEffects.GetMultiplier("Cash")
	data.money(money + price)
	ProfileSaves.Request(player)
	Notifications.Send(player, "Success", `Sold for ${NumberFormat.Abbreviate(price)}!`, "Purchase")
end

function Local.OnPlotMenu(player: Player, action: any, arg: any)
	local now = os.clock()
	if (lastMenuAt[player] or 0) + MENU_COOLDOWN > now then
		return
	end
	lastMenuAt[player] = now
	if action == "Equip" then
		if TutorialGate.Allows("PlacePet", player, Notifications) and Local.AutoPlace(player, arg) then
			ProfileSaves.Request(player)
		end
	elseif action == "EquipBest" then
		if TutorialGate.Allows("EquipBest", player, Notifications) then
			Local.EquipBest(player)
		end
	elseif action == "SellPlaced" then
		if TutorialGate.Allows("Sell", player, Notifications) then
			Local.SellPlaced(player, arg)
		end
	end
end

function Local.MoveToPlot(player: Player, slot, facePlot: boolean?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local base = slot.base
	local stand = base.CFrame * CFrame.new(0, base.Size.Y * 0.5 + 3, 0)
	local position = stand.Position
	local direction = base.CFrame.LookVector
	if facePlot then
		local plotPosition = slot.model:GetPivot().Position
		local towardPlot = Vector3.new(plotPosition.X - position.X, 0, plotPosition.Z - position.Z)
		if towardPlot.Magnitude > 1e-3 then
			direction = towardPlot
		end
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	root.CFrame = CFrame.lookAt(position, position + direction)
end

function Local.MoveToSpawn(player: Player, slot, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 5)
	if player.Character ~= character or slot.owner ~= player or not root or not root:IsA("BasePart") then
		return
	end
	if TrainingPads.ResumeAtSpawn(player, character, slot.model) then
		return
	end
	local data = Data.server[player]
	if data and data.tutorialStep() == TutorialConfig.Steps.FirstCatch then
		for _, zone in CollectionService:GetTagged(FishingZones.TAG) do
			if zone:IsA("BasePart") and zone:IsDescendantOf(lobby) then
				local direction = FishingZones.GetCastStand(zone, 0).LookVector
				local localDirection = zone.CFrame:VectorToObjectSpace(direction)
				local halfWidth = if math.abs(localDirection.X) >= math.abs(localDirection.Z)
					then zone.Size.X / 2 else zone.Size.Z / 2
				local approach = zone.Position - direction * (halfWidth + FIRST_CATCH_RUN_UP)
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				params.FilterDescendantsInstances = { character }
				params.RespectCanCollide = true
				local floor = workspace:Raycast(approach + Vector3.new(0, 4, 0), Vector3.new(0, -16, 0), params)
				if floor then
					local humanoid = character:FindFirstChildOfClass("Humanoid")
					local height = if humanoid then math.max(3, humanoid.HipHeight + root.Size.Y / 2) else 3
					local position = floor.Position + Vector3.new(0, height, 0)
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
					local pose = CFrame.lookAt(position, position + direction)
					root.CFrame = pose
					character:SetAttribute(TutorialConfig.SpawnPoseAttribute, pose)
					return
				end
			end
		end
	end
	Local.MoveToPlot(player, slot)
end

-- Equips one of the player's own creature tools for this creature, if they have it.
function Local.EquipCreature(player: Player, creatureId: unknown)
	if typeof(creatureId) ~= "string" then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not (humanoid and backpack) or humanoid.Health <= 0 then
		return
	end
	local held = character:FindFirstChildOfClass("Tool")
	if held and held:GetAttribute("CreatureId") == creatureId then
		return
	end
	for _, tool in backpack:GetChildren() do
		if tool:IsA("Tool") and tool:GetAttribute("CreatureId") == creatureId then
			humanoid:EquipTool(tool)
			return
		end
	end
end

function Local.Release(player: Player)
	local index = Local.Assigned[player]
	Local.Assigned[player] = nil
	lastIncomeAt[player] = nil
	if not index then
		return
	end
	local slot = Local.Slots[index]
	if slot and slot.owner == player then
		Local.ClearSlot(slot)
	end
end

function Local.IncomeRate(data): number
	local rate = 0
	for _, entry in Local.ReadPets(data) do
		rate += FishingCreatures.MoneyPerSecond(entry.creatureId)
	end
	return rate
end

function Local.PayIncome(player: Player)
	local data = Data.server[player]
	if not data or Local.Assigned[player] == nil then
		return
	end
	local rate = Local.IncomeRate(data)
	if rate <= 0 then
		lastIncomeAt[player] = os.clock()
		return
	end
	local now = os.clock()
	local previous = lastIncomeAt[player]
	lastIncomeAt[player] = now
	if typeof(previous) ~= "number" then
		return
	end
	local dt = now - previous
	if dt <= 0 or dt > 10 then
		return
	end
	local current = data.money()
	if typeof(current) ~= "number" then
		current = 0
	end
	data.money(current + rate * Gamepasses.CashMultiplier(player) * GlobalEffects.GetMultiplier("Cash") * dt)
end

-- Prefer the middle plot, then fill outward (e.g. 5 pads → 3, 2, 4, 1, 5).
function Local.AssignmentOrder(): { number }
	local n = #Local.Slots
	local order = {}
	if n == 0 then
		return order
	end
	local center = math.ceil(n / 2)
	table.insert(order, center)
	for distance = 1, n do
		local left = center - distance
		local right = center + distance
		if left >= 1 then
			table.insert(order, left)
		end
		if right <= n then
			table.insert(order, right)
		end
		if left < 1 and right > n then
			break
		end
	end
	return order
end

function Local.Assign(player: Player)
	Local.Release(player)

	local freeIndex = nil
	for _, index in Local.AssignmentOrder() do
		local slot = Local.Slots[index]
		if slot and slot.owner == nil then
			freeIndex = index
			break
		end
	end
	if freeIndex == nil then
		return
	end

	local data = Data.server[player]
	local tier = PlotsConfig.DefaultTier
	if data then
		local stored = data.plotTier()
		if typeof(stored) == "number" then
			tier = Local.ClampTier(stored)
		else
			data.plotTier(tier)
		end
	end

	local slot = Local.Slots[freeIndex]
	slot.owner = player
	Local.Assigned[player] = freeIndex
	slot.model:SetAttribute("OwnerUserId", player.UserId)
	slot.model:SetAttribute("PlotTier", tier)
	Local.ApplyTier(slot, tier)
	Local.ApplyZoneTier(slot, if data then Local.StoredZoneTier(data) else TrainingZonesConfig.DefaultTier)
	Local.RebuildPets(player, slot)
	Local.BuildOwnerBillboard(slot, player)
	lastIncomeAt[player] = os.clock()
	local character = player.Character
	if character then
		task.defer(Local.MoveToSpawn, player, slot, character)
	end
end

function Local.Refresh(player: Player)
	local index = Local.Assigned[player]
	if not index then
		return
	end
	local slot = Local.Slots[index]
	local data = Data.server[player]
	if not slot or not data or slot.owner ~= player then
		return
	end
	local stored = data.plotTier()
	local tier = if typeof(stored) == "number" then Local.ClampTier(stored) else PlotsConfig.DefaultTier
	if typeof(stored) ~= "number" then
		data.plotTier(tier)
	end
	slot.model:SetAttribute("PlotTier", tier)
	Local.ApplyTier(slot, tier)
	Local.PlaceOwnerBillboard(slot)
	-- Fence swap recreates StudFence only; pets folder is left intact.
end

function Local.SetTier(player: Player, tier: any)
	if typeof(tier) ~= "number" then
		return
	end
	local data = Data.server[player]
	if not data then
		return
	end
	tier = Local.ClampTier(tier)
	data.plotTier(tier)
	if Local.Assigned[player] == nil then
		Local.Assign(player)
		return
	end
	Local.Refresh(player)
end

-- SetPlotTier / SetZoneTier are admin-panel remotes: Configs.Admin's account only.
function Local.OnSetTierRequest(player: Player, tier: any)
	if not AdminConfig.IsAdmin(player) then
		return
	end
	Local.SetTier(player, tier)
end

-- Paid upgrade from the plot's UpgradeSign: next tier for Configs.Plots.UpgradeCost(tier).
local UPGRADE_COOLDOWN = 0.5
local lastUpgradeAt: { [Player]: number } = {}

function Local.Upgrade(player: Player)
	local now = os.clock()
	if (lastUpgradeAt[player] or 0) + UPGRADE_COOLDOWN > now then
		return
	end
	lastUpgradeAt[player] = now
	if not TutorialGate.Allows("PlotUpgrade", player, Notifications) then
		return
	end

	local slot = Local.OwnedSlot(player)
	local data = Data.server[player]
	if not slot or not data then
		return
	end
	local stored = data.plotTier()
	local tier = if typeof(stored) == "number" then Local.ClampTier(stored) else PlotsConfig.DefaultTier
	local cost = PlotsConfig.UpgradeCost(tier)
	if not cost then
		return -- already max
	end
	local money = data.money()
	if typeof(money) ~= "number" or money < cost then
		Notifications.Send(player, "Error", "Not enough money!")
		return
	end
	data.money(money - cost)
	data.plotTier(tier + 1)
	Local.Refresh(player)

	ProfileSaves.Request(player)
end

-- Training zone upgrade (independent of the plot tier).
function Local.SetZoneTier(player: Player, tier: any)
	if typeof(tier) ~= "number" then
		return
	end
	local data = Data.server[player]
	if not data then
		return
	end
	tier = TrainingZonesConfig.ClampTier(tier)
	data.zoneTier(tier)
	local index = Local.Assigned[player]
	if index == nil then
		Local.Assign(player)
		return
	end
	local slot = Local.Slots[index]
	if slot and slot.owner == player then
		Local.ApplyZoneTier(slot, tier)
	end
end

-- Paid upgrade from the ZoneUpgradeSign: next zone tier for Configs.TrainingZones.UpgradeCost.
local lastZoneUpgradeAt: { [Player]: number } = {}

function Local.UpgradeZone(player: Player)
	local now = os.clock()
	if (lastZoneUpgradeAt[player] or 0) + UPGRADE_COOLDOWN > now then
		return
	end
	lastZoneUpgradeAt[player] = now
	if not TutorialGate.Allows("ZoneUpgrade", player, Notifications) then
		return
	end

	local slot = Local.OwnedSlot(player)
	local data = Data.server[player]
	if not slot or not data then
		return
	end
	local tier = Local.StoredZoneTier(data)
	local cost = TrainingZonesConfig.UpgradeCost(tier)
	if not cost then
		return -- already max
	end
	local money = data.money()
	if typeof(money) ~= "number" or money < cost then
		Notifications.Send(player, "Error", "Not enough money!")
		return
	end
	data.money(money - cost)
	data.zoneTier(tier + 1)
	Local.ApplyZoneTier(slot, tier + 1)

	ProfileSaves.Request(player)
end

function Local.OnSetZoneTierRequest(player: Player, tier: any)
	if not AdminConfig.IsAdmin(player) then
		return
	end
	Local.SetZoneTier(player, tier)
end

function Local.OnPlacePetRequest(player: Player, creatureName: any, worldPos: any, yaw: any)
	if TutorialGate.Allowed("PlacePet", player) then
		Local.PlacePet(player, creatureName, worldPos, yaw)
	end
end

function Local.OnPickupPetRequest(player: Player, petId: any)
	if not allowPickup(player) then
		return
	end
	if not TutorialGate.Allows("PickupPet", player, Notifications) then
		return
	end
	Local.PickupPet(player, petId)
end

function Local.EnsureRemote(remotes: Folder, name: string): RemoteEvent
	local remote = remotes:FindFirstChild(name)
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	if remote then
		remote:Destroy()
	end
	remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = remotes
	return remote
end

function Local.Hook(player: Player)
	player.CharacterAdded:Connect(function(character)
		local index = Local.Assigned[player]
		if index then
			task.defer(Local.MoveToSpawn, player, Local.Slots[index], character)
		end
	end)

	task.spawn(function()
		while player.Parent and Data.server[player] == nil do
			task.wait()
		end
		if player.Parent then
			Local.Assign(player)
		end
	end)
end

function Shared.OnStart()
	Local.PublishFencePreviews(Local.EnsureTemplates())
	Local.EnsureZoneTemplates()
	Local.CollectSlots()

	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	Local.EnsureRemote(remotes, "SetPlotTier").OnServerEvent:Connect(Local.OnSetTierRequest)
	Local.EnsureRemote(remotes, "SetZoneTier").OnServerEvent:Connect(Local.OnSetZoneTierRequest)
	Local.EnsureRemote(remotes, "UpgradePlot").OnServerEvent:Connect(Local.Upgrade)
	Local.EnsureRemote(remotes, "UpgradeZone").OnServerEvent:Connect(Local.UpgradeZone)
	Local.EnsureRemote(remotes, "PlacePlotPet").OnServerEvent:Connect(Local.OnPlacePetRequest)
	Local.EnsureRemote(remotes, "PickupPlotPet").OnServerEvent:Connect(Local.OnPickupPetRequest)
	Local.EnsureRemote(remotes, "PlotMenu").OnServerEvent:Connect(Local.OnPlotMenu)
	local returnToPlot = Local.EnsureRemote(remotes, "ReturnToPlot")
	returnToPlot.OnServerEvent:Connect(function(player: Player, action: unknown, argument: unknown)
		if action == "Equip" then
			Local.EquipCreature(player, argument)
			return
		end
		if action ~= "Teleport" then
			return
		end
		local slot = Local.OwnedSlot(player)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not slot or not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
			return
		end
		if FishingServer.ConsumePlotReturn(player, argument) then
			Local.MoveToPlot(player, slot, true)
			returnToPlot:FireClient(player, argument, root.CFrame)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		lastPlaceAt[player] = nil
		lastMenuAt[player] = nil
		lastIncomeAt[player] = nil
		lastUpgradeAt[player] = nil
		lastZoneUpgradeAt[player] = nil
		Local.Release(player)
	end)
	Players.PlayerAdded:Connect(Local.Hook)
	for _, player in Players:GetPlayers() do
		Local.Hook(player)
	end

	task.spawn(function()
		local interval = PlotsConfig.IncomeInterval
		if typeof(interval) ~= "number" or interval <= 0 then
			interval = 1
		end
		while true do
			task.wait(interval)
			for player in Local.Assigned do
				if player.Parent then
					Local.PayIncome(player)
					Local.UpdateOwnerIncome(player)
				end
			end
		end
	end)
end

Shared.Refresh = Local.Refresh
Shared.Assign = Local.Assign
Shared.SetTier = Local.SetTier
Shared.PlacePet = Local.PlacePet
Shared.PickupPet = Local.PickupPet
Shared.IncomeRate = Local.IncomeRate
Shared.PayIncome = Local.PayIncome

return Shared
