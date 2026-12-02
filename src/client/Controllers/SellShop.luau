--[[
	SellShop (client)
	Stand in the half circle in front of the lobby SellBooth and SellFrame opens. Walk out,
	or press the header X, to close it. Closing with X stays closed until you step out and
	back in. Walking stays on. Every other interface is hidden and the stats bar stays up.

	The list is one card per backpack animal, most valuable first. Sell shows the price and
	a Yes / No confirm; Sell All opens ConfirmationFrame ("Sell 48 animals for $X?", SELL /
	CANCEL) and sells the whole backpack on SELL. Animals placed on your plot are not in the
	backpack (Data.inventory), so they are never counted or sold. Both go through
	Remotes.SellAnimals.
	The price is FishingCreatures.SellPrice (Configs.Creatures.SellMultiplier x income).

	Cards are scale-sized and locked to an aspect ratio, which AutomaticCanvasSize
	under-measures, so the canvas height is the header plus the list's AbsoluteContentSize.
]]

local Local = {}
local Shared = {}

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GlobalEffects = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("GlobalEffects"))
local GamepassesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Gamepasses"))
local DOUBLE_CASH_ATTRIBUTE = GamepassesConfig.Attribute("DoubleCash")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local FishingCreatures = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("FishingCreatures"))
local Rarities = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Rarities"))
local CreatureIcon = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("CreatureIcon"))
local BackpackGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("BackpackGate"))
local MenuMovement = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MenuMovement"))
local MainGuiLayout = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MainGuiLayout"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
local MoneyFly = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MoneyFly"))
local VariantLabels = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("VariantLabels"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))

type Row = {
	id: string,
	rate: number,
	price: number,
}

local open = false
local rebuildQueued = false
local dismissed = false

local mainGui: ScreenGui
local hudHold = MainGuiLayout.NewHudHold() -- the HUD hidden while the menu is open
local shop: Frame
local scrolling: ScrollingFrame
local animals: Frame
local list: UIListLayout
local template: GuiObject
local valueLabel: TextLabel
local countLabel: TextLabel
local capacityLabel: TextLabel
local titleLabel: TextLabel
local sellAllButton: GuiButton
local sellRemote: RemoteEvent
-- Sell All confirmation overlay (ConfirmationFrame) and the labels it fills in.
type Confirm = {
	frame: GuiObject,
	count: TextLabel?,
	animalsFor: TextLabel?,
	price: TextLabel?,
}
local confirmAll: Confirm? = nil
-- Authored scale size and position of the backpack header. Scale inside a ScrollingFrame
-- follows the canvas once it grows, so these are reapplied as offsets of the window.
local titleSize = UDim2.fromScale(0.19, 0.054)
local titlePosition = UDim2.fromScale(0, 0)
local capacitySize = UDim2.fromScale(0.485, 0.054)
local capacityPosition = UDim2.fromScale(0.206, 0)

-- Read off the authored layout before the list is switched to offset sizing.
local headerScale = 0.094
local animalsScale = 0.906
local padScale = 0.015
local cardAspect = 5.722

-- Viewport -> creature id currently shown in it. Only rows near the scroll window are mounted.
local mounted: { [ViewportFrame]: string } = {}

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

function Local.Label(parent: Instance?, name: string): TextLabel?
	local inst = Local.Find(parent, name)
	if inst and inst:IsA("TextLabel") then
		return inst
	end
	return nil
end

function Local.FormatCash(amount: number): string
	return `${NumberFormat.Abbreviate(math.max(0, amount))}`
end

function Local.FormatRate(amount: number): string
	return `{Local.FormatCash(amount)}/s`
end

function Local.Card(rarity: string): string
	return Rarities.Card(rarity)
end

function Local.CountOf(value: unknown): number
	if typeof(value) ~= "number" then
		return 0
	end
	return math.max(0, math.floor(value))
end

