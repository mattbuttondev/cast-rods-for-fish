-- Fishing equipment shop for the player's plot booth.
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
local RodsConfig = require(ReplicatedStorage.Configs.Rods)
local BaitModels = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("BaitModels"))
local BackpackGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("BackpackGate"))
local MenuMovement = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MenuMovement"))
local MainGuiLayout = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MainGuiLayout"))
local Notify = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Notify"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local PADDING_PX = 16
local DESIGN_ROW_WIDTH = 1304

local activeRow
local rows = {}
local shop: Frame
local mainGui: ScreenGui
local selectedTabImage: string
local idleTabImage: string
local dismissed = false
local hudHold = MainGuiLayout.NewHudHold()
local heldGuis: { [ScreenGui]: boolean } = {}
local heldFishing: { [GuiObject]: boolean } = {}
local KEEP_FISHING = { AdminPanel = true, Picker = true }

function Local.Find(parent: Instance?, name: string): Instance?
	return parent and parent:FindFirstChild(name)
end

function Local.Owned(row)
	local owned = row.owned()
	return if typeof(owned) == "table" then owned else {}
end

function Local.Equipped(row): string
	local id = row.equipped()
	return if row.catalog.Get(id) and (id == row.catalog.Default or Local.Owned(row)[id] == true)
		then id else row.catalog.Default
end

function Local.Money(): number
	local money = Data.client.money()
	return if typeof(money) == "number" then money else 0
end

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

function Local.Gap(scrolling: ScrollingFrame): number
	local window = scrolling.AbsoluteWindowSize.X
	if window <= 0 then
		return 0
	end
	-- Offset is whole pixels, so the scaled 16px is rounded to the nearest pixel.
	return math.round(PADDING_PX * window / DESIGN_ROW_WIDTH)
end

function Local.ScrollLength(row): number
	local scrolling, list = row.scroll, row.layout
	local window = scrolling.AbsoluteWindowSize
	local gap = Local.Gap(scrolling)
	-- Card widths use the visible window so adding cards can't enlarge every card.
	for _, card in row.cards do
		local size = card.baseSize
		local width = math.round(size.X.Scale * row.authoredCanvasScale * window.X + size.X.Offset)
		local nextSize = UDim2.new(0, width, size.Y.Scale, size.Y.Offset)
		if card.frame.Size ~= nextSize then
			card.frame.Size = nextSize
		end
	end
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

function Local.FitCanvas(row)
	local scrolling = row.scroll
	local width = Local.ScrollLength(row)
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
	local scrolling = activeRow.scroll
	local limit = math.max(0, scrolling.AbsoluteCanvasSize.X - scrolling.AbsoluteWindowSize.X)
	local nextX = math.clamp(scrolling.CanvasPosition.X + delta, 0, limit)
	scrolling.CanvasPosition = Vector2.new(nextX, 0)
end

-- Centres the equipped item's card in the row (clamped to the ends). Cards are named by item id.
-- Its offset is summed from the cards laid out before it (widths + gaps, as in ScrollLength):
-- right after opening, the cards' AbsolutePositions haven't caught up with the layout yet.
-- Returns false if the row hasn't been sized yet.
function Local.ScrollToEquipped(row): boolean
	local scrolling = row.scroll
	local card = scrolling:FindFirstChild(Local.Equipped(row))
	local window = scrolling.AbsoluteWindowSize.X
	if not (card and card:IsA("GuiObject")) or card.AbsoluteSize.X <= 0 or window <= 0 then
		return false
	end
	local gap = Local.Gap(scrolling)
	local cardX = 0
	for _, child in scrolling:GetChildren() do
		if child ~= card and child:IsA("GuiObject") and child.Visible and child.LayoutOrder < card.LayoutOrder then
			cardX += child.AbsoluteSize.X + gap
		end
	end
	local limit = math.max(0, Local.ScrollLength(row) - window)
	local target = math.clamp(cardX + card.AbsoluteSize.X / 2 - window / 2, 0, limit)
	scrolling.CanvasPosition = Vector2.new(target, 0)
	return true
end

function Local.PointerOverRow(): boolean
	if not shop.Visible then
		return false
	end
	local scrolling = activeRow.scroll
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

function Local.MountPreview(view: ViewportFrame, model: Model?, isRod: boolean)
	for _, child in view:GetChildren() do
		if child:IsA("Model") or child:IsA("Camera") or child:IsA("BasePart") then
			child:Destroy()
		end
	end
	if not model then
		return nil
	end
	local bounds, size = model:GetBoundingBox()
	-- Assets may be authored anywhere. Keep the actual pivot offset from the preview's centre.
	local tilt = if isRod then CFrame.Angles(math.rad(52), 0, 0) else CFrame.identity
	local previewPose = tilt * CFrame.new(-bounds.Position) * model:GetPivot()
	model:PivotTo(previewPose)
	model.Parent = view

	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local distance = math.max(size.X, size.Y, size.Z) * 2.6 + 0.4
	local offset = if isRod then Vector3.new(1, 0.22, 0.5).Unit * distance else Vector3.new(0, 0.08, distance)
	camera.CFrame = CFrame.lookAt(offset, Vector3.zero)
	camera.Parent = view
	view.CurrentCamera = camera
	return { model = model, pose = previewPose }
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

