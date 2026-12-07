--[[
	RainbowWorms (client)
	MainGui.TopRightFrame.RainbowWormPurchase (Configs.RainbowWorms, Services/RainbowWorms):

		PurchaseButton     owns enough worms -> Remotes.UseRainbowWorm (prepares one)
		                   otherwise         -> prompts Config.ProductId to buy a worm
		Price.UsePrice     shown when they own enough: Count = Config.UseCost
		Price.RobuxPrice   shown otherwise: the product's Robux price
		LuckClaimed        replaces the controls when a worm is ready and supplies the cast popup artwork
		DetailsButton      opens MainGui.MainFrame.SuperLuckyCastDetailsFrame (closed by its header X or
	                   the footer ConfirmButton); hidden with the button while LuckClaimed shows

	The whole frame is shown only while the cast power meter is up (Scripts/FishingPower toggles
	it); it starts hidden.
]]

local Local = {}
local Shared = {}

local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RainbowWorms"))
local RodsConfig = require(ReplicatedStorage.Configs.Rods)
local GlobalEffects = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("GlobalEffects"))
local Notify = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Notify"))
local MainGuiLayout = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MainGuiLayout"))
local MenuMovement = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MenuMovement"))
local UiSounds = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("UiSounds"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local POP_IN = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local SLIDE_IN_TIME = 0.45
local SLIDE_OUT_TIME = 0.3
local POPUP_TIME = 1.25
local RAINBOW_CYCLE = 3 -- seconds for the rainbow on PurchaseButton to scroll one full loop
local ROBUX =utf8.char(0xE002) -- Roblox's Robux glyph, as authored in RobuxPrice

local player = Players.LocalPlayer
local prompting = false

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

function Local.Owned(): number
	local value = Local.Read("rainbowWorms")
	return if typeof(value) == "number" and value == value then math.max(0, value) else 0
end

function Local.Active(): boolean
	return player:GetAttribute(Config.ReadyAttribute) == true
end

function Local.LoadPrice(label: TextLabel?)
	if not label or Config.ProductId == 0 then
		return
	end
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(Config.ProductId, Enum.InfoType.Product)
		end)
		if ok and info and typeof(info.PriceInRobux) == "number" then
			label.Text = `{ROBUX} {info.PriceInRobux}`
		end
	end)
end

-- The Super Lucky Cast details popup. It opens over the cast meter (the HUD stays, so the
-- meter isn't disturbed; FishingPower ignores taps while it's open) and closes with the
-- meter.
function Local.BindDetails(mainGui: ScreenGui, root: GuiObject, details: GuiButton)
	local frame = MainGuiLayout.Menu(mainGui, "SuperLuckyCastDetailsFrame")
	if not frame then
		warn("[RainbowWorms] MainGui.MainFrame.SuperLuckyCastDetailsFrame is missing")
		return
	end
	frame.Visible = false
	MenuMovement.Watch(frame)

	local function setOpen(on: boolean)
		frame.Visible = on and not MainGuiLayout.IsTraining()
	end

	MainGuiLayout.TrainingChanged:Connect(function(active)
		if active then
			setOpen(false)
		end
	end)
	details.Activated:Connect(function()
		setOpen(true)
	end)
	root:GetPropertyChangedSignal("Visible"):Connect(function()
		if not root.Visible then
			setOpen(false)
		end
	end)
	local panel = frame:FindFirstChild("Frame")
	local closeButton = panel and panel:FindFirstChild("CloseButton", true)
	local confirmButton = panel and panel:FindFirstChild("ConfirmButton", true)
	for _, button in { closeButton, confirmButton } do
		if button and button:IsA("GuiButton") then
			button.Activated:Connect(function()
				setOpen(false)
			end)
		end
	end
end

