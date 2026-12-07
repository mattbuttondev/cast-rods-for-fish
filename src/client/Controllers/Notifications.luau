--[[
	Notifications (client)
	Sets up MessagesGui.MessageFrame's banner templates (Scripts/Notify) and shows messages the
	server sends over Remotes.Notify (Services/Notifications) with Scripts/Notify.
]]

local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Notify = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Notify"))
local MoneyFly = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MoneyFly"))
local FishingCreatures = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("FishingCreatures"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
local VariantLabels = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("VariantLabels"))
local AnnouncementConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Announcements"))

local Effects = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("GlobalEffects"))

local WormConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RainbowWorms"))

local function setCatchText(banner: GuiObject, name: string, value: string): TextLabel?
	local label = banner:FindFirstChild(name, true)
	if label and label:IsA("TextLabel") then
		label.RichText = false
		label.AutoLocalize = false
		label.Text = value
		return label
	end
	return nil
end

local function setCatcher(banner: GuiObject, username: string)
	local uppercaseName = string.upper(username)
	local name = setCatchText(banner, "Username", uppercaseName)
	local caught = setCatchText(banner, "Caught", "CAUGHT")
	if not name or not caught then
		return
	end

	-- One label gives the two words a normal space and scales long names as a single line.
	local nameColor = name.TextColor3:ToHex()
	local escapedName = uppercaseName:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
	name.AutomaticSize = Enum.AutomaticSize.None
	name.Size = UDim2.fromScale(1, 1)
	name.TextTruncate = Enum.TextTruncate.None
	name.TextScaled = true
	name.TextColor3 = caught.TextColor3
	name.RichText = true
	name.Text = string.format('<font color="#%s">%s</font>%sCAUGHT', nameColor, escapedName, utf8.char(0x00A0))
	caught.Visible = false
end

local CATCH_GRADIENT_SWEEP = TweenInfo.new(1.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local function animateCatchGradients(banner: GuiObject, impossible: boolean)
	local tweens: { Tween } = {}
	for _, gradient in banner:GetDescendants() do
		if not gradient:IsA("UIGradient") or not gradient.Enabled then
			continue
		end
		-- The Impossible panel, icon, and title already cycle through the rainbow.
		if impossible and gradient.Parent and gradient.Parent.Parent == banner then
			continue
		end
		local angle = math.rad(gradient.Rotation)
		local shift = Vector2.new(math.cos(angle), math.sin(angle)) * 0.30
		local center = gradient.Offset
		gradient.Offset = center - shift
		local tween = TweenService:Create(gradient, CATCH_GRADIENT_SWEEP, { Offset = center + shift })
		table.insert(tweens, tween)
		tween:Play()
	end
	banner.Destroying:Once(function()
		for _, tween in tweens do
			tween:Cancel()
		end
	end)
end

local function animateGradientCycle(banner: GuiObject, gradients: { UIGradient }, seconds: number)
	if #gradients == 0 then
		return
	end

	local palette = gradients[1].Color.Keypoints
	local count = #palette
	-- Add one band outside the visible area so the last colour can flow back into the first.
	local spacing = 1 / (count - 1)
	local function colorAt(position: number): Color3
		local band = position / spacing
		local index = math.floor(band)
		local from = palette[index % count + 1].Value
		local to = palette[(index + 1) % count + 1].Value
		return from:Lerp(to, band - index)
	end

	local elapsed = 0
	local connection = RunService.RenderStepped:Connect(function(dt)
		elapsed = (elapsed + dt) % seconds
		local shift = elapsed / seconds * (count * spacing)
		local stops = { ColorSequenceKeypoint.new(0, colorAt(shift)) }
		for index = math.floor(shift / spacing) + 1, math.floor((shift + 1) / spacing) do
			local position = index * spacing - shift
			if position > 0.0001 and position < 0.9999 then
				table.insert(stops, ColorSequenceKeypoint.new(position, palette[index % count + 1].Value))
			end
		end
		table.insert(stops, ColorSequenceKeypoint.new(1, colorAt(shift + 1)))
		local sequence = ColorSequence.new(stops)
		for _, gradient in gradients do
			gradient.Color = sequence
		end
	end)
	banner.Destroying:Once(function()
		connection:Disconnect()
	end)
end

local function animateImpossibleRainbow(banner: GuiObject)
	local gradients: { UIGradient } = {}
	for _, name in { "Frame", "Icon", "Label" } do
		local part = banner:FindFirstChild(name)
		local gradient = part and part:FindFirstChildOfClass("UIGradient")
		if gradient then
			table.insert(gradients, gradient)
		end
	end
	animateGradientCycle(banner, gradients, 6)
end

-- The Impossible banner uses neutral artwork that can take each tier's colour palette.
local NEUTRAL_CATCH_PANEL = "rbxassetid://114883635806040"

local CATCH_PANEL_PALETTES: { [string]: ColorSequence } = {
	LegendaryLuckCatchAnnouncement = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(233, 160, 24)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 199, 50)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 222, 112)),
	}),
	GodlyLuckCatchAnnouncement = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(195, 24, 46)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(242, 43, 59)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 89, 96)),
	}),
}