function Local.BuildCards(row, cardName: string)
	local templates = {}
	for _, child in row.scroll:GetChildren() do
		if child.Name == cardName and child:IsA("GuiObject") then
			local rarity = Local.TextIn(child, "Rarity")
			local label = if rarity then rarity.Text else "Common"
			if not templates[label] then
				templates[label] = child:Clone()
			end
			child:Destroy()
		end
	end

	local isRod = cardName == "Rod"
	for _, item in row.catalog.List do
		local template = Local.FrameFor(templates, item.Rarity)
		if not template then
			continue
		end
		local card = template:Clone()
		card.Name = item.Id
		card.LayoutOrder = item.Order
		local name = Local.TextIn(card, "Name")
		if name then
			name.Text = item.Name
		end
		local rarity = Local.TextIn(card, "Rarity")
		if rarity then
			rarity.Text = Rarities.Name(item.Rarity)
		end
		local stat = Local.TextIn(card, if isRod then "LuckContainer" else "TierContainer")
		if stat then
			stat.Text = if not isRod then `Tier {item.ShopTier}`
				elseif item.Id == RodsConfig.Default then "Default"
				else `+{RodsConfig.ExtraLuckOf(item.Id)} Luck`
		end
		local price = `${NumberFormat.Abbreviate(item.Price)}`
		for _, buttonName in { "PurchaseButton", "InsufficientFundsButton" } do
			local label = Local.TextIn(card, buttonName)
			if label then
				label.Text = price
			end
		end

		local view = card:FindFirstChild(cardName .. "Model")
		local spin
		if view and view:IsA("ViewportFrame") then
			local model = if isRod then RodsConfig.Template(item.Id):Clone() else BaitModels.Build(item.Id)
			spin = Local.MountPreview(view, model, isRod)
		end
		card.Visible = true
		card.Parent = row.scroll
		table.insert(row.cards, {
			item = item,
			frame = card,
			baseSize = card.Size,
			view = view,
			spin = spin,
			equip = Local.Button(card, "EquipButton"),
			equipped = Local.Button(card, "EquippedButton"),
			purchase = Local.Button(card, "PurchaseButton"),
			poor = Local.Button(card, "InsufficientFundsButton"),
		})
	end
	for _, template in templates do
		template:Destroy()
	end
end

function Local.Paint(row)
	local owned = Local.Owned(row)
	local equipped = Local.Equipped(row)
	local money = Local.Money()
	for _, card in row.cards do
		local item = card.item
		local isEquipped = item.Id == equipped
		local isOwned = item.Id == row.catalog.Default or owned[item.Id] == true
		if card.equipped then
			card.equipped.Visible = isEquipped
		end
		if card.equip then
			card.equip.Visible = isOwned and not isEquipped
		end
		if card.purchase then
			card.purchase.Visible = not isOwned and money >= item.Price
		end
		if card.poor then
			card.poor.Visible = not isOwned and money < item.Price
		end
	end
end

function Local.PreviewVisible(scrolling: ScrollingFrame, view: GuiObject): boolean
	local left = scrolling.AbsolutePosition.X
	local right = left + scrolling.AbsoluteWindowSize.X
	local x = view.AbsolutePosition.X
	return x + view.AbsoluteSize.X >= left and x <= right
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

function Local.SelectRow(row)
	activeRow = row
	for _, item in rows do
		local selected = item == row
		item.scroll.Visible = selected
		item.tab.Image = if selected then selectedTabImage else idleTabImage
	end
	Local.Paint(row)
	row.scroll.CanvasPosition = Vector2.zero
	task.defer(function()
		for _ = 1, 2 do
			if not shop.Visible or row ~= activeRow then
				return
			end
			Local.FitCanvas(row)
			if Local.ScrollToEquipped(row) then
				return
			end
			RunService.Heartbeat:Wait()
		end
	end)
end

function Local.Open()
	if shop.Visible then
		return
	end
	MainGuiLayout.CloseMenus("Booth")
	Local.HideChrome()
	Local.SuppressOtherGuis()
	Local.HideFishingChrome()
	MenuMovement.Enable(mainGui)
	BackpackGate.Hide("FishingShop")
	shop.Visible = true
	Local.SelectRow(rows[1])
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
	BackpackGate.Show("FishingShop")
end

-- A cast starting closes this menu (MainGuiLayout.CloseMenus).
MainGuiLayout.OnCloseMenus(function()
	if shop then
		Local.Close()
	end
end)

