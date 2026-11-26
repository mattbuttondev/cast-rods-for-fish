--[[
	FishingReveal (client only)
	The catch reveal. "1 in N" rolls up big at the top of the screen, the name spells
	itself out below the action, and both slam home when the catch lands.

	The beats, in order:
	  drop-in    the odds appear with the underwater view, already on "1 in 1".
	  roll       the number ticks slowly through that swim, then faster and faster up
	             to the reveal. It keeps ticking the whole way.
	  tier       every rarity it passes, the word slams in and the number takes that
	             colour. The count does not stop.
	  hold       a short breath on the near-final number. For Rare and up the screen
	             edges close in and a riser swells into the hit.
	  slam       the real odds and the whole name land together: boom, stinger, flash,
	             band of light, camera hit, the name zooms down from huge. Then the
	             money counts up from $0, NEW! stamps on, "Tap to continue".

	local reveal = FishingReveal.new(playerGui, {
		sounds = SoundService,                          -- LuckTick, LuckPulse, Reveal*
		punch = function(shake, fovKick, duration) end, -- camera hit
		displayOrder = 6,                                -- above the cast GUI's fade
		clock = os.clock,                                -- optional, for tests
	})
	reveal:begin({ name = "LOTUS KOI", odds = 48, money = 450, isNew = true }, landAt, hideName)
	reveal:update()       -- every frame
	reveal:land()         -- when the catch is shown; once per reveal
	reveal:hide(instant)
	reveal.skip           -- true once the player taps after the reveal has landed
]]

local Local = {}
local Shared = {}

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Rarities = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Rarities"))
local UserInputService = game:GetService("UserInputService")

local TIERS = { 10, 50, 100, 500, 5000, 100000 } -- "1 in N" where each luck line starts
local TIER_NAMES = { "Lucky", "Super Lucky", "Insane Luck", "Legendary Luck", "Godly Luck", "Impossible!!!" }
local TIER_COLORS: { [number]: Color3 } = {
	[0] = Color3.fromRGB(255, 255, 255),
	[1] = Color3.fromRGB(126, 236, 72),
	[2] = Color3.fromRGB(90, 186, 255),
	[3] = Color3.fromRGB(196, 128, 255),
	[4] = Color3.fromRGB(255, 196, 72),
	[5] = Color3.fromRGB(255, 90, 70),
	[6] = Color3.fromRGB(255, 55, 90),
}
local MONEY_COLOR = Color3.fromRGB(112, 230, 104)

-- Name colour (Configs.Rarities).
function Local.RarityColor(rarity: string?): Color3
	return Rarities.Color(rarity)
end

