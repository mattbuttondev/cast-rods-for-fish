--[[
	Settings (client)
	The settings menu (MainGui.MainFrame.SettingsFrame), opened by the gear icon on the topbar
	(left of the Inventory / backpack icon) and closed by the gear again or the header X.

	Rows are found by their Label text:
		Music            slider: volume of the Music sound group (0..100%)
		SFX              slider: volume of the SFX sound group
		View Other Pets  toggle: draw other players' plot pets
		View Your Pets   toggle: draw your own plot pets
		Prevent Player Hooks   toggle: protect yourself from other players' hooks
		Show Admin Button   owner toggle: show the Admin icon in the top bar
		Show Owner Title          owner toggle: show Owner above the avatar

	Preferences are saved over Remotes.SetSetting; sliders save when the drag ends.

	Sounds: every Sound is put in the "Music" or "SFX" SoundGroup (SoundService) as it appears,
	unless it already has a group. Music is the tracks named in MUSIC below; everything else is SFX.

	Hidden pets are only hidden on this client: their parts and decals are made invisible
	(LocalTransparencyModifier), their highlights, billboards and effects switched off, and the
	owner's name / income label (PlayerGui.PlotPetLabel_<PetId>) disabled.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Admin = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Admin"))
local Titles = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Titles"))
local BackpackGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("BackpackGate"))
local MainGuiLayout = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MainGuiLayout"))
local MenuMovement = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MenuMovement"))

local SatchelRoot = ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Satchel"):WaitForChild("SatchelLoader"):WaitForChild("Satchel")
local Icon = require(SatchelRoot:WaitForChild("Packages"):WaitForChild("topbarplus"))

local GEAR_IMAGE = "rbxasset://textures/ui/Settings/MenuBarIcons/GameSettingsTab.png"
local ICON_ORDER = -2 -- Satchel's Inventory icon is -1

-- Sounds that are music (by name); the cast bed is the playing copy of "Running Faster C".
local MUSIC = {
	["Small Steps"] = true,
	["Running Faster C"] = true,
	CastBed = true,
}

-- Switch art from the authored pet toggle rows.
local SWITCH_ON = "rbxassetid://104887079659211"
local SWITCH_OFF = "rbxassetid://113720305759988"
local HANDLE_ON = { anchor = Vector2.new(1, 0.5), x = 0.935672522 }
local HANDLE_OFF = { anchor = Vector2.new(0, 0.5), x = 0.0643274859 }
local SWITCH_TWEEN = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local HIT_SLACK = 10 -- px of slack around slider bars / handles for fingers

type Slider = {
	key: string,
	group: SoundGroup,
	bar: GuiObject,
	handle: GuiObject,
	progress: GuiObject,
	value: TextLabel,
	current: number,
}

type Toggle = {
	key: string,
	switch: ImageButton,
	handle: GuiObject,
	label: TextLabel?,
	current: boolean,
}

local remote: RemoteEvent
local mainGui: ScreenGui
local frame: GuiObject
local gearIcon: any = nil
local isOpen = false
local applyingIcon = false
local hudHold = MainGuiLayout.NewHudHold()
local heldGuis: { [ScreenGui]: boolean } = {}

local sliders: { Slider } = {}
local toggles: { Toggle } = {}
local drag: { slider: Slider, input: InputObject, watch: RBXScriptConnection? }? = nil

local musicGroup: SoundGroup
local sfxGroup: SoundGroup

local settings = {
	musicVolume = 1,
	sfxVolume = 1,
	showOtherPets = true,
	showOwnPets = true,
	preventPlayerHooks = false,
	showAdminButton = true,
	showOwnerTitle = true,
}

------------------------------------------------------------------------
-- Data
------------------------------------------------------------------------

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

-- Pulls saved values into `settings`. Returns true once data has loaded.
function Local.Pull(): boolean
	local loaded = false
	for key, default in settings do
		local value = Local.Read(key)
		if typeof(value) == typeof(default) then
			settings[key] = value
			loaded = true
		end
	end
	return loaded
end

function Local.Save(key: string)
	if remote then
		remote:FireServer(key, settings[key])
	end
end

------------------------------------------------------------------------
-- Sound groups
------------------------------------------------------------------------

function Local.Group(name: string): SoundGroup
	local existing = SoundService:FindFirstChild(name)
	if existing and existing:IsA("SoundGroup") then
		return existing
	end
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = 1
	group.Parent = SoundService
	return group
end

function Local.Sort(sound: Instance)
	if not sound:IsA("Sound") or sound.SoundGroup ~= nil then
		return
	end
	sound.SoundGroup = if MUSIC[sound.Name] then musicGroup else sfxGroup
end

function Local.WatchSounds(root: Instance)
	for _, descendant in root:GetDescendants() do
		Local.Sort(descendant)
	end
	root.DescendantAdded:Connect(Local.Sort)
end

function Local.ApplyVolumes()
	musicGroup.Volume = settings.musicVolume
	sfxGroup.Volume = settings.sfxVolume
end

------------------------------------------------------------------------
-- Pet visibility
------------------------------------------------------------------------

local hiddenPets: { [Model]: { watch: RBXScriptConnection, saved: { [Instance]: boolean } } } = {}

function Local.PetHidden(model: Model): boolean
	local owner = model:GetAttribute("OwnerUserId")
	local mine = owner ~= nil and owner == Players.LocalPlayer.UserId
	if mine then
		return not settings.showOwnPets
	end
	return not settings.showOtherPets
end

function Local.PetLabel(model: Model): BillboardGui?
	local petId = model:GetAttribute("PetId")
	local playerGui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local label = petId and playerGui and playerGui:FindFirstChild("PlotPetLabel_" .. tostring(petId))
	return if label and label:IsA("BillboardGui") then label else nil
end

local function hasEnabled(inst: Instance): boolean
	return inst:IsA("Highlight")
		or inst:IsA("BillboardGui")
		or inst:IsA("SurfaceGui")
		or inst:IsA("ParticleEmitter")
		or inst:IsA("Trail")
		or inst:IsA("Beam")
		or inst:IsA("Light")
end

-- Hides (or shows) one instance of a hidden pet, remembering what it was switched to.
function Local.SetPartHidden(inst: Instance, hidden: boolean, saved: { [Instance]: boolean })
	if inst:IsA("BasePart") or inst:IsA("Decal") then
		(inst :: any).LocalTransparencyModifier = if hidden then 1 else 0
	elseif hasEnabled(inst) then
		local target = inst :: any
		if hidden then
			if saved[inst] == nil then
				saved[inst] = target.Enabled
			end
			target.Enabled = false
		elseif saved[inst] ~= nil then
			target.Enabled = saved[inst]
			saved[inst] = nil
		end
	end
end

function Local.ApplyPet(model: Model)
	local hidden = Local.PetHidden(model)
	local entry = hiddenPets[model]
	if hidden and not entry then
		local saved = {}
		entry = {
			saved = saved,
			watch = model.DescendantAdded:Connect(function(descendant)
				Local.SetPartHidden(descendant, true, saved)
			end),
		}
		hiddenPets[model] = entry
		for _, descendant in model:GetDescendants() do
			Local.SetPartHidden(descendant, true, saved)
		end
	elseif not hidden and entry then
		hiddenPets[model] = nil
		entry.watch:Disconnect()
		for _, descendant in model:GetDescendants() do
			Local.SetPartHidden(descendant, false, entry.saved)
		end
	end
	local label = Local.PetLabel(model)
	if label then
		label.Enabled = not hidden
	end
end

function Local.EachPet(callback: (Model) -> ())
	local world = Workspace:FindFirstChild("World")
	local lobby = world and world:FindFirstChild("Lobby")
	local plots = lobby and lobby:FindFirstChild("Plots")
	if not plots then
		return
	end
	for _, plot in plots:GetChildren() do
		local placed = plot:FindFirstChild("PlacedPets")
		if placed then
			for _, model in placed:GetChildren() do
				if model:IsA("Model") then
					callback(model)
				end
			end
		end
	end
end

function Local.ApplyPets()
	for model in hiddenPets do
		if not model:IsDescendantOf(Workspace) then
			hiddenPets[model].watch:Disconnect()
			hiddenPets[model] = nil
		end
	end
	Local.EachPet(Local.ApplyPet)
end

-- New pets (and their labels) can turn up at any time; re-check a few times a second.
function Local.WatchPets()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	playerGui.ChildAdded:Connect(function(child)
		if child:IsA("BillboardGui") and string.sub(child.Name, 1, 13) == "PlotPetLabel_" then
			task.defer(Local.ApplyPets)
		end
	end)
	task.spawn(function()
		while true do
			Local.ApplyPets()
			task.wait(0.5)
		end
	end)
end

------------------------------------------------------------------------
-- Sliders
------------------------------------------------------------------------

function Local.RenderSlider(slider: Slider)
	local value = math.clamp(slider.current, 0, 1)
	slider.progress.Size = UDim2.new(value, 0, slider.progress.Size.Y.Scale, slider.progress.Size.Y.Offset)
	slider.handle.Position = UDim2.new(value, 0, slider.handle.Position.Y.Scale, slider.handle.Position.Y.Offset)
	slider.value.Text = `{math.floor(value * 100 + 0.5)}%`
end

function Local.SetSliderFromX(slider: Slider, x: number)
	local left = slider.bar.AbsolutePosition.X
	local width = slider.bar.AbsoluteSize.X
	local value = if width > 0 then math.clamp((x - left) / width, 0, 1) else slider.current
	value = math.floor(value * 100 + 0.5) / 100
	slider.current = value
	settings[slider.key] = value
	slider.group.Volume = value
	Local.RenderSlider(slider)
end

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function inside(object: GuiObject, position: Vector3): boolean
	local at, size = object.AbsolutePosition, object.AbsoluteSize
	return position.X >= at.X - HIT_SLACK
		and position.X <= at.X + size.X + HIT_SLACK
		and position.Y >= at.Y - HIT_SLACK
		and position.Y <= at.Y + size.Y + HIT_SLACK
end

function Local.EndDrag()
	local current = drag
	if not current then
		return
	end
	drag = nil
	if current.watch then
		current.watch:Disconnect()
	end
	Local.Save(current.slider.key)
end

-- Presses come from UserInputService with a hit test (GuiObject.InputBegan hands touch a
-- different InputObject than UserInputService then updates; see PowerSlider).
function Local.BeginDrag(input: InputObject)
	if drag or not isOpen or not isPress(input) then
		return
	end
	for _, slider in sliders do
		if slider.bar.Visible and (inside(slider.handle, input.Position) or inside(slider.bar, input.Position)) then
			local current = { slider = slider, input = input, watch = nil :: RBXScriptConnection? }
			drag = current
			if input.UserInputType == Enum.UserInputType.Touch then
				current.watch = input.Changed:Connect(function(property)
					if drag ~= current then
						return
					end
					if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
						Local.EndDrag()
					elseif property == "Position" then
						Local.SetSliderFromX(slider, input.Position.X)
					end
				end)
			end
			Local.SetSliderFromX(slider, input.Position.X)
			return
		end
	end
end

------------------------------------------------------------------------
-- Toggles
------------------------------------------------------------------------

function Local.RenderToggle(toggle: Toggle, instant: boolean?)
	local on = toggle.current
	local look = if on then HANDLE_ON else HANDLE_OFF
	toggle.switch.Image = if on then SWITCH_ON else SWITCH_OFF
	if toggle.label then
		toggle.label.Text = if on then "ON" else "OFF"
	end
	local goal = {
		AnchorPoint = look.anchor,
		Position = UDim2.new(look.x, 0, toggle.handle.Position.Y.Scale, toggle.handle.Position.Y.Offset),
	}
	if instant then
		toggle.handle.AnchorPoint = goal.AnchorPoint
		toggle.handle.Position = goal.Position
	else
		TweenService:Create(toggle.handle, SWITCH_TWEEN, goal):Play()
	end
end

function Local.Flip(toggle: Toggle)
	toggle.current = not toggle.current
	settings[toggle.key] = toggle.current
	Local.RenderToggle(toggle)
	Local.ApplyPets()
	Local.Save(toggle.key)
end

------------------------------------------------------------------------
-- Building the menu
------------------------------------------------------------------------

local ROWS = {
	Music = { kind = "slider", key = "musicVolume" },
	SFX = { kind = "slider", key = "sfxVolume" },
	["View Other Pets"] = { kind = "toggle", key = "showOtherPets" },
	["View Your Pets"] = { kind = "toggle", key = "showOwnPets" },
	["Prevent Player Hooks"] = { kind = "toggle", key = "preventPlayerHooks" },
	["Show Admin Button"] = { kind = "toggle", key = "showAdminButton" },
	["Show Owner Title"] = { kind = "toggle", key = "showOwnerTitle" },
}

function Local.AddTitleRow(scrolling: ScrollingFrame, template: GuiObject, layoutOrder: number)
	local row = template:Clone()
	row.Name = "TitleSelector"
	row.LayoutOrder = layoutOrder
	local toggle = row:FindFirstChild("Toggle")
	if toggle then
		toggle:Destroy()
	end
	local label = row:FindFirstChild("Label") :: TextLabel
	label.Text = "Title"

	local function stylePanel(panel: GuiObject)
		panel.BackgroundColor3 = Color3.fromRGB(23, 25, 30)
		panel.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 11)
		corner.Parent = panel
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = Color3.fromRGB(73, 78, 89)
		stroke.Thickness = 2
		stroke.Parent = panel
		return stroke
	end

	local function choiceLabel(parent: GuiObject, name: string): TextLabel
		local text = label:Clone()
		text.Name = name
		for _, child in text:GetChildren() do
			if child:IsA("UIAspectRatioConstraint") or child:IsA("UIPadding") then
				child:Destroy()
			end
		end
		-- Fit the label to its text so a title uses the entire configured gradient.
		text.AnchorPoint = Vector2.new(0, 0.5)
		text.Position = UDim2.fromScale(0.06, 0.5)
		text.Size = UDim2.fromScale(0, 0.8)
		text.AutomaticSize = Enum.AutomaticSize.X
		text.TextScaled = false
		text.TextWrapped = false
		local sizeLimit = text:FindFirstChildOfClass("UITextSizeConstraint") or Instance.new("UITextSizeConstraint")
		sizeLimit.MinTextSize = 1
		sizeLimit.Parent = text
		text.Parent = parent
		return text
	end

	local function setTitleText(text: TextLabel, id: string?)
		local definition = id and Titles.Titles[id]
		local ranked = id ~= nil and Titles.SelectionKey(id) ~= id
		text.AutomaticSize = if ranked then Enum.AutomaticSize.None else Enum.AutomaticSize.X
		text.Size = UDim2.fromScale(if ranked then 0.78 else 0, 0.8)
		text.TextScaled = ranked
		text.Text = if not id then "Loading…" elseif definition then definition.Name else id
		local gradient = text:FindFirstChildOfClass("UIGradient")
		if definition then
			if not gradient then
				gradient = Instance.new("UIGradient")
				gradient.Parent = text
			end
			gradient.Color = definition.Gradient
		elseif gradient then
			gradient:Destroy()
		end
	end

	local function addCheck(parent: GuiObject)
		local check = Instance.new("TextLabel")
		check.Name = "Selected"
		check.AnchorPoint = Vector2.new(0.5, 0.5)
		check.Position = UDim2.fromScale(0.91, 0.5)
		check.Size = UDim2.fromScale(0.12, 0.58)
		check.BackgroundTransparency = 1
		check.Font = Enum.Font.GothamBold
		check.Text = "✓"
		check.TextScaled = true
		check.TextColor3 = Color3.fromRGB(161, 239, 124)
		check.Parent = parent
	end

	local control = Instance.new("TextButton")
	control.Name = "Dropdown"
	control.Text = ""
	control:SetAttribute("NoButtonFx", true)
	control.AutoButtonColor = false
	control.AnchorPoint = Vector2.new(1, 0.5)
	control.Position = UDim2.fromScale(0.97, 0.5)
	control.Size = UDim2.fromScale(0.59, 0.68)
	local controlOutline = stylePanel(control)
	control.Parent = row
	local current = choiceLabel(control, "CurrentTitle")

	local arrowWell = Instance.new("Frame")
	arrowWell.Name = "ArrowWell"
	arrowWell.AnchorPoint = Vector2.new(1, 0.5)
	arrowWell.Position = UDim2.fromScale(0.985, 0.5)
	arrowWell.Size = UDim2.fromScale(0.14, 0.8)
	arrowWell.BackgroundColor3 = Color3.fromRGB(53, 58, 69)
	arrowWell.BorderSizePixel = 0
	local arrowCorner = Instance.new("UICorner")
	arrowCorner.CornerRadius = UDim.new(0.2, 0)
	arrowCorner.Parent = arrowWell
	arrowWell.Parent = control

	local chevron = Instance.new("Frame")
	chevron.Name = "Chevron"
	chevron.BackgroundTransparency = 1
	chevron.AnchorPoint = Vector2.new(0.5, 0.5)
	chevron.Position = UDim2.fromScale(0.5, 0.5)
	chevron.Size = UDim2.fromScale(0.48, 0.3)
	local chevronAspect = Instance.new("UIAspectRatioConstraint")
	chevronAspect.AspectRatio = 1.3
	chevronAspect.Parent = chevron
	chevron.Parent = arrowWell
	for _, direction in { -1, 1 } do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(0.5 + 0.17 * direction, 0.5)
		bar.Size = UDim2.fromScale(0.57, 0.19)
		bar.Rotation = -40 * direction
		bar.BackgroundColor3 = Color3.new(1, 1, 1)
		bar.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = bar
		bar.Parent = chevron
	end

	-- Keep the popup outside the settings scroll layout so opening it doesn't move rows.
	local choices = Instance.new("Frame")
	choices.Name = "TitleOptions"
	choices.ZIndex = 10
	choices.Visible = false
	stylePanel(choices)
	local menu = Instance.new("ScrollingFrame")
	menu.Name = "Options"
	menu.Size = UDim2.fromScale(1, 1)
	menu.BackgroundTransparency = 1
	menu.BorderSizePixel = 0
	menu.ScrollingDirection = Enum.ScrollingDirection.Y
	menu.ScrollBarThickness = 4
	menu.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
	menu.Parent = choices
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.PaddingLeft = UDim.new(0, 4)
	padding.PaddingRight = UDim.new(0, 4)
	padding.Parent = menu
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 3)
	list.Parent = menu

	local player = Players.LocalPlayer
	local optionCount = 0
	local contentHeight = 0

	local function setExpanded(expanded: boolean)
		choices.Visible = expanded and optionCount > 0
		chevron.Rotation = if choices.Visible then 180 else 0
		controlOutline.Color = if choices.Visible then Color3.fromRGB(125, 133, 150) else Color3.fromRGB(73, 78, 89)
	end

	local function placeOptions()
		if not choices.Visible then
			return
		end
		local frameSize = frame.AbsoluteSize
		if frameSize.X <= 0 or frameSize.Y <= 0 then
			return
		end

		local gap = 6
		local top = scrolling.AbsolutePosition.Y
		local bottom = top + scrolling.AbsoluteWindowSize.Y
		local controlTop = control.AbsolutePosition.Y
		local controlBottom = controlTop + control.AbsoluteSize.Y
		if controlTop < top or controlBottom > bottom then
			setExpanded(false)
			return
		end

		local below = bottom - controlBottom - gap
		local above = controlTop - top - gap
		local openBelow = below >= contentHeight or below >= above
		local height = math.min(contentHeight, if openBelow then below else above)
		if height <= 0 then
			setExpanded(false)
			return
		end
		local y = if openBelow then controlBottom + gap else controlTop - gap - height
		local origin = frame.AbsolutePosition
		choices.Position = UDim2.fromScale((control.AbsolutePosition.X - origin.X) / frameSize.X, (y - origin.Y) / frameSize.Y)
		choices.Size = UDim2.fromScale(control.AbsoluteSize.X / frameSize.X, height / frameSize.Y)
		menu.ScrollingEnabled = height < contentHeight
		menu.ScrollBarImageTransparency = if menu.ScrollingEnabled then 0.24 else 1
	end

	local function resizeTitle(text: TextLabel, size: number)
		text.TextSize = size
		local limit = text:FindFirstChildOfClass("UITextSizeConstraint")
		if limit then
			limit.MaxTextSize = size
		end
	end

	local function resizeOptions()
		local controlHeight = control.AbsoluteSize.Y
		resizeTitle(current, math.clamp(math.round(controlHeight * 0.48), 16, 42))
		local optionHeight = math.max(38, math.round(controlHeight * 0.73))
		for _, option in menu:GetChildren() do
			if option:IsA("TextButton") then
				option.Size = UDim2.new(1, 0, 0, optionHeight)
				local title = option:FindFirstChild("Title") :: TextLabel
				resizeTitle(title, math.clamp(math.round(optionHeight * 0.50), 16, 34))
			end
		end
		contentHeight = optionCount * optionHeight + math.max(optionCount - 1, 0) * list.Padding.Offset + 8
		menu.CanvasSize = UDim2.fromOffset(0, contentHeight)
		placeOptions()
	end
	local function refresh()
		for _, option in menu:GetChildren() do
			if option:IsA("TextButton") then
				option:Destroy()
			end
		end
		local unlocked = player:GetAttribute("UnlockedTitles")
		if typeof(unlocked) ~= "string" then
			optionCount = 0
			setExpanded(false)
			setTitleText(current, nil)
			return
		end
		local options = { Titles.Automatic }
		for _, id in string.split(unlocked, ",") do
			if Titles.Titles[id] then
				table.insert(options, id)
			end
		end
		table.insert(options, Titles.None)
		local selection = Local.Read("selectedTitle")
		local selected = Titles.ResolveSelection(options, selection) or Titles.Automatic
		setTitleText(current, selected)
		optionCount = #options
		for order, id in options do
			local option = Instance.new("TextButton")
			option.Name = id
			option.LayoutOrder = order
			option.Text = ""
			option:SetAttribute("NoButtonFx", true)
			option.BackgroundColor3 = if id == selected then Color3.fromRGB(56, 65, 76) else Color3.fromRGB(36, 39, 47)
			option.BorderSizePixel = 0
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.14, 0)
			corner.Parent = option
			setTitleText(choiceLabel(option, "Title"), id)
			if id == selected then
				addCheck(option)
			end
			option.Activated:Connect(function()
				setExpanded(false)
				remote:FireServer("selectedTitle", id)
			end)
			option.Parent = menu
		end
		resizeOptions()
	end

	control.Activated:Connect(function()
		setExpanded(not choices.Visible)
		if choices.Visible then
			menu.CanvasPosition = Vector2.zero
			placeOptions()
		end
	end)
	UserInputService.InputBegan:Connect(function(input)
		if choices.Visible and isPress(input) and not inside(control, input.Position) and not inside(choices, input.Position) then
			setExpanded(false)
		end
	end)
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if not frame.Visible then
			setExpanded(false)
		end
	end)
	control:GetPropertyChangedSignal("AbsoluteSize"):Connect(resizeOptions)
	control:GetPropertyChangedSignal("AbsolutePosition"):Connect(placeOptions)
	scrolling:GetPropertyChangedSignal("CanvasPosition"):Connect(placeOptions)
	scrolling:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(placeOptions)
	player:GetAttributeChangedSignal("UnlockedTitles"):Connect(refresh)
	Data.client.selectedTitle.Changed(refresh)
	row.Parent = scrolling
	choices.Parent = frame
	refresh()
