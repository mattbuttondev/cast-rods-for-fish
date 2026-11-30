--[[
	MoneyFly (client)
	A burst of icons that pop out at a point on screen and fly, on curved paths, into a target
	GuiObject (e.g. the money stat's icon), which bumps as each one lands with a pop
	(Scripts/UiSounds "MoneyLand", a little higher for each icon in the burst).

		MoneyFly.Burst(fromCenter, target, image, options?)
			fromCenter  Vector2 screen point (same space as GuiObject.AbsolutePosition)
			target      GuiObject the icons fly into (its centre)
			image       the icon image
			options     { count, size, spread }  (defaults below; px at a 1080 px tall screen,
			            scaled to the actual screen height)

	Into the cash stat (MainGui Stats.Cash.Icon, using its own image):
		MoneyFly.ToCash(fromCenter)
		MoneyFly.ExpectFrom(button)  -- note where a sale was asked for (e.g. the Yes button)...
		MoneyFly.Collect()           -- ...and fly from there when the money arrives (within
		                             -- EXPECT_WINDOW s; otherwise from the middle of the screen).
		                             -- Controllers/Notifications calls Collect for every
		                             -- money banner ("Sold for $X!": sound "Purchase").

	Drawn on its own ScreenGui ("MoneyFly", IgnoreGuiInset like MainGui, above it) so menus
	hiding or sliding the HUD don't take the icons with them. Menus that switch other ScreenGuis
	off leave it alone (Scripts/MenuMovement.KeepScreenGui), and a burst switches it back on in
	case anything else turned it off.
]]

local MoneyFly = {}

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UiSounds = require(script.Parent:WaitForChild("UiSounds"))

local COUNT = 6
-- Pixel sizes below are for a 1080 px tall screen and are scaled by the screen's height, so the
-- icons look the same size on every resolution (see screenScale).
local REFERENCE_HEIGHT = 1080
local SIZE = 70 -- px, start size (shrinks toward the target's size as it lands)
local SPREAD = 60 -- px, how far from the start point the icons pop out to
local STAGGER = 0.07 -- s between icons setting off
local POP_TIME = 0.22 -- s popping out
local HOLD_TIME = 0.12 -- s hovering before flying
local FLY_TIME = { 0.55, 0.75 } -- s, random per icon
local CURVE = { 80, 200 } -- px sideways bow of the path, random per icon (either side)
local DISPLAY_ORDER = 50
local POP_PITCH_FROM, POP_PITCH_STEP = 0.95, 0.04 -- landing pop: first icon, then this much higher each (gentle)
local EXPECT_WINDOW = 5 -- s an ExpectFrom origin waits for its money

local MAIN_GUI = "MainGui"
local pending: { at: number, from: Vector2 }? = nil

local POP = TweenInfo.new(POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local BUMP_UP = TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local BUMP_DOWN = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

-- Screen height relative to REFERENCE_HEIGHT (MoneyFly's layer covers the whole viewport).
local function screenScale(): number
	local camera = workspace.CurrentCamera
	local height = if camera then camera.ViewportSize.Y else REFERENCE_HEIGHT
	return math.max(height, 1) / REFERENCE_HEIGHT
end

local function layer(): ScreenGui
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = playerGui:FindFirstChild("MoneyFly")
	if gui and gui:IsA("ScreenGui") then
		gui.Enabled = true
		return gui
	end
	local created = Instance.new("ScreenGui")
	created.Name = "MoneyFly"
	created.IgnoreGuiInset = true
	created.ResetOnSpawn = false
	created.DisplayOrder = DISPLAY_ORDER
	created.Parent = playerGui
	return created
end

-- Little bump of the target as an icon lands.
local function bump(target: GuiObject)
	local scale = target:FindFirstChild("MoneyFlyBump")
	if not (scale and scale:IsA("UIScale")) then
		if target:FindFirstChildOfClass("UIScale") then
			return -- someone else's scale: leave it alone
		end
		local created = Instance.new("UIScale")
		created.Name = "MoneyFlyBump"
		created.Parent = target
		scale = created
	end
	local s = scale :: UIScale
	local up = TweenService:Create(s, BUMP_UP, { Scale = 1.18 })
	up.Completed:Once(function()
		TweenService:Create(s, BUMP_DOWN, { Scale = 1 }):Play()
	end)
	up:Play()
end

local function quadratic(a: Vector2, b: Vector2, c: Vector2, t: number): Vector2
	local u = 1 - t
	return a * (u * u) + b * (2 * u * t) + c * (t * t)
end

local function flyOne(gui: ScreenGui, from: Vector2, target: GuiObject, image: string, size: number, spread: number, curve: number, landed: () -> number)
	local icon = Instance.new("ImageLabel")
	icon.Name = "MoneyIcon"
	icon.BackgroundTransparency = 1
	icon.Image = image
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Size = UDim2.fromOffset(size, size)
	icon.Position = UDim2.fromOffset(from.X, from.Y)
	icon.Rotation = math.random(-20, 20)
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = icon
	icon.Parent = gui

	-- Pop out to a random spot around the start.
	local angle = math.random() * math.pi * 2
	local popped = from + Vector2.new(math.cos(angle), math.sin(angle)) * (spread * (0.5 + math.random() * 0.5))
	TweenService:Create(scale, POP, { Scale = 1 }):Play()
	TweenService:Create(icon, POP, { Position = UDim2.fromOffset(popped.X, popped.Y) }):Play()
	task.wait(POP_TIME + HOLD_TIME)

	-- Fly along a bowed curve into the target's centre, speeding up as it goes.
	local duration = FLY_TIME[1] + math.random() * (FLY_TIME[2] - FLY_TIME[1])
	local startRotation = icon.Rotation
	local start = popped
	local endSize = math.max(target.AbsoluteSize.X, 1) / size
	local elapsed = 0
	while elapsed < duration and icon.Parent do
		elapsed += RunService.RenderStepped:Wait()
		local t = math.min(elapsed / duration, 1)
		local eased = t * t -- ease in
		local goal = target.AbsolutePosition + target.AbsoluteSize / 2
		local mid = (start + goal) / 2
		local dir = goal - start
		local side = if dir.Magnitude > 0 then Vector2.new(-dir.Y, dir.X).Unit else Vector2.zero
		local bow = icon:GetAttribute("Bow") :: number?
		if not bow then
			bow = (CURVE[1] + math.random() * (CURVE[2] - CURVE[1])) * curve * (if math.random() < 0.5 then -1 else 1)
			icon:SetAttribute("Bow", bow)
		end
		local point = quadratic(start, mid + side * (bow :: number), goal, eased)
		icon.Position = UDim2.fromOffset(point.X, point.Y)
		scale.Scale = 1 + (endSize - 1) * eased
		icon.Rotation = startRotation * (1 - eased)
	end
	icon:Destroy()
	if target.Parent then
		bump(target)
		UiSounds.Play("MoneyLand", POP_PITCH_FROM + POP_PITCH_STEP * (landed() - 1))
	end
end

function MoneyFly.Burst(fromCenter: Vector2, target: GuiObject, image: string, options: { count: number?, size: number?, spread: number? }?)
	local opts = options or {}
	local gui = layer()
	-- Pops rise in the order the icons actually land (flight times differ).
	local landedCount = 0
	local function landed(): number
		landedCount += 1
		return landedCount
	end
	-- size/spread are given at REFERENCE_HEIGHT and scaled to this screen.
	local k = screenScale()
	local size = math.max((opts.size or SIZE) * k, 1)
	local spread = (opts.spread or SPREAD) * k
	for i = 1, opts.count or COUNT do
		task.delay((i - 1) * STAGGER, flyOne, gui, fromCenter, target, image, size, spread, k, landed)
	end
end

-- The cash stat's icon on MainGui.
local function cashIcon(): ImageLabel?
	local playerGui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local mainGui = playerGui and playerGui:FindFirstChild(MAIN_GUI)
	local holder = mainGui and mainGui:FindFirstChild("BottomLeftFrame")
	local stats = holder and holder:FindFirstChild("Stats")
	local row = stats and stats:FindFirstChild("Cash")
	local icon = row and row:FindFirstChild("Icon")
	return if icon and icon:IsA("ImageLabel") then icon else nil
end

-- A GuiObject's centre in MoneyFly's space (IgnoreGuiInset): GUIs that don't ignore the inset
-- sit the top bar's height lower.
local function centreOf(gui: GuiObject): Vector2
	local centre = gui.AbsolutePosition + gui.AbsoluteSize / 2
	local screen = gui:FindFirstAncestorWhichIsA("ScreenGui")
	if screen and not screen.IgnoreGuiInset then
		centre += GuiService:GetGuiInset()
	end
	return centre
end

function MoneyFly.ToCash(fromCenter: Vector2)
	local target = cashIcon()
	if target then
		MoneyFly.Burst(fromCenter, target, target.Image)
	end
end

function MoneyFly.ExpectFrom(source: GuiObject)
	pending = { at = os.clock(), from = centreOf(source) }
end

function MoneyFly.Collect()
	local origin = pending
	pending = nil
	local from: Vector2
	if origin and os.clock() - origin.at <= EXPECT_WINDOW then
		from = origin.from
	else
		local camera = workspace.CurrentCamera
		from = if camera then camera.ViewportSize / 2 else Vector2.new(400, 300)
	end
	MoneyFly.ToCash(from)
end

return MoneyFly