-- How far up the luck lines a catch of this rarity climbs (Configs.Rarities Luck, topping
-- out at the last line for Secret and above).
function Local.LuckTierOf(rarity: string?): number
	return math.clamp(Rarities.Get(rarity).Luck, 0, #TIER_NAMES)
end

-- Layout, at a 1300x900 design size scaled to the screen.
local DESIGN_WIDTH, DESIGN_HEIGHT = 1300, 900
local COUNT_Y = 0.05 -- top of the odds, as a share of screen height
local NAME_Y = 0.79 -- top of the name (low, so the catch itself stays clear)
local COUNT_SIZE, RARITY_SIZE, NAME_SIZE, MONEY_SIZE, CONTINUE_SIZE = 62, 34, 44, 36, 20
local GROW_PER_TIER = 0.05 -- the odds stay this much bigger after each luck line

-- Roll timing (seconds).
local POV_SPAN = 2.6 -- slow ticks for the underwater view; begin() is called as it starts
local RUSH_POWER = 1.55 -- after the swim, progress along the odds accelerates into the reveal
local HOLD = 0.12 -- a breath on the near-final number, then the real odds slam in
local TICK_GAP = 1 / 16
local RISER_LEAD = 2.2 -- the riser starts this long before the catch lands (Rare and up)
local EARLY_LETTERS = 0.55 -- share of the name spelled out before the slam
local MONEY_DELAY, MONEY_TIME = 0.3, 0.8
local SKIP_DELAY = 0.6

local DROP = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local POP = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local BEAT = TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local GROW = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local SLAM = TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local NAME_SLAM = TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local STAMP = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local FADE_IN = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FADE_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

function Local.Tween(object: Instance, info: TweenInfo, goal)
	local t = TweenService:Create(object, info, goal)
	t:Play()
	return t
end

function Local.TierOf(odds: number): number
	local tier = 0
	for i, threshold in TIERS do
		if odds >= threshold then
			tier = i
		end
	end
	return tier
end

function Local.FormatOdds(odds: number): string
	local digits = string.format("%d", odds)
	local withCommas = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	return `1 in {withCommas}`
end

-- "$7.5K/s": K / M / B with one decimal, dropping a trailing ".0".
function Local.FormatMoney(amount: number): string
	for _, unit in { { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } do
		if amount >= unit[1] then
			local text = string.format("%.1f", math.floor(amount / unit[1] * 10) / 10):gsub("%.0$", "")
			return `${text}{unit[2]}/s`
		end
	end
	return `${math.floor(amount)}/s`
end

function Local.StingerName(tier: number): string
	if tier >= 4 then
		return "RevealLegendary"
	elseif tier >= 3 then
		return "RevealEpic"
	elseif tier >= 1 then
		return "RevealRare"
	end
	return "RevealCommon"
end

------------------------------------------------------------------------
-- The roll: "1 in 1" from the moment the underwater view starts. Through that swim the
-- digits tick and the gaps shrink. After it, the count accelerates up to the reveal.
------------------------------------------------------------------------
function Local.CurveValue(top: number, t: number, finish: number, slowClock: number, cap: number): number
	if top <= 1 or finish <= 1e-4 then
		return 1
	end
	t = math.clamp(t, 0, finish)
	if cap >= top or slowClock >= finish - 1e-3 then
		return math.exp(math.log(top) * t / finish)
	end
	if t <= slowClock then
		return math.exp(math.log(cap) * t / slowClock)
	end
	local s = (t - slowClock) / (finish - slowClock)
	return math.exp(math.log(cap) + (math.log(top) - math.log(cap)) * s ^ RUSH_POWER)
end

function Local.ClockFor(value: number, top: number, finish: number, slowClock: number, cap: number): number
	if value <= 1 then
		return 0
	end
	if cap >= top or slowClock >= finish - 1e-3 then
		return finish * math.log(value) / math.log(top)
	end
	if value <= cap then
		return slowClock * math.log(value) / math.log(cap)
	end
	local e = (math.log(value) - math.log(cap)) / (math.log(top) - math.log(cap))
	return slowClock + (finish - slowClock) * e ^ (1 / RUSH_POWER)
end

function Local.BuildRoll(target: number, landAt: number, luckTier: number)
	local points = { { value = 1, tier = 0 } }
	if target >= 2 then
		local top = if target <= 12 then target - 1 else math.floor(target * (0.7 + math.random() * 0.2))
		top = math.min(top, target - 1)
		if top > 1 then
			table.insert(points, { value = top, tier = 0, final = true })
		end
	end
	local topValue = points[#points].value
	local finish = math.max(landAt - HOLD, 0.4)
	local twoPhase = topValue > 7 and finish > POV_SPAN + 0.35
	local slowClock = if twoPhase then POV_SPAN else finish
	local cap = if twoPhase then 7 else topValue

	for _, point in points do
		local at = Local.ClockFor(point.value, topValue, finish, slowClock, cap)
		point.at, point.leave = at, at
	end

	-- Step through every luck line except the last. That one lands with the catch,
	-- so it is not played again at the end of the count.
	local beats = {}
	local luck = math.clamp(luckTier, 0, #TIER_NAMES)
	if luck > 1 then
		local from = math.min(finish * 0.22, 1.1)
		for i = 1, luck - 1 do
			table.insert(beats, { tier = i, at = from + (finish - from) * (i / luck) })
		end
	end
	return {
		points = points,
		beats = beats,
		start = 0,
		finish = finish,
		topTier = luck,
		topValue = topValue,
		landAt = landAt,
		slowClock = slowClock,
		cap = cap,
		nameFrom = if twoPhase then slowClock else finish * 0.5,
	}
end

function Local.RollValue(roll, t: number): (number, number)
	local points = roll.points
	if t >= roll.finish then
		return roll.topValue, #points
	end
	local node = 1
	for i = 2, #points do
		if t >= points[i].at then
			node = i
		else
			break
		end
	end
	local shown = math.floor(Local.CurveValue(roll.topValue, t, roll.finish, roll.slowClock, roll.cap) + 1e-4)
	if node < #points then
		shown = math.min(shown, points[node + 1].value - 1)
	end
	shown = math.clamp(shown, points[node].value, roll.topValue)
	return shown, node
end

------------------------------------------------------------------------
-- UI
------------------------------------------------------------------------
-- A plain frame that sits in a list layout and holds one item, which can then rotate
-- (a UIListLayout's direct children ignore Rotation).
function Local.NewSlot(parent: Instance, name: string, order: number): Frame
	local slot = Instance.new("Frame")
	slot.Name = name .. "Slot"
	slot.BackgroundTransparency = 1
	slot.AutomaticSize = Enum.AutomaticSize.XY
	slot.Size = UDim2.fromOffset(0, 0)
	slot.LayoutOrder = order
	slot.ZIndex = 3
	slot.Parent = parent
	return slot
end

function Local.NewLabel(parent: Instance, name: string, size: number, stroke: number, order: number, rotates: boolean?): (TextLabel, UIScale)
	if rotates then
		parent = Local.NewSlot(parent, name, order)
	end
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, size + 10)
	label.Font = Enum.Font.FredokaOne
	label.TextSize = size
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = ""
	label.LayoutOrder = order
	label.ZIndex = 3
	label.Parent = parent
	local outline = Instance.new("UIStroke")
	outline.Name = "Outline"
	outline.Color = Color3.new(0, 0, 0)
	outline.Thickness = stroke
	outline.LineJoinMode = Enum.LineJoinMode.Round
	outline.Parent = label
	local pop = Instance.new("UIScale")
	pop.Name = "Pop"
	pop.Parent = label
	return label, pop
end

-- A zero-size anchor at a point on the screen, scaled to fit, holding a centred stack.
function Local.NewStack(parent: Instance, name: string, y: number): (Frame, UIScale, Frame, UIScale)
	local holder = Instance.new("Frame")
	holder.Name = name
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromScale(0.5, y)
	holder.Size = UDim2.fromOffset(0, 0)
	holder.Parent = parent
	local fit = Instance.new("UIScale")
	fit.Name = "Fit"
	fit.Parent = holder
	local stack = Instance.new("Frame")
	stack.Name = "Stack"
	stack.BackgroundTransparency = 1
	stack.AnchorPoint = Vector2.new(0.5, 0)
	stack.AutomaticSize = Enum.AutomaticSize.XY
	stack.Size = UDim2.fromOffset(0, 0)
	stack.ZIndex = 2
	stack.Parent = holder
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, -6)
	list.Parent = stack
	local grow = Instance.new("UIScale")
	grow.Name = "Grow"
	grow.Parent = stack
	return holder, fit, stack, grow
end

Shared.__index = Shared

function Shared.new(playerGui: Instance, options)
	local self = setmetatable({}, Shared)
	self.sounds = options.sounds
	self.punchCamera = options.punch
	self.clock = options.clock or os.clock
	self.shown = false
	self.landed = true
	self.skip = false
	self.token = 0

	local old = playerGui:FindFirstChild("CatchReveal")
	if old then
		old:Destroy()
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "CatchReveal"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = options.displayOrder or 10
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = playerGui
	self.screen = screen

	-- Full-screen flash in the rarity colour.
	local flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Visible = false
	flash.ZIndex = 1
	flash.Parent = screen
	self.flash = flash

	-- Top and bottom edges that darken during the hold, closing in on the odds.
	self.edges = {}
	for _, side in { "Top", "Bottom" } do
		local edge = Instance.new("Frame")
		edge.Name = side .. "Edge"
		edge.AnchorPoint = Vector2.new(0, if side == "Top" then 0 else 1)
		edge.Position = UDim2.fromScale(0, if side == "Top" then 0 else 1)
		edge.Size = UDim2.fromScale(1, 0.26)
		edge.BackgroundColor3 = Color3.new(0, 0, 0)
		edge.BackgroundTransparency = 1
		edge.BorderSizePixel = 0
		edge.ZIndex = 2
		edge.Parent = screen
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = if side == "Top" then 90 else -90
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.45, 0.7),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = edge
		table.insert(self.edges, edge)
	end
	self.edgeAlpha = Instance.new("NumberValue")
	self.edgeAlpha.Changed:Connect(function(alpha)
		for _, edge in self.edges do
			edge.BackgroundTransparency = 1 - alpha
		end
	end)

	-- Everything with text. A plain Frame, not a CanvasGroup: anything inside a clipping
	-- container can't rotate, and the rarity word, tremble and NEW! badge all rotate.
	local layer = Instance.new("Frame")
	layer.Name = "Layer"
	layer.Size = UDim2.fromScale(1, 1)
	layer.BackgroundTransparency = 1
	layer.Visible = false
	layer.ZIndex = 3
	layer.Parent = screen
	self.layer = layer

	-- Odds at the top: the rarity word above "1 in N".
	local countHolder, countFit, countStack, countGrow = Local.NewStack(layer, "Odds", COUNT_Y)
	self.countFit, self.countStack, self.countGrow = countFit, countStack, countGrow
	self.rarity, self.rarityPop = Local.NewLabel(countStack, "Rarity", RARITY_SIZE, 4, 1, true)
	self.count, self.countPop = Local.NewLabel(countStack, "Count", COUNT_SIZE, 6, 2, true)

	-- A soft band of light that bursts out behind the odds on the slam.
	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.AnchorPoint = Vector2.new(0.5, 0.5)
	shine.Position = UDim2.fromOffset(0, RARITY_SIZE + 4 + (COUNT_SIZE + 10) / 2)
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BackgroundTransparency = 1
	shine.BorderSizePixel = 0
	shine.Visible = false
	shine.ZIndex = 1
	shine.Parent = countHolder
	local shineCorner = Instance.new("UICorner")
	shineCorner.CornerRadius = UDim.new(1, 0)
	shineCorner.Parent = shine
	local shineFade = Instance.new("UIGradient")
	shineFade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.2),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(0.7, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	shineFade.Parent = shine
	self.shine = shine

	-- Name below the action: a row of [spacer][name][NEW!] (the spacer keeps the name
	-- centred when the badge shows), then the money, then "Tap to continue".
	local _, nameFit, nameStack, nameGrow = Local.NewStack(layer, "Catch", NAME_Y)
	self.nameFit, self.nameStack, self.nameGrow = nameFit, nameStack, nameGrow
	local row = Instance.new("Frame")
	row.Name = "Row"
	row.BackgroundTransparency = 1
	row.AutomaticSize = Enum.AutomaticSize.XY
	row.Size = UDim2.fromOffset(0, 0)
	row.LayoutOrder = 1
	row.ZIndex = 3
	row.Parent = nameStack
	local rowList = Instance.new("UIListLayout")
	rowList.FillDirection = Enum.FillDirection.Horizontal
	rowList.VerticalAlignment = Enum.VerticalAlignment.Center
	rowList.SortOrder = Enum.SortOrder.LayoutOrder
	rowList.Padding = UDim.new(0, 16)
	rowList.Parent = row
	local spacer = Instance.new("Frame")
	spacer.Name = "Spacer"
	spacer.BackgroundTransparency = 1
	spacer.Size = UDim2.fromOffset(104, 10)
	spacer.LayoutOrder = 0
	spacer.Visible = false
	spacer.Parent = row
	self.spacer = spacer
	self.nameLabel, self.namePop = Local.NewLabel(row, "Title", NAME_SIZE, 5, 1)

	local badgeSlot = Local.NewSlot(row, "NewBadge", 2)
	badgeSlot.Visible = false
	self.badgeSlot = badgeSlot
	local badge = Instance.new("Frame")
	badge.Name = "NewBadge"
	badge.Size = UDim2.fromOffset(104, 44)
	badge.Rotation = -12
	badge.BackgroundColor3 = Color3.new(1, 1, 1)
	badge.BorderSizePixel = 0
	badge.ZIndex = 4
	badge.Parent = badgeSlot
	do
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = badge
		local shade = Instance.new("UIGradient")
		shade.Rotation = 90
		shade.Color = ColorSequence.new(Color3.fromRGB(255, 196, 40), Color3.fromRGB(255, 122, 20))
		shade.Parent = badge
		local border = Instance.new("UIStroke")
		border.Color = Color3.fromRGB(23, 27, 36)
		border.Thickness = 3.5
		border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		border.Parent = badge
		local text = Instance.new("TextLabel")
		text.BackgroundTransparency = 1
		text.Size = UDim2.fromScale(1, 1)
		text.Font = Enum.Font.FredokaOne
		text.TextSize = 30
		text.TextColor3 = Color3.new(1, 1, 1)
		text.Text = "NEW!"
		text.ZIndex = 5
		text.Parent = badge
		local outline = Instance.new("UIStroke")
		outline.Color = Color3.fromRGB(23, 27, 36)
		outline.Thickness = 3
		outline.Parent = text
	end
	self.badge = badge
	self.badgePop = Instance.new("UIScale")
	self.badgePop.Parent = badge

	self.money, self.moneyPop = Local.NewLabel(nameStack, "Money", MONEY_SIZE, 4, 2)
	self.continue = Local.NewLabel(nameStack, "Continue", CONTINUE_SIZE, 2.5, 3)
	self.continue.Text = "Tap to continue"

	-- A tap once the catch is revealed ends the shot early.
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or not self.shown or not self.landed or self.skip then
			return
		end
		if self.clock() - (self.landedAt or 0) < SKIP_DELAY then
			return
		end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.ButtonA or input.KeyCode == Enum.KeyCode.Space
			or input.KeyCode == Enum.KeyCode.Return then
			self.skip = true
		end
	end)
	return self
end

------------------------------------------------------------------------
-- Sound, flash, camera
------------------------------------------------------------------------
function Shared:_play(name: string, volume: number?, speed: number?, regionEnd: number?): Sound?
	local template = self.sounds and self.sounds:FindFirstChild(name)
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

-- One reused tick, restarted each time (a clone per tick would pile up at 16 a second).
function Shared:_tick(speed: number, volume: number?)
	if not self.tickSound then
		local template = self.sounds and self.sounds:FindFirstChild("LuckTick")
		if not template or not template:IsA("Sound") then
			return
		end
		self.tickSound = template:Clone()
		self.tickVolume = template.Volume
		self.tickSound.Parent = SoundService
	end
	local sound = self.tickSound :: Sound
	sound.Volume = volume or self.tickVolume
	sound.PlaybackSpeed = speed
	sound.TimePosition = 0
	sound:Play()
end

function Shared:_flash(color: Color3, strength: number, duration: number)
	local flash = self.flash
	flash.BackgroundColor3 = color
	flash.BackgroundTransparency = 1 - strength
	flash.Visible = true
	Local.Tween(flash, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 })