end

function Local.AddToggleRows(scrolling: ScrollingFrame, isAdmin: boolean)
	local titles = { "Prevent Player Hooks" }
	if isAdmin then
		table.insert(titles, "Show Admin Button")
		table.insert(titles, "Show Owner Title")
	end

	for _, row in scrolling:GetChildren() do
		local label = row:FindFirstChild("Label")
		if label and label:IsA("TextLabel") and label.Text == "View Your Pets" and row:IsA("GuiObject") then
			for order, title in titles do
				local copy = row:Clone()
				copy.Name = ROWS[title].key
				copy.LayoutOrder = row.LayoutOrder + order + 1
				local copyLabel = copy:FindFirstChild("Label") :: TextLabel
				copyLabel.Text = title
				copy.Parent = scrolling
			end

			Local.AddTitleRow(scrolling, row, row.LayoutOrder + 1)

			local layout = scrolling:FindFirstChildOfClass("UIListLayout")
			if layout then
				-- Keep the authored spacing relative to the viewport as the canvas grows.
				local padding = layout.Padding
				local function resizePadding()
					layout.Padding = UDim.new(0, math.round(scrolling.AbsoluteWindowSize.Y * padding.Scale + padding.Offset))
				end
				local function resizeCanvas()
					scrolling.CanvasSize = UDim2.fromOffset(0, math.ceil(layout.AbsoluteContentSize.Y))
				end
				scrolling.AutomaticCanvasSize = Enum.AutomaticSize.None
				scrolling.ScrollingDirection = Enum.ScrollingDirection.Y
				scrolling:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(resizePadding)
				layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(resizeCanvas)
				resizePadding()
				resizeCanvas()
			end
			return
		end
	end
