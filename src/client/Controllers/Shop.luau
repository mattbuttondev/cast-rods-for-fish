--[[
	Shop (client)
	The shop and support menus on MainGui.MainFrame (ShopFrame / SupportFrame).

		LeftFrame.ShopButton                 opens the shop
		ShopFrame header SupportButton       switches to the support menu
		SupportFrame header SupportButton    (labelled SHOP) switches back to the shop
		either header CloseButton            closes

	Only one of the two is open at a time. While open, the HUD is hidden like the other
	menus (Scripts/MainGuiLayout hold, other ScreenGuis off, backpack hidden); the player can
	still walk. Another menu opening (a booth walked into, settings) closes it.
	Cards use Scripts/CardConfirm (press the card, then again / or its buy button). Pack cards
	(Configs.ShopPacks) prompt their Developer Product; Services/Shop grants the receipt. Cash
	cards show the live amount (multiplier x plot $/s), power cards the power their training
	XP adds at the player's level. Gamepass cards (Configs.Gamepasses) prompt their pass and
	swap to OwnedButton once the server marks it owned (player attribute Owns<key>), which
	also shows that pass's HUD badge; a pass with PassId 0 says "coming soon". The free card
	shows the capybara
	and its catalog $/s. Claiming it (Remotes.ClaimFreeAnimal, once) grants that capybara,
	closes the shop, equips it, and swaps the card's ClaimButton for its ClaimedButton.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local BackpackGate = require(Scripts:WaitForChild("BackpackGate"))
local MenuMovement = require(Scripts:WaitForChild("MenuMovement"))
local MainGuiLayout = require(Scripts:WaitForChild("MainGuiLayout"))
local CardConfirm = require(Scripts:WaitForChild("CardConfirm"))
local FishingCreatures = require(Scripts:WaitForChild("FishingCreatures"))
local CreatureThumbnails = require(Scripts:WaitForChild("CreatureThumbnails"))
local Notify = require(Scripts:WaitForChild("Notify"))
local NumberFormat = require(Scripts:WaitForChild("NumberFormat"))
local PacksConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("ShopPacks"))
local Progression = require(Scripts:WaitForChild("Progression"))
local GamepassesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Gamepasses"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local GATE = "Shop"
-- The free shop animal. Income on the card is this creature's catalog $/s.
local FREE_CREATURE = "RiverCapybara"

local mainGui: ScreenGui
local shopFrame: GuiObject
local supportFrame: GuiObject
local current: GuiObject? = nil
local freeItemMounted = false
local hudHold = MainGuiLayout.NewHudHold()
-- ScreenGui -> whether it was enabled before the menu opened.
local heldGuis: { [ScreenGui]: boolean } = {}

function Local.HeaderButton(frame: GuiObject, name: string): GuiButton?
	local panel = frame:FindFirstChild("Frame")
	local header = panel and panel:FindFirstChild("Header")
	local button = header and header:FindFirstChild(name)
	return if button and button:IsA("GuiButton") then button else nil
end

function Local.SuppressOtherGuis()
	local playerGui = mainGui.Parent
	if not playerGui then
		return
	end
	for _, child in playerGui:GetChildren() do
		if
			child:IsA("ScreenGui")
			and child ~= mainGui
			and child.Name ~= "BackpackGui"
			and not MenuMovement.KeepScreenGui(child)
		then
			if heldGuis[child] == nil then
				heldGuis[child] = child.Enabled
			end
			if child.Enabled then
				child.Enabled = false
			end
		end
	end
end

function Local.RestoreOtherGuis()
	for gui, wasEnabled in heldGuis do
		if gui.Parent then
			gui.Enabled = wasEnabled
		end
	end
	table.clear(heldGuis)
end

-- Shows `frame` (ShopFrame or SupportFrame), or closes the menu when nil.
function Local.Show(frame: GuiObject?)
	if current == frame or (frame and (MainGuiLayout.IsTraining() or MainGuiLayout.IsBoothMenuOpen(mainGui))) then
		return
	end
	local wasOpen = current ~= nil
	if frame and not wasOpen then
		MainGuiLayout.CloseMenus()
	end
	if current then
		current.Visible = false
	end
	current = frame
	if frame then
		if wasOpen then
			-- Switching: let go of the old menu's hold so the HUD is held around the new one.
			hudHold:Restore()
		end
		hudHold:Hide(mainGui, frame)
		if not wasOpen then
			Local.SuppressOtherGuis()
			MenuMovement.Enable(mainGui)
			BackpackGate.Hide(GATE)
		end
		local panel = frame:FindFirstChild("Frame")
		local container = panel and panel:FindFirstChild("Container")
		local scrolling = container and container:FindFirstChild("ScrollingFrame")
		if scrolling and scrolling:IsA("ScrollingFrame") then
			scrolling.CanvasPosition = Vector2.zero
		end
		if frame == shopFrame then
			Local.MountFreeItem()
		end
		frame.Visible = true
	elseif wasOpen then
		hudHold:Restore()
		Local.RestoreOtherGuis()
		MenuMovement.Restore()
		BackpackGate.Show(GATE)
	end
end

-- Another menu opening takes over: the shop closes.
function Local.OtherMenuOpen(): boolean
	local holder = shopFrame.Parent
	if holder then
		for _, child in holder:GetChildren() do
			if
				child ~= shopFrame
				and child ~= supportFrame
				and child:IsA("GuiObject")
				and child.Visible
				and string.sub(child.Name, -5) == "Frame"
			then
				return true
			end
		end
	end
	local plotFrame = MainGuiLayout.Menu(mainGui, "PlotFrame")
	return plotFrame ~= nil and plotFrame.Visible
end

-- Shop cards (Packs / Gamepasses / FreeItem): any card button with its own UIStroke and a
-- PurchaseButton or ClaimButton. Pressing the card shows the ConfirmationButton first
-- (Scripts/CardConfirm): "CLICK AGAIN TO BUY!", or "CLICK AGAIN TO CLAIM!" for a card with a
-- ClaimButton.
-- Free card: the Capybara thumbnail and its catalog income.
function Local.MountFreeItem()
	if freeItemMounted then
		return
	end
	local card = shopFrame:FindFirstChild("FreeAnimal", true)
	if not (card and card:IsA("GuiObject")) then
		warn("[Shop] FreeAnimal card is missing")
		return
	end
	freeItemMounted = true
	local icon = card:FindFirstChild("IconFrame")
	local thumbnail = if icon and icon:IsA("GuiObject")
		then CreatureThumbnails.ReplaceViewport(icon, "ViewportFrame")
		else nil
	if thumbnail then
		thumbnail.Name = "CreatureThumbnail"
		CreatureThumbnails.Show(thumbnail, FREE_CREATURE)
	else
		warn("[Shop] FreeAnimal is missing its creature preview")
	end
	local income = card:FindFirstChild("Income")
	if income and income:IsA("TextLabel") then
		local rate = FishingCreatures.MoneyPerSecond(FREE_CREATURE)
		income.Text = `${NumberFormat.Abbreviate(rate)}/s`
	end
end

function Local.FreeCard(): GuiObject?
	local card = shopFrame:FindFirstChild("FreeAnimal", true)
	return if card and card:IsA("GuiObject") then card else nil
end

function Local.Claimed(): boolean
	return Data.client.freeAnimalClaimed() == true
end

-- Claimed: the CLAIMED button is shown and the card stops taking another claim.
function Local.PaintFreeItem()
	local card = Local.FreeCard()
	if not card then
		return
	end
	local claimed = Local.Claimed()
	local claim = card:FindFirstChild("ClaimButton")
	local done = card:FindFirstChild("ClaimedButton")
	if claim and claim:IsA("GuiObject") then
		claim.Visible = not claimed
	end
	if done and done:IsA("GuiObject") then
		done.Visible = claimed
	end
	if card:IsA("GuiButton") then
		card.Active = not claimed
	end
end

-- The capybara just granted (the fresh tool, or any copy if that tag is already gone).
function Local.FindFreeTool(): Tool?
	local player = Players.LocalPlayer
	local containers = { player.Character, player:FindFirstChildOfClass("Backpack") }
	local fallback: Tool? = nil
	for _, container in containers do
		if not container then
			continue
		end
		for _, child in container:GetChildren() do
			if child:IsA("Tool") and child:GetAttribute("CreatureId") == FREE_CREATURE then
				if child:GetAttribute("NewCatch") == true then
					return child
				end
				fallback = child
			end
		end
	end
	return fallback
end

-- After the grant lands: close the shop, then hold the capybara.
function Local.FinishClaim()
	if current then
		Local.Show(nil)
	end
	local player = Players.LocalPlayer
	task.spawn(function()
		local tool: Tool? = nil
		for _ = 1, 40 do
			tool = Local.FindFreeTool()
			if tool or not player.Parent then
				break
			end
			task.wait(0.05)
		end
		if not tool or not player.Parent then
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			return
		end
		local held = character:FindFirstChildOfClass("Tool")
		if held ~= tool then
			if held and not held:HasTag("CatchTool") then
				humanoid:UnequipTools()
			end
			local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetHeldCreature") :: RemoteEvent
			remote:FireServer(character, tool, true)
		end
	end)
end

-- Pack card -> its Configs.ShopPacks entry.
function Local.PackCards(): { [Instance]: any }
	local cards = {}
	local packs = shopFrame:FindFirstChild("PacksFrame", true)
	local root = packs and packs:FindFirstChild("Packs")
	if not root then
		warn("[Shop] ShopFrame is missing PacksFrame.Packs")
		return cards
	end
	for _, pack in PacksConfig.Packs do
		local group = root:FindFirstChild(pack.Group)
		local card = group and group:FindFirstChild(pack.Card)
		if card and card:IsA("GuiButton") then
			cards[card] = pack
		else
			warn(`[Shop] no {pack.Group}.{pack.Card} card`)
		end
	end
	return cards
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
		local id = typeof(entry) == "table"
			and typeof(entry.creatureId) == "string"
			and FishingCreatures.ResolveId(entry.creatureId)
		if id then
			rate += FishingCreatures.MoneyPerSecond(id)
		end
	end
	return rate
end

function Local.ReadNumber(key: string, default: number): number
	local ok, value = pcall(function()
		return (Data.client :: any)[key]()
	end)
	return if ok and typeof(value) == "number" and value == value then value else default
end

-- Power the pack's XP would add right now (levels it covers from the current level and XP).
function Local.PowerFor(pack): number
	local level = Local.ReadNumber("level", 1)
	local xp = Local.ReadNumber("xp", 0)
	local amount = PacksConfig.CappedXpFor(pack, Local.ReadNumber("zoneTier", 0), level, xp)
	local newLevel = Progression:ApplyXp(level, xp, amount)
	return Progression:GetPower(newLevel) - Progression:GetPower(level)
end

-- Cash / power cards' Amount label: what buying now would give.
function Local.PaintPackCards(packCards: { [Instance]: any })
	local rate = Local.IncomeRate()
	for card, pack in packCards do
		local value = card:FindFirstChild("ValueFrame")
		local inner = value and value:FindFirstChild("Value")
		local amount = inner and inner:FindFirstChild("Amount")
		if not (amount and amount:IsA("TextLabel")) then
			continue
		end
		if pack.Multiplier then
			amount.Text = `${NumberFormat.Abbreviate(PacksConfig.CashFor(pack, rate))}`
		elseif pack.TrainingMinutes then
			amount.Text = `+{NumberFormat.Commas(Local.PowerFor(pack))} Power`
		end
	end
end

-- Gamepass card -> its Configs.Gamepasses key.
function Local.PassCards(): { [Instance]: string }
	local cards = {}
	local frame = shopFrame:FindFirstChild("GamepassesFrame", true)
	for key, pass in GamepassesConfig.Passes do
		local card = frame and frame:FindFirstChild(pass.Card, true)
		if card and card:IsA("GuiButton") then
			cards[card] = key
		else
			warn(`[Shop] no gamepass card {pass.Card}`)
		end
	end
	return cards
end

function Local.OwnsPass(key: string): boolean
	return Players.LocalPlayer:GetAttribute(GamepassesConfig.Attribute(key)) == true
end

-- Owned: OWNED instead of the price.
function Local.PaintPass(card: Instance, key: string)
	local owns = Local.OwnsPass(key)
	local buy = card:FindFirstChild("PurchaseButton")
	local done = card:FindFirstChild("OwnedButton")
	if buy and buy:IsA("GuiObject") then
		buy.Visible = not owns
	end
	if done and done:IsA("GuiObject") then
		done.Visible = owns
	end
	if card:IsA("GuiButton") then
		card.Active = not owns -- like the claimed free card: no "click again" once owned
	end
end

-- Real price on the card, keeping whatever glyph the label was authored with.
function Local.LoadPassPrice(card: Instance, passId: number)
	local buy = card:FindFirstChild("PurchaseButton")
	local label = buy and buy:FindFirstChild("Price")
	if not (label and label:IsA("TextLabel")) or passId == 0 then
		return
	end
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(passId, Enum.InfoType.GamePass)
		end)
		if ok and info and typeof(info.PriceInRobux) == "number" then
			label.Text = (string.gsub(label.Text, "%d[%d,]*", tostring(info.PriceInRobux), 1))
		end
	end)
