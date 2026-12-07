local ContentProvider = game:GetService("ContentProvider")

local CreatureVariants = require(script.Parent.CreatureVariants)
local VariantLabels = require(script.Parent.VariantLabels)

local Shared = {}

-- The original and neutral-shaded sheets share a 4-by-4 grid and identical crops.
local THUMBNAIL_SHEETS = {
	{
		image = "rbxassetid://131484328206353",
		variantImage = "rbxassetid://127474121307023",
		animals = {
			"Tadpole", "Lilyfin", "PebblebackSnail", "StreamSkipper",
			"PondCrystalAxolotl", "LotusKoi", "Mudbristle", "ElderMossback",
			"Ripplefin", "RockjawCrayfish", "WaterfallOtter", "RiverCapybara",
			"PondWaterSnake", "RiverCrocodile", "GiantRiverRay", "RiverBehemoth",
		},
	},
	{
		image = "rbxassetid://118766891048065",
		variantImage = "rbxassetid://117919605827970",
		animals = {
			"PineapplePuffer", "CoconutCrab", "RainbowSeahorse", "Shellserpent",
			"TikiSquid", "ClamshellMimic", "Parrotwing", "HibiscusDragon",
			"EchoConch", "BarnacleBiter", "CoralSentinel", "CoralLanterkin",
			"LuminreefWisp", "StarcoralPegasus", "CoralChimera", "AbyssalCorallisk",
		},
	},
	{
		image = "rbxassetid://99121816863082",
		variantImage = "rbxassetid://113352054682298",
		animals = {
			"AlgaeSlime", "MushroomToad", "MossBeetle", "BogSnapper",
			"BogWraith", "MireBloom", "LanternSlug", "BogGolem",
			"FrostSeal", "FrostCrab", "FrostWalrus", "FrostRay",
			"FrostNarwhal", "FrostMammoth", "FrostGolem", "FrostWhale",
		},
	},
	{
		image = "rbxassetid://138684383648292",
		variantImage = "rbxassetid://80836798302437",
		animals = {
			"Pyrogel", "MagmaCoil", "EmberMoth", "MagmaCrawler",
			"LivingVolcano", "Magmasaur", "MagmaSerpent", "MagmaDrake",
			"CrestfinSaurus", "PlateFinSaur", "FrillHornSaur", "ClubtailSaur",
			"SpinebackSaur", "LongneckPlesio", "CrestwingPtero", "SailjawSpino",
		},
	},
	{
		image = "rbxassetid://121163027571653",
		variantImage = "rbxassetid://100100839192578",
		animals = {
			"RuinbackCrab", "RuneShark", "KrakenAnchor", "RuinwingManta",
			"CitadelOrb", "PlumeSerpent", "TempleTurtle", "AtlanteanGuardian",
			"AbyssAngler", "MimicChest", "IronNautilus", "VoidCubeMaw",
			"VoidMoth", "VoidScorpion", "HaloSentinel", "KrakenLord",
		},
	},
	{
		image = "rbxassetid://126887806817669",
		variantImage = "rbxassetid://114402116013563",
		animals = {
			"MoonRabbitSeal", "AstroGuppy", "MoonCrab", "CrescentEel",
			"RocketShark", "OrbitJelly", "MoonDragon", "LunarWhale",
			"ByteBass", "CyberWolf", "MechScorpion", "DronePhoenix",
			"MechaOctopus", "RoboTitan", "MechaRex", "CyberDragon",
		},
	},
}
local THUMBNAIL_SIZE = 256
local thumbnailsById: { [string]: { image: string, variantImage: string, offset: Vector2 } } = {}
for _, sheet in THUMBNAIL_SHEETS do
	for index, id in sheet.animals do
		local tile = index - 1
		thumbnailsById[id] = {
			image = sheet.image,
			variantImage = sheet.variantImage,
			offset = Vector2.new(tile % 4, math.floor(tile / 4)) * THUMBNAIL_SIZE,
		}
	end
end

type SheetRequest = {
	image: string,
	labels: { [ImageLabel]: boolean },
	pending: boolean,
	retryAt: number,
}

local sheets: { [string]: SheetRequest } = {}
local trackedLabels: { [ImageLabel]: boolean } = {}
local queue: { SheetRequest } = {}
local activeRequests = 0
local MAX_ACTIVE_REQUESTS = 2
local RETRY_DELAYS = { 0.5, 1.5 }

local function pumpQueue()
	while activeRequests < MAX_ACTIVE_REQUESTS and #queue > 0 do
		local request = table.remove(queue, 1)
		activeRequests += 1
		task.defer(function()
			local loaded = false
			for attempt = 1, #RETRY_DELAYS + 1 do
				-- Use the ImageLabel fetch path so the request loads the sheet as a UI texture.
				local preloadImage = Instance.new("ImageLabel")
				preloadImage.Image = request.image
				local ok = pcall(function()
					ContentProvider:PreloadAsync({ preloadImage }, function(_, status)
						loaded = status == Enum.AssetFetchStatus.Success
					end)
				end)
				preloadImage:Destroy()
				if ok and loaded then
					if attempt > 1 then
						for thumbnail in request.labels do
							if thumbnail.Image == request.image and not thumbnail.IsLoaded then
								thumbnail.Image = ""
								thumbnail.Image = request.image
							end
						end
					end
					break
				end
				loaded = false
				local retryDelay = RETRY_DELAYS[attempt]
				if retryDelay then
					task.wait(retryDelay)
				end
			end
			request.retryAt = if loaded then 0 else os.clock() + 8
			request.pending = false
			activeRequests -= 1
			pumpQueue()
		end)
	end