end

function Shared:_punch(shake: number, fovKick: number, duration: number)
	if self.punchCamera then
		self.punchCamera(shake, fovKick, duration)
	end
end

function Shared:_startRiser(remaining: number)
	local template = self.sounds and self.sounds:FindFirstChild("RevealRiser")
	if not template or not template:IsA("Sound") then
		self.riser = false
		return
	end
	-- Start partway in, so the swell's hard end meets the catch landing.
	local length = if template.TimeLength > 0 then template.TimeLength else 4.13
	local sound = template:Clone()
	sound.Volume = template.Volume * (0.6 + 0.13 * self.roll.topTier)
	sound.Parent = SoundService
	sound.TimePosition = math.max(length - remaining, 0)
	sound:Play()
	sound.TimePosition = math.max(length - remaining, 0)
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	self.riser = sound
end

-- Ends the build-up under the hold: the riser and the heartbeat.
function Shared:_stopRiser()
	for _, key in { "riser", "heartbeat" } do
		local sound = self[key]
		self[key] = nil
		if sound then
			Local.Tween(sound, TweenInfo.new(0.1), { Volume = 0 })
			task.delay(0.15, function()
				sound:Destroy()
			end)
		end
	end
end

-- A long celebration sound (crowd, choir) that is faded out if the shot ends before it does.
function Shared:_playTail(name: string, volume: number, speed: number?, delay: number?)
	local token = self.token
	task.delay(delay or 0, function()
		if self.token ~= token or not self.shown then
			return
		end
		local sound = self:_play(name, volume, speed)
		if sound then
			self.tails = self.tails or {}
			table.insert(self.tails, sound)
		end
	end)
