--[[
	FishingClient
	Shows the power meter (MainGui.MainFrame.PowerFrame, see FishingPower) while standing on a
	fishing zone. Tapping it rates the throw, then plays a cinematic cast: letterbox bars, a directed camera and a full-body throw, with the
	stage the cast is traveling through shown at the top of the screen. Once the
	bobber lands it cuts under the water to a creature swimming up to it (seen through
	the creature's eyes), then back to the bank as the player hauls it out on the rod.
	Moving or leaving the zone afterwards reels the line in.
	Also plays other players' casts and catches so everyone sees them.
]]

local Local = {}
local Shared = {}

function Local.Start()
	local Players = game:GetService("Players")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local RunService = game:GetService("RunService")
	local TweenService = game:GetService("TweenService")
	local UserInputService = game:GetService("UserInputService")

	------------------------------------------------------------------------
	-- Transition signs fade in the first time each one comes into view.
	------------------------------------------------------------------------
	local SIGN_FADE = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	type SignFade = {
		veil: BasePart,
		range: number,
		shown: boolean,
		items: { { inst: Instance, prop: string, rest: number } },
	}

	local signFades: { SignFade } = {}
	local trackedVeils: { [BasePart]: boolean } = {}

	local function trackVeil(veil: BasePart)
		if trackedVeils[veil] then
			return
		end
		trackedVeils[veil] = true
		local range = 2000
		local items = {}
		local function hide(inst: Instance, prop: string)
			local rest = (inst :: any)[prop]
			if typeof(rest) ~= "number" then
				return
			end
			table.insert(items, { inst = inst, prop = prop, rest = rest })
			local target = inst :: any
			target[prop] = 1
		end
		for _, gui in veil:GetChildren() do
			if gui:IsA("SurfaceGui") then
				range = gui.MaxDistance
				local tint = gui:FindFirstChild("Tint")
				if tint and tint:IsA("GuiObject") then
					hide(tint, "BackgroundTransparency")
				end
				local label = gui:FindFirstChild("ZoneName")
				if label and label:IsA("TextLabel") then
					hide(label, "TextTransparency")
					local stroke = label:FindFirstChildOfClass("UIStroke")
					if stroke then
						hide(stroke, "Transparency")
					end
				end
			end
		end
		if #items == 0 then
			return
		end
		table.insert(signFades, {
			veil = veil,
			range = range,
			shown = false,
			items = items,
		})
	end

	local function watchStageSigns(stages: Instance)
		for _, inst in stages:GetDescendants() do
			if inst:IsA("BasePart") and inst.Name == "Veil" then
				trackVeil(inst)
			end
		end
		stages.DescendantAdded:Connect(function(inst)
			if inst:IsA("BasePart") and inst.Name == "Veil" then
				trackVeil(inst)
			end
		end)
	end

	local worldFolder = workspace:FindFirstChild("World")
	local stagesFolderNow = worldFolder and worldFolder:FindFirstChild("Stages")
	if stagesFolderNow then
		watchStageSigns(stagesFolderNow)
	else
		task.spawn(function()
			local world = workspace:WaitForChild("World")
			watchStageSigns(world:WaitForChild("Stages"))
		end)
	end

	local function updateSigns()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local origin = camera.CFrame.Position
		for _, sign in signFades do
			if sign.shown or not sign.veil.Parent then
				continue
			end
			if (origin - sign.veil.Position).Magnitude > sign.range then
				continue
			end
			sign.shown = true
			for _, item in sign.items do
				TweenService:Create(item.inst, SIGN_FADE, { [item.prop] = item.rest }):Play()
			end
		end
	end

	updateSigns()

	local Scripts = ReplicatedStorage:WaitForChild("Scripts")
	local Data = require(ReplicatedStorage:WaitForChild("Data"))
	local FishingZones = require(Scripts:WaitForChild("FishingZones"))
	local FishingCast = require(Scripts:WaitForChild("FishingCast"))
	local FishingCamera = require(Scripts:WaitForChild("FishingCamera"))
	local FishingCreatures = require(Scripts:WaitForChild("FishingCreatures"))
	local VariantLabels = require(Scripts:WaitForChild("VariantLabels"))
	local FishingUnderwater = require(Scripts:WaitForChild("FishingUnderwater"))
	local FishingStages = require(Scripts:WaitForChild("FishingStages"))
	local castRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CastRod")
	local BackpackGate = require(Scripts:WaitForChild("BackpackGate"))
	local MainGuiLayout = require(Scripts:WaitForChild("MainGuiLayout"))
	local RainbowWorms = require(script.Parent:WaitForChild("RainbowWorms"))
	local AdminConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Admin"))
	local Icon = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Satchel"):WaitForChild("SatchelLoader"):WaitForChild("Satchel"):WaitForChild("Packages"):WaitForChild("topbarplus"))

	local player = Players.LocalPlayer
	local gui = player:WaitForChild("PlayerGui"):WaitForChild("FishingGui")
	local topBar = gui:WaitForChild("TopBar")
	local bottomBar = gui:WaitForChild("BottomBar")
	local fadeFrame = gui:WaitForChild("Fade")
	-- Letterbox bars and the dip fade sit in their own edge-to-edge ScreenGui: FishingGui keeps
	-- its HUD inside the device safe area, which left gaps around the bars on phones.
	do
		local barsGui = Instance.new("ScreenGui")
		barsGui.Name = "FishingBars"
		barsGui.ResetOnSpawn = false
		barsGui.IgnoreGuiInset = true
		barsGui.ScreenInsets = Enum.ScreenInsets.None
		barsGui.ClipToDeviceSafeArea = false
		barsGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
		barsGui.ZIndexBehavior = gui.ZIndexBehavior
		barsGui.DisplayOrder = gui.DisplayOrder
		barsGui.Parent = gui.Parent
		topBar.Parent = barsGui
		bottomBar.Parent = barsGui
		fadeFrame.Parent = barsGui
	end
	-- Luck pill + stage bar live in CastHud, which is laid out at a 1400x220 design size and
	-- scaled to the screen so it reads the same on a phone as on a monitor.
	local castHud = gui:WaitForChild("CastHud")
	local castHudFit = castHud:WaitForChild("Fit")
	local HUD_DESIGN_HEIGHT = 950 -- screen height (px) at which the HUD is drawn 1:1
	local HUD_DESIGN_WIDTH = 1500

	local revealFit: UIScale? = nil
	local revealTopFit: UIScale? = nil

	local function fitCastHud()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local view = camera.ViewportSize
		local scale = math.clamp(math.min(view.Y / HUD_DESIGN_HEIGHT, view.X / HUD_DESIGN_WIDTH), 0.45, 1.4)
		castHudFit.Scale = scale
		if revealFit then
			revealFit.Scale = scale
		end
		if revealTopFit then
			revealTopFit.Scale = scale
		end
	end
	fitCastHud()
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		fitCastHud()
		if workspace.CurrentCamera then
			workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitCastHud)
		end
	end)
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitCastHud)
	end

	local stageCard = castHud:WaitForChild("StageCard")
	local stageTitle = stageCard:WaitForChild("Name")
	local stageOutline = stageTitle:WaitForChild("Outline")
	local luckCard = castHud:WaitForChild("LuckCard")
	local luckPop = luckCard:WaitForChild("Pop")
	local luckValue = luckCard:WaitForChild("Value")
	local luckCaption = luckCard:WaitForChild("Caption")

	------------------------------------------------------------------------
	-- Picker: choose which creature bites (Default = a normal roll from the landing stage).
	------------------------------------------------------------------------
	local selectedCatch: string? = nil -- nil = Default: normal casting
	-- Admin overrides for the cast's rolled traits (nil = keep the server's roll).
	local selectedMutation: string? = nil
	local VariantsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Variants"))
	local selectedSize: string? = nil

	local function prettyName(id: string): string
		return FishingCreatures.DisplayName(id)
	end

	local adminIcon
	local showAdminButton = true
	local viewport = Instance.new("Frame")
	viewport.Name = "AdminViewport"
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.BackgroundTransparency = 1
	viewport.ZIndex = 20

	local picker = Instance.new("Frame")
	picker.Name = "Picker"
	picker.AnchorPoint = Vector2.new(0.5, 0.5)
	picker.Position = UDim2.fromScale(0.5, 0.5)
	picker.Visible = false
	picker.Active = true
	picker.Parent = viewport

	-- Build the controls and entry point only for admins.
	if AdminConfig.IsAdmin(Players.LocalPlayer) then
		local adminGui = Instance.new("ScreenGui")
		adminGui.Name = "AdminGui"
		adminGui.ResetOnSpawn = false
		adminGui.DisplayOrder = gui.Parent:WaitForChild("GlobalEffectsGui").DisplayOrder + 1
		adminGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
		adminGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
		adminGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		adminGui.Parent = gui.Parent
		viewport.Parent = adminGui

		-- The sender can read the delivered announcement with the composer still open.
		do
			local playerGui = player:WaitForChild("PlayerGui")
			local messagesGui: ScreenGui? = nil
			local originalOrder = 0

			local function syncMessageOrder()
				local current = playerGui:FindFirstChild("MessagesGui")
				if not (current and current:IsA("ScreenGui")) then
					messagesGui = nil
					return
				end
				if current ~= messagesGui then
					messagesGui = current
					originalOrder = current.DisplayOrder
				end
				current.DisplayOrder = if picker.Visible then math.max(originalOrder, adminGui.DisplayOrder + 1) else originalOrder
			end

			picker:GetPropertyChangedSignal("Visible"):Connect(syncMessageOrder)
			playerGui.ChildAdded:Connect(function(child)
				if child.Name == "MessagesGui" then
					syncMessageOrder()
				end
			end)
			syncMessageOrder()
		end

		local dark = Color3.fromHex("#101016")
		local outline = Color3.fromHex("#17151E")
		local card = Color3.fromHex("#202027")
		local tile = Color3.fromHex("#32303C")
		local purple = Color3.fromHex("#8723BC")
		local pale = Color3.fromHex("#DCD6E7")
		local white = Color3.new(1, 1, 1)

		local function round(object: GuiObject, radius: number)
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, radius)
			corner.Parent = object
		end

		local function stroke(object: GuiObject, color: Color3, thickness: number, mode: Enum.ApplyStrokeMode)
			local line = Instance.new("UIStroke")
			line.Color = color
			line.Thickness = thickness
			line.ApplyStrokeMode = mode
			line.Parent = object
			return line
		end

		local function box(parent: Instance, name: string, color: Color3?, radius: number?)
			local frame = Instance.new("Frame")
			frame.Name = name
			frame.BackgroundTransparency = if color then 0 else 1
			frame.BackgroundColor3 = color or white
			frame.BorderSizePixel = 0
			if radius then
				round(frame, radius)
			end
			frame.Parent = parent
			return frame
		end

		local function label(parent: Instance, name: string, text: string, size: number)
			local item = Instance.new("TextLabel")
			item.Name = name
			item.BackgroundTransparency = 1
			item.Font = Enum.Font.FredokaOne
			item.TextSize = size
			item.TextColor3 = white
			item.Text = text
			item.TextXAlignment = Enum.TextXAlignment.Left
			stroke(item, dark, if size >= 20 then 2 else 1.5, Enum.ApplyStrokeMode.Contextual)
			item.Parent = parent
			return item
		end

		local function button(parent: Instance, name: string, text: string, size: number)
			local item = Instance.new("TextButton")
			item.Name = name
			item.Text = text
			item.TextSize = size
			item.TextColor3 = white
			item.Font = Enum.Font.FredokaOne
			item.BackgroundColor3 = tile
			item.BorderSizePixel = 0
			round(item, 8)
			stroke(item, dark, 1.5, Enum.ApplyStrokeMode.Contextual)
			local border = stroke(item, outline, 1, Enum.ApplyStrokeMode.Border)
			item.Parent = parent
			return item, border
		end

		local function scroller(parent: Instance, name: string, direction: Enum.ScrollingDirection)
			local scroll = Instance.new("ScrollingFrame")
			scroll.Name = name
			scroll.BackgroundTransparency = 1
			scroll.BorderSizePixel = 0
			scroll.CanvasSize = UDim2.new()
			scroll.AutomaticCanvasSize = if direction == Enum.ScrollingDirection.Y then Enum.AutomaticSize.Y else Enum.AutomaticSize.X
			scroll.ScrollingDirection = direction
			scroll.ScrollBarThickness = 5
			scroll.ScrollBarImageColor3 = Color3.fromHex("#C079EC")
			scroll.Parent = parent
			return scroll
		end

		picker.BackgroundColor3 = dark
		picker.BorderSizePixel = 0
		round(picker, 15)
		stroke(picker, outline, 3, Enum.ApplyStrokeMode.Border)

		local header = box(picker, "Header", white, 12)
		local headerGradient = Instance.new("UIGradient")
		headerGradient.Color = ColorSequence.new(Color3.fromHex("#AA41D7"), Color3.fromHex("#621198"))
		headerGradient.Rotation = 90
		headerGradient.Parent = header

		local title = label(header, "Title", "Admin Panel", 32)
		title.Position = UDim2.fromOffset(14, 0)
		title.Size = UDim2.new(1, -72, 1, 0)

		local close = Instance.new("ImageButton")
		close.Name = "CloseButton"
		close.BackgroundTransparency = 1
		close.AnchorPoint = Vector2.new(1, 0.5)
		close.Position = UDim2.new(1, -4, 0.5, 0)
		close.Size = UDim2.fromOffset(44, 44)
		close.Image = "rbxassetid://99252623207091" -- shared with the Animal Index
		close.ScaleType = Enum.ScaleType.Fit
		close.Parent = header

		local nav = box(picker, "Navigation", card, 10)
		local tabs = { "Fishing", "Plot", "Announcement", "Effects", "Countdown", "Movement" }
		local navButtons = {}
		for _, name in tabs do
			navButtons[name] = button(nav, "Nav" .. name, name, 16)
		end

		local pages = box(picker, "Pages", card, 11)
		local fishing = scroller(pages, "FishingPage", Enum.ScrollingDirection.Y)
		local plot = scroller(pages, "PlotPage", Enum.ScrollingDirection.Y)
		local announcement = scroller(pages, "AnnouncementPage", Enum.ScrollingDirection.Y)
		local effectsPage = scroller(pages, "EffectsPage", Enum.ScrollingDirection.Y)
		local countdownPage = scroller(pages, "CountdownPage", Enum.ScrollingDirection.Y)
		local movementPage = scroller(pages, "MovementPage", Enum.ScrollingDirection.Y)
		for _, page in { fishing, plot, announcement, effectsPage, countdownPage, movementPage } do
			page.Position = UDim2.fromOffset(3, 3)
			page.Size = UDim2.new(1, -6, 1, -6)
			page.VerticalScrollBarInset = Enum.ScrollBarInset.Always
		end

		require(script.AdminMovement).Mount(movementPage, Players.LocalPlayer, box, button, label, purple, pale, tile, white)

		local padding = Instance.new("UIPadding")
		padding.PaddingTop = UDim.new(0, 8)
		padding.PaddingBottom = UDim.new(0, 10)
		padding.PaddingLeft = UDim.new(0, 8)
		padding.PaddingRight = UDim.new(0, 7)
		padding.Parent = fishing

		local sections = Instance.new("UIListLayout")
		sections.Padding = UDim.new(0, 7)
		sections.SortOrder = Enum.SortOrder.LayoutOrder
		sections.Parent = fishing

		local function chipRow(name: string, order: number, entries: { any }, get: () -> string?, set: (string?) -> ())
			local row = box(fishing, name)
			row.LayoutOrder = order
			row.Size = UDim2.new(1, 0, 0, 49)

			local caption = label(row, "Label", name, 15)
			caption.Size = UDim2.fromOffset(66, 42)

			local choices = scroller(row, "Choices", Enum.ScrollingDirection.X)
			choices.Position = UDim2.fromOffset(68, 0)
			choices.Size = UDim2.new(1, -68, 1, 0)
			local layout = Instance.new("UIListLayout")
			layout.FillDirection = Enum.FillDirection.Horizontal
			layout.Padding = UDim.new(0, 6)
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Parent = choices

			local chips = {}
			local function paint()
				local current = get() or "Random"
				for id, chip in chips do
					chip.BackgroundColor3 = if id == current then purple else tile
				end
			end

			local options = { { Id = "Random" } }
			for _, entry in entries do
				table.insert(options, entry)
			end
			for index, entry in options do
				local chip = button(choices, entry.Id, entry.Id, 14)
				chip.LayoutOrder = index
				chip.AutomaticSize = Enum.AutomaticSize.X
				chip.Size = UDim2.fromOffset(0, 42)
				chip.TextColor3 = entry.Color or white
				local inset = Instance.new("UIPadding")
				inset.PaddingLeft = UDim.new(0, 11)
				inset.PaddingRight = UDim.new(0, 11)
				inset.Parent = chip
				chips[entry.Id] = chip
				chip.Activated:Connect(function()
					set(if entry.Id == "Random" then nil else entry.Id)
					paint()
				end)
			end
			paint()
		end

		do
			local toggle = button(fishing, "ForceSecretCasts", "", 16)
			toggle.LayoutOrder = -5
			toggle.Size = UDim2.new(1, 0, 0, 42)

			local pending = false
			local function updateToggle()
				local enabled = castRemote:GetAttribute("ForceSecretCasts") == true
				toggle.Text = if pending then "Global Secret Casts · Updating…"
					elseif enabled then "Global Secret Casts · On" else "Global Secret Casts · Off"
				toggle.BackgroundColor3 = if enabled then purple else tile
			end

			castRemote:GetAttributeChangedSignal("ForceSecretCasts"):Connect(updateToggle)
			updateToggle()
			local setGlobalSecretCasts = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetGlobalSecretCasts") :: RemoteFunction
			local Notify = require(Scripts:WaitForChild("Notify"))
			toggle.Activated:Connect(function()
				if pending then
					return
				end
				pending = true
				updateToggle()
				local enabled = castRemote:GetAttribute("ForceSecretCasts") ~= true
				local ok, updated, message = pcall(setGlobalSecretCasts.InvokeServer, setGlobalSecretCasts, enabled)
				pending = false
				updateToggle()
				if not ok or updated ~= true then
					Notify.Error(if ok and typeof(message) == "string" then message else "Could not update global Secret Casts. Try again.")
				end
			end)
		end

		-- Request a cast style from the server. Random keeps the usual Secret Cast roll.
		do
			local CastStyles = require(Scripts:WaitForChild("FishingCastStyles"))
			local castEntries = { { Id = "Default" } }
			for _, entry in CastStyles.PickerOrder do
				table.insert(castEntries, { Id = entry.Id, Color = if entry.Id == "Secret" then Color3.fromHex("#FFD35C") else nil })
			end
			chipRow("Cast", -4, castEntries, function()
				return player:GetAttribute("CastStyleTemp")
			end, function(value)
				player:SetAttribute("CastStyleTemp", value)
			end)
		end
		chipRow("Mutation", -2,VariantsConfig.Mutations, function()
			return selectedMutation
		end, function(value)
			selectedMutation = value
		end)
		chipRow("Size", -1, VariantsConfig.Sizes, function()
			return selectedSize
		end, function(value)
			selectedSize = value
		end)

		local catchTitle = label(fishing, "CatchTitle", "Select Catch", 20)
		catchTitle.Size = UDim2.new(1, 0, 0, 26)
		catchTitle.LayoutOrder = 0

		local catchGrids = {}
		local catchButtons = {}
		local function refreshChoices()
			for id, choice in catchButtons do
				local selected = id == (selectedCatch or "")
				choice.Button.BackgroundColor3 = if selected then Color3.fromHex("#582172") else tile
				choice.Stroke.Color = if selected then Color3.fromHex("#E897FF") else Color3.fromHex("#484251")
				choice.Stroke.Thickness = if selected then 2 else 1
			end
		end

		local function addCatchSection(name: string, order: number)
			local stageTitle = label(fishing, name .. "Header", name, 16)
			stageTitle.TextColor3 = Color3.fromHex("#ECC4FF")
			stageTitle.Size = UDim2.new(1, 0, 0, 25)
			stageTitle.LayoutOrder = order * 2

			local grid = box(fishing, name .. "Grid")
			grid.Size = UDim2.new(1, 0, 0, 0)
			grid.AutomaticSize = Enum.AutomaticSize.Y
			grid.LayoutOrder = order * 2 + 1
			local layout = Instance.new("UIGridLayout")
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.CellPadding = UDim2.fromOffset(7, 7)
			layout.Parent = grid
			table.insert(catchGrids, layout)
			return grid
		end

		local function addCatch(id: string, name: string, order: number, grid: Frame)
			local tileButton, border = button(grid, id, "", 14)
			tileButton.LayoutOrder = order
			catchButtons[id] = { Button = tileButton, Stroke = border }

			local hasPreview = FishingCreatures.HasThumbnail(id)
			if hasPreview then
				local preview = Instance.new("ImageLabel")
				preview.ScaleType = Enum.ScaleType.Fit
				preview.Name = "Preview"
				preview.BackgroundTransparency = 1
				preview.Position = UDim2.fromOffset(4, 3)
				preview.Size = UDim2.new(1, -8, 1, -26)
				preview.Parent = tileButton
				FishingCreatures.ShowThumbnail(preview, id)
			end

			local nameLabel = label(tileButton, "Title", name, 13)
			nameLabel.AnchorPoint = Vector2.new(0, 1)
			nameLabel.Position = UDim2.new(0, 3, 1, -2)
			nameLabel.Size = if hasPreview then UDim2.new(1, -6, 0, 27) else UDim2.new(1, -6, 1, -4)
			nameLabel.TextXAlignment = Enum.TextXAlignment.Center
			nameLabel.TextWrapped = true
			nameLabel.TextTruncate = Enum.TextTruncate.AtEnd

			tileButton.Activated:Connect(function()
				selectedCatch = id
				refreshChoices()
			end)
		end

		local defaultCatch, defaultBorder = button(fishing, "Default", "Default (normal roll)", 15)
		defaultCatch.LayoutOrder = 1
		defaultCatch.Size = UDim2.fromOffset(160, 44)
		catchButtons[""] = { Button = defaultCatch, Stroke = defaultBorder }
		defaultCatch.Activated:Connect(function()
			selectedCatch = nil
			refreshChoices()
		end)
		local creatures = FishingCreatures.All()
		table.sort(creatures, function(a, b)
			local stageA, stageB = a.Stage or math.huge, b.Stage or math.huge
			if stageA ~= stageB then
				return stageA < stageB
			end
			return (a.Order or 0) < (b.Order or 0)
		end)
		local stage, catchGrid
		for index, entry in creatures do
			if entry.Stage ~= stage or not catchGrid then
				stage = entry.Stage
				catchGrid = addCatchSection(FishingCreatures.StageName(stage), if typeof(stage) == "number" then stage else 999)
			end
			addCatch(entry.Id, entry.DisplayName, index, catchGrid)
		end
		refreshChoices()

		local PlotsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Plots"))
		local TrainingZonesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("TrainingZones"))
		local remotes = ReplicatedStorage:WaitForChild("Remotes")
		local setTierRemote = remotes:WaitForChild("SetPlotTier")
		local setZoneTierRemote = remotes:WaitForChild("SetZoneTier")

		do
			local grantRemote = remotes:WaitForChild("AdminGrantPets") :: RemoteEvent
			local row = box(fishing, "PetGrants")
			row.LayoutOrder = -3
			row.Size = UDim2.new(1, 0, 0, 42)

			local give = button(row, "GivePet", "Give pet", 16)
			give.Size = UDim2.new(0.5, -4, 1, 0)
			give.Activated:Connect(function()
				grantRemote:FireServer("One", selectedCatch, selectedMutation, selectedSize)
			end)

			local giveAll = button(row, "GiveAllPets", "Give all pets", 16)
			giveAll.Position = UDim2.new(0.5, 4, 0, 0)
			giveAll.Size = UDim2.new(0.5, -4, 1, 0)
			giveAll.Activated:Connect(function()
				grantRemote:FireServer("All")
			end)
		end

		local function tierSection(name: string, heading: string, description: string, first: number, last: number, get, remote)
			local section = box(plot, name)
			local titleLabel = label(section, "Title", heading, 20)
			titleLabel.Size = UDim2.new(1, 0, 0, 27)
			local hint = label(section, "Description", description, 14)
			hint.TextColor3 = pale
			hint.TextWrapped = true
			hint.Position = UDim2.fromOffset(0, 28)
			hint.Size = UDim2.new(1, 0, 0, 34)

			local row = box(section, "Tiers")
			row.Position = UDim2.fromOffset(0, 67)
			row.Size = UDim2.new(1, 0, 1, -67)
			local grid = Instance.new("UIGridLayout")
			grid.SortOrder = Enum.SortOrder.LayoutOrder
			grid.CellPadding = UDim2.fromOffset(6, 6)
			grid.Parent = row

			local buttons = {}
			local function paint(tier: number)
				for index, item in buttons do
					item.BackgroundColor3 = if index == tier then purple else tile
				end
			end
			for tier = first, last do
				local item = button(row, name .. tier, tostring(tier), 17)
				item.LayoutOrder = tier
				item.Activated:Connect(function()
					remote:FireServer(tier)
					paint(tier)
				end)
				buttons[tier] = item
			end
			task.spawn(function()
				while section.Parent do
					paint(get())
					task.wait(0.35)
				end
			end)
			return function(width: number, top: number)
				local columns = math.clamp(math.floor((width + 6) / 50), 1, math.min(9, last - first + 1))
				local cellWidth = math.min(62, math.floor((width - 6 * (columns - 1)) / columns))
				local rows = math.ceil((last - first + 1) / columns)
				grid.FillDirectionMaxCells = columns
				grid.CellSize = UDim2.fromOffset(cellWidth, 44)
				local height = 67 + rows * 50 - 6
				section.Position = UDim2.fromOffset(9, top)
				section.Size = UDim2.fromOffset(width, height)
				return top + height
			end
		end

		local fitPlot = tierSection("PlotTier", "Plot Tier",
			"Fence tiers raise pet capacity (10 / 12 / 14 / 16 / 18).",
			1, PlotsConfig.MaxTier, function()
				local value = Data.client.plotTier()
				if typeof(value) ~= "number" then
					return PlotsConfig.DefaultTier
				end
				return math.clamp(math.floor(value), 1, PlotsConfig.MaxTier)
			end, setTierRemote)

		local fitZone = tierSection("ZoneTier", "Training Zone Tier",
			"Upgrades the training zone next to your plot.",
			0, TrainingZonesConfig.MaxTier, function()
				local value = Data.client.zoneTier()
				return if typeof(value) == "number" then TrainingZonesConfig.ClampTier(value) else TrainingZonesConfig.DefaultTier
			end, setZoneTierRemote)

		local function choiceRow(name: string, order: number, heading: string, choices: {any}, initial: any, suffix: string, changed: ((any) -> ())?, parent: Instance)
			local row = box(parent, name)
			row.LayoutOrder = order
			row.Size = UDim2.new(1, 0, 0, 65)
			local caption = label(row, "Label", heading, 14)
			caption.Size = UDim2.new(1, 0, 0, 19)
			caption.TextColor3 = pale

			local selected = initial
			local choicesByValue = {}
			local function select(value, quiet: boolean?)
				selected = value
				for key, option in choicesByValue do
					option.BackgroundColor3 = if key == value then purple else tile
				end
				if changed and not quiet then
					changed(value)
				end
			end
			for index, value in choices do
				local option = button(row, tostring(value), tostring(value) .. suffix, 14)
				option.Position = UDim2.new((index - 1) / #choices, 2, 0, 23)
				option.Size = UDim2.new(1 / #choices, -4, 0, 42)
				choicesByValue[value] = option
				option.Activated:Connect(function()
					select(value)
				end)
			end
			select(initial)
			return row, function()
				return selected
			end, select
		end

		do
			local announcementConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Announcements"))
			local richText = require(Scripts:WaitForChild("AnnouncementRichText"))
			local textEditor = require(Scripts:WaitForChild("AnnouncementTextEditor"))

			local surface = Color3.fromHex("#292532")
			local field = Color3.fromHex("#18151F")
			local edge = Color3.fromHex("#463953")
			local active = Color3.fromHex("#7550A6")
			local muted = Color3.fromHex("#C6B9D5")
			local success = Color3.fromHex("#92E8BB")
			local errorColor = Color3.fromHex("#FF9FAF")

			announcement.Size = UDim2.new(1, -6, 1, -64)
			local composer = box(announcement, "Composer")
			composer.Position = UDim2.fromOffset(9, 8)
			composer.Size = UDim2.new(1, -18, 0, 0)
			composer.AutomaticSize = Enum.AutomaticSize.Y

			local function stack(parent: Instance, spacing: number)
				local layout = Instance.new("UIListLayout")
				layout.SortOrder = Enum.SortOrder.LayoutOrder
				layout.Padding = UDim.new(0, spacing)
				layout.Parent = parent
				return layout
			end

			local columns = stack(composer, 10)
			local function section(name: string, order: number)
				local sectionFrame = box(composer, name, surface, 12)
				sectionFrame.LayoutOrder = order
				sectionFrame.AutomaticSize = Enum.AutomaticSize.Y
				stroke(sectionFrame, edge, 1, Enum.ApplyStrokeMode.Border)
				local inset = Instance.new("UIPadding")
				inset.PaddingTop = UDim.new(0, 12)
				inset.PaddingBottom = inset.PaddingTop
				inset.PaddingLeft = inset.PaddingTop
				inset.PaddingRight = inset.PaddingTop
				inset.Parent = sectionFrame
				stack(sectionFrame, 8)
				return sectionFrame
			end

			local editorCard = section("Editor", 1)
			local deliveryCard = section("Delivery", 2)
			local function fitComposer()
				local split = composer.AbsoluteSize.X >= 590
				columns.FillDirection = if split then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
				editorCard.Size = if split then UDim2.new(0.55, -5, 0, 0) else UDim2.new(1, 0, 0, 0)
				deliveryCard.Size = if split then UDim2.new(0.45, -5, 0, 0) else UDim2.new(1, 0, 0, 0)
			end
			composer:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitComposer)
			fitComposer()

			local function heading(parent: Instance, name: string, text: string, order: number)
				local item = label(parent, name, text, 18)
				item.Size = UDim2.new(1, 0, 0, 24)
				item.LayoutOrder = order
				return item
			end

			local messageHeading = box(editorCard, "MessageHeading")
			messageHeading.Size = UDim2.new(1, 0, 0, 24)
			messageHeading.LayoutOrder = 1
			local messageTitle = heading(messageHeading, "Heading", "Message", 1)
			messageTitle.Size = UDim2.new(1, -66, 0, 24)
			local counter = label(messageHeading, "CharacterCounter", "", 13)
			counter.AnchorPoint = Vector2.new(1, 0)
			counter.Position = UDim2.fromScale(1, 0)
			counter.Size = UDim2.fromOffset(66, 24)
			counter.TextXAlignment = Enum.TextXAlignment.Right

			local input = Instance.new("TextBox")
			input.Name = "MessageInput"
			input.AutoLocalize = false
			input.AutomaticSize = Enum.AutomaticSize.Y
			input.LayoutOrder = 2
			input.BackgroundColor3 = field
			input.BorderSizePixel = 0
			input.ClearTextOnFocus = false
			input.Font = Enum.Font.FredokaOne
			input.MultiLine = true
			input.PlaceholderColor3 = muted
			input.PlaceholderText = "Write an announcement…"
			input.Size = UDim2.new(1, 0, 0, 82)
			input.Text = ""
			input.TextColor3 = white
			input.TextSize = 16
			input.TextWrapped = true
			input.TextXAlignment = Enum.TextXAlignment.Left
			input.TextYAlignment = Enum.TextYAlignment.Top
			round(input, 8)
			local inputBorder = stroke(input, edge, 1, Enum.ApplyStrokeMode.Border)
			input.Focused:Connect(function()
				inputBorder.Color = active
			end)
			input.FocusLost:Connect(function()
				inputBorder.Color = edge
			end)
			local inputPadding = Instance.new("UIPadding")
			inputPadding.PaddingTop = UDim.new(0, 10)
			inputPadding.PaddingBottom = inputPadding.PaddingTop
			inputPadding.PaddingLeft = inputPadding.PaddingTop
			inputPadding.PaddingRight = inputPadding.PaddingTop
			inputPadding.Parent = input
			input.Parent = editorCard

			local function grid(parent: Instance, cells: number, height: number)
				local layout = Instance.new("UIGridLayout")
				layout.SortOrder = Enum.SortOrder.LayoutOrder
				layout.CellPadding = UDim2.fromOffset(4, 4)
				layout.CellSize = UDim2.new(1 / cells, -4, 0, height)
				layout.FillDirectionMaxCells = cells
				layout.Parent = parent
			end

			local function toolbar(name: string, order: number, commands: {string})
				local row = box(editorCard, name)
				row.LayoutOrder = order
				local cells = math.min(4, #commands)
				row.Size = UDim2.new(1, 0, 0, math.ceil(#commands / cells) * 42 - 4)
				grid(row, cells, 38)
				local controls = {}
				for index, command in commands do
					local control = button(row, command, command, 13)
					control.LayoutOrder = index
					controls[command] = control
				end
				return controls
			end

			local formatButtons = toolbar("Formatting", 3, { "Bold", "Italic", "Underline", "Clear" })
			local paletteButtons = toolbar("Colors", 4, richText.Palette)
			for name, color in richText.PaletteColors do
				paletteButtons[name].TextColor3 = Color3.fromHex(color)
			end
			local rainbowButton = paletteButtons.Rainbow
			local rainbowStyle = bit32.lshift(table.find(richText.Palette, "Rainbow") - 1, 3)
			local rainbowSample = richText.Encode(table.create(#rainbowButton.Text, rainbowStyle))
			rainbowButton.RichText = true
			rainbowButton.Text = richText.Render(rainbowButton.Text, rainbowSample)

			local previewCard = box(editorCard, "PreviewCard", field, 8)
			previewCard.LayoutOrder = 5
			previewCard.Size = UDim2.new(1, 0, 0, 0)
			previewCard.AutomaticSize = Enum.AutomaticSize.Y
			local previewHeading = label(previewCard, "Heading", "Preview", 14)
			previewHeading.Position = UDim2.fromOffset(10, 6)
			previewHeading.Size = UDim2.new(1, -108, 0, 32)
			previewHeading.TextColor3 = muted
			local replay = button(previewCard, "Replay", "Replay typing", 12)
			replay.AnchorPoint = Vector2.new(1, 0)
			replay.Position = UDim2.new(1, -6, 0, 6)
			replay.Size = UDim2.fromOffset(92, 32)
			replay.Visible = false
			local preview = label(previewCard, "Message", "", 16)
			preview.AutoLocalize = false
			preview.Position = UDim2.fromOffset(10, 44)
			preview.Size = UDim2.new(1, -20, 0, 32)
			preview.AutomaticSize = Enum.AutomaticSize.Y
			preview.TextWrapped = true
			preview.TextYAlignment = Enum.TextYAlignment.Top
			local previewPadding = Instance.new("UIPadding")
			previewPadding.PaddingBottom = UDim.new(0, 10)
			previewPadding.Parent = preview

			local editor = textEditor.Attach(input, preview, announcementConfig.MaxCharacters)
			local flags = { Bold = 1, Italic = 2, Underline = 4 }
			for name, flag in flags do
				formatButtons[name].Activated:Connect(function()
					editor.Toggle(flag)
				end)
			end
			formatButtons.Clear.Activated:Connect(editor.Clear)
			for index, name in richText.Palette do
				paletteButtons[name].Activated:Connect(function()
					editor.SetColor(index - 1)
				end)
			end

			local previewTween: Tween? = nil
			local function resetPreview()
				if previewTween then
					previewTween:Cancel()
					previewTween = nil
				end
				preview.MaxVisibleGraphemes = -1
			end
			local function paintFormatting()
				for name, flag in flags do
					formatButtons[name].BackgroundColor3 = if editor.HasFlag(flag) then active else tile
				end
				for index, name in richText.Palette do
					paletteButtons[name].BackgroundColor3 = if editor.HasColor(index - 1) then active else tile
				end
				preview.TextColor3 = if input.Text == "" then muted else white
				resetPreview()
			end
			editor.Changed:Connect(paintFormatting)
			paintFormatting()

			heading(deliveryCard, "Heading", "Delivery", 1)
			local function choices(name: string, title: string, order: number, values: {any}, initial: any, cells: number, display: (any) -> string, changed: ((any) -> ())?)
				local row = box(deliveryCard, name)
				row.LayoutOrder = order
				local height = math.ceil(#values / cells) * 44 - 4
				row.Size = UDim2.new(1, 0, 0, height + 24)

				local caption = label(row, "Label", title, 14)
				caption.Size = UDim2.new(1, 0, 0, 20)
				caption.TextColor3 = muted
				local options = box(row, "Options")
				options.Position = UDim2.fromOffset(0, 24)
				options.Size = UDim2.new(1, 0, 0, height)
				grid(options, cells, 40)

				local selected = initial
				local buttons = {}
				local borders = {}
				local function paint()
					for key, option in buttons do
						option.BackgroundColor3 = if key == selected then active else tile
						borders[key].Color = if key == selected then Color3.fromHex("#B795E1") else edge
					end
				end
				for index, value in values do
					local option, border = button(options, tostring(value), display(value), 13)
					option.LayoutOrder = index
					buttons[value] = option
					borders[value] = border
					option.Activated:Connect(function()
						selected = value
						paint()
						if changed then
							changed(value)
						end
					end)
				end
				paint()
				return row, function()
					return selected
				end
			end

			local function updateBannerPreview(style: string)
				editor.SetAdminBanner(style == announcementConfig.AdminBannerStyle)
			end
			local _, getBannerStyle = choices("BannerStyle", "Banner style", 2, announcementConfig.BannerStyles,
				announcementConfig.DefaultBannerStyle, 2, tostring, updateBannerPreview)
			updateBannerPreview(getBannerStyle())
			local speedRow, getSpeed = choices("TypewriterSpeed", "Typing speed", 4, announcementConfig.TypewriterSpeeds,
				announcementConfig.DefaultSpeed, 5, function(speed)
					return tostring(announcementConfig.SpeedMultiplier[speed]) .. "×"
				end)
			speedRow.Visible = false
			local _, getMode = choices("DisplayMode", "Reveal", 3, { "Static", "Typewriter" }, "Static", 2, tostring, function(mode)
				speedRow.Visible = mode == "Typewriter"
				replay.Visible = speedRow.Visible
				resetPreview()
			end)
			local _, getDuration = choices("DisplayTime", "Read time", 5, announcementConfig.DisplayTimes,
				announcementConfig.DefaultDisplayTime, 4, function(seconds)
					return tostring(seconds) .. "s"
				end)
			replay.Activated:Connect(function()
				local draft = input.Text
				if draft:find("%S") and utf8.len(draft) then
					resetPreview()
					local duration, count = announcementConfig.TypewriterTiming(preview.ContentText, getSpeed())
					preview.MaxVisibleGraphemes = 0
					previewTween = TweenService:Create(preview, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
						MaxVisibleGraphemes = count,
					})
					previewTween:Play()
				end
			end)

			local footer = box(pages, "AnnouncementFooter", surface, 10)
			footer.AnchorPoint = Vector2.new(0, 1)
			footer.Position = UDim2.new(0, 6, 1, -6)
			footer.Size = UDim2.new(1, -12, 0, 50)
			stroke(footer, edge, 1, Enum.ApplyStrokeMode.Border)
			local function syncFooter()
				footer.Visible = announcement.Visible
			end
			announcement:GetPropertyChangedSignal("Visible"):Connect(syncFooter)
			syncFooter()

			local send = button(footer, "Send", "Send", 15)
			send.AnchorPoint = Vector2.new(1, 0.5)
			send.Position = UDim2.new(1, -5, 0.5, 0)
			send.Size = UDim2.fromOffset(100, 40)

			local status = label(footer, "Status", "", 13)
			status.Position = UDim2.fromOffset(10, 0)
			status.Size = UDim2.new(1, -124, 1, 0)
			status.TextWrapped = true

			local sending = false
			local function updateCounter()
				local draft = input.Text
				local length = utf8.len(draft)
				local withinLimit = length ~= nil and length <= announcementConfig.MaxCharacters and #draft <= announcementConfig.MaxBytes
				counter.Text = (if length then tostring(length) else "—") .. "/" .. announcementConfig.MaxCharacters
				counter.TextColor3 = if withinLimit then muted else errorColor
				local hasText = draft:find("%S") ~= nil
				local canSend = not sending and withinLimit and hasText
				replay.Interactable = withinLimit and hasText
				send.Interactable = canSend
				send.BackgroundColor3 = if canSend then purple else tile
				send.TextColor3 = if canSend or sending then white else muted
			end
			input:GetPropertyChangedSignal("Text"):Connect(updateCounter)
			updateCounter()

			send.Activated:Connect(function()
				if sending or not send.Interactable then
					return
				end
				local remote = remotes:FindFirstChild("SendAnnouncement")
				if not (remote and remote:IsA("RemoteFunction")) then
					status.TextColor3 = errorColor
					status.Text = "Announcements are unavailable. Try again."
					return
				end

				sending = true
				input:ReleaseFocus()
				input.TextEditable = false
				send.Text = "Sending…"
				status.Text = ""
				updateCounter()
				local ok, sent, message = pcall(remote.InvokeServer, remote, input.Text, getMode() == "Typewriter",
					getSpeed(), getDuration(), editor.Styles(), getBannerStyle())
				sending = false
				input.TextEditable = true
				send.Text = "Send"
				if ok and sent == true then
					input.Text = ""
				end
				status.TextColor3 = if ok and sent == true then success else errorColor
				status.Text = if ok and typeof(message) == "string" then message else "Could not send. Try again."
				updateCounter()
			end)
		end

		do
			local configs = ReplicatedStorage:WaitForChild("Configs")
			local effects = require(configs:WaitForChild("GlobalEffects"))
			local worms = require(configs:WaitForChild("RainbowWorms"))
			local effectsGui = player:WaitForChild("PlayerGui"):WaitForChild("GlobalEffectsGui")
			local gradients = effectsGui:WaitForChild("BottomRightFrame"):WaitForChild("Effects"):WaitForChild("TierGradients")
			local form = box(effectsPage, "EffectControls")
			form.Position = UDim2.fromOffset(10, 10)
			form.Size = UDim2.new(1, -20, 0, 0)
			form.AutomaticSize = Enum.AutomaticSize.Y

			local surface = Color3.fromHex("#292532")
			local fieldColor = Color3.fromHex("#191721")
			local muted = Color3.fromHex("#C2B6D1")
			local mint = Color3.fromHex("#A2F0D4")
			local giftColor = Color3.fromHex("#215C54")
			local line = Color3.fromHex("#43394F")
			local function list(parent: Instance, spacing: number)
				local layout = Instance.new("UIListLayout")
				layout.SortOrder = Enum.SortOrder.LayoutOrder
				layout.Padding = UDim.new(0, spacing)
				layout.Parent = parent
			end
			local function section(parent: Instance, name: string, order: number, height: number)
				local frame = box(parent, name, surface, 12)
				frame.LayoutOrder = order
				frame.Size = UDim2.new(1, 0, 0, height)
				stroke(frame, line, 1, Enum.ApplyStrokeMode.Border)
				return frame
			end
			local function statusLabel(parent: Instance, y: number)
				local status = label(parent, "Status", "", 13)
				status.Position = UDim2.fromOffset(12, y)
				status.Size = UDim2.new(1, -24, 0, 36)
				status.TextWrapped = true
				status.TextYAlignment = Enum.TextYAlignment.Top
				return status
			end
			list(form, 12)

			local showAnnouncements = true
			local settings = section(form, "AnnouncementSettings", 1, 62)
			local settingsTitle = label(settings, "Heading", "Announcements", 18)
			settingsTitle.Position = UDim2.fromOffset(12, 8)
			settingsTitle.Size = UDim2.new(1, -86, 0, 23)
			local settingsDetail = label(settings, "Detail", "Show boost and gift banners.", 13)
			settingsDetail.Position = UDim2.fromOffset(12, 31)
			settingsDetail.Size = UDim2.new(1, -86, 0, 22)
			settingsDetail.TextColor3 = muted
			settingsDetail.TextScaled = true
			local detailLimit = Instance.new("UITextSizeConstraint")
			detailLimit.MaxTextSize = 13
			detailLimit.Parent = settingsDetail
			local announce = button(settings, "ShowAnnouncements", "On", 15)
			announce.AnchorPoint = Vector2.new(1, 0.5)
			announce.Position = UDim2.new(1, -12, 0.5, 0)
			announce.Size = UDim2.fromOffset(58, 36)
			announce.BackgroundColor3 = purple
			announce.Activated:Connect(function()
				showAnnouncements = not showAnnouncements
				announce.Text = if showAnnouncements then "On" else "Off"
				announce.BackgroundColor3 = if showAnnouncements then purple else tile
			end)

			local active = section(form, "ActiveEffects", 2, 0)
			active.AutomaticSize = Enum.AutomaticSize.Y
			local activePadding = Instance.new("UIPadding")
			activePadding.PaddingTop = UDim.new(0, 10)
			activePadding.PaddingBottom = UDim.new(0, 10)
			activePadding.PaddingLeft = UDim.new(0, 12)
			activePadding.PaddingRight = UDim.new(0, 12)
			activePadding.Parent = active
			list(active, 6)
			local heading = label(active, "Heading", "Active boosts", 18)
			heading.LayoutOrder = 0
			heading.Size = UDim2.new(1, 0, 0, 24)
			local empty = label(active, "Empty", "No active boosts.", 14)
			empty.LayoutOrder = 1
			empty.Size = UDim2.new(1, 0, 0, 23)
			empty.TextColor3 = muted
			local activeStatus = label(active, "Status", "", 13)
			activeStatus.LayoutOrder = 5
			activeStatus.Size = UDim2.new(1, 0, 0, 0)
			activeStatus.AutomaticSize = Enum.AutomaticSize.Y
			activeStatus.TextWrapped = true
			activeStatus.Visible = false

			local sendingEffect = false
			local function request(action: TextButton, status: TextLabel, pending: string, remoteName: string, ...)
				if sendingEffect then
					return
				end
				sendingEffect = true
				local caption = action.Text
				action.Text = pending
				status.Text = ""
				status.Visible = false
				local remote = remotes:FindFirstChild(remoteName)
				local message = "Could not complete the action. Try again."
				local success = false
				if remote and remote:IsA("RemoteFunction") then
					local ok, changed, detail = pcall(remote.InvokeServer, remote, ...)
					if ok and typeof(detail) == "string" then
						message = detail
						success = changed == true
					end
				end
				action.Text = caption
				status.Text = message
				status.TextColor3 = if success then mint else overLimitColor
				status.Visible = true
				sendingEffect = false
			end

			local activeCards = {}
			for index, kind in effects.Kinds do
				local effectCard = box(active, kind, fieldColor, 8)
				effectCard.Visible = false
				effectCard.LayoutOrder = index + 1
				effectCard.Size = UDim2.new(1, 0, 0, 52)
				local name = label(effectCard, "EffectName", "", 16)
				name.Position = UDim2.fromOffset(10, 4)
				name.Size = UDim2.new(1, -102, 0, 22)
				name.TextTruncate = Enum.TextTruncate.AtEnd
				local timer = label(effectCard, "Timer", "", 13)
				timer.Position = UDim2.fromOffset(10, 25)
				timer.Size = UDim2.new(1, -102, 0, 20)
				local cancel = button(effectCard, "Cancel", "Cancel", 14)
				cancel.BackgroundColor3 = Color3.fromHex("#63313F")
				cancel.Position = UDim2.new(1, -80, 0, 8)
				cancel.Size = UDim2.fromOffset(72, 36)
				local entry = { card = effectCard, name = name, timer = timer }
				activeCards[kind] = entry
				cancel.Activated:Connect(function()
					if entry.token then
						request(cancel, activeStatus, "Cancelling…", "CancelGlobalEffect", kind, entry.token)
					end
				end)
			end

			local warning = Color3.fromHex("#FFD883")
			local urgent = Color3.fromHex("#FF7C7C")
			local function refreshActive()
				local now = workspace:GetServerTimeNow()
				local hasActive = false
				for kind, entry in activeCards do
					local value, endsAt, token = effects.GetActive(kind, now)
					entry.token = token
					entry.card.Visible = token ~= nil
					if token then
						hasActive = true
						if entry.value ~= value then
							entry.value = value
							entry.name.Text = `{effects.FormatMultiplier(value)}x {effects.Labels[kind]}`
							if entry.gradient then
								entry.gradient:Destroy()
							end
							local style = gradients:FindFirstChild(tostring(effects.GradientTier(value)))
							entry.gradient = style and style:Clone()
							if entry.gradient then
								entry.gradient.Parent = entry.name
							end
						end
						local remaining = math.ceil(endsAt - now)
						entry.timer.Text = string.format("%d:%02d left", math.floor(remaining / 60), remaining % 60)
						entry.timer.TextColor3 = if remaining <= 30 then urgent elseif remaining <= 60 then warning else muted
					end
				end
				empty.Visible = not hasActive
			end
			for _, kind in effects.Kinds do
				ReplicatedStorage:GetAttributeChangedSignal(effects.Attribute(kind)):Connect(refreshActive)
			end
			refreshActive()
			task.spawn(function()
				while form.Parent do
					task.wait(0.25)
					if effectsPage.Visible then
						refreshActive()
					end
				end
			end)

			local actions = box(form, "Actions")
			actions.LayoutOrder = 3
			local boostPanel = section(actions, "BoostSetup", 1, 344)
			local giftPanel = section(actions, "WormGifting", 2, 244)
			local boostTitle = label(boostPanel, "Heading", "Start a global boost", 19)
			boostTitle.Position = UDim2.fromOffset(12, 8)
			boostTitle.Size = UDim2.new(1, -24, 0, 27)
			local giftTitle = label(giftPanel, "Heading", "Gift Rainbow Worms", 19)
			giftTitle.Position = UDim2.fromOffset(12, 8)
			giftTitle.Size = UDim2.new(1, -24, 0, 27)
			giftTitle.TextColor3 = mint
			local audience = label(giftPanel, "Audience", "Every active player on every server", 13)
			audience.Position = UDim2.fromOffset(12, 39)
			audience.Size = UDim2.new(1, -24, 0, 20)
			audience.TextColor3 = muted
			audience.TextTruncate = Enum.TextTruncate.AtEnd

			local function numberInput(parent: Instance, name: string, initial: number, position: UDim2, size: UDim2)
				local field = Instance.new("TextBox")
				field.Name = name
				field.Position = position
				field.Size = size
				field.BackgroundColor3 = fieldColor
				field.TextColor3 = white
				field.Font = Enum.Font.FredokaOne
				field.TextSize = 17
				field.Text = tostring(initial)
				field.ClearTextOnFocus = false
				field.Parent = parent
				round(field, 8)
				stroke(field, line, 1, Enum.ApplyStrokeMode.Border)
				return field
			end
			local function fieldLabel(parent: Instance, name: string, text: string, x: number, y: number, width: number, inset: number)
				local caption = label(parent, name, text, 13)
				caption.Position = UDim2.new(x, inset, 0, y)
				caption.Size = UDim2.new(width, -18, 0, 18)
				caption.TextColor3 = muted
				return caption
			end
			local function placeChoices(row: Frame, y: number)
				row.Position = UDim2.fromOffset(12, y)
				row.Size = UDim2.new(1, -24, 0, 65)
			end
			local effectRow, getEffect = choiceRow("Effect", 1, "Effect", effects.Kinds, "Luck", "", nil, boostPanel)
			placeChoices(effectRow, 38)
			fieldLabel(boostPanel, "MultiplierLabel", "Multiplier", 0, 108, 0.5, 12)
			fieldLabel(boostPanel, "MinutesLabel", "Duration (min)", 0.5, 108, 0.5, 4)
			local multiplier = numberInput(boostPanel, "Multiplier", effects.Tiers[1], UDim2.fromOffset(12, 129), UDim2.new(0.5, -16, 0, 38))
			local minutes = numberInput(boostPanel, "Minutes", effects.DefaultMinutes, UDim2.new(0.5, 4, 0, 129), UDim2.new(0.5, -16, 0, 38))
			local presetRow, _, highlightPreset = choiceRow("Presets", 2, "Multiplier presets", effects.Tiers, effects.Tiers[1], "x", function(value)
				multiplier.Text = effects.FormatMultiplier(value)
			end, boostPanel)
			placeChoices(presetRow, 174)
			multiplier:GetPropertyChangedSignal("Text"):Connect(function()
				highlightPreset(tonumber(multiplier.Text), true)
			end)

			local start = button(boostPanel, "Start", "Start boost", 15)
			start.Position = UDim2.fromOffset(12, 248)
			start.Size = UDim2.new(1, -24, 0, 42)
			start.BackgroundColor3 = purple
			local boostStatus = statusLabel(boostPanel, 298)
			start.Activated:Connect(function()
				request(start, boostStatus, "Starting…", "ActivateGlobalEffect", getEffect(),
					tonumber(multiplier.Text), tonumber(minutes.Text), showAnnouncements)
			end)

			fieldLabel(giftPanel, "QuantityLabel", "Worms per player", 0, 65, 1, 12)
			local quantity = numberInput(giftPanel, "Quantity", 1, UDim2.fromOffset(12, 86), UDim2.new(1, -24, 0, 39))
			local range = label(giftPanel, "QuantityRange", `1–{worms.MaxGiftQuantity}, whole numbers`, 13)
			range.Position = UDim2.fromOffset(12, 129)
			range.Size = UDim2.new(1, -24, 0, 20)
			range.TextColor3 = muted
			local gift = button(giftPanel, "GiftRainbowWorm", "", 15)
			gift.Position = UDim2.fromOffset(12, 156)
			gift.Size = UDim2.new(1, -24, 0, 42)
			local giftStatus = statusLabel(giftPanel, 205)

			local function refreshGift()
				local amount = worms.ValidateGiftQuantity(tonumber(quantity.Text))
				gift.Text = if amount then `Gift {amount} {if amount == 1 then "worm" else "worms"} per player` else "Gift worms"
				gift.Interactable = amount ~= nil
				gift.BackgroundColor3 = if amount then giftColor else tile
				range.TextColor3 = if amount then muted else overLimitColor
			end
			quantity:GetPropertyChangedSignal("Text"):Connect(refreshGift)
			refreshGift()
			gift.Activated:Connect(function()
				local amount = worms.ValidateGiftQuantity(tonumber(quantity.Text))
				if amount and not sendingEffect then
					quantity.TextEditable = false
					request(gift, giftStatus, "Gifting…", "GiftRainbowWorm", showAnnouncements, amount)
					quantity.TextEditable = true
					refreshGift()
				end
			end)

			local function fitActions()
				local wide = form.AbsoluteSize.X >= 540
				boostPanel.Size = UDim2.new(if wide then 0.57 else 1, if wide then -6 else 0, 0, 344)
				giftPanel.Size = UDim2.new(if wide then 0.43 else 1, if wide then -6 else 0, 0, 244)
				giftPanel.Position = if wide then UDim2.new(0.57, 6, 0, 0) else UDim2.fromOffset(0, 356)
				actions.Size = UDim2.new(1, 0, 0, if wide then 354 else 610)
			end
			form:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitActions)
			fitActions()
		end

		do
			local Countdown = require(Scripts:WaitForChild("Countdown"))
			local richText = require(Scripts:WaitForChild("AnnouncementRichText"))
			local announcementConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Announcements"))
			local surface = Color3.fromHex("#292532")
			local field = Color3.fromHex("#18151F")
			local edge = Color3.fromHex("#463953")
			local muted = Color3.fromHex("#C6B9D5")
			local success = Color3.fromHex("#92E8BB")
			local warning = Color3.fromHex("#FF9FAF")

			local form = box(countdownPage, "CountdownForm", surface, 12)
			form.Position = UDim2.fromOffset(9, 8)
			form.Size = UDim2.new(1, -18, 0, 0)
			form.AutomaticSize = Enum.AutomaticSize.Y
			stroke(form, edge, 1, Enum.ApplyStrokeMode.Border)

			local padding = Instance.new("UIPadding")
			padding.PaddingTop = UDim.new(0, 12)
			padding.PaddingBottom = padding.PaddingTop
			padding.PaddingLeft = padding.PaddingTop
			padding.PaddingRight = padding.PaddingTop
			padding.Parent = form
			local layout = Instance.new("UIListLayout")
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Padding = UDim.new(0, 8)
			layout.Parent = form

			local function row(name: string, order: number, height: number)
				local frame = box(form, name)
				frame.LayoutOrder = order
				frame.Size = UDim2.new(1, 0, 0, height)
				return frame
			end

			local titleRow = row("Header", 1, 32)
			local title = label(titleRow, "Title", "Countdown", 20)
			title.Size = UDim2.new(1, -110, 1, 0)
			local current = label(titleRow, "Current", "", 14)
			current.AnchorPoint = Vector2.new(1, 0)
			current.Position = UDim2.fromScale(1, 0)
			current.Size = UDim2.fromOffset(106, 32)
			current.TextXAlignment = Enum.TextXAlignment.Right

			local inputRow = row("Message", 2, 84)
			local messageLabel = label(inputRow, "Label", "Pinned message", 14)
			messageLabel.Size = UDim2.new(1, 0, 0, 22)
			messageLabel.TextColor3 = muted

			local function fieldInput(parent: GuiObject, name: string, placeholder: string, default: string)
				local input = Instance.new("TextBox")
				input.Name = name
				input.AutoLocalize = false
				input.BackgroundColor3 = field
				input.BorderSizePixel = 0
				input.ClearTextOnFocus = false
				input.Font = Enum.Font.FredokaOne
				input.PlaceholderColor3 = muted
				input.PlaceholderText = placeholder
				input.Text = default
				input.TextColor3 = white
				input.TextSize = 16
				round(input, 8)
				stroke(input, edge, 1, Enum.ApplyStrokeMode.Border)
				input.Parent = parent
				return input
			end

			local message = fieldInput(inputRow, "MessageInput", "Write the message to show with the timer…", "")
			message.Position = UDim2.fromOffset(0, 24)
			message.Size = UDim2.new(1, 0, 0, 60)
			message.TextWrapped = true
			message.TextXAlignment = Enum.TextXAlignment.Left
			local inset = Instance.new("UIPadding")
			inset.PaddingLeft = UDim.new(0, 10)
			inset.PaddingRight = inset.PaddingLeft
			inset.Parent = message

			local durationRow = row("Duration", 3, 66)
			local function timeField(name: string, heading: string, x: number, default: string)
				local caption = label(durationRow, name .. "Label", heading, 14)
				caption.Position = UDim2.new(x, if x > 0 then 4 else 0, 0, 0)
				caption.Size = UDim2.new(0.5, -4, 0, 22)
				caption.TextColor3 = muted
				local input = fieldInput(durationRow, name, "0", default)
				input.Position = UDim2.new(x, if x > 0 then 4 else 0, 0, 24)
				input.Size = UDim2.new(0.5, -4, 0, 42)
				return input
			end
			local minutes = timeField("Minutes", "Minutes", 0, "1")
			local seconds = timeField("Seconds", "Seconds", 0.5, "0")

			local presets = row("Presets", 4, 40)
			for index, duration in { 30, 60, 300, 600 } do
				local name = if duration < 60 then duration .. "s" else math.floor(duration / 60) .. "m"
				local chip = button(presets, "Preset" .. duration, name, 14)
				chip.Position = UDim2.new((index - 1) / 4, 2, 0, 0)
				chip.Size = UDim2.new(0.25, -4, 1, 0)
				chip.Activated:Connect(function()
					minutes.Text = tostring(math.floor(duration / 60))
					seconds.Text = tostring(duration % 60)
				end)
			end

			local function colorChoices(name: string, title: string, order: number)
				local group = row(name, order, 0)
				local heading = label(group, "Label", title, 14)
				heading.Size = UDim2.new(1, 0, 0, 20)
				heading.TextColor3 = muted
				local options = box(group, "Options")
				options.Position = UDim2.fromOffset(0, 24)
				options.Size = UDim2.new(1, 0, 1, -24)

				local grid = Instance.new("UIGridLayout")
				grid.SortOrder = Enum.SortOrder.LayoutOrder
				grid.CellPadding = UDim2.fromOffset(4, 4)
				grid.Parent = options

				local function fitChoices()
					local columns = if group.AbsoluteSize.X >= 540 then 8 else 4
					grid.FillDirectionMaxCells = columns
					grid.CellSize = UDim2.new(1 / columns, -4, 0, 36)
					local lines = math.ceil(#richText.Palette / columns)
					group.Size = UDim2.new(1, 0, 0, 24 + lines * 40 - 4)
				end
				group:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitChoices)
				fitChoices()

				local selected = "Default"
				local buttons = {}
				local function select(value: string)
					selected = value
					for color, control in buttons do
						control.BackgroundColor3 = if color == selected then purple else tile
					end
				end
				for index, color in richText.Palette do
					local choice = button(options, color, color, 13)
					choice.LayoutOrder = index
					local hex = richText.PaletteColors[color]
					if hex then
						choice.TextColor3 = Color3.fromHex(hex)
					elseif color == "Rainbow" then
						choice.RichText = true
						choice.Text = richText.Render(color, string.rep(richText.ColorSymbol(color), #color))
					end
					buttons[color] = choice
					choice.Activated:Connect(function()
						select(color)
					end)
				end
				select(selected)
				return function()
					return selected
				end
			end
			local getMessageColor = colorChoices("MessageColor", "Message colour", 5)
			local getTimerColor = colorChoices("TimerColor", "Timer colour", 6)

			local actions = row("Actions", 7, 44)
			local start = button(actions, "Start", "Start countdown", 15)
			start.Size = UDim2.new(0.67, -4, 1, 0)
			local stop = button(actions, "Stop", "Stop", 15)
			stop.Position = UDim2.new(0.67, 4, 0, 0)
			stop.Size = UDim2.new(0.33, -4, 1, 0)
			local status = label(form, "Status", "", 14)
			status.LayoutOrder = 8
			status.Size = UDim2.new(1, 0, 0, 20)
			status.AutomaticSize = Enum.AutomaticSize.Y
			status.TextWrapped = true

			local remote: RemoteFunction? = nil
			local active: Countdown.Snapshot? = nil
			local pending = false
			local function durationSeconds(): number?
				if not minutes.Text:match("^%d*$") or not seconds.Text:match("^%d*$") then
					return nil
				end
				local min, sec = tonumber(minutes.Text) or 0, tonumber(seconds.Text) or 0
				local total = min * 60 + sec
				return if sec < 60 and total > 0 and total <= Countdown.MaxSeconds then total else nil
			end

			local function paint()
				local remaining = if active then Countdown.SecondsLeft(active.endsAt) else 0
				local running = remaining > 0
				current.Text = if running then Countdown.Format(remaining) .. " left" else "No active timer"
				current.TextColor3 = if running then success else muted
				start.Text = if pending then "Updating…" elseif running then "Replace countdown" else "Start countdown"
				start.Interactable = remote ~= nil and not pending
				start.BackgroundColor3 = if start.Interactable then purple else tile
				stop.Interactable = remote ~= nil and running and not pending
				stop.BackgroundColor3 = if stop.Interactable then Color3.fromHex("#743047") else tile
				stop.TextColor3 = if stop.Interactable then white else muted
			end

			local function invoke(action: string)
				if not remote or pending then
					return
				end
				local duration = durationSeconds()
				if action == "Start" then
					local length = utf8.len(message.Text)
					if not length or length > announcementConfig.MaxCharacters or #message.Text > announcementConfig.MaxBytes
						or not message.Text:find("%S") then
						status.TextColor3 = warning
						status.Text = "Enter a message of up to " .. announcementConfig.MaxCharacters .. " characters."
						return
					end
					if not duration then
						status.TextColor3 = warning
						status.Text = "Use 0–59 seconds and a total duration of 1 second to 60 minutes."
						return
					end
				end
				pending = true
				status.Text = ""
				paint()
				local ok, saved, result = pcall(remote.InvokeServer, remote, action, message.Text, duration, getMessageColor(), getTimerColor())
				pending = false
				status.TextColor3 = if ok and saved then success else warning
				status.Text = if ok and typeof(result) == "string" then result else "Could not update the countdown. Try again."
				paint()
			end

			start.Activated:Connect(function()
				invoke("Start")
			end)
			stop.Activated:Connect(function()
				invoke("Stop")
			end)
			paint()
			task.spawn(function()
				local found = remotes:WaitForChild(Countdown.RemoteName, 15)
				if not found or not found:IsA("RemoteFunction") then
					status.TextColor3 = warning
					status.Text = "Countdowns are unavailable."
					return
				end
				remote = found
				local function refresh()
					active = Countdown.Read(found)
					paint()
				end
				found:GetAttributeChangedSignal(Countdown.StateAttribute):Connect(refresh)
				refresh()
				while form.Parent do
					task.wait(0.25)
					if active and countdownPage.Visible then
						paint()
					end
				end
			end)
		end

		local tabPages = { Fishing = fishing, Plot = plot, Announcement = announcement, Effects = effectsPage, Countdown = countdownPage, Movement = movementPage }
		local function showTab(selected: string)
			for _, name in tabs do
				navButtons[name].BackgroundColor3 = if name == selected then purple else tile
				tabPages[name].Visible = name == selected
			end
		end
		for _, name in tabs do
			navButtons[name].Activated:Connect(function()
				showTab(name)
			end)
		end
		showTab("Fishing")

		local designSize = Vector2.new(1060, 720)
		local function fitPanel()
			local available = viewport.AbsoluteSize
			if available.X < 1 or available.Y < 1 then
				return
			end
			local compact = available.X < 820 or available.Y < 572
			local margin = math.min(if compact then 8 else 24, math.min(available.X, available.Y) * 0.1)
			local scale = math.min(1, (available.X - 2 * margin) / designSize.X, (available.Y - 2 * margin) / designSize.Y)
			local size = if compact and (announcement.Visible or countdownPage.Visible or movementPage.Visible)
				then Vector2.new(math.min(designSize.X, available.X - 2 * margin), math.min(designSize.Y, available.Y - 2 * margin))
				else designSize * scale
			local width = size.X
			picker.Size = UDim2.fromOffset(width, size.Y)

			local headerHeight = if compact then 46 else 56
			header.Position = UDim2.fromOffset(2, 2)
			header.Size = UDim2.new(1, -4, 0, headerHeight)
			title.TextSize = if compact then 24 else 32

			local top = headerHeight + (if compact then 8 else 10)
			local contentX = if compact then 8 else 156
			local columnsInNav = if width < 560 then 3 else #tabs
			local navHeight = 47 * math.ceil(#tabs / columnsInNav)
			local contentY = if compact then top + navHeight + 6 else top
			nav.Position = UDim2.fromOffset(8, top)
			nav.Size = if compact then UDim2.new(1, -16, 0, navHeight) else UDim2.fromOffset(140, #tabs * 51 + 7)
			for index, name in tabs do
				local item = navButtons[name]
				item.TextSize = if compact then 14 else 16
				item.Position = if compact
					then UDim2.new(((index - 1) % columnsInNav) / columnsInNav, 4, 0, 2 + 47 * math.floor((index - 1) / columnsInNav))
					else UDim2.fromOffset(5, 5 + (index - 1) * 51)
				item.Size = if compact then UDim2.new(1 / columnsInNav, -8, 0, 43) else UDim2.new(1, -10, 0, 46)
			end
			pages.Position = UDim2.fromOffset(contentX, contentY)
			pages.Size = UDim2.new(1, -contentX - 8, 1, -contentY - 8)

			local catchWidth = width - contentX - 8 - 6 - 5 - 15
			local columns = math.clamp(math.floor((catchWidth + 7) / 91), 1, 8)
			local cellWidth = math.max(1, math.floor((catchWidth - 7 * (columns - 1)) / columns))
			local cellHeight = math.clamp(math.floor(cellWidth * 0.86), 72, if compact then 92 else 112)
			for _, grid in catchGrids do
				grid.FillDirectionMaxCells = columns
				grid.CellSize = UDim2.fromOffset(cellWidth, cellHeight)
			end

			local plotWidth = math.max(1, width - contentX - 8 - 6 - 5 - 18)
			local plotBottom = fitPlot(plotWidth, 9)
			local zoneBottom = fitZone(plotWidth, plotBottom + 16)
			plot.CanvasSize = UDim2.fromOffset(0, zoneBottom + 10)
		end
		viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPanel)
		announcement:GetPropertyChangedSignal("Visible"):Connect(fitPanel)
		countdownPage:GetPropertyChangedSignal("Visible"):Connect(fitPanel)
		movementPage:GetPropertyChangedSignal("Visible"):Connect(fitPanel)
		fitPanel()

		local applyingAdmin = false
		local function setOpen(open: boolean)
			if applyingAdmin then
				return
			end
			open = open and not MainGuiLayout.IsTraining()
			applyingAdmin = true
			if open then
				adminIcon:select()
			else
				adminIcon:deselect()
			end
			applyingAdmin = false
			picker:SetAttribute("Open", open)
			picker.Visible = open
		end

		adminIcon = Icon.new()
		adminIcon:setName("Admin")
		adminIcon:setImage("rbxasset://textures/ui/Settings/MenuBarIcons/PlayersTabIcon.png")
		adminIcon:setImageScale(0.62)
		adminIcon:setCaption("Admin")
		adminIcon:setLeft()
		adminIcon:setOrder(10)
		adminIcon:bindEvent("selected", function()
			setOpen(true)
		end)
		adminIcon:bindEvent("deselected", function()
			setOpen(false)
		end)
		close.Activated:Connect(function()
			setOpen(false)
		end)

		MainGuiLayout.TrainingChanged:Connect(function(active)
			if active and picker.Visible then
				setOpen(false)
			end
		end)
		picker:SetAttribute("Open", false)
		local visibility = Data.client.showAdminButton
		local function refreshAdminVisibility()
			showAdminButton = visibility() ~= false
			if not showAdminButton then
				setOpen(false)
				adminIcon:setEnabled(false)
			end
		end
		visibility.Changed(refreshAdminVisibility)
		refreshAdminVisibility()
	end

	-- Cinematic timing
	local DIP_DARKNESS = 0.1 -- fade frame transparency at the darkest point of a dip
	local DIP_IN_TIME = 0.15
	local DIP_OUT_TIME = 0.3
	local LANDING_HOLD_TIME = 1.0 -- camera lingers on the bobber after it lands, before a bite

	-- Catch cutscene
	local POV_TIME = 2.7 -- creature's-eye swim up to the bobber
	local POV_DISTANCE = 20 -- it sets off this far from the bobber
	local BITE_LEAD = 0.18 -- the bobber is tugged under this long before the cut back
	local BUBBLE_INTERVAL = 0.3 -- breath bubbles stream past the creature's eyes
	local CATCH_SHOT_TIME = 6.5 -- bank shot of the catch before the camera is handed back (a tap ends it early)
	local CATCH_SKIP_DELAY = 0.5 -- seconds after the reveal before a tap can end it
	local REVEAL_LAND_FALLBACK = 1.2 -- seconds into the bank shot to land anyway if no breach

	local BAR_IN = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local BAR_OUT = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	------------------------------------------------------------------------
	-- Letterbox bars: rest just off-screen, slide in to frame the cast.
	------------------------------------------------------------------------
	local barsShown = false

	local function setBars(shown: boolean)
		if shown == barsShown then
			return
		end
		barsShown = shown
		local topSize, bottomSize = topBar.Size.Y, bottomBar.Size.Y
		local topGoal = if shown then UDim2.new(0, 0, topSize.Scale, topSize.Offset) else UDim2.new(0, 0, 0, 0)
		local bottomGoal = if shown then UDim2.new(0, 0, 1 - bottomSize.Scale, -bottomSize.Offset) else UDim2.new(0, 0, 1, 0)
		local info = if shown then BAR_IN else BAR_OUT

		topBar.Visible = true
		bottomBar.Visible = true
		TweenService:Create(topBar, info, { Position = topGoal }):Play()
		local tween = TweenService:Create(bottomBar, info, { Position = bottomGoal })
		tween.Completed:Connect(function(playbackState)
			if playbackState == Enum.PlaybackState.Completed and not barsShown then
				topBar.Visible = false
				bottomBar.Visible = false
			end
		end)
		tween:Play()
	end

	------------------------------------------------------------------------
	-- Fade overlay, used to dip to black around camera cuts.
	------------------------------------------------------------------------
	local function fadeTo(transparency: number, duration: number)
		fadeFrame.Visible = true
		local tween = TweenService:Create(fadeFrame, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = transparency,
		})
		tween.Completed:Connect(function(playbackState)
			if playbackState == Enum.PlaybackState.Completed and fadeFrame.BackgroundTransparency >= 1 then
				fadeFrame.Visible = false
			end
		end)
		tween:Play()
	end

	------------------------------------------------------------------------
	-- Stage banner: a dark, edge-faded bar with the stage the cast is traveling
	-- through. Text and colour come from that stage's transition sign.
	------------------------------------------------------------------------
	local STAGE_FADE = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local STAGE_BG = 0.3 -- bar transparency when fully shown

	-- Stages without a transition sign (the first one starts at the dock)
	local STAGE_FALLBACK_ICON = "\u{1F3A3}"
	local STAGE_FALLBACK_COLOR = Color3.fromRGB(126, 236, 72)

	local stageFade = Instance.new("NumberValue")
	stageFade.Name = "Fade"
	stageFade.Value = 1
	stageFade.Parent = stageCard

	local stageFadeTween: Tween? = nil
	local stageToken = 0
	local stageShown = false
	local stageKey: string? = nil

	local function applyStageFade(alpha: number)
		stageCard.BackgroundTransparency = STAGE_BG + (1 - STAGE_BG) * alpha
		stageTitle.TextTransparency = alpha
		stageOutline.Transparency = alpha
	end
	applyStageFade(1)

	stageFade.Changed:Connect(applyStageFade)

	local function tweenStageFade(alpha: number, onDone: (() -> ())?)
		if stageFadeTween then
			stageFadeTween:Cancel()
		end
		local tween = TweenService:Create(stageFade, STAGE_FADE, { Value = alpha })
		stageFadeTween = tween
		if onDone then
			tween.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed then
					onDone()
				end
			end)
		end
		tween:Play()
	end

	local function writeStage(info)
		stageTitle.Text = info.label or `{STAGE_FALLBACK_ICON} {info.title} {STAGE_FALLBACK_ICON}`
		stageTitle.TextColor3 = info.color or STAGE_FALLBACK_COLOR
	end

	local function hideStage()
		if not stageShown then
			return
		end
		stageShown = false
		stageKey = nil
		stageToken += 1
		local token = stageToken
		tweenStageFade(1, function()
			if token == stageToken then
				stageCard.Visible = false
			end
		end)
	end

	local function showStage(info)
		if stageShown and info.name == stageKey then
			return
		end
		local first = not stageShown
		stageShown = true
		stageKey = info.name
		stageToken += 1
		local token = stageToken
		if first then
			writeStage(info)
			applyStageFade(1)
			stageCard.Visible = true
			tweenStageFade(0)
		else
			tweenStageFade(1, function()
				if token ~= stageToken then
					return
				end
				writeStage(info)
				tweenStageFade(0)
			end)
		end
	end

	------------------------------------------------------------------------
	-- Luck starts at 1x and climbs with the bobber's horizontal distance from the dock.
	-- Shown above the stage banner while the bobber is in flight.
	------------------------------------------------------------------------
	local LUCK_MIN = 1
	local LUCK_PER_STUD = 49 / 2700 -- the multiplier reaches 50x at 2,700 studs
	local LUCK_WHITE = Color3.new(1, 1, 1)
	local LUCK_PULSE_UP = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local LUCK_PULSE_DOWN = TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	-- 1x stays white. Each later whole step takes the next hue, so 2x, 3x, 4x, 5x
	-- are each a new colour.
	local function luckColor(step: number): Color3
		if step <= 1 then
			return LUCK_WHITE
		end
		local hue = (0.33 + (step - 2) * (1 / 6)) % 1
		return Color3.fromHSV(hue, 0.82, 1)
	end

	-- The pill behind the number takes a paler version of the same colour.
	local LUCK_PILL_BASE = luckCard.BackgroundColor3 -- 1x: soft sky blue
	local function luckPillColor(step: number): Color3
		if step <= 1 then
			return LUCK_PILL_BASE
		end
		return luckColor(step):Lerp(LUCK_WHITE, 0.3)
	end

	-- Sounds: a short tick while the number counts up, and a quiet click on each whole-step pulse.
	-- Both rise in pitch as luck climbs. 2D, so only the caster hears them.
	local SoundService = game:GetService("SoundService")
	local FISHING_SOUNDS = SoundService
	local LUCK_TICK_INTERVAL = 0.07 -- seconds between ticks while counting
	local LUCK_PITCH_MIN = 0.9
	local LUCK_PITCH_MAX = 1.5
	local LUCK_AT_MAX_PITCH = 50

	local luckTickSound: Sound? = nil
	local lastLuckTick = 0

	local function luckPitch(luck: number): number
		local t = math.clamp((luck - LUCK_MIN) / (LUCK_AT_MAX_PITCH - LUCK_MIN), 0, 1)
		return LUCK_PITCH_MIN + (LUCK_PITCH_MAX - LUCK_PITCH_MIN) * t
	end

	local function playLuckTick(luck: number)
		local now = os.clock()
		if now - lastLuckTick < LUCK_TICK_INTERVAL then
			return
		end
		lastLuckTick = now
		if not luckTickSound then
			local template = FISHING_SOUNDS:FindFirstChild("LuckTick")
			if not template then
				return
			end
			local cloned = template:Clone()
			cloned.Parent = SoundService
			luckTickSound = cloned
		end
		local sound = luckTickSound :: Sound
		sound.PlaybackSpeed = luckPitch(luck)
		sound.TimePosition = 0
		sound:Play()
	end

	local function playLuckPulse(luck: number)
		local template = FISHING_SOUNDS:FindFirstChild("LuckPulse")
		if not template then
			return
		end
		-- A fresh copy each time so quick steps can click over each other.
		local sound = template:Clone()
		sound.Volume = 0.2
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = NumberRange.new(0, 0.06)
		sound.PlaybackSpeed = luckPitch(luck) * 1.2
		sound.Parent = SoundService
		sound.Ended:Once(function()
			sound:Destroy()
		end)
		sound:Play()
		lastLuckTick = os.clock() -- the click covers this tick
	end

	local luckFade = Instance.new("NumberValue")
	luckFade.Name = "Fade"
	luckFade.Value = 1
	luckFade.Parent = luckCard

	local luckOrigin: Vector3? = nil -- where the current cast started
	local luckShown = false
	local luckStep = 1 -- last whole multiplier, for the pop
	local castLuck = LUCK_MIN -- current cast's multiplier (final once the bobber lands)
	local luckFadeTween: Tween? = nil
	local luckPulseTween: Tween? = nil
	local luckColorTween: Tween? = nil
	local luckPillTween: Tween? = nil
	local luckPulseToken = 0
	local luckPulsing = false

	local LUCK_BG = 0.78 -- light pill transparency when fully shown (soft, sky shows through)

	local function applyLuckFade(alpha: number)
		luckCard.BackgroundTransparency = LUCK_BG + (1 - LUCK_BG) * alpha
		for _, label in { luckValue, luckCaption } do
			label.TextTransparency = alpha
			local outline = label:FindFirstChildOfClass("UIStroke")
			if outline then
				outline.Transparency = alpha
			end
		end
	end
	applyLuckFade(1)
	luckFade.Changed:Connect(applyLuckFade)

	local function tweenLuckFade(alpha: number)
		if luckFadeTween then
			luckFadeTween:Cancel()
		end
		local tween = TweenService:Create(luckFade, STAGE_FADE, { Value = alpha })
		luckFadeTween = tween
		if alpha >= 1 then
			tween.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed and not luckShown then
					luckCard.Visible = false
				end
			end)
		end
		tween:Play()
	end

	local function luckAt(position: Vector3): number
		if not luckOrigin then
			return LUCK_MIN
		end
		local flat = Vector3.new(position.X - luckOrigin.X, 0, position.Z - luckOrigin.Z).Magnitude
		return LUCK_MIN + flat * LUCK_PER_STUD
	end

	local function pulseLuck(color: Color3)
		luckPulseToken += 1
		local token = luckPulseToken
		luckPulsing = true
		if luckPulseTween then
			luckPulseTween:Cancel()
		end
		if luckColorTween then
			luckColorTween:Cancel()
		end
		luckPop.Scale = 1
		luckValue.TextColor3 = color:Lerp(LUCK_WHITE, 0.28)
		local colorTween = TweenService:Create(luckValue, LUCK_PULSE_DOWN, { TextColor3 = color })
		luckColorTween = colorTween
		colorTween:Play()
		local up = TweenService:Create(luckPop, LUCK_PULSE_UP, { Scale = 1.12 })
		luckPulseTween = up
		up.Completed:Once(function(state)
			if token ~= luckPulseToken or state ~= Enum.PlaybackState.Completed then
				return
			end
			local down = TweenService:Create(luckPop, LUCK_PULSE_DOWN, { Scale = 1 })
			luckPulseTween = down
			down.Completed:Once(function(downState)
				if token == luckPulseToken and downState == Enum.PlaybackState.Completed then
					luckPulsing = false
				end
			end)
			down:Play()
		end)
		up:Play()
	end

	local function setLuckPill(step: number, animate: boolean)
		if luckPillTween then
			luckPillTween:Cancel()
			luckPillTween = nil
		end
		local goal = luckPillColor(step)
		if animate then
			local tween = TweenService:Create(luckCard, LUCK_PULSE_DOWN, { BackgroundColor3 = goal })
			luckPillTween = tween
			tween:Play()
		else
			luckCard.BackgroundColor3 = goal
		end
	end

	local function writeLuck(luck: number)
		local rising = luck > castLuck + 1e-3
		castLuck = luck
		luckValue.Text = string.format("%.2fX", luck)
		local step = math.max(LUCK_MIN, math.floor(luck))
		local color = luckColor(step)
		if step > luckStep then
			pulseLuck(color)
			setLuckPill(step, true)
			playLuckPulse(luck)
		elseif not luckPulsing then
			luckValue.TextColor3 = color
		end
		if rising and luckShown then
			playLuckTick(luck)
		end
		luckStep = step
	end

	-- Called at the click: the multiplier is measured from here.
	local function beginLuck(origin: Vector3)
		luckOrigin = origin
		luckStep = LUCK_MIN
		luckPulseToken += 1
		luckPulsing = false
		if luckPulseTween then
			luckPulseTween:Cancel()
			luckPulseTween = nil
		end
		if luckColorTween then
			luckColorTween:Cancel()
			luckColorTween = nil
		end
		luckPop.Scale = 1
		castLuck = LUCK_MIN
		setLuckPill(LUCK_MIN, false)
		writeLuck(LUCK_MIN)
	end

	local function showLuck(position: Vector3)
		writeLuck(math.max(castLuck, luckAt(position))) -- never drops as the line settles
		if not luckShown then
			luckShown = true
			luckCard.Visible = true
			tweenLuckFade(0)
		end
	end

	local function hideLuck()
		if not luckShown then
			return
		end
		luckShown = false
		tweenLuckFade(1)
	end

	------------------------------------------------------------------------
	-- Local player's cast
	------------------------------------------------------------------------
	local caster = nil -- FishingCast for the current character
	local cinematic = nil -- FishingCamera while a cast is playing
	local casting = false -- true from the click until the camera is handed back
	local stageFollow = false -- stage banner: from the rod's release until the swimming POV
	local castId = 0 -- bumps on every cast request and respawn so stale timers do nothing
	local pendingCastId: number? = nil
	local savedMovement = nil
	local underwater = nil -- FishingUnderwater during the creature's-eye shot

	local function clearUnderwater()
		if underwater then
			underwater:Destroy()
			underwater = nil
		end
	end

	local function getCharacterParts()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and root and humanoid.Health > 0 then
			return character, humanoid, root
		end
		return nil
	end

	local function lockMovement(humanoid: Humanoid, locked: boolean)
		if locked and not savedMovement then
			savedMovement = {
				WalkSpeed = humanoid.WalkSpeed,
				JumpPower = humanoid.JumpPower,
				JumpHeight = humanoid.JumpHeight,
				AutoRotate = humanoid.AutoRotate,
			}
			humanoid.WalkSpeed = 0
			humanoid.JumpPower = 0
			humanoid.JumpHeight = 0
			humanoid.AutoRotate = false
		elseif not locked and savedMovement then
			for property, value in savedMovement do
				humanoid[property] = value
			end
			savedMovement = nil
		end
	end

	------------------------------------------------------------------------
	-- Streaming: a cast flies through stages well past the area around the player. A request
	-- only guarantees the minimum radius, so this walks the route from the player outward with
	-- overlapping requests. The server keeps a replication focus on that route (see
	-- FishingServer) so the stages stay loaded instead of being dropped again.
	------------------------------------------------------------------------
	local STREAM_TIMEOUT = 10 -- seconds to wait for a stretch before moving on
	-- Clients cannot read Workspace.StreamingMinRadius. This matches the place setting.
	local STREAM_MIN_RADIUS = 256

	local function requestStream(position: Vector3)
		pcall(function()
			player:RequestStreamAroundAsync(position, STREAM_TIMEOUT)
		end)
	end

	-- Loads the route from the player toward the landing spot. Requests overlap the minimum
	-- radius, which is the only area a request actually waits for. Doesn't yield.
	local function preloadRoute(id: number, from: Vector3, to: Vector3)
		if not workspace.StreamingEnabled then
			return
		end
		task.spawn(function()
			local offset = to - from
			local distance = offset.Magnitude
			if distance < 1 then
				requestStream(to)
				return
			end
			local spacing = math.max(32, STREAM_MIN_RADIUS * 1.25)
			local steps = math.ceil(distance / spacing)
			for i = 1, steps do
				if id ~= castId then
					return
				end
				requestStream(from + offset * (i / steps))
			end
		end)
	end

	local function reelIn()
		if caster and caster.state ~= "idle" and caster.state ~= "reeling" then
			caster:reel()
			castRemote:FireServer("Reel")
		end
	end

	-- Hands the camera back (behind the player, facing the water) and unlocks movement.
	-- Filled in by setupReveal (kept out of Start so this file stays under Luau's local limit).
	local hideReveal: (instant: boolean?) -> ()
	local beginReveal: (creatureName: string, landAt: number, isNew: boolean) -> ()
	local updateReveal: () -> ()
	local landReveal: (showThumbnail: boolean?) -> ()
	local punchCamera: (shake: number, fovKick: number, duration: number) -> ()
	local revealSkip = false -- set by a tap once the catch is revealed
	local function endCinematic(id: number, immediate: boolean?)
		if id ~= castId then
			return
		end
		-- The catch reveal is over: it goes at once rather than lingering through the dip.
		hideReveal(true)
		local function finish()
			clearUnderwater()
			if cinematic then
				local frame = cinematic.frame
				cinematic:Stop(CFrame.lookAt(
					frame:PointToWorldSpace(Vector3.new(0, 4, 12)),
					frame:PointToWorldSpace(Vector3.new(0, 0, -16))
				))
				cinematic = nil
			end
			-- The catch is put away (rod and all) while the screen is dipped.
			local caught = caster and caster.state == "catching"
			local returnRemote = castRemote.Parent:FindFirstChild("ReturnToPlot")
			if caught then
				reelIn()
				-- Back to their plot after a catch (server moves them, still under the dip).
				if returnRemote then
					returnRemote:FireServer("Teleport", id)
				end
			end
			setBars(false)
			stageFollow = false
			hideStage()
			hideReveal()
			local _, humanoid = getCharacterParts()
			if humanoid and caught then
				-- Stay put until the rod is put away, then hold up the new catch.
				local reeling = caster
				task.spawn(function()
					local started = os.clock()
					while reeling.state ~= "idle" and os.clock() - started < 3 do
						task.wait()
					end
					if id ~= castId then
						return
					end
					lockMovement(humanoid, false)
					if returnRemote and reeling.lastCatch then
						returnRemote:FireServer("Equip", reeling.lastCatch)
					end
					reeling.lastCatch = nil
				end)
			elseif humanoid then
				lockMovement(humanoid, false)
			end
			casting = false
			-- Other players show again (Controllers/CastHiding; "Done" clears the server's flag).
			player:SetAttribute("CastingHere", nil)
			player:SetAttribute("FishingNoticePhase", nil)
			castRemote:FireServer("Done")
			BackpackGate.Show("fishing")
		end

		if immediate then
			finish()
			fadeTo(1, DIP_OUT_TIME)
		else
			fadeTo(DIP_DARKNESS, DIP_IN_TIME)
			task.delay(DIP_IN_TIME, function()
				if id == castId then
					finish()
					fadeTo(1, DIP_OUT_TIME)
				end
			end)
		end
	end

	-- Catch reveal lives in its own function so Start stays under Luau's 200-local limit.
	local function setupReveal()
	-- Catch reveal: comes up with the swimming POV. The name is shown, and "1 in N"
	-- climbs the way luck does, ticking and changing colour until it lands on the real odds.
	------------------------------------------------------------------------
	local REVEAL_IN = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local REVEAL_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local REVEAL_BG = 1 -- text only; the card itself has no background
	-- Until the catch is shown the card gives as little away as it can: the name is blanks
	-- that fill in one letter at a time (the last with the reveal),
	-- and "1 in N" counts up in plain white, starting slow and speeding up so it rushes the
	-- last stretch instead of creeping up on the answer. It's timed to reach the answer as
	-- the catch breaks the surface on the bank shot. A helicopter haul keeps counting until
	-- the creature is fully lifted, and only then shows the name. The real odds land, in
	-- their colour, with the reveal. A longer helicopter count is stored on the card.
	local REVEAL_COUNT_COLOR = Color3.new(1, 1, 1)
	local REVEAL_TICK = 0.06

	-- "1 in 48,213", and past a billion "1 in 4.2T" (odds can run far past what %d can print).
	local function formatOdds(odds: number): string
		local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
		if odds >= 1e9 then
			return `1 in {NumberFormat.Abbreviate(odds)}`
		end
		return `1 in {NumberFormat.Commas(odds)}`
	end

	local oddsTier = VariantsConfig.RevealTier

	local function oddsColor(odds: number): Color3
		local tier = VariantsConfig.RevealTiers[oddsTier(odds)]
		return if tier then tier.Color else REVEAL_COUNT_COLOR
	end

	local function revealSoundName(tier: number): string
		if tier >= 4 then
			return "RevealLegendary"
		elseif tier == 3 then
			return "RevealEpic"
		elseif tier == 2 then
			return "RevealRare"
		end
		return "RevealCommon"
	end

	local revealHolder = Instance.new("Frame")
	revealHolder.Name = "RevealHolder"
	revealHolder.BackgroundTransparency = 1
	revealHolder.AnchorPoint = Vector2.new(0.5, 1)
	revealHolder.Position = UDim2.new(0.5, 0, 1, -28)
	revealHolder.Size = UDim2.fromOffset(0, 0)
	revealHolder.ZIndex = 14
	revealHolder.Parent = gui

	local fit = Instance.new("UIScale")
	fit.Name = "Fit"
	fit.Parent = revealHolder
	revealFit = fit
	fitCastHud()

	local revealCard = Instance.new("Frame")
	revealCard.Name = "RevealCard"
	revealCard.AnchorPoint = Vector2.new(0.5, 1)
	revealCard.Position = UDim2.fromOffset(0, 0)
	revealCard.AutomaticSize = Enum.AutomaticSize.XY
	revealCard.BackgroundColor3 = Color3.fromRGB(16, 22, 28)
	revealCard.BackgroundTransparency = 1
	revealCard.BorderSizePixel = 0
	revealCard.Visible = false
	revealCard.ZIndex = 14
	revealCard.Parent = revealHolder

	local revealCorner = Instance.new("UICorner")
	revealCorner.CornerRadius = UDim.new(1, 0)
	revealCorner.Parent = revealCard

	local revealPad = Instance.new("UIPadding")
	revealPad.PaddingTop = UDim.new(0, 10)
	revealPad.PaddingBottom = UDim.new(0, 8)
	revealPad.PaddingLeft = UDim.new(0, 36)
	revealPad.PaddingRight = UDim.new(0, 36)
	revealPad.Parent = revealCard

	local revealList = Instance.new("UIListLayout")
	revealList.FillDirection = Enum.FillDirection.Vertical
	revealList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	revealList.SortOrder = Enum.SortOrder.LayoutOrder
	revealList.Padding = UDim.new(0, 6)
	revealList.Parent = revealCard

	local revealScale = Instance.new("UIScale")
	revealScale.Scale = 1
	revealScale.Parent = revealCard

	local revealMin = Instance.new("UISizeConstraint")
	revealMin.MinSize = Vector2.new(340, 0)
	revealMin.Parent = revealCard

	-- `rotates`: wrap it in a plain slot frame (a UIListLayout's direct children ignore
	-- Rotation); the slot follows the label's Visible.
	local function revealLabel(order: number, textSize: number, thickness: number, rotates: boolean?): TextLabel
		local parent: Instance = revealCard
		local slot: Frame? = nil
		if rotates then
			slot = Instance.new("Frame")
			slot.Name = "Slot"
			slot.BackgroundTransparency = 1
			slot.AutomaticSize = Enum.AutomaticSize.XY
			slot.Size = UDim2.fromOffset(0, 0)
			slot.LayoutOrder = order
			slot.ZIndex = 17
			slot.Parent = revealCard
			parent = slot
		end
		local label = Instance.new("TextLabel")
		if slot then
			label:GetPropertyChangedSignal("Visible"):Connect(function()
				slot.Visible = label.Visible
			end)
		end
		label.BackgroundTransparency = 1
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.fromOffset(0, textSize + 8)
		label.Font = Enum.Font.FredokaOne
		label.TextSize = textSize
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.LayoutOrder = order
		label.ZIndex = 17
		label.Parent = parent
		local stroke = Instance.new("UIStroke")
		stroke.Name = "Outline"
		stroke.Color = Color3.new(0, 0, 0)
		stroke.Thickness = thickness
		stroke.Parent = label
		return label
	end

	-- "1 in X": moved to the top of the screen under the rarity word (below), always white.
	local revealOdds = revealLabel(1, 64, 5, true)
	revealOdds.Visible = false
	revealOdds.TextColor3 = Color3.new(1, 1, 1)
	local revealOddsScale = Instance.new("UIScale")
	revealOddsScale.Parent = revealOdds
	-- One line each: mutation (only when it has one) / name / size (only when not normal) / money.
	local revealMutation = revealLabel(2, 32, 4)
	revealMutation.Visible = false
	local revealName = revealLabel(3, 46, 4.5)
	local revealSize = revealLabel(4, 30, 4)
	revealSize.Visible = false
	-- The luck tier appears above the odds once the countdown reaches Lucky.
	local revealTop = Instance.new("Frame")
	revealTop.Name = "RevealTop"
	revealTop.BackgroundTransparency = 1
	revealTop.AnchorPoint = Vector2.new(0.5, 0)
	revealTop.Position = UDim2.new(0.5, 0, 0.1, 0)
	revealTop.Size = UDim2.fromOffset(0, 0)
	revealTop.ZIndex = 14
	revealTop.Parent = gui
	local topFit = Instance.new("UIScale")
	topFit.Name = "Fit"
	topFit.Parent = revealTop
	revealTopFit = topFit
	fitCastHud()
	local topStack = Instance.new("Frame")
	topStack.Name = "Stack"
	topStack.BackgroundTransparency = 1
	topStack.AnchorPoint = Vector2.new(0.5, 0)
	topStack.AutomaticSize = Enum.AutomaticSize.XY
	topStack.Size = UDim2.fromOffset(0, 0)
	topStack.ZIndex = 14
	topStack.Parent = revealTop
	local topList = Instance.new("UIListLayout")
	topList.FillDirection = Enum.FillDirection.Vertical
	topList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	topList.SortOrder = Enum.SortOrder.LayoutOrder
	topList.Padding = UDim.new(0, 2)
	topList.Parent = topStack
	local revealRarity = revealLabel(0, 64, 6, true)
	revealRarity.Visible = false
	revealRarity.Parent.Parent = topStack
	revealOdds.Parent.Parent = topStack
	-- Money per second ("$7.5K/s"), popped in under the name with the reveal.
	local revealMoney = revealLabel(5, 36, 4)
	revealMoney.RichText = true
	revealMoney.Visible = false
	local revealNameScale = Instance.new("UIScale")
	revealNameScale.Parent = revealName
	local revealMoneyScale = Instance.new("UIScale")
	revealMoneyScale.Parent = revealMoney

	-- "Tap to continue" under everything once the catch is revealed; a tap ends the reveal.
	local revealContinue = revealLabel(6, 22, 2.5)
	revealContinue.Text = "Tap to continue"
	revealContinue.Visible = false

	-- "NEW!" badge: a tilted orange tag beside the name for a first-ever catch. It lives on
	-- the ScreenGui and follows the name's on-screen text every frame (see the badge's
	-- RenderStepped below): laid out under the auto-sized name label it landed off to one side.
	local newBadge = Instance.new("Frame")
	newBadge.Name = "NewBadge"
	newBadge.AnchorPoint = Vector2.new(0, 0.5)
	newBadge.Position = UDim2.new(1, 18, 0, -6)
	newBadge.Size = UDim2.fromOffset(150, 62)
	newBadge.Rotation = -12
	newBadge.BackgroundColor3 = Color3.new(1, 1, 1)
	newBadge.BorderSizePixel = 0
	newBadge.Visible = false
	newBadge.ZIndex = 18
	newBadge.Parent = gui
	do
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = newBadge
		local shade = Instance.new("UIGradient")
		shade.Rotation = 90
		shade.Color = ColorSequence.new(Color3.fromRGB(255, 196, 40), Color3.fromRGB(255, 122, 20))
		shade.Parent = newBadge
		local border = Instance.new("UIStroke")
		border.Name = "Border"
		border.Color = Color3.fromRGB(23, 27, 36)
		border.Thickness = 3.5
		border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		border.Parent = newBadge
		local text = Instance.new("TextLabel")
		text.Name = "Text"
		text.BackgroundTransparency = 1
		text.Size = UDim2.fromScale(1, 1)
		text.Font = Enum.Font.FredokaOne
		text.TextSize = 42
		text.TextColor3 = Color3.new(1, 1, 1)
		text.Text = "NEW!"
		text.ZIndex = 19
		text.Parent = newBadge
		local outline = Instance.new("UIStroke")
		outline.Color = Color3.fromRGB(23, 27, 36)
		outline.Thickness = 3
		outline.Parent = text
	end
	local newBadgeScale = Instance.new("UIScale")
	newBadgeScale.Parent = newBadge

	------------------------------------------------------------------------
	-- Reveal impact: when the odds land (and again when the catch breaks the surface)
	-- the card slams in, a band of light bursts out behind it, the screen flashes the
	-- rarity colour and the camera takes a hit. All of it scales with the rarity tier.
	------------------------------------------------------------------------
	local REVEAL_SLAM = TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local REVEAL_RARITY_POP = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

	local revealFlash = Instance.new("Frame")
	revealFlash.Name = "RevealFlash"
	revealFlash.Size = UDim2.fromScale(1, 1)
	revealFlash.BackgroundColor3 = Color3.new(1, 1, 1)
	revealFlash.BackgroundTransparency = 1
	revealFlash.BorderSizePixel = 0
	revealFlash.Visible = false
	revealFlash.ZIndex = 11
	revealFlash.Parent = gui

	-- A soft band of light behind the card that bursts outwards.
	local revealShine = Instance.new("Frame")
	revealShine.Name = "RevealShine"
	revealShine.AnchorPoint = Vector2.new(0.5, 0.5)
	revealShine.Position = UDim2.fromOffset(0, 108) -- behind the odds, under the rarity word
	revealShine.Size = UDim2.fromOffset(0, 0)
	revealShine.BackgroundColor3 = Color3.new(1, 1, 1)
	revealShine.BackgroundTransparency = 1
	revealShine.BorderSizePixel = 0
	revealShine.Visible = false
	revealShine.ZIndex = 13 -- behind the card (14)
	revealShine.Parent = revealTop
	local revealShineCorner = Instance.new("UICorner")
	revealShineCorner.CornerRadius = UDim.new(1, 0)
	revealShineCorner.Parent = revealShine
	local revealShineFade = Instance.new("UIGradient")
	revealShineFade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.2),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(0.7, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	revealShineFade.Parent = revealShine

	local revealRarityScale = Instance.new("UIScale")
	revealRarityScale.Parent = revealRarity

	local function flashScreen(color: Color3, strength: number, duration: number)
		revealFlash.BackgroundColor3 = color -- the rarity colour itself, not washed toward white
		revealFlash.BackgroundTransparency = 1 - strength
		revealFlash.Visible = true
		local tween = TweenService:Create(revealFlash, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		})
		tween.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				revealFlash.Visible = false
			end
		end)
		tween:Play()
	end

	-- `frame`: which band (default the one behind the odds at the top).
	local function burstShine(color: Color3, tier: number, frame: Frame?)
		local shine = frame or revealShine
		shine.BackgroundColor3 = color
		shine.Size = UDim2.fromOffset(240, 40)
		shine.BackgroundTransparency = 0.15
		shine.Visible = true
		local duration = 0.55 + 0.1 * tier
		local tween = TweenService:Create(shine, TweenInfo.new(duration, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(820 + 160 * tier, 150 + 20 * tier),
			BackgroundTransparency = 1,
		})
		tween.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				shine.Visible = false
			end
		end)
		tween:Play()
	end

	-- A second band behind the name at the bottom: every catch gets one on the slam.
	local nameShine = revealShine:Clone()
	nameShine.Name = "RevealNameShine"
	nameShine.Visible = false
	nameShine.Parent = revealHolder

	local function burstNameShine(color: Color3, tier: number)
		local fitScale = if revealFit and revealFit.Scale > 0 then revealFit.Scale else 1
		local centre = revealName.AbsolutePosition + revealName.AbsoluteSize / 2 - revealHolder.AbsolutePosition
		nameShine.Position = UDim2.fromOffset(centre.X / fitScale, centre.Y / fitScale)
		burstShine(color, math.max(tier, 1), nameShine)
	end

	function punchCamera(shake: number, fovKick: number, duration: number)
		if cinematic then
			cinematic:Punch(shake, fovKick, duration)
		end
	end

	local revealFade = Instance.new("NumberValue")
	revealFade.Value = 1
	revealFade.Parent = revealCard

	local revealShown = false
	local revealFadeTween: Tween? = nil
	local revealPillTween: Tween? = nil
	local revealTarget = 1
	local revealStarted = 0
	local revealShownOdds = 0
	local revealLanded = false
	local revealPulseToken = 0
	local revealPulsing = false
	local lastRevealTick = 0
	local revealTickSound: Sound? = nil
	local REVEAL_PILL_BASE = Color3.fromRGB(16, 22, 28)

	local function applyRevealFade(alpha: number)
		revealCard.BackgroundTransparency = REVEAL_BG + (1 - REVEAL_BG) * alpha
		for _, label in { revealMutation, revealName, revealSize, revealOdds, revealRarity, revealMoney, revealContinue, newBadge.Text } do
			label.TextTransparency = alpha
			local outline = label:FindFirstChildOfClass("UIStroke")
			if outline then
				outline.Transparency = alpha
			end
		end
		newBadge.BackgroundTransparency = alpha
		newBadge.Border.Transparency = alpha
	end
	applyRevealFade(1)
	revealFade.Changed:Connect(applyRevealFade)

	-- The reveal countdown's duration and the highest tier it has crossed.
	local revealLadder = { finish = 0, tier = 0 }

	-- Rises with the count. A huge catch rises harder, so it runs away before the slam.
	local function revealPitch(_odds: number): number
		local t = math.clamp((os.clock() - revealStarted) / math.max(revealLadder.finish, 0.05), 0, 1)
		if oddsTier(revealTarget) >= 5 then
			return 0.85 + 1.05 * t * t
		end
		return 0.9 + 0.6 * t
	end

	local function playRevealTick(odds: number)
		local now = os.clock()
		if now - lastRevealTick < REVEAL_TICK then
			return
		end
		lastRevealTick = now
		if not revealTickSound then
			local template = FISHING_SOUNDS:FindFirstChild("LuckTick")
			if not template then
				return
			end
			local cloned = template:Clone()
			cloned.Parent = SoundService
			revealTickSound = cloned
		end
		local sound = revealTickSound :: Sound
		sound.PlaybackSpeed = revealPitch(odds)
		sound.TimePosition = 0
		sound:Play()
	end

	local function playRevealSound(odds: number)
		local tier = oddsTier(odds)
		local template = FISHING_SOUNDS:FindFirstChild(revealSoundName(tier))
		if not template or not template:IsA("Sound") then
			return
		end
		local sound = template:Clone()
		if tier >= 6 then
			sound.Volume = 1
			sound.PlaybackSpeed = 0.86
		elseif tier == 5 then
			sound.Volume = 0.9
			sound.PlaybackSpeed = 0.94
		end
		sound.Parent = SoundService
		sound.Ended:Once(function()
			sound:Destroy()
		end)
		sound:Play()
		lastRevealTick = os.clock()
	end

	local function revealPillColor(odds: number): Color3
		local tier = VariantsConfig.RevealTiers[oddsTier(odds)]
		return if tier then REVEAL_PILL_BASE:Lerp(tier.Color, 0.55) else REVEAL_PILL_BASE
	end

	local function setRevealPill(odds: number, animate: boolean)
		if revealPillTween then
			revealPillTween:Cancel()
			revealPillTween = nil
		end
		local goal = revealPillColor(odds)
		if animate then
			local tween = TweenService:Create(revealCard, LUCK_PULSE_DOWN, { BackgroundColor3 = goal })
			revealPillTween = tween
			tween:Play()
		else
			revealCard.BackgroundColor3 = goal
		end
	end

	------------------------------------------------------------------------
	-- Suspense. The count rushes up, then crawls the last stretch in a few heavy ticks with
	-- widening gaps. The colour drains while the number
	-- trembles. Rare and up swell a riser (Epic and up a heartbeat) into a beat of silence
	-- just before the slam. Everything lives on `sus`, so this function stays light on locals.
	------------------------------------------------------------------------
	local sus: any = {
		top = 1, rushTop = 1, rushEnd = 0, finish = 0, landAt = 0, breath = 0, goal = 0,
		creep = {}, step = 0, tensed = false, holding = false, breathing = false,
		riser = nil, heartbeat = nil, grade = nil, token = 0,
		RISER_LEAD = 2.2,
	}

	function sus.play(name: string, volume: number?, speed: number?, regionEnd: number?): Sound?
		local template = FISHING_SOUNDS:FindFirstChild(name)
		if not template or not template:IsA("Sound") then
			return nil
		end
		local sound = template:Clone()
		if volume then
			sound.Volume = volume
		end
		sound.PlaybackSpeed = speed or 1
		if regionEnd then
			sound.PlaybackRegionsEnabled = true
			sound.PlaybackRegion = NumberRange.new(0, regionEnd)
		end
		sound.Parent = SoundService
		sound.Ended:Once(function()
			sound:Destroy()
		end)
		sound:Play()
		return sound
	end


	-- Plan this cast's count: a rush to `rushTop`, then the crawl to one short of the odds.
	function sus.build(target: number, landAt: number)
		sus.clear()
		local top = math.max(1, target - 1)
		local goal = oddsTier(target)
		local hold = math.clamp(0.35 + 0.1 * goal, 0.2, math.max(landAt * 0.25, 0.2))
		local finish = math.max(landAt - hold, 0.4)
		local n = if top >= 4 then math.min(2 + math.ceil(goal / 2), 5) else 0
		local window = math.min(0.8 + 0.2 * goal, finish * 0.35)
		local rushEnd = finish - window
		if n == 0 or rushEnd < 0.6 then
			n, rushEnd = 0, finish
		end
		sus.creep = {}
		local rushTop = top
		if n > 0 then
			rushTop = math.clamp(math.floor(top ^ 0.8), 1, top - n)
			local last = rushTop
			for k = 1, n do
				local value = top
				if k < n then
					value = math.floor(math.exp(math.log(rushTop) + (math.log(top) - math.log(rushTop)) * k / n))
					value = math.clamp(value, last + 1, top - (n - k))
				end
				last = value
				-- Gaps grow 1, 2, 3... so each tick takes longer to come than the last.
				table.insert(sus.creep, { at = rushEnd + window * (k * (k + 1)) / (n * (n + 1)), value = value })
			end
		end
		sus.top, sus.goal, sus.finish, sus.rushEnd, sus.rushTop, sus.landAt = top, goal, finish, rushEnd, rushTop, landAt
		sus.breath = if goal >= 1 then math.min(0.2 + 0.04 * goal, hold * 0.8) else 0
		sus.step, sus.holding, sus.breathing = 0, false, false
	end

	-- The colour drains, from the crawl to the slam (Uncommon and up). (No vignette: the user
	-- didn't like the edges closing in.)
	function sus.tense()
		if sus.tensed or sus.goal < 1 then
			return
		end
		sus.tensed = true
		local span = math.max(sus.landAt - sus.breath - (os.clock() - revealStarted), 0.4)
		local camera = workspace.CurrentCamera
		if camera then
			local grade = Instance.new("ColorCorrectionEffect")
			grade.Name = "RevealTension"
			grade.Parent = camera
			sus.grade = grade
			TweenService:Create(grade, TweenInfo.new(span, Enum.EasingStyle.Sine), {
				Saturation = -math.min(0.22 + 0.07 * sus.goal, 0.65),
				Contrast = 0.06 + 0.015 * sus.goal,
			}):Play()
		end
	end

	-- One heavy tick of the crawl: the number lurches, a low click, a nudge of the camera.
	function sus.thud(k: number, n: number)
		local weight = k / n
		local side = if k % 2 == 0 then 1 else -1
		revealOddsScale.Scale = 1.2 + 0.14 * weight + 0.02 * sus.goal
		TweenService:Create(revealOddsScale, TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 + 0.03 * weight }):Play()
		revealOdds.Rotation = side * (3 + 3 * weight + 0.6 * sus.goal)
		TweenService:Create(revealOdds, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Rotation = 0 }):Play()
		sus.play("LuckTick", 0.5 + 0.3 * weight, 0.8 - 0.14 * weight)
		sus.play("LuckPulse", 0.16 + 0.1 * weight, 0.6 + 0.04 * sus.goal, 0.12)
		punchCamera(0.03 + 0.015 * sus.goal + 0.03 * weight, 0, 0.18)
	end

	-- Starts partway in, so the swell's hard end meets the breath before the slam.
	function sus.startSwell(remaining: number)
		local template = FISHING_SOUNDS:FindFirstChild("RevealRiser")
		sus.riser = false
		if template and template:IsA("Sound") then
			local length = if template.TimeLength > 0 then template.TimeLength else 4.13
			local sound = template:Clone()
			sound.Volume = template.Volume * (0.6 + 0.12 * sus.goal)
			sound.Parent = SoundService
			sound.TimePosition = math.max(length - remaining, 0)
			sound:Play()
			sound.TimePosition = math.max(length - remaining, 0)
			sound.Ended:Once(function()
				sound:Destroy()
			end)
			sus.riser = sound
		end
		sus.heartbeat = false
		if sus.goal >= 3 then
			local beat = sus.play("RevealHeartbeat", nil, 1 + 0.12 * (sus.goal - 3))
			if beat then
				beat.Volume *= 0.75 + 0.1 * (sus.goal - 3)
				sus.heartbeat = beat
			end
		end
	end

	function sus.stopSwell(fade: number)
		for _, key in { "riser", "heartbeat" } do
			local sound = sus[key]
			sus[key] = nil
			if sound then
				TweenService:Create(sound, TweenInfo.new(fade), { Volume = 0 }):Play()
				task.delay(fade + 0.05, function()
					sound:Destroy()
				end)
			end
		end
	end

	-- Every frame of the count: the swell, the hold's tremble, and the breath.
	function sus.frame(elapsed: number)
		local breathAt = sus.landAt - sus.breath
		if sus.riser == nil and sus.goal >= 2 and elapsed >= breathAt - sus.RISER_LEAD and elapsed < breathAt then
			sus.startSwell(breathAt - elapsed)
		end
		if elapsed < sus.finish then
			return
		end
		if not sus.holding then
			sus.holding = true
			sus.tense()
			TweenService:Create(revealOddsScale, TweenInfo.new(math.max(breathAt - elapsed, 0.1), Enum.EasingStyle.Linear), {
				Scale = 1.06 + 0.015 * sus.goal,
			}):Play()
		end
		if sus.breath > 0 and elapsed >= breathAt then
			if not sus.breathing then
				-- Dead still and silent; the number draws in.
				sus.breathing = true
				sus.stopSwell(0.08)
				revealCard.Position = UDim2.fromOffset(0, 0)
				revealOdds.Rotation = 0
				TweenService:Create(revealOddsScale, TweenInfo.new(sus.breath, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.9 }):Play()
			end
			return
		end
		local k = math.clamp((elapsed - sus.finish) / 0.6, 0, 1)
		local amp = (0.6 + 0.9 * sus.goal) * k
		local now = os.clock()
		revealCard.Position = UDim2.fromOffset(math.noise(now * 23, 0.31) * 2 * amp, math.noise(now * 23, 7.7) * 2 * amp)
		if elapsed - sus.finish > 0.3 then
			revealOdds.Rotation = math.noise(now * 17, 3.3) * (0.4 + 0.8 * sus.goal) * k
		end
	end

	-- The slam: the colour floods back past normal, then settles.
	function sus.release()
		sus.stopSwell(0.08)
		revealCard.Position = UDim2.fromOffset(0, 0)
		revealOdds.Rotation = 0
		local grade = sus.grade
		sus.grade, sus.tensed = nil, false
		if grade then
			grade.Saturation, grade.Contrast = 0.3 + 0.03 * sus.goal, 0.1
			TweenService:Create(grade, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Saturation = 0, Contrast = 0 }):Play()
			task.delay(1.2, function()
				grade:Destroy()
			end)
		end
	end

	function sus.clear()
		sus.stopSwell(0.1)
		sus.riser, sus.heartbeat = nil, nil
		if sus.grade then
			sus.grade:Destroy()
			sus.grade = nil
		end
		sus.tensed, sus.holding, sus.breathing = false, false, false
		revealCard.Position = UDim2.fromOffset(0, 0)
		revealOdds.Rotation = 0
	end

	-- The old rarity word is knocked off the card: it flies up and away, spinning and fading.
	function sus.knock(text: string, color: Color3, side: number)
		local size = revealRarity.AbsoluteSize
		if size.Y < 1 or text == "" then
			return
		end
		local k = size.Y / (revealRarity.TextSize + 8)
		local centre = revealRarity.AbsolutePosition + size / 2 - gui.AbsolutePosition
		local ghost = Instance.new("TextLabel")
		ghost.Name = "RarityGhost"
		ghost.AnchorPoint = Vector2.new(0.5, 0.5)
		ghost.Position = UDim2.fromOffset(centre.X, centre.Y)
		ghost.Size = UDim2.fromOffset(size.X, size.Y)
		ghost.BackgroundTransparency = 1
		ghost.Font = revealRarity.Font
		ghost.TextSize = revealRarity.TextSize * k
		ghost.TextColor3 = color
		ghost.Text = text
		ghost.Rotation = revealRarity.Rotation
		ghost.ZIndex = 16
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 4 * k
		stroke.Parent = ghost
		ghost.Parent = gui
		local info = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(ghost, info, {
			Position = UDim2.fromOffset(centre.X - side * 70 * k, centre.Y - 54 * k),
			Rotation = -side * 32,
			TextSize = revealRarity.TextSize * k * 0.6,
			TextTransparency = 1,
		}):Play()
		TweenService:Create(stroke, info, { Transparency = 1 }):Play()
		task.delay(0.55, function()
			ghost:Destroy()
		end)
	end

	-- A rarity upgrade. The old word is knocked away, and the new one swings in from huge,
	-- squashes past its size, and wobbles to rest, white first and then its colour. Mid-count
	-- (`final` false) the odds lurch, the card hops, and the screen flashes. Each tier hits
	-- harder than the last. On the slam (`final`), slamReveal does the hit itself.
	function sus.upgrade(tier: number, color: Color3, final: boolean, odds: number)
		sus.token += 1
		local token = sus.token
		local side = if tier % 2 == 0 then 1 else -1
		local word = VariantsConfig.RevealTiers[tier].Label
		if revealRarity.Visible and revealRarity.Text ~= word then
			sus.knock(revealRarity.Text, revealRarity.TextColor3, side)
		end
		revealRarity.Text = word
		revealRarity.Visible = true
		revealOdds.Visible = true
		revealRarity.TextColor3 = Color3.new(1, 1, 1)
		TweenService:Create(revealRarity, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextColor3 = color }):Play()
		revealRarityScale.Scale = (if final then 3 else 2.3) + 0.22 * tier
		TweenService:Create(revealRarityScale, TweenInfo.new(0.42 + 0.03 * tier, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		local swing = if final then 24 + 2 * tier else 14 + 3 * tier
		revealRarity.Rotation = -side * swing
		TweenService:Create(revealRarity, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Rotation = side * 7 }):Play()
		task.delay(0.22, function()
			if sus.token == token then
				TweenService:Create(revealRarity, TweenInfo.new(0.14, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Rotation = -side * 3 }):Play()
			end
		end)
		task.delay(0.36, function()
			if sus.token == token then
				TweenService:Create(revealRarity, TweenInfo.new(0.18, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Rotation = 0 }):Play()
			end
		end)
		if final then
			return
		end
		local jolt = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		revealOddsScale.Scale = 1.4 + 0.07 * tier
		TweenService:Create(revealOddsScale, jolt, { Scale = 1 }):Play()
		revealOdds.Rotation = side * (7 + 2 * tier)
		TweenService:Create(revealOdds, jolt, { Rotation = 0 }):Play()
		revealCard.Position = UDim2.fromOffset(side * (6 + 3 * tier), -(10 + 4 * tier))
		TweenService:Create(revealCard, TweenInfo.new(0.36, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, 0) }):Play()
		setRevealPill(odds, true)
		flashScreen(color, 0.14 + 0.05 * tier, 0.32 + 0.04 * tier)
		if tier >= 3 then
			burstShine(color, tier - 2)
		end
		punchCamera(0.06 + 0.04 * tier, 0, 0.24 + 0.03 * tier)
		sus.play("LuckPulse", 0.3 + 0.06 * tier, 0.95 + 0.12 * tier)
		if tier >= 2 then
			sus.play("RevealSparkle", math.min(0.25 + 0.07 * tier, 0.75), 0.85 + 0.09 * tier)
		end
		if tier >= 4 then
			sus.play("RevealWhoosh", 0.3 + 0.05 * tier, 0.8 + 0.06 * tier)
		end
	end

	-- The odds have landed: slam the card in and hit the screen, harder for rarer catches.
	local function slamReveal(color: Color3, tier: number)
		revealPulseToken += 1
		local token = revealPulseToken
		revealPulsing = true

		if tier > 0 then
			sus.upgrade(tier, color, true, revealTarget)
		end

		revealScale.Scale = if tier >= 5 then 1.9 + 0.16 * (tier - 4) else 1.4 + 0.12 * tier
		-- Out of the breath's draw-in, the number punches out past its size.
		revealOddsScale.Scale = if tier >= 5 then 1.55 else 1.3 + 0.05 * tier
		TweenService:Create(revealOddsScale, REVEAL_SLAM, { Scale = if tier >= 5 then 1.18 else 1 }):Play()
		local slam = TweenService:Create(revealScale, REVEAL_SLAM, { Scale = 1 })
		slam.Completed:Once(function(state)
			if token == revealPulseToken and state == Enum.PlaybackState.Completed then
				revealPulsing = false
			end
		end)
		slam:Play()

		if tier > 0 then
			burstShine(color, tier)
		end
		burstNameShine(color, tier)
		local strength = math.min(0.6 + 0.08 * tier, 0.85)
		local flashTime = 0.55 + 0.1 * tier
		local shake = 0.14 + 0.07 * tier
		local fovKick = 0 -- the reveal shakes the camera but doesn't zoom it
		local punchTime = 0.35 + 0.08 * tier
		if tier >= 6 then
			strength, flashTime, shake, punchTime = 0.96, 1.2, 1.6, 1.05
		elseif tier >= 5 then
			strength, flashTime, shake, punchTime = 0.9, 1, 1.15, 0.9
		end
		flashScreen(color, strength, flashTime)
		punchCamera(shake, fovKick, punchTime)
	end

	local revealRealName = "" -- shown only once the catch is revealed
	local revealKey = "" -- the variant key: its mutation / size lines land with the reveal
	local revealMutationScale = Instance.new("UIScale")
	revealMutationScale.Parent = revealMutation
	local revealSizeScale = Instance.new("UIScale")
	revealSizeScale.Parent = revealSize

	------------------------------------------------------------------------
	-- Spelled-out name: starts as one blank per letter, and letters fill in one at a
	-- time in random order through the count. The last one lands with the reveal.
	------------------------------------------------------------------------
	local NAME_BLANK = "_"
	local NAME_FIRST_LETTER = 0.12 -- share of REVEAL_CLIMB before the first letter shows
	local NAME_LAST_LETTER = 0.97 -- ...and by when all but the last have shown
	local NAME_POP = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

	local nameChars: { string } = {}
	local nameShown: { boolean } = {}
	local nameSchedule: { { at: number, index: number } } = {} -- letters still to show, in order

	-- While it's being spelled the characters are spaced out ("_ _ _ _ T   S _ _ L") so each
	-- blank reads as one letter (runs of "_" otherwise join into a single bar); once every
	-- letter is in, it's the plain name.
	local function renderName()
		local parts = table.create(#nameChars)
		local complete = true
		for i, char in nameChars do
			if char == " " then
				parts[i] = " "
			elseif nameShown[i] then
				parts[i] = char
			else
				parts[i] = NAME_BLANK
				complete = false
			end
		end
		revealName.Text = if complete then table.concat(parts) else (table.concat(parts, " "):gsub("   ", "     "))
	end

	-- A short click for each letter, from the start of the pulse chime, rising as the name fills.
	local function playLetterClick(progress: number)
		local template = FISHING_SOUNDS:FindFirstChild("LuckPulse")
		if not template then
			return
		end
		local sound = template:Clone()
		sound.Volume = 0.3
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = NumberRange.new(0, 0.12)
		sound.PlaybackSpeed = 1 + 0.5 * progress
		sound.Parent = SoundService
		sound.Ended:Once(function()
			sound:Destroy()
		end)
		sound:Play()
	end

	local function setupName(name: string)
		nameChars, nameShown = {}, {}
		local letters = {}
		for _, code in utf8.codes(name) do
			local char = utf8.char(code)
			table.insert(nameChars, char)
			table.insert(nameShown, false)
			if char ~= " " then
				table.insert(letters, #nameChars)
			end
		end
		-- Random order; all but the last spread over the count.
		for i = #letters, 2, -1 do
			local j = math.random(1, i)
			letters[i], letters[j] = letters[j], letters[i]
		end
		nameSchedule = {}
		local climb = math.max(revealLadder.finish, 0.5) -- all but the last letter by the top rung
		local early = #letters - 1
		for k = 1, early do
			local share = if early == 1 then NAME_LAST_LETTER else NAME_FIRST_LETTER + (NAME_LAST_LETTER - NAME_FIRST_LETTER) * (k - 1) / (early - 1)
			table.insert(nameSchedule, { at = share * climb, index = letters[k] })
		end
		revealName.TextColor3 = REVEAL_COUNT_COLOR
		renderName()
	end

	-- Shows the letters that are due; returns after at most one so each gets its own pop.
	local function updateName(elapsed: number)
		local nextLetter = nameSchedule[1]
		if not nextLetter or elapsed < nextLetter.at then
			return
		end
		table.remove(nameSchedule, 1)
		nameShown[nextLetter.index] = true
		renderName()
		revealNameScale.Scale = 1.12
		TweenService:Create(revealNameScale, NAME_POP, { Scale = 1 }):Play()
		playLetterClick(math.clamp(elapsed / math.max(revealLadder.finish, 0.5), 0, 1))
	end

	local function finishName(color: Color3)
		nameSchedule = {}
		for i in nameShown do
			nameShown[i] = true
		end
		renderName()
		revealName.TextColor3 = color
	end

	-- "$7.5K/s": NumberFormat suffixes (K .. Spd) with one decimal, dropping a trailing ".0".
	local function formatMoney(amount: number): string
		if amount >= 1000 then
			local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
			return `${NumberFormat.Abbreviate(amount)}/s`
		end
		local text = string.format("%.1f", amount):gsub("%.0$", "")
		return `${text}/s`
	end

	local GamepassesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Gamepasses"))
	local doubleCashAttribute = GamepassesConfig.Attribute("DoubleCash")
	local revealMoneyAmount = 0
	-- Landing: the name stamps first, then the lines under it pop in one by one.
	local NAME_STAMP = TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local CASCADE_POP = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local CASCADE_START = 0.16
	local CASCADE_GAP = 0.11
	local REVEAL_MONEY_COLOR = Color3.fromRGB(120, 255, 150) -- income green, apart from the rarity-coloured lines
	local revealIsNew = false
	local revealLandedAt = 0

	local NEW_BADGE_POP = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local TextService = game:GetService("TextService")
	local NEW_BADGE_GAP = 40 -- pixels (at the name's scale) between the end of the name and the badge
	local NEW_BADGE_RAISE = 16 -- its middle sits this far above the name's middle

	-- Pop-in amount (0..1), tweened; the badge's UIScale is this times the name's on-screen scale.
	local newBadgePop = Instance.new("NumberValue")
	newBadgePop.Value = 0

	-- Just past the end of the name's text, wherever the name is on screen right now.
	local function placeNewBadge()
		local unscaledHeight = revealName.TextSize + 8 -- revealLabel's height
		local k = revealName.AbsoluteSize.Y / unscaledHeight -- every UIScale above the name
		local text = TextService:GetTextSize(revealName.Text, revealName.TextSize, revealName.Font, Vector2.new(4000, 200))
		-- AbsolutePosition is measured below the top bar; this ScreenGui ignores it, so convert.
		local centre = revealName.AbsolutePosition + revealName.AbsoluteSize / 2 - gui.AbsolutePosition
		newBadge.Position = UDim2.fromOffset(
			centre.X + (text.X / 2 + NEW_BADGE_GAP) * k,
			centre.Y - NEW_BADGE_RAISE * k
		)
		newBadgeScale.Scale = math.max(newBadgePop.Value, 0) * k
	end

	RunService.RenderStepped:Connect(function()
		if newBadge.Visible then
			if revealCard.Visible then
				placeNewBadge()
			else
				newBadge.Visible = false -- the reveal has gone
			end
		end
	end)

	local function popNewBadge()
		newBadgePop.Value = 0
		newBadge.Rotation = -30
		newBadge.Visible = true
		placeNewBadge()
		task.delay(0.18, function() -- just after the slam, so it lands on its own beat
			if not newBadge.Visible then
				return
			end
			TweenService:Create(newBadgePop, NEW_BADGE_POP, { Value = 1 }):Play()
			TweenService:Create(newBadge, NEW_BADGE_POP, { Rotation = -12 }):Play()
		end)
	end

	local CONTINUE_IN = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local function showContinue()
		task.delay(CATCH_SKIP_DELAY, function()
			if not revealShown or not revealLanded then
				return
			end
			revealContinue.Visible = true
			revealContinue.TextTransparency = 1
			revealContinue.Outline.Transparency = 1
			TweenService:Create(revealContinue, CONTINUE_IN, { TextTransparency = 0.15 }):Play()
			TweenService:Create(revealContinue.Outline, CONTINUE_IN, { Transparency = 0.15 }):Play()
		end)
	end

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or not revealShown or not revealLanded or revealSkip then
			return
		end
		if os.clock() - revealLandedAt < CATCH_SKIP_DELAY then
			return
		end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.ButtonA or input.KeyCode == Enum.KeyCode.Space
			or input.KeyCode == Enum.KeyCode.Return then
			revealSkip = true
		end
	end)

	-- One step of the count, in plain white, with a tick.
	local function writeReveal(odds: number, silent: boolean?)
		local changed = odds ~= revealShownOdds
		revealShownOdds = odds
		revealOdds.Text = formatOdds(odds)
		if changed and revealShown and not silent then
			playRevealTick(odds)
		end
	end

	-- `instant` clears everything at once (the reveal is over); otherwise it fades out.
	function hideReveal(instant: boolean?)
		local fallback = revealHolder:FindFirstChild("CatchThumbnail")
		if fallback then
			fallback:Destroy()
		end
		if not revealShown then
			return
		end
		revealShown = false
		revealLanded = true
		revealPulseToken += 1
		revealPulsing = false
		sus.clear()
		if revealFadeTween then
			revealFadeTween:Cancel()
		end
		if instant then
			revealFadeTween = nil
			revealFade.Value = 1
			applyRevealFade(1)
			revealCard.Visible = false
			revealRarity.Visible = false
			revealOdds.Visible = false
			newBadge.Visible = false
			revealShine.Visible = false
			revealFlash.Visible = false
			return
		end
		local outTween = TweenService:Create(revealFade, REVEAL_OUT, { Value = 1 })
		revealFadeTween = outTween
		outTween.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and not revealShown then
				revealCard.Visible = false
			end
		end)
		outTween:Play()
		TweenService:Create(revealScale, REVEAL_OUT, { Scale = 0.96 }):Play()
	end

	-- `landAt`: seconds from now until the catch lands (breaks the surface, or for a crane or
	-- helicopter is fully raised). The count climbs its ladder to end just before then.
	function beginReveal(creatureName: string, landAt: number, isNew: boolean)
		revealCard:SetAttribute("Climb", landAt)
		revealLadder.tier = 0
		revealTarget = FishingCreatures.RevealOdds(creatureName)
		sus.build(revealTarget, landAt)
		revealLadder.finish = sus.finish -- the name fills in by the end of the crawl
		revealRarity.Rotation = 0
		revealRarityScale.Scale = 1
		revealRealName = string.upper(FishingCreatures.BaseName(creatureName))
		revealKey = creatureName
		revealMutation.Visible = false
		revealSize.Visible = false
		revealMoneyAmount = FishingCreatures.MoneyPerSecond(creatureName)
		revealMoney.Visible = false
		revealIsNew = isNew
		newBadge.Visible = false
		revealContinue.Visible = false
		revealSkip = false
		revealNameScale.Scale = 1
		-- Spelled out letter by letter on every haul (machine hauls included).
		revealName.Visible = true
		revealOdds.Visible = false
		setupName(revealRealName)
		revealStarted = os.clock()
		revealShownOdds = 0
		revealLanded = false
		revealPulseToken += 1
		revealPulsing = false
		revealRarity.Visible = false
		lastRevealTick = revealStarted
		revealOddsScale.Scale = 1
		revealScale.Scale = 1
		revealShown = true
		setRevealPill(1, false)
		writeReveal(1, true)
		applyRevealFade(1)
		revealCard.Visible = true
		if revealFadeTween then
			revealFadeTween:Cancel()
		end
		local inTween = TweenService:Create(revealFade, REVEAL_IN, { Value = 0 })
		revealFadeTween = inTween
		inTween:Play()
	end

	function updateReveal()
		if not revealShown or revealLanded then
			return
		end
		local elapsed = os.clock() - revealStarted
		if revealName.Visible then
			updateName(elapsed)
		end
		-- Rushes from 1 (slow at first, then faster and faster), then crawls the last stretch
		-- in heavy ticks (sus.build). It stops one short of the answer; landReveal shows that.
		local ladder = revealLadder
		local odds = sus.rushTop
		if elapsed < sus.rushEnd then
			local t = math.clamp(elapsed / math.max(sus.rushEnd, 0.05), 0, 1)
			odds = if sus.rushTop <= 1 then 1 else math.clamp(math.floor(sus.rushTop ^ t + 1e-4), 1, sus.rushTop)
		elseif #sus.creep > 0 then
			sus.tense()
			local reached = 0
			for k, step in sus.creep do
				if elapsed >= step.at then
					odds, reached = step.value, k
				end
			end
			if reached > sus.step then
				sus.step = reached
				sus.thud(reached, #sus.creep)
			end
		end
		sus.frame(elapsed)
		if odds == revealShownOdds then
			return
		end
		local tier = oddsTier(odds)
		if tier > ladder.tier then
			-- Crossed into a new tier mid-count: the rarity upgrades (sus.upgrade).
			ladder.tier = tier
			sus.upgrade(tier, oddsColor(odds), false, odds)
		end
		writeReveal(odds, elapsed >= sus.rushEnd and #sus.creep > 0) -- the crawl plays its own thud
	end

	-- The catch is shown: land on the real odds and name, with the full hit. Once per cast.
	function landReveal(showThumbnail: boolean?)
		if not revealShown or revealLanded then
			return
		end
		if showThumbnail then
			FishingCreatures.ShowCatchThumbnail(revealHolder, revealKey)
		end
		revealLanded = true
		sus.release()
		revealShownOdds = revealTarget
		revealOdds.Text = formatOdds(revealTarget)
		revealOdds.Visible = revealTarget > 1
		local color = oddsColor(revealTarget)
		local tier = oddsTier(revealTarget)
		-- The name stamps down from huge, white, and floods into its rarity colour.
		revealName.Visible = true
		finishName(color)
		revealName.TextColor3 = Color3.new(1, 1, 1)
		TweenService:Create(revealName, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextColor3 = color }):Play()
		revealNameScale.Scale = 2.4 + 0.15 * tier
		TweenService:Create(revealNameScale, NAME_STAMP, { Scale = 1 }):Play()
		-- Then mutation, size and money pop in one after another, each with a tick.
		VariantLabels.PaintMutation(revealMutation, revealKey, true)
		VariantLabels.PaintSize(revealSize, revealKey, true)
		if revealMoneyAmount > 0 then
			local moneyText = formatMoney(revealMoneyAmount)
			if player:GetAttribute(doubleCashAttribute) == true then
				moneyText ..= GamepassesConfig.DoubleCashSuffix
			end
			revealMoney.Text = moneyText
			revealMoney.TextColor3 = REVEAL_MONEY_COLOR
			revealMoney.Visible = true
		end
		local cascade = {}
		for _, pair in { { revealMutation, revealMutationScale }, { revealSize, revealSizeScale }, { revealMoney, revealMoneyScale } } do
			if pair[1].Visible then
				pair[2].Scale = 0
				table.insert(cascade, pair[2])
			end
		end
		slamReveal(color, tier)
		local landedAt = os.clock()
		revealLandedAt = landedAt
		for i, scale in cascade do
			task.delay(CASCADE_START + CASCADE_GAP * (i - 1), function()
				if not revealShown or revealLandedAt ~= landedAt then
					scale.Scale = 1 -- the reveal moved on: never leave a line shrunk away
					return
				end
				TweenService:Create(scale, CASCADE_POP, { Scale = 1 }):Play()
				sus.play("LuckPulse", 0.4, 1.15 + 0.12 * i, 0.12)
			end)
		end
		-- (revealLandedAt was set with the cascade above)
		if revealIsNew then
			popNewBadge()
		end
		showContinue()
		setRevealPill(revealTarget, true)
		playRevealSound(revealTarget)
		castRemote:FireServer("CatchRevealed", castId)
	end

	end
	setupReveal()

	-- After the bobber lands: cut under the water to a creature swimming up to it, seen
	-- through its eyes; it bites, and we cut back to the bank as the player hauls it out
	-- on the rod. Yields; every wait re-checks the cast is still current.
	local function playCatch(id: number, thisCaster, target: Vector3)
		local rolled = thisCaster.pendingTraits
		local deadline = os.clock() + 5
		while rolled and not rolled.finalized and id == castId and cinematic and os.clock() < deadline do
			task.wait()
		end
		local creature = rolled and rolled.catch
		if not creature or id ~= castId or not cinematic or thisCaster.state ~= "fishing" then
			endCinematic(id)
			return
		end
		thisCaster.lastCatch = creature -- equipped once the player is back on their plot
		local camera = workspace.CurrentCamera
		local function current()
			return id == castId and cinematic ~= nil
		end

		-- Cut 1: under the water, through the creature's eyes as it swims up to the bobber.
		-- The letterbox only frames the opening cast, so it stays off for the swim and the haul-out.
		player:SetAttribute("FishingNoticePhase", "Reveal")
		stageFollow = false
		hideStage()
		fadeTo(DIP_DARKNESS, DIP_IN_TIME)
		task.wait(DIP_IN_TIME)
		if not current() then
			hideReveal()
			return
		end
		clearUnderwater()
		underwater = FishingUnderwater.New(target, { thisCaster.character })
		local route = underwater:PlanApproach(target, POV_DISTANCE)
		local beat = FishingCreatures.TailPeriod(creature)
		cinematic:Pov(route, function()
			return thisCaster:getBobberPosition() or target
		end, POV_TIME, beat)
		-- Same clock as the sway: a bed under it, and a rush that swells into the dart.
		underwater:PlaySwim(POV_TIME, beat)
		fadeTo(1, DIP_OUT_TIME)
		-- A helicopter or crane keeps the counter running until it has raised the catch (the
		-- helicopter's lift, the crane's winch). The count starts now, and the haul clock starts
		-- after the rest of the swim, the bite, and the dip back to the bank.
		local haul = FishingCreatures.HaulStyle(creature)
		local lift = haul.timing and (haul.timing.lift or haul.timing.winch)
		local liftEnd = if haul.machine and lift then lift[1] + lift[2] else nil
		beginReveal(creature, POV_TIME + DIP_IN_TIME + (liftEnd or haul.breachAt), rolled.isNew == true)

		local biteAt = os.clock() + POV_TIME - BITE_LEAD
		local nextBubble = os.clock() + BUBBLE_INTERVAL
		local bubbleSide = 1
		while os.clock() < biteAt do
			if not current() or not underwater then
				hideReveal()
				return
			end
			if os.clock() >= nextBubble then
				-- From either side of its mouth, so they rise up the edges of the view.
				nextBubble = os.clock() + BUBBLE_INTERVAL
				bubbleSide = -bubbleSide
				underwater:Bubbles(camera.CFrame:PointToWorldSpace(Vector3.new(bubbleSide * 1.8, -1.4, -3.2)), 2)
			end
			RunService.RenderStepped:Wait()
			updateReveal()
		end
		updateReveal()
		thisCaster:bite()
		underwater:Bubbles(target - Vector3.new(0, 0.8, 0), 12, 1.6)
		task.wait(BITE_LEAD)

		-- Cut 2: back on the bank, hauling it out of the water. The rarer it is, the harder the
		-- fight (and the bigger the help: a crane, a helicopter), so the longer the shot.
		-- (Through FishingCreatures: this script's top level is at Luau's 200-register limit.)
		fadeTo(DIP_DARKNESS, DIP_IN_TIME)
		task.wait(DIP_IN_TIME)
		if not current() then
			return
		end
		clearUnderwater()
		-- Helicopter or crane: the name and the rest land when the creature is fully raised, not
		-- when it merely clears the surface. Everything else still lands on the breach.
		thisCaster.onBreach = nil
		thisCaster.onLifted = nil
		if liftEnd then
			thisCaster.onLifted = function()
				if current() then
					landReveal()
				end
			end
		else
			thisCaster.onBreach = function()
				if current() then
					landReveal()
				end
			end
		end
		-- Each jolt of the fight hits the camera.
		thisCaster.onImpact = function(shake: number, fovKick: number, duration: number)
			if current() then
				punchCamera(shake, fovKick, duration)
			end
		end
		FishingCreatures.WaitForTemplate(creature, 0.6, current)
		if not current() then
			return
		end
		thisCaster:catch(creature)
		if not thisCaster.creature then
			landReveal(true)
		end
		local landAt = if liftEnd then liftEnd else haul.breachAt
		task.delay(landAt + REVEAL_LAND_FALLBACK, function()
			if current() then
				landReveal() -- no-op if the lift or the breach already landed it
			end
		end)
		if thisCaster.creature then
			cinematic:CatchShot(function()
				return thisCaster:getCatchPoints()
			end)
		else
			cinematic:Hold(target)
		end
		fadeTo(1, DIP_OUT_TIME)
		-- Hold on the catch, unless a tap ends it once it's revealed.
		local holdUntil = os.clock() + math.max(CATCH_SHOT_TIME, haul.shotTime)
		while os.clock() < holdUntil and not revealSkip do
			if not current() then
				return
			end
			task.wait()
		end
		endCinematic(id)
	end

	-- distance: studs the throw flies (base power + meter bonus, from FishingPower).
	local function castRod(result)
		if casting then
			return
		end
		local character, humanoid, root = getCharacterParts()
		if not character then
			setBars(false)
			return
		end

		local id = castId
		casting = true
		-- Hides other players on this client at once (Controllers/CastHiding).
		player:SetAttribute("CastingHere", true)
		humanoid:UnequipTools()
		BackpackGate.Hide("fishing")
		setBars(true)

		local frame, target = result.stand, result.target
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.CFrame = frame
		lockMovement(humanoid, true)
		preloadRoute(id, root.Position, target) -- load the route from here outward, ahead of the bobber
		beginLuck(root.Position)

		-- Start the cast right away (the rod is drawn while the screen dips), then cut to the
		-- cinematic camera at the darkest point. Camera and body share the click as time zero.
		if not caster or caster.character ~= character then
			caster = FishingCast.new(character)
		end
		local thisCaster = caster
		-- Only creatures from the stage the bobber lands in can bite.
		thisCaster.castStage = result.stage
		thisCaster.pendingTraits = result
		local clickTime = os.clock()
		thisCaster:cast(target, {
			castStyle = result.castStyle,
			onSecretReveal = function()
				if id == castId and result.secretLuck then
					RainbowWorms.ShowCastLuck(gui, topBar, result.secretLuck, true, true)
				end
			end,
			onPhase = function(phase)
				if id ~= castId or not cinematic then
					return
				end
				if phase == "release" then
					-- Rod's cast: bars slide away (top up, bottom down) as the camera follows
					-- the bobber out over the water. The stage bar comes up with it.
					stageFollow = true
					player:SetAttribute("FishingNoticePhase", "Cast")
					setBars(false)
					cinematic:Chase(function()
						return thisCaster:getBobberPosition() or target
					end)
				elseif phase == "landed" then
					cinematic:Hold(target)
				end
			end,
			onDone = function(landed)
				if landed then
					task.delay(LANDING_HOLD_TIME, function()
						-- If the cutscene breaks, still hand the camera back and undo the underwater look.
						local ok, err = xpcall(playCatch, debug.traceback, id, thisCaster, target)
						if not ok then
							warn("FishingClient: catch cutscene failed:", err)
							endCinematic(id, true)
						end
					end)
				else
					endCinematic(id, true)
				end
			end,
		})

		fadeTo(DIP_DARKNESS, DIP_IN_TIME)
		task.wait(DIP_IN_TIME)
		if id ~= castId or not casting or not character.Parent then
			return
		end
		cinematic = FishingCamera.New(frame, character)
		cinematic:Start()
		cinematic:PlayPath(clickTime, thisCaster.pathScale, thisCaster.cameraPath)
		fadeTo(1, DIP_OUT_TIME)
	end

	-- The server scores the meter tap and adds that power bonus to the cast.
	local powerMeter
	powerMeter = require(Scripts:WaitForChild("FishingPower")).new({
		onThrow = function()
			castId += 1
			local requestId = castId
			pendingCastId = requestId
			player:SetAttribute("CastingHere", true)
			castRemote:FireServer("Cast", {
				id = requestId,
				creature = selectedCatch,
				mutation = selectedMutation,
				size = selectedSize,
			})
			task.delay(5, function()
				if pendingCastId == requestId then
					pendingCastId = nil
					player:SetAttribute("CastingHere", nil)
					powerMeter:restartMeter()
					setBars(false)
				end
			end)
		end,
		lockMovement = lockMovement,
		onTap = function(meterId: number?)
			if meterId then
				castRemote:FireServer("Tap", { id = meterId, castStyle = player:GetAttribute("CastStyleTemp") })
			else
				castRemote:FireServer("Tap")
			end
		end,
		onReveal = function()
			setBars(true)
		end,
		onMeterRequest = function(wantsMeter: boolean)
			castRemote:FireServer("Plant", wantsMeter)
		end,
		onPlanted = function(planted: boolean)
			-- The meter is up: other players are hidden from here (Controllers/CastHiding).
			player:SetAttribute("PlantedHere", if planted then true else nil)
			-- Rod in hand and a gentle idle while the meter is up; the cast carries on from it.
			if caster then
				caster:plant(planted)
			end
		end,
	})

	------------------------------------------------------------------------
	MainGuiLayout.OnCloseMenus(function(reason)
		if reason == "Booth" then
			powerMeter:closeForBooth()
			setBars(false)
		end
	end)

	-- Background music. Fades out once the power bar is up (the cast bed takes over)
	-- and stays out through the cast and the reveal.
	------------------------------------------------------------------------
	local MUSIC_OUT = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local MUSIC_IN = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local musicTrack = SoundService:FindFirstChild("Small Steps")
	local music: Sound? = if musicTrack and musicTrack:IsA("Sound") then musicTrack else nil
	local musicVolume = if music then music.Volume else 0.5
	local musicOn: boolean? = nil
	local musicTween: Tween? = nil

	if music then
		music.Volume = 0 -- fades up on the first beat, instead of starting at full volume
	end

	local function setMusic(on: boolean)
		if not music or on == musicOn then
			return
		end
		musicOn = on
		if musicTween then
			musicTween:Cancel()
			musicTween = nil
		end
		if on then
			music.Looped = true
			if not music.Playing then
				music:Play()
			end
			local inTween = TweenService:Create(music, MUSIC_IN, { Volume = musicVolume })
			musicTween = inTween
			inTween:Play()
		else
			local outTween = TweenService:Create(music, MUSIC_OUT, { Volume = 0 })
			musicTween = outTween
			outTween.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed and musicOn == false and music then
					music:Pause()
				end
			end)
			outTween:Play()
		end
	end

	-- Apply the saved music preference once Data is ready.
	task.spawn(function()
		local Data = require(ReplicatedStorage:WaitForChild("Data"))
		while picker.Parent do
			local value = Data.client.musicEnabled()
			if typeof(value) == "boolean" then
				picker:SetAttribute("MusicEnabled", value)
				break
			end
			task.wait(0.25)
		end
	end)

	RunService.Heartbeat:Connect(function()
		updateSigns()
		updateReveal() -- keeps counting through the bite and the cut to the bank
		local character, humanoid, root = getCharacterParts()
		local zone = character and FishingZones.GetZoneAt(root.Position)
		if not pendingCastId then
			powerMeter:hold(zone, humanoid, root, casting)
		end
		local musicAllowed = picker:GetAttribute("MusicEnabled") ~= false
		setMusic(musicAllowed and not casting and powerMeter.shown ~= true)
		local adminOpen = picker:GetAttribute("Open") == true
		if casting and adminOpen then
			picker:SetAttribute("Open", false)
			picker.Visible = false
			if adminIcon then
				adminIcon:deselect()
			end
		else
			picker.Visible = adminOpen
		end
		if adminIcon then
			local enabled = showAdminButton and not casting
			if adminIcon.isEnabled ~= enabled then
				adminIcon:setEnabled(enabled)
			end
		end

		-- The stage bar follows the bobber from the release until the swimming POV.
		if stageFollow then
			local pos = caster and caster:getBobberPosition()
			local info = pos and FishingStages.GetAt(pos)
			if info then
				showStage(info)
			end
			if pos then
				showLuck(pos)
			end
		else
			hideStage()
			hideLuck()
		end

		-- Once the cinematic is over, walking, jumping or leaving the zone puts the rod away.
		if caster and caster.state == "fishing" and not casting then
			if not zone or humanoid.MoveDirection.Magnitude > 0.1 or humanoid.FloorMaterial == Enum.Material.Air then
				reelIn()
			end
		end
	end)

	local function onCharacterAdded(character: Model)
		castId += 1
		pendingCastId = nil
		clearUnderwater()
		if cinematic then
			cinematic:Stop()
			cinematic = nil
		end
		if caster then
			caster:destroy()
		end
		casting = false
		player:SetAttribute("CastingHere", nil)
		player:SetAttribute("FishingNoticePhase", nil)
		stageFollow = false
		hideStage()
		hideReveal()
		savedMovement = nil
		setBars(false)
		BackpackGate.Show("fishing")
		fadeTo(1, 0.2)
		caster = FishingCast.new(character)
	end

	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		onCharacterAdded(player.Character)
	end

	do
		local returnToPlot = castRemote.Parent:WaitForChild("ReturnToPlot") :: RemoteEvent
		returnToPlot.OnClientEvent:Connect(function(id: number, arrival: CFrame)
			local camera = workspace.CurrentCamera
			if id ~= castId or not camera or camera.CameraType ~= Enum.CameraType.Custom then
				return
			end
			local focus = arrival.Position + Vector3.new(0, 2, 0)
			local eye = arrival:PointToWorldSpace(Vector3.new(0, 5, 12))
			camera.Focus = CFrame.new(focus)
			camera.CFrame = CFrame.lookAt(eye, focus)
		end)
	end

	-- CastAccepted starts the animation. CatchReady carries the result only after it is awarded.
	castRemote.OnClientEvent:Connect(function(action: string, castingPlayer: Player, data: any)
		if castingPlayer ~= player then
			return
		end
		if action == "MeterOpened" and typeof(data) == "table" then
			powerMeter:openMeter(data.id, data.startsAt, data.character, data.zone)
			return
		elseif action == "MeterTapResult" and typeof(data) == "table" then
			if powerMeter:resolveTap(data.id, data.power) then
				if data.claimedLuck then
					RainbowWorms.ShowCastLuck(gui, topBar, data.claimedLuck, true)
				elseif data.globalLuck then
					RainbowWorms.ShowCastLuck(gui, topBar, data.globalLuck)
				end
			end
			return
		elseif action == "CatchReady" and typeof(data) == "table" then
			local result = caster and caster.pendingTraits
			if result and data.requestId == castId and result.requestId == data.requestId then
				result.catch = data.catch
				result.isNew = data.isNew
				result.finalized = true
			end
			return
		end
		if not pendingCastId then
			return
		end
		if action == "CastAccepted" and typeof(data) == "table" and data.requestId == pendingCastId then
			pendingCastId = nil
			castRod(data)
		elseif action == "CastRejected" and data == pendingCastId then
			pendingCastId = nil
			player:SetAttribute("CastingHere", nil)
			powerMeter:restartMeter()
			setBars(false)
		end
	end)

end

function Shared.OnStart()
	Local.Start()
end

return Shared
