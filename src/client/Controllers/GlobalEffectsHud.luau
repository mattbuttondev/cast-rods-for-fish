local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Effects = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("GlobalEffects"))
local Hud = {}
local warningColor = Color3.fromHex("#FFD883")
local urgentColor = Color3.fromHex("#FF7C7C")
local appearTween = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local function animateIn(ui)
	if ui.tween then
		ui.tween:Cancel()
	end
	if GuiService.ReducedMotionEnabled then
		ui.scale.Scale = 1
		return
	end

	ui.scale.Scale = 0.78
	ui.tween = TweenService:Create(ui.scale, appearTween, { Scale = 1 })
	ui.tween:Play()
end

local function mountLuckHelper(helper: GuiObject, button: GuiButton, card: GuiObject, gui: ScreenGui)
	local overlay = Instance.new("ScreenGui")
	overlay.Name = "LuckBoostTooltip"
	-- Satchel draws BackpackGui at display order 120.
	overlay.DisplayOrder = math.max(gui.DisplayOrder + 1, 121)
	overlay.ScreenInsets = gui.ScreenInsets
	overlay.SafeAreaCompatibility = gui.SafeAreaCompatibility
	overlay.ClipToDeviceSafeArea = gui.ClipToDeviceSafeArea
	overlay.ZIndexBehavior = gui.ZIndexBehavior
	overlay.ResetOnSpawn = false
	overlay.Parent = gui.Parent

	-- Mirror the card's bounds so the helper keeps its authored size and offset.
	local anchor = Instance.new("Frame")
	anchor.Name = "LuckCardAnchor"
	anchor.BackgroundTransparency = 1
	anchor.Parent = overlay
	helper.Visible = false
	helper.Parent = anchor

	local function align()
		local position = card.AbsolutePosition - overlay.AbsolutePosition
		local size = card.AbsoluteSize
		anchor.Position = UDim2.fromOffset(position.X, position.Y)
		anchor.Size = UDim2.fromOffset(size.X, size.Y)
	end
	card:GetPropertyChangedSignal("AbsolutePosition"):Connect(align)
	card:GetPropertyChangedSignal("AbsoluteSize"):Connect(align)
	overlay:GetPropertyChangedSignal("AbsolutePosition"):Connect(align)
	align()

	local function hide()
		helper.Visible = false
	end
	local ancestor: Instance? = card
	while ancestor and ancestor ~= gui do
		if ancestor:IsA("GuiObject") then
			ancestor:GetPropertyChangedSignal("Visible"):Connect(hide)
		end
		ancestor = ancestor.Parent
	end
	gui:GetPropertyChangedSignal("Enabled"):Connect(hide)
	gui.Destroying:Once(function()
		overlay:Destroy()
	end)
	button.MouseEnter:Connect(function()
		helper.Visible = card.Visible and gui.Enabled
	end)
	button.MouseLeave:Connect(hide)
end

function Hud.OnStart()
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("MainGui")
	local panel = gui:WaitForChild("BottomRightFrame"):WaitForChild("Effects")
	local gradients = panel:WaitForChild("TierGradients")
	local cards = {}

	for _, kind in Effects.Kinds do
		local card = panel:WaitForChild(kind)
		local button = card:FindFirstChildWhichIsA("GuiButton")
		local layout = button or card
		local timer = layout:WaitForChild("Timer")
		local multiplier = layout:WaitForChild("Multiplier")
		local gradient = multiplier:WaitForChild("UIGradient")
		-- Scale the contents while keeping the outer card the same size in the list.
		local content: GuiObject
		if button then
			content = button
		else
			content = Instance.new("Frame")
			content.Name = "AnimatedContent"
			content.AnchorPoint = Vector2.new(0.5, 0.5)
			content.Position = UDim2.fromScale(0.5, 0.5)
			content.Size = UDim2.fromScale(1, 1)
			content.BackgroundTransparency = 1
			content.Parent = card
			card:WaitForChild("Icon").Parent = content
			timer.Parent = content
			multiplier.Parent = content
		end

		local helper = if kind == "Luck" then card:FindFirstChild("HelperMessage") else nil
		if button and helper and helper:IsA("GuiObject") then
			mountLuckHelper(helper, button, card, gui)
		end

		local scale = content:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		scale.Parent = content
		cards[kind] = {
			card = card,
			timer = timer,
			multiplier = multiplier,
			gradient = gradient,
			normalColor = timer.TextColor3,
			scale = scale,
			helper = helper,
		}
	end

	local function paint()
		local now = workspace:GetServerTimeNow()
		for kind, ui in cards do
			local tier, endsAt = Effects.GetActive(kind, now)
			if tier > 1 then
				local remaining = math.ceil(endsAt - now)
				if ui.tier ~= tier then
					ui.tier = tier
					local formatted = Effects.FormatMultiplier(tier)
					ui.multiplier.Text = formatted .. "x"
					if ui.helper then
						local title = ui.helper:FindFirstChild("Title")
						local subtext = ui.helper:FindFirstChild("Subtext")
						if title and title:IsA("TextLabel") then
							title.Text = "ADMIN LUCK " .. formatted .. "x"
						end
						if subtext and subtext:IsA("TextLabel") then
							local rolls = math.floor(tier)
							local chance = math.round((tier - rolls) * 100)
							subtext.Text = if chance == 0
								then `Every new animal rolls mutation + size {rolls} times - the best wins!`
								else `Each catch gets {rolls} {if rolls == 1 then "roll" else "rolls"}, with a {chance}% chance of one more. The best wins!`
						end
					end
					local style = gradients:FindFirstChild(tostring(Effects.GradientTier(tier)))
					if style then
						ui.gradient.Color = style.Color
						ui.gradient.Transparency = style.Transparency
						ui.gradient.Rotation = style.Rotation
						ui.gradient.Offset = style.Offset
						ui.gradient.Enabled = style.Enabled
					end
				end
				ui.timer.Text = string.format("%d:%02d", math.floor(remaining / 60), remaining % 60)
				ui.timer.TextColor3 = if remaining <= 30 then urgentColor elseif remaining <= 60 then warningColor else ui.normalColor
				if ui.endsAt ~= endsAt then
					ui.endsAt = endsAt
					animateIn(ui)
				end
			else
				ui.endsAt = nil
				if ui.helper and ui.helper:IsA("GuiObject") then
					ui.helper.Visible = false
				end
			end
			ui.card.Visible = tier > 1
		end
	end

	for _, kind in Effects.Kinds do
		ReplicatedStorage:GetAttributeChangedSignal(Effects.Attribute(kind)):Connect(paint)
	end
	while panel.Parent do
		paint()
		task.wait(0.2)
	end
end

return Hud
