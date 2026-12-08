--[[
	Index (client)
	The animal index on MainGui. The Index button opens it and the header X closes it.
	While it is open, every other HUD is hidden except the stats, and the stats hide their
	gear icon and multiplier badges. The player can still walk. Touch controls stay up.

	Each stage lists a fixed roster from Configs.Creatures, in the order below.
	A caught animal shows its name; one you have never caught shows "???".
	Each card and the selected animal panel show a thumbnail. A locked animal is drawn
	as a silhouette so its colours stay hidden.
	The first animal starts selected. Clicking a card selects that one.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Rarities = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Rarities"))
local Creatures = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Creatures"))
local CreatureThumbnails = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("CreatureThumbnails"))
local BackpackGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("BackpackGate"))
local MenuMovement = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MenuMovement"))
local MainGuiLayout = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MainGuiLayout"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local STAGES = {
	{
		Stage = 1,
		Title = "Fishing Pond",
		Container = "rbxassetid://134671052467717",
		Icon = "rbxassetid://123031375346311",
		Animals = {
			"Tadpole",
			"Lilyfin",
			"PebblebackSnail",
			"StreamSkipper",
			"PondCrystalAxolotl",
			"LotusKoi",
			"Mudbristle",
			"ElderMossback",
		},
	},
	{
		Stage = 2,
		Title = "River Valley",
		Container = "rbxassetid://92345387111817",
		Icon = "rbxassetid://100304497685010",
		Animals = {
			"Ripplefin",
			"RockjawCrayfish",
			"WaterfallOtter",
			"RiverCapybara",
			"PondWaterSnake",
			"RiverCrocodile",
			"GiantRiverRay",
			"RiverBehemoth",
		},
	},
	{
		Stage = 3,
		Title = "Tropical Ocean",
		Container = "rbxassetid://106735870452045",
		Icon = "rbxassetid://128705782303536",
		Animals = {
			"PineapplePuffer",
			"CoconutCrab",
			"RainbowSeahorse",
			"Shellserpent",
			"TikiSquid",
			"ClamshellMimic",
			"Parrotwing",
			"HibiscusDragon",
		},
	},
	{
		Stage = 4,
		Title = "Coral Reef",
		Container = "rbxassetid://84701283542084",
		Icon = "rbxassetid://79730109502443",
		Animals = {
			"EchoConch",
			"BarnacleBiter",
			"CoralSentinel",
			"CoralLanterkin",
			"LuminreefWisp",
			"StarcoralPegasus",
			"CoralChimera",
			"AbyssalCorallisk",
		},
	},
	{
		Stage = 5,
		Title = "Murky Swamp",
		Container = "rbxassetid://126631893796172",
		Icon = "rbxassetid://88425821841648",
		Animals = {
			"AlgaeSlime",
			"MushroomToad",
			"MossBeetle",
			"BogSnapper",
			"BogWraith",
			"MireBloom",
			"LanternSlug",
			"BogGolem",
		},
	},
	{
		Stage = 6,
		Title = "Frozen Tundra",
		Container = "rbxassetid://115198905096505",
		Icon = "rbxassetid://133934421977990",
		Animals = {
			"FrostSeal",
			"FrostCrab",
			"FrostWalrus",
			"FrostRay",
			"FrostNarwhal",
			"FrostMammoth",
			"FrostGolem",
			"FrostWhale",
		},
	},
	{
		Stage = 7,
		Title = "Volcanic Waters",
		Container = "rbxassetid://101098342569157",
		Icon = "rbxassetid://105138390534934",
		Animals = {
			"Pyrogel",
			"MagmaCoil",
			"EmberMoth",
			"MagmaCrawler",
			"LivingVolcano",
			"Magmasaur",
			"MagmaSerpent",
			"MagmaDrake",
		},
	},
	{
		Stage = 8,
		Title = "Prehistoric World",
		Container = "rbxassetid://84151960368639",
		Icon = "rbxassetid://92708420759194",
		Animals = {
			"CrestfinSaurus",
			"PlateFinSaur",
			"FrillHornSaur",
			"ClubtailSaur",
			"SpinebackSaur",
			"LongneckPlesio",
			"CrestwingPtero",
			"SailjawSpino",
		},
	},
	{
		Stage = 9,
		Title = "Ancient Atlantis",
		Container = "rbxassetid://97321719286671",
		Icon = "rbxassetid://134672769123087",
		Animals = {
			"RuinbackCrab",
			"RuneShark",
			"KrakenAnchor",
			"RuinwingManta",
			"CitadelOrb",
			"PlumeSerpent",
			"TempleTurtle",
			"AtlanteanGuardian",
		},
	},
	{
		Stage = 10,
		Title = "The Abyss",
		Container = "rbxassetid://139710891172461",
		Icon = "rbxassetid://71688500296380",
		Animals = {
			"AbyssAngler",
			"MimicChest",
			"IronNautilus",
			"VoidCubeMaw",
			"VoidMoth",
			"VoidScorpion",
			"HaloSentinel",
			"KrakenLord",
		},
	},
	{
		Stage = 11,
		Title = "Lunar Lagoon",
		Container = "rbxassetid://95388265230315",
		Icon = "rbxassetid://123681222470309",
		Animals = {
			"MoonRabbitSeal",
			"AstroGuppy",
			"MoonCrab",
			"CrescentEel",
			"RocketShark",
			"OrbitJelly",
			"MoonDragon",
			"LunarWhale",
		},
	},
	{
		Stage = 12,
		Title = "Future Falls",
		Container = "rbxassetid://110887720739546",
		Icon = "rbxassetid://115124515278234",
		Animals = {
			"ByteBass",
			"CyberWolf",
			"MechScorpion",
			"DronePhoenix",
			"MechaOctopus",
			"RoboTitan",
			"MechaRex",
			"CyberDragon",
		},
	},
	-- Stages 13-15 (2026-12-08): PLACEHOLDER banner/icon art borrowed from Frozen Tundra, Tropical
	-- Ocean and Coral Reef until their own Container / Icon images are made.
	{
		Stage = 13,
		Title = "Viking Fjords",
		Container = "rbxassetid://115198905096505",
		Icon = "rbxassetid://133934421977990",
		Animals = {
			"HornedPuffin",
			"SkogLynx",
			"RuneRaven",
			"Ratatoskr",
			"ThunderGoat",
			"GoldenBoar",
			"YggdrasilStag",
			"Fenrir",
		},
	},
	{
		Stage = 14,
		Title = "Pirates Paradise",
		Container = "rbxassetid://106735870452045",
		Icon = "rbxassetid://128705782303536",
		Animals = {
			"BilgeRat",
			"PlunderPelican",
			"CutlassLobster",
			"BuccaneerLionfish",
			"SeaDog",
			"DoubloonSunfish",
			"Megalodon",
			"PowderKong",
		},
	},
	{
		Stage = 15,
		Title = "Samurai Springs",
		Container = "rbxassetid://84701283542084",
		Icon = "rbxassetid://79730109502443",
		Animals = {
			"Tanuki",
			"SnowMonkey",
			"Kitsune",
			"SacredCrane",
			"Baku",
			"Komainu",
			"Byakko",
			"Orochi",
		},
	},
}

