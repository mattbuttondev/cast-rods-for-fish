--[[
	ButtonFeedback (client)
	Hover / press animation and UI sounds for every button on every GUI in PlayerGui,
	including buttons cloned in later (shop cards, index cells, hotbar slots...).

	Animation: each button gets its own UIScale ("ButtonFx"), driven by the button's GuiState:
		Hover -> HOVER_SCALE, Press -> PRESS_SCALE, otherwise 1 (springs back with a small bounce).
	Sounds (Roblox UI SFX, played through the SFX sound group so the Settings slider applies):
		hover  - mouse only (touch taps would double up with the click)
		click  - on Activated
		back   - on Activated for close / exit / cancel / X buttons

	Skipped:
		- ScreenGuis named in SKIP_GUIS (TouchGui thumbstick / jump)
		- buttons with the attribute NoButtonFx = true (no animation, no sound)
		- buttons with the attribute NoButtonScale = true, buttons that already have their own
		  UIScale (e.g. MainHud's FeedbackScale), invisible hit-box buttons, and TopbarPlus icons
		  get sounds only
		- near full-screen buttons (click blockers / tap-to-continue overlays) get nothing
]]

local ButtonFeedback = {}

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local HOVER_SCALE = 1.06
local PRESS_SCALE = 0.92
local TWEEN_IN = TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_OUT = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local SOUNDS = {
	Hover = { id = "rbxassetid://10066931761", volume = 0.35 }, -- RBLX UI Hover 01
	Click = { id = "rbxassetid://10128760939", volume = 0.6 }, -- RBLX UI Select 01
	Back = { id = "rbxassetid://10066914500", volume = 0.6 }, -- RBLX UI Back
}
local HOVER_COOLDOWN = 0.06 -- s between hover sounds (sweeping across a grid)

local SKIP_GUIS = {
	TouchGui = true,
}

local FULLSCREEN_FRACTION = 0.7 -- buttons at least this much of the screen on both axes are overlays

local SCALE_NAME = "ButtonFx"

local sounds: { [string]: Sound } = {}
local lastHover = 0
local hooked: { [GuiButton]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function soundsOnly(button: GuiButton): boolean
	return button:GetAttribute("NoButtonScale") == true
end

local function isTopbar(button: GuiButton): boolean
	local gui = button:FindFirstAncestorWhichIsA("LayerCollector")
	return gui ~= nil and string.sub(gui.Name, 1, 6) == "Topbar"
end

local function isOverlay(button: GuiButton): boolean
	local camera = Workspace.CurrentCamera
	if not camera then
		return false
	end
	local view = camera.ViewportSize
	local size = button.AbsoluteSize
	return view.X > 0
		and view.Y > 0
		and size.X >= view.X * FULLSCREEN_FRACTION
		and size.Y >= view.Y * FULLSCREEN_FRACTION
end

-- A transparent hit box (no fill, no text, no image): scaling it shows nothing.
local function isInvisible(button: GuiButton): boolean
	if button.BackgroundTransparency < 0.99 then
		return false
	end
	if button:IsA("TextButton") then
		return button.Text == "" or button.TextTransparency >= 0.99
	elseif button:IsA("ImageButton") then
		return button.Image == "" or button.ImageTransparency >= 0.99
	end
	return true
end

local function isBackButton(button: GuiButton): boolean
	local name = string.lower(button.Name)
	if
		string.find(name, "close", 1, true)
		or string.find(name, "exit", 1, true)
		or string.find(name, "cancel", 1, true)
		or name == "x"
		or name == "back"
		or name == "backbutton"
	then
		return true
	end
	if button:IsA("TextButton") then
		local text = string.lower(button.Text)
		return text == "x" or text == "✕" or text == "✖" or text == "close"
	end
	return false
end

local function play(kind: string)
	local sound = sounds[kind]
	if sound then
		sound.TimePosition = 0
		sound:Play()
	end
end

local function hasOtherScale(button: GuiButton): boolean
	for _, child in button:GetChildren() do
		if child:IsA("UIScale") and child.Name ~= SCALE_NAME then
			return true
		end
	end
	return false
end

local function hook(button: GuiButton)
	if hooked[button] then
		return
	end
	hooked[button] = true

	local scale: UIScale? = nil
	local tween: Tween? = nil
	local lastState = button.GuiState

	local function canScale(): boolean
		return not soundsOnly(button) and not isTopbar(button) and not hasOtherScale(button) and not isInvisible(button)
	end

	local function setScale(target: number)
		if target ~= 1 and not canScale() then
			target = 1
		end
		if not scale then
			if target == 1 then
				return
			end
			local created = Instance.new("UIScale")
			created.Name = SCALE_NAME
			created.Parent = button
			scale = created
		end
		local s = scale :: UIScale
		if tween then
			tween:Cancel()
		end
		if math.abs(s.Scale - target) < 1e-3 then
			s.Scale = target
			return
		end
		local t = TweenService:Create(s, if target < s.Scale and target ~= 1 then TWEEN_IN else TWEEN_OUT, { Scale = target })
		tween = t
		t:Play()
	end

	local function off(): boolean
		return button:GetAttribute("NoButtonFx") == true or isOverlay(button)
	end

	local function onState()
		local state = button.GuiState
		local previous = lastState
		lastState = state
		if off() then
			setScale(1)
			return
		end
		if state == Enum.GuiState.Press then
			setScale(PRESS_SCALE)
		elseif state == Enum.GuiState.Hover then
			setScale(HOVER_SCALE)
			if previous ~= Enum.GuiState.Press and UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch then
				local now = os.clock()
				if now - lastHover >= HOVER_COOLDOWN then
					lastHover = now
					play("Hover")
				end
			end
		else
			setScale(1)
		end
	end

	button:GetPropertyChangedSignal("GuiState"):Connect(onState)

	-- Hidden while hovered (menu closed by its own button): never reopen at hover size.
	button:GetPropertyChangedSignal("Visible"):Connect(function()
		if not button.Visible then
			setScale(1)
		end
	end)

	-- Another script gave the button its own UIScale: theirs wins.
	button.ChildAdded:Connect(function(child)
		if child:IsA("UIScale") and child.Name ~= SCALE_NAME and scale then
			if tween then
				tween:Cancel()
			end
			scale:Destroy()
			scale = nil
		end
	end)

	button.Activated:Connect(function()
		if off() then
			return
		end
		play(if isBackButton(button) then "Back" else "Click")
	end)
end

local function watch(root: Instance)
	if SKIP_GUIS[root.Name] then
		return
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("GuiButton") then
			hook(descendant)
		end
	end
	root.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("GuiButton") then
			hook(descendant)
		end
	end)
end

local function makeSounds()
	local folder = Instance.new("Folder")
	folder.Name = "UiSounds"
	local sfx = SoundService:FindFirstChild("SFX")
	for name, info in SOUNDS do
		local sound = Instance.new("Sound")
		sound.Name = "Ui" .. name
		sound.SoundId = info.id
		sound.Volume = info.volume
		if sfx and sfx:IsA("SoundGroup") then
			sound.SoundGroup = sfx
		end
		sound.Parent = folder
		sounds[name] = sound
	end
	folder.Parent = SoundService -- Settings puts ungrouped sounds here into the SFX group
end

function ButtonFeedback.OnStart()
	makeSounds()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	for _, gui in playerGui:GetChildren() do
		watch(gui)
	end
	playerGui.ChildAdded:Connect(watch)
end

return ButtonFeedback
