--[[
	Notify (client)
	Pop-up messages at the top of the screen, built from the banner templates in
	MessagesGui.MessageFrame (SuccessMessage, ErrorMessage, NoticeMessage, GenericMessage). The templates themselves stay
	hidden; each message is a copy that expands in, stays a moment and shrinks and fades away. MessageFrame's
	UIListLayout stacks them. At most MAX_SHOWN are on screen; later ones wait in a queue and
	show, in order, as earlier ones go.

		Notify.Success("Sold for $360!")
		Notify.Error("Not enough money!")
		Notify.Notice("...")

	Success and Error banners play their sound from Scripts/UiSounds as they appear (queued
	ones when they actually show; a burst plays once). Pass a UiSounds name as the last
	argument to play that instead ("Purchase" for money banners like "Sold for $X!"), or "None"
	for no sound:  Notify.Success("Sold for $360!", "Purchase")

	The server sends them with Services/Notifications (Remotes.Notify, wired up by
	Controllers/Notifications).

	Announcements (NewBaitAnnouncement, NewZoneAnnouncement, NewPlotAnnouncement, OfflineEarningsReminder) take priority: they go straight to
	the top of the list (never queued, not counted against MAX_SHOWN), run their Timer bar down
	over `duration` seconds and then shrink away; the header's CloseButton closes early. A new
	announcement of the same kind replaces the one showing. `configure(banner, close)` fills in
	the copy and wires its buttons.

		local close = Notify.Announce("NewBaitAnnouncement", 10, function(banner, close) ... end)

	Boosts and Rainbow Worm gifts share one slot. A new one immediately removes the previous
	banner and restarts a running lucky-catch cooldown. Only the latest is kept during a cast.

	Plot, Zone, and Bait announcements are skipped during the tutorial.

	Admin messages and the countdown move below the zone title while the bobber is in flight.
	Both are hidden during the catch reveal. Other notifications wait until the cast is over
	(announcements with their full duration; a newer one of the same kind replaces a held one).
	Announce still returns a close function straight away: calling it before the banner shows
	drops it.
]]

local Shared = {}

local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AnnouncementConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Announcements"))

local CastGate = require(script.Parent:WaitForChild("CastGate"))
local TutorialGate = require(script.Parent:WaitForChild("TutorialGate"))
local MainGuiLayout = require(script.Parent:WaitForChild("MainGuiLayout"))
local UiSounds = require(script.Parent:WaitForChild("UiSounds"))
local AnnouncementRichText = require(script.Parent:WaitForChild("AnnouncementRichText"))
local Countdown = require(script.Parent:WaitForChild("Countdown"))

local MESSAGES_GUI = "MessagesGui" -- the banners' own ScreenGui ...
local MESSAGES_HOLDER = "MessageFrame" -- ... and the frame in it (older places: MainGui.MessageFrame)
-- Banners draw over every other GUI (menus ~7, MoneyFly 50, Tutorial 100, hotbar 120).
local MESSAGES_DISPLAY_ORDER = 200
local TEMPLATES = { Success = "SuccessMessage", Error = "ErrorMessage", Notice = "NoticeMessage", RecoveredCatch = "NoticeMessage", Generic = "GenericMessage", AdminMessage = "AdminMessage" }
local ANNOUNCEMENTS = { "NewBaitAnnouncement", "NewZoneAnnouncement", "NewPlotAnnouncement", "OfflineEarningsReminder" }
local ADMIN_ANNOUNCEMENTS = {
	LuckBoostAnnouncement = true,
	CashBoostAnnouncement = true,
	CashBoostAnnouncment = true,
	PowerBoostAnnouncement = true,
	RainbowWormGiftAnnouncement = true,
}
local ADMIN_SLOT = "AdminAnnouncement"
for name in ADMIN_ANNOUNCEMENTS do
	table.insert(ANNOUNCEMENTS, name)
end
local TUTORIAL_HIDDEN_ANNOUNCEMENTS = {
	NewBaitAnnouncement = true,
	NewZoneAnnouncement = true,
	NewPlotAnnouncement = true,
}
for _, tier in AnnouncementConfig.LuckyCatchTiers do
	table.insert(ANNOUNCEMENTS, tier.Template)
	TUTORIAL_HIDDEN_ANNOUNCEMENTS[tier.Template] = true
