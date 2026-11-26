--[[
	Notify (client)
	Pop-up messages at the top of the screen, built from the banner templates in
	MainGui.MessageFrame (SuccessMessage, ErrorMessage, NoticeMessage). The templates themselves stay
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
]]

local Shared = {}

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local MainGuiLayout = require(script.Parent:WaitForChild("MainGuiLayout"))
local UiSounds = require(script.Parent:WaitForChild("UiSounds"))

local MESSAGES_HOLDER = MainGuiLayout.MessagesHolder -- MainGui.MessageFrame
local TEMPLATES = { Success = "SuccessMessage", Error = "ErrorMessage", Notice = "NoticeMessage" }
local ANNOUNCEMENTS = { "NewBaitAnnouncement", "NewZoneAnnouncement", "NewPlotAnnouncement", "OfflineEarningsReminder" }
-- Scripts/UiSounds sound per announcement (default "Announce").
local ANNOUNCE_SOUNDS = { OfflineEarningsReminder = "Reminder" }
local ANNOUNCE_ORDER = -1e6 -- LayoutOrder base: above every ordinary message
local SHOW_TIME = 2.6 -- seconds a message stays before shrinking away
local NOTICE_TIME = 5 -- notices are longer to read
local MAX_SHOWN = 5 -- on screen at once; the rest wait their turn
-- Messages expand in from nothing (overshooting a touch) and shrink back to nothing.
local EXPAND_IN = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local SHRINK_OUT = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In)
local FADE_OUT = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In) -- alongside the shrink

-- slot: the invisible frame MessageFrame's list lays out; banner: the message, centred in it.
type Shown = { slot: GuiObject, banner: GuiObject, text: string, kind: string, token: number }

local templates: { [string]: GuiObject } = {}
local holder: GuiObject? = nil
local shown: { Shown } = {}
local queue: { { kind: string, text: string, sound: string? } } = {}
local order = 0
local announceTemplates: { [string]: GuiObject } = {}
local announcing: { [string]: () -> () } = {} -- showing announcement -> its close function

-- Finds MessageFrame and takes its banners as templates (authored hidden; kept hidden). Runs again after
-- MainGui is rebuilt.
function Shared.Init(): boolean
	if holder and holder.Parent then
		return true
	end
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local mainGui = playerGui and playerGui:FindFirstChild("MainGui")
	local frame = mainGui and mainGui:FindFirstChild(MESSAGES_HOLDER)
	if not (frame and frame:IsA("GuiObject")) then
		return false
	end
	holder = frame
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

local display: (kind: string, text: string, sound: string?) -> ()

local function remove(entry: Shown)
	local index = table.find(shown, entry)
	if index then
		table.remove(shown, index)
	end
	shrinkAway(entry)
	-- A slot is free: the next queued message takes it.
	local nextUp = table.remove(queue, 1)
	if nextUp then
		display(nextUp.kind, nextUp.text, nextUp.sound)
	end
end

local function schedule(entry: Shown)
	entry.token += 1
	local token = entry.token
	task.delay(if entry.kind == "Notice" then NOTICE_TIME else SHOW_TIME, function()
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

function Shared.Show(kind: string, text: string, sound: string?)
	if not Shared.Init() then
		return
	end
	local template = templates[kind]
	if not (template and holder) then
		return
	end
	-- Every message gets its own banner, repeats included.
	if #shown >= MAX_SHOWN then
		table.insert(queue, { kind = kind, text = text, sound = sound })
		return
	end
	display(kind, text, sound)
end

display = function(kind: string, text: string, sound: string?)
	local template = templates[kind]
	if not (template and holder and holder.Parent) then
		return
	end
	order += 1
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

-- A priority announcement (see the header). Returns its close function, or nil if the
-- template is missing.
function Shared.Announce(name: string, duration: number, configure: ((GuiObject, () -> ()) -> ())?): (() -> ())?
	if not Shared.Init() then
		return nil
	end
	local template = announceTemplates[name]
	if not (template and holder) then
		return nil
	end
	local previous = announcing[name]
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
	banner.Position = UDim2.fromScale(0.5, 0.5)
	banner.Size = UDim2.fromScale(1, 1)
	banner.Visible = true

	local entry: Shown = { slot = slot, banner = banner, text = "", kind = name, token = 0 }
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		if announcing[name] == close then
			announcing[name] = nil
		end
		if slot.Parent then
			shrinkAway(entry)
		end
	end
	announcing[name] = close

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
	expandIn(banner)
	UiSounds.Play(ANNOUNCE_SOUNDS[name] or "Announce")
	task.delay(duration, close)
	return close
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