end

function Local.MountPasses(passCards: { [Instance]: string })
	local player = Players.LocalPlayer
	for card, key in passCards do
		Local.PaintPass(card, key)
		Local.LoadPassPrice(card, GamepassesConfig.Passes[key].PassId)
		player:GetAttributeChangedSignal(GamepassesConfig.Attribute(key)):Connect(function()
			Local.PaintPass(card, key)
		end)
	end
end

local prompting = false
function Local.Prompt(productId: number)
	if prompting then
		return
	end
	prompting = true
	MarketplaceService:PromptProductPurchase(Players.LocalPlayer, productId)
end

-- Pack cards prompt their product, gamepass cards say "coming soon", the free card claims once.
function Local.WireCards(claimRemote: RemoteEvent, packCards: { [Instance]: any }, passCards: { [Instance]: string })
	local confirm = CardConfirm.new(shopFrame)
	local freeCard = Local.FreeCard()
	for _, card in shopFrame:GetDescendants() do
		if not (card:IsA("GuiButton") and card:FindFirstChildOfClass("UIStroke")) then
			continue
		end
		local isClaim = card:FindFirstChild("ClaimButton") ~= nil
		if not (isClaim or card:FindFirstChild("PurchaseButton")) then
			continue
		end
		local isFree = card == freeCard
		confirm:Add(card, function()
			if isFree then
				if not Local.Claimed() then
					claimRemote:FireServer()
				end
				return
			end
			local pack = packCards[card]
			if pack and pack.ProductId ~= 0 then
				Local.Prompt(pack.ProductId)
				return
			end
			local passKey = passCards[card]
			if passKey then
				local passId = GamepassesConfig.Passes[passKey].PassId
				if Local.OwnsPass(passKey) then
					return
				end
				if passId ~= 0 then
					MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, passId)
					return
				end
			end
			Notify.Notice("Coming soon!")
		end, if isClaim then "CLICK AGAIN TO CLAIM!" else nil)
	end