end
-- Scripts/UiSounds sound per announcement (default "Announce").
local ANNOUNCE_SOUNDS = {
	OfflineEarningsReminder = "Reminder",
	LuckBoostAnnouncement = "LuckBoost",
	CashBoostAnnouncement = "CashBoost",
	CashBoostAnnouncment = "CashBoost",
	PowerBoostAnnouncement = "PowerBoost",
	RainbowWormGiftAnnouncement = "WormGift",
}
local COUNTDOWN_ORDER = -4e6
local ADMIN_MESSAGE_ORDER = -3e6 -- Below the countdown and above other messages.
local ANNOUNCE_ORDER = -1e6 -- LayoutOrder base: above every ordinary message
local SHOW_TIME = 2.6 -- seconds a message stays before shrinking away
local NOTICE_TIME = 5 -- notices are longer to read
local MAX_SHOWN = 5 -- on screen at once; the rest wait their turn
-- Messages expand in from nothing (overshooting a touch) and shrink back to nothing.
local EXPAND_IN = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local SHRINK_OUT = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In)
local FADE_OUT = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In) -- alongside the shrink
local CATCH_ABOVE = UDim2.fromScale(0.5, -0.85)
local CATCH_CENTER = UDim2.fromScale(0.5, 0.5)
local CATCH_SLIDE_IN = TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local CATCH_ICON_SPIN = TweenInfo.new(0.58, Enum.EasingStyle.Quart, Enum.EasingDirection.Out, 0, false, 0.26)
local CATCH_SLIDE_OUT = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local CATCH_CHIME_DELAY = 0.42
local RELEASE_DELAY = 0.6 -- after a cast ends, let the HUD come back before held popups show

-- slot: the invisible frame MessageFrame's list lays out; banner: the message, centred in it.
type Shown = { slot: GuiObject, banner: GuiObject, text: string, kind: string, token: number, duration: number? }

local templates: { [string]: GuiObject } = {}
local holder: GuiObject? = nil
local castNoticeHolder: Frame? = nil
local castNotices: { [GuiObject]: boolean } = {}
local shown: { Shown } = {}
type AnnouncementOptions = { animated: boolean, speed: string?, displayTime: number?, styles: string?, senderId: number? }
local queue: { { kind: string, text: string, sound: string?, announcement: AnnouncementOptions? } } = {}
local order = 0
local announceTemplates: { [string]: GuiObject } = {}
local announcing: { [string]: () -> () } = {} -- showing announcement -> its close function
local activeAdminSlot: Frame? = nil

-- Held during a cast (see the header), in the order they came; kept across Init.
type Held =
	{ kind: "Message", messageKind: string, text: string, sound: string?, announcement: AnnouncementOptions? }
	| { kind: "Announce", name: string, duration: number, configure: any, dropped: boolean, close: (() -> ())? }
local held: { Held } = {}
local heldAnnounce: { [string]: any } = {} -- name -> its held entry
local release: () -> ()

local function noticePhase(): string?
	local player = Players.LocalPlayer
	return player and player:GetAttribute("FishingNoticePhase")
end

local function placeCastNotice(banner: GuiObject)
	local phase = noticePhase()
	banner.Visible = phase ~= "Reveal"
	banner.Parent = if phase == "Cast" and castNoticeHolder then castNoticeHolder else holder
end

local function trackCastNotice(banner: GuiObject)
	castNotices[banner] = true
	banner.Destroying:Once(function()
		castNotices[banner] = nil
	end)
	placeCastNotice(banner)
end

