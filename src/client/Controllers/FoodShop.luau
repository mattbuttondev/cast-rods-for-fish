--[[
	FoodShop (client)
	The plot booth shop. Stand in the half circle in front of your booth and FoodShopFrame
	opens; walk out of that circle, or press the X, to close it (opening scrolls the row to the equipped food). Closing with X stays
	closed until you step out and back in. Walking stays on while it is open. Every other
	interface is hidden and the stats bar stays up, the same way the index does. The admin
	control stays in the top bar.

	The row is one card per bait (Configs.Baits), rarest last. Each card shows a spinning
	preview, the name, the rarity, its tier and Equip / Equipped / Buy. Buying and equipping
	go through Remotes.BaitShop; owned, equipped and money come from Data.

	FoodItems is a horizontal row of scale-sized cards, each locked to an aspect ratio.
	UIListLayout padding is authored as 16px of this row at 1920×1080 (the row is 1304px
	there). That same fraction of the live row is used on every device. The layout would
	apply a scale to the canvas and grow the gaps with the scroll length, so the gap is
	stored as an offset of that scaled 16px and the canvas width is the cards plus those gaps.
]]

local Local = {}
local Shared = {}

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Rarities = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Rarities"))
local BaitsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Baits"))
local BaitModels = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("BaitModels"))
local BackpackGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("BackpackGate"))
local MenuMovement = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MenuMovement"))
local MainGuiLayout = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MainGuiLayout"))
local Notify = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Notify"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))

-- 16px when this row is its 1920×1080 width. The fraction follows the row on every device.
local PADDING_PX = 16
local DESIGN_ROW_WIDTH = 1304

type Bait = {
	Id: string,
	Name: string,
	Rarity: string,
	ShopTier: number,
	Price: number,
	Level: number,
	Order: number,
}

type Spin = {
	model: Model,
	centre: Vector3,
}

type Card = {
	bait: Bait,
	view: ViewportFrame?,
	spin: Spin?,
	nameLabel: TextLabel?,
	rarityLabel: TextLabel?,
	equip: GuiObject?,
	equipped: GuiObject?,
	purchase: GuiObject?,
	poor: GuiObject?,
	priceLabels: { TextLabel },
}

local scrolling: ScrollingFrame
local list: UIListLayout
local shop: Frame
local mainGui: ScreenGui
local hudHold = MainGuiLayout.NewHudHold() -- the HUD hidden while the menu is open
local cards: { Card } = {}
local dismissed = false
-- ScreenGui -> whether it was enabled before the shop opened. BackpackGui is left to BackpackGate.
local heldGuis: { [ScreenGui]: boolean } = {}
-- FishingGui children hidden while the shop is open. Admin lives in the top bar.
local heldFishing: { [GuiObject]: boolean } = {}

local KEEP_FISHING = {
	AdminPanel = true,
	Picker = true,
}

function Local.Find(parent: Instance?, name: string): Instance?
	if not parent then
		return nil
	end
	return parent:FindFirstChild(name)
end

function Local.FormatCash(amount: number): string
	return `${NumberFormat.Abbreviate(math.max(0, amount))}`
end

function Local.Owned(): { [string]: boolean }
	local raw = Data.client.ownedBaits()
	local owned = { [BaitsConfig.Default] = true }
	if typeof(raw) == "table" then
		for id, value in raw do
			if value == true then
				owned[id] = true
			end
		end
	end
	return owned
end

function Local.Equipped(): string
	local id = Data.client.equippedBait()
	return if typeof(id) == "string" and BaitsConfig.Get(id) then id else BaitsConfig.Default
end

function Local.Money(): number
	local money = Data.client.money()
	return if typeof(money) == "number" then money else 0
end

-- Inside the half circle in front of this player's (local-only) booth.
function Local.AtBooth(root: BasePart): boolean
	local booth = Workspace:FindFirstChild("PlotBooth")
	local marking = booth and booth:FindFirstChild("FloorMarking")
	local fill = marking and marking:FindFirstChild("Fill")
	local floor = booth and booth:FindFirstChild("FloorFrame", true)
	if not (fill and fill:IsA("BasePart") and floor and floor:IsA("BasePart")) then
		return false
	end
	local radius = math.max(fill.Size.Y, fill.Size.Z) / 2
	local centre = fill.Position
	local offset = Vector3.new(root.Position.X - centre.X, 0, root.Position.Z - centre.Z)
	-- "in front": the side of the circle away from the booth
	local front = Vector3.new(centre.X - floor.Position.X, 0, centre.Z - floor.Position.Z)
	local height = root.Position.Y - centre.Y
	return offset.Magnitude <= radius
		and (front.Magnitude < 1e-3 or offset:Dot(front.Unit) >= -0.3)
		and height > -1
		and height < 9