local function animateCatchPanel(banner: GuiObject, template: string, tierColor: Color3)
	local panel = banner:FindFirstChild("Frame")
	if not panel or not panel:IsA("ImageLabel") then
		return
	end

	local palette = CATCH_PANEL_PALETTES[template]
	if not palette then
		local hue, saturation = tierColor:ToHSV()
		saturation = math.max(saturation, 0.69)
		palette = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHSV((hue - 0.045) % 1, saturation, 0.79)),
			ColorSequenceKeypoint.new(0.5, Color3.fromHSV(hue, saturation, 0.96)),
			ColorSequenceKeypoint.new(1, Color3.fromHSV((hue + 0.045) % 1, saturation, 0.87)),
		})
	end
	panel.Image = NEUTRAL_CATCH_PANEL
	local gradient = Instance.new("UIGradient")
	gradient.Name = "CatchPanelGradient"
	gradient.Rotation = 15
	gradient.Color = palette
	gradient.Parent = panel
	animateGradientCycle(banner, { gradient }, 3.6)
end

local CATCH_NAME_HIGHLIGHT = Color3.fromRGB(255, 248, 240)

local function paintCatchName(label: TextLabel, key: string)
	VariantLabels.PaintMutationGradient(label, key)
	if FishingCreatures.IsRainbow(key) then
		return
	end
	local mutationColor = FishingCreatures.MutationColor(key)
	if not mutationColor then
		return
	end

	local gradient = label:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Color = ColorSequence.new(CATCH_NAME_HIGHLIGHT, mutationColor:Lerp(CATCH_NAME_HIGHLIGHT, 0.64))
	end
end

local function showLuckyCatch(username: string, key: string, oneIn: number)
	local tier, revealTier = AnnouncementConfig.LuckyCatchTier(oneIn)
	if not tier then
		return
	end
	Notify.AnnounceCatch(tier.Template, tier.Duration, function(banner)
		local impossible = tier.Template == "ImpossibleLuckCatchAnnouncement"
		if impossible then
			animateImpossibleRainbow(banner)
		end
		setCatchText(banner, "Label", revealTier.Label)
		setCatcher(banner, if username == Players.LocalPlayer.Name then "You" else username)
		local catchName = setCatchText(banner, "CatchName", FishingCreatures.DisplayName(key):upper())
		if catchName then
			paintCatchName(catchName, key)
		end
		local odds = NumberFormat.Abbreviate(oneIn, 2):upper()
		setCatchText(banner, "Rarity", "1 IN " .. odds)
		animateCatchGradients(banner, impossible)
		if not impossible then
			animateCatchPanel(banner, tier.Template, revealTier.Color)
		end
	end)
end

local BOOST_TEMPLATES = {
	Luck = "LuckBoostAnnouncement",
	Cash = "CashBoostAnnouncement",
	Power = "PowerBoostAnnouncement",
}
local ADMIN_BANNER_TIME = 6