-- Index display overrides for creatures whose catalog rarity is used by gameplay.
local INDEX_RARITY_BY_ID = {
	-- Murky Swamp
	MushroomToad = "Rare",
	BogSnapper = "Epic",
	MireBloom = "Legendary",
	BogGolem = "Mythic",
	-- Frozen Tundra
	FrostSeal = "Rare",
	FrostWalrus = "Epic",
	FrostNarwhal = "Legendary",
	FrostGolem = "Mythic",
	-- Volcanic Waters
	MagmaCoil = "Epic",
	MagmaCrawler = "Legendary",
	Magmasaur = "Mythic",
	MagmaDrake = "Secret",
	-- Prehistoric World
	CrestfinSaurus = "Epic",
	FrillHornSaur = "Legendary",
	SpinebackSaur = "Mythic",
	CrestwingPtero = "Secret",
	-- Ancient Atlantis
	RuneShark = "Legendary",
	RuinwingManta = "Mythic",
	PlumeSerpent = "Secret",
	AtlanteanGuardian = "Divine",
	-- The Abyss
	AbyssAngler = "Legendary",
	IronNautilus = "Mythic",
	VoidMoth = "Secret",
	HaloSentinel = "Divine",
	-- Lunar Lagoon
	AstroGuppy = "Mythic",
	CrescentEel = "Secret",
	OrbitJelly = "Divine",
	LunarWhale = "Celestial",
	-- Future Falls
	ByteBass = "Mythic",
	MechScorpion = "Secret",
	MechaOctopus = "Divine",
	MechaRex = "Celestial",
	-- Viking Fjords
	SkogLynx = "Secret",
	Ratatoskr = "Divine",
	GoldenBoar = "Celestial",
	Fenrir = "Cosmic",
	-- Pirates Paradise
	BilgeRat = "Secret",
	CutlassLobster = "Divine",
	SeaDog = "Celestial",
	-- Samurai Springs
	Kitsune = "Celestial",
	Baku = "Eternal",
	Byakko = "Cosmic",
	Orochi = "Supreme",
}


