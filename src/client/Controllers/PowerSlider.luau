--[[
	PowerSlider (client)
	The "THROW POWER" panel (MainGui.BottomLeftFrame.PowerSlider). Players with lots of power
	throw past the early stages; the slider picks a lower throw power so they can fish wherever
	they like.

		Strength row (the gear)  opens / closes the panel; the X closes it. At the default strength
	                         (level-1 power, 18) there is nothing to pick: the gear
	                         (SettingsIcon) is hidden and the row does nothing. While it's open the rest
		                         of the GUI is hidden: only the stats, the hotbar / backpack, the
		                         message banners and the touch controls stay
		Handle                   hold and drag (mouse or touch); pressing the bar jumps there
		MAX                      back to full power (hidden while already at full power)
		Value / Maximum          chosen throw power / the player's power; at full power the
		                         "/ Maximum" gives way to the green MAX
		Stats strength value     shows the chosen throw power (live while dragging); red while
		                         throwing below full power (its own gradient otherwise)
		Lands in                 the stage a throw of that power reaches, in its colour
		                         (Configs.Stages Color)

	The handle stays inside the bar: its centre runs from half a handle in from the left end
	(MIN) to half a handle in from the right end (MAX), and the fill ends under it.

	The choice is saved (Data.throwPower, 0 = full power, via Remotes.SetThrowPower) and casts
	use it in place of full power (Progression:GetThrowPower / GetCastDistance); the meter's
	bonus still adds on top. MIN is the level-1 power.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local Progression = require(Scripts:WaitForChild("Progression"))
local NumberFormat = require(Scripts:WaitForChild("NumberFormat"))
local FishingCreatures = require(Scripts:WaitForChild("FishingCreatures"))
local MainGuiLayout = require(Scripts:WaitForChild("MainGuiLayout"))
local StagesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Stages"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))

-- The stats row's strength value while throwing below full power: red, light at the top to
-- dark at the bottom (in place of its authored gradient).
local BELOW_MAX_GRADIENT = ColorSequence.new(Color3.fromRGB(255, 120, 120), Color3.fromRGB(205, 30, 40))

type Ui = {
	panel: GuiObject,
	track: GuiObject, -- the bar the handle slides along (the handle's parent)
	handle: GuiButton,
	progress: GuiObject?,
	inner: GuiObject?, -- the fill's frame (the fill is a fraction of it)
	value: TextLabel?,
	strength: TextLabel?, -- the stats row's strength number
	strengthGradient: UIGradient?, -- its authored gradient
	strengthColors: ColorSequence?, -- ...and that gradient's colours (shown at full power)
	maximum: TextLabel?,
	slash: GuiObject?,
	maxBadge: GuiObject?, -- "MAX" in place of "/ Maximum" at full power
	maxButton: GuiObject?,
	stage: TextLabel?,
	settingsIcon: GuiObject?, -- the gear on the stats row's strength value
}

local ui: Ui? = nil
local chosen = 0 -- 0 = full power
local drag: { input: InputObject, grab: number, watch: RBXScriptConnection? }? = nil
local remote: RemoteEvent? = nil
local isOpen = false
local hudHold = MainGuiLayout.NewHudHold() -- MainGui parts hidden while the panel is open
local heldGuis: { [ScreenGui]: boolean } = {} -- other ScreenGuis switched off -> were enabled

local function read(reader: any, default: number): number
	local ok, value = pcall(function()
		return reader()
	end)
	return if ok and typeof(value) == "number" then value else default
end

function Local.Level(): number
	return read(Data.client.level, 1)
end

-- MIN (level-1 power) and MAX (the player's power).
function Local.Bounds(): (number, number)
	local high = Progression:GetPower(Local.Level())
	return math.min(Progression:GetPower(1), high), high
end

-- The slider only has a range once the player is stronger than the default (level-1) power.
function Local.CanAdjust(): boolean
	local low, high = Local.Bounds()
	return high > low
end

function Local.Power(): number
	return Progression:GetThrowPower(Local.Level(), chosen)
end

-- Where the handle's centre runs (screen x): half a handle in from each end of the bar.
function Local.HandleRange(view: Ui): (number, number)
	local half = view.handle.AbsoluteSize.X / 2
	local left = view.track.AbsolutePosition.X
	local width = view.track.AbsoluteSize.X
	return left + half, math.max(left + width - half, left + half)
end

function Local.Render()
	local view = ui
	if not view then
		return
	end
	local low, high = Local.Bounds()
	local power = Local.Power()
	local atMax = power >= high
	if view.settingsIcon then
		view.settingsIcon.Visible = high > low
	end
	if isOpen and high <= low then
		Local.SetOpen(false)
	end
	local fraction = if high > low then math.clamp((power - low) / (high - low), 0, 1) else 1

	-- Handle: centre at the fraction of its run, as a scale (for resizes) plus an offset that
	-- keeps it half a handle inside each end.
	local half = view.handle.AbsoluteSize.X / 2
	local handlePos = view.handle.Position
	view.handle.Position = UDim2.new(fraction, half * (1 - 2 * fraction), handlePos.Y.Scale, handlePos.Y.Offset)
	-- The fill ends under the handle's centre.
	if view.progress then
		local fill = fraction
		local inner = view.inner
		if inner and inner.AbsoluteSize.X > 0 then
			local from, to = Local.HandleRange(view)
			local centre = from + fraction * (to - from)
			fill = math.clamp((centre - inner.AbsolutePosition.X) / inner.AbsoluteSize.X, 0, 1)
		end
		local size = view.progress.Size
		view.progress.Size = UDim2.new(fill, 0, size.Y.Scale, size.Y.Offset)
	end

	if view.value then
		view.value.Text = NumberFormat.Abbreviate(math.floor(power + 0.5))
	end
	-- The stats row's strength shows the chosen power, red while held below full power.
	if view.strength then
		view.strength.Text = string.format("%.0f", math.floor(power + 0.5))
		if view.strengthGradient and view.strengthColors then
			view.strengthGradient.Color = if atMax then view.strengthColors else BELOW_MAX_GRADIENT
		else
			local gradient = view.strength:FindFirstChild("BelowMaxGradient")
			if atMax and gradient then
				gradient:Destroy()
			elseif not atMax and not gradient then
				gradient = Instance.new("UIGradient")
				gradient.Name = "BelowMaxGradient"
				gradient.Color = BELOW_MAX_GRADIENT
				gradient.Rotation = 90
				gradient.Parent = view.strength
			end
		end
	end
	if view.maximum then
		view.maximum.Text = NumberFormat.Abbreviate(math.floor(high + 0.5))
		view.maximum.Visible = not atMax
	end
	if view.slash then
		view.slash.Visible = not atMax
	end
	if view.maxBadge then
		view.maxBadge.Visible = atMax
	end
	if view.maxButton then
		view.maxButton.Visible = not atMax
	end
	if view.stage then
		local stage = FishingCreatures.StageAt(Progression:GetDistanceForPower(power))
		view.stage.Text = string.upper(FishingCreatures.StageName(stage))
		local info = StagesConfig.List[stage]
		if info and info.Color then
			view.stage.TextColor3 = info.Color
		end
	end
end

-- Pointer at screen x (minus where on the handle it was grabbed) -> throw power.
function Local.SetFromX(x: number)
	local view = ui
	if not view then
		return
	end
	local from, to = Local.HandleRange(view)
	local fraction = if to > from then math.clamp((x - from) / (to - from), 0, 1) else 1
	local low, high = Local.Bounds()
	local power = math.floor(low + fraction * (high - low) + 0.5)
	chosen = if power >= high then 0 else power
	Local.Render()
end

function Local.Save()
	if remote then
		remote:FireServer(chosen)
	end
end

-- Other ScreenGuis that stay while the panel is open: the hotbar / backpack and the touch
-- controls (thumbstick, jump).
local KEEP_GUIS = { BackpackGui = true, TouchGui = true }

-- On touch screens the movement thumbstick (TouchGui) covers the bottom-left corner and sits
-- above MainGui, so it took every touch on the slider. While the panel is open MainGui goes
-- above it (everything else on MainGui is hidden then, so the thumbstick still works
-- everywhere outside the panel).
local raisedGui: ScreenGui? = nil
local raisedFrom = 0
local touchWatch: RBXScriptConnection? = nil

function Local.RaiseAboveTouch(mainGui: ScreenGui)
	local playerGui = mainGui.Parent
	if not playerGui then
		return
	end
	local function lift()
		local touch = playerGui:FindFirstChild("TouchGui")
		if not (touch and touch:IsA("ScreenGui")) then
			return
		end
		if raisedGui ~= mainGui then
			raisedGui = mainGui
			raisedFrom = mainGui.DisplayOrder
		end
		if mainGui.DisplayOrder <= touch.DisplayOrder then
			mainGui.DisplayOrder = touch.DisplayOrder + 1
		end
	end
	lift()
	-- The touch controls can be created (or rebuilt on respawn) while the panel is open.
	touchWatch = playerGui.ChildAdded:Connect(function(child)
		if child.Name == "TouchGui" then
			task.defer(lift)
		end
	end)
end

function Local.LowerBelowTouch()
	if touchWatch then
		touchWatch:Disconnect()
		touchWatch = nil
	end
	if raisedGui and raisedGui.Parent then
		raisedGui.DisplayOrder = raisedFrom
	end
	raisedGui = nil
end

function Local.HideOthers(mainGui: Instance)
	local view = ui
	hudHold:Hide(mainGui, nil, { keepBadges = true, keep = if view then { view.panel } else nil })
	local playerGui = mainGui.Parent
	if not playerGui then
		return
	end
	for _, child in playerGui:GetChildren() do
		if child:IsA("ScreenGui") and child ~= mainGui and not KEEP_GUIS[child.Name] and child.Enabled then
			heldGuis[child] = true
			child.Enabled = false
		end
	end
end

function Local.RestoreOthers()
	hudHold:Restore()
	for gui in heldGuis do
		if gui.Parent then
			gui.Enabled = true
		end
	end
	table.clear(heldGuis)
end

function Local.SetOpen(open: boolean)
	local view = ui
	if not view or open == isOpen then
		return
	end
	isOpen = open
	local mainGui = view.panel:FindFirstAncestorOfClass("ScreenGui")
	if open then
		chosen = read(Data.client.throwPower, 0)
		view.panel.Visible = true
		if mainGui then
			Local.HideOthers(mainGui)
			Local.RaiseAboveTouch(mainGui :: ScreenGui)
		end
		Local.Render()
	else
		view.panel.Visible = false
		Local.EndDrag()
		Local.RestoreOthers()
		Local.LowerBelowTouch()
	end
end

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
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
	Local.Save()
end

function Local.BeginDrag(input: InputObject, grab: number)
	local current = { input = input, grab = grab, watch = nil :: RBXScriptConnection? }
	drag = current
	-- A touch's InputObject is updated in place for as long as that finger is down: follow it
	-- directly (the mouse is followed through UserInputService below).
	if input.UserInputType == Enum.UserInputType.Touch then
		current.watch = input.Changed:Connect(function(property)
			if drag ~= current then
				return
			end
			if input.UserInputState == Enum.UserInputState.End or input.UserInputState == Enum.UserInputState.Cancel then
				Local.EndDrag()
			elseif property == "Position" then
				Local.SetFromX(input.Position.X - current.grab)
			end
		end)
	end
	Local.SetFromX(input.Position.X - grab)
end

-- Where a press lands: on the handle (returns how far from its centre, so that spot stays under
-- the finger / pointer), on the bar (0: the handle jumps there), or neither (nil). A little
-- slack around both for fingers.
local HIT_SLACK = 10

function Local.Hit(position: Vector3): number?
	local view = ui
	if not (view and isOpen and view.panel.Visible) then
		return nil
	end
	local function inside(object: GuiObject): boolean
		local at, size = object.AbsolutePosition, object.AbsoluteSize
		return position.X >= at.X - HIT_SLACK and position.X <= at.X + size.X + HIT_SLACK
			and position.Y >= at.Y - HIT_SLACK and position.Y <= at.Y + size.Y + HIT_SLACK
	end
	if inside(view.handle) then
		return position.X - (view.handle.AbsolutePosition.X + view.handle.AbsoluteSize.X / 2)
	end
	if inside(view.track) then
		return 0
	end
	return nil
end

function Local.Bind(gui: Instance)
	local panel = MainGuiLayout.PowerSlider(gui)
	local frame = panel and panel:FindFirstChild("Frame")
	local header = frame and frame:FindFirstChild("Header")
	local sliderRow = frame and frame:FindFirstChild("Slider")
	local track = sliderRow and sliderRow:FindFirstChild("Slider")
	local handle = track and track:FindFirstChild("SliderHandle")
	local bar = track and track:FindFirstChild("Slider")
	local progress = bar and bar:FindFirstChild("Progress", true)
	local power = header and header:FindFirstChild("Power", true)
	local footer = frame and frame:FindFirstChild("Footer")
	local stageRow = footer and footer:FindFirstChild("Stage")
	local maxButton = footer and footer:FindFirstChild("MaxButton")
	local closeButton = header and header:FindFirstChild("CloseButton")
	local strength = MainGuiLayout.Stats(gui)
	strength = strength and strength:FindFirstChild("Strength")
	if not (panel and track and track:IsA("GuiObject") and handle and handle:IsA("GuiButton")) then
		warn("[PowerSlider] MainGui is missing the power slider (BottomLeftFrame.PowerSlider...SliderHandle)")
		return
	end

	local function label(parent: Instance?, name: string): TextLabel?
		local found = parent and parent:FindFirstChild(name)
		return if found and found:IsA("TextLabel") then found else nil
	end
	local function object(parent: Instance?, name: string): GuiObject?
		local found = parent and parent:FindFirstChild(name)
		return if found and found:IsA("GuiObject") then found else nil
	end
	local valueLabel = label(power, "Value")
	local strengthLabel = MainGuiLayout.StatValue(gui, "Strength")
	local strengthGradient = strengthLabel and strengthLabel:FindFirstChildOfClass("UIGradient")
	local settingsIcon = strength and strength:FindFirstChild("SettingsIcon", true)
	ui = {
		panel = panel,
		track = track,
		handle = handle,
		progress = if progress and progress:IsA("GuiObject") then progress else nil,
		inner = if progress and progress.Parent and progress.Parent:IsA("GuiObject") then progress.Parent else nil,
		value = valueLabel,
		strength = strengthLabel,
		strengthGradient = strengthGradient,
		strengthColors = if strengthGradient then strengthGradient.Color else nil,
		maximum = label(power, "Maximum"),
		slash = object(power, "Slash"),
		maxBadge = object(power, "Max"),
		maxButton = if maxButton and maxButton:IsA("GuiObject") then maxButton else nil,
		stage = label(stageRow, "Value"),
		settingsIcon = if settingsIcon and settingsIcon:IsA("GuiObject") then settingsIcon else nil,
	}
	panel.Visible = false
	-- "Lands in:" reads before the stage name (both are authored at LayoutOrder 0).
	local landsIn = stageRow and stageRow:FindFirstChild("Label")
	local stageName = stageRow and stageRow:FindFirstChild("Value")
	if landsIn and stageName and landsIn:IsA("GuiObject") and stageName:IsA("GuiObject") then
		landsIn.LayoutOrder = 0
		stageName.LayoutOrder = 1
	end
	-- Pixel offsets (handle inset, fill end) follow the bar's on-screen size.
	track:GetPropertyChangedSignal("AbsoluteSize"):Connect(Local.Render)
	handle:GetPropertyChangedSignal("AbsoluteSize"):Connect(Local.Render)
	-- The bar takes presses too (and keeps them from turning the camera on touch screens).
	track.Active = true
	handle.AutoButtonColor = false


	if maxButton and maxButton:IsA("GuiButton") then
		maxButton.Activated:Connect(function()
			chosen = 0
			Local.Render()
			Local.Save()
		end)
	end
	if closeButton and closeButton:IsA("GuiButton") then
		closeButton.Activated:Connect(function()
			Local.SetOpen(false)
		end)
	end
	if strength and strength:IsA("GuiButton") then
		strength.Activated:Connect(function()
			if not isOpen and not TutorialGate.Check("PowerSlider") then
				return
			end
			if isOpen or Local.CanAdjust() then
				Local.SetOpen(not isOpen)
			end
		end)
	end
	Local.Render()
end

-- A cast starting closes this menu (MainGuiLayout.CloseMenus).
MainGuiLayout.OnCloseMenus(function()
	Local.SetOpen(false)
end)

function Shared.OnStart()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = playerGui:WaitForChild("MainGui")
	if gui:IsA("ScreenGui") then
		gui.ResetOnSpawn = false
	end
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetThrowPower") :: RemoteEvent
	chosen = read(Data.client.throwPower, 0)
	Local.Bind(gui)

	-- Presses, moves and releases all come from UserInputService (the GUI's own InputBegan hands
	-- touch screens a different InputObject from the one UserInputService then updates, so a
	-- drag started there never moved). Each press is hit-tested against the handle and bar.
	-- The mouse is followed anywhere on screen; a touch only by its own finger, so a second
	-- finger (the thumbstick) doesn't move it.
	UserInputService.InputBegan:Connect(function(input)
		if drag or not isPress(input) then
			return
		end
		local grab = Local.Hit(input.Position)
		if grab then
			Local.BeginDrag(input, grab)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		local current = drag
		if not current then
			return
		end
		local touch = current.input.UserInputType == Enum.UserInputType.Touch
		if (touch and input == current.input) or (not touch and input.UserInputType == Enum.UserInputType.MouseMovement) then
			Local.SetFromX(input.Position.X - current.grab)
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

	-- Server confirmations, and a new level moving MAX.
	Data.client.throwPower.Changed(function()
		if not drag then
			chosen = read(Data.client.throwPower, 0)
			Local.Render()
		end
	end)
	Data.client.level.Changed(function()
		Local.Render()
	end)
end

return Shared