end

function Local.Gap(): number
	local window = scrolling.AbsoluteWindowSize.X
	if window <= 0 then
		return 0
	end
	-- Offset is whole pixels, so the scaled 16px is rounded to the nearest pixel.
	return math.round(PADDING_PX * window / DESIGN_ROW_WIDTH)
end

function Local.ScrollLength(): number
	local gap = Local.Gap()
	if list.Padding.Scale ~= 0 or math.abs(list.Padding.Offset - gap) > 0.01 then
		list.Padding = UDim.new(0, gap)
	end
	local sum = 0
	local count = 0
	for _, child in scrolling:GetChildren() do
		if child:IsA("GuiObject") then
			sum += child.AbsoluteSize.X
			count += 1
		end
	end
	local gaps = math.max(0, count - 1)
	return math.ceil(sum + gaps * gap)
end

function Local.FitCanvas()
	local width = Local.ScrollLength()
	if width <= 0 then
		return
	end
	-- Offset height matches the window. A Y scale of 1 follows the parent and
	-- stretches every card through its aspect ratio.
	local nextSize = UDim2.fromOffset(width, math.ceil(scrolling.AbsoluteWindowSize.Y))
	if scrolling.CanvasSize ~= nextSize then
		scrolling.CanvasSize = nextSize
	end
end

function Local.ScrollBy(delta: number)
	local limit = math.max(0, scrolling.AbsoluteCanvasSize.X - scrolling.AbsoluteWindowSize.X)
	local nextX = math.clamp(scrolling.CanvasPosition.X + delta, 0, limit)
	scrolling.CanvasPosition = Vector2.new(nextX, 0)
end

-- Centres the equipped bait's card in the row (clamped to the ends). Cards are named by bait id.
-- Its offset is summed from the cards laid out before it (widths + gaps, as in ScrollLength):
-- right after opening, the cards' AbsolutePositions haven't caught up with the layout yet.
-- Returns false if the row hasn't been sized yet.
function Local.ScrollToEquipped(): boolean
	local card = scrolling:FindFirstChild(Local.Equipped())
	local window = scrolling.AbsoluteWindowSize.X
	if not (card and card:IsA("GuiObject")) or card.AbsoluteSize.X <= 0 or window <= 0 then
		return false
	end
	local gap = Local.Gap()
	local cardX = 0
	for _, child in scrolling:GetChildren() do
		if child ~= card and child:IsA("GuiObject") and child.Visible and child.LayoutOrder < card.LayoutOrder then
			cardX += child.AbsoluteSize.X + gap
		end
	end
	local limit = math.max(0, Local.ScrollLength() - window)
	local target = math.clamp(cardX + card.AbsoluteSize.X / 2 - window / 2, 0, limit)
	scrolling.CanvasPosition = Vector2.new(target, 0)
	return true
end

function Local.PointerOverRow(): boolean
	if not shop.Visible then
		return false
	end
	local ancestor: Instance? = scrolling
	while ancestor do
		if ancestor:IsA("GuiObject") and not ancestor.Visible then
			return false
		end
		if ancestor:IsA("ScreenGui") and not ancestor.Enabled then
			return false
		end
		ancestor = ancestor.Parent
	end
	local inset = GuiService:GetGuiInset()
	local pointer = UserInputService:GetMouseLocation() - inset
	local position = scrolling.AbsolutePosition
	local size = scrolling.AbsoluteWindowSize
	return pointer.X >= position.X
		and pointer.Y >= position.Y
		and pointer.X <= position.X + size.X
		and pointer.Y <= position.Y + size.Y
end

function Local.TextIn(parent: Instance, name: string): TextLabel?
	local inst = parent:FindFirstChild(name)
	if inst and inst:IsA("TextLabel") then
		return inst
	end
	local nested = inst and inst:FindFirstChild("Label")
	if nested and nested:IsA("TextLabel") then
		return nested
	end
	return nil
end