type Slot = {
	id: string,
	displayName: string,
	rarity: string,
	button: ImageButton,
	nameLabel: TextLabel,
	thumbnail: ImageLabel?,
	thumbnailSheet: string,
	thumbnailOffset: Vector2,
}

type StageUi = {
	frame: Frame,
	artLoaded: boolean,
	banner: ImageLabel?,
	icon: ImageLabel?,
	bannerImage: string,
	iconImage: string,
	completion: TextLabel,
	countLabel: TextLabel,
	fill: Frame,
	slots: { Slot },
}

-- Pixel layout of FishingPondStage before it was converted to scale. Stage width is the
-- scrolling frame's width; scrollH is that frame's height, which scale is relative to.
local DESIGN = {
	stageW = 868,
	scrollH = 495,
	bannerW = 212,
	animalsX = 224,
	animalsW = 644,
	cellW = 152,
	cellH = 156,
	pad = 12,
	columns = 4,
	barH = 66,
	barGap = 12,
	completionInset = 75, -- banner bottom up to the top of the "(75%)" label
}

-- The selection ring is drawn outside the card. The first row sits on the top of the
-- scrolling frame and the last column sits on its right edge, so the ring needs clear
-- space past its thickness or the frame clips it.
local SELECTED_THICKNESS = 4
local RING_OUTSET = SELECTED_THICKNESS + 2

local open = false
local stages: { StageUi } = {}
local selected: Slot? = nil
local selectedStroke: UIStroke? = nil

local mainGui: ScreenGui
local hudHold = MainGuiLayout.NewHudHold() -- the HUD hidden while the menu is open
local indexFrame: Frame
local scrolling: ScrollingFrame
local list: UIListLayout? = nil
-- Authored gap is a scale of the scrolling frame. On a ScrollingFrame that scale follows
-- the canvas, so the space between stages grows with the list. It is reapplied as the
-- same fraction of the live window.
local stagePadScale = 0
local selectedImage: ImageLabel
local selectedThumbnail: ImageLabel? = nil
local selectedName: TextLabel
local selectedRarity: TextLabel
local overallFill: Frame
local overallLabel: TextLabel

-- ScreenGui -> whether it was enabled before the index opened. BackpackGui is left to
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

-- Card frame per rarity (Configs.Rarities).
function Local.Card(rarity: string): string
	return Rarities.Card(rarity)
end

function Local.IsUnlocked(id: string): boolean
	return Data.client.index[id]() == true
end

function Local.UpdateThumbnails()
	if not open then
		return
	end
	local top = scrolling.AbsolutePosition.Y
	local window = scrolling.AbsoluteWindowSize.Y
	if window <= 0 then
		return
	end
	-- Request the next screen of thumbnails while the player is still scrolling.
	local bottom = top + 2 * window
	for _, stage in stages do
		local frame = stage.frame
		local y = frame.AbsolutePosition.Y
		if y < bottom and y + frame.AbsoluteSize.Y > top then
			if not stage.artLoaded then
				stage.artLoaded = true
				if stage.banner then
					stage.banner.Image = stage.bannerImage
				end
				if stage.icon then
					stage.icon.Image = stage.iconImage
				end
			end
			for _, slot in stage.slots do
				if slot.thumbnail and not slot.thumbnail.IsLoaded then
					CreatureThumbnails.SetImage(slot.thumbnail, slot.thumbnailSheet)
				end
			end
		end
	end
