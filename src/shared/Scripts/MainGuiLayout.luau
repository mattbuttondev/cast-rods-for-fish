--[[
	MainGuiLayout (client)
	Where things live in PlayerGui.MainGui, so controllers don't each hard-code the tree. When the
	GUI is reorganised again, update the names here.

		MainFrame                full-screen holder of the menus: IndexFrame, SellFrame,
		                         FishingShopFrame, PowerFrame, SettingsFrame, ShopFrame, SupportFrame
		PlotFrame                the plot menu (top level)
		LeftFrame / RightFrame   side buttons: IndexButton, ShopButton / PlotButton
		BottomLeftFrame.Stats    cash / strength / rainbow worms rows
		BottomLeftFrame.PowerSlider  throw power panel (Controllers/PowerSlider)
		TopRightFrame.RainbowWormPurchase  rainbow worm button (Controllers/RainbowWorms); shown
		                         only while the cast power meter is up (Scripts/FishingPower)

		MainGuiLayout.Menu(gui, "IndexFrame")       -> the menu frame
		MainGuiLayout.Button(gui, "PlotButton")     -> a side button
		MainGuiLayout.Stats(gui)                    -> the Stats frame
		MainGuiLayout.StatValue(gui, "Cash")        -> that row's number label
		MainGuiLayout.WormPurchase(gui)             -> the rainbow worm frame
		MainGuiLayout.NewHudHold()                  -> hold:Hide(gui, menu, options) / hold:Restore()
		MainGuiLayout.OnCloseMenus(close) / CloseMenus()  menus register a closer; a cast closes them all
		MainGuiLayout.HideHud(gui, menu, options)   -> restore function (one-off hold)

	HideHud hides the HUD around an open menu: the side buttons and other menus,
	and the stats' x2 / settings badges. The stats themselves stay, drawn above the menu.
	options.keepBadges leaves the badges. Use options.hideSettingsIcon to hide the gear even
	when keeping the multiplier badges. options.hideStats hides the stats too, options.keep
	lists extra objects to leave alone, and options.silent skips the woosh.

	Sliding: the HUD panels (MainGui's top-level frames and the panels next to the stats) slide
	off the nearest screen edge instead of vanishing, with a woosh, and slide back in with a
	small bounce when the last hold lets go. Other menus and the stats badges still just hide.
	Slide-ins wait a moment (SLIDE_IN_DELAY) so switching straight from one menu to another
	doesn't bounce the HUD in and out. Anything that must show a slid-out panel right away
	(not through a hold) calls MainGuiLayout.ShowNow(panel).
]]

local Shared = {}

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local MENU_HOLDER = "MainFrame"
local BUTTON_HOLDERS = { "LeftFrame", "RightFrame" }
local STATS_HOLDER = "BottomLeftFrame"

function Shared.Menu(gui: Instance, name: string): GuiObject?
	local holder = gui:FindFirstChild(MENU_HOLDER)
	local found = (holder and holder:FindFirstChild(name)) or gui:FindFirstChild(name)
	return if found and found:IsA("GuiObject") then found else nil
end

function Shared.IsBoothMenuOpen(gui: Instance): boolean
	local sell = Shared.Menu(gui, "SellFrame")
	local bait = Shared.Menu(gui, "FishingShopFrame")
	return (sell ~= nil and sell.Visible) or (bait ~= nil and bait.Visible)
end

function Shared.Button(gui: Instance, name: string): GuiButton?
	for _, holderName in BUTTON_HOLDERS do
		local holder = gui:FindFirstChild(holderName)
		local button = holder and holder:FindFirstChild(name)
		if button and button:IsA("GuiButton") then
			return button
		end
	end
	return nil
end

function Shared.Stats(gui: Instance): Frame?
	local holder = gui:FindFirstChild(STATS_HOLDER)
	local stats = holder and holder:FindFirstChild("Stats")
	return if stats and stats:IsA("Frame") then stats else nil
end

function Shared.PowerSlider(gui: Instance): GuiObject?
	local holder = gui:FindFirstChild(STATS_HOLDER)
	local panel = holder and holder:FindFirstChild("PowerSlider")
	return if panel and panel:IsA("GuiObject") then panel else nil
end

function Shared.WormPurchase(gui: Instance): GuiObject?
	local holder = gui:FindFirstChild("TopRightFrame")
	local frame = holder and holder:FindFirstChild("RainbowWormPurchase")
	return if frame and frame:IsA("GuiObject") then frame else nil
end

-- The number label of a stats row ("Cash", "Strength", "RainbowWorms"): the TextLabel named
-- Value in the row that isn't part of its x2 badge.
function Shared.StatValue(gui: Instance, row: string): TextLabel?
	local stats = Shared.Stats(gui)
	local frame = stats and stats:FindFirstChild(row)
	if not frame then
		return nil
	end
	for _, descendant in frame:GetDescendants() do
		if descendant.Name == "Value" and descendant:IsA("TextLabel") and not descendant:FindFirstAncestor("Multiplier") then
			return descendant
		end
	end
	return nil
end

-- The top-level child of `gui` that holds `object`.
local function topLevel(gui: Instance, object: Instance): Instance?
	local node = object
	while node and node.Parent ~= gui do
		node = node.Parent
	end
	return node
end

--------------------------------------------------------------------------------
-- Sliding HUD panels
--------------------------------------------------------------------------------

local SLIDE_OUT = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local SLIDE_IN = TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local SLIDE_IN_DELAY = 0.06 -- s; a menu opening right after another closes keeps the HUD out
local SLIDE_MARGIN = 24 -- px past the screen edge

local WOOSH_ID = "rbxassetid://10128766965" -- RBLX UI Swipe (SFX)
local WOOSH_OUT_VOLUME = 0.55
local WOOSH_IN_VOLUME = 0.35
local WOOSH_COOLDOWN = 0.15

type Slide = { home: UDim2, out: boolean, tween: Tween? }
local slides: { [GuiObject]: Slide } = setmetatable({}, { __mode = "k" }) :: any
local pendingIn: { [GuiObject]: boolean } = {} -- object -> silent
local flushScheduled = false
local woosh: Sound? = nil
local lastWoosh = 0

local function playWoosh(volume: number, pitch: number)
	local now = os.clock()
	if now - lastWoosh < WOOSH_COOLDOWN then
		return
	end
	lastWoosh = now
	if not woosh or not woosh.Parent then
		local sound = Instance.new("Sound")
		sound.Name = "MenuWoosh"
		sound.SoundId = WOOSH_ID
		local sfx = SoundService:FindFirstChild("SFX")
		if sfx and sfx:IsA("SoundGroup") then
			sound.SoundGroup = sfx
		end
		sound.Parent = SoundService
		woosh = sound
	end
	local sound = woosh :: Sound
	sound.Volume = volume
	sound.PlaybackSpeed = pitch
	sound.TimePosition = 0
	sound:Play()
end

-- Panels that slide: MainGui's own top-level frames and the panels beside the stats.
local function slidable(gui: Instance, object: GuiObject): boolean
	local parent = object.Parent
	if parent == gui then
		return parent:IsA("LayerCollector")
	end
	return parent ~= nil and parent.Name == STATS_HOLDER and parent.Parent == gui
end

-- The Position that puts `object` just past the nearest screen edge.
local function offscreen(object: GuiObject, home: UDim2): UDim2?
	local parent = object.Parent
	local gui = object:FindFirstAncestorWhichIsA("LayerCollector")
	if not (parent and gui and parent:IsA("GuiBase2d") and gui:IsA("GuiBase2d")) then
		return nil
	end
	local screen = gui.AbsoluteSize
	local area = parent.AbsoluteSize
	local pos, size = object.AbsolutePosition - gui.AbsolutePosition, object.AbsoluteSize
	if screen.X <= 0 or area.X <= 0 or area.Y <= 0 or size.X <= 0 then
		return nil
	end
	-- Pixels to move to clear each edge; take the shortest trip.
	local moves = {
		{ pos.X + size.X + SLIDE_MARGIN, -1, 0 }, -- left
		{ screen.X - pos.X + SLIDE_MARGIN, 1, 0 }, -- right
		{ pos.Y + size.Y + SLIDE_MARGIN, 0, -1 }, -- up
		{ screen.Y - pos.Y + SLIDE_MARGIN, 0, 1 }, -- down
	}
	table.sort(moves, function(a, b)
		return a[1] < b[1]
	end)
	local px, dx, dy = moves[1][1], moves[1][2], moves[1][3]
	-- In the parent's scale units, so a UIScale on the way doesn't throw the distance off.
	return home + UDim2.fromScale(dx * px / area.X, dy * px / area.Y)
end

-- Slides `object` off screen, then hides it. Returns true if a slide started.
local function slideOut(object: GuiObject): boolean
	local slide = slides[object]
	if slide and slide.out then
		if not slide.tween and object.Visible then
			object.Visible = false -- shown again by its own script: re-hide, as a hold does
		end
		return false
	end
	if not object.Visible then
		return false
	end
	pendingIn[object] = nil
	if not slide then
		slide = { home = object.Position, out = false, tween = nil }
		slides[object] = slide
	elseif not slide.tween then
		slide.home = object.Position -- at rest: pick up any move made since
	end
	local s = slide :: Slide
	local target = offscreen(object, s.home)
	if not target then
		object.Visible = false
		return false
	end
	if s.tween then
		s.tween:Cancel()
	end
	s.out = true
	local tween = TweenService:Create(object, SLIDE_OUT, { Position = target })
	s.tween = tween
	tween.Completed:Connect(function(state)
		if s.tween == tween then
			s.tween = nil
		end
		if state == Enum.PlaybackState.Completed and s.out then
			object.Visible = false
		end
	end)
	tween:Play()
	return true
end

-- Brings a slid-out panel back with a bounce (or just shows it). Returns true if it slid.
local function slideIn(object: GuiObject): boolean
	local slide = slides[object]
	if not (slide and slide.out) then
		object.Visible = true
		return false
	end
	slide.out = false
	if slide.tween then
		slide.tween:Cancel()
	end
	object.Visible = true
	local tween = TweenService:Create(object, SLIDE_IN, { Position = slide.home })
	slide.tween = tween
	tween.Completed:Connect(function()
		if slide.tween == tween then
			slide.tween = nil
		end
	end)
	tween:Play()
	return true
end

local hiddenCount: { [GuiObject]: number } = {}
local STAT_BADGE_VISIBILITY = "StatBadgeVisible"

function Shared.SetStatBadgeVisible(badge: GuiObject, visible: boolean)
	badge:SetAttribute(STAT_BADGE_VISIBILITY, visible)
	badge.Visible = visible and hiddenCount[badge] == nil
end

local function flushSlideIns()
	flushScheduled = false
	local slid, loud = false, false
	for object, silent in pendingIn do
		if (hiddenCount[object] or 0) == 0 and object.Parent then
			if slideIn(object) then
				slid = true
				loud = loud or not silent
			end
		end
	end
	table.clear(pendingIn)
	if slid and loud then
		playWoosh(WOOSH_IN_VOLUME, 1.15)
	end
end

local function queueSlideIn(object: GuiObject, silent: boolean)
	pendingIn[object] = (pendingIn[object] == nil or pendingIn[object]) and silent
	if not flushScheduled then
		flushScheduled = true
		task.delay(SLIDE_IN_DELAY, flushSlideIns)
	end
end

-- Puts a panel straight back where it belongs and shows it (no animation).
function Shared.ShowNow(object: GuiObject)
	local slide = slides[object]
	pendingIn[object] = nil
	if slide then
		if slide.tween then
			slide.tween:Cancel()
			slide.tween = nil
		end
		if slide.out then
			object.Position = slide.home
		end
		slide.out = false
	end
	object.Visible = true
end

-- A HUD hold: Hide() hides the HUD around an open menu and can be called again (e.g. every
-- frame) to re-hide anything another script turned back on; Restore() puts back exactly what
-- it hid.
-- Holds share what they hide: an object only comes back once every hold that hid it has
-- restored (two menus can open and close in the same moment, e.g. walking from one booth to
-- the next).
local Hold = {}
Hold.__index = Hold
local raisedCount: { [GuiObject]: number } = {}
local raisedFrom: { [GuiObject]: number } = {}

function Shared.NewHudHold()
	return setmetatable({
		held = {} :: { GuiObject },
		heldSet = {} :: { [GuiObject]: boolean },
		slid = {} :: { [GuiObject]: boolean },
		silent = false,
		raised = nil :: GuiObject?,
	}, Hold)
end

function Hold:Hide(
	gui: Instance,
	menu: GuiObject?,
	options: { keepBadges: boolean?, hideStats: boolean?, keep: { Instance }?, silent: boolean? }?
)
	local opts = options or {}
	self.silent = opts.silent == true
	local started = false
	local keep: { [Instance]: boolean } = {}
	for _, object in opts.keep or {} do
		keep[object] = true
	end
	local function hide(object: Instance, holdWhileHidden: boolean?)
		if not object:IsA("GuiObject") or keep[object] then
			return
		end
		-- A panel still waiting to slide back in (another menu just closed) counts as held.
		local heldElsewhere = (hiddenCount[object] or 0) > 0 or pendingIn[object] ~= nil
		if not (object.Visible or heldElsewhere or holdWhileHidden) then
			return -- hidden by its own script (a closed menu): not ours to bring back
		end
		if not self.heldSet[object] then
			self.heldSet[object] = true
			table.insert(self.held, object)
			hiddenCount[object] = (hiddenCount[object] or 0) + 1
		end
		pendingIn[object] = nil
		if slidable(gui, object) then
			self.slid[object] = true
			if slideOut(object) then
				started = true
			end
		else
			object.Visible = false
		end
	end

	local menuHolder = gui:FindFirstChild(MENU_HOLDER)
	local statsHolder = gui:FindFirstChild(STATS_HOLDER)
	local menuTop = menu and topLevel(gui, menu)
	for _, child in gui:GetChildren() do
		local stays = child == menuTop
			or child == menuHolder
			or (child == statsHolder and not opts.hideStats)
		if not stays then
			hide(child)
		end
	end
	if menuHolder then
		for _, child in menuHolder:GetChildren() do
			if child ~= menu then
				hide(child)
			end
		end
	end
	-- Next to the stats only the stats stay (the power slider panel closes for menus).
	if statsHolder then
		for _, child in statsHolder:GetChildren() do
			if child.Name ~= "Stats" then
				hide(child)
			end
		end
	end
	local stats = Shared.Stats(gui)
	if stats and not opts.hideStats and (not opts.keepBadges or opts.hideSettingsIcon) then
		for _, descendant in stats:GetDescendants() do
			if not opts.keepBadges and descendant.Name == "Multiplier" and descendant:IsA("GuiObject") then
				-- Track ownership changes even when a menu opens before the badge is bound.
				if descendant:GetAttribute(STAT_BADGE_VISIBILITY) == nil then
					descendant:SetAttribute(STAT_BADGE_VISIBILITY, false)
				end
				hide(descendant, true)
			elseif descendant.Name == "SettingsIcon" and descendant:IsA("GuiObject") then
				if descendant:GetAttribute(STAT_BADGE_VISIBILITY) == nil then
					descendant:SetAttribute(STAT_BADGE_VISIBILITY, descendant.Visible)
				end
				hide(descendant, true)
			end
		end
	end

	-- The stats draw above the menu while it's open.
	if not self.raised and statsHolder and statsHolder:IsA("GuiObject") and menuTop and menuTop:IsA("GuiObject") and not opts.hideStats then
		self.raised = statsHolder
		if (raisedCount[statsHolder] or 0) == 0 then
			raisedFrom[statsHolder] = statsHolder.ZIndex
		end
		raisedCount[statsHolder] = (raisedCount[statsHolder] or 0) + 1
		statsHolder.ZIndex = math.max(statsHolder.ZIndex, menuTop.ZIndex + 1)
	end

	if started and not self.silent then
		playWoosh(WOOSH_OUT_VOLUME, 1)
	end
end

function Hold:Restore()
	for index = #self.held, 1, -1 do
		local object = self.held[index]
		local count = (hiddenCount[object] or 1) - 1
		if count <= 0 then
			hiddenCount[object] = nil
			if object.Parent then
				if self.slid[object] then
					queueSlideIn(object, self.silent)
				else
					object.Visible = object:GetAttribute(STAT_BADGE_VISIBILITY) ~= false
				end
			end
		else
			hiddenCount[object] = count
		end
	end
	table.clear(self.held)
	table.clear(self.heldSet)
	table.clear(self.slid)
	local raised = self.raised
	if raised then
		local count = (raisedCount[raised] or 1) - 1
		if count <= 0 then
			raisedCount[raised] = nil
			if raised.Parent and raisedFrom[raised] then
				raised.ZIndex = raisedFrom[raised]
			end
			raisedFrom[raised] = nil
		else
			raisedCount[raised] = count
		end
	end
	self.raised = nil
end

-- A handoff closes the previous menu before the next one takes its HUD hold.
-- Booths also close the fishing meter, which normally owns its own fade-out.
type MenuCloseReason = "Booth"?
local menuClosers: { (MenuCloseReason) -> () } = {}

function Shared.OnCloseMenus(close: (MenuCloseReason) -> ())
	table.insert(menuClosers, close)
end

function Shared.CloseMenus(reason: MenuCloseReason)
	for _, close in menuClosers do
		local ok, err = pcall(close, reason)
		if not ok then
			warn("[MainGuiLayout] closing a menu failed:", err)
		end
	end
end

local trainingActive = false
local trainingChanged = Instance.new("BindableEvent")
Shared.TrainingChanged = trainingChanged.Event

function Shared.IsTraining(): boolean
	return trainingActive
end

function Shared.SetTrainingActive(active: boolean)
	if active == trainingActive then
		return
	end
	trainingActive = active
	if active then
		Shared.CloseMenus()
	end
	trainingChanged:Fire(active)
end

-- One-off: hides the HUD around `menu` and returns a function that puts it back.
function Shared.HideHud(
	gui: Instance,
	menu: GuiObject?,
	options: { keepBadges: boolean?, hideSettingsIcon: boolean?, hideStats: boolean?, keep: { Instance }?, silent: boolean? }?
): () -> ()
	local hold = Shared.NewHudHold()
	hold:Hide(gui, menu, options)
	return function()
		hold:Restore()
	end
end

return Shared