end

function Local.Bind(scrolling: Instance)
	for _, row in scrolling:GetChildren() do
		local label = row:FindFirstChild("Label")
		local info = label and label:IsA("TextLabel") and ROWS[label.Text]
		if not info then
			continue
		end
		if info.kind == "slider" then
			local outer = row:FindFirstChild("Slider")
			local track = outer and outer:FindFirstChild("Slider")
			local inner = track and track:FindFirstChild("SliderInner")
			local progress = inner and inner:FindFirstChild("Progress")
			local handle = outer and outer:FindFirstChild("SliderHandle")
			local value = row:FindFirstChild("Value")
			if outer and outer:IsA("GuiObject") and progress and progress:IsA("GuiObject") and handle and handle:IsA("GuiObject") and value and value:IsA("TextLabel") then
				local slider: Slider = {
					key = info.key,
					group = if info.key == "musicVolume" then musicGroup else sfxGroup,
					bar = outer,
					handle = handle,
					progress = progress,
					value = value,
					current = settings[info.key],
				}
				if handle:IsA("GuiButton") then
					handle.AutoButtonColor = false
				end
				table.insert(sliders, slider)
				Local.RenderSlider(slider)
			else
				warn(`[Settings] "{label.Text}" row is missing its slider parts`)
			end
		else
			local holder = row:FindFirstChild("Toggle")
			local switch = holder and holder:FindFirstChild("Switch")
			local handle = switch and switch:FindFirstChild("SwitchHandle")
			local text = holder and holder:FindFirstChild("Label")
			if switch and switch:IsA("ImageButton") and handle and handle:IsA("GuiObject") then
				local toggle: Toggle = {
					key = info.key,
					switch = switch,
					handle = handle,
					label = if text and text:IsA("TextLabel") then text else nil,
					current = settings[info.key],
				}
				switch.AutoButtonColor = false
				switch.Activated:Connect(function()
					Local.Flip(toggle)
				end)
				table.insert(toggles, toggle)
				Local.RenderToggle(toggle, true)
			else
				warn(`[Settings] "{label.Text}" row is missing its switch`)
			end
		end
	end