-- Scrolls PurchaseButton's rainbow UIGradient: the authored colours are treated as one loop
-- (the last wraps back into the first) and the sequence is rebuilt each frame, phase-shifted,
-- so the bands slide along the gradient with no seam. Runs only while the button is on screen.
function Local.AnimateRainbow(button: GuiObject)
	local gradient = button:FindFirstChildOfClass("UIGradient")
	if not gradient then
		return
	end
	local colors = {}
	for _, keypoint in gradient.Color.Keypoints do
		table.insert(colors, keypoint.Value)
	end
	local count = #colors
	if count < 2 then
		return
	end

	-- Colour at position x (any number) on the looping palette, one colour per 1/count.
	local function sample(x: number): Color3
		local scaled = (x % 1) * count
		local index = math.floor(scaled)
		local a = colors[index + 1]
		local b = colors[(index + 1) % count + 1]
		return a:Lerp(b, scaled - index)
	end

	local phase = 0
	RunService.RenderStepped:Connect(function(dt)
		local root = button.Parent
		if not button.Visible or not (root and root:IsA("GuiObject") and root.Visible) then
			return
		end
		phase = (phase + dt / RAINBOW_CYCLE) % 1
		local keypoints = { ColorSequenceKeypoint.new(0, sample(phase)) }
		local stops = {}
		for k = 0, count - 1 do
			local t = (k / count - phase) % 1
			if t > 0.001 and t < 0.999 then
				table.insert(stops, t)
			end
		end
		table.sort(stops)
		for _, t in stops do
			table.insert(keypoints, ColorSequenceKeypoint.new(t, sample(phase + t)))
		end
		table.insert(keypoints, ColorSequenceKeypoint.new(1, sample(phase + 1)))
		gradient.Color = ColorSequence.new(keypoints)
	end)
end

local function bonusLabel(luck: number): string
	return "+" .. GlobalEffects.FormatMultiplier(luck) .. " Luck"
end