local function bindCastNoticeLayout(player: Player, frame: GuiObject)
	if castNoticeHolder then
		castNoticeHolder:Destroy()
		castNoticeHolder = nil
	end

	local gui = frame:FindFirstAncestorWhichIsA("ScreenGui")
	local fishingGui = player.PlayerGui:FindFirstChild("FishingGui")
	local castHud = fishingGui and fishingGui:FindFirstChild("CastHud")
	local zoneTitle = castHud and castHud:FindFirstChild("StageCard")
	local list = frame:FindFirstChildOfClass("UIListLayout")
	if gui and zoneTitle and zoneTitle:IsA("GuiObject") and list then
		local dock = Instance.new("Frame")
		dock.Name = "CastNotices"
		dock.BackgroundTransparency = 1
		dock.AnchorPoint = Vector2.new(0.5, 0)
		dock.Size = frame.Size
		list:Clone().Parent = dock
		dock.Parent = gui
		castNoticeHolder = dock

		local function align()
			local bottom = zoneTitle.AbsolutePosition + zoneTitle.AbsoluteSize * Vector2.new(0.5, 1)
			local position = bottom - gui.AbsolutePosition
			dock.Position = UDim2.fromOffset(position.X, position.Y + 8)
		end
		local positionChanged = zoneTitle:GetPropertyChangedSignal("AbsolutePosition"):Connect(align)
		local sizeChanged = zoneTitle:GetPropertyChangedSignal("AbsoluteSize"):Connect(align)
		local insetChanged = gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(align)
		dock.Destroying:Once(function()
			positionChanged:Disconnect()
			sizeChanged:Disconnect()
			insetChanged:Disconnect()
		end)
		align()
	end

	local phaseChanged = player:GetAttributeChangedSignal("FishingNoticePhase"):Connect(function()
		for banner in castNotices do
			placeCastNotice(banner)
		end
	end)
	frame.Destroying:Once(function()
		phaseChanged:Disconnect()
		if holder == frame and castNoticeHolder then
			castNoticeHolder:Destroy()
			castNoticeHolder = nil
		end
	end)
end

-- Finds MessageFrame and takes its banners as templates (authored hidden; kept hidden). Runs again after
-- MainGui is rebuilt.
function Shared.Init(): boolean
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if holder and playerGui and holder:IsDescendantOf(playerGui) then
		return true
	end
	-- The banners now live in their own ScreenGui (MessagesGui.MessageFrame); older places kept
	-- them in MainGui.MessageFrame.
	local messagesGui = playerGui and playerGui:FindFirstChild(MESSAGES_GUI)
	local mainGui = playerGui and playerGui:FindFirstChild("MainGui")
	local frame = (messagesGui and messagesGui:FindFirstChild(MESSAGES_HOLDER))
		or (mainGui and mainGui:FindFirstChild(MESSAGES_HOLDER))
	if not (frame and frame:IsA("GuiObject")) then
		return false
	end
	holder = frame
	bindCastNoticeLayout(Players.LocalPlayer, frame)
	if messagesGui and messagesGui:IsA("ScreenGui") and messagesGui.DisplayOrder < MESSAGES_DISPLAY_ORDER then
		messagesGui.DisplayOrder = MESSAGES_DISPLAY_ORDER
	end
	-- A respawn can replace the old GUI just after the recovery notice arrives.
	for _, entry in shown do
		if entry.kind == "RecoveredCatch" then
			table.insert(held, { kind = "Message", messageKind = entry.kind, text = entry.text })
		end
	end
	for _, entry in queue do
		if entry.kind == "RecoveredCatch" then
			table.insert(held, { kind = "Message", messageKind = entry.kind, text = entry.text })
		end
	end
	table.clear(templates)
	table.clear(shown)
	table.clear(queue)
	for kind, name in TEMPLATES do
		local template = frame:FindFirstChild(name)
		if template and template:IsA("GuiObject") then
			template.Visible = false
			templates[kind] = template
		end
	end
	table.clear(announceTemplates)
	table.clear(announcing)
	for _, name in ANNOUNCEMENTS do
		local template = frame:FindFirstChild(name)
		if template and template:IsA("GuiObject") then
			template.Visible = false
			announceTemplates[name] = template
		end
	end
	if #held > 0 then
		task.defer(release)
	end
	return true
end

-- Every text label in the banner that carries the message (the authored ones with text; layered
-- shadow labels repeat it).
local function setText(banner: Instance, text: string)
	for _, descendant in banner:GetDescendants() do
		if descendant:IsA("TextLabel") and descendant.Text ~= "" then
			descendant.Text = text
		end
	end
end

