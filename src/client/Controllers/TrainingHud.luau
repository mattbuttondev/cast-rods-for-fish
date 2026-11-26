--[[
	TrainingHud (client)
	The levelling HUD (MainGui.MainFrame.LevellingFrame), shown only while the local player is
	training on their pad (the server has set their character's PadTarget attribute).

		LevelProgressionFrame   "Level N", XP / required and the fill (Data.level / Data.xp,
		                        Scripts/Progression); STOP leaves the pad (Controllers/TrainingPads)
		Zone.DoubleTapButton    pops up at a random spot in the Zone every few seconds; if not
		                        tapped it flashes and times out (Configs.TrainingZones Bonus*). A
		                        tap bursts it and asks the server for the x2 bonus (purple popup)
		Zone.XP                 template: every XP gain floats a copy "+N XP" up and fades it
		                        Popups and the tap button go anywhere inside the Zone, each away
		                        from wherever the last few landed (Local.PickSpot)
		Announcement            "LEVEL UP!" + "Throw Power +N" on levelling up (XP only comes from
		                        training, so this is the only level-up message)

	Display only: XP is paid and checked by the server (Services/TrainingPads, Leveling).
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local NumberFormat = require(Scripts:WaitForChild("NumberFormat"))
local Progression = require(Scripts:WaitForChild("Progression"))
local TrainingZonesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("TrainingZones"))
local TrainingPads = require(script.Parent:WaitForChild("TrainingPads"))

local TRAINING_ATTRIBUTE = "PadTarget"
local FILL_TWEEN = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local POP_IN = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local POP_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local FLOAT_TIME = 1.1
local FLOAT_RISE = 0.18 -- of the Zone's height
local ANNOUNCE_HOLD = 1.8
local TAP_BURST_TIME = 0.28
local FLASH_STEP_SLOW, FLASH_STEP_FAST = 0.4, 0.2 -- seconds between blinks: start / end of the flash
local WIGGLE_EVERY = 1.3 -- seconds between the icon's wiggles while the button is up
local WIGGLE_ANGLES = { -14, 12, -8, 5, 0 } -- one wiggle, a quick tween to each in turn
local WIGGLE_STEP = 0.07
local BONUS_LIGHT = Color3.fromRGB(235, 170, 255)
local BONUS_GRADIENT = ColorSequence.new(BONUS_LIGHT, Color3.fromRGB(140, 40, 225)) -- tap bonus "+XP"

local player = Players.LocalPlayer

type Ui = {
	frame: GuiObject,
	fill: GuiObject?,
	level: TextLabel?,
	progress: TextLabel?,
	stop: GuiButton?,
	zone: GuiObject?,
	tap: GuiButton?,
	tapScale: UIScale?,
	xpTemplate: TextLabel?,
	announcement: GuiObject?,
	announceScale: UIScale?,
	levelUp: TextLabel?,
	throwPower: TextLabel?,
}

Local.Ui = nil :: Ui?
Local.Training = false
Local.LastLevel = 1
Local.TapToken = 0 -- bumps whenever the tap button's schedule restarts
Local.Tapped = false -- the showing button has been tapped (bursting)
Local.TapShow = 0 -- counts each time the button pops up (one wiggle loop per showing)
Local.AnnounceToken = 0

function Local.Read(value: any, default: number): number
	local ok, result = pcall(function()
		return value()
	end)
	if ok and typeof(result) == "number" and result == result and math.abs(result) ~= math.huge then
		return result
	end
	return default
end

function Local.Find(parent: Instance?, name: string, class: string): any
	local found = parent and parent:FindFirstChild(name)
	return if found and found:IsA(class) then found else nil
end

function Local.EnsureScale(object: GuiObject?): UIScale?
	if not object then
		return nil
	end
	local scale = object:FindFirstChildOfClass("UIScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Parent = object
	end
	return scale
end

-- The LevellingFrame of the current MainGui (rebound if MainGui is rebuilt).
function Local.GetUi(): Ui?
	local current = Local.Ui
	if current and current.frame:IsDescendantOf(player) then
		return current
	end
	local playerGui = player:FindFirstChild("PlayerGui")
	local mainGui = playerGui and playerGui:FindFirstChild("MainGui")
	local holder = mainGui and mainGui:FindFirstChild("MainFrame")
	local frame = Local.Find(holder, "LevellingFrame", "GuiObject")
	if not frame then
		return nil
	end
	local progression = frame:FindFirstChild("LevelProgressionFrame")
	local bar = progression and progression:FindFirstChild("LevelProgressBar")
	local container = bar and bar:FindFirstChild("ProgressBarContainer")
	local zone = Local.Find(frame, "Zone", "GuiObject")
	local announcement = Local.Find(frame, "Announcement", "GuiObject")
	local ui: Ui = {
		frame = frame,
		fill = Local.Find(container, "Progress", "GuiObject"),
		level = Local.Find(container, "Level", "TextLabel"),
		progress = Local.Find(container, "LevelProgress", "TextLabel"),
		stop = Local.Find(progression, "StopButton", "GuiButton"),
		zone = zone,
		tap = Local.Find(zone, "DoubleTapButton", "GuiButton"),
		xpTemplate = Local.Find(zone, "XP", "TextLabel"),
		announcement = announcement,
		levelUp = Local.Find(announcement, "LevelUp", "TextLabel"),
		throwPower = Local.Find(announcement, "ThrowPower", "TextLabel"),
	}
	ui.tapScale = Local.EnsureScale(ui.tap)
	ui.announceScale = Local.EnsureScale(ui.announcement)
	frame.Visible = false
	if ui.tap then
		ui.tap.Visible = false
		ui.tap.Activated:Connect(Local.OnTap)
	end
	if ui.xpTemplate then
		ui.xpTemplate.Visible = false
	end
	if ui.announcement then
		ui.announcement.Visible = false
	end
	if ui.stop then
		ui.stop.Activated:Connect(function()
			TrainingPads.Stop()
		end)
	end
	Local.Ui = ui
	Local.Paint(false)
	return ui
end

------------------------------------------------------------------------
-- Level bar
------------------------------------------------------------------------

function Local.Paint(animate: boolean)
	local ui = Local.Ui
	if not ui then
		return
	end
	local level = Progression:ClampLevel(Local.Read(Data.client.level, 1))
	local xp = math.max(0, Local.Read(Data.client.xp, 0))
	local required = Progression:GetRequiredXP(level)
	local maxed = Progression:IsAtMaxLevel(level)
	local fraction = if maxed then 1 else math.clamp(xp / required, 0, 1)
	if ui.level then
		ui.level.Text = `Level {NumberFormat.Abbreviate(level)}`
	end
	if ui.progress then
		ui.progress.Text = if maxed then "MAX" else `{NumberFormat.Abbreviate(xp)}/{NumberFormat.Abbreviate(required)}`
	end
	local fill = ui.fill
	if fill then
		local size = UDim2.new(fraction, 0, fill.Size.Y.Scale, fill.Size.Y.Offset)
		fill.Visible = fraction > 0
		if animate and ui.frame.Visible then
			TweenService:Create(fill, FILL_TWEEN, { Size = size }):Play()
		else
			fill.Size = size
		end
	end
end

------------------------------------------------------------------------
-- Tap bonus
------------------------------------------------------------------------

function Local.HideTap()
	local ui = Local.Ui
	if ui and ui.tap then
		ui.tap.Visible = false
	end
end

-- Spots in the Zone: each popup / tap button goes somewhere it fits entirely inside the Zone,
-- picked as the farthest of a few random tries from everything placed in the last few seconds,
-- so nothing lands in or around the same place twice in a row.
local SPOT_TRIES = 20
local SPOT_MEMORY = 4 -- seconds a placed spot is avoided
Local.Recent = {} :: { { at: Vector2, time: number } }

-- Top-left (in Zone pixels) for a w x h box; `topRoom` keeps that much space above it (a popup
-- floats up by that much and must stay inside).
function Local.PickSpot(zone: Vector2, size: Vector2, topRoom: number?): Vector2
	local now = os.clock()
	for index = #Local.Recent, 1, -1 do
		if now - Local.Recent[index].time > SPOT_MEMORY then
			table.remove(Local.Recent, index)
		end
	end
	local maxX = math.max(zone.X - size.X, 0)
	local maxY = math.max(zone.Y - size.Y, 0)
	local minY = math.min(topRoom or 0, maxY)
	local best, bestScore = Vector2.new(maxX / 2, (minY + maxY) / 2), -1
	for _ = 1, SPOT_TRIES do
		local corner = Vector2.new(math.random() * maxX, minY + math.random() * (maxY - minY))
		local centre = corner + size / 2
		local score = math.huge
		for _, recent in Local.Recent do
			score = math.min(score, (recent.at - centre).Magnitude)
		end
		if score > bestScore then
			best, bestScore = corner, score
		end
	end
	table.insert(Local.Recent, { at = best + size / 2, time = now })
	return best
end

function Local.ToScale(zone: Vector2, corner: Vector2): UDim2
	return UDim2.fromScale(if zone.X > 0 then corner.X / zone.X else 0, if zone.Y > 0 then corner.Y / zone.Y else 0)
end

-- The tap button's size without its pop-in UIScale.
function Local.TapSize(ui: Ui): Vector2
	local size = (ui.tap :: GuiObject).AbsoluteSize
	local scale = if ui.tapScale then ui.tapScale.Scale else 1
	return if scale > 0.01 then size / scale else size
end

-- The button and everything on it (icon, "x2") fade together: 0 = solid, 1 = gone.
function Local.SetTapAlpha(ui: Ui, alpha: number)
	local tap = ui.tap
	if not tap then
		return
	end
	for _, object in tap:GetDescendants() do
		if object:IsA("ImageLabel") then
			object.ImageTransparency = alpha
		elseif object:IsA("TextLabel") then
			object.TextTransparency = alpha
		elseif object:IsA("UIStroke") then
			object.Transparency = alpha
		end
	end
	if tap:IsA("ImageButton") then
		tap.ImageTransparency = alpha
	end
end

-- Waits a random delay, pops the button up somewhere in the Zone, and if it isn't tapped it
-- flashes for the last BonusFlashTime seconds of BonusShowTime and disappears. Repeats while
-- training. A tap (or leaving) restarts the schedule.
function Local.ScheduleTap()
	Local.TapToken += 1
	local token = Local.TapToken
	Local.HideTap()
	task.spawn(function()
		while Local.Training and token == Local.TapToken do
			local low = TrainingZonesConfig.BonusDelayMin or 3
			local high = math.max(TrainingZonesConfig.BonusDelayMax or 6, low)
			task.wait(low + math.random() * (high - low))
			if not Local.Training or token ~= Local.TapToken then
				return
			end
			local ui = Local.Ui
			local tap = ui and ui.tap
			if not (ui and tap) then
				return
			end
			if ui.zone then
				local zone = ui.zone.AbsoluteSize
				tap.Position = Local.ToScale(zone, Local.PickSpot(zone, Local.TapSize(ui)))
			end
			Local.Tapped = false
			tap.Rotation = 0
			Local.TapShow += 1
			Local.Wiggle(tap, token, Local.TapShow)
			Local.SetTapAlpha(ui, 0)
			tap.Visible = true
			if ui.tapScale then
				ui.tapScale.Scale = 0.3
				TweenService:Create(ui.tapScale, POP_IN, { Scale = 1 }):Play()
			end

			local showTime = TrainingZonesConfig.BonusShowTime or 4
			local flashTime = math.clamp(TrainingZonesConfig.BonusFlashTime or 1.5, 0, showTime)
			task.wait(showTime - flashTime)
			-- Timing out: blink, faster towards the end (still tappable while it blinks).
			local flashStart = os.clock()
			local dim = false
			while token == Local.TapToken and os.clock() - flashStart < flashTime do
				dim = not dim
				Local.SetTapAlpha(ui, if dim then 0.75 else 0)
				local left = 1 - (os.clock() - flashStart) / flashTime
				task.wait(FLASH_STEP_FAST + (FLASH_STEP_SLOW - FLASH_STEP_FAST) * left)
			end
			if token ~= Local.TapToken then
				return
			end
			Local.SetTapAlpha(ui, 0)
			Local.HideTap()
		end
	end)
end

-- Every WIGGLE_EVERY seconds the hand icon gives a quick wiggle, until the button goes.
function Local.Wiggle(tap: GuiObject, token: number, show: number)
	local icon = tap:FindFirstChild("Icon")
	if not (icon and icon:IsA("GuiObject")) then
		return
	end
	icon.Rotation = 0
	task.spawn(function()
		while true do
			task.wait(WIGGLE_EVERY)
			for _, angle in WIGGLE_ANGLES do
				if token ~= Local.TapToken or show ~= Local.TapShow or not tap.Visible or Local.Tapped then
					icon.Rotation = 0
					return
				end
				TweenService:Create(icon, TweenInfo.new(WIGGLE_STEP, Enum.EasingStyle.Sine), { Rotation = angle }):Play()
				task.wait(WIGGLE_STEP)
			end
		end
	end)
end

-- Tap burst: the button squashes, punches out bigger, tilts and fades, while a ring blasts out
-- from its centre.
function Local.PlayTapBurst(ui: Ui)
	local tap = ui.tap :: GuiButton
	local zoneFrame = ui.zone
	if zoneFrame then
		local zone = zoneFrame.AbsoluteSize
		local size = Local.TapSize(ui)
		local centre = tap.AbsolutePosition - zoneFrame.AbsolutePosition + tap.AbsoluteSize / 2
		local ring = Instance.new("Frame")
		ring.Name = "TapRing"
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = Local.ToScale(zone, centre)
		ring.Size = UDim2.fromOffset(size.X * 0.6, size.X * 0.6)
		ring.BackgroundColor3 = BONUS_LIGHT
		ring.BackgroundTransparency = 0.45
		ring.ZIndex = math.max(tap.ZIndex - 1, 1)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = ring
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.new(1, 1, 1)
		stroke.Thickness = 6
		stroke.Parent = ring
		ring.Parent = zoneFrame
		local blast = TweenInfo.new(TAP_BURST_TIME * 1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(ring, blast, { Size = UDim2.fromOffset(size.X * 2, size.X * 2), BackgroundTransparency = 1 }):Play()
		TweenService:Create(stroke, blast, { Transparency = 1, Thickness = 1 }):Play()
		task.delay(TAP_BURST_TIME * 1.3 + 0.05, function()
			ring:Destroy()
		end)
	end
	local burst = TweenInfo.new(TAP_BURST_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	if ui.tapScale then
		ui.tapScale.Scale = 0.8 -- squash on the press, then punch out
		TweenService:Create(ui.tapScale, burst, { Scale = 1.5 }):Play()
	end
	TweenService:Create(tap, burst, { Rotation = if math.random() < 0.5 then -18 else 18 }):Play()
	local holder = Instance.new("NumberValue")
	holder.Value = 0
	holder.Changed:Connect(function(alpha)
		Local.SetTapAlpha(ui, alpha)
	end)
	local fade = TweenService:Create(holder, TweenInfo.new(TAP_BURST_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Value = 1 })
	fade.Completed:Once(function()
		holder:Destroy()
	end)
	fade:Play()
end

function Local.OnTap()
	local ui = Local.Ui
	if not (Local.Training and ui and ui.tap and ui.tap.Visible) or Local.Tapped then
		return
	end
	Local.Tapped = true
	Local.TapToken += 1 -- stops the timeout / flashing
	local token = Local.TapToken
	Local.SetTapAlpha(ui, 0)
	TrainingPads.RequestBonus()
	Local.PlaySound("RevealSparkle", 0.35)
	Local.PlayTapBurst(ui)
	task.delay(TAP_BURST_TIME, function()
		if token ~= Local.TapToken then
			return
		end
		if Local.Training then
			Local.ScheduleTap() -- hides the button and starts the next wait
		else
			Local.HideTap()
		end
	end)
end

-- "+N XP" floats up and fades, from a fresh spot in the Zone (Local.PickSpot). A tap bonus's
-- popup is purple.
function Local.ShowXpPopup(amount: number, isBonus: boolean)
	if not Local.Training then
		return
	end
	local ui = Local.Ui
	local template = ui and ui.xpTemplate
	local zoneFrame = ui and ui.zone
	if not (ui and template and zoneFrame) then
		return
	end
	local popup = template:Clone()
	popup.Name = "XpPopup"
	popup.Text = `+{NumberFormat.Abbreviate(math.floor(amount + 0.5))} XP`
	if isBonus then
		local gradient = popup:FindFirstChildOfClass("UIGradient")
		if not gradient then
			gradient = Instance.new("UIGradient")
			gradient.Rotation = 90
			gradient.Parent = popup
		end
		gradient.Color = BONUS_GRADIENT
		popup.TextColor3 = Color3.new(1, 1, 1)
	end
	-- Parented see-through for a frame so its automatic width is known before placing it.
	local stroke = popup:FindFirstChildOfClass("UIStroke")
	local strokeTransparency = if stroke then stroke.Transparency else 0
	local textTransparency = popup.TextTransparency
	popup.TextTransparency = 1
	if stroke then
		stroke.Transparency = 1
	end
	popup.Visible = true
	popup.Parent = zoneFrame
	task.wait()
	if not popup.Parent then
		return
	end
	local zone = zoneFrame.AbsoluteSize
	popup.Position = Local.ToScale(zone, Local.PickSpot(zone, popup.AbsoluteSize, FLOAT_RISE * zone.Y))
	popup.TextTransparency = textTransparency
	if stroke then
		stroke.Transparency = strokeTransparency
	end
	local goal = popup.Position - UDim2.fromScale(0, FLOAT_RISE)
	TweenService:Create(popup, TweenInfo.new(FLOAT_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = goal }):Play()
	local fade = TweenInfo.new(FLOAT_TIME * 0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, FLOAT_TIME * 0.55)
	TweenService:Create(popup, fade, { TextTransparency = 1 }):Play()
	if stroke then
		TweenService:Create(stroke, fade, { Transparency = 1 }):Play()
	end
	task.delay(FLOAT_TIME + 0.1, function()
		popup:Destroy()
	end)
end

------------------------------------------------------------------------
-- Level-up announcement
------------------------------------------------------------------------

function Local.PlaySound(name: string, volume: number)
	local template = SoundService:FindFirstChild(name)
	if not (template and template:IsA("Sound")) then
		return
	end
	local sound = template:Clone()
	sound.Volume = volume
	sound.Looped = false
	sound.Parent = SoundService
	sound:Play()
	task.delay(4, function()
		sound:Destroy()
	end)
end

function Local.Announce(fromLevel: number, toLevel: number)
	local ui = Local.Ui
	local announcement = ui and ui.announcement
	if not (ui and announcement) then
		return
	end
	Local.AnnounceToken += 1
	local token = Local.AnnounceToken
	local gained = toLevel - fromLevel
	local power = Progression:GetPower(toLevel) - Progression:GetPower(fromLevel)
	if ui.levelUp then
		ui.levelUp.Text = if gained > 1 then `LEVEL UP! x{NumberFormat.Abbreviate(gained)}` else "LEVEL UP!"
	end
	if ui.throwPower then
		ui.throwPower.Text = `Throw Power +{NumberFormat.Abbreviate(power)}`
	end
	announcement.Visible = true
	if ui.announceScale then
		ui.announceScale.Scale = 0.4
		TweenService:Create(ui.announceScale, POP_IN, { Scale = 1 }):Play()
	end
	Local.PlaySound("RevealSparkle", 0.5)
	task.delay(ANNOUNCE_HOLD, function()
		if token ~= Local.AnnounceToken then
			return
		end
		if not ui.announceScale then
			announcement.Visible = false
			return
		end
		local out = TweenService:Create(ui.announceScale, POP_OUT, { Scale = 0 })
		out.Completed:Once(function()
			if token == Local.AnnounceToken then
				announcement.Visible = false
			end
		end)
		out:Play()
	end)
end

function Local.OnLevelChanged()
	local level = Progression:ClampLevel(Local.Read(Data.client.level, 1))
	local last = Local.LastLevel
	Local.LastLevel = level
	if Local.Training and level > last then
		Local.Announce(last, level)
	end
	Local.Paint(false)
end

------------------------------------------------------------------------
-- Training on / off
------------------------------------------------------------------------

function Local.IsTraining(): boolean
	local character = player.Character
	return character ~= nil and character:GetAttribute(TRAINING_ATTRIBUTE) ~= nil
end

function Local.SetTraining(on: boolean)
	if on == Local.Training then
		return
	end
	Local.Training = on
	local ui = Local.GetUi()
	if on then
		if ui then
			ui.frame.Visible = true
			Local.Paint(false)
		end
		Local.ScheduleTap()
	else
		Local.TapToken += 1
		Local.AnnounceToken += 1
		if ui then
			ui.frame.Visible = false
			if ui.tap then
				ui.tap.Visible = false
			end
			if ui.announcement then
				ui.announcement.Visible = false
			end
		end
	end
end

function Shared.OnStart()
	Local.LastLevel = Progression:ClampLevel(Local.Read(Data.client.level, 1))
	Local.GetUi()

	Data.client.xp.Changed(function()
		Local.Paint(true)
	end)
	Data.client.level.Changed(Local.OnLevelChanged)
	TrainingPads.OnXp(Local.ShowXpPopup)

	-- Follows the attribute every frame (covers respawns and MainGui rebuilds), and keeps the
	-- frame hidden when not training even if a menu's HUD hold puts it back.
	RunService.Heartbeat:Connect(function()
		Local.SetTraining(Local.IsTraining())
		if not Local.Training then
			local ui = Local.Ui
			if ui and ui.frame.Visible then
				ui.frame.Visible = false
			end
		elseif not (Local.Ui and Local.Ui.frame:IsDescendantOf(player)) then
			local ui = Local.GetUi()
			if ui then
				ui.frame.Visible = true
			end
		end
	end)
end

return Shared