end

function Shared:_fadeTails(duration: number?)
	local fade = duration or 0.6
	for _, sound in self.tails or {} do
		if sound.Parent then
			Local.Tween(sound, TweenInfo.new(fade), { Volume = 0 })
			task.delay(fade + 0.05, function()
				sound:Destroy()
			end)
		end
	end
	self.tails = nil
end

------------------------------------------------------------------------
-- Name: one blank per letter; most fill in, at random, through the roll, the rest land
-- with the slam, so the name never gives the catch away before the odds do.
------------------------------------------------------------------------
function Shared:_setupName(name: string)
	self.nameChars, self.nameShown, self.nameSchedule = {}, {}, {}
	local letters = {}
	for _, code in utf8.codes(name) do
		local char = utf8.char(code)
		table.insert(self.nameChars, char)
		table.insert(self.nameShown, false)
		if char ~= " " then
			table.insert(letters, #self.nameChars)
		end
	end
	for i = #letters, 2, -1 do
		local j = math.random(1, i)
		letters[i], letters[j] = letters[j], letters[i]
	end
	local early = math.floor(#letters * EARLY_LETTERS)
	local from, to = self.roll.nameFrom, self.roll.finish
	for k = 1, early do
		local at = if early == 1 then to else from + (to - from) * (k - 1) / (early - 1)
		table.insert(self.nameSchedule, { at = at, index = letters[k] })
	end
	self:_renderName()
end

function Shared:_renderName()
	local parts = table.create(#self.nameChars)
	for i, char in self.nameChars do
		if char == " " then
			parts[i] = "  "
		else
			parts[i] = if self.nameShown[i] then char else "_"
		end
	end
	self.nameLabel.Text = table.concat(parts)
end

-- At most one letter a frame, so each gets its own pop and click.
function Shared:_updateName(t: number)
	local nextLetter = self.nameSchedule[1]
	if not nextLetter or t < nextLetter.at then
		return
	end
	table.remove(self.nameSchedule, 1)
	self.nameShown[nextLetter.index] = true
	self:_renderName()
	self.namePop.Scale = 1.1
	Local.Tween(self.namePop, POP, { Scale = 1 })
	local progress = math.clamp((t - self.roll.start) / math.max(self.roll.finish - self.roll.start, 0.1), 0, 1)
	self:_play("LuckPulse", 0.22, 1 + 0.5 * progress, 0.12)
end

------------------------------------------------------------------------
-- Beats
------------------------------------------------------------------------
function Shared:_dropIn()
	self.rolling = true
	self.countStack.Visible = true
	self.countStack.Position = UDim2.fromOffset(0, -140)
	self.countGrow.Scale = 0.5
	Local.Tween(self.countStack, DROP, { Position = UDim2.fromOffset(0, 0) })
	Local.Tween(self.countGrow, DROP, { Scale = 1 })
	self:_play("LuckPulse", 0.3, 0.8)
	self:_play("RevealWhoosh", nil, 1.15) -- the odds fly in
end

-- The name stays off the underwater view. It comes in once the count is speeding up.
function Shared:_showName()
	if self.hideName or self.nameStack.Visible then
		return
	end
	self.nameStack.Visible = true
	self.nameGrow.Scale = 0.6
	Local.Tween(self.nameGrow, DROP, { Scale = 1 })
end

-- The count has reached a luck line. Each one hits harder than the last. The number keeps going.
function Shared:_tierBeat(tier: number)
	self.tier = tier
	local color = TIER_COLORS[tier]
	local beat = TweenInfo.new(0.32 + 0.035 * tier, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local side = if tier % 2 == 0 then 1 else -1
	self.rarity.Text = TIER_NAMES[tier]
	self.rarity.TextColor3 = color
	self.rarityPop.Scale = 2.5 + 0.55 * tier
	self.rarity.Rotation = -side * (12 + 3 * tier)
	Local.Tween(self.rarityPop, beat, { Scale = 1.04 + 0.03 * tier })
	Local.Tween(self.rarity, beat, { Rotation = 0 })
	self.count.TextColor3 = color
	self.countPop.Scale = 1.4 + 0.28 * tier
	Local.Tween(self.countPop, beat, { Scale = 1 })
	self.count.Rotation = side * (9 + 2.5 * tier)
	Local.Tween(self.count, beat, { Rotation = 0 })
	self.countStack.Position = UDim2.fromOffset(side * (8 + 5 * tier), -6 - 3 * tier)
	Local.Tween(self.countStack, beat, { Position = UDim2.fromOffset(0, 0) })
	Local.Tween(self.countGrow, GROW, { Scale = 1 + GROW_PER_TIER * tier })
	self:_flash(color, math.min(0.24 + 0.11 * tier, 0.9), 0.32 + 0.05 * tier)
	self:_burstShine(color, tier)
	self:_punch(0.2 + 0.18 * tier, -(4.5 + 2.5 * tier), 0.28 + 0.04 * tier)
	self:_play("LuckPulse", math.min(0.55 + 0.07 * tier, 1), 0.78 + 0.05 * tier)
	if tier >= 2 then
		self:_play("RevealImpact", math.min(0.28 + 0.12 * (tier - 1), 0.95), 1.2 - 0.045 * tier)
	end
	-- A sparkle on every luck line, brighter and louder each time; from Legendary up a whoosh
	-- rides on it, and from Mythic the crowd starts to stir.
	self:_play("RevealSparkle", math.min(0.25 + 0.07 * tier, 0.75), 0.85 + 0.09 * tier)
	if tier >= 4 then
		self:_play("RevealWhoosh", 0.3 + 0.05 * tier, 0.8 + 0.06 * tier)
	end
	if tier >= 4 then
		Local.Tween(self.edgeAlpha, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Value = math.min(0.08 + 0.03 * tier, 0.26),
		})
	end
end

-- At the top, waiting for the catch: creep bigger, close in, swell.
function Shared:_beginHold(t: number)
	self.holding = true
	local tier = self.tier
	local remaining = math.max(self.roll.landAt - t, 0.2)
	Local.Tween(self.countPop, TweenInfo.new(remaining + 0.3, Enum.EasingStyle.Linear), { Scale = 1.04 + 0.01 * tier })
	if tier >= 2 then
		Local.Tween(self.edgeAlpha, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Value = math.min(0.12 + 0.035 * tier, 0.34),
		})
	end
end

function Shared:_tremble(elapsed: number)
	local k = math.min(elapsed / 0.7, 1)
	local amp = (1 + 1.4 * self.tier) * k
	local now = self.clock()
	self.countStack.Position = UDim2.fromOffset(
		math.noise(now * 23, 0.31) * 2 * amp,
		math.noise(now * 23, 7.7) * 2 * amp
	)
	self.count.Rotation = math.noise(now * 17, 3.3) * 1.2 * self.tier * k
end

function Shared:_burstShine(color: Color3, tier: number)
	local shine = self.shine
	shine.BackgroundColor3 = color
	shine.Size = UDim2.fromOffset(240, 40)
	shine.BackgroundTransparency = 0.15
	shine.Visible = true
	Local.Tween(shine, TweenInfo.new(0.55 + 0.1 * tier, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(700 + 130 * tier, 120 + 16 * tier),
		BackgroundTransparency = 1,
	})
end

function Shared:_stampNew()
	self.spacer.Visible = true
	self.badgeSlot.Visible = true
	self.badgePop.Scale = 2.6
	self.badge.Rotation = -32
	Local.Tween(self.badgePop, STAMP, { Scale = 1 })
	Local.Tween(self.badge, STAMP, { Rotation = -12 })
	self:_play("LuckPulse", 0.4, 1.45)
end

function Shared:_updateMoney(now: number)
	if not self.moneyAt or now < self.moneyAt then
		return
	end
	local amount = self.info.money
	if not self.money.Visible then
		self.money.Visible = true
		self.money.TextColor3 = MONEY_COLOR
	end
	local p = math.clamp((now - self.moneyAt) / MONEY_TIME, 0, 1)
	local text = Local.FormatMoney(amount * (1 - (1 - p) ^ 3))
	if text ~= self.money.Text then
		self.money.Text = text
		if now - (self.lastMoneyTick or 0) >= 0.05 then
			self.lastMoneyTick = now
			self:_tick(1.3 + 0.7 * p, 0.25)
		end
	end
	if p >= 1 then
		self.moneyAt = nil
		self.moneyPop.Scale = 1.4
		Local.Tween(self.moneyPop, BEAT, { Scale = 1 })
		self:_play("LuckPulse", 0.4, 1.25)
		local tier = Local.LuckTierOf(self.info.rarity)
		if tier >= 2 then
			self:_play("RevealSparkle", math.min(0.3 + 0.06 * tier, 0.7), 1.45)
		end
	end
end

------------------------------------------------------------------------
-- API
------------------------------------------------------------------------
function Shared:_fit()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local view = camera.ViewportSize
	local scale = math.clamp(math.min(view.Y / DESIGN_HEIGHT, view.X / DESIGN_WIDTH), 0.45, 1.6)
	self.countFit.Scale = scale
	self.nameFit.Scale = scale
end

-- `info`: { name, odds, money, isNew }. `landAt`: seconds from now until the catch lands.
-- `hideName`: keep the name off screen until it lands (machine hauls).
function Shared:begin(info, landAt: number, hideName: boolean?)
	self.token += 1
	self.info = info
	self.hideName = hideName == true
	self.roll = Local.BuildRoll(math.max(1, info.odds), landAt, Local.LuckTierOf(info.rarity))
	self.started = self.clock()
	self.shown, self.landed, self.skip = true, false, false
	self.rolling, self.holding = false, false
	self.node, self.tier, self.value, self.beat = 1, 0, 1, 0
	self.moneyAt, self.lastMoneyTick = nil, nil
	self:_stopRiser()
	self:_fadeTails()
	self.riser = nil
	self:_fit()

	self.edgeAlpha.Value = 0
	self.flash.Visible = false
	self.shine.Visible = false
	self:_setFade(0)
	self.layer.Visible = true
	self.countStack.Visible = false
	self.countStack.Position = UDim2.fromOffset(0, 0)
	self.countGrow.Scale = 1
	self.count.Text = Local.FormatOdds(1)
	self.count.TextColor3 = TIER_COLORS[0]
	self.count.Rotation = 0
	self.countPop.Scale = 1
	self.rarity.Text = ""
	self.rarity.Rotation = 0
	self.rarityPop.Scale = 1
	self.nameStack.Visible = false
	self.nameGrow.Scale = 1
	self.namePop.Scale = 1
	self.nameLabel.TextColor3 = Local.RarityColor(info.rarity)
	self:_setupName(info.name)
	self.badgeSlot.Visible = false
	self.spacer.Visible = false
	self.money.Visible = false
	self.money.Text = ""
	self.moneyPop.Scale = 1
	self.continue.Visible = false
end

function Shared:update()
	if not self.shown then
		return
	end
	local now = self.clock()
	if self.landed then
		self:_updateMoney(now)
		return
	end
	local t = now - self.started
	local roll = self.roll
	if not self.rolling then
		if t < roll.start then
			return
		end
		self:_dropIn()
	end
	if not self.hideName and t >= roll.nameFrom then
		self:_showName()
		self:_updateName(t)
	end
	local value, node = Local.RollValue(roll, t)
	self.node = node
	local beats = roll.beats
	while self.beat < #beats and t >= beats[self.beat + 1].at do
		self.beat += 1
		self:_tierBeat(beats[self.beat].tier)
	end
	if value ~= self.value then
		self.value = value
		self.count.Text = Local.FormatOdds(value)
		self.count.TextColor3 = TIER_COLORS[self.tier]
		if now - (self.lastTick or 0) >= TICK_GAP then
			self.lastTick = now
			local progress = math.clamp((t - roll.start) / math.max(roll.finish - roll.start, 0.1), 0, 1)
			self:_tick(0.9 + 0.7 * progress + 0.05 * self.tier)
			self.countPop.Scale = 1.08
			Local.Tween(self.countPop, POP, { Scale = 1 })
		end
	end
	if self.riser == nil and roll.topTier >= 2 and t >= roll.landAt - RISER_LEAD then
		self:_startRiser(roll.landAt - t)
	end
	-- Epic and up: a heartbeat under the run-in to the slam, faster the luckier the catch.
	local luck = Local.LuckTierOf(self.info.rarity)
	if self.heartbeat == nil and luck >= 3 and t >= roll.landAt - RISER_LEAD then
		self.heartbeat = self:_play("RevealHeartbeat", nil, 1 + 0.12 * (luck - 3)) or false
		if self.heartbeat then
			self.heartbeat.Volume *= 0.75 + 0.1 * (luck - 3)
		end
	end
	if node == #roll.points and t >= roll.finish then
		if not self.holding then
			self:_beginHold(t)
		end
		self:_tremble(t - roll.finish)
	end
end

-- The catch is shown: the real odds and the whole name land, with the full hit.
function Shared:land()
	if not self.shown or self.landed then
		return
	end
	local now = self.clock()
	self.landed, self.landedAt = true, now
	local token = self.token
	if not self.rolling then
		self:_dropIn() -- it landed before the roll began
	end
	self.countStack.Position = UDim2.fromOffset(0, 0)
	self.count.Rotation = 0
	self:_stopRiser()
	Local.Tween(self.edgeAlpha, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = 0 })

	local info = self.info
	local odds = math.max(1, info.odds)
	local tier = Local.LuckTierOf(info.rarity)
	local color = TIER_COLORS[tier]
	self.tier = math.max(self.tier, tier)
	self.count.Text = Local.FormatOdds(odds)
	self.count.TextColor3 = color
	-- Both settle a size bigger than the hold left them, so the payoff never shrinks.
	self.countPop.Scale = if tier >= 4 then 2.2 else 1.6 + 0.1 * tier
	Local.Tween(self.countPop, SLAM, { Scale = 1.06 + 0.01 * tier })
	Local.Tween(self.countGrow, GROW, { Scale = 1 + GROW_PER_TIER * tier })
	if tier > 0 then
		self.rarity.Text = TIER_NAMES[tier]
		self.rarity.TextColor3 = color
		self.rarityPop.Scale = 3
		self.rarity.Rotation = -14
		Local.Tween(self.rarityPop, SLAM, { Scale = 1.05 + 0.02 * tier })
		Local.Tween(self.rarity, SLAM, { Rotation = 0 })
	end

	-- The whole name at once, zooming down from huge.
	for i in self.nameShown do
		self.nameShown[i] = true
	end
	self.nameSchedule = {}
	self:_renderName()
	self.nameLabel.TextColor3 = Local.RarityColor(info.rarity)
	self.nameStack.Visible = true
	self.nameGrow.Scale = 1
	self.namePop.Scale = if tier >= 3 then 2.6 else 2
	Local.Tween(self.namePop, NAME_SLAM, { Scale = 1 })

	-- The hit, bigger for rarer catches.
	local strength = math.min(0.45 + 0.08 * tier, 0.8)
	local flashTime = 0.55 + 0.1 * tier
	local shake, fovKick, punchTime = 0.1 + 0.07 * tier, 0, 0.38 + 0.08 * tier -- shake, no zoom
	if tier >= 6 then
		strength, flashTime, shake, punchTime = 0.96, 1.2, 1.6, 1.05
	elseif tier >= 5 then
		strength, flashTime, shake, punchTime = 0.9, 1, 1.15, 0.9
	end
	self:_flash(color, strength, flashTime)
	self:_burstShine(color, tier)
	self:_punch(shake, fovKick, punchTime)
	if tier >= 4 then
		self:_play("RevealImpact", 0.85, 0.9)
	elseif tier >= 2 then
		self:_play("RevealImpact", 0.55, 1.05)
	else
		self:_play("RevealImpact", 0.3, 1.25)
	end
	local stinger = self:_play(Local.StingerName(tier))
	if stinger and tier >= 6 then
		stinger.Volume, stinger.PlaybackSpeed = 1, 0.86
	elseif stinger and tier >= 5 then
		stinger.Volume, stinger.PlaybackSpeed = 0.9, 0.94
	end
	-- A sparkle on top from Rare up (no crowd: the user doesn't want cheering).
	if tier >= 2 then
		self:_play("RevealSparkle", math.min(0.4 + 0.08 * tier, 0.9), 1.1)
	end

	if (info.money or 0) > 0 then
		self.moneyAt = now + MONEY_DELAY
	end
	if info.isNew then
		task.delay(0.22, function()
			if self.token == token and self.shown then
				self:_stampNew()
			end
		end)
	end
	task.delay(SKIP_DELAY, function()
		if self.token == token and self.shown then
			self.continue.Visible = true
			self.continue.TextTransparency = 1
			self.continue.Outline.Transparency = 1
			Local.Tween(self.continue, FADE_IN, { TextTransparency = 0.15 })
			Local.Tween(self.continue.Outline, FADE_IN, { Transparency = 0.15 })
		end
	end)
end

-- `instant` clears it at once (the shot is over); otherwise it fades out.
function Shared:hide(instant: boolean?)
	if not self.shown then
		return
	end
	self.token += 1
	self.shown, self.landed = false, true
	self:_stopRiser()
	self:_fadeTails()
	self.edgeAlpha.Value = 0
	local token = self.token
	if instant then
		self.layer.Visible = false
		self.flash.Visible = false
		return
	end
	local fades = {}
	for _, item in self.layer:GetDescendants() do
		if item:IsA("TextLabel") then
			table.insert(fades, Local.Tween(item, FADE_OUT, { TextTransparency = 1 }))
		elseif item:IsA("UIStroke") then
			table.insert(fades, Local.Tween(item, FADE_OUT, { Transparency = 1 }))
		end
	end
	table.insert(fades, Local.Tween(self.badge, FADE_OUT, { BackgroundTransparency = 1 }))
	self.fades = fades
	task.delay(FADE_OUT.Time, function()
		if self.token == token then
			self.layer.Visible = false
		end
	end)
end

-- Every label, outline and the badge at one transparency (0 = shown).
function Shared:_setFade(alpha: number)
	for _, fade in self.fades or {} do
		fade:Cancel() -- a fade-out still running from the last reveal
	end
	self.fades = nil
	for _, item in self.layer:GetDescendants() do
		if item:IsA("TextLabel") then
			item.TextTransparency = alpha
		elseif item:IsA("UIStroke") then
			item.Transparency = alpha
		end
	end
	self.badge.BackgroundTransparency = alpha
end

Shared.TierOf = Local.TierOf
Shared.BuildRoll = Local.BuildRoll
Shared.RollValue = Local.RollValue

return Shared