-- The banner's own UIScale, which the expand / shrink tweens drive.
local function scaleOf(banner: GuiObject): UIScale
	local scale = banner:FindFirstChild("PopScale")
	if scale and scale:IsA("UIScale") then
		return scale
	end
	local created = Instance.new("UIScale")
	created.Name = "PopScale"
	created.Parent = banner
	return created
end

-- Shrinks the banner back to nothing while it fades out, then removes it.
local function shrinkAway(entry: Shown)
	local banner = entry.banner
	for _, object in { banner, table.unpack(banner:GetDescendants()) } do
		local goal: { [string]: number }? = nil
		if object:IsA("ImageLabel") or object:IsA("ImageButton") then
			goal = { ImageTransparency = 1, BackgroundTransparency = 1 }
		elseif object:IsA("TextLabel") or object:IsA("TextButton") then
			goal = { TextTransparency = 1, TextStrokeTransparency = 1, BackgroundTransparency = 1 }
		elseif object:IsA("Frame") then
			goal = { BackgroundTransparency = 1 }
		elseif object:IsA("UIStroke") then
			goal = { Transparency = 1 }
		end
		if goal then
			TweenService:Create(object, FADE_OUT, goal):Play()
		end
	end
	local tween = TweenService:Create(scaleOf(banner), SHRINK_OUT, { Scale = 0 })
	tween.Completed:Once(function()
		entry.slot:Destroy()
	end)
	tween:Play()
end

local display: (kind: string, text: string, sound: string?, announcement: AnnouncementOptions?) -> ()

local function remove(entry: Shown)
	local index = table.find(shown, entry)
	if index then
		table.remove(shown, index)
	end
	shrinkAway(entry)
	-- A slot is free: the next queued message takes it.
	local nextUp = table.remove(queue, 1)
	if nextUp then
		Shared.Show(nextUp.kind, nextUp.text, nextUp.sound, nextUp.announcement)
	end
end

local function schedule(entry: Shown)
	entry.token += 1
	local token = entry.token
	task.delay(entry.duration or (if entry.kind == "Notice" or entry.kind == "RecoveredCatch" then NOTICE_TIME else SHOW_TIME), function()
		if entry.token == token and entry.slot.Parent then
			remove(entry)
		end
	end)
end

local function expandIn(banner: GuiObject)
	local scale = scaleOf(banner)
	scale.Scale = 0
	TweenService:Create(scale, EXPAND_IN, { Scale = 1 }):Play()
end

local function isAdminMessage(kind: string, announcement: AnnouncementOptions?): boolean
	return kind == "AdminMessage" or (kind == "Generic" and announcement ~= nil)
end

function Shared.Show(kind: string, text: string, sound: string?, announcement: AnnouncementOptions?)
	local admin = isAdminMessage(kind, announcement)
	if (admin and noticePhase() == "Reveal") or (not admin and CastGate.IsCasting())
		or (kind == "RecoveredCatch" and not Shared.Init()) then
		table.insert(held, { kind = "Message", messageKind = kind, text = text, sound = sound, announcement = announcement })
		return
	end
	if not Shared.Init() then
		return
	end
	local template = templates[kind]
	if not (template and holder) then
		return
	end
	-- Every message gets its own banner, repeats included.
	if #shown >= MAX_SHOWN then
		table.insert(queue, { kind = kind, text = text, sound = sound, announcement = announcement })
		return
	end
	display(kind, text, sound, announcement)
end

