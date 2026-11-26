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
	Cards use Scripts/CardConfirm (press the card, then again / or its buy button). Buying
	and the free item aren't in yet: they show a "coming soon" notice.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local BackpackGate = require(Scripts:WaitForChild("BackpackGate"))
local MenuMovement = require(Scripts:WaitForChild("MenuMovement"))
local MainGuiLayout = require(Scripts:WaitForChild("MainGuiLayout"))
local CardConfirm = require(Scripts:WaitForChild("CardConfirm"))
local Notify = require(Scripts:WaitForChild("Notify"))

local GATE = "Shop"

local mainGui: ScreenGui
local shopFrame: GuiObject
local supportFrame: GuiObject
local current: GuiObject? = nil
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
	if current == frame then
		return
	end
	local wasOpen = current ~= nil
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
-- Buying / claiming isn't in yet, so the action is a "coming soon" notice.
function Local.WireCards()
	local confirm = CardConfirm.new(shopFrame)
	for _, card in shopFrame:GetDescendants() do
		if not (card:IsA("GuiButton") and card:FindFirstChildOfClass("UIStroke")) then
			continue
		end
		local isClaim = card:FindFirstChild("ClaimButton") ~= nil
		if not (isClaim or card:FindFirstChild("PurchaseButton")) then
			continue
		end
		confirm:Add(card, function()
			Notify.Notice(if isClaim then "Free items are coming soon!" else "Coming soon!")
		end, if isClaim then "CLICK AGAIN TO CLAIM!" else nil)
	end
end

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

	Local.WireCards()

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
