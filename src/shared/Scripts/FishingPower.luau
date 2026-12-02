--[[
	FishingPower: the "TAP TO CAST!" power meter (MainGui.MainFrame.PowerFrame, via Scripts/MainGuiLayout).

	Stepping onto a fishing zone plants the player at the zone's cast stand (the same
	spot the cast uses), locks their movement, frames them with a fixed camera (just
	left of the bar) and hides every other GUI. The meter's marker sweeps up and down
	the bar from +0 (bottom) to +20 (top), ticking as it goes. A tap / click anywhere
	locks it: the caption turns into a rating (PERFECT! / GREAT! / GOOD / OKAY / POOR /
	BAD) coloured to match the bar, with a hit (shake, flash, sound, letterbox bars,
	floating "+X Power"), then the meter hides and onThrow() requests the cast.
	The cast bed ("Running Faster C") starts when the bar appears and keeps playing
	into the throw; leaving without throwing stops it.

	The player stays planted until they throw. After a cast the zone doesn't re-plant
	them until they've left it (the client sends them back to their plot after a catch),
	and the hidden GUI comes back once the cast is over.

	The rainbow worm button (MainGui.TopRightFrame.RainbowWormPurchase) is shown only while the
	meter is up: it appears with the bar and goes on the tap. Clicks on it never count as a tap.
	When a rainbow worm is ready, the marker slides to Configs.RainbowWorms.ForcedPower
	and waits there for the player's tap.

	MainGui resets on spawn, so the frame is looked up again whenever it changes.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FishingZones = require(script.Parent:WaitForChild("FishingZones"))
local BackpackGate = require(script.Parent:WaitForChild("BackpackGate"))
local MainGuiLayout = require(script.Parent:WaitForChild("MainGuiLayout"))
local Progression = require(script.Parent:WaitForChild("Progression"))
local FishingMeter = require(script.Parent:WaitForChild("FishingMeter"))
local RainbowWormsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RainbowWorms"))
local UiSounds = require(script.Parent:WaitForChild("UiSounds"))
local TutorialGate = require(script.Parent:WaitForChild("TutorialGate"))

local FishingPower = {}
FishingPower.__index = FishingPower

local MAX_POWER = Progression.CastMeterMaxPower -- Configs.Progression
local TICK_PITCH_LOW = 0.85 -- tick pitch at +0 ...
local TICK_PITCH_HIGH = 1.45 -- ... rising to this at +20
local RESULT_HOLD = FishingMeter.ResultHold -- how long the rating stays up before the throw starts
local BIG_HIT_POWER = 19 -- +19 / +20 get the big hit sound; anything lower just clicks
local WORM_PAUSE = 0.25 -- a used rainbow worm: LuckClaimed shows for this long ...
local WORM_RISE = 0.6 -- ... then the marker slides up to +20 over this
local CAST_BED_NAME = "CastBed" -- playing copy of "Running Faster C"; the cast adopts this

local function wormReady(): boolean
	return Players.LocalPlayer:GetAttribute(RainbowWormsConfig.ReadyAttribute) == true
end

-- Cast music. Starts with the bar so the bed is already going when the throw begins.
local function stopCastBed()
	local sound = SoundService:FindFirstChild(CAST_BED_NAME)
	if sound then
		sound:Stop()
		sound:Destroy()
	end
end

local function startCastBed()
	local existing = SoundService:FindFirstChild(CAST_BED_NAME)
	if existing and existing:IsA("Sound") then
		existing.Looped = true
		if not existing.Playing then
			existing:Play()
		end
		return
	end
	local template = SoundService:FindFirstChild("Running Faster C")
	if not (template and template:IsA("Sound")) then
		return
	end
	local sound = template:Clone()
	sound.Name = CAST_BED_NAME
	sound.Looped = true
	local volume = sound.Volume
	sound.Volume = 0
	sound.Parent = SoundService
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Volume = volume,
	}):Play()
end