end

-- Saved values arrived (or the server changed one): repaint everything not being dragged.
function Local.Refresh()
	if not Local.Pull() then
		return
	end
	for _, slider in sliders do
		if not (drag and drag.slider == slider) then
			slider.current = settings[slider.key]
			Local.RenderSlider(slider)
		end
	end
	for _, toggle in toggles do
		if toggle.current ~= settings[toggle.key] then
			toggle.current = settings[toggle.key]
			Local.RenderToggle(toggle, true)
		end
	end
	if not drag then
		Local.ApplyVolumes()
	end
	Local.ApplyPets()
end

------------------------------------------------------------------------
-- Open / close
------------------------------------------------------------------------

-- Other ScreenGuis that stay up: touch controls, the hotbar (BackpackGate handles it) and the
-- topbar (so the gear can close the menu again).
function Local.KeepGui(gui: ScreenGui): boolean
	return gui == mainGui
		or gui.Name == "BackpackGui"
		or string.sub(gui.Name, 1, 6) == "Topbar"
		or MenuMovement.KeepScreenGui(gui)
end

function Local.SuppressOtherGuis()
	local playerGui = mainGui.Parent
	if not playerGui then
		return
	end
	for _, child in playerGui:GetChildren() do
		if child:IsA("ScreenGui") and not Local.KeepGui(child) then
			if heldGuis[child] == nil then
				heldGuis[child] = child.Enabled
			end
			if child.Enabled then
				child.Enabled = false
			end
		end
	end