-- Inside the half circle in front of the lobby sell booth?
function Local.AtSellBooth(root: BasePart): boolean
	local world = Workspace:FindFirstChild("World")
	local lobby = world and world:FindFirstChild("Lobby")
	local booth = lobby and lobby:FindFirstChild("SellBooth")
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

function Local.Rows(): { Row }
	local cashMultiplier = GlobalEffects.GetMultiplier("Cash")
	local rows: { Row } = {}
	local raw = Data.client.inventory()
	if typeof(raw) ~= "table" then
		return rows
	end
	for key, value in raw do
		local id = if typeof(key) == "string" then FishingCreatures.ResolveId(key) else nil
		local count = Local.CountOf(value)
		if id and count > 0 then
			local rate = FishingCreatures.MoneyPerSecond(id)
			local price = FishingCreatures.SellPrice(id) * cashMultiplier
			for _ = 1, count do
				table.insert(rows, { id = id, rate = rate, price = price })
			end
		end
	end
	table.sort(rows, function(a, b)
		if a.price ~= b.price then
			return a.price > b.price
		end
		return a.id < b.id
	end)
	return rows
end

-- Animal pictures come from Scripts/CreatureIcon, shared with every other GUI.
function Local.ClearModel(view: ViewportFrame)
	CreatureIcon.Clear(view)
end

function Local.MountModel(view: ViewportFrame, id: string)
	FishingCreatures.WatchIcon(view, id) -- id may be a variant key: shows its mutation colours
end

function Local.Pin(gui: GuiObject, size: UDim2, position: UDim2, window: Vector2)
	local nextSize = UDim2.fromOffset(math.round(window.X * size.X.Scale + size.X.Offset), math.round(window.Y * size.Y.Scale + size.Y.Offset))
	local nextPosition = UDim2.fromOffset(
		math.round(window.X * position.X.Scale + position.X.Offset),
		math.round(window.Y * position.Y.Scale + position.Y.Offset)
	)
	if gui.Size ~= nextSize then
		gui.Size = nextSize
	end
	if gui.Position ~= nextPosition then
		gui.Position = nextPosition
	end
end

function Local.FitCanvas()
	local window = scrolling.AbsoluteWindowSize
	Local.Pin(titleLabel, titleSize, titlePosition, window)
	Local.Pin(capacityLabel, capacitySize, capacityPosition, window)
	local header = math.round(window.Y * headerScale)
	local gap = math.round(padScale * window.Y * animalsScale)
	if list.Padding ~= UDim.new(0, gap) then
		list.Padding = UDim.new(0, gap)
	end
	local position = UDim2.fromOffset(0, header)
	if animals.Position ~= position then
		animals.Position = position
	end
	local width = animals.AbsoluteSize.X
	if width > 1 then
		local cardHeight = math.round(width / cardAspect)
		local cardSize = UDim2.new(1, 0, 0, cardHeight)
		for _, card in animals:GetChildren() do
			if card.Name == "Animal" and card:IsA("GuiObject") and card.Size ~= cardSize then
				card.Size = cardSize
			end
		end
	end
	local height = header + list.AbsoluteContentSize.Y + gap
	local nextSize = UDim2.fromOffset(0, height)
	if scrolling.CanvasSize ~= nextSize then
		scrolling.CanvasSize = nextSize
	end
end

function Local.ClearCards()
	for _, child in animals:GetChildren() do
		if child.Name == "Animal" and child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

function Local.SetConfirm(card: GuiObject, on: boolean)
	local actions = Local.Find(card, "Actions")
	local sell = actions and Local.Find(actions, "SellFrame")
	local confirm = actions and Local.Find(actions, "ConfirmFrame")
	if sell and sell:IsA("GuiObject") then
		sell.Visible = not on
	end
	if confirm and confirm:IsA("GuiObject") then
		confirm.Visible = on
	end
end

