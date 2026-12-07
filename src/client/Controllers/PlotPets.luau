--[[
	PlotPets
	Equip a creature from Satchel, then click anywhere inside your plot fence to place it.
	The ring shows where the click lands on the plot floor. Pick a pet up from the plot menu.
	Placed pets get an overhead name / income label. Your own pets also get a black outline.
]]

local Local = {}
local Shared = {}

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local PlotsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Plots"))
local GamepassesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Gamepasses"))
local FishingCreatures = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("FishingCreatures"))
local Rarities = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Rarities"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
local PlotPetMotion = require(script.Parent:WaitForChild("PlotPetMotion"))

local HIGHLIGHT_NAME = "OwnerHighlight"
-- Placement ring under the cursor while holding a creature.
local RING_RADIUS = 2.4
local RING_WIDTH = 0.35
local RING_OK = Color3.fromRGB(255, 220, 40) -- yellow
local RING_BAD = Color3.fromRGB(235, 70, 70)
local LABEL_PREFIX = "PlotPetLabel_"
local DOUBLE_CASH_ATTRIBUTE = GamepassesConfig.Attribute("DoubleCash")

function Local.PlotsFolder(): Folder?
	local world = Workspace:FindFirstChild("World")
	local lobby = world and world:FindFirstChild("Lobby")
	local plots = lobby and lobby:FindFirstChild("Plots")
	if plots and plots:IsA("Folder") then
		return plots
	end
	return nil
end

function Local.CreatureIdOf(model: Model): string?
	return FishingCreatures.IdOf(model)
end

-- "$99.9B/s" (K, M, B, T, Qa, Qi ... via NumberFormat).
function Local.FormatMoney(amount: number): string
	return `${NumberFormat.Abbreviate(amount)}/s`
end

-- Rainbow text: a hue sweep across the word itself (the label is wider than the word, so the
-- sweep is squeezed into the word's share of the label's width, centred).
local RAINBOW_HUES = {
	Color3.fromRGB(255, 80, 80),
	Color3.fromRGB(255, 190, 60),
	Color3.fromRGB(250, 245, 80),
	Color3.fromRGB(90, 235, 110),
	Color3.fromRGB(80, 170, 255),
	Color3.fromRGB(200, 110, 255),
}