end

function Local.RestoreOtherGuis()
	for gui, wasEnabled in heldGuis do
		if gui.Parent then
			gui.Enabled = wasEnabled
		end
	end
	table.clear(heldGuis)
end

function Local.SyncIcon()
	if not gearIcon then
		return
	end
	applyingIcon = true
	if isOpen then
		gearIcon:select()
	else
		gearIcon:deselect()
	end
	applyingIcon = false
end

function Local.SetOpen(on: boolean)
	if isOpen == on or (on and MainGuiLayout.IsTraining()) then
		Local.SyncIcon()
		return
	end
	if on and MainGuiLayout.IsBoothMenuOpen(mainGui) then
		Local.SyncIcon()
		return
	end
	if on then
		MainGuiLayout.CloseMenus()
	end
	isOpen = on
	if on then
		Local.Refresh()
		hudHold:Hide(mainGui, frame)
		Local.SuppressOtherGuis()
		BackpackGate.Hide("Settings")
		frame.Visible = true
	else
		frame.Visible = false
		Local.EndDrag()
		hudHold:Restore()
		Local.RestoreOtherGuis()
		BackpackGate.Show("Settings")
	end
	Local.SyncIcon()
end

-- Another menu opening (a booth walked into) takes over: settings closes.
function Local.OtherMenuOpen(): boolean
	local holder = frame.Parent
	if holder then
		for _, child in holder:GetChildren() do
			if child ~= frame and child:IsA("GuiObject") and child.Visible and string.sub(child.Name, -5) == "Frame" then
				return true
			end
		end
	end
	local plotFrame = MainGuiLayout.Menu(mainGui, "PlotFrame")
	return plotFrame ~= nil and plotFrame.Visible