local function showBoost(kind: string, multiplier: number, endsAt: number)
	local template = BOOST_TEMPLATES[kind]
	if not template or not Effects.ValidateMultiplier(multiplier) or endsAt <= workspace:GetServerTimeNow() then
		return
	end
	local function configure(banner, close)
		setCatchText(banner, "Boost", `{Effects.FormatMultiplier(multiplier)}x {kind:upper()}`)
		local subtext = banner:FindFirstChild("Subtext", true)
		if not (subtext and subtext:IsA("TextLabel")) then
			return
		end
		local function refresh()
			local seconds = math.ceil(endsAt - workspace:GetServerTimeNow())
			if seconds <= 0 then
				task.defer(close)
				return
			end
			subtext.Text = string.format("FOR EVERYONE | %d:%02d LEFT", math.floor(seconds / 60), seconds % 60)
		end
		refresh()
		local refreshThread = task.spawn(function()
			while true do
				task.wait(0.25)
				refresh()
			end
		end)
		banner.Destroying:Once(function()
			task.cancel(refreshThread)
		end)
	end
	local close = Notify.Announce(template, ADMIN_BANNER_TIME, configure)
	if not close and kind == "Cash" then
		Notify.Announce("CashBoostAnnouncment", ADMIN_BANNER_TIME, configure)
	end
end

local function showRainbowWormGift(amount: any)
	local quantity = WormConfig.ValidateGiftQuantity(if amount == nil then 1 else amount)
	if not quantity then
		return
	end
	Notify.Announce("RainbowWormGiftAnnouncement", ADMIN_BANNER_TIME, function(banner)
		setCatchText(banner, "Boost", `{quantity}x {WormConfig.GiftLabel(quantity):upper()}`)
		local panel = banner:FindFirstChild("Frame")
		local gradient = panel and panel:FindFirstChildOfClass("UIGradient")
		if gradient and gradient.Enabled then
			animateGradientCycle(banner, { gradient }, 4)
		end
	end)
end

local Countdown = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Countdown"))

function Shared.OnStart()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	playerGui:WaitForChild("MessagesGui")
	Notify.Init()
	-- Reinitialise the templates when MessagesGui is rebuilt on spawn.
	local function watchCountdown()
		local remotes = ReplicatedStorage:WaitForChild("Remotes")
		local countdownRemote = remotes:WaitForChild(Countdown.RemoteName)
		local function refresh()
			Notify.SetCountdown(Countdown.Read(countdownRemote))
		end
		countdownRemote:GetAttributeChangedSignal(Countdown.StateAttribute):Connect(refresh)
		playerGui.ChildAdded:Connect(function(child)
			if child.Name == "MessagesGui" then
				task.defer(refresh)
			end
		end)
		refresh()
	end
	task.spawn(watchCountdown)
	playerGui.ChildAdded:Connect(function(child)
		if child.Name == "MessagesGui" then
			task.defer(Notify.Init)
		end
	end)

	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify")
	remote.OnClientEvent:Connect(function(kind: any, text: any, sound: any, animated: any, speed: any, displayTime: any, styles: any, senderId: any)
		if kind == "AdminBoost" then
			if typeof(text) == "string" and typeof(sound) == "number" and typeof(animated) == "number" then
				showBoost(text, sound, animated)
			end
			return
		elseif kind == "RainbowWormGift" then
			showRainbowWormGift(text)
			return
		end
		if kind == "LuckyCatch" then
			-- For this event the three payload fields are username, catch key, and one-in-N odds.
			if typeof(text) == "string" and typeof(sound) == "string" and typeof(animated) == "number" then
				showLuckyCatch(text, sound, animated)
			end
			return
		end
		if typeof(kind) == "string" and typeof(text) == "string" then
			local announcement = if kind == "Generic" or kind == "AdminMessage" then {
				animated = animated == true,
				speed = if typeof(speed) == "string" then speed else nil,
				displayTime = if typeof(displayTime) == "number" then displayTime else nil,
				styles = if typeof(styles) == "string" then styles else nil,
				senderId = if typeof(senderId) == "number" then senderId else nil,
			} else nil
			Notify.Show(kind, text, if typeof(sound) == "string" then sound else nil, announcement)
			-- Money banners ("Sold for $X!") send money flying into the cash stat.
			if kind == "Success" and sound == "Purchase" then
				MoneyFly.Collect()
			end
		end
	end)
end

return Shared
