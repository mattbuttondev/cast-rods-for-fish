--[[
	RainbowWorms (client)
	MainGui.TopRightFrame.RainbowWormPurchase (Configs.RainbowWorms, Services/RainbowWorms):

		PurchaseButton     owns enough worms -> Remotes.UseRainbowWorm (uses one)
		                   otherwise         -> prompts Config.ProductId (the receipt grants a worm
		                                        and uses it at once); "coming soon" until it's set
		Price.UsePrice     shown when they own enough: Count = Config.UseCost
		Price.RobuxPrice   shown otherwise: the product's Robux price
		LuckClaimed        replaces the button (and price) while a used worm waits for the next
		                   throw (Data.rainbowWormActive); pops in when it's claimed
		DetailsButton      opens MainGui.MainFrame.SuperLuckyCastDetailsFrame (closed by its header X or
	                   the footer ConfirmButton); hidden with the button while LuckClaimed shows

	The whole frame is shown only while the cast power meter is up (Scripts/FishingPower toggles
	it); it starts hidden.
]]

local Local = {}
local Shared = {}

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RainbowWorms"))
local Notify = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Notify"))
local MainGuiLayout = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MainGuiLayout"))
local MenuMovement = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MenuMovement"))

local POP_IN = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local ROBUX = utf8.char(0xE002) -- Roblox's Robux glyph, as authored in RobuxPrice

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
	return Local.Read("rainbowWormActive") == true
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
		frame.Visible = on
	end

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
	local claimed = root:WaitForChild("LuckClaimed") :: GuiObject
	local price = root:WaitForChild("Price") :: GuiObject
	local details = root:FindFirstChild("DetailsButton") :: GuiObject?
	local robuxPrice = price:FindFirstChild("RobuxPrice") :: TextLabel?
	local usePrice = price:FindFirstChild("UsePrice") :: GuiObject?
	local useCount = usePrice and usePrice:FindFirstChild("Count") :: TextLabel?
	if useCount then
		useCount.Text = tostring(Config.UseCost)
	end
	Local.LoadPrice(robuxPrice)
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
		end
		wasActive = active
	end
	paint()
	Data.client.rainbowWorms.Changed(paint)
	Data.client.rainbowWormActive.Changed(paint)

	button.Activated:Connect(function()
		if Local.Active() or prompting then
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