end

function Local.MakeIcon()
	gearIcon = Icon.new()
	gearIcon:setName("Settings")
	gearIcon:setImage(GEAR_IMAGE)
	gearIcon:setImageScale(0.72)
	-- The gear texture has more transparent padding below the artwork.
	gearIcon:modifyTheme({ "Contents", "Position", UDim2.fromScale(0, 0.045) })
	gearIcon:setCaption("Settings")
	gearIcon:setOrder(ICON_ORDER)
	gearIcon:bindEvent("selected", function()
		if not applyingIcon then
			Local.SetOpen(true)
		end
	end)
	gearIcon:bindEvent("deselected", function()
		if not applyingIcon then
			Local.SetOpen(false)
		end
	end)
end

-- A cast starting closes this menu (MainGuiLayout.CloseMenus).
MainGuiLayout.OnCloseMenus(function()
	if isOpen then
		Local.SetOpen(false)
	end
end)

function Shared.OnStart()
	musicGroup = Local.Group("Music")
	sfxGroup = Local.Group("SFX")
	Local.Pull()
	Local.ApplyVolumes()
	Local.WatchSounds(SoundService)
	Local.WatchSounds(Workspace)

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	Local.WatchSounds(playerGui)
	task.spawn(Local.WatchPets)

	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetSetting") :: RemoteEvent

	local gui = playerGui:WaitForChild("MainGui")
	if not gui:IsA("ScreenGui") then
		return
	end
	mainGui = gui
	local settingsFrame = MainGuiLayout.Menu(mainGui, "SettingsFrame")
	local panel = settingsFrame and settingsFrame:FindFirstChild("Frame")
	local header = panel and panel:FindFirstChild("Header")
	local closeButton = header and header:FindFirstChild("CloseButton")
	local container = panel and panel:FindFirstChild("Container")
	local scrolling = container and container:FindFirstChild("ScrollingFrame")
	if not (settingsFrame and scrolling and scrolling:IsA("ScrollingFrame") and closeButton and closeButton:IsA("GuiButton")) then
		warn("[Settings] MainGui is missing the settings layout")
		return
	end
	frame = settingsFrame
	frame.Visible = false
	MenuMovement.Watch(frame)

	Local.AddToggleRows(scrolling, Admin.IsAdmin(player))
	Local.Bind(scrolling)
	closeButton.Activated:Connect(function()
		Local.SetOpen(false)
	end)
	Local.MakeIcon()

	UserInputService.InputBegan:Connect(Local.BeginDrag)
	UserInputService.InputChanged:Connect(function(input)
		local current = drag
		if not current then
			return
		end
		local touch = current.input.UserInputType == Enum.UserInputType.Touch
		if (touch and input == current.input) or (not touch and input.UserInputType == Enum.UserInputType.MouseMovement) then
			Local.SetSliderFromX(current.slider, input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local current = drag
		if not current then
			return
		end
		local touch = current.input.UserInputType == Enum.UserInputType.Touch
		if (touch and input == current.input) or (not touch and input.UserInputType == Enum.UserInputType.MouseButton1) then
			Local.EndDrag()
		end
	end)

	for key in settings do
		local reader = (Data.client :: any)[key]
		if reader and reader.Changed then
			reader.Changed(Local.Refresh)
		end
	end
	-- Data may still be loading: pick up the saved values once it lands.
	task.spawn(function()
		for _ = 1, 120 do
			if Local.Pull() then
				Local.Refresh()
				return
			end
			task.wait(0.25)
		end
	end)

	RunService.RenderStepped:Connect(function()
		if not isOpen then
			return
		end
		if Local.OtherMenuOpen() then
			Local.SetOpen(false)
			return
		end
		Local.SuppressOtherGuis()
	end)
end

return Shared