function Local.RainbowOver(fraction: number): ColorSequence
	local span = math.clamp(fraction, 0.05, 1)
	local start = (1 - span) / 2
	local keys = {}
	for index, color in RAINBOW_HUES do
		local t = start + span * (index - 1) / (#RAINBOW_HUES - 1)
		if index == 1 and t > 0 then
			table.insert(keys, ColorSequenceKeypoint.new(0, color))
		end
		table.insert(keys, ColorSequenceKeypoint.new(math.clamp(t, 0, 1), color))
		if index == #RAINBOW_HUES and t < 1 then
			table.insert(keys, ColorSequenceKeypoint.new(1, color))
		end
	end
	return ColorSequence.new(keys)
end

function Local.LabelName(model: Model): string
	local petId = model:GetAttribute("PetId")
	if typeof(petId) == "string" and petId ~= "" then
		return LABEL_PREFIX .. petId
	end
	return LABEL_PREFIX .. tostring(model)
end

function Local.ClearOwnerVisuals(model: Model, player: Player?)
	local highlight = model:FindFirstChild(HIGHLIGHT_NAME)
	if highlight then
		highlight:Destroy()
	end
	-- Legacy labels parented under the model / old folder host.
	local legacy = model:FindFirstChild("PetInfo")
	if legacy then
		legacy:Destroy()
	end
	if player then
		local gui = player:FindFirstChild("PlayerGui")
		if gui then
			local existing = gui:FindFirstChild(Local.LabelName(model))
			if existing then
				existing:Destroy()
			end
		end
	end
end

local function bindIncomeSuffix(billboard: BillboardGui, label: TextLabel, ownerId: any, baseText: string)
	if typeof(ownerId) ~= "number" then
		return
	end

	label.RichText = true
	local ownershipChanged: RBXScriptConnection?
	local ownerJoined: RBXScriptConnection?

	local function bind(owner: Player)
		local function update()
			local ownsDoubleCash = owner:GetAttribute(DOUBLE_CASH_ATTRIBUTE) == true
			label.Text = baseText .. (if ownsDoubleCash then GamepassesConfig.DoubleCashSuffix else "")
		end
		ownershipChanged = owner:GetAttributeChangedSignal(DOUBLE_CASH_ATTRIBUTE):Connect(update)
		update()
	end

	local owner = Players:GetPlayerByUserId(ownerId)
	if owner then
		bind(owner)
	else
		ownerJoined = Players.PlayerAdded:Connect(function(joined)
			if joined.UserId == ownerId and ownerJoined then
				ownerJoined:Disconnect()
				ownerJoined = nil
				bind(joined)
			end
		end)
	end
	billboard.Destroying:Once(function()
		if ownerJoined then
			ownerJoined:Disconnect()
		end
		if ownershipChanged then
			ownershipChanged:Disconnect()
		end
	end)
end

function Local.ApplyPetVisuals(model: Model, player: Player)
	Local.ClearOwnerVisuals(model, player)
	if model:GetAttribute("PlotPetDescendantCount") and not model:GetAttribute("PlotPetReady") then
		return
	end
	local ownerId = model:GetAttribute("OwnerUserId")
	if ownerId == player.UserId then
		local style = PlotsConfig.PetHighlight
		local highlight = Instance.new("Highlight")
		highlight.Name = HIGHLIGHT_NAME
		highlight.Adornee = model
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.OutlineColor = style.Outline
		highlight.FillColor = style.Fill
		highlight.OutlineTransparency = style.OutlineTransparency
		highlight.FillTransparency = style.FillTransparency
		highlight.Parent = model
	end

	local creatureId = Local.CreatureIdOf(model)
	if not creatureId then
		return
	end
	local labelStyle = PlotsConfig.PetLabel

	-- Parent under PlayerGui (not workspace) so the label stays sharp and readable. It hangs
	-- off an anchor that PlotPetMotion glides above the middle of the pet as it wanders, so
	-- it doesn't swing with legs and fins or bob with the body. Its bottom edge sits on the
	-- anchor so the text never covers the pet.
	local billboard = Instance.new("BillboardGui")
	billboard.Name = Local.LabelName(model)
	billboard.Adornee = PlotPetMotion.LabelAnchor(model)
	-- Not AlwaysOnTop: players' overhead tags (AlwaysOnTop) always draw over pet labels.
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
	billboard.MaxDistance = labelStyle.MaxDistance
	-- No distance clamping: the label keeps its stud size at every distance.
	billboard.DistanceLowerLimit = 0
	billboard.DistanceUpperLimit = -1
	billboard.SizeOffset = Vector2.new(0, 0.5)
	billboard.ResetOnSpawn = false
	billboard.Parent = player:WaitForChild("PlayerGui")

	-- BillboardGui + TextScaled often sticks at TextSize 8, so text is sized from the label's
	-- on-screen height instead (and resized as that changes with distance).
	local function styleLabel(label: TextLabel)
		label.BackgroundTransparency = 1
		label.TextScaled = false
		label.TextWrapped = false
		label.TextStrokeTransparency = 1 -- outlined with a UIStroke instead (thickness per line)
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextYAlignment = Enum.TextYAlignment.Center
	end

	-- One line each, top to bottom (mutation and size only when it has them):
	--   Diamond        mutation, in its colour (Rainbow: a rainbow sweep)
	--   Bear           name, in its rarity's colour
	--   BIG            size
	--   $99.9B/s       income
	local lines = {}
	local mutation = FishingCreatures.MutationText(creatureId)
	if mutation then
		table.insert(lines, {
			name = "Mutation",
			text = mutation,
			color = FishingCreatures.MutationColor(creatureId) or labelStyle.NameColor,
			rainbow = FishingCreatures.IsRainbow(creatureId),
			scale = labelStyle.TagTextScale,
			stroke = labelStyle.TagStroke,
		})
	end
	table.insert(lines, {
		name = "Name",
		text = FishingCreatures.BaseName(creatureId),
		color = Rarities.Color(FishingCreatures.Rarity(creatureId)),
		scale = labelStyle.NameTextScale,
		stroke = labelStyle.NameStroke,
	})
	local size = FishingCreatures.SizeText(creatureId)
	if size then
		table.insert(lines, {
			name = "Size",
			text = size,
			color = labelStyle.SizeColor,
			scale = labelStyle.TagTextScale,
			stroke = labelStyle.TagStroke,
		})
	end
	table.insert(lines, {
		name = "Income",
		text = Local.FormatMoney(FishingCreatures.MoneyPerSecond(creatureId)),
		color = labelStyle.IncomeColor,
		scale = labelStyle.IncomeTextScale,
		stroke = labelStyle.IncomeStroke,
	})

	-- Grows upward from the anchor, one LineStuds per line.
	billboard.Size = UDim2.fromScale(labelStyle.StudWidth, labelStyle.LineStuds * #lines)
	local labels = {}
	for index, line in lines do
		local label = Instance.new("TextLabel")
		label.Name = line.name
		label.Size = UDim2.fromScale(1, 1 / #lines)
		label.Position = UDim2.fromScale(0, (index - 1) / #lines)
		label.FontFace = labelStyle.Font
		label.Text = line.text
		label.TextColor3 = if line.rainbow then Color3.new(1, 1, 1) else line.color
		styleLabel(label)
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.new(0, 0, 0)
		stroke.Thickness = line.stroke or 4
		stroke.LineJoinMode = Enum.LineJoinMode.Round
		stroke.Parent = label
		local gradient = nil
		if line.rainbow then
			gradient = Instance.new("UIGradient")
			gradient.Color = Local.RainbowOver(0.4)
			gradient.Parent = label
		end
		label.Parent = billboard
		if line.name == "Income" then
			bindIncomeSuffix(billboard, label, ownerId, line.text)
		end
		table.insert(labels, { label = label, scale = line.scale, gradient = gradient, stroke = stroke, strokeWidth = line.stroke or 4 })
	end

	-- Text sizes are fractions of one line's on-screen height.
	local function fitText()
		local lineHeight = billboard.AbsoluteSize.Y / #lines
		for _, entry in labels do
			local textSize = math.clamp(math.round(lineHeight * entry.scale), 1, 100)
			entry.label.TextSize = textSize
			-- Outline in proportion to the text (the configured width is for StrokeTextSize-pixel
			-- text), so it doesn't swallow the letters when the label is small and far away.
			entry.stroke.Thickness = math.max(entry.strokeWidth * textSize / labelStyle.StrokeTextSize, 0.5)
			local width = entry.label.AbsoluteSize.X
			if entry.gradient and width > 0 then
				entry.gradient.Color = Local.RainbowOver(entry.label.TextBounds.X / width)
			end
		end
	end
	fitText()
	billboard:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitText)

	-- Streamed-out pets leave Workspace without necessarily being destroyed.
	local ancestryConnection = model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(Workspace) then
			billboard:Destroy()
		end
	end)
	billboard.Destroying:Once(function()
		ancestryConnection:Disconnect()
	end)
end

function Local.WatchPet(model: Instance, player: Player)
	if not model:IsA("Model") then
		return
	end
	Local.ApplyPetVisuals(model, player)
	local ownerChanged = model:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
		Local.ApplyPetVisuals(model, player)
	end)
	local readyChanged = model:GetAttributeChangedSignal("PlotPetReady"):Connect(function()
		Local.ApplyPetVisuals(model, player)
	end)
	local ancestryChanged: RBXScriptConnection
	ancestryChanged = model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(Workspace) then
			ownerChanged:Disconnect()
			readyChanged:Disconnect()
			ancestryChanged:Disconnect()
		end
	end)
