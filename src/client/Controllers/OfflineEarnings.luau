--[[
	OfflineEarnings (client)
	The Welcome Back popup (MainGui.MainFrame.OfflineEarningsFrame). It is shown while the
	player has unclaimed offline earnings (data.offlineEarnings, banked on join by
	Services/OfflineEarnings) and hidden once they're claimed.

		Container.Earnings...Cash      the amount ("$1.8T")
		Container.AwayFor              "Away for 2h 5m"
		Container.ClaimButton          Remotes.ClaimOfflineEarnings
		Container.DoubleClaimButton    prompts Configs.OfflineEarnings.DoubleProductId (price from
		                               the product, in .Frame.Price); "coming soon" until it's set

	Not shown during the tutorial (Scripts/TutorialGate): the earnings stay banked and the popup
	opens once the tutorial is complete.

	Every Config.ReminderInterval seconds (first after ReminderFirstDelay) the
	MessageFrame.OfflineEarningsReminder banner says how much the plot would earn over a full
	MaxSeconds away: income x MaxSeconds x RateMultiplier. Skipped while the plot earns nothing
	or the Welcome Back popup is open.
]]

local Local = {}
local Shared = {}

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local FishingCreatures = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("FishingCreatures"))
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("OfflineEarnings"))
local MainGuiLayout = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MainGuiLayout"))
local MenuMovement = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MenuMovement"))
local Notify = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Notify"))
local UiSounds = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("UiSounds"))
local MoneyFly = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MoneyFly"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local POP_IN = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
-- The earnings count up from $0 when the popup opens, ticking (Scripts/UiSounds "Tick") each
-- time the shown number changes, rising in pitch from TICK_PITCH_FROM to TICK_PITCH_TO.
local COUNT_DELAY = 0.25 -- s after the popup starts popping in
local COUNT_TIME = 1.4 -- s to reach the full amount (eases out: fast, then slowing)
local TICK_EVERY = 0.085 -- s between ticks at most (the tick is 0.08s: each one plays out)
local TICK_PITCH_FROM, TICK_PITCH_TO = 0.9, 1.35

local player = Players.LocalPlayer
local mainGui: ScreenGui
local frame: GuiObject
local scale: UIScale
local cashLabel: TextLabel?
local earningsIcon: GuiObject? -- the popup's money icon: claimed cash flies out of it
local awayLabel: TextLabel?
local hudHold = MainGuiLayout.NewHudHold()
local blockingMenus: { GuiObject } = {}
local isOpen = false
local prompting = false
local counting = 0 -- token of the running count-up (0 = none)

function Local.Read(key: string): number
	local reader = (Data.client :: any)[key]
	if not reader then
		return 0
	end
	local ok, value = pcall(function()
		return reader()
	end)
	return if ok and typeof(value) == "number" and value == value then math.max(0, value) else 0
end

function Local.Find(root: Instance?, path: { string }): Instance?
	local node = root
	for _, name in path do
		node = node and node:FindFirstChild(name)
	end
	return node
end