end

function Local.Percent(part: number, whole: number): number
	if whole <= 0 then
		return 0
	end
	return math.floor(part / whole * 100 + 0.5)
end

function Local.Ratio(part: number, whole: number): number
	if whole <= 0 then
		return 0
	end
	return math.clamp(part / whole, 0, 1)
end

-- Animals of one stage, in the roster order for that stage.
function Local.Entries(info): { any }
	local list = {}
	local animals = info.Animals
	if typeof(animals) ~= "table" then
		return list
	end
	for _, id in animals do
		local entry = Creatures.Get(id)
		if entry then
			table.insert(list, entry)
		end
	end
	return list
end

function Local.SetAspect(parent: Instance, ratio: number)
	local aspect = parent:FindFirstChildOfClass("UIAspectRatioConstraint")
	if aspect then
		aspect.AspectRatio = ratio
	end
end

-- Grows a stage to fit `count` cards. Sizes stay in scale, and the aspect ratios that
-- drive the layout are updated with them, so a third row doesn't squash the cards.
function Local.FitStage(stage: Frame, count: number)
	local rows = math.max(1, math.ceil(count / DESIGN.columns))
	local animalsH = rows * DESIGN.cellH + math.max(0, rows - 1) * DESIGN.pad
	local stageH = animalsH + DESIGN.barGap + DESIGN.barH

	stage.Size = UDim2.fromScale(1, stageH / DESIGN.scrollH)
	Local.SetAspect(stage, DESIGN.stageW / stageH)

	local banner = Local.Find(stage, "Stage")
	if banner and banner:IsA("GuiObject") then
		banner.Size = UDim2.fromScale(DESIGN.bannerW / DESIGN.stageW, 1)
		Local.SetAspect(banner, DESIGN.bannerW / stageH)
		local completion = Local.Label(banner, "Completion")
		if completion then
			completion.Position = UDim2.new(0.5, 0, 1 - DESIGN.completionInset / stageH, 0)
		end
	end

	local animals = Local.Find(stage, "Animals")
	if animals and animals:IsA("GuiObject") then
		animals.Size = UDim2.fromScale(DESIGN.animalsW / DESIGN.stageW, animalsH / stageH)
		Local.SetAspect(animals, DESIGN.animalsW / animalsH)
		local grid = animals:FindFirstChildOfClass("UIGridLayout")
		if grid then
			grid.CellSize = UDim2.fromScale(DESIGN.cellW / DESIGN.animalsW, DESIGN.cellH / animalsH)
			grid.CellPadding = UDim2.fromScale(DESIGN.pad / DESIGN.animalsW, DESIGN.pad / animalsH)
			grid.FillDirectionMaxCells = DESIGN.columns
			grid.SortOrder = Enum.SortOrder.LayoutOrder
		end
	end

	local bar = Local.Find(stage, "ProgressBar")
	if bar and bar:IsA("GuiObject") then
		bar.Position = UDim2.fromScale(DESIGN.animalsX / DESIGN.stageW, (animalsH + DESIGN.barGap) / stageH)
		bar.Size = UDim2.fromScale(DESIGN.animalsW / DESIGN.stageW, DESIGN.barH / stageH)
	end
end

function Local.FitCanvas()
	local layout = list
	if not layout then
		return
	end
	local window = scrolling.AbsoluteWindowSize.Y
	if window > 0 and stagePadScale > 0 then
		local gap = math.round(stagePadScale * window)
		local padding = UDim.new(0, gap)
		if layout.Padding ~= padding then
			layout.Padding = padding
		end
	end
	-- Width follows the window, never the content: the stages are scale-sized against the
	-- canvas, so a content-based width fed itself and never shrank on small screens.
	local windowX = scrolling.AbsoluteWindowSize.X
	if windowX <= 0 then
		return
	end
	local nextSize = UDim2.fromOffset(windowX, layout.AbsoluteContentSize.Y + RING_OUTSET)
	if scrolling.CanvasSize ~= nextSize then
		scrolling.CanvasSize = nextSize
	end