end

function Local.WatchPetsFolder(folder: Instance, player: Player)
	if not folder:IsA("Folder") then
		return
	end
	for _, child in folder:GetChildren() do
		Local.WatchPet(child, player)
	end
	folder.ChildAdded:Connect(function(child)
		Local.WatchPet(child, player)
	end)
end

function Local.WatchPlot(plot: Instance, player: Player)
	if not plot:IsA("Model") then
		return
	end
	local placed = plot:FindFirstChild("PlacedPets")
	if placed then
		Local.WatchPetsFolder(placed, player)
	end
	plot.ChildAdded:Connect(function(child)
		if child.Name == "PlacedPets" then
			Local.WatchPetsFolder(child, player)
		end
	end)
end

function Local.StartHighlights(player: Player)
	local plots = Local.PlotsFolder()
	if not plots then
		task.spawn(function()
			local world = Workspace:WaitForChild("World")
			local lobby = world:WaitForChild("Lobby")
			plots = lobby:WaitForChild("Plots")
			if plots:IsA("Folder") then
				for _, child in plots:GetChildren() do
					Local.WatchPlot(child, player)
				end
				plots.ChildAdded:Connect(function(child)
					Local.WatchPlot(child, player)
				end)
			end
		end)
		return
	end
	for _, child in plots:GetChildren() do
		Local.WatchPlot(child, player)
	end
	plots.ChildAdded:Connect(function(child)
		Local.WatchPlot(child, player)
	end)