local function fitAdminBanner(banner: GuiObject, message: TextLabel, container: GuiObject, senderId: number?)
	local aspect = banner:FindFirstChildOfClass("UIAspectRatioConstraint")
	local thumbnail = banner:FindFirstChild("ThumbnailFrame", true)
	local endCap = message.Parent:FindFirstChild("Frame")
	local padding = message:FindFirstChildOfClass("UIPadding")
	if not (aspect and thumbnail and thumbnail:IsA("GuiObject") and endCap and endCap:IsA("GuiObject") and padding) then
		return
	end

	local aspectRatio = aspect.AspectRatio
	local thumbnailAspect = thumbnail:FindFirstChildOfClass("UIAspectRatioConstraint")
	local endCapAspect = endCap:FindFirstChildOfClass("UIAspectRatioConstraint")
	local thumbnailRatio = if thumbnailAspect then thumbnailAspect.AspectRatio else 0
	local endCapRatio = if endCapAspect then endCapAspect.AspectRatio else 0
	local scaleScript = message:FindFirstChild("ScaleTextToRow")
	if scaleScript and scaleScript:IsA("LocalScript") then
		scaleScript.Enabled = false
	end
	aspect:Destroy()

	local params = Instance.new("GetTextBoundsParams")
	params.Text = message.Text
	params.Font = message.FontFace
	params.RichText = message.RichText
	local revision = 0
	local function update()
		local width = container.AbsoluteSize.X
		if width < 1 or not banner.Parent then
			return
		end
		revision += 1
		local current = revision
		local lineHeight = math.max(1, math.round(width / aspectRatio))
		local textSize = math.max(1, math.round(37 * width / aspectRatio / 60))
		local thumbnailWidth = math.round(lineHeight * thumbnailRatio)
		local endCapWidth = math.round(lineHeight * endCapRatio)
		local maxTextWidth = math.max(1, math.floor(width - thumbnailWidth - endCapWidth - 4))

		params.Size = textSize
		params.Width = 0
		local bounds = TextService:GetTextBoundsAsync(params)
		if revision ~= current or not banner.Parent then
			return
		end
		local wrapped = bounds.X > maxTextWidth
		if wrapped then
			params.Width = maxTextWidth
			bounds = TextService:GetTextBoundsAsync(params)
			if revision ~= current or not banner.Parent then
				return
			end
		end
		local verticalSpace = 1 - padding.PaddingTop.Scale - padding.PaddingBottom.Scale
		local height = math.max(lineHeight, math.ceil((bounds.Y + 2) / verticalSpace))
		thumbnail.Size = UDim2.fromOffset(thumbnailWidth, lineHeight)
		endCap.Size = UDim2.fromOffset(endCapWidth, lineHeight)
		banner.Size = UDim2.new(banner.Size.X, UDim.new(0, height))
		message.TextSize = textSize
		message.TextWrapped = wrapped
		message.AutomaticSize = if wrapped then Enum.AutomaticSize.None else Enum.AutomaticSize.X
		message.Size = UDim2.new(0, if wrapped then maxTextWidth else 0, 1, 0)
	end
	local connection = container:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	banner.Destroying:Once(function()
		connection:Disconnect()
		params:Destroy()
	end)
	task.defer(update)

	local portrait = thumbnail:FindFirstChild("AdminHeadshot", true)
	if senderId and portrait and portrait:IsA("ImageLabel") then
		task.defer(function()
			local ok, image, ready = pcall(Players.GetUserThumbnailAsync, Players, senderId,
				Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
			if ok and ready and banner.Parent then
				portrait.Image = image
			end
		end)
	end
end

display = function(kind: string, text: string, sound: string?, announcement: AnnouncementOptions?)
	local template = templates[kind]
	if not (template and holder and holder.Parent) then
		return
	end
	order += 1
	if kind == "Generic" or kind == "AdminMessage" then
		local banner = template:Clone()
		local message = banner:FindFirstChild("Message", kind == "AdminMessage")
		if not (message and message:IsA("TextLabel")) then
			banner:Destroy()
			return
		end
		message.AutoLocalize = false
		AnnouncementRichText.Apply(message, text, announcement and announcement.styles)
		local animated = announcement ~= nil and announcement.animated
		local selectedTime = announcement and announcement.displayTime
		local displayTime = if selectedTime and table.find(AnnouncementConfig.DisplayTimes, selectedTime)
			then selectedTime else AnnouncementConfig.DefaultDisplayTime
		local typingTime = 0
		local graphemes = 0
		if animated then
			typingTime, graphemes = AnnouncementConfig.TypewriterTiming(text, announcement and announcement.speed)
		end
		message.MaxVisibleGraphemes = if animated then 0 else -1
		banner.Name = template.Name .. "Shown"
		local baseOrder = if kind == "AdminMessage" then ADMIN_MESSAGE_ORDER else ANNOUNCE_ORDER
		banner.LayoutOrder = baseOrder - order -- Newest first within each banner style.
		banner.Visible = true
		if kind == "AdminMessage" then
			fitAdminBanner(banner, message, holder, announcement and announcement.senderId)
		end
		if isAdminMessage(kind, announcement) then
			trackCastNotice(banner)
		else
			banner.Parent = holder
		end
		if animated then
			TweenService:Create(message, TweenInfo.new(typingTime, Enum.EasingStyle.Linear), {
				MaxVisibleGraphemes = graphemes,
			}):Play()
		end
		local entry: Shown = {
			slot = banner, banner = banner, text = text, kind = kind, token = 0, duration = displayTime + typingTime,
		}
		table.insert(shown, entry)
		schedule(entry)
		return
	end
	-- The list lays out (and scales from) a frame's top-left corner, so the banner sits centred
	-- in an invisible slot the list places; it grows and shrinks from its own middle.
	local slot = Instance.new("Frame")
	slot.Name = kind .. "Shown"
	slot.BackgroundTransparency = 1
	slot.BorderSizePixel = 0
	slot.Size = template.Size
	slot.LayoutOrder = order
	local aspect = template:FindFirstChildOfClass("UIAspectRatioConstraint")
	if aspect then
		aspect:Clone().Parent = slot
	end
	local banner = template:Clone()
	banner.Name = "Banner"
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.5)
	banner.Size = UDim2.fromScale(1, 1)
	setText(banner, text)
	banner.Visible = true
	banner.Parent = slot
	slot.Parent = holder
	expandIn(banner)
	local soundName = sound or (if kind == "Success" or kind == "Error" then kind else nil)
	if soundName and soundName ~= "None" then
		UiSounds.Play(soundName)
	end
	local entry: Shown = { slot = slot, banner = banner, text = text, kind = kind, token = 0 }
	table.insert(shown, entry)
	schedule(entry)
