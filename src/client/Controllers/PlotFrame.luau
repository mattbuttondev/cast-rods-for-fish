--[[
	PlotFrame (client)
	My Animals, opened from the Plot button and closed with the header X. The top list is
	what is standing on your plot; the bottom list is the backpack. Equip puts one backpack
	animal on a free spot, Equip Best fills the plot with the best earners, Pick Up returns
	one to the backpack, and Sell pays FishingCreatures.SellPrice after a Yes / No confirm.
	Placed animals sell where they stand. Backpack sales go through Remotes.SellAnimals.

	While it is open, every other GUI is hidden and the stats stay up. The player can still walk.

	Animals is a vertical list of scale-sized rows locked to an aspect ratio. AutomaticCanvasSize
	under-measures those rows, so the canvas height is the list's AbsoluteContentSize.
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

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local PlotsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Plots"))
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
	petId: string?,
	rate: number,
}

local open = false
local rebuildQueued = false

local mainGui: ScreenGui
local hudHold = MainGuiLayout.NewHudHold() -- the HUD hidden while the menu is open
local plotFrame: Frame
local scrolling: ScrollingFrame
local list: UIListLayout
local backpackList: Frame
local plotList: Frame
local backpackTemplate: Frame
local plotTemplate: Frame
local headerCapacity: TextLabel
local backpackCapacity: TextLabel
local plotCapacity: TextLabel
local menuRemote: RemoteEvent
local sellRemote: RemoteEvent
local pickupRemote: RemoteEvent
-- Viewport -> creature id currently shown in it. Only rows near the scroll window are mounted.
local mounted: { [ViewportFrame]: string } = {}

-- ScreenGui -> whether it was enabled before the plot opened. BackpackGui is left to
-- BackpackGate. TouchGui is left alone so the thumbstick still walks.
local heldGuis: { [ScreenGui]: boolean } = {}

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

function Local.CountOf(value: unknown): number
	if typeof(value) ~= "number" then
		return 0
	end
	return math.max(0, math.floor(value))
end

function Local.Card(rarity: string): string
	return Rarities.Card(rarity)
end

function Local.Tier(): number
	local tier = Data.client.plotTier()
	if typeof(tier) ~= "number" then
		return PlotsConfig.DefaultTier
	end
	return math.clamp(math.floor(tier), 1, PlotsConfig.MaxTier)
end

function Local.BackpackRows(): { Row }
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
			for _ = 1, count do
				table.insert(rows, { id = id, rate = rate })
			end
		end
	end
	table.sort(rows, function(a, b)
		if a.rate ~= b.rate then
			return a.rate > b.rate
		end
		return a.id < b.id
	end)
	return rows
end

function Local.PlotRows(): { Row }
	local rows: { Row } = {}
	local raw = Data.client.plotPets()
	if typeof(raw) ~= "table" then
		return rows
	end
	for _, entry in raw do
		if typeof(entry) ~= "table" then
			continue
		end
		local creatureId = if typeof(entry.creatureId) == "string" then FishingCreatures.ResolveId(entry.creatureId) else nil
		local petId = entry.id
		if creatureId and typeof(petId) == "string" and petId ~= "" then
			table.insert(rows, {
				id = creatureId,
				petId = petId,
				rate = FishingCreatures.MoneyPerSecond(creatureId),
			})
		end
	end
	table.sort(rows, function(a, b)
		if a.rate ~= b.rate then
			return a.rate > b.rate
		end
		return (a.petId or "") < (b.petId or "")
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

function Local.FitCanvas()
	local height = list.AbsoluteContentSize.Y
	local nextSize = UDim2.fromOffset(0, height)
	if scrolling.CanvasSize ~= nextSize then
		scrolling.CanvasSize = nextSize
	end
end

function Local.ClearCards(frame: Frame)
	for _, child in frame:GetChildren() do
		if child.Name == "Animal" and child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

function Local.SetConfirm(card: Frame, on: boolean)
	local actions = Local.Find(card, "Actions")
	local buttons = actions and Local.Find(actions, "ButtonsFrame")
	local sell = actions and Local.Find(actions, "SellFrame")
	if buttons and buttons:IsA("GuiObject") then
		buttons.Visible = not on
	end
	if sell and sell:IsA("GuiObject") then
		sell.Visible = on
	end
end

function Local.PaintCard(card: Frame, row: Row, placed: boolean)
	-- row.id may be a variant key ("FrostWalrus|Diamond|Big"): FishingCreatures resolves the base.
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

	local actions = Local.Find(card, "Actions")
	local sellFrame = actions and Local.Find(actions, "SellFrame")
	local offer = sellFrame and Local.Find(sellFrame, "Offer")
	local price = offer and Local.Label(offer, "Price")
	if price then
		price.Text = Local.FormatCash(FishingCreatures.SellPrice(row.id) * GlobalEffects.GetMultiplier("Cash"))
	end
	Local.SetConfirm(card, false)

	local buttons = actions and Local.Find(actions, "ButtonsFrame")
	local primary = buttons and (if placed then Local.Find(buttons, "PickUpButton") else Local.Find(buttons, "EquipButton"))
	local sellButton = buttons and Local.Find(buttons, "SellButton")
	local yes = sellFrame and Local.Find(sellFrame, "YesButton")
	local no = sellFrame and Local.Find(sellFrame, "NoButton")
	if primary and primary:IsA("GuiButton") then
		primary.Activated:Connect(function()
			if placed and row.petId then
				pickupRemote:FireServer(row.petId)
			else
				menuRemote:FireServer("Equip", row.id)
			end
		end)
	end
	if sellButton and sellButton:IsA("GuiButton") then
		sellButton.Activated:Connect(function()
			Local.SetConfirm(card, true)
		end)
	end
	if no and no:IsA("GuiButton") then
		no.Activated:Connect(function()
			Local.SetConfirm(card, false)
		end)
	end
	if yes and yes:IsA("GuiButton") then
		yes.Activated:Connect(function()
			MoneyFly.ExpectFrom(yes)
			if placed and row.petId then
				menuRemote:FireServer("SellPlaced", row.petId)
			else
				sellRemote:FireServer("One", row.id)
			end
		end)
	end
end

function Local.Fill(frame: Frame, template: Frame, rows: { Row }, placed: boolean)
	Local.ClearCards(frame)
	for index, row in rows do
		local card = template:Clone()
		card.LayoutOrder = index
		card.Visible = true
		Local.PaintCard(card, row, placed)
		card.Parent = frame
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
	local function scan(frame: Frame)
		for _, card in frame:GetChildren() do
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
	scan(plotList)
	scan(backpackList)
end

function Local.Rebuild()
	if not open then
		return
	end
	table.clear(mounted)
	local backpack = Local.BackpackRows()
	local placed = Local.PlotRows()
	local cap = PlotsConfig.PetCap(Local.Tier())
	headerCapacity.Text = `{#placed}/{cap}`
	plotCapacity.Text = `{#placed}/{cap}`
	backpackCapacity.Text = tostring(#backpack)
	Local.Fill(plotList, plotTemplate, placed, true)
	Local.Fill(backpackList, backpackTemplate, backpack, false)
	task.defer(function()
		Local.FitCanvas()
		Local.SyncPreviews()
		-- The row heights come from aspect ratios, which settle a frame after the cards exist.
		task.defer(Local.SyncPreviews)
	end)
end

function Local.QueueRebuild()
	if rebuildQueued then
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
	hudHold:Hide(mainGui, plotFrame, { keepBadges = true, hideSettingsIcon = true })
end

function Local.RestoreChrome()
	hudHold:Restore()
end

function Local.SuppressOtherGuis()
	local playerGui = mainGui.Parent
	if not playerGui then
		return
	end
	for _, child in playerGui:GetChildren() do
		if child:IsA("ScreenGui") and child ~= mainGui and child.Name ~= "BackpackGui" and not MenuMovement.KeepScreenGui(child) then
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

function Local.SetOpen(on: boolean)
	if open == on or (on and MainGuiLayout.IsTraining()) then
		return
	end
	if on then
		if MainGuiLayout.IsBoothMenuOpen(mainGui) then
			return
		end
		-- The Plot button can still be clicked while another menu slides the HUD away.
		MainGuiLayout.CloseMenus()
	end
	open = on
	if on then
		Local.HideChrome()
		Local.SuppressOtherGuis()
		BackpackGate.Hide("Plot")
		scrolling.CanvasPosition = Vector2.zero
		plotFrame.Visible = true
		Local.Rebuild()
		MenuMovement.Enable(mainGui)
	else
		plotFrame.Visible = false
		Local.RestoreChrome()
		Local.RestoreOtherGuis()
		MenuMovement.Restore()
		BackpackGate.Show("Plot")
	end
end

function Local.PointerOverList(): boolean
	if not plotFrame.Visible then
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
	Local.SetOpen(false)
end)

function Shared.OnStart()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = playerGui:WaitForChild("MainGui")
	if not gui:IsA("ScreenGui") then
		return
	end
	mainGui = gui
	mainGui.ResetOnSpawn = false

	local plot = MainGuiLayout.Menu(mainGui, "PlotFrame")
	local panel = plot and Local.Find(plot, "Frame")
	local header = panel and Local.Find(panel, "Header")
	local container = panel and Local.Find(panel, "Container")
	local animals = container and Local.Find(container, "Animals")
	local footer = container and Local.Find(container, "Footer")
	local backpack = animals and Local.Find(animals, "Backpack")
	local plotSection = animals and Local.Find(animals, "Plot")
	local closeButton = header and Local.Find(header, "CloseButton")
	local capacity = header and Local.Find(header, "CapacityFrame")
	local plotButton = MainGuiLayout.Button(mainGui, "PlotButton")
	local equipBest = footer and Local.Find(footer, "PickUpButton")

	local backpackAnimals = backpack and Local.Find(backpack, "Animals")
	local plotAnimals = plotSection and Local.Find(plotSection, "Animals")
	local backpackCard = backpackAnimals and backpackAnimals:FindFirstChild("Animal")
	local plotCard = plotAnimals and plotAnimals:FindFirstChild("Animal")
	local backpackHeader = backpack and Local.Find(backpack, "Frame")
	local plotHeader = plotSection and Local.Find(plotSection, "Frame")
	local layout = animals and animals:FindFirstChildOfClass("UIListLayout")

	if not (
		plot and plot:IsA("Frame")
		and animals and animals:IsA("ScrollingFrame")
		and layout and layout:IsA("UIListLayout")
		and backpackAnimals and backpackAnimals:IsA("Frame")
		and plotAnimals and plotAnimals:IsA("Frame")
		and backpackCard and backpackCard:IsA("Frame")
		and plotCard and plotCard:IsA("Frame")
		and closeButton and closeButton:IsA("GuiButton")
		and plotButton and plotButton:IsA("GuiButton")
		and equipBest and equipBest:IsA("GuiButton")
	) then
		warn("[PlotFrame] MainGui is missing the plot layout")
		return
	end

	local headerLabel = capacity and Local.Label(capacity, "Label")
	local backpackLabel = backpackHeader and Local.Label(backpackHeader, "Capacity")
	local plotLabel = plotHeader and Local.Label(plotHeader, "Capacity")
	if not (headerLabel and backpackLabel and plotLabel) then
		warn("[PlotFrame] MainGui is missing the plot capacities")
		return
	end

	plotFrame = plot
	scrolling = animals
	list = layout
	backpackList = backpackAnimals
	plotList = plotAnimals
	headerCapacity = headerLabel
	backpackCapacity = backpackLabel
	plotCapacity = plotLabel

	backpackTemplate = backpackCard:Clone()
	plotTemplate = plotCard:Clone()
	backpackTemplate.Parent = nil
	plotTemplate.Parent = nil
	Local.ClearCards(backpackList)
	Local.ClearCards(plotList)

	local sync = scrolling:FindFirstChild("CanvasSync")
	if sync then
		sync:Destroy()
	end

	scrolling.AutomaticCanvasSize = Enum.AutomaticSize.None
	scrolling.ScrollingEnabled = true
	plotFrame.Visible = false
	MenuMovement.Watch(plotFrame)

	list:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(Local.FitCanvas)
	scrolling:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		task.defer(function()
			Local.FitCanvas()
			Local.SyncPreviews()
		end)
	end)
	scrolling:GetPropertyChangedSignal("CanvasPosition"):Connect(Local.SyncPreviews)

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	menuRemote = remotes:WaitForChild("PlotMenu") :: RemoteEvent
	sellRemote = remotes:WaitForChild("SellAnimals") :: RemoteEvent
	pickupRemote = remotes:WaitForChild("PickupPlotPet") :: RemoteEvent

	plotButton.Activated:Connect(function()
		if not open and not TutorialGate.Check("PlotMenu") then
			return
		end
		Local.SetOpen(not open)
	end)
	closeButton.Activated:Connect(function()
		Local.SetOpen(false)
	end)
	equipBest.Activated:Connect(function()
		if open then
			menuRemote:FireServer("EquipBest")
		end
	end)

	Data.client.inventory.Changed(Local.QueueRebuild)
	Data.client.plotPets.Changed(Local.QueueRebuild)
	Data.client.plotTier.Changed(Local.QueueRebuild)
	player:GetAttributeChangedSignal(DOUBLE_CASH_ATTRIBUTE):Connect(Local.QueueRebuild)
	ReplicatedStorage:GetAttributeChangedSignal(GlobalEffects.Attribute("Cash")):Connect(Local.QueueRebuild)

	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.MouseWheel or not Local.PointerOverList() then
			return
		end
		local limit = math.max(0, scrolling.AbsoluteCanvasSize.Y - scrolling.AbsoluteWindowSize.Y)
		local step = math.max(48, scrolling.AbsoluteWindowSize.Y * 0.18)
		local nextY = math.clamp(scrolling.CanvasPosition.Y - input.Position.Z * step, 0, limit)
		scrolling.CanvasPosition = Vector2.new(0, nextY)
	end)

	-- Other menus turn their own frames back on from Heartbeat. Forcing them off after that,
	-- before the frame is drawn, keeps them hidden without a flicker.
	RunService.RenderStepped:Connect(function()
		if open then
			Local.HideChrome()
			Local.SuppressOtherGuis()
			MenuMovement.Enable(mainGui)
		end
	end)
end

return Shared