-- "45s", "17m", "2h 5m", "1d 3h"
function Local.FormatDuration(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local days = seconds // 86400
	local hours = (seconds % 86400) // 3600
	local minutes = (seconds % 3600) // 60
	if days > 0 then
		return if hours > 0 then `{days}d {hours}h` else `{days}d`
	elseif hours > 0 then
		return if minutes > 0 then `{hours}h {minutes}m` else `{hours}h`
	elseif minutes > 0 then
		return `{minutes}m`
	end
	return `{seconds}s`
end

function Local.FormatCash(amount: number): string
	return `${NumberFormat.Abbreviate(amount)}`
end

function Local.Paint()
	-- While counting up, the count reads the current amount itself each frame.
	if cashLabel and counting == 0 then
		cashLabel.Text = Local.FormatCash(Local.Read("offlineEarnings"))
	end
	if awayLabel then
		awayLabel.Text = `Away for {Local.FormatDuration(Local.Read("offlineSeconds"))}`
	end
end

-- Counts the earnings label up from $0 to the amount owed, ticking as the number changes.
function Local.CountUp()
	local label = cashLabel
	if not label then
		return
	end
	counting += 1
	local token = counting
	label.Text = Local.FormatCash(0)
	task.spawn(function()
		task.wait(COUNT_DELAY)
		local start = os.clock()
		local shown = label.Text
		local lastTick = -math.huge
		while counting == token and isOpen do
			local t = math.clamp((os.clock() - start) / COUNT_TIME, 0, 1)
			local eased = 1 - (1 - t) ^ 3
			local target = Local.Read("offlineEarnings")
			local text = Local.FormatCash(if t >= 1 then target else math.floor(target * eased))
			if text ~= shown then
				shown = text
				label.Text = text
				local now = os.clock()
				if now - lastTick >= TICK_EVERY or t >= 1 then
					lastTick = now
					UiSounds.Play("Tick", TICK_PITCH_FROM + (TICK_PITCH_TO - TICK_PITCH_FROM) * eased)
				end
			end
			if t >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		if counting == token then
			counting = 0
			Local.Paint()
		end
	end)
end

function Local.FlyMoney()
	local from = earningsIcon
	local stats = MainGuiLayout.Stats(mainGui)
	local cashRow = stats and stats:FindFirstChild("Cash")
	local target = cashRow and cashRow:FindFirstChild("Icon")
	if not (from and from:IsA("ImageLabel") and target and target:IsA("GuiObject")) then
		return
	end
	MoneyFly.Burst(from.AbsolutePosition + from.AbsoluteSize / 2, target, from.Image)
end

function Local.SetOpen(open: boolean)
	if open == isOpen then
		if open then
			Local.Paint()
		end
		return
	end
	isOpen = open
	if open then
		Local.Paint()
		hudHold:Hide(mainGui, frame)
		frame.Visible = true
		scale.Scale = 0.6
		TweenService:Create(scale, POP_IN, { Scale = 1 }):Play()
		Local.CountUp()
	else
		-- Only animate a payout when the earnings were claimed.
		if Local.Read("offlineEarnings") <= 0 then
			Local.FlyMoney()
		end
		counting = 0
		frame.Visible = false
		hudHold:Restore()
	end
end

function Local.Sync()
	local earned = Local.Read("offlineEarnings") > 0
	if not earned or MainGuiLayout.IsTraining() or player:GetAttribute("CastingHere") then
		Local.SetOpen(false)
		return
	end
	if not isOpen then
		if TutorialGate.InTutorial() then
			return
		end
		for _, menu in blockingMenus do
			if menu.Visible then
				return
			end
		end
	end
	Local.SetOpen(true)
end

function Local.WatchMenus()
	local function watch(menu: GuiObject?)
		if menu then
			table.insert(blockingMenus, menu)
			menu:GetPropertyChangedSignal("Visible"):Connect(function()
				-- Check after the opening menu has finished taking over from the previous one.
				task.defer(Local.Sync)
			end)
		end
	end
	for _, name in {
		"IndexFrame", "PlotFrame", "SellFrame", "FishingShopFrame", "SettingsFrame", "ShopFrame",
		"SupportFrame", "PowerFrame", "LevellingFrame", "SuperLuckyCastDetailsFrame",
	} do
		watch(MainGuiLayout.Menu(mainGui, name))
	end
	watch(MainGuiLayout.PowerSlider(mainGui))
end

-- $/s of the pets on the plot (same sum as the server's Plots.IncomeRate).
function Local.IncomeRate(): number
	local ok, pets = pcall(function()
		return Data.client.plotPets()
	end)
	if not ok or typeof(pets) ~= "table" then
		return 0
	end
	local rate = 0
	for _, entry in pets do
		local id = typeof(entry) == "table" and typeof(entry.creatureId) == "string" and FishingCreatures.ResolveId(entry.creatureId)
		if id then
			rate += FishingCreatures.MoneyPerSecond(id)
		end
	end
	return rate
end

-- What a full MaxSeconds away would pay on a normal CLAIM.
function Local.ReminderAmount(): number
	return Local.IncomeRate() * Config.MaxSeconds * Config.RateMultiplier
end

function Local.ShowReminder(): boolean
	if isOpen then
		return false
	end
	local amount = Local.ReminderAmount()
	if not (amount > 0 and amount == amount and amount ~= math.huge) then
		return false
	end
	local text = `${NumberFormat.Abbreviate(amount)}`
	Notify.Announce("OfflineEarningsReminder", Config.ReminderDuration, function(banner: GuiObject)
		local earnings = banner:FindFirstChild("Earnings", true)
		if earnings and earnings:IsA("TextLabel") then
			earnings.Text = text
		end
	end)
	return true
end

function Local.RunReminders()
	task.wait(Config.ReminderFirstDelay)
	while true do
		Local.ShowReminder()
		task.wait(Config.ReminderInterval)
	end
end

function Local.LoadPrice(priceLabel: TextLabel?)
	if not priceLabel or Config.DoubleProductId == 0 then
		return
	end
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(Config.DoubleProductId, Enum.InfoType.Product)
		end)
		if ok and info and typeof(info.PriceInRobux) == "number" then
			-- Keep the Robux glyph the label was authored with (U+E002, no space).
			priceLabel.Text = utf8.char(0xE002) .. tostring(info.PriceInRobux)
		end
	end)