end

function Shared.OnStart()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local placeRemote = remotes:WaitForChild("PlacePlotPet")

	task.spawn(function()
		local gui = player:WaitForChild("PlayerGui")
		local oldHost = gui:FindFirstChild("PlotPetLabels")
		if oldHost then
			oldHost:Destroy()
		end
	end)

	Local.StartHighlights(player)

	local function equippedCreature(): (Tool?, string?)
		local character = player.Character
		if not character then
			return nil, nil
		end
		for _, child in character:GetChildren() do
			if child:IsA("Tool") then
				local raw = child:GetAttribute("CreatureId")
				local id = if typeof(raw) == "string" then FishingCreatures.ResolveId(raw) else nil
				if id then
					return child, id
				end
			end
		end
		return nil, nil
	end

	-- Use the same floor for the preview and for the placement request.
	local function aimAt(screenX: number, screenY: number): (RaycastResult?, Vector3?, Model?)
		local camera = Workspace.CurrentCamera
		if not camera then
			return nil, nil, nil
		end
		local ray = camera:ViewportPointToRay(screenX, screenY)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local plotsFolder = Local.PlotsFolder()
		local plots = if plotsFolder then plotsFolder:GetChildren() else {}
		local excluded: { Instance } = {}
		if player.Character then
			table.insert(excluded, player.Character)
		end
		local ownedPlot: Model? = nil
		-- Wandering pets can pass between the camera and the placement surface.
		for _, plot in plots do
			if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == player.UserId then
				ownedPlot = plot
			end
			local placedPets = plot:FindFirstChild("PlacedPets")
			if placedPets then
				table.insert(excluded, placedPets)
			end
		end
		params.FilterDescendantsInstances = excluded
		local result = Workspace:Raycast(ray.Origin, ray.Direction * 500, params)
		if not result or not ownedPlot or not plotsFolder then
			return result, nil, nil
		end
		for _, plot in plots do
			if plot ~= ownedPlot and plot:IsA("Model") and result.Instance:IsDescendantOf(plot) then
				return result, nil, nil
			end
		end

		local frame, size = PlotsConfig.PlacementFrame(ownedPlot)
		local position = result.Position
		if not PlotsConfig.InPlacementBounds(frame, size, position) then
			return result, nil, nil
		end
		local surfaces: { Instance } = {}
		local lobby = plotsFolder.Parent
		local ground = lobby and lobby:FindFirstChild("Ground")
		if ground then
			table.insert(surfaces, ground)
		end
		-- Plot pads can be siblings of the plots or part of the owned plot.
		for _, child in plots do
			if child:IsA("BasePart") and child.Name == "Base" then
				table.insert(surfaces, child)
			end
		end
		local base = ownedPlot:FindFirstChild("Base")
		if base and base:IsA("BasePart") then
			table.insert(surfaces, base)
		end
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = surfaces
		local origin = Vector3.new(position.X, frame.Position.Y + 12, position.Z)
		local floor = Workspace:Raycast(origin, Vector3.new(0, -24, 0), params)
		if not floor or floor.Normal.Y <= 0.45 then
			return result, nil, nil
		end
		return floor, floor.Position + Vector3.new(0, 0.4, 0), ownedPlot
	end

	local function placeAt(screenX: number, screenY: number)
		local tool, creatureId = equippedCreature()
		if not tool or not creatureId then
			return
		end
		local _, worldPos, plot = aimAt(screenX, screenY)
		if not worldPos or not plot then
			return
		end

		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local yaw = 0
		if root and root:IsA("BasePart") then
			local flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
			if flat.Magnitude > 1e-3 then
				local localLook = plot:GetPivot():VectorToObjectSpace(flat.Unit)
				yaw = math.atan2(-localLook.X, -localLook.Z)
			end
		end

		placeRemote:FireServer(creatureId, worldPos, yaw)
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			local mouse = UserInputService:GetMouseLocation()
			placeAt(mouse.X, mouse.Y)
		elseif input.UserInputType == Enum.UserInputType.Touch then
			-- InputObject positions include the GUI inset. The ray uses viewport coordinates.
			local inset = GuiService:GetGuiInset()
			placeAt(input.Position.X + inset.X, input.Position.Y + inset.Y)
		end
	end)

	-- Placement ring: a flat ring (plus a faint fill) on the plot floor or an invalid hit.
	-- Adorned to Terrain, so its CFrame is in world space; nothing to collide with or hit.
	local ring = Instance.new("CylinderHandleAdornment")
	ring.Name = "PlotPetPlacementRing"
	ring.Radius = RING_RADIUS
	ring.InnerRadius = RING_RADIUS - RING_WIDTH
	ring.Height = 0.06
	ring.Transparency = 0.1
	ring.AlwaysOnTop = false
	ring.ZIndex = 1
	ring.Visible = false
	ring.Adornee = Workspace.Terrain
	local fill = Instance.new("CylinderHandleAdornment")
	fill.Name = "PlotPetPlacementFill"
	fill.Radius = RING_RADIUS - RING_WIDTH
	fill.Height = 0.04
	fill.Transparency = 0.75
	fill.AlwaysOnTop = false
	fill.Visible = false
	fill.Adornee = Workspace.Terrain
	local host = player:WaitForChild("PlayerGui")
	ring.Parent = host
	fill.Parent = host

	RunService.RenderStepped:Connect(function()
		local show = false
		if UserInputService.MouseEnabled and equippedCreature() then
			local mouse = UserInputService:GetMouseLocation()
			local result, _, plot = aimAt(mouse.X, mouse.Y)
			if result then
				show = true
				-- Cylinder adornments run along their Z axis: point it along the surface normal,
				-- lifted a hair so it doesn't z-fight the floor.
				local cf = CFrame.lookAt(result.Position, result.Position + result.Normal) + result.Normal * 0.05
				local color = if plot then RING_OK else RING_BAD
				ring.CFrame, fill.CFrame = cf, cf
				ring.Color3, fill.Color3 = color, color
			end
		end
		ring.Visible = show
		fill.Visible = show
	end)
end

return Shared