end

local announceNow: (name: string, duration: number, configure: ((GuiObject, () -> ()) -> ())?, isCatch: boolean?) -> (() -> ())?

type CatchAnnouncement = {
	name: string,
	duration: number,
	configure: ((GuiObject, () -> ()) -> ())?,
}

local pendingCatchAnnouncement: CatchAnnouncement? = nil
local nextCatchAnnouncementAt = 0
local catchCooldownTimer: thread? = nil

local function releaseCatchAnnouncement()
	local entry = pendingCatchAnnouncement
	if not entry then
		return
	end
	if TutorialGate.InTutorial() then
		pendingCatchAnnouncement = nil
		return
	end
	if CastGate.IsCasting() then
		return
	end

	local remaining = nextCatchAnnouncementAt - os.clock()
	if remaining > 0 or not Shared.Init() then
		if not catchCooldownTimer then
			catchCooldownTimer = task.delay(if remaining > 0 then remaining else 0.25, function()
				catchCooldownTimer = nil
				releaseCatchAnnouncement()
			end)
		end
		return
	end

	pendingCatchAnnouncement = nil
	if announceNow(entry.name, entry.duration, entry.configure, true) then
		nextCatchAnnouncementAt = os.clock() + AnnouncementConfig.CatchCooldown
	end
end

-- Catch tiers share one slot so an active cast or cooldown keeps only the latest catch.
function Shared.AnnounceCatch(name: string, duration: number, configure: ((GuiObject, () -> ()) -> ())?)
	pendingCatchAnnouncement = { name = name, duration = duration, configure = configure }
	releaseCatchAnnouncement()
end

