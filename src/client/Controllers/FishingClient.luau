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
	local FishingUnderwater = require(Scripts:WaitForChild("FishingUnderwater"))
	local FishingStages = require(Scripts:WaitForChild("FishingStages"))
	local BaitsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Baits"))
	local castRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CastRod")
	local BackpackGate = require(Scripts:WaitForChild("BackpackGate"))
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

	local function prettyName(id: string): string
		return FishingCreatures.DisplayName(id)
	end

	local adminIcon
	local picker = Instance.new("Frame")
	picker.Name = "Picker"
	picker.AnchorPoint = Vector2.new(0.5, 0.5)
	picker.Position = UDim2.fromScale(0.5, 0.5)
	picker.Size = UDim2.fromOffset(720, 640)
	picker.AutomaticSize = Enum.AutomaticSize.None
	picker.BackgroundColor3 = Color3.fromRGB(22, 28, 40)
	picker.BackgroundTransparency = 0
	picker.BorderSizePixel = 0
	picker.ClipsDescendants = true
	picker.Visible = false
	picker.ZIndex = 20
	picker.Parent = gui

	do
		local pickerCorner = Instance.new("UICorner")
		pickerCorner.CornerRadius = UDim.new(0, 16)
		pickerCorner.Parent = picker

		local pickerPad = Instance.new("UIPadding")
		pickerPad.PaddingTop = UDim.new(0, 0)
		pickerPad.PaddingBottom = UDim.new(0, 0)
		pickerPad.PaddingLeft = UDim.new(0, 0)
		pickerPad.PaddingRight = UDim.new(0, 0)
		pickerPad.Parent = picker

		local pickerList = Instance.new("UIListLayout")
		pickerList.Padding = UDim.new(0, 8)
		pickerList.SortOrder = Enum.SortOrder.LayoutOrder
		pickerList.Parent = picker
	end

	do
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(46, 56, 74)
		stroke.Thickness = 1
		stroke.Transparency = 0.15
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = picker
	end

	do
	local function makeLabel(text: string, order: number, color: Color3?)
		local label = Instance.new("TextLabel")
		label.Name = text
		label.BackgroundTransparency = 1
		label.Size = UDim2.new(1, 0, 0, 18)
		label.Font = Enum.Font.FredokaOne
		label.TextSize = 13
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextColor3 = color or Color3.fromRGB(154, 164, 176)
		label.Text = text
		label.LayoutOrder = order
		label.Parent = picker
	end

	local catchButtons: { [string]: TextButton } = {}

	local function styleChoice(button: TextButton, selected: boolean)
		button.BackgroundColor3 = Color3.fromRGB(30, 37, 51)
		local title = button:FindFirstChild("Title")
		if title and title:IsA("TextLabel") then
			title.TextColor3 = Color3.fromRGB(236, 240, 246)
		end
		local stroke = button:FindFirstChild("Pick")
		if stroke and stroke:IsA("UIStroke") then
			stroke.Color = if selected then Color3.fromRGB(47, 128, 237) else Color3.fromRGB(58, 70, 90)
			stroke.Thickness = if selected then 2 else 1
			stroke.Transparency = if selected then 0 else 0.35
		end
	end

	local function refreshChoices()
		for name, button in catchButtons do
			styleChoice(button, if name == "" then selectedCatch == nil else selectedCatch == name)
		end
	end


	makeLabel("ADMIN", 0, Color3.fromRGB(255, 208, 52))
	makeLabel("CATCH", 3)

	local catchList = Instance.new("ScrollingFrame")
	catchList.Name = "Catches"
	catchList.BackgroundTransparency = 1
	catchList.BorderSizePixel = 0
	catchList.Size = UDim2.new(1, 0, 0, 560)
	catchList.CanvasSize = UDim2.new()
	catchList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	catchList.ScrollBarThickness = 5
	catchList.ScrollBarImageColor3 = Color3.fromRGB(47, 128, 237)
	catchList.ScrollingDirection = Enum.ScrollingDirection.Y
	catchList.LayoutOrder = 4
	catchList.Parent = picker

	-- The list is split into one section per stage: a header, then a grid of that stage's catches.
	do
		local sections = Instance.new("UIListLayout")
		sections.FillDirection = Enum.FillDirection.Vertical
		sections.SortOrder = Enum.SortOrder.LayoutOrder
		sections.Padding = UDim.new(0, 8)
		sections.Parent = catchList
	end
	local catchGrids: { UIGridLayout } = {} -- one per section; placePicker sizes their cells

	local function addCatchButton(name: string?, label: string, order: number, parent: Instance)
		local button = Instance.new("TextButton")
		button.Name = name or "Default"
		button.Size = UDim2.fromScale(1, 1)
		button.BackgroundColor3 = Color3.fromRGB(30, 37, 51)
		button.BorderSizePixel = 0
		button.Text = ""
		button.AutoButtonColor = false
		button.ClipsDescendants = true
		button.LayoutOrder = order
		button.Parent = parent
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = button
		local stroke = Instance.new("UIStroke")
		stroke.Name = "Pick"
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = Color3.fromRGB(58, 70, 90)
		stroke.Thickness = 1
		stroke.Transparency = 0.35
		stroke.Parent = button

		if name and FishingCreatures.Template(name) then
			local viewport = Instance.new("ViewportFrame")
			viewport.Name = "Preview"
			viewport.BackgroundTransparency = 1
			viewport.Position = UDim2.fromOffset(6, 4)
			viewport.Size = UDim2.new(1, -12, 1, -30)
			viewport.Parent = button
			FishingCreatures.MountIcon(viewport, name) -- same picture as every other GUI
		else
			local mark = Instance.new("TextLabel")
			mark.BackgroundTransparency = 1
			mark.Size = UDim2.new(1, 0, 1, -36)
			mark.Font = Enum.Font.FredokaOne
			mark.TextSize = 28
			mark.TextColor3 = Color3.fromRGB(186, 196, 210)
			mark.Text = "Normal"
			mark.Parent = button
		end

		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.BackgroundTransparency = 1
		title.AnchorPoint = Vector2.new(0, 1)
		title.Position = UDim2.new(0, 0, 1, -8)
		title.Size = UDim2.new(1, 0, 0, 22)
		title.Font = Enum.Font.FredokaOne
		title.TextSize = 14
		title.TextXAlignment = Enum.TextXAlignment.Center
		title.TextTruncate = Enum.TextTruncate.AtEnd
		title.TextColor3 = Color3.fromRGB(236, 240, 246)
		title.Text = label
		title.ZIndex = 2
		title.Parent = button

		button.Activated:Connect(function()
			selectedCatch = name
			refreshChoices()
		end)
		catchButtons[name or ""] = button
	end

	do
		-- A section: an optional stage header, then a grid. `slot` orders sections in the list.
		local function addSection(title: string?, slot: number): Frame
			if title then
				local header = Instance.new("TextLabel")
				header.Name = title .. "Header"
				header.BackgroundTransparency = 1
				header.Size = UDim2.new(1, -8, 0, 28)
				header.Font = Enum.Font.FredokaOne
				header.TextSize = 16
				header.TextXAlignment = Enum.TextXAlignment.Left
				header.TextYAlignment = Enum.TextYAlignment.Bottom
				header.TextColor3 = Color3.fromRGB(244, 246, 250)
				header.Text = title
				header.LayoutOrder = slot * 2
				header.Parent = catchList
			end
			local grid = Instance.new("Frame")
			grid.Name = (title or "Default") .. "Grid"
			grid.BackgroundTransparency = 1
			grid.Size = UDim2.new(1, -8, 0, 0)
			grid.AutomaticSize = Enum.AutomaticSize.Y
			grid.LayoutOrder = slot * 2 + 1
			grid.Parent = catchList
			local layout = Instance.new("UIGridLayout")
			layout.FillDirection = Enum.FillDirection.Horizontal
			layout.FillDirectionMaxCells = 5
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.CellPadding = UDim2.fromOffset(8, 8)
			layout.CellSize = UDim2.new(0.2, -12, 0, 120)
			layout.Parent = grid
			table.insert(catchGrids, layout)
			return grid
		end

		addCatchButton(nil, "Default", 0, addSection(nil, 0))

		local entries = FishingCreatures.All()
		table.sort(entries, function(a, b)
			local sa, sb = a.Stage or math.huge, b.Stage or math.huge
			if sa ~= sb then
				return sa < sb
			end
			return (a.Order or 0) < (b.Order or 0)
		end)
		local stage, grid = false, nil
		for index, entry in entries do
			if entry.Stage ~= stage or not grid then
				stage = entry.Stage
				local slot = if typeof(stage) == "number" then stage else 999
				grid = addSection(FishingCreatures.StageName(stage), slot)
			end
			addCatchButton(entry.Id, entry.DisplayName, index, grid)
		end
	end
	refreshChoices()

	do
		local function placePicker()
			local camera = workspace.CurrentCamera
			if not camera then
				return
			end
			local vp = camera.ViewportSize
			local origin = gui.AbsolutePosition
			picker.AutomaticSize = Enum.AutomaticSize.None
			local width = math.clamp(vp.X - 140, 920, 1120)
			local height = math.clamp(vp.Y - 120, 700, 780)
			picker.Size = UDim2.fromOffset(width, height)
			picker.Position = UDim2.fromOffset(vp.X * 0.5 - origin.X, vp.Y * 0.5 - origin.Y)
			local row = math.clamp(math.floor((height - 370) / 3), 108, 150)
			for _, layout in catchGrids do
				layout.CellSize = UDim2.new(0.2, -12, 0, row)
			end
		end

		local applyingAdmin = false
		local function setOpen(open: boolean)
			if applyingAdmin then
				return
			end
			applyingAdmin = true
			if open then
				adminIcon:select()
			else
				adminIcon:deselect()
			end
			applyingAdmin = false
			picker:SetAttribute("Open", open)
			picker.Visible = open
			adminIcon:setLabel(if open then "Close" else "Admin")
		end

		adminIcon = Icon.new()
		adminIcon:setName("Admin")
		adminIcon:setLabel("Admin")
		adminIcon:setCaption("Admin")
		adminIcon:setLeft()
		adminIcon:setOrder(10)
		adminIcon:bindEvent("selected", function()
			setOpen(true)
		end)
		adminIcon:bindEvent("deselected", function()
			setOpen(false)
		end)

		local oldList = picker:FindFirstChildOfClass("UIListLayout")
		if oldList then
			oldList:Destroy()
		end
		picker:SetAttribute("Open", false)
		placePicker()
		local camera = workspace.CurrentCamera
		if camera then
			camera:GetPropertyChangedSignal("ViewportSize"):Connect(placePicker)
		end

		for _, leftover in { "ADMIN", "CATCH" } do
			local old = picker:FindFirstChild(leftover)
			if old and old:IsA("GuiObject") then
				old.Visible = false
			end
		end

		local function windowButton(text: string, right: number)
			local button = Instance.new("TextButton")
			button.AnchorPoint = Vector2.new(1, 0)
			button.Position = UDim2.new(1, right, 0, 16)
			button.Size = UDim2.fromOffset(36, 32)
			button.BackgroundTransparency = 1
			button.Font = Enum.Font.FredokaOne
			button.TextSize = 22
			button.TextColor3 = Color3.fromRGB(176, 186, 200)
			button.Text = text
			button.AutoButtonColor = false
			button.ZIndex = 24
			button.Parent = picker
			button.Activated:Connect(function()
				setOpen(false)
			end)
		end
		windowButton("-", -54)
		windowButton("x", -16)

		local gameTitle = Instance.new("TextLabel")
		gameTitle.BackgroundTransparency = 1
		gameTitle.Position = UDim2.fromOffset(22, 18)
		gameTitle.Size = UDim2.fromOffset(190, 26)
		gameTitle.Font = Enum.Font.FredokaOne
		gameTitle.TextSize = 18
		gameTitle.TextXAlignment = Enum.TextXAlignment.Left
		gameTitle.TextColor3 = Color3.fromRGB(244, 246, 250)
		gameTitle.Text = "Fishing Game"
		gameTitle.Parent = picker

		local subtitle = Instance.new("TextLabel")
		subtitle.BackgroundTransparency = 1
		subtitle.Position = UDim2.fromOffset(22, 44)
		subtitle.Size = UDim2.fromOffset(190, 18)
		subtitle.Font = Enum.Font.FredokaOne
		subtitle.TextSize = 14
		subtitle.TextXAlignment = Enum.TextXAlignment.Left
		subtitle.TextColor3 = Color3.fromRGB(154, 166, 184)
		subtitle.Text = "Admin Panel"
		subtitle.Parent = picker

		local heading = Instance.new("TextLabel")
		heading.BackgroundTransparency = 1
		heading.Position = UDim2.fromOffset(232, 88)
		heading.Size = UDim2.new(1, -260, 0, 40)
		heading.Font = Enum.Font.FredokaOne
		heading.TextSize = 28
		heading.TextXAlignment = Enum.TextXAlignment.Left
		heading.TextYAlignment = Enum.TextYAlignment.Center
		heading.TextColor3 = Color3.fromRGB(244, 246, 250)
		heading.Text = "Fishing"
		heading.Parent = picker

		local function frameCard(card: Frame)
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 12)
			corner.Parent = card
			local stroke = Instance.new("UIStroke")
			stroke.Color = Color3.fromRGB(52, 64, 84)
			stroke.Thickness = 1
			stroke.Transparency = 0.2
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Parent = card
		end

		local catchCard = Instance.new("Frame")
		catchCard.Name = "CatchCard"
		catchCard.BackgroundColor3 = Color3.fromRGB(27, 34, 48)
		catchCard.BorderSizePixel = 0
		catchCard.Position = UDim2.fromOffset(228, 142)
		catchCard.Size = UDim2.new(1, -252, 1, -166)
		catchCard.Parent = picker
		frameCard(catchCard)

		local catchTitle = Instance.new("TextLabel")
		catchTitle.BackgroundTransparency = 1
		catchTitle.Position = UDim2.fromOffset(18, 14)
		catchTitle.Size = UDim2.new(1, -36, 0, 28)
		catchTitle.Font = Enum.Font.FredokaOne
		catchTitle.TextSize = 18
		catchTitle.TextXAlignment = Enum.TextXAlignment.Left
		catchTitle.TextColor3 = Color3.fromRGB(244, 246, 250)
		catchTitle.Text = "Select Catch"
		catchTitle.Parent = catchCard

		catchList.Parent = catchCard
		catchList.Position = UDim2.fromOffset(16, 50)
		catchList.Size = UDim2.new(1, -24, 1, -64)


		-- Shared with the background-music heartbeat further down.
		picker:SetAttribute("MusicEnabled", true)

		local function setupAdminTabs()
			local Data = require(ReplicatedStorage:WaitForChild("Data"))
			local PlotsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Plots"))
			local TrainingZonesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("TrainingZones"))
			local remotes = ReplicatedStorage:WaitForChild("Remotes")
			local setTierRemote = remotes:WaitForChild("SetPlotTier")
			local setMusicRemote = remotes:WaitForChild("SetMusicEnabled")

			local active = Color3.fromRGB(47, 128, 237)
			local idleNav = Color3.fromRGB(27, 34, 48)

			local function makeNav(name: string, text: string, y: number): TextButton
				local button = Instance.new("TextButton")
				button.Name = name
				button.Position = UDim2.fromOffset(16, y)
				button.Size = UDim2.fromOffset(188, 44)
				button.BackgroundColor3 = idleNav
				button.BorderSizePixel = 0
				button.Font = Enum.Font.FredokaOne
				button.TextSize = 16
				button.TextColor3 = Color3.new(1, 1, 1)
				button.TextXAlignment = Enum.TextXAlignment.Left
				button.Text = text
				button.AutoButtonColor = false
				button.Parent = picker
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0, 8)
				corner.Parent = button
				local pad = Instance.new("UIPadding")
				pad.PaddingLeft = UDim.new(0, 18)
				pad.Parent = button
				return button
			end

			local navFishing = makeNav("NavFishing", "Fishing", 86)
			local navPlot = makeNav("NavPlot", "Plot", 138)
			local navSettings = makeNav("NavSettings", "Settings", 190)

			local plotPage = Instance.new("Frame")
			plotPage.Name = "PlotPage"
			plotPage.BackgroundTransparency = 1
			plotPage.Position = UDim2.fromOffset(228, 142)
			plotPage.Size = UDim2.new(1, -252, 1, -166)
			plotPage.Visible = false
			plotPage.Parent = picker

			local plotCard = Instance.new("Frame")
			plotCard.Name = "PlotCard"
			plotCard.BackgroundColor3 = Color3.fromRGB(27, 34, 48)
			plotCard.BorderSizePixel = 0
			plotCard.Size = UDim2.fromScale(1, 1)
			plotCard.Parent = plotPage
			frameCard(plotCard)

			local plotTitle = Instance.new("TextLabel")
			plotTitle.BackgroundTransparency = 1
			plotTitle.Position = UDim2.fromOffset(18, 14)
			plotTitle.Size = UDim2.new(1, -36, 0, 28)
			plotTitle.Font = Enum.Font.FredokaOne
			plotTitle.TextSize = 18
			plotTitle.TextXAlignment = Enum.TextXAlignment.Left
			plotTitle.TextColor3 = Color3.fromRGB(244, 246, 250)
			plotTitle.Text = "Plot Tier"
			plotTitle.Parent = plotCard

			local plotHint = Instance.new("TextLabel")
			plotHint.BackgroundTransparency = 1
			plotHint.Position = UDim2.fromOffset(18, 46)
			plotHint.Size = UDim2.new(1, -36, 0, 20)
			plotHint.Font = Enum.Font.FredokaOne
			plotHint.TextSize = 14
			plotHint.TextXAlignment = Enum.TextXAlignment.Left
			plotHint.TextColor3 = Color3.fromRGB(154, 166, 184)
			plotHint.Text = "Fence tier also raises pet capacity (10 / 12 / 14 / 16 / 18)."
			plotHint.Parent = plotCard

			local row = Instance.new("Frame")
			row.BackgroundTransparency = 1
			row.Position = UDim2.fromOffset(18, 84)
			row.Size = UDim2.new(1, -36, 0, 52)
			row.Parent = plotCard
			local rowLayout = Instance.new("UIListLayout")
			rowLayout.FillDirection = Enum.FillDirection.Horizontal
			rowLayout.Padding = UDim.new(0, 10)
			rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
			rowLayout.Parent = row

			local buttons = {}
			local selected = active
			local idle = Color3.fromRGB(36, 46, 64)

			local function currentTier(): number
				local value = Data.client.plotTier()
				if typeof(value) ~= "number" then
					return PlotsConfig.DefaultTier
				end
				return math.clamp(math.floor(value), 1, PlotsConfig.MaxTier)
			end

			local function paint()
				local tier = currentTier()
				for index, button in buttons do
					button.BackgroundColor3 = if index == tier then selected else idle
				end
			end

			for tier = 1, PlotsConfig.MaxTier do
				local button = Instance.new("TextButton")
				button.Name = "Tier" .. tier
				button.LayoutOrder = tier
				button.Size = UDim2.fromOffset(56, 52)
				button.BackgroundColor3 = idle
				button.BorderSizePixel = 0
				button.Font = Enum.Font.FredokaOne
				button.TextSize = 20
				button.TextColor3 = Color3.new(1, 1, 1)
				button.Text = tostring(tier)
				button.AutoButtonColor = false
				button.Parent = row
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0, 8)
				corner.Parent = button
				button.Activated:Connect(function()
					setTierRemote:FireServer(tier)
					for index, other in buttons do
						other.BackgroundColor3 = if index == tier then selected else idle
					end
				end)
				buttons[tier] = button
			end

			paint()
			task.spawn(function()
				while plotCard.Parent do
					paint()
					task.wait(0.35)
				end
			end)

			-- Training zone tier: its own upgrade, separate from the plot (fence) tier.
			local setZoneTierRemote = remotes:WaitForChild("SetZoneTier")

			local zoneTitle = plotTitle:Clone()
			zoneTitle.Position = UDim2.fromOffset(18, 156)
			zoneTitle.Text = "Training Zone Tier"
			zoneTitle.Parent = plotCard

			local zoneHint = plotHint:Clone()
			zoneHint.Position = UDim2.fromOffset(18, 188)
			zoneHint.Text = "Upgrades the training zone next to your plot."
			zoneHint.Parent = plotCard

			local zoneRow = Instance.new("Frame")
			zoneRow.BackgroundTransparency = 1
			zoneRow.Position = UDim2.fromOffset(18, 226)
			zoneRow.Size = UDim2.new(1, -36, 0, 52)
			zoneRow.Parent = plotCard
			rowLayout:Clone().Parent = zoneRow

			local zoneButtons = {}

			local function currentZoneTier(): number
				local value = Data.client.zoneTier()
				if typeof(value) ~= "number" then
					return TrainingZonesConfig.DefaultTier
				end
				return TrainingZonesConfig.ClampTier(value)
			end

			local function paintZone()
				local tier = currentZoneTier()
				for index, button in zoneButtons do
					button.BackgroundColor3 = if index == tier then selected else idle
				end
			end

			-- 0 = no zone (outline only).
			for tier = 0, TrainingZonesConfig.MaxTier do
				local button = (buttons[tier] or buttons[1]):Clone()
				button.Name = "ZoneTier" .. tier
				button.LayoutOrder = tier
				button.Text = tostring(tier)
				button.BackgroundColor3 = idle
				button.Parent = zoneRow
				button.Activated:Connect(function()
					setZoneTierRemote:FireServer(tier)
					for index, other in zoneButtons do
						other.BackgroundColor3 = if index == tier then selected else idle
					end
				end)
				zoneButtons[tier] = button
			end

			paintZone()
			task.spawn(function()
				while plotCard.Parent do
					paintZone()
					task.wait(0.35)
				end
			end)

			local settingsPage = Instance.new("Frame")
			settingsPage.Name = "SettingsPage"
			settingsPage.BackgroundTransparency = 1
			settingsPage.Position = UDim2.fromOffset(228, 142)
			settingsPage.Size = UDim2.new(1, -252, 1, -166)
			settingsPage.Visible = false
			settingsPage.Parent = picker

			local settingsCard = Instance.new("Frame")
			settingsCard.Name = "SettingsCard"
			settingsCard.BackgroundColor3 = Color3.fromRGB(27, 34, 48)
			settingsCard.BorderSizePixel = 0
			settingsCard.Size = UDim2.fromScale(1, 1)
			settingsCard.Parent = settingsPage
			frameCard(settingsCard)

			local settingsTitle = Instance.new("TextLabel")
			settingsTitle.BackgroundTransparency = 1
			settingsTitle.Position = UDim2.fromOffset(18, 14)
			settingsTitle.Size = UDim2.new(1, -36, 0, 28)
			settingsTitle.Font = Enum.Font.FredokaOne
			settingsTitle.TextSize = 18
			settingsTitle.TextXAlignment = Enum.TextXAlignment.Left
			settingsTitle.TextColor3 = Color3.fromRGB(244, 246, 250)
			settingsTitle.Text = "Audio"
			settingsTitle.Parent = settingsCard

			local musicRow = Instance.new("Frame")
			musicRow.Name = "MusicRow"
			musicRow.BackgroundColor3 = Color3.fromRGB(36, 46, 64)
			musicRow.BorderSizePixel = 0
			musicRow.Position = UDim2.fromOffset(18, 56)
			musicRow.Size = UDim2.new(1, -36, 0, 64)
			musicRow.Parent = settingsCard
			local musicRowCorner = Instance.new("UICorner")
			musicRowCorner.CornerRadius = UDim.new(0, 10)
			musicRowCorner.Parent = musicRow

			local musicLabel = Instance.new("TextLabel")
			musicLabel.BackgroundTransparency = 1
			musicLabel.Position = UDim2.fromOffset(18, 12)
			musicLabel.Size = UDim2.new(1, -120, 0, 24)
			musicLabel.Font = Enum.Font.FredokaOne
			musicLabel.TextSize = 16
			musicLabel.TextXAlignment = Enum.TextXAlignment.Left
			musicLabel.TextColor3 = Color3.fromRGB(244, 246, 250)
			musicLabel.Text = "Music"
			musicLabel.Parent = musicRow

			local musicHint = Instance.new("TextLabel")
			musicHint.BackgroundTransparency = 1
			musicHint.Position = UDim2.fromOffset(18, 34)
			musicHint.Size = UDim2.new(1, -120, 0, 18)
			musicHint.Font = Enum.Font.FredokaOne
			musicHint.TextSize = 13
			musicHint.TextXAlignment = Enum.TextXAlignment.Left
			musicHint.TextColor3 = Color3.fromRGB(154, 166, 184)
			musicHint.Text = "Background track while exploring"
			musicHint.Parent = musicRow

			local musicToggle = Instance.new("TextButton")
			musicToggle.Name = "MusicToggle"
			musicToggle.AnchorPoint = Vector2.new(1, 0.5)
			musicToggle.Position = UDim2.new(1, -16, 0.5, 0)
			musicToggle.Size = UDim2.fromOffset(72, 34)
			musicToggle.BorderSizePixel = 0
			musicToggle.Font = Enum.Font.FredokaOne
			musicToggle.TextSize = 14
			musicToggle.TextColor3 = Color3.new(1, 1, 1)
			musicToggle.AutoButtonColor = false
			musicToggle.Parent = musicRow
			local musicToggleCorner = Instance.new("UICorner")
			musicToggleCorner.CornerRadius = UDim.new(1, 0)
			musicToggleCorner.Parent = musicToggle

			local function musicIsOn(): boolean
				return picker:GetAttribute("MusicEnabled") ~= false
			end

			local function paintMusicToggle()
				local on = musicIsOn()
				musicToggle.BackgroundColor3 = if on then active else Color3.fromRGB(70, 78, 94)
				musicToggle.Text = if on then "On" else "Off"
			end

			local function setMusicEnabled(on: boolean)
				picker:SetAttribute("MusicPrefTouched", true)
				picker:SetAttribute("MusicEnabled", on)
				paintMusicToggle()
				setMusicRemote:FireServer(on)
			end

			musicToggle.Activated:Connect(function()
				setMusicEnabled(not musicIsOn())
			end)
			paintMusicToggle()
			picker:GetAttributeChangedSignal("MusicEnabled"):Connect(paintMusicToggle)

			local function showTab(tab: string)
				heading.Text = tab
				navFishing.BackgroundColor3 = if tab == "Fishing" then active else idleNav
				navPlot.BackgroundColor3 = if tab == "Plot" then active else idleNav
				navSettings.BackgroundColor3 = if tab == "Settings" then active else idleNav
				catchCard.Visible = tab == "Fishing"
				plotPage.Visible = tab == "Plot"
				settingsPage.Visible = tab == "Settings"
			end

			navFishing.Activated:Connect(function()
				showTab("Fishing")
			end)
			navPlot.Activated:Connect(function()
				showTab("Plot")
			end)
			navSettings.Activated:Connect(function()
				showTab("Settings")
			end)
			showTab("Fishing")
		end
		setupAdminTabs()




	end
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
	-- Luck multiplier: climbs from 1x at the dock to 50x at the end of the river
	-- as the bobber flies out. Shown above the stage banner for the same span.
	------------------------------------------------------------------------
	local LUCK_MIN = 1
	local LUCK_MAX = 50
	local LUCK_FULL_DISTANCE = 2700 -- studs from the cast origin for LUCK_MAX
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

	local luckTickSound: Sound? = nil
	local lastLuckTick = 0

	local function luckPitch(luck: number): number
		local t = math.clamp((luck - LUCK_MIN) / (LUCK_MAX - LUCK_MIN), 0, 1)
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
		local t = math.clamp(flat / LUCK_FULL_DISTANCE, 0, 1)
		return LUCK_MIN + (LUCK_MAX - LUCK_MIN) * t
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
	local castId = 0 -- bumps on every cast / respawn so stale timers do nothing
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
	local beginReveal: (creatureName: string, landAt: number, hideName: boolean?) -> ()
	local updateReveal: () -> ()
	local landReveal: () -> ()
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
					returnRemote:FireServer("Teleport")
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

	local function formatOdds(odds: number): string
		local digits = string.format("%d", odds)
		local withCommas = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
		return `1 in {withCommas}`
	end

	local function oddsColor(odds: number): Color3
		if odds >= 1000000 then
			return Color3.fromRGB(255, 55, 90)
		elseif odds >= 1000 then
			return Color3.fromRGB(255, 90, 70)
		elseif odds >= 60 then
			return Color3.fromRGB(255, 196, 72)
		elseif odds >= 25 then
			return Color3.fromRGB(196, 128, 255)
		elseif odds >= 12 then
			return Color3.fromRGB(90, 186, 255)
		elseif odds >= 7 then
			return Color3.fromRGB(126, 236, 72)
		end
		return Color3.fromRGB(255, 255, 255)
	end

	local function revealSoundName(odds: number): string
		if odds >= 60 then
			return "RevealLegendary"
		elseif odds >= 25 then
			return "RevealEpic"
		elseif odds >= 12 then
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
	revealList.Padding = UDim.new(0, 0)
	revealList.Parent = revealCard

	local revealScale = Instance.new("UIScale")
	revealScale.Scale = 1
	revealScale.Parent = revealCard

	local revealMin = Instance.new("UISizeConstraint")
	revealMin.MinSize = Vector2.new(340, 0)
	revealMin.Parent = revealCard

	local function revealLabel(order: number, textSize: number, thickness: number): TextLabel
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.fromOffset(0, textSize + 8)
		label.Font = Enum.Font.FredokaOne
		label.TextSize = textSize
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.LayoutOrder = order
		label.ZIndex = 17
		label.Parent = revealCard
		local stroke = Instance.new("UIStroke")
		stroke.Name = "Outline"
		stroke.Color = Color3.new(0, 0, 0)
		stroke.Thickness = thickness
		stroke.Parent = label
		return label
	end

	local revealOdds = revealLabel(1, 64, 5)
	local revealOddsScale = Instance.new("UIScale")
	revealOddsScale.Parent = revealOdds
	local revealName = revealLabel(2, 40, 4)
	-- Rarity tag ("RARE!"), popped in above the odds when they land on Uncommon or better.
	local revealRarity = revealLabel(0, 36, 4)
	revealRarity.Visible = false
	-- Money per second ("$7.5K/s"), popped in under the name with the reveal.
	local revealMoney = revealLabel(3, 36, 4)
	revealMoney.Visible = false
	local revealNameScale = Instance.new("UIScale")
	revealNameScale.Parent = revealName
	local revealMoneyScale = Instance.new("UIScale")
	revealMoneyScale.Parent = revealMoney

	-- "Tap to continue" under everything once the catch is revealed; a tap ends the reveal.
	local revealContinue = revealLabel(4, 22, 2.5)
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
	local RARITY_NAMES = { [1] = "UNCOMMON", [2] = "RARE!", [3] = "EPIC!", [4] = "LEGENDARY!", [5] = "MYTHIC!", [6] = "GODLY!!!" }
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
	revealShine.Position = UDim2.fromOffset(0, -62)
	revealShine.Size = UDim2.fromOffset(0, 0)
	revealShine.BackgroundColor3 = Color3.new(1, 1, 1)
	revealShine.BackgroundTransparency = 1
	revealShine.BorderSizePixel = 0
	revealShine.Visible = false
	revealShine.ZIndex = 13 -- behind the card (14)
	revealShine.Parent = revealHolder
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

	local function burstShine(color: Color3, tier: number)
		revealShine.BackgroundColor3 = color
		revealShine.Size = UDim2.fromOffset(240, 40)
		revealShine.BackgroundTransparency = 0.15
		revealShine.Visible = true
		local duration = 0.55 + 0.1 * tier
		local tween = TweenService:Create(revealShine, TweenInfo.new(duration, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(820 + 160 * tier, 150 + 20 * tier),
			BackgroundTransparency = 1,
		})
		tween.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				revealShine.Visible = false
			end
		end)
		tween:Play()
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
		for _, label in { revealName, revealOdds, revealRarity, revealMoney, revealContinue, newBadge.Text } do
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

	-- This cast's count: the rungs it climbs and when (FishingRevealLadder), how far up it
	-- is, and the highest rarity tier it has crossed so far.
	local revealLadder = { values = { 1 }, times = { 0 }, start = 0, finish = 0, span = 0, index = 1, tier = 0 }

	-- Rises with the count. A huge catch rises harder, so it runs away before the slam.
	local function revealPitch(_odds: number): number
		local t = math.clamp((os.clock() - revealStarted) / math.max(revealLadder.finish, 0.05), 0, 1)
		if revealTarget >= 1000 then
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
		local template = FISHING_SOUNDS:FindFirstChild(revealSoundName(odds))
		if not template or not template:IsA("Sound") then
			return
		end
		local sound = template:Clone()
		if odds >= 1000000 then
			sound.Volume = 1
			sound.PlaybackSpeed = 0.86
		elseif odds >= 1000 then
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

	local function oddsTier(odds: number): number
		if odds >= 1000000 then
			return 6
		elseif odds >= 1000 then
			return 5
		elseif odds >= 60 then
			return 4
		elseif odds >= 25 then
			return 3
		elseif odds >= 12 then
			return 2
		elseif odds >= 7 then
			return 1
		end
		return 0
	end

	local function revealPillColor(odds: number): Color3
		if odds < 7 then
			return REVEAL_PILL_BASE
		end
		return REVEAL_PILL_BASE:Lerp(oddsColor(odds), 0.55)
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

	-- The odds have landed: slam the card in and hit the screen, harder for rarer catches.
	local function slamReveal(color: Color3, tier: number)
		revealPulseToken += 1
		local token = revealPulseToken
		revealPulsing = true
		revealOdds.TextColor3 = color

		local rarity = RARITY_NAMES[tier]
		if rarity then
			revealRarity.Text = rarity
			revealRarity.TextColor3 = color
			revealRarity.Visible = true
			revealRarityScale.Scale = 0.2
			TweenService:Create(revealRarityScale, REVEAL_RARITY_POP, { Scale = 1 }):Play()
		end

		revealScale.Scale = if tier >= 5 then 1.9 + 0.16 * (tier - 4) else 1.4 + 0.12 * tier
		if tier >= 5 then
			revealOddsScale.Scale = 1.55
			TweenService:Create(revealOddsScale, REVEAL_SLAM, { Scale = 1.18 }):Play()
		else
			revealOddsScale.Scale = 1
		end
		local slam = TweenService:Create(revealScale, REVEAL_SLAM, { Scale = 1 })
		slam.Completed:Once(function(state)
			if token == revealPulseToken and state == Enum.PlaybackState.Completed then
				revealPulsing = false
			end
		end)
		slam:Play()

		burstShine(color, tier)
		local strength = math.min(0.5 + 0.08 * tier, 0.8)
		local flashTime = 0.55 + 0.1 * tier
		local shake = 0.08 + 0.06 * tier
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

	local function renderName()
		local parts = table.create(#nameChars)
		for i, char in nameChars do
			if char == " " then
				parts[i] = "  "
			else
				parts[i] = if nameShown[i] then char else NAME_BLANK
			end
		end
		revealName.Text = table.concat(parts)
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

	-- "$7.5K/s": K / M / B with one decimal, dropping a trailing ".0".
	local function formatMoney(amount: number): string
		local units = { { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }
		for _, unit in units do
			if amount >= unit[1] then
				local text = string.format("%.1f", math.floor(amount / unit[1] * 10) / 10):gsub("%.0$", "")
				return `${text}{unit[2]}/s`
			end
		end
		local text = string.format("%.1f", amount):gsub("%.0$", "")
		return `${text}/s`
	end

	local revealMoneyAmount = 0
	local revealIsNew = false
	local revealLandedAt = 0

	-- Never caught before? Unknown (still loading) counts as not new, so it never lies.
	local function isFirstCatch(creatureId: string): boolean
		if Data.client.firstJoined() == 0 then
			return false
		end
		local id = FishingCreatures.BaseId(creatureId) -- the index is per creature, not per variant
		if not id then
			return false
		end
		return Data.client.index[id]() ~= true
	end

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
		if not revealPulsing then
			-- White until the count crosses Uncommon, then the colour of the tier it's in.
			revealOdds.TextColor3 = if revealLadder.tier > 0 then oddsColor(odds) else REVEAL_COUNT_COLOR
		end
		if changed and revealShown and not silent then
			playRevealTick(odds)
		end
	end

	-- `instant` clears everything at once (the reveal is over); otherwise it fades out.
	function hideReveal(instant: boolean?)
		if not revealShown then
			return
		end
		revealShown = false
		revealLanded = true
		revealPulseToken += 1
		revealPulsing = false
		if revealFadeTween then
			revealFadeTween:Cancel()
		end
		if instant then
			revealFadeTween = nil
			revealFade.Value = 1
			applyRevealFade(1)
			revealCard.Visible = false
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
	-- `hideName`: machine hauls keep the name hidden until the catch lands.
	function beginReveal(creatureName: string, landAt: number, hideName: boolean?)
		revealCard:SetAttribute("Climb", landAt)
		local ladder = FishingCreatures.RevealLadder(creatureName, landAt)
		revealLadder.values, revealLadder.times = ladder.values, ladder.times
		revealLadder.start, revealLadder.finish, revealLadder.span = ladder.start, ladder.finish, ladder.span
		revealLadder.index, revealLadder.tier = 1, 0
		revealTarget = math.max(1, FishingCreatures.Odds(creatureName))
		revealRealName = string.upper(prettyName(creatureName))
		revealMoneyAmount = FishingCreatures.MoneyPerSecond(creatureName)
		revealMoney.Visible = false
		revealIsNew = isFirstCatch(creatureName)
		newBadge.Visible = false
		revealContinue.Visible = false
		revealSkip = false
		revealNameScale.Scale = 1
		-- Helicopter or crane: only the counter until the creature is fully lifted.
		revealName.Visible = not hideName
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
		-- Climbs every frame from 1 toward the real odds, slow at first and rushing at the
		-- end. It stops one short of the answer; landReveal shows that.
		local ladder = revealLadder
		local top = math.max(1, revealTarget - 1)
		local finish = math.max(ladder.finish, 0.05)
		local t = math.clamp(elapsed / finish, 0, 1)
		local odds = if top <= 1 then 1 else math.clamp(math.floor(top ^ t + 1e-4), 1, top)
		if odds == revealShownOdds then
			return
		end
		local tier = oddsTier(odds)
		if tier > ladder.tier then
			-- Crossed into a new tier mid-count: its word and colour pop in above the odds,
			-- with a chime, a light flash and a nudge of the camera, each a little bigger.
			ladder.tier = tier
			local color = oddsColor(odds)
			revealRarity.Text = RARITY_NAMES[tier] or ""
			revealRarity.TextColor3 = color
			revealRarity.Visible = true
			revealRarityScale.Scale = 1.7
			TweenService:Create(revealRarityScale, REVEAL_RARITY_POP, { Scale = 1 }):Play()
			revealOddsScale.Scale = 1.25
			TweenService:Create(revealOddsScale, REVEAL_RARITY_POP, { Scale = 1 }):Play()
			setRevealPill(odds, true)
			flashScreen(color, 0.1 + 0.035 * tier, 0.3)
			punchCamera(0.04 + 0.03 * tier, 0, 0.22 + 0.03 * tier)
			local pulse = FISHING_SOUNDS:FindFirstChild("LuckPulse")
			if pulse and pulse:IsA("Sound") then
				local sound = pulse:Clone()
				sound.PlaybackSpeed = 0.95 + 0.12 * tier
				sound.Parent = SoundService
				sound.Ended:Once(function()
					sound:Destroy()
				end)
				sound:Play()
			end
		end
		writeReveal(odds)
	end

	-- The catch is shown: land on the real odds and name, with the full hit. Once per cast.
	function landReveal()
		if not revealShown or revealLanded then
			return
		end
		revealLanded = true
		revealShownOdds = revealTarget
		revealOdds.Text = formatOdds(revealTarget)
		local color = oddsColor(revealTarget)
		revealName.Visible = true
		finishName(color)
		if revealMoneyAmount > 0 then
			revealMoney.Text = formatMoney(revealMoneyAmount)
			revealMoney.TextColor3 = color
			revealMoney.Visible = true
			revealMoneyScale.Scale = 0.2
			TweenService:Create(revealMoneyScale, REVEAL_RARITY_POP, { Scale = 1 }):Play()
		end
		slamReveal(color, oddsTier(revealTarget))
		revealLandedAt = os.clock()
		if revealIsNew then
			popNewBadge()
		end
		showContinue()
		setRevealPill(revealTarget, true)
		playRevealSound(revealTarget)
	end

	end
	setupReveal()

	-- After the bobber lands: cut under the water to a creature swimming up to it, seen
	-- through its eyes; it bites, and we cut back to the bank as the player hauls it out
	-- on the rod. Yields; every wait re-checks the cast is still current.
	local function playCatch(id: number, thisCaster, target: Vector3)
		-- The equipped bait (mirrored on the character by the Baits service) sets the luck.
		local character = Players.LocalPlayer.Character
		local luck = BaitsConfig.LuckOf(character and character:GetAttribute("Bait"))
		local creature = if selectedCatch and FishingCreatures.Exists(selectedCatch) then selectedCatch else FishingCreatures.Pick(luck, thisCaster.castStage)
		-- The server's mutation + size roll for this catch (sent when the cast was accepted)
		-- makes it a variant key: the reveal, the hooked creature and the haul all show it.
		if creature then
			creature = FishingCreatures.WithTraits(creature, thisCaster.pendingTraits)
		end
		if not creature or id ~= castId or not cinematic or thisCaster.state ~= "fishing" then
			endCinematic(id)
			return
		end
		-- Tell the server what bit now, so a death / reset before the catch still gives it.
		castRemote:FireServer("Hook", creature)
		thisCaster.lastCatch = creature -- equipped once the player is back on their plot
		local camera = workspace.CurrentCamera
		local function current()
			return id == castId and cinematic ~= nil
		end

		-- Cut 1: under the water, through the creature's eyes as it swims up to the bobber.
		-- The letterbox only frames the opening cast, so it stays off for the swim and the haul-out.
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
		beginReveal(creature, POV_TIME + DIP_IN_TIME + (liftEnd or haul.breachAt), liftEnd ~= nil)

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
		thisCaster:catch(creature)
		local landAt = if liftEnd then liftEnd else haul.breachAt
		task.delay(landAt + REVEAL_LAND_FALLBACK, function()
			if current() then
				landReveal() -- no-op if the lift or the breach already landed it
			end
		end)
		castRemote:FireServer("Catch", creature)
		cinematic:CatchShot(function()
			return thisCaster:getCatchPoints()
		end)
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
	local function castRod(_bonus: number?, _rating: any?, distance: number?)
		if casting then
			return
		end
		local character, humanoid, root = getCharacterParts()
		if not character then
			return
		end
		local zone = FishingZones.GetZoneAt(root.Position)
		if not zone then
			return
		end

		castId += 1
		local id = castId
		casting = true
		humanoid:UnequipTools()
		BackpackGate.Hide("fishing")
		setBars(true)

		-- Wherever they clicked, stand in the middle of the zone on the edge facing the water.
		distance = math.max(1, if typeof(distance) == "number" then distance else 1)
		local hip = humanoid.HipHeight + root.Size.Y / 2
		local frame = FishingZones.GetCastStand(zone, hip)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.CFrame = frame
		lockMovement(humanoid, true)
		local target = FishingZones.GetCastTarget(zone, root.Position, { character }, distance)
		preloadRoute(id, root.Position, target) -- load the route from here outward, ahead of the bobber
		beginLuck(root.Position)

		-- Start the cast right away (the rod is drawn while the screen dips), then cut to the
		-- cinematic camera at the darkest point. Camera and body share the click as time zero.
		if not caster or caster.character ~= character then
			caster = FishingCast.new(character)
		end
		local thisCaster = caster
		-- Only creatures from the stage the bobber lands in can bite.
		thisCaster.castStage = FishingCreatures.StageAt(distance)
		local clickTime = os.clock()
		castRemote:FireServer("Cast", target)
		thisCaster:cast(target, {
			onPhase = function(phase)
				if id ~= castId or not cinematic then
					return
				end
				if phase == "release" then
					-- Rod's cast: bars slide away (top up, bottom down) as the camera follows
					-- the bobber out over the water. The stage bar comes up with it.
					stageFollow = true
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
		cinematic:PlayPath(clickTime)
		fadeTo(1, DIP_OUT_TIME)
	end

	-- Power meter: plants the player on the zone; a tap rates the throw (letterbox bars
	-- slide in with the hit) and then casts (base power + the meter's bonus = distance).
	local powerMeter = require(Scripts:WaitForChild("FishingPower")).new({
		onThrow = castRod,
		lockMovement = lockMovement,
		onReveal = function(power: number)
			setBars(true)
			-- The power bar is done: from here a death / reset still gets the catch (the cast
			-- itself is only sent once the rating has shown).
			castRemote:FireServer("Tap", power)
		end,
	})

	------------------------------------------------------------------------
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

	-- Prefer saved setting once Data is ready (skip if the player already toggled).
	task.spawn(function()
		local Data = require(ReplicatedStorage:WaitForChild("Data"))
		while picker.Parent do
			if picker:GetAttribute("MusicPrefTouched") == true then
				break
			end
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
		powerMeter:hold(zone, humanoid, root, casting)
		local musicAllowed = picker:GetAttribute("MusicEnabled") ~= false
		setMusic(musicAllowed and not casting and powerMeter.shown ~= true)
		local adminOpen = picker:GetAttribute("Open") == true
		if casting and adminOpen then
			picker:SetAttribute("Open", false)
			picker.Visible = false
			if adminIcon then
				adminIcon:deselect()
				adminIcon:setLabel("Admin")
			end
		else
			picker.Visible = adminOpen
		end
		if adminIcon then
			adminIcon:setEnabled(not casting)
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
		clearUnderwater()
		if cinematic then
			cinematic:Stop()
			cinematic = nil
		end
		if caster then
			caster:destroy()
		end
		casting = false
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

	------------------------------------------------------------------------
	-- Other players' casts (no camera, just the animation)
	------------------------------------------------------------------------
	local others = {} -- [character] = FishingCast

	castRemote.OnClientEvent:Connect(function(action: string, castingPlayer: Player, data: any)
		if action == "Traits" then
			-- Our own next catch's mutation + size (see FishingServer); kept on the caster.
			if castingPlayer == player and caster and typeof(data) == "table" then
				caster.pendingTraits = data
			end
			return
		end
		if castingPlayer == player then
			return
		end
		local character = castingPlayer and castingPlayer.Character
		if not character then
			return
		end
		local other = others[character]
		if not other then
			other = FishingCast.new(character)
			others[character] = other
			character.AncestryChanged:Connect(function()
				if not character:IsDescendantOf(game) then
					other:destroy()
					others[character] = nil
				end
			end)
		end
		if action == "Cast" and typeof(data) == "Vector3" then
			other:cast(data)
		elseif action == "Catch" and typeof(data) == "string" and FishingCreatures.Exists(data) then
			other:catch(data)
		elseif action == "Reel" then
			other:reel()
		end
	end)

end

function Shared.OnStart()
	Local.Start()
end

return Shared