function Local.PaintCard(card: GuiObject, row: Row)
	local rarity = FishingCreatures.Rarity(row.id)
	local details = Local.Find(card, "Details")
	local mutation = details and Local.Label(details, "Mutation")
	if mutation then
		-- Separate lines: mutation / name / size / income; a missing mutation or size line is hidden (the list re-centres).
		VariantLabels.PaintMutation(mutation, row.id, true)
	end
	local nameLabel = details and Local.Label(details, "Name")
	if nameLabel then
		nameLabel.Text = FishingCreatures.BaseName(row.id)
		-- The name wears the rarity's colour (its authored UIGradient recoloured).
		local gradient = nameLabel:FindFirstChildOfClass("UIGradient")
		if gradient then
			gradient.Color = Rarities.Gradient(FishingCreatures.Rarity(row.id))
		else
			nameLabel.TextColor3 = Rarities.Color(FishingCreatures.Rarity(row.id))
		end
	end
	local sizeLabel = details and Local.Label(details, "Size")
	if sizeLabel then
		VariantLabels.PaintSize(sizeLabel, row.id, true)
	end
	local income = details and Local.Label(details, "Income")
	if income then
		local ownsDoubleCash = Players.LocalPlayer:GetAttribute(DOUBLE_CASH_ATTRIBUTE) == true
		GamepassesConfig.PaintCashIncome(income, Local.FormatRate(row.rate), ownsDoubleCash)
	end
	card:SetAttribute("CreatureId", row.id)
	local image = Local.Find(card, "Image")
	if image and image:IsA("ImageLabel") then
		image.Image = Local.Card(rarity)
	end

	local priceText = Local.FormatCash(row.price)
	local actions = Local.Find(card, "Actions")
	local sell = actions and Local.Find(actions, "SellFrame")
	local confirm = actions and Local.Find(actions, "ConfirmFrame")
	local asking = sell and Local.Label(sell, "TextLabel")
	if asking then
		asking.Text = priceText
	end
	local offer = confirm and Local.Find(confirm, "Offer")
	local price = offer and Local.Label(offer, "Price")
	if price then
		price.Text = priceText
	end
	Local.SetConfirm(card, false)

	local sellButton = sell and Local.Find(sell, "ImageButton")
	local yes = confirm and Local.Find(confirm, "YesButton")
	local no = confirm and Local.Find(confirm, "NoButton")
	if sellButton and sellButton:IsA("GuiButton") then
		sellButton.Activated:Connect(function()
			if open and not Local.ConfirmAllOpen() then
				Local.SetConfirm(card, true)
			end
		end)
	end
	if no and no:IsA("GuiButton") then
		no.Activated:Connect(function()
			if open and not Local.ConfirmAllOpen() then
				Local.SetConfirm(card, false)
			end
		end)
	end
	if yes and yes:IsA("GuiButton") then
		yes.Activated:Connect(function()
			if open and not Local.ConfirmAllOpen() then
				MoneyFly.ExpectFrom(yes)
				sellRemote:FireServer("One", row.id)
			end
		end)
	end
end

function Local.Fill(rows: { Row })
	Local.ClearCards()
	for index, row in rows do
		local card = template:Clone()
		card.LayoutOrder = index
		card.Visible = true
		Local.PaintCard(card, row)
		card.Parent = animals
	end
end

function Local.NearWindow(card: GuiObject): boolean
	local height = card.AbsoluteSize.Y
	-- Zero means the row has not been laid out yet. Treating it as visible mounts every card.
	if height < 1 then
		return false
	end
	local top = scrolling.AbsolutePosition.Y
	local bottom = top + scrolling.AbsoluteWindowSize.Y
	local y = card.AbsolutePosition.Y
	return y + height >= top - height and y <= bottom + height
end