function Shared.ShowCastLuck(fishingGui: ScreenGui, topBar: GuiObject, amount: any, isBonus: boolean?, slideDown: boolean?)
	local luck = if isBonus then amount else GlobalEffects.ValidateMultiplier(amount)
	if typeof(luck) ~= "number" or not (luck > 0 and luck < math.huge) then
		return
	end

	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local mainGui = playerGui and playerGui:FindFirstChild("MainGui")
	local worm = mainGui and MainGuiLayout.WormPurchase(mainGui)
	local template = worm and worm:FindFirstChild("LuckClaimed")
	if not (template and template:IsA("ImageLabel")) then
		return
	end

	local popup = template:Clone()
	popup.Name = "CastLuckClaimed"
	popup.AnchorPoint = Vector2.new(1, 0)
	popup.Size = UDim2.fromScale(0.22, 0.105)
	popup.ZIndex = 15
	popup.Active = false
	popup.Label.Text = if isBonus then bonusLabel(luck) else GlobalEffects.FormatMultiplier(luck) .. "x LUCK"
	local scale = popup:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = popup
	local animate = not GuiService.ReducedMotionEnabled
	local slideStarted = if animate and slideDown then os.clock() else nil
	local barGui = topBar.Parent :: ScreenGui
	local function positionBelowBar()
		-- The bar and the HUD use different screen insets. Compare their absolute coordinates.
		local barBottom = (if animate then topBar.AbsolutePosition.Y else barGui.AbsolutePosition.Y)
			+ topBar.AbsoluteSize.Y
		local barOverlap = math.max(0, barBottom - fishingGui.AbsolutePosition.Y)
		local y = 0.045
		if slideStarted then
			local elapsed = os.clock() - slideStarted
			local hidden
			if elapsed < POPUP_TIME then
				local progress = math.clamp(elapsed / SLIDE_IN_TIME, 0, 1)
				hidden = 1 - TweenService:GetValue(progress, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			else
				local progress = math.clamp((elapsed - POPUP_TIME) / SLIDE_OUT_TIME, 0, 1)
				hidden = TweenService:GetValue(progress, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end
			-- When hidden, the bottom of the popup aligns with the bottom of the letterbox bar.
			y -= hidden * (popup.Size.Y.Scale + y)
		end
		popup.Position = UDim2.new(0.965, 0, y, barOverlap)
	end

	positionBelowBar()
	scale.Scale = if animate and not slideDown then 0.75 else 1
	popup.Visible = true
	popup.Parent = fishingGui
	if animate then
		if not slideDown then
			TweenService:Create(scale, POP_IN, { Scale = 1 }):Play()
		end
		local followBar = RunService.RenderStepped:Connect(positionBelowBar)
		popup.Destroying:Once(function()
			followBar:Disconnect()
		end)
	end
	task.delay(POPUP_TIME + (if slideStarted then SLIDE_OUT_TIME else 0), function()
		popup:Destroy()
	end)
end

function Shared.OnStart()
	local mainGui = player:WaitForChild("PlayerGui"):WaitForChild("MainGui") :: ScreenGui
	mainGui.ResetOnSpawn = false
	mainGui:WaitForChild("TopRightFrame"):WaitForChild("RainbowWormPurchase")
	local root = MainGuiLayout.WormPurchase(mainGui) :: GuiObject
	local meter = MainGuiLayout.Menu(mainGui, "PowerFrame")
	if not (meter and meter.Visible) then
		root.Visible = false -- FishingPower shows it with the meter
	end
	local button = root:WaitForChild("PurchaseButton") :: GuiButton
	local buttonLabel = button:WaitForChild("Label") :: TextLabel
	local claimed = root:WaitForChild("LuckClaimed") :: GuiObject
	local claimedLabel = claimed:WaitForChild("Label") :: TextLabel
	local price = root:WaitForChild("Price") :: GuiObject
	local details = root:FindFirstChild("DetailsButton") :: GuiObject?
	local robuxPrice = price:FindFirstChild("RobuxPrice") :: TextLabel?
	local usePrice = price:FindFirstChild("UsePrice") :: GuiObject?
	local useCount = usePrice and usePrice:FindFirstChild("Count") :: TextLabel?
	if useCount then
		useCount.Text = tostring(Config.UseCost)
	end
	Local.LoadPrice(robuxPrice)
	Local.AnimateRainbow(button)
	if details and details:IsA("GuiButton") then
		Local.BindDetails(mainGui, root, details)
	end

	local claimedScale = claimed:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	claimedScale.Parent = claimed
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("UseRainbowWorm") :: RemoteEvent

	local wasActive = Local.Active()
	local function paint()
		local active = Local.Active()
		local canUse = Local.Owned() >= Config.UseCost
		button.Visible = not active
		price.Visible = not active
		if details then
			details.Visible = not active
		end
		local globalLuck = GlobalEffects.GetMultiplier("Luck")
		local rodBonus = RodsConfig.ExtraLuckOf(Local.Read("equippedRod"))
		local wormLuckText = bonusLabel(Config.LuckWithBoost(globalLuck, rodBonus))
		buttonLabel.Text = wormLuckText
		claimedLabel.Text = wormLuckText
		claimed.Visible = active
		if usePrice then
			usePrice.Visible = canUse
		end
		if robuxPrice then
			robuxPrice.Visible = not canUse
		end
		if active and not wasActive then
			claimedScale.Scale = 0.6
			TweenService:Create(claimedScale, POP_IN, { Scale = 1 }):Play()
			UiSounds.Play("WormUse")
		end
		wasActive = active
	end
	paint()
	Data.client.rainbowWorms.Changed(paint)
	Data.client.equippedRod.Changed(paint)
	player:GetAttributeChangedSignal(Config.ReadyAttribute):Connect(paint)
	ReplicatedStorage:GetAttributeChangedSignal(GlobalEffects.Attribute("Luck")):Connect(paint)

	button.Activated:Connect(function()
		if Local.Active() or prompting then
			return
		end
		if not TutorialGate.Check("RainbowWorm") then
			return
		end
		if Local.Owned() >= Config.UseCost then
			remote:FireServer()
			return
		end
		if Config.ProductId == 0 then
			Notify.Notice("Rainbow Worms are coming soon!")
			return
		end
		prompting = true
		MarketplaceService:PromptProductPurchase(player, Config.ProductId)
	end)
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, productId: number)
		if userId == player.UserId and productId == Config.ProductId then
			prompting = false
		end
	end)
end

Shared.Local = Local

return Shared