function Local.Button(parent: Instance, name: string): GuiObject?
	local inst = parent:FindFirstChild(name)
	if inst and inst:IsA("GuiObject") then
		return inst
	end
	return nil
end

function Local.MountPreview(view: ViewportFrame, id: string): Spin?
	for _, child in view:GetChildren() do
		if child:IsA("Model") or child:IsA("Camera") or child:IsA("BasePart") then
			child:Destroy()
		end
	end
	local model = BaitModels.Build(id)
	if not model then
		return nil
	end
	model.Parent = view
	local cf, size = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local distance = math.max(size.X, size.Y, size.Z) * 2.6 + 0.4
	camera.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, 0.08, distance), cf.Position)
	camera.Parent = view
	view.CurrentCamera = camera
	return { model = model, centre = cf.Position }
end

-- Authored card for this rarity (templates are keyed by the shown rarity name, e.g.
-- "Mythical"). A rarity with no authored card but a FoodCard in Configs.Rarities (Secret)
-- gets a copy of the top card wearing that image; one with a Tint instead (Eternal and up)
-- gets the Common card tinted its colour.
function Local.FrameFor(templates: { [string]: GuiObject }, rarity: string): GuiObject?
	local info = Rarities.Get(rarity)
	local template = templates[info.Name]
	if not template and info.FoodCard then
		local base = templates.Celestial or templates.Divine
		if base then
			template = base:Clone()
			if template:IsA("ImageLabel") or template:IsA("ImageButton") then
				template.Image = info.FoodCard
			end
			local label = template:FindFirstChild("Rarity")
			if label and label:IsA("TextLabel") then
				label.Text = info.Name
			end
			templates[info.Name] = template
		end
	elseif not template and info.Tint and templates.Common then
		template = templates.Common:Clone()
		if template:IsA("ImageLabel") or template:IsA("ImageButton") then
			template.ImageColor3 = info.Tint
		end
		local label = template:FindFirstChild("Rarity")
		if label and label:IsA("TextLabel") then
			label.Text = info.Name
		end
		templates[info.Name] = template
	end
	return template or templates.Common
end

function Local.BuildCards(templates: { [string]: GuiObject })
	for _, entry in BaitsConfig.List do
		local bait: Bait = entry
		local template = Local.FrameFor(templates, bait.Rarity)
		if not template then
			continue
		end
		local card = template:Clone()
		card.Name = bait.Id
		card.LayoutOrder = bait.Order
		local tierLabel = Local.TextIn(card, "TierContainer")
		if tierLabel then
			tierLabel.Text = `Tier {bait.ShopTier}`
		end
		card.Visible = true
		card.Parent = scrolling

		local view = card:FindFirstChild("FoodModel")
		local viewport = if view and view:IsA("ViewportFrame") then view else nil
		local priceLabels = {}
		for _, buttonName in { "PurchaseButton", "InsufficientFundsButton" } do
			local label = Local.TextIn(card, buttonName)
			if label then
				table.insert(priceLabels, label)
			end
		end
		table.insert(cards, {
			bait = bait,
			view = viewport,
			spin = if viewport then Local.MountPreview(viewport, bait.Id) else nil,
			nameLabel = Local.TextIn(card, "Name"),
			rarityLabel = Local.TextIn(card, "Rarity"),
			equip = Local.Button(card, "EquipButton"),
			equipped = Local.Button(card, "EquippedButton"),
			purchase = Local.Button(card, "PurchaseButton"),
			poor = Local.Button(card, "InsufficientFundsButton"),
			priceLabels = priceLabels,
		})
	end
end

function Local.Paint()
	local owned = Local.Owned()
	local equipped = Local.Equipped()
	local money = Local.Money()
	for _, card in cards do
		local bait = card.bait
		if card.nameLabel then
			card.nameLabel.Text = bait.Name
		end
		local price = Local.FormatCash(bait.Price)
		for _, label in card.priceLabels do
			label.Text = price
		end
		local isEquipped = bait.Id == equipped
		local isOwned = owned[bait.Id] == true
		if card.equipped then
			card.equipped.Visible = isEquipped
		end
		if card.equip then
			card.equip.Visible = isOwned and not isEquipped
		end
		if card.purchase then
			card.purchase.Visible = not isOwned and money >= bait.Price
		end
		if card.poor then
			card.poor.Visible = not isOwned and money < bait.Price
		end
	end