function Local.SyncPreviews()
	if not open then
		return
	end
	for _, card in animals:GetChildren() do
		if card.Name ~= "Animal" or not card:IsA("GuiObject") then
			continue
		end
		local id = card:GetAttribute("CreatureId")
		local image = card:FindFirstChild("Image")
		local view = image and image:FindFirstChild("AnimalModel")
		if not (view and view:IsA("ViewportFrame") and typeof(id) == "string") then
			continue
		end
		if Local.NearWindow(card) then
			if mounted[view] ~= id then
				Local.MountModel(view, id)
				mounted[view] = id
			end
		elseif mounted[view] then
			Local.ClearModel(view)
			mounted[view] = nil
		end
	end
end

function Local.Rebuild()
	if not open then
		return
	end
	table.clear(mounted)
	local rows = Local.Rows()
	local total = 0
	for _, row in rows do
		total += row.price
	end
	valueLabel.Text = Local.FormatCash(total)
	countLabel.Text = `({#rows})`
	capacityLabel.Text = tostring(#rows)
	sellAllButton.Active = #rows > 0
	sellAllButton.AutoButtonColor = #rows > 0
	Local.Fill(rows)
	task.defer(function()
		Local.FitCanvas()
		Local.SyncPreviews()
		-- Row heights come from the aspect ratio, which settles a frame after the cards exist.
		task.defer(function()
			Local.FitCanvas()
			Local.SyncPreviews()
		end)
	end)
end

function Local.QueueRebuild()
	if rebuildQueued or not open then
		return
	end
	rebuildQueued = true
	task.defer(function()
		rebuildQueued = false
		Local.Rebuild()
	end)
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
		if child.Name == "SellShop" and child:IsA("ScreenGui") then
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

-- Fills the Sell All confirmation from the current backpack. False when there is nothing to sell.
function Local.PaintConfirmAll(): boolean
	local view = confirmAll
	if not view then
		return false
	end
	local rows = Local.Rows()
	local total = 0
	for _, row in rows do
		total += row.price
	end
	if view.count then
		view.count.Text = tostring(#rows)
	end
	if view.animalsFor then
		view.animalsFor.Text = if #rows == 1 then "animal for" else "animals for"
	end
	if view.price then
		view.price.Text = Local.FormatCash(total)
	end
	return #rows > 0
end

function Local.SetConfirmAll(on: boolean)
	local view = confirmAll
	if not view then
		return
	end
	if on and not Local.PaintConfirmAll() then
		on = false
	end
	if on then
		for _, card in animals:GetChildren() do
			if card:IsA("GuiObject") and card ~= template then
				Local.SetConfirm(card, false)
			end
		end
	end
	view.frame.Visible = on
end

function Local.ConfirmAllOpen(): boolean
	local view = confirmAll
	return view ~= nil and view.frame.Visible
end

function Local.Open()
	if open then
		return
	end
	-- Release the current menu's HUD and GUI state before taking our own hold.
	MainGuiLayout.CloseMenus("Booth")
	open = true
	Local.HideChrome()
	Local.SuppressOtherGuis()
	Local.HideFishingChrome()
	MenuMovement.Enable(mainGui)
	BackpackGate.Hide("SellShop")
	scrolling.CanvasPosition = Vector2.zero
	shop.Visible = true
	Local.Rebuild()
end

function Local.Close()
	if not open then
		return
	end
	open = false
	Local.SetConfirmAll(false)
	shop.Visible = false
	table.clear(mounted)
	Local.RestoreChrome()
	Local.RestoreFishingChrome()
	Local.RestoreOtherGuis()
	MenuMovement.Restore()
	BackpackGate.Show("SellShop")
end

function Local.PointerOverList(): boolean
	if not open or Local.ConfirmAllOpen() then
		return false
	end
	local pointer = UserInputService:GetMouseLocation()
	if not mainGui.IgnoreGuiInset then
		pointer -= GuiService:GetGuiInset()
	end
	local position = scrolling.AbsolutePosition
	local size = scrolling.AbsoluteWindowSize
	return pointer.X >= position.X
		and pointer.Y >= position.Y
		and pointer.X <= position.X + size.X
		and pointer.Y <= position.Y + size.Y
end

-- A cast starting closes this menu (MainGuiLayout.CloseMenus).
MainGuiLayout.OnCloseMenus(function()
	Local.Close()
end)

function Shared.OnStart()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = playerGui:WaitForChild("MainGui")
	if not gui:IsA("ScreenGui") then
		return
	end

	local frame = MainGuiLayout.Menu(gui, "SellFrame")
	local panel = frame and Local.Find(frame, "Frame")
	local header = panel and Local.Find(panel, "Header")
	local container = panel and Local.Find(panel, "Container")
	local summary = container and Local.Find(container, "SellAll")
	local backpack = container and Local.Find(container, "Backpack")
	local closeButton = header and Local.Find(header, "CloseButton")
	local total = summary and Local.Label(summary, "Value")
	local sellAll = summary and Local.Find(summary, "SellAllButton")
	local count = sellAll and Local.Label(sellAll, "Count")
	local animalList = backpack and Local.Find(backpack, "Animals")
	local capacity = backpack and Local.Label(backpack, "Capacity")
	local title = backpack and Local.Label(backpack, "Title")
	local card = animalList and animalList:FindFirstChild("Animal")
	local layout = animalList and animalList:FindFirstChildOfClass("UIListLayout")
	if not (
		frame and frame:IsA("Frame")
		and backpack and backpack:IsA("ScrollingFrame")
		and animalList and animalList:IsA("Frame")
		and layout
		and card and card:IsA("GuiObject")
		and closeButton and closeButton:IsA("GuiButton")
		and sellAll and sellAll:IsA("GuiButton")
		and total
		and count
		and capacity
		and title
	) then
		warn("[SellShop] MainGui is missing the sell layout")
		return
	end

	mainGui = gui
	mainGui.ResetOnSpawn = false
	shop = frame
	scrolling = backpack
	animals = animalList
	list = layout
	valueLabel = total
	countLabel = count
	capacityLabel = capacity
	titleLabel = title
	sellAllButton = sellAll
	titleSize = title.Size
	titlePosition = title.Position
	capacitySize = capacity.Size
	capacityPosition = capacity.Position

	if animals.Position.Y.Scale > 0 then
		headerScale = animals.Position.Y.Scale
	end
	if animals.Size.Y.Scale > 0 then
		animalsScale = animals.Size.Y.Scale
	end
	if list.Padding.Scale > 0 then
		padScale = list.Padding.Scale
	end
	local aspect = card:FindFirstChildOfClass("UIAspectRatioConstraint")
	if aspect and aspect.AspectRatio > 0 then
		cardAspect = aspect.AspectRatio
	end

	template = card:Clone()
	template.Parent = nil
	Local.ClearCards()

	animals.AutomaticSize = Enum.AutomaticSize.Y
	animals.Size = UDim2.fromScale(1, 0)
	scrolling.AutomaticCanvasSize = Enum.AutomaticSize.None
	scrolling.ScrollingDirection = Enum.ScrollingDirection.Y
	scrolling.ScrollingEnabled = true
	shop.Visible = false
	MenuMovement.Watch(shop)

	list:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		if open then
			Local.FitCanvas()
		end
	end)
	scrolling:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if not open then
			return
		end
		task.defer(function()
			Local.FitCanvas()
			Local.SyncPreviews()
		end)
	end)
	scrolling:GetPropertyChangedSignal("CanvasPosition"):Connect(Local.SyncPreviews)

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	sellRemote = remotes:WaitForChild("SellAnimals") :: RemoteEvent

	closeButton.Activated:Connect(function()
		dismissed = true
		Local.Close()
	end)
	-- Sell All asks first (ConfirmationFrame); without that frame it sells straight away.
	local confirmFrame = container and Local.Find(container, "ConfirmationFrame")
	local confirmPanel = confirmFrame and Local.Find(confirmFrame, "Frame")
	local offer = confirmPanel and Local.Find(confirmPanel, "Offer")
	local confirmSell = confirmPanel and Local.Find(confirmPanel, "SellButton")
	local confirmCancel = confirmPanel and Local.Find(confirmPanel, "CancelButton")
	if
		confirmFrame and confirmFrame:IsA("GuiObject")
		and confirmSell and confirmSell:IsA("GuiButton")
		and confirmCancel and confirmCancel:IsA("GuiButton")
	then
		confirmAll = {
			frame = confirmFrame,
			count = offer and Local.Label(offer, "Count"),
			animalsFor = offer and Local.Label(offer, "AnimalsFor"),
			price = offer and Local.Label(offer, "Price"),
		}
		confirmFrame.Visible = false
		-- The dimmed overlay takes the clicks (an invisible button under the dialog), so the
		-- cards under it can't be pressed.
		if not confirmFrame:FindFirstChild("ClickBlocker") then
			local blocker = Instance.new("TextButton")
			blocker.Name = "ClickBlocker"
			blocker.Text = ""
			blocker.AutoButtonColor = false
			blocker.BackgroundTransparency = 1
			blocker.Size = UDim2.fromScale(1, 1)
			blocker.ZIndex = confirmPanel and (confirmPanel :: GuiObject).ZIndex - 1 or 0
			blocker.Parent = confirmFrame
		end
		confirmSell.Activated:Connect(function()
			if open and Local.ConfirmAllOpen() and #Local.Rows() > 0 then
				MoneyFly.ExpectFrom(confirmSell)
				sellRemote:FireServer("All")
			end
			Local.SetConfirmAll(false)
		end)
		confirmCancel.Activated:Connect(function()
			Local.SetConfirmAll(false)
		end)
	else
		warn("[SellShop] SellFrame is missing its ConfirmationFrame; Sell All sells without asking")
	end
	sellAllButton.Activated:Connect(function()
		if not open or #Local.Rows() == 0 then
			return
		end
		if confirmAll then
			Local.SetConfirmAll(true)
		else
			MoneyFly.ExpectFrom(sellAllButton)
			sellRemote:FireServer("All")
		end
	end)

	-- The bar is hidden, so the wheel would otherwise do nothing while the pointer is over a card.
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.MouseWheel or not Local.PointerOverList() then
			return
		end
		local limit = math.max(0, scrolling.AbsoluteCanvasSize.Y - scrolling.AbsoluteWindowSize.Y)
		local step = math.max(48, scrolling.AbsoluteWindowSize.Y * 0.18)
		local nextY = math.clamp(scrolling.CanvasPosition.Y - input.Position.Z * step, 0, limit)
		scrolling.CanvasPosition = Vector2.new(0, nextY)
	end)

	local function refreshOffers()
		Local.QueueRebuild()
		if Local.ConfirmAllOpen() then
			Local.SetConfirmAll(true)
		end
	end
	Data.client.inventory.Changed(refreshOffers)
	player:GetAttributeChangedSignal(DOUBLE_CASH_ATTRIBUTE):Connect(Local.QueueRebuild)
	ReplicatedStorage:GetAttributeChangedSignal(GlobalEffects.Attribute("Cash")):Connect(refreshOffers)

	-- Shops turn their own ScreenGui back on from Heartbeat. Forcing it off after that,
	-- before the frame is drawn, keeps them hidden without a flicker.
	RunService.RenderStepped:Connect(function()
		if open then
			Local.SuppressOtherGuis()
			Local.HideFishingChrome()
			MenuMovement.Enable(mainGui)
		end
	end)
	RunService.Heartbeat:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local inside = root ~= nil and root:IsA("BasePart") and Local.AtSellBooth(root)
		if not inside then
			dismissed = false
			if open then
				Local.Close()
			end
		elseif not dismissed and not MainGuiLayout.IsTraining() and not player:GetAttribute("CastingHere") then
			-- Blocked during the tutorial: one error per visit (dismissed until they step out).
			if TutorialGate.Check("SellShop") then
				Local.Open()
			else
				dismissed = true
			end
		end
	end)
end

return Shared