-- A priority announcement (see the header). Returns its close function, or nil if the
-- template is missing.
function Shared.Announce(name: string, duration: number, configure: ((GuiObject, () -> ()) -> ())?): (() -> ())?
	if TUTORIAL_HIDDEN_ANNOUNCEMENTS[name] and TutorialGate.InTutorial() then
		return nil
	end
	local key = name
	if ADMIN_ANNOUNCEMENTS[name] then
		if not (Shared.Init() and announceTemplates[name]) then
			return nil
		end
		key = ADMIN_SLOT
		local queued = heldAnnounce[key]
		if queued then
			queued.dropped = true
			heldAnnounce[key] = nil
		end
		if activeAdminSlot then
			activeAdminSlot:Destroy()
			activeAdminSlot = nil
		end
		local now = os.clock()
		if nextCatchAnnouncementAt > now then
			nextCatchAnnouncementAt = now + AnnouncementConfig.CatchCooldown
			if catchCooldownTimer then
				task.cancel(catchCooldownTimer)
				catchCooldownTimer = nil
			end
			releaseCatchAnnouncement()
		end
	end
	if not CastGate.IsCasting() then
		return announceNow(name, duration, configure)
	end
	if not (Shared.Init() and announceTemplates[name]) then
		return nil
	end
	local previous = heldAnnounce[key]
	if previous then
		previous.dropped = true
	end
	local entry = { kind = "Announce", name = name, duration = duration, configure = configure, dropped = false, close = nil }
	heldAnnounce[key] = entry
	table.insert(held, entry)
	return function()
		if entry.close then
			entry.close()
		else
			entry.dropped = true
			if heldAnnounce[key] == entry then
				heldAnnounce[key] = nil
			end
		end
	end
end

-- The cast is over: show what was held (announcements first, as they always sit on top).
release = function()
	if #held == 0 or CastGate.IsCasting() or not Shared.Init() then
		return
	end
	local entries = table.clone(held)
	table.clear(held)
	table.clear(heldAnnounce)
	for _, entry in entries do
		if entry.kind == "Announce" and not entry.dropped
			and not (TUTORIAL_HIDDEN_ANNOUNCEMENTS[entry.name] and TutorialGate.InTutorial()) then
			entry.close = announceNow(entry.name, entry.duration, entry.configure)
		end
	end
	for _, entry in entries do
		if entry.kind == "Message" then
			Shared.Show(entry.messageKind, entry.text, entry.sound, entry.announcement)
		end
	end
end

CastGate.OnClear(function()
	task.wait(RELEASE_DELAY)
	release()
	releaseCatchAnnouncement()
end)

announceNow = function(name: string, duration: number, configure: ((GuiObject, () -> ()) -> ())?, isCatch: boolean?): (() -> ())?
	if not Shared.Init() then
		return nil
	end
	local template = announceTemplates[name]
	if not (template and holder) then
		return nil
	end
	local key = if ADMIN_ANNOUNCEMENTS[name] then ADMIN_SLOT else name
	local previous = announcing[key]
	if previous then
		previous()
	end
	order += 1
	local slot = Instance.new("Frame")
	slot.Name = name .. "Shown"
	slot.BackgroundTransparency = 1
	slot.BorderSizePixel = 0
	slot.Size = template.Size
	slot.LayoutOrder = ANNOUNCE_ORDER + order
	local aspect = template:FindFirstChildOfClass("UIAspectRatioConstraint")
	if aspect then
		aspect:Clone().Parent = slot
	end
	local banner = template:Clone()
	banner.Name = "Banner"
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = if isCatch then CATCH_ABOVE else CATCH_CENTER
	banner.Size = UDim2.fromScale(1, 1)
	banner.Visible = true

	local dismissButton: TextButton? = nil
	if isCatch or key == ADMIN_SLOT then
		local button = Instance.new("TextButton")
		button.Name = if isCatch then "DismissCatch" else "DismissAnnouncement"
		button.Size = UDim2.fromScale(1, 1)
		button.BackgroundTransparency = 1
		button.Text = ""
		button.AutoButtonColor = false
		button.ZIndex = banner.ZIndex + 10
		button:SetAttribute("NoButtonFx", true)
		button.Parent = banner
		dismissButton = button
	end

	local entry: Shown = { slot = slot, banner = banner, text = "", kind = name, token = 0 }
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		if dismissButton then
			dismissButton.Visible = false
		end
		if announcing[key] == close then
			announcing[key] = nil
		end
		if slot.Parent then
			if isCatch then
				local slide = TweenService:Create(banner, CATCH_SLIDE_OUT, { Position = CATCH_ABOVE })
				slide.Completed:Once(function()
					slot:Destroy()
				end)
				slide:Play()
			else
				shrinkAway(entry)
			end
		end
	end
	announcing[key] = close
	if dismissButton then
		dismissButton.Activated:Connect(close)
	end

	-- Timer bar empties over the duration.
	local timer = banner:FindFirstChild("Timer", true)
	local progress = timer and timer:FindFirstChild("Progress", true)
	if progress and progress:IsA("GuiObject") then
		local size = progress.Size
		progress.Size = UDim2.new(1, 0, size.Y.Scale, size.Y.Offset)
		TweenService:Create(progress, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
			Size = UDim2.new(0, 0, size.Y.Scale, size.Y.Offset),
		}):Play()
	end
	local closeButton = banner:FindFirstChild("CloseButton", true)
	if closeButton and closeButton:IsA("GuiButton") then
		closeButton.Activated:Connect(close)
	end
	if configure then
		configure(banner, close)
	end
	banner.Parent = slot
	slot.Parent = holder
	if ADMIN_ANNOUNCEMENTS[name] then
		activeAdminSlot = slot
		slot.Destroying:Once(function()
			if activeAdminSlot == slot then
				activeAdminSlot = nil
			end
		end)
	end
	if isCatch then
		TweenService:Create(banner, CATCH_SLIDE_IN, { Position = CATCH_CENTER }):Play()
		local icon = banner:FindFirstChild("Icon")
		if icon and icon:IsA("GuiObject") then
			local rotation = icon.Rotation
			icon.Rotation = rotation - 360
			TweenService:Create(icon, CATCH_ICON_SPIN, { Rotation = rotation }):Play()
		end
		UiSounds.Play("CatchBannerWhoosh")
		task.delay(CATCH_CHIME_DELAY, function()
			if not closed and banner:IsDescendantOf(game) then
				UiSounds.Play("CatchBannerChime")
			end
		end)
	else
		expandIn(banner)
		UiSounds.Play(ANNOUNCE_SOUNDS[name] or "Announce")
	end
	task.delay(duration, close)
	return close
