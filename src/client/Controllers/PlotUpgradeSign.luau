--[[
	PlotUpgradeSign (client)
	Owner-only upgrade sign posts on your own plot. Each is authored as a model in every Plot
	in Studio; the server (PlotBooths) moves them into a ReplicatedStorage folder (each with an
	ObjectValue "Plot"), and this client copies its own plot's signs into its local Workspace.

		UpgradeSign      (sign post beside the gate)  pet capacity  "10 > 12" + price button
		                 tap the board                Remotes.UpgradePlot
		ZoneUpgradeSign  (yellow floor button)        "$25M" / "+8 XP/s" billboard (next tier's rate)
		                 ProximityPrompt              Remotes.UpgradeZone

	Each has an "UpgradeGui" (SurfaceGui on the sign board / BillboardGui over the button).
	The plot sign's price button is green when you can afford it, red when you can't, grey "MAX"
	at the top tier; the zone button's price text turns red when you can't afford it. Guis only take input from PlayerGui, so each is moved there with
	Adornee = its part. The server checks and charges; a press you can't afford shakes the price.

	Upgrade sounds: when your plot's tier attribute goes up within UPGRADE_WINDOW seconds of
	your own press, that sign's sounds play (spec.sounds; 2D, SFX group). Tier changes from
	anything else (data load, admin tools) stay quiet.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local PlotsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Plots"))
local TrainingZonesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("TrainingZones"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
local Notify = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Notify"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local CHECK_EVERY = 0.25
local ARROW_HEX = "#2FA84F"
-- Price button looks: { fill, border }.
local BUTTON_AFFORD = { Color3.fromRGB(56, 182, 84), Color3.fromRGB(30, 110, 50) }
local BUTTON_BROKE = { Color3.fromRGB(214, 52, 52), Color3.fromRGB(140, 30, 30) }
local BUTTON_MAX = { Color3.fromRGB(120, 128, 140), Color3.fromRGB(80, 86, 96) }
-- Zone floor button price text when you can't afford the next tier.
local PRICE_BROKE = Color3.fromRGB(255, 70, 70)
-- The zone button's ProximityPrompt is drawn this much bigger than Roblox's default.
local PROMPT_SCALE = 1.2
-- A tier rise this soon after your press is your upgrade landing (server round trip).
local UPGRADE_WINDOW = 5

-- Upgrade sound layers: { id, volume, delay }.
local PURCHASE = { id = "rbxassetid://10066947742", volume = 0.7, delay = 0 } -- RBLX UI Purchase (SFX)
local PLOT_SOUNDS = {
	PURCHASE,
	{ id = "rbxassetid://9116422828", volume = 0.6, delay = 0.08 }, -- Magic Transformation 22 (SFX)
}
local ZONE_SOUNDS = {
	PURCHASE,
	{ id = "rbxassetid://135996502799215", volume = 0.7, delay = 0.08 }, -- "Upgrade" (also the luck pulse)
}

function Local.FormatNumber(amount: number): string
	return NumberFormat.Abbreviate(math.max(0, amount))
end

function Local.FormatCash(amount: number): string
	return "$" .. Local.FormatNumber(amount)
end

-- One entry per sign kind.
Local.Signs = {
	{
		folder = "PlotUpgradeSigns",
		remote = "UpgradePlot",
		name = "PlotUpgradeSign",
		tierAttribute = "PlotTier",
		defaultTier = PlotsConfig.DefaultTier,
		cost = PlotsConfig.UpgradeCost,
		sounds = PLOT_SOUNDS,
		title = "UPGRADE PLOT",
		maxTitle = "PLOT MAXED",
		value = function(tier: number): string
			return tostring(PlotsConfig.PetCap(tier))
		end,
		unit = "",
		maxUnit = " PETS",
	},
	{
		folder = "PlotZoneUpgradeSigns",
		remote = "UpgradeZone",
		name = "PlotZoneUpgradeSign",
		tierAttribute = "ZoneTier",
		defaultTier = TrainingZonesConfig.DefaultTier,
		cost = TrainingZonesConfig.UpgradeCost,
		sounds = ZONE_SOUNDS,
		-- Floor button billboard: just the price and the next tier's training rate
		-- ("+8 XP/s" = 4 XP every 0.5s); at max, "MAX" and your current rate.
		paint = function(gui: LayerCollector, tier: number, cost: number?)
			local price = gui:FindFirstChild("Price") :: TextLabel?
			local rate = gui:FindFirstChild("Rate") :: TextLabel?
			local interval = TrainingZonesConfig.XpInterval or 1
			local shownTier = if cost then tier + 1 else tier
			if price then
				price.Text = if cost then Local.FormatCash(cost) else "MAX"
				-- Red while you can't afford it; otherwise the colour it was authored with.
				local base = price:GetAttribute("BaseTextColor")
				if typeof(base) ~= "Color3" then
					base = price.TextColor3
					price:SetAttribute("BaseTextColor", base)
				end
				price.TextColor3 = if cost and Local.Money() < cost then PRICE_BROKE else base
			end
			if rate then
				local perSecond = TrainingZonesConfig.XpFor(shownTier) / interval
				rate.Text = `{if cost then "+" else ""}{Local.FormatNumber(perSecond)} XP/s`
			end
		end,
	},
}

function Local.OwnedPlot(player: Player): Model?
	local world = Workspace:FindFirstChild("World")
	local lobby = world and world:FindFirstChild("Lobby")
	local plots = lobby and lobby:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:IsA("Model") and plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot
		end
	end
	return nil
end

function Local.SignFor(folder: Folder, plot: Model): Model?
	for _, sign in folder:GetChildren() do
		local link = sign:FindFirstChild("Plot")
		if sign:IsA("Model") and link and link:IsA("ObjectValue") and link.Value == plot then
			return sign
		end
	end
	return nil
end

function Local.Money(): number
	local ok, money = pcall(function()
		return Data.client.money()
	end)
	if ok and typeof(money) == "number" then
		return money
	end
	return 0
end

function Local.Tier(spec, plot: Model): number
	local tier = plot:GetAttribute(spec.tierAttribute)
	return if typeof(tier) == "number" then tier else spec.defaultTier
end

-- Fills the board for this tier.
function Local.Paint(spec, gui: LayerCollector, tier: number)
	local cost = spec.cost(tier)
	if spec.paint then
		spec.paint(gui, tier, cost)
		return
	end
	local title = gui:FindFirstChild("Title") :: TextLabel?
	local capacity = gui:FindFirstChild("Capacity") :: TextLabel?
	local price = gui:FindFirstChild("Price") :: TextButton?

	local look = BUTTON_MAX
	if cost then
		look = if Local.Money() >= cost then BUTTON_AFFORD else BUTTON_BROKE
		if title then
			title.Text = spec.title
		end
		if capacity then
			capacity.Text = `{spec.value(tier)} <font color="{ARROW_HEX}">&gt;</font> {spec.value(tier + 1)}{spec.unit}`
		end
		if price then
			price.Text = Local.FormatCash(cost)
		end
	else
		if title then
			title.Text = spec.maxTitle
		end
		if capacity then
			capacity.Text = `{spec.value(tier)}{spec.maxUnit}`
		end
		if price then
			price.Text = "MAX"
		end
	end
	if price then
		price.BackgroundColor3 = look[1]
		for _, stroke in price:GetChildren() do
			if stroke:IsA("UIStroke") and stroke.ApplyStrokeMode == Enum.ApplyStrokeMode.Border then
				stroke.Color = look[2]
			end
		end
	end
end

-- Plays a sign's upgrade sound layers (non-positional, in the SFX group).
local soundCache: { [string]: Sound } = {}
function Local.PlaySounds(layers)
	for _, layer in layers or {} do
		local sound = soundCache[layer.id]
		if not sound or not sound.Parent then
			local created = Instance.new("Sound")
			created.Name = "UpgradeSound"
			created.SoundId = layer.id
			local sfx = SoundService:FindFirstChild("SFX")
			if sfx and sfx:IsA("SoundGroup") then
				created.SoundGroup = sfx
			end
			created.Parent = SoundService
			soundCache[layer.id] = created
			sound = created
		end
		local s = sound :: Sound
		task.delay(layer.delay or 0, function()
			s.Volume = layer.volume
			s.TimePosition = 0
			s:Play()
		end)
	end
end

-- Quick squash of the button so a tap feels pressed.
function Local.Press(button: GuiObject)
	local scale = button:FindFirstChildOfClass("UIScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Parent = button
	end
	scale.Scale = 0.88
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
end

-- Little shake of the price button when you can't afford it.
function Local.Deny(button: GuiObject)
	local home = button:GetAttribute("Home")
	if typeof(home) ~= "UDim2" then
		home = button.Position
		button:SetAttribute("Home", home)
	end
	task.spawn(function()
		for _, dx in { 0.03, -0.03, 0.02, -0.02, 0 } do
			TweenService:Create(button, TweenInfo.new(0.04), {
				Position = home + UDim2.fromScale(dx, 0),
			}):Play()
			task.wait(0.045)
		end
		button.Position = home
	end)
end

-- Keeps one sign kind shown on your plot (copy in Workspace, gui in PlayerGui).
function Local.Watch(player: Player, spec)
	local playerGui = player:WaitForChild("PlayerGui")
	local folder = ReplicatedStorage:WaitForChild(spec.folder)
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(spec.remote)

	local shown: Model? = nil
	local shownFor: Model? = nil
	local shownGui: LayerCollector? = nil
	local shownPrompt: ProximityPrompt? = nil
	local pressedAt = -math.huge -- os.clock() of your last upgrade request
	local tierConn: RBXScriptConnection? = nil
	while true do
		local plot = Local.OwnedPlot(player)
		if plot ~= shownFor and tierConn then
			tierConn:Disconnect()
			tierConn = nil
		end
		if plot and not tierConn then
			local watched = plot :: Model
			local lastTier = Local.Tier(spec, watched)
			tierConn = watched:GetAttributeChangedSignal(spec.tierAttribute):Connect(function()
				local tier = Local.Tier(spec, watched)
				if tier > lastTier and os.clock() - pressedAt <= UPGRADE_WINDOW then
					pressedAt = -math.huge
					Local.PlaySounds(spec.sounds)
				end
				lastTier = tier
			end)
		end
		if plot ~= shownFor or (shown and not shown.Parent) or (shownGui and not shownGui.Parent) then
			if shown then
				shown:Destroy()
				shown = nil
			end
			if shownGui then
				shownGui:Destroy()
				shownGui = nil
			end
			shownPrompt = nil
			shownFor = nil
			local source = plot and Local.SignFor(folder, plot)
			if source then
				local copy = source:Clone()
				local link = copy:FindFirstChild("Plot")
				if link then
					link:Destroy()
				end
				copy.Name = spec.name
				copy.Parent = Workspace

				local gui = copy:FindFirstChild("UpgradeGui", true)
				if gui and (gui:IsA("SurfaceGui") or gui:IsA("BillboardGui")) then
					local board = gui.Parent :: BasePart
					gui.Name = spec.name
					gui.Adornee = board
					gui.ResetOnSpawn = false
					gui.Parent = playerGui

					local price = gui:FindFirstChild("Price") :: GuiObject?
					local function tryUpgrade()
						if price then
							Local.Press(price)
						end
						local cost = spec.cost(Local.Tier(spec, plot :: Model))
						if not cost then
							return
						end
						local action = if spec.remote == "UpgradeZone" then "ZoneUpgrade" else "PlotUpgrade"
						if not TutorialGate.Check(action) then
							return
						end
						if Local.Money() >= cost then
							pressedAt = os.clock()
							remote:FireServer()
						else
							Notify.Error("Not enough money!")
							if price then
								Local.Deny(price)
							end
						end
					end
					-- Sign boards are tapped; the zone floor button uses a ProximityPrompt.
					for _, name in { "Hit", "Price" } do
						local button = gui:FindFirstChild(name)
						if button and button:IsA("GuiButton") then
							button.Activated:Connect(tryUpgrade)
						end
					end
					local prompt = copy:FindFirstChild("UpgradePrompt", true)
					if prompt and prompt:IsA("ProximityPrompt") then
						prompt.Triggered:Connect(tryUpgrade)
						shownPrompt = prompt
					end
					shownGui = gui
				end
				shown, shownFor = copy, plot
			end
		end
		if shownGui and shownFor then
			local tier = Local.Tier(spec, shownFor)
			Local.Paint(spec, shownGui, tier)
			if shownPrompt then
				if spec.tierAttribute == "ZoneTier" then
					shownPrompt.ActionText = if tier == 0 then "Buy" else "Upgrade"
				end
				shownPrompt.Enabled = spec.cost(tier) ~= nil
			end
		end
		task.wait(CHECK_EVERY)
	end
end

-- Roblox draws default-style prompts as BillboardGuis in PlayerGui.ProximityPrompts (a new one
-- each time a prompt shows). The zone button's one (Adornee = its PressPad) gets a UIScale.
function Local.EnlargePrompt(billboard: Instance)
	if not billboard:IsA("BillboardGui") then
		return
	end
	task.defer(function()
		local adornee = billboard.Adornee
		local sign = Workspace:FindFirstChild("PlotZoneUpgradeSign")
		if not (sign and adornee and adornee:IsDescendantOf(sign)) then
			return
		end
		if billboard:GetAttribute("Enlarged") then
			return
		end
		billboard:SetAttribute("Enlarged", true)
		-- Roblox's prompt script sets the billboard's size again as the text is measured, so
		-- every size it sets (never ours) is scaled up.
		local ours: UDim2? = nil
		local function grow()
			local size = billboard.Size
			if size == ours then
				return
			end
			ours = UDim2.new(size.X.Scale, size.X.Offset * PROMPT_SCALE, size.Y.Scale, size.Y.Offset * PROMPT_SCALE)
			billboard.Size = ours :: UDim2
		end
		grow()
		billboard:GetPropertyChangedSignal("Size"):Connect(grow)
		billboard.ClipsDescendants = false
		-- The content frame fills the billboard's height, so it is scaled up by the UIScale and
		-- its height share is divided back down.
		for _, child in billboard:GetChildren() do
			if child:IsA("Frame") and not child:FindFirstChild("PromptScale") then
				local scale = Instance.new("UIScale")
				scale.Name = "PromptScale"
				scale.Scale = PROMPT_SCALE
				scale.Parent = child
				local function fitHeight()
					local frameSize = child.Size
					local want = 1 / PROMPT_SCALE
					if frameSize.Y.Scale > want + 1e-3 then
						child.Size = UDim2.new(frameSize.X.Scale, frameSize.X.Offset, want, frameSize.Y.Offset)
					end
				end
				fitHeight()
				child:GetPropertyChangedSignal("Size"):Connect(fitHeight)
			end
		end
	end)
end

function Local.WatchPrompts(player: Player)
	local playerGui = player:WaitForChild("PlayerGui")
	local function hook(holder: Instance)
		if holder.Name ~= "ProximityPrompts" then
			return
		end
		for _, child in holder:GetChildren() do
			Local.EnlargePrompt(child)
		end
		holder.ChildAdded:Connect(Local.EnlargePrompt)
	end
	for _, child in playerGui:GetChildren() do
		hook(child)
	end
	playerGui.ChildAdded:Connect(hook)
end

function Shared.OnStart()
	local player = Players.LocalPlayer
	task.spawn(Local.WatchPrompts, player)
	for _, spec in Local.Signs do
		task.spawn(Local.Watch, player, spec)
	end
end

return Shared