end

function Local.PaintSelected()
	local slot = selected
	if not slot then
		selectedName.Text = "???"
		selectedRarity.Text = ""
		selectedImage.Image = Local.Card("Common")
		selectedImage.ImageColor3 = Rarities.Tint("Common")
		if selectedThumbnail then
			CreatureThumbnails.SetImage(selectedThumbnail, "")
		end
		return
	end
	local unlocked = Local.IsUnlocked(slot.id)
	selectedName.Text = if unlocked then slot.displayName else "???"
	selectedRarity.Text = slot.rarity
	selectedName.TextColor3 = Rarities.Color(slot.rarity)
	selectedImage.Image = Local.Card(slot.rarity)
	-- rarities with no card art of their own (Eternal and up) wear the Common card tinted
	selectedImage.ImageColor3 = Rarities.Tint(slot.rarity)
	if selectedThumbnail then
		selectedThumbnail.ImageRectOffset = slot.thumbnailOffset
		selectedThumbnail.ImageColor3 = if unlocked then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
		if open then
			CreatureThumbnails.SetImage(selectedThumbnail, slot.thumbnailSheet)
		end
	end
end

function Local.Select(slot: Slot)
	selected = slot
	if not selectedStroke then
		local stroke = Instance.new("UIStroke")
		stroke.Name = "Selected"
		stroke.Color = Color3.new(1, 1, 1)
		stroke.Thickness = SELECTED_THICKNESS
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		selectedStroke = stroke
	end
	selectedStroke.Parent = slot.button
	Local.PaintSelected()
end

function Local.Refresh()
	local total, unlocked = 0, 0
	for _, stage in stages do
		local stageUnlocked = 0
		for _, slot in stage.slots do
			total += 1
			local on = Local.IsUnlocked(slot.id)
			slot.nameLabel.Text = if on then slot.displayName else "???"
			if slot.thumbnail then
				slot.thumbnail.ImageColor3 = if on then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
			end
			if on then
				unlocked += 1
				stageUnlocked += 1
			end
		end
		local count = #stage.slots
		stage.completion.Text = `({Local.Percent(stageUnlocked, count)}%)`
		stage.countLabel.Text = `{stageUnlocked}/{count}`
		stage.fill.Size = UDim2.fromScale(Local.Ratio(stageUnlocked, count), 1)
	end
	overallLabel.Text = `Unlocked: {unlocked}/{total}`
	overallFill.Size = UDim2.fromScale(Local.Ratio(unlocked, total), 1)
	if selected then
		Local.PaintSelected()
	end
end