end

function Shared.SetImage(thumbnail: ImageLabel, image: string)
	local previousImage = thumbnail.Image
	local previous = sheets[previousImage]
	if previous and previousImage ~= image then
		previous.labels[thumbnail] = nil
	end
	if previousImage ~= image then
		thumbnail.Image = image
	end
	if image == "" or thumbnail.IsLoaded then
		return
	end

	local request = sheets[image]
	if not request then
		request = { image = image, labels = {}, pending = false, retryAt = 0 }
		sheets[image] = request
	end
	request.labels[thumbnail] = true
	if not trackedLabels[thumbnail] then
		trackedLabels[thumbnail] = true
		thumbnail.Destroying:Once(function()
			local current = sheets[thumbnail.Image]
			if current then
				current.labels[thumbnail] = nil
			end
			trackedLabels[thumbnail] = nil
		end)
	end
	if not request.pending and os.clock() >= request.retryAt
		and ContentProvider:GetAssetFetchStatus(image) ~= Enum.AssetFetchStatus.Success then
		request.pending = true
		table.insert(queue, request)
		pumpQueue()
	end
end

function Shared.Get(creatureId: string)
	return thumbnailsById[CreatureVariants.BaseOf(creatureId)]
end

function Shared.ReplaceViewport(parent: GuiObject, viewportName: string?): ImageLabel?
	local preview = parent:FindFirstChild(viewportName or "AnimalModel")
	if not (preview and preview:IsA("ViewportFrame")) then
		return nil
	end

	local thumbnail = Instance.new("ImageLabel")
	thumbnail.Name = preview.Name
	thumbnail.AnchorPoint = preview.AnchorPoint
	thumbnail.Position = preview.Position
	thumbnail.Size = preview.Size
	thumbnail.Visible = preview.Visible
	thumbnail.ZIndex = preview.ZIndex
	thumbnail.BackgroundTransparency = 1
	thumbnail.ImageRectSize = Vector2.new(THUMBNAIL_SIZE, THUMBNAIL_SIZE)
	local aspect = preview:FindFirstChildOfClass("UIAspectRatioConstraint")
	if aspect then
		aspect:Clone().Parent = thumbnail
	end
	preview:Destroy()
	thumbnail.Parent = parent
	return thumbnail
end

function Shared.Show(thumbnail: ImageLabel, creatureId: string)
	if thumbnail:GetAttribute("ThumbnailCreatureId") == creatureId then
		if not thumbnail.IsLoaded and thumbnail.Image ~= "" then
			Shared.SetImage(thumbnail, thumbnail.Image)
		end
		return
	end
	thumbnail:SetAttribute("ThumbnailCreatureId", creatureId)
	local sprite = Shared.Get(creatureId)
	local previousFallback = thumbnail:FindFirstChild("UnavailableThumbnail")
	if previousFallback then
		previousFallback:Destroy()
	end
	local gradient = thumbnail:FindFirstChild("MutationGradient")
	if gradient then
		gradient:Destroy()
	end
	thumbnail.ImageColor3 = Color3.new(1, 1, 1)
	if sprite then
		local isRainbow = CreatureVariants.IsRainbow(creatureId)
		local mutationColor = CreatureVariants.MutationColor(creatureId)
		if isRainbow then
			local rainbow = Instance.new("UIGradient")
			rainbow.Name = "MutationGradient"
			rainbow.Color = VariantLabels.Rainbow(0, 1)
			rainbow.Parent = thumbnail
		elseif mutationColor then
			thumbnail.ImageColor3 = mutationColor
		end
		thumbnail.ImageRectSize = Vector2.new(THUMBNAIL_SIZE, THUMBNAIL_SIZE)
		thumbnail.ImageRectOffset = sprite.offset
		Shared.SetImage(thumbnail, if mutationColor or isRainbow then sprite.variantImage else sprite.image)
		return
	end

	Shared.SetImage(thumbnail, "")
	-- A saved animal may predate the current Index.
	local fallback = Instance.new("TextLabel")
	fallback.Name = "UnavailableThumbnail"
	fallback.Size = UDim2.fromScale(1, 1)
	fallback.BackgroundTransparency = 1
	fallback.Text = "?"
	fallback.TextScaled = true
	fallback.Font = Enum.Font.GothamBold
	fallback.TextColor3 = Color3.new(1, 1, 1)
	fallback.TextStrokeTransparency = 0.2
	fallback.ZIndex = thumbnail.ZIndex
	fallback.Parent = thumbnail
end

return Shared