end

function Local.PreviewVisible(view: GuiObject): boolean
	local left = scrolling.AbsolutePosition.X
	local right = left + scrolling.AbsoluteWindowSize.X
	local x0 = view.AbsolutePosition.X
	return x0 + view.AbsoluteSize.X >= left and x0 <= right
end

-- Hides the HUD around the open menu (Scripts/MainGuiLayout); the stats stay up.
function Local.HideChrome()
	hudHold:Hide(mainGui, shop)
end

function Local.RestoreChrome()
	hudHold:Restore()
end

function Local.KeptFishing(name: string): boolean
	return KEEP_FISHING[name] == true
end

-- Keep the fishing screen for the top bar and hide its other panels.
function Local.HideFishingChrome()
	local playerGui = mainGui.Parent
	local fishing = playerGui and playerGui:FindFirstChild("FishingGui")
	if not (fishing and fishing:IsA("ScreenGui")) then
		return
	end
	fishing.Enabled = true
	for _, child in fishing:GetChildren() do
		if child:IsA("GuiObject") and not Local.KeptFishing(child.Name) then
			if heldFishing[child] == nil then
				heldFishing[child] = child.Visible
			end
			child.Visible = false
		end
	end
end

function Local.RestoreFishingChrome()
	for object, visible in heldFishing do
		if object.Parent then
			object.Visible = visible
		end
	end
	table.clear(heldFishing)
end

function Local.SuppressOtherGuis()
	local playerGui = mainGui.Parent
	if not playerGui then
		return
	end
	for _, child in playerGui:GetChildren() do
		if child.Name == "BaitShop" then
			child:Destroy()
			continue
		end
		local keep = child == mainGui
			or child.Name == "BackpackGui"
			or child.Name == "FishingGui"
			or child.Name == "AdminGui"
			or string.sub(child.Name, 1, 6) == "Topbar"
			or MenuMovement.KeepScreenGui(child)
		if child:IsA("ScreenGui") and not keep then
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

function Local.Open()
	if shop.Visible then
		return
	end
	-- Release the previous menu's HUD and GUI state before taking our own hold.
	MainGuiLayout.CloseMenus("Booth")
	Local.HideChrome()
	Local.SuppressOtherGuis()
	Local.HideFishingChrome()
	MenuMovement.Enable(mainGui)
	BackpackGate.Hide("FoodShop")
	Local.Paint()
	scrolling.CanvasPosition = Vector2.zero
	shop.Visible = true
	-- Size the canvas, then bring the equipped food into view (the row may need a frame to lay out).
	task.defer(function()
		Local.FitCanvas()
		if not Local.ScrollToEquipped() then
			RunService.Heartbeat:Wait()
			Local.FitCanvas()
			Local.ScrollToEquipped()
		end
	end)
end

function Local.Close()
	if not shop.Visible then
		return
	end
	shop.Visible = false
	Local.RestoreChrome()
	Local.RestoreFishingChrome()
	Local.RestoreOtherGuis()
	MenuMovement.Restore()
	BackpackGate.Show("FoodShop")
end

-- A cast starting closes this menu (MainGuiLayout.CloseMenus).
MainGuiLayout.OnCloseMenus(function()
	if shop then
		Local.Close()
	end
end)