-- Fixed camera while planted, in the cast stand's space (-Z faces the water, +X is the
-- player's right). Shifting the camera right puts the player just left of the bar.
local CAMERA_EYE = Vector3.new(3.3, 4.4, 11)
local CAMERA_LOOK = Vector3.new(3.3, -1.2, -20)

local POP_IN = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local POP_OUT = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local RESULT_PUNCH = TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local RESULT_WOBBLE = TweenInfo.new(0.6, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out)
local FLOAT_IN = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local FLOAT_UP = TweenInfo.new(1.0, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FLOAT_FADE = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local FLASH_FADE = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Best first. Colours follow the bar's segments (green top -> red bottom).
-- punch = caption pop, shake = camera/meter shake (studs-ish), fov = zoom kick (deg),
-- flash = screen flash strength.
FishingPower.RATINGS = {
	{
		min = 18,
		name = "Perfect",
		text = "PERFECT!",
		color = Color3.fromRGB(80, 235, 70),
		punch = 2.3,
		shake = 0.55,
		fov = 9,
		flash = 0.45,
	},
	{
		min = 14,
		name = "Great",
		text = "GREAT!",
		color = Color3.fromRGB(175, 240, 60),
		punch = 2.0,
		shake = 0.4,
		fov = 7,
		flash = 0.35,
	},
	{
		min = 10,
		name = "Good",
		text = "GOOD",
		color = Color3.fromRGB(255, 225, 50),
		punch = 1.75,
		shake = 0.3,
		fov = 5,
		flash = 0.25,
	},
	{
		min = 7,
		name = "Okay",
		text = "OKAY",
		color = Color3.fromRGB(255, 175, 45),
		punch = 1.55,
		shake = 0.22,
		fov = 4,
		flash = 0.2,
	},
	{
		min = 4,
		name = "Poor",
		text = "POOR",
		color = Color3.fromRGB(255, 120, 40),
		punch = 1.45,
		shake = 0.18,
		fov = 3,
		flash = 0.15,
	},
	{
		min = 0,
		name = "Bad",
		text = "BAD",
		color = Color3.fromRGB(240, 55, 50),
		punch = 1.4,
		shake = 0.15,
		fov = 2,
		flash = 0.12,
	},
}

function FishingPower.Rate(power: number)
	for _, rating in FishingPower.RATINGS do
		if power >= rating.min then
			return rating
		end
	end
	return FishingPower.RATINGS[#FishingPower.RATINGS]
end

local function ensureScale(parent: Instance): UIScale
	local scale = parent:FindFirstChild("PowerScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Name = "PowerScale"
		scale.Parent = parent
	end
	return scale :: UIScale
end

-- Plays a copy of a SoundService sound; long ones fade out after `length` seconds.
local function playSound(name: string, volume: number, pitch: number, length: number?)
	local template = SoundService:FindFirstChild(name)
	if not (template and template:IsA("Sound")) then
		return
	end
	local sound = template:Clone()
	sound.Volume = volume
	sound.PlaybackSpeed = pitch
	sound.Looped = false
	sound.Parent = SoundService
	sound:Play()
	local life = length or (sound.TimeLength > 0 and sound.TimeLength / pitch + 0.1) or 3
	if length then
		task.delay(length, function()
			if sound.Parent then
				TweenService:Create(sound, TweenInfo.new(0.4), { Volume = 0 }):Play()
			end
		end)
		life = length + 0.5
	end
	task.delay(life, function()
		sound:Destroy()
	end)
end

type Options = {
	onThrow: () -> (),
	-- The client's shared movement lock (the cast uses it too), so holding the player on
	-- the zone and the cast never save each other's zeros.
	lockMovement: (Humanoid, boolean) -> (),
	onTap: (meterId: number?) -> (),
	onReveal: (() -> ())?,
	onMeterRequest: (wantsMeter: boolean) -> (),
	-- Planted on the zone with the meter up (true) / let go (false); fires on change only.
	-- The client hides other players while planted (Controllers/CastHiding).
	onPlanted: ((planted: boolean) -> ())?,
}

function FishingPower.new(options: Options)
	local self = setmetatable({}, FishingPower)
	self.onThrow = options.onThrow
	self.lockMovement = options.lockMovement
	self.onTap = options.onTap
	self.onReveal = options.onReveal
	self.meterId = nil :: number?
	self.meterStartsAt = nil :: number?
	self.pendingTap = nil :: number?
	self.nextMeterRequestAt = 0
	self.nextCooldownAttemptAt = 0
	self.requestedZone = nil :: BasePart?
	self.onMeterRequest = options.onMeterRequest
	self.onPlanted = options.onPlanted
	self.holding = false -- player is planted at the cast stand
	self.castSeen = false -- a cast happened this visit: don't re-plant until they leave the zone
	self.humanoid = nil :: Humanoid?
	self.cameraBase = nil :: CFrame? -- set while this module owns the camera
	self.baseFov = 70
	self.hiddenGuis = nil :: { [Instance]: boolean }? -- set while other GUI is hidden
	self.lastTick = -1
	self.active = false -- the meter should be up
	self.locked = false -- tapped: showing the rating, throw pending
	self.power = 0
	self.token = 0
	self.shakeAt, self.shakeAmp = 0, 0
	self.frame = nil :: Frame?

	self.inputConn = UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or self:_overWormFrame(input.Position) or self:_detailsOpen() then
			return
		end
		local kind = input.UserInputType
		if
			kind == Enum.UserInputType.MouseButton1
			or kind == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.ButtonR2
			or input.KeyCode == Enum.KeyCode.ButtonX
		then
			self:_tap()
		end
	end)
	self.stepConn = RunService.RenderStepped:Connect(function()
		self:_step()
	end)
	return self
end

------------------------------------------------------------------------
-- Frame lookup and the marker
------------------------------------------------------------------------

-- Finds (and on a fresh MainGui, sets up and hides) the PowerFrame.
function FishingPower:_resolve(): boolean
	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	local mainGui = playerGui and playerGui:FindFirstChild("MainGui")
	local frame = mainGui and MainGuiLayout.Menu(mainGui, "PowerFrame")
	if frame == self.frame then
		return frame ~= nil
	end
	self.frame = frame
	self.ui = nil
	if not frame then
		return false
	end
	local powerBar = frame:FindFirstChild("PowerBar")
	local marker = powerBar and powerBar:FindFirstChild("BarContainer")
	local caption = frame:FindFirstChild("TextLabel")
	if not (powerBar and marker and caption) then
		warn("[FishingPower] PowerFrame is missing PowerBar.BarContainer or TextLabel")
		self.frame = nil
		return false
	end
	local power = powerBar:FindFirstChild("Power")
	local pill = marker:FindFirstChild("Bar")
	self.ui = {
		scale = ensureScale(frame),
		framePos = frame.Position,
		powerBar = powerBar,
		track = if power and power:IsA("GuiObject") then power else powerBar,
		marker = marker,
		pill = pill,
		pillColor = if pill and pill:IsA("GuiObject") then pill.BackgroundColor3 else nil,
		markerX = marker.Position.X,
		value = marker:FindFirstChild("TextLabel"),
		caption = caption,
		captionScale = ensureScale(caption),
		captionText = "TAP TO CAST!",
		captionColor = Color3.new(1, 1, 1),
	}
	-- A new frame means MainGui was (re)built: start hidden; the next show resets it.
	self.shown = false
	frame.Visible = false
	self:_setWormFrame(false)
	return true
end

-- The rainbow worm button, on the same MainGui as the meter.
function FishingPower:_wormFrame(): GuiObject?
	local mainGui = self.frame and self.frame:FindFirstAncestorOfClass("ScreenGui")
	return mainGui and MainGuiLayout.WormPurchase(mainGui)
end

function FishingPower:_setWormFrame(visible: boolean)
	local worm = self:_wormFrame()
	if not worm then
		return
	end
	worm.Visible = visible
	local holder = worm.Parent
	if visible and holder and holder:IsA("GuiObject") then
		MainGuiLayout.ShowNow(holder) -- TopRightFrame may have been slid out by a menu's HUD hold
	end
end

-- True while the Super Lucky Cast details popup (opened from the worm frame) is up: taps
-- then belong to it, not the meter.
function FishingPower:_detailsOpen(): boolean
	local mainGui = self.frame and self.frame:FindFirstAncestorOfClass("ScreenGui")
	local popup = mainGui and MainGuiLayout.Menu(mainGui, "SuperLuckyCastDetailsFrame")
	return popup ~= nil and popup.Visible
end

-- True when a click / touch at this screen position lands on the visible worm frame.
function FishingPower:_overWormFrame(position: Vector3): boolean
	local worm = self:_wormFrame()
	if not (worm and worm.Visible) then
		return false
	end
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return false
	end
	for _, object in playerGui:GetGuiObjectsAtPosition(position.X, position.Y) do
		if object == worm or object:IsDescendantOf(worm) then
			return true
		end
	end
	return false
end

-- Moves the marker so the white pill itself (not its container) touches the very top
-- of the coloured bar at +20 and the very bottom at +0.
function FishingPower:_setPower(power: number)
	local ui = self.ui
	self.power = power
	local along = 1 - power / MAX_POWER -- 0 at the top, 1 at the bottom
	local barHeight = ui.powerBar.AbsoluteSize.Y
	local y
	if barHeight > 0 and ui.pill then
		local trackTop = ui.track.AbsolutePosition.Y
		local trackHeight = ui.track.AbsoluteSize.Y
		local pillHeight = ui.pill.AbsoluteSize.Y
		local pillInset = ui.pill.AbsolutePosition.Y - ui.marker.AbsolutePosition.Y
		local markerTop = trackTop + along * (trackHeight - pillHeight) - pillInset
		y = (markerTop - ui.powerBar.AbsolutePosition.Y) / barHeight
	else
		y = along * (1 - ui.marker.Size.Y.Scale) -- not laid out yet
	end
	ui.marker.Position = UDim2.new(ui.markerX, UDim.new(y, 0))
	local shown = math.round(power)
	if ui.value then
		ui.value.Text = "+" .. shown
	end
	if shown ~= self.lastTick then
		self.lastTick = shown
		if self.shown and not self.locked then
			playSound("LuckTick", 0.35, TICK_PITCH_LOW + (TICK_PITCH_HIGH - TICK_PITCH_LOW) * shown / MAX_POWER)
		end
	end
end

function FishingPower:_show()
	if not self:_resolve() or self.shown then
		return
	end
	local ui = self.ui
	self.shown = true
	self.locked = false
	self.token += 1
	self.wormAt = nil
	ui.caption.Text = ui.captionText
	ui.caption.TextColor3 = ui.captionColor
	ui.caption.Rotation = 0
	ui.captionScale.Scale = 1
	if ui.pill and ui.pillColor then
		ui.pill.BackgroundColor3 = ui.pillColor
	end
	if ui.value then
		ui.value.Visible = true
	end
	self.frame.Position = ui.framePos
	self.lastTick = 0 -- no tick for the starting +0
	self:_setPower(0)
	ui.scale.Scale = 0.5
	self.frame.Visible = true
	TweenService:Create(ui.scale, POP_IN, { Scale = 1 }):Play()
	self:_setWormFrame(true)
	startCastBed()
end

-- keepMusic: the throw is taking over, so the bed keeps playing into the cast.
function FishingPower:_hide(keepMusic: boolean?, immediate: boolean?)
	self.token += 1
	self.locked = false
	self.pendingTap = nil
	self.wormAt = nil
	if not keepMusic then
		stopCastBed()
	end
	self:_setWormFrame(false)
	if immediate then
		self.shown = false
		if self.frame then
			self.frame.Visible = false
		end
		return
	end
	if not self.shown then
		return
	end
	self.shown = false
	local frame, ui = self.frame, self.ui
	if not (frame and ui) then
		return
	end
	local tween = TweenService:Create(ui.scale, POP_OUT, { Scale = 0 })
	tween.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed and not self.shown and self.frame == frame then
			frame.Visible = false
		end
	end)
	tween:Play()
end

function FishingPower:setActive(active: boolean, keepMusic: boolean?)
	self.active = active
	self:_resolve() -- a fresh MainGui starts with the frame showing; hide it even off the zone
	if active then
		self:_show()
	elseif not self.locked then
		self:_hide(keepMusic)
	end
end

------------------------------------------------------------------------
-- Other GUI and the camera while planted
------------------------------------------------------------------------

function FishingPower:_hideGuis()
	if self.hiddenGuis then
		return
	end
	-- Open menus (power slider, shop, index...) close first: their own holds would otherwise
	-- put GUI back mid-cast, or leave it hidden after.
	MainGuiLayout.CloseMenus()
	local hidden = {}
	self.hiddenGuis = hidden
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	for _, gui in playerGui:GetChildren() do
		local keep = gui.Name == "MainGui" or gui.Name == "FishingGui" or gui.Name == "FishingBars"
			or gui.Name == "MessagesGui" -- message banners (they used to live in MainGui)
		if gui:IsA("ScreenGui") and not keep and gui.Enabled then
			hidden[gui] = true
			gui.Enabled = false
		end
	end
	-- Everything on MainGui but the meter (and its flash) goes, stats included.
	local mainGui = playerGui:FindFirstChild("MainGui")
	if mainGui then
		local hold = MainGuiLayout.NewHudHold()
		local keep = {}
		for _, child in mainGui:GetChildren() do
			if child.Name == "PowerFlash" or child.Name == "TopRightFrame" then
				table.insert(keep, child)
			end
		end
		hold:Hide(mainGui, self.frame, { hideStats = true, keep = keep, silent = true })
		self.hudHold = hold
	end
	BackpackGate.Hide("power")
end

function FishingPower:_restoreGuis()
	local hidden = self.hiddenGuis
	if not hidden then
		return
	end
	self.hiddenGuis = nil
	if self.hudHold then
		self.hudHold:Restore()
		self.hudHold = nil
	end
	for object in hidden do
		if object.Parent then
			if object:IsA("ScreenGui") then
				object.Enabled = true
			elseif object:IsA("GuiObject") then
				object.Visible = true
			end
		end
	end
	BackpackGate.Show("power")
end

function FishingPower:_takeCamera(stand: CFrame)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if not self.cameraBase then
		self.baseFov = camera.FieldOfView
	end
	local eye = stand:PointToWorldSpace(CAMERA_EYE)
	self.cameraBase = CFrame.lookAt(eye, stand:PointToWorldSpace(CAMERA_LOOK))
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = self.cameraBase
end

-- release: hand the camera back to the player (false when the cast camera took over).
function FishingPower:_dropCamera(release: boolean)
	if not self.cameraBase then
		return
	end
	self.cameraBase = nil
	local camera = workspace.CurrentCamera
	if camera then
		camera.FieldOfView = self.baseFov
		if release then
			camera.CameraType = Enum.CameraType.Custom
		end
	end
end

------------------------------------------------------------------------
-- Per-frame hold (called by the client's Heartbeat)
------------------------------------------------------------------------

function FishingPower:_setHolding(holding: boolean)
	if self.holding == holding then
		return
	end
	self.holding = holding
	if self.onPlanted then
		self.onPlanted(holding)
	end
end

function FishingPower:_cancelMeterRequest()
	if self.requestedZone then
		self.requestedZone = nil
		self.onMeterRequest(false)
	end
	self.meterId = nil
	self.meterStartsAt = nil
	if self.pendingTap then
		self.pendingTap = nil
		self.locked = false
	end
end

function FishingPower:_releasePlayer(humanoid: Humanoid?)
	if self.holding and humanoid then
		self.lockMovement(humanoid, false)
	end
	self:_setHolding(false)
	self:_dropCamera(true)
	self:_restoreGuis()
end

function FishingPower:closeForBooth()
	self:_cancelMeterRequest()
	self:_releasePlayer(self.humanoid)
	self.active = false
	self:_hide(false, true)

	-- Hide the details synchronously before the booth saves the visibility of other panels.
	local mainGui = self.frame and self.frame:FindFirstAncestorOfClass("ScreenGui")
	local details = mainGui and MainGuiLayout.Menu(mainGui, "SuperLuckyCastDetailsFrame")
	if details then
		details.Visible = false
	end
end

-- Called every frame with the zone the player stands on (or nil). Plants and locks the
-- player at the zone's cast stand and shows the meter. While casting, the cast owns the
-- player and camera; the other GUI stays hidden until the cast is over.
function FishingPower:hold(zone: BasePart?, humanoid: Humanoid?, root: BasePart?, casting: boolean)
	if humanoid ~= self.humanoid then
		-- New character: whatever we held belonged to the old one.
		self.humanoid = humanoid
		self:_cancelMeterRequest()
		self:_setHolding(false)
		self.castSeen = false
		self:_dropCamera(true)
		self:_restoreGuis()
	end
	if casting then
		self.castSeen = true
		self:_cancelMeterRequest()
		self:_setHolding(false)
		self:_dropCamera(false) -- the cast camera has it now
		self:setActive(false, true) -- the cast keeps the bed that started with the bar
		return
	end
	if zone then
		local mainGui = self.frame and self.frame:FindFirstAncestorOfClass("ScreenGui")
		if mainGui and MainGuiLayout.IsBoothMenuOpen(mainGui) then
			zone = nil
		end
	end
	-- During the tutorial the zone only plants you in its fishing steps (Configs/Tutorial); the
	-- error shows once per visit.
	if zone and not self.holding and not TutorialGate.Allowed("Fishing") then
		if not self.tutorialWarned then
			self.tutorialWarned = true
			TutorialGate.Check("Fishing")
		end
		zone = nil
	elseif not zone then
		self.tutorialWarned = false
	end
	local canRequest = humanoid ~= nil and root ~= nil and zone ~= nil and not self.castSeen
	if not canRequest then
		self:_cancelMeterRequest()
	elseif self.requestedZone ~= zone then
		self:_cancelMeterRequest()
		self.requestedZone = zone
		self.nextMeterRequestAt = 0
	end
	if not (humanoid and root) or not zone or not self.meterId then
		if self.requestedZone and os.clock() >= self.nextMeterRequestAt then
			self.nextMeterRequestAt = os.clock() + 0.45
			self.onMeterRequest(true)
		end
		if not zone then
			self.castSeen = false
		end
		self:_releasePlayer(humanoid)
		self:setActive(false)
		return
	end

	if not self.holding then
		local stand = FishingZones.GetCastStand(zone, humanoid.HipHeight + root.Size.Y / 2)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.CFrame = stand
		self:_setHolding(true)
		self:_takeCamera(stand)
		self:_hideGuis()
	end
	self.lockMovement(humanoid, true) -- no-op once locked
	-- No animal in hand while casting (the only Tools are held creatures; the rod isn't one).
	local character = humanoid.Parent
	if character and character:FindFirstChildOfClass("Tool") then
		humanoid:UnequipTools()
	end
	self:setActive(true)
end

function FishingPower:_step()
	local now = os.clock()
	local shake = 0
	if self.shakeAmp > 0 then
		local k = 1 - (now - self.shakeAt) / 0.4
		if k <= 0 then
			self.shakeAmp = 0
		else
			shake = self.shakeAmp * k * k
		end
	end

	-- Hold the camera still (plus the hit's shake and zoom kick).
	local camera = workspace.CurrentCamera
	if self.cameraBase and camera then
		camera.CameraType = Enum.CameraType.Scriptable
		local cf = self.cameraBase
		local fov = self.baseFov
		if shake > 0 then
			local t = now * 45
			cf *= CFrame.new(math.noise(t, 0.3) * shake, math.noise(0.7, t) * shake, 0) * CFrame.Angles(
				0,
				0,
				math.noise(t, 2.1) * shake * 0.08
			)
			fov -= (self.fovKick or 0) * (shake / self.shakeAmp0)
		end
		camera.CFrame = cf
		camera.FieldOfView = fov
	end

	if not self.shown or not self.ui then
		return
	end
	if not self.frame.Parent then
		self.frame = nil
		self.shown = false
		return
	end
	-- The meter rattles with the hit.
	local ui = self.ui
	if shake > 0 then
		local px = shake * 24
		self.frame.Position = ui.framePos
			+ UDim2.fromOffset(math.noise(now * 50, 5.5) * px, math.noise(9.1, now * 50) * px)
	elseif self.frame.Position ~= ui.framePos then
		self.frame.Position = ui.framePos
	end
	if self.locked then
		return
	end
	-- Hold at the forced power until the player taps.
	if wormReady() then
		if not self.wormAt then
			self.wormAt, self.wormFrom = now, self.power
			-- Charge-up sound as the marker starts sliding up (Scripts/UiSounds "WormRise").
			local startedAt = now
			task.delay(WORM_PAUSE, function()
				if self.wormAt == startedAt then
					UiSounds.Play("WormRise")
				end
			end)
		end
		local k = math.clamp((now - self.wormAt - WORM_PAUSE) / WORM_RISE, 0, 1)
		local eased = 1 - (1 - k) ^ 3
		self:_setPower(self.wormFrom + (RainbowWormsConfig.ForcedPower - self.wormFrom) * eased)
		return
	end
	self.wormAt = nil
	local elapsed = if self.meterStartsAt then workspace:GetServerTimeNow() - self.meterStartsAt else 0
	self:_setPower(FishingMeter.PowerAt(elapsed))
end

------------------------------------------------------------------------
-- The tap and its hit
------------------------------------------------------------------------

function FishingPower:_flash(color: Color3, strength: number)
	local mainGui = self.frame and self.frame:FindFirstAncestorOfClass("ScreenGui")
	if not mainGui then
		return
	end
	local flash = Instance.new("Frame")
	flash.Name = "PowerFlash"
	flash.BorderSizePixel = 0
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), 0.45)
	flash.BackgroundTransparency = 1 - strength
	flash.ZIndex = 1000
	flash.Active = false
	flash.Parent = mainGui
	local tween = TweenService:Create(flash, FLASH_FADE, { BackgroundTransparency = 1 })
	tween.Completed:Once(function()
		flash:Destroy()
	end)
	tween:Play()
end

-- "+X Power" pops out beside the marker and drifts up.
function FishingPower:_floatPower(power: number, color: Color3)
	local ui, frame = self.ui, self.frame
	local anchor = ui.value or ui.marker
	local frameSize = frame.AbsoluteSize
	if frameSize.X <= 0 then
		return
	end
	local center = anchor.AbsolutePosition + anchor.AbsoluteSize / 2 - frame.AbsolutePosition
	local x = (ui.marker.AbsolutePosition.X + ui.marker.AbsoluteSize.X - frame.AbsolutePosition.X) / frameSize.X
	local y = center.Y / frameSize.Y

	local label = Instance.new("TextLabel")
	label.Name = "PowerFloat"
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.Position = UDim2.fromScale(x + 0.02, y)
	label.Size = UDim2.fromScale(0.62, 0.075)
	label.FontFace = ui.caption.FontFace
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = "+" .. power .. " Power"
	label.TextColor3 = color
	label.TextTransparency = 1
	label.ZIndex = 20
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Thickness = 3
	stroke.Transparency = 1
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Scale = 0.4
	scale.Parent = label
	label.Parent = frame

	TweenService:Create(label, FLOAT_IN, { TextTransparency = 0 }):Play()
	TweenService:Create(stroke, FLOAT_IN, { Transparency = 0 }):Play()
	TweenService:Create(scale, FLOAT_IN, { Scale = 1 }):Play()
	TweenService:Create(label, FLOAT_UP, { Position = UDim2.fromScale(x + 0.02, y - 0.09) }):Play()
	task.delay(RESULT_HOLD - 0.4, function()
		TweenService:Create(label, FLOAT_FADE, { TextTransparency = 1 }):Play()
		TweenService:Create(stroke, FLOAT_FADE, { Transparency = 1 }):Play()
	end)
	task.delay(RESULT_HOLD + 0.2, function()
		label:Destroy()
	end)
end

function FishingPower:restartMeter()
	self:_cancelMeterRequest()
	self.locked = false
end

function FishingPower:openMeter(id: number, startsAt: number, character: Model, zone: BasePart)
	if self.requestedZone and self.requestedZone == zone and self.humanoid and self.humanoid.Parent == character
		and not self.pendingTap and (not self.meterId or id > self.meterId)
	then
		self.meterId = id
		self.meterStartsAt = startsAt
	end
end

function FishingPower:_tap()
	local meterId, startsAt = self.meterId, self.meterStartsAt
	if not meterId then
		local now = os.clock()
		if self.requestedZone and now >= self.nextCooldownAttemptAt then
			self.nextCooldownAttemptAt = now + 1
			self.onTap(nil)
		end
		return
	end
	if not self.shown or self.locked or not self.active or not self.ui or not startsAt then
		return
	end
	if workspace:GetServerTimeNow() - startsAt < FishingMeter.TapGrace then
		return
	end
	self.locked = true
	self.pendingTap = meterId
	self.onTap(meterId)
	local token = self.token
	task.delay(2.5, function()
		if self.token == token and self.pendingTap == meterId then
			self.pendingTap = nil
			self.locked = false
		end
	end)
end

function FishingPower:resolveTap(meterId: number, power: number?): boolean
	if self.pendingTap ~= meterId or not self.shown or not self.ui then
		return false
	end
	self.pendingTap = nil
	if power == nil then
		self.locked = false
		return false
	end
	self:_setWormFrame(false)
	self:_setPower(power)
	local rating = FishingPower.Rate(power)
	local ui = self.ui

	-- Caption slams in big and wobbles.
	ui.caption.Text = rating.text
	ui.caption.TextColor3 = rating.color
	ui.captionScale.Scale = rating.punch
	ui.caption.Rotation = if math.random() < 0.5 then -9 else 9
	TweenService:Create(ui.captionScale, RESULT_PUNCH, { Scale = 1 }):Play()
	TweenService:Create(ui.caption, RESULT_WOBBLE, { Rotation = 0 }):Play()

	-- Marker lights up in the rating colour; the small "+N" makes way for "+X Power".
	if ui.pill then
		ui.pill.BackgroundColor3 = rating.color
	end
	if ui.value then
		ui.value.Visible = false
	end
	self:_floatPower(power, rating.color)

	-- Hit: shake, zoom kick, flash, sound, letterbox bars.
	self.shakeAt, self.shakeAmp, self.shakeAmp0, self.fovKick = os.clock(), rating.shake, rating.shake, rating.fov
	self:_flash(rating.color, rating.flash)
	if power >= BIG_HIT_POWER then
		playSound("RevealImpact", 0.9, 1.1, 1.1)
		playSound("RevealSparkle", 0.55, 1)
	else
		playSound("PowerClick", 0.7, 1)
	end
	if self.onReveal then
		task.spawn(self.onReveal)
	end

	local token = self.token
	task.delay(RESULT_HOLD, function()
		if token ~= self.token then
			return
		end
		local stillActive = self.active
		self:_hide(true) -- bed keeps playing; the cast adopts it
		if stillActive then
			self.onThrow()
		end
	end)
	return true
end

function FishingPower:destroy()
	self:_cancelMeterRequest()
	self:_setHolding(false)
	self.inputConn:Disconnect()
	self.stepConn:Disconnect()
	self:_hide()
	self:_dropCamera(true)
	self:_restoreGuis()
end

return FishingPower