function Local.BuildStage(stage: Frame, info, order: number, buttonTemplate: ImageButton): StageUi?
	stage.Name = info.Title
	stage.LayoutOrder = order
	stage.Visible = true

	local banner = Local.Find(stage, "Stage")
	if banner and banner:IsA("ImageLabel") then
		banner.Image = ""
	end
	local icon = Local.Find(banner, "Icon")
	if icon and icon:IsA("ImageLabel") then
		icon.Image = ""
	end
	local title = Local.Label(banner, "Name")
	if title then
		-- One word per line ("The\nAbyss"), scaled to fit, capped so
		-- names don't balloon.
		title.Text = (string.gsub(info.Title, " ", "\n"))
		title.TextWrapped = true
		title.TextScaled = true
		local cap = title:FindFirstChildOfClass("UITextSizeConstraint")
			or Instance.new("UITextSizeConstraint")
		cap.MaxTextSize = 20
		cap.MinTextSize = 10
		cap.Parent = title
		-- Two-line box: fills the gap above the icon (the template's 3.92
		-- aspect only fits one line, which shrank the text).
		title.Position = UDim2.fromScale(0.5, 0.03)
		title.Size = UDim2.fromScale(title.Size.X.Scale, 0.22)
		title.LineHeight = 0.85
		local aspect = title:FindFirstChildOfClass("UIAspectRatioConstraint")
		if aspect then
			aspect.AspectRatio = 2.2
		end
	end
	local completion = Local.Label(banner, "Completion")
	local animals = Local.Find(stage, "Animals")
	local bar = Local.Find(stage, "ProgressBar")
	local container = Local.Find(bar, "ProgressBarContainer")
	local fill = Local.Find(container, "Progress")
	local countLabel = Local.Label(container, "Name")
	if not (animals and completion and fill and fill:IsA("Frame") and countLabel) then
		return nil
	end

	for _, child in animals:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end

	local entries = Local.Entries(info)
	Local.FitStage(stage, #entries)

	local slots: { Slot } = {}
	for index, entry in entries do
		local rarity = Rarities.Get(INDEX_RARITY_BY_ID[entry.Id] or entry.Rarity).Id
		local button = buttonTemplate:Clone()
		button.Name = entry.Id
		button.LayoutOrder = index
		button.Image = Local.Card(rarity)
		button.ImageColor3 = Rarities.Tint(rarity)
		button.Parent = animals
		button:SetAttribute("CreatureId", entry.Id)
		local nameLabel = Local.Label(button, "Name")
		local rarityLabel = Local.Label(button, "Rarity")
		if not nameLabel then
			button:Destroy()
			continue
		end
		if rarityLabel then
			rarityLabel.Text = rarity
		end
		nameLabel.TextColor3 = Rarities.Color(rarity)
		local displayName = if typeof(entry.DisplayName) == "string" and entry.DisplayName ~= ""
			then entry.DisplayName
			else entry.Id
		local thumbnail = CreatureThumbnails.ReplaceViewport(button)
		local sprite = CreatureThumbnails.Get(entry.Id)
		local offset = if sprite then sprite.offset else Vector2.zero
		if thumbnail then
			thumbnail.ImageRectOffset = offset
		end
		local slot: Slot = {
			id = entry.Id,
			displayName = displayName,
			rarity = rarity,
			button = button,
			nameLabel = nameLabel,
			thumbnail = thumbnail,
			thumbnailSheet = if sprite then sprite.image else "",
			thumbnailOffset = offset,
		}
		button.Activated:Connect(function()
			Local.Select(slot)
		end)
		table.insert(slots, slot)
	end

	return {
		frame = stage,
		artLoaded = false,
		banner = if banner and banner:IsA("ImageLabel") then banner else nil,
		icon = if icon and icon:IsA("ImageLabel") then icon else nil,
		bannerImage = info.Container,
		iconImage = info.Icon,
		completion = completion,
		countLabel = countLabel,
		fill = fill :: Frame,
		slots = slots,
	}
end

-- Hides the HUD around the open menu (Scripts/MainGuiLayout); the stats stay up.
function Local.HideChrome()
	hudHold:Hide(mainGui, indexFrame)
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

function Local.SetOpen(on: boolean)
	if open == on or (on and (MainGuiLayout.IsTraining() or MainGuiLayout.IsBoothMenuOpen(mainGui))) then
		return
	end
	if on then
		MainGuiLayout.CloseMenus()
	end
	open = on
	if on then
		Local.HideChrome()
		Local.SuppressOtherGuis()
		MenuMovement.Enable(mainGui)
		BackpackGate.Hide("Index")
		scrolling.CanvasPosition = Vector2.zero
		indexFrame.Visible = true
		Local.PaintSelected()
		task.defer(function()
			Local.FitCanvas()
			Local.UpdateThumbnails()
		end)
	else
		indexFrame.Visible = false
		Local.RestoreChrome()
		Local.RestoreOtherGuis()
		MenuMovement.Restore()
		BackpackGate.Show("Index")
	end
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

	local index = MainGuiLayout.Menu(mainGui, "IndexFrame")
	local panel = Local.Find(index, "Frame")
	local header = Local.Find(panel, "Header")
	local container = Local.Find(panel, "Container")
	local selectedFrame = Local.Find(container, "SelectedAnimalFrame")
	local progress = Local.Find(container, "IndexProgressBar")
	local progressContainer = Local.Find(progress, "ProgressBarContainer")
	local listFrame = Local.Find(container, "IndexFrame")
	local scroll = Local.Find(listFrame, "ScrollingFrame")
	local template = Local.Find(scroll, "FishingPondStage")
	local closeButton = Local.Find(header, "CloseButton")
	local indexButton = MainGuiLayout.Button(mainGui, "IndexButton")
	if
		not (
			index
			and index:IsA("Frame")
			and scroll
			and scroll:IsA("ScrollingFrame")
			and template
			and template:IsA("Frame")
			and closeButton
			and closeButton:IsA("GuiButton")
			and indexButton
			and indexButton:IsA("GuiButton")
			and selectedFrame
		)
	then
		warn("[Index] MainGui is missing the index layout")
		return
	end

	indexFrame = index
	scrolling = scroll
	indexFrame.Visible = false
	MenuMovement.Watch(indexFrame)

	local image = Local.Find(selectedFrame, "ImageLabel")
	local nameLabel = Local.Label(selectedFrame, "Name")
	local rarityLabel = Local.Label(selectedFrame, "Completion")
	local fill = Local.Find(progressContainer, "Progress")
	local overall = Local.Label(progressContainer, "Name")
	local buttonTemplate = template:FindFirstChildWhichIsA("ImageButton", true)
	if
		not (
			image
			and image:IsA("ImageLabel")
			and nameLabel
			and rarityLabel
			and fill
			and fill:IsA("Frame")
			and overall
			and buttonTemplate
		)
	then
		warn("[Index] MainGui is missing the index cards")
		return
	end
	selectedImage = image
	selectedThumbnail = CreatureThumbnails.ReplaceViewport(image)
	selectedName = nameLabel
	selectedRarity = rarityLabel
	overallFill = fill
	overallLabel = overall

	local cardTemplate = buttonTemplate:Clone()
	for order, info in STAGES do
		local stage = template:Clone()
		local built = Local.BuildStage(stage, info, order, cardTemplate)
		if built then
			stage.Parent = scrolling
			table.insert(stages, built)
		else
			stage:Destroy()
		end
	end
	template:Destroy()
	cardTemplate:Destroy()

	scrolling.AutomaticCanvasSize = Enum.AutomaticSize.None
	scrolling.ScrollingEnabled = true
	local ringPad = scrolling:FindFirstChild("RingPad")
	if not (ringPad and ringPad:IsA("UIPadding")) then
		if ringPad then
			ringPad:Destroy()
		end
		ringPad = Instance.new("UIPadding")
		ringPad.Name = "RingPad"
		ringPad.Parent = scrolling
	end
	ringPad.PaddingTop = UDim.new(0, RING_OUTSET)
	ringPad.PaddingRight = UDim.new(0, RING_OUTSET)
	-- Aspect ratios make AutomaticCanvasSize stop short of the last stage, and a scale
	-- padding follows that canvas. The gap is the authored fraction of the window instead.
	local layout = scrolling:FindFirstChildOfClass("UIListLayout")
	if layout then
		list = layout
		if layout.Padding.Scale > 0 then
			stagePadScale = layout.Padding.Scale
		end
		layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(Local.FitCanvas)
	end
	scrolling:GetPropertyChangedSignal("CanvasPosition"):Connect(Local.UpdateThumbnails)
	scrolling:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(function()
		task.defer(function()
			Local.FitCanvas()
			Local.UpdateThumbnails()
		end)
	end)
	task.defer(Local.FitCanvas)

	Local.Refresh()
	local first = stages[1] and stages[1].slots[1]
	if first then
		Local.Select(first)
	end

	indexButton.Activated:Connect(function()
		if not TutorialGate.Check("Index") then
			return
		end
		Local.SetOpen(true)
	end)
	closeButton.Activated:Connect(function()
		Local.SetOpen(false)
	end)

	Data.client.index.Changed(function()
		Local.Refresh()
	end)

	-- Shops turn their own ScreenGui back on from Heartbeat. Forcing it off after that,
	-- before the frame is drawn, keeps them hidden without a flicker.
	RunService.RenderStepped:Connect(function()
		if open then
			Local.SuppressOtherGuis()
			MenuMovement.Enable(mainGui)
		end
	end)
end

return Shared