function Local.ConnectRow(row, remote: RemoteEvent)
	local buying: { id: string, name: string, at: number }? = nil
	row.owned.Changed(function()
		local pending = buying
		if pending and os.clock() - pending.at <= 5 and Local.Owned(row)[pending.id] then
			buying = nil
			Notify.Success(`Bought {pending.name}!`)
		end
		Local.Paint(row)
	end)
	row.equipped.Changed(function()
		Local.Paint(row)
	end)

	local function onAction(item)
		if item.Id == Local.Equipped(row) then
			return
		end
		if item.Id == row.catalog.Default or Local.Owned(row)[item.Id] == true then
			remote:FireServer("Equip", item.Id)
		elseif Local.Money() >= item.Price then
			buying = { id = item.Id, name = item.Name, at = os.clock() }
			remote:FireServer("Buy", item.Id)
		else
			Notify.Error("Not enough money!")
		end
	end
	for _, card in row.cards do
		for _, button in { card.equip, card.purchase, card.poor } do
			if button and button:IsA("GuiButton") then
				button.Activated:Connect(function()
					onAction(card.item)
				end)
			end
		end
	end

	row.scroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	row.scroll.ScrollingEnabled = true
	row.layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		Local.FitCanvas(row)
	end)
	row.scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		task.defer(Local.FitCanvas, row)
	end)
	row.tab.Activated:Connect(function()
		if shop.Visible and activeRow ~= row then
			Local.SelectRow(row)
		end
	end)
end

function Shared.OnStart()
	local player = Players.LocalPlayer
	local gui = player:WaitForChild("PlayerGui"):WaitForChild("MainGui")
	if not gui:IsA("ScreenGui") then
		return
	end

	local frame = MainGuiLayout.Menu(gui, "FishingShopFrame")
	local panel = Local.Find(frame, "Frame")
	local header = Local.Find(panel, "Header")
	local container = Local.Find(panel, "Container")
	local tabs = Local.Find(container, "Tabs")
	local baits = Local.Find(container, "Baits")
	local rods = Local.Find(container, "Rods")
	local baitsTab = Local.Find(tabs, "BaitsTab")
	local rodsTab = Local.Find(tabs, "RodsTab")
	local closeButton = Local.Find(header, "CloseButton")
	if not (
		frame and frame:IsA("Frame")
		and baits and baits:IsA("ScrollingFrame")
		and rods and rods:IsA("ScrollingFrame")
		and baitsTab and baitsTab:IsA("ImageButton")
		and rodsTab and rodsTab:IsA("ImageButton")
		and closeButton and closeButton:IsA("GuiButton")
	) then
		warn("[FishingShop] MainGui is missing the fishing shop layout")
		return
	end

	local baitLayout = baits:FindFirstChildOfClass("UIListLayout")
	local rodLayout = rods:FindFirstChildOfClass("UIListLayout")
	if not (baitLayout and rodLayout) then
		warn("[FishingShop] Both shop tabs need a UIListLayout")
		return
	end

	mainGui = gui
	shop = frame
	shop.Visible = false
	MenuMovement.Watch(shop)
	selectedTabImage = baitsTab.Image
	idleTabImage = rodsTab.Image
	local baitRow = {
		scroll = baits, authoredCanvasScale = baits.CanvasSize.X.Scale, layout = baitLayout, tab = baitsTab, cards = {},
		owned = Data.client.ownedBaits, equipped = Data.client.equippedBait, catalog = BaitsConfig,
	}
	local rodRow = {
		scroll = rods, authoredCanvasScale = rods.CanvasSize.X.Scale, layout = rodLayout, tab = rodsTab, cards = {},
		owned = Data.client.ownedRods, equipped = Data.client.equippedRod, catalog = RodsConfig,
	}
	rows = { baitRow, rodRow }
	Local.BuildCards(baitRow, "Bait")
	Local.BuildCards(rodRow, "Rod")
	Local.SelectRow(baitRow)

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	Local.ConnectRow(baitRow, remotes:WaitForChild("BaitShop") :: RemoteEvent)
	Local.ConnectRow(rodRow, remotes:WaitForChild("Rods") :: RemoteEvent)
	Data.client.money.Changed(function()
		if shop.Visible then
			Local.Paint(activeRow)
		end
	end)

	-- Handle the vertical mouse wheel over the active horizontal list, including its buttons.
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseWheel and Local.PointerOverRow() then
			local step = math.max(48, activeRow.scroll.AbsoluteWindowSize.X * 0.18)
			Local.ScrollBy(-input.Position.Z * step)
		end
	end)

	closeButton.Activated:Connect(function()
		dismissed = true
		Local.Close()
	end)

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
		for _, card in activeRow.cards do
			local spin = card.spin
			local view = card.view
			if spin and view and Local.PreviewVisible(activeRow.scroll, view) then
				spin.model:PivotTo(CFrame.Angles(0, angle, 0) * spin.pose)
			end
		end
	end)
end

return Shared