function Shared.OnStart()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = playerGui:WaitForChild("MainGui")
	if not gui:IsA("ScreenGui") then
		return
	end

	local frame = MainGuiLayout.Menu(gui, "FoodShopFrame")
	local panel = Local.Find(frame, "Frame")
	local header = Local.Find(panel, "Header")
	local container = Local.Find(panel, "Container")
	local scroll = Local.Find(container, "FoodItems")
	local closeButton = Local.Find(header, "CloseButton")
	local template = scroll and scroll:FindFirstChild("FoodItem")
	if not (
		frame and frame:IsA("Frame")
		and scroll and scroll:IsA("ScrollingFrame")
		and template and template:IsA("GuiObject")
		and closeButton and closeButton:IsA("GuiButton")
	) then
		warn("[FoodShop] MainGui is missing the food shop layout")
		return
	end

	local layout = scroll:FindFirstChildOfClass("UIListLayout")
	if not layout then
		warn("[FoodShop] FoodItems is missing a UIListLayout")
		return
	end

	mainGui = gui
	shop = frame
	scrolling = scroll
	list = layout
	shop.Visible = false
	MenuMovement.Watch(shop)
	scrolling.AutomaticCanvasSize = Enum.AutomaticSize.None
	scrolling.ScrollingEnabled = true

	local templates: { [string]: GuiObject } = {}
	for _, child in scroll:GetChildren() do
		if child.Name == "FoodItem" and child:IsA("GuiObject") then
			local rarity = child:FindFirstChild("Rarity")
			local name = if rarity and rarity:IsA("TextLabel") then rarity.Text else "Common"
			if not templates[name] then
				templates[name] = child:Clone()
			end
		end
	end
	for _, child in scroll:GetChildren() do
		if child.Name == "FoodItem" then
			child:Destroy()
		end
	end
	Local.BuildCards(templates)
	for _, source in templates do
		source:Destroy()
	end

	list:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(Local.FitCanvas)
	scrolling:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		task.defer(Local.FitCanvas)
	end)
	task.defer(Local.FitCanvas)

	-- The bar is hidden and the row only scrolls on X, so the wheel would otherwise do nothing.
	-- Buttons on the cards sink MouseWheel events, so this listens for the pointer over the row.
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.MouseWheel or not Local.PointerOverRow() then
			return
		end
		local step = math.max(48, scrolling.AbsoluteWindowSize.X * 0.18)
		Local.ScrollBy(-input.Position.Z * step)
	end)

	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BaitShop")
	-- The bait you just asked to buy; once the server says you own it, a "Bought X!" success
	-- message shows with the normal success sound (not the cash one: no money is gained).
	local buying: { id: string, name: string, at: number }? = nil
	Data.client.ownedBaits.Changed(function()
		local pending = buying
		if pending and os.clock() - pending.at <= 5 and Local.Owned()[pending.id] then
			buying = nil
			Notify.Success(`Bought {pending.name}!`)
		end
	end)
	local function onAction(bait: Bait)
		local owned = Local.Owned()
		if bait.Id == Local.Equipped() then
			return
		end
		if owned[bait.Id] then
			remote:FireServer("Equip", bait.Id)
		elseif Local.Money() >= bait.Price then
			buying = { id = bait.Id, name = bait.Name, at = os.clock() }
			remote:FireServer("Buy", bait.Id)
		else
			Notify.Error("Not enough money!")
		end
	end
	for _, card in cards do
		local bait = card.bait
		for _, button in { card.equip, card.purchase, card.poor, card.equipped } do
			if button and button:IsA("GuiButton") then
				button.Activated:Connect(function()
					onAction(bait)
				end)
			end
		end
	end

	closeButton.Activated:Connect(function()
		dismissed = true
		Local.Close()
	end)

	local function paintIfOpen()
		if shop.Visible then
			Local.Paint()
		end
	end
	Data.client.money.Changed(paintIfOpen)
	Data.client.ownedBaits.Changed(paintIfOpen)
	Data.client.equippedBait.Changed(paintIfOpen)

	local lastPaint = 0
	-- Shops turn their own ScreenGui back on from Heartbeat. Forcing it off after that,
	-- before the frame is drawn, keeps them hidden without a flicker.
	RunService.RenderStepped:Connect(function()
		if shop.Visible then
			Local.SuppressOtherGuis()
			Local.HideFishingChrome()
			MenuMovement.Enable(mainGui)
		end
	end)
	RunService.Heartbeat:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local inside = root ~= nil and root:IsA("BasePart") and Local.AtBooth(root)
		if not inside then
			dismissed = false
			if shop.Visible then
				Local.Close()
			end
		elseif not dismissed and not MainGuiLayout.IsTraining() and not player:GetAttribute("CastingHere") then
			-- Blocked during the tutorial until its bait step: one error per visit.
			if TutorialGate.Check("BaitShop") then
				Local.Open()
			else
				dismissed = true
			end
		end

		if not shop.Visible then
			return
		end
		local angle = os.clock() * 1.2
		for _, card in cards do
			local spin = card.spin
			local view = card.view
			if spin and view and Local.PreviewVisible(view) then
				spin.model:PivotTo(CFrame.new(spin.centre) * CFrame.Angles(0, angle, 0) * CFrame.new(-spin.centre))
			end
		end
		if os.clock() - lastPaint > 0.2 then
			lastPaint = os.clock()
			Local.Paint()
		end
	end)
end

return Shared