end

-- A cast starting closes this menu (MainGuiLayout.CloseMenus).
MainGuiLayout.OnCloseMenus(function()
	Local.Show(nil)
end)

function Shared.OnStart()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = playerGui:WaitForChild("MainGui")
	if not gui:IsA("ScreenGui") then
		return
	end
	mainGui = gui

	local shop = MainGuiLayout.Menu(mainGui, "ShopFrame")
	local support = MainGuiLayout.Menu(mainGui, "SupportFrame")
	local shopButton = MainGuiLayout.Button(mainGui, "ShopButton")
	if not (shop and support and shopButton) then
		warn("[Shop] MainGui is missing ShopFrame / SupportFrame / ShopButton")
		return
	end
	shopFrame = shop
	supportFrame = support
	shopFrame.Visible = false
	supportFrame.Visible = false
	MenuMovement.Watch(shopFrame)
	MenuMovement.Watch(supportFrame)

	local shopClose = Local.HeaderButton(shopFrame, "CloseButton")
	local toSupport = Local.HeaderButton(shopFrame, "SupportButton")
	local supportClose = Local.HeaderButton(supportFrame, "CloseButton")
	-- Authored with the same name as the shop's, but labelled SHOP.
	local toShop = Local.HeaderButton(supportFrame, "SupportButton")
		or Local.HeaderButton(supportFrame, "ShopButton")
	if not (shopClose and toSupport and supportClose and toShop) then
		warn("[Shop] ShopFrame / SupportFrame headers are missing their buttons")
	end

	shopButton.Activated:Connect(function()
		if not TutorialGate.Check("Shop") then
			return
		end
		Local.Show(shopFrame)
	end)
	local function connect(button: GuiButton?, target: GuiObject?)
		if button then
			button.Activated:Connect(function()
				Local.Show(target)
			end)
		end
	end
	connect(shopClose, nil)
	connect(supportClose, nil)
	connect(toSupport, supportFrame)
	connect(toShop, shopFrame)

	local claimRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimFreeAnimal") :: RemoteEvent
	local packCards = Local.PackCards()
	local passCards = Local.PassCards()
	Local.WireCards(claimRemote, packCards, passCards)
	Local.MountPasses(passCards)
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number)
		if userId == Players.LocalPlayer.UserId then
			prompting = false
		end
	end)
	Local.PaintPackCards(packCards)
	local function repaintIfOpen()
		if shopFrame.Visible then
			Local.PaintPackCards(packCards)
		end
	end
	Data.client.plotPets.Changed(repaintIfOpen)
	Data.client.level.Changed(repaintIfOpen)
	Data.client.xp.Changed(repaintIfOpen)
	Data.client.zoneTier.Changed(repaintIfOpen)
	shopFrame:GetPropertyChangedSignal("Visible"):Connect(repaintIfOpen)
	Local.PaintFreeItem()
	Data.client.freeAnimalClaimed.Changed(function(claimed)
		Local.PaintFreeItem()
		if claimed == true then
			Local.FinishClaim()
		end
	end)

	-- Shops turn their own ScreenGui back on from Heartbeat; forcing it off here, before
	-- the frame is drawn, keeps them hidden without a flicker.
	RunService.RenderStepped:Connect(function()
		if not current then
			return
		end
		if Local.OtherMenuOpen() then
			Local.Show(nil)
			return
		end
		Local.SuppressOtherGuis()
		MenuMovement.Enable(mainGui)
	end)
end

return Shared