end

function Shared.OnStart()
	mainGui = player:WaitForChild("PlayerGui"):WaitForChild("MainGui") :: ScreenGui
	local found = MainGuiLayout.Menu(mainGui, "OfflineEarningsFrame")
	if not found then
		warn("[OfflineEarnings] MainGui is missing OfflineEarningsFrame")
		return
	end
	frame = found
	frame.Visible = false
	MenuMovement.Watch(frame)

	scale = frame:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = frame

	local panel = frame:FindFirstChild("Frame")
	local container = panel and panel:FindFirstChild("Container")
	cashLabel = Local.Find(container, { "Earnings", "Frame", "Cash" }) :: TextLabel?
	earningsIcon = Local.Find(container, { "Earnings", "Frame", "Icon" }) :: GuiObject?
	awayLabel = Local.Find(container, { "AwayFor" }) :: TextLabel?
	local claimButton = Local.Find(container, { "ClaimButton" }) :: GuiButton?
	local doubleButton = Local.Find(container, { "DoubleClaimButton" }) :: GuiButton?
	Local.LoadPrice(Local.Find(doubleButton, { "Frame", "Price" }) :: TextLabel?)

	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimOfflineEarnings") :: RemoteEvent
	-- os.clock() of your CLAIM press; the Purchase sound plays when the earnings are paid out.
	-- (The 2x claim is a Robux purchase: Controllers/PurchaseSounds plays it.)
	local claimedAt = -math.huge
	Data.client.offlineEarnings.Changed(function()
		if os.clock() - claimedAt <= 5 and Local.Read("offlineEarnings") <= 0 then
			claimedAt = -math.huge
			UiSounds.Play("Purchase")
		end
	end)

	if claimButton then
		claimButton.Activated:Connect(function()
			if isOpen and not prompting then
				claimedAt = os.clock()
				remote:FireServer()
			end
		end)
	end
	if doubleButton then
		doubleButton.Activated:Connect(function()
			if not isOpen or prompting then
				return
			end
			if Config.DoubleProductId == 0 then
				Notify.Notice("2x Claim is coming soon!")
				return
			end
			prompting = true
			MarketplaceService:PromptProductPurchase(player, Config.DoubleProductId)
		end)
	end
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, productId: number)
		if userId == player.UserId and productId == Config.DoubleProductId then
			prompting = false
		end
	end)

	Local.WatchMenus()
	MainGuiLayout.OnCloseMenus(function()
		if isOpen then
			Local.SetOpen(false)
			task.defer(Local.Sync)
		end
	end)
	player:GetAttributeChangedSignal("CastingHere"):Connect(Local.Sync)
	Local.Sync()
	Data.client.offlineEarnings.Changed(Local.Sync)
	Data.client.offlineSeconds.Changed(Local.Paint)
	Data.client.tutorialStep.Changed(Local.Sync) -- opens once the tutorial is complete
	MainGuiLayout.TrainingChanged:Connect(Local.Sync)

	task.spawn(Local.RunReminders)
end

-- For testing from a temporary LocalScript.
Shared.ShowReminder = Local.ShowReminder
Shared.Local = Local

return Shared