end

local countdownBanner: GuiObject? = nil

function Shared.SetCountdown(state: Countdown.Snapshot?)
	if countdownBanner then
		countdownBanner:Destroy()
		countdownBanner = nil
	end
	if not state or Countdown.SecondsLeft(state.endsAt) == 0 or not Shared.Init() or not holder or not templates.Generic then
		return
	end

	local banner = templates.Generic:Clone()
	local message = banner:FindFirstChild("Message")
	if not (message and message:IsA("TextLabel")) then
		banner:Destroy()
		return
	end

	local separator = "  •  "
	local messageCodes = string.rep(AnnouncementRichText.ColorSymbol(state.messageColor), utf8.len(state.text) or 0)
	local separatorCodes = string.rep("0", utf8.len(separator) or 0)
	local timerCode = AnnouncementRichText.ColorSymbol(state.timerColor)
	local rainbowStart = os.clock()

	message.AutoLocalize = false
	message.MaxVisibleGraphemes = -1
	banner.Name = "CountdownPinned"
	banner.LayoutOrder = COUNTDOWN_ORDER
	banner.Visible = true
	countdownBanner = banner

	local function updateText(remaining: number)
		local time = Countdown.Format(remaining)
		local styles = messageCodes .. separatorCodes .. string.rep(timerCode, #time)
		AnnouncementRichText.Apply(message, state.text .. separator .. time, styles, rainbowStart)
	end

	local displayed = Countdown.SecondsLeft(state.endsAt)
	updateText(displayed)
	trackCastNotice(banner)
	task.spawn(function()
		while countdownBanner == banner and banner.Parent do
			local remaining = Countdown.SecondsLeft(state.endsAt)
			if remaining == 0 then
				countdownBanner = nil
				banner:Destroy()
				break
			end
			if remaining ~= displayed then
				displayed = remaining
				updateText(remaining)
			end
			task.wait(math.clamp(state.endsAt - workspace:GetServerTimeNow() - (remaining - 1), 0.03, 1))
		end
	end)
end

function Shared.Success(text: string, sound: string?)
	Shared.Show("Success", text, sound)
end

function Shared.Error(text: string, sound: string?)
	Shared.Show("Error", text, sound)
end

function Shared.Notice(text: string)
	Shared.Show("Notice", text)
end

return Shared
