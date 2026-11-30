--[[
	VariantLabels
	Fills the separate mutation / size text lines GUIs show for a creature (variant key
	"Id|Mutation|Size"), so the name line carries only FishingCreatures.BaseName:

		EMERALD     mutation, in its colour (Rainbow: a hue sweep across the word)
		Behemoth    name
		BIG         size
		$100B/s     income

	PaintMutation / PaintSize set the label's text ("" when plain, so card rows stay aligned
	unless `hideWhenPlain`) and colour. The mutation colour goes on the label's UIGradient
	(made if missing); Rainbow sweeps it horizontally over the word's share of the label.
]]

local Shared = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CreatureVariants = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("CreatureVariants"))

Shared.SizeColor = Color3.fromRGB(255, 226, 110)

local RAINBOW_HUES = {
	Color3.fromRGB(255, 80, 80),
	Color3.fromRGB(255, 190, 60),
	Color3.fromRGB(250, 245, 80),
	Color3.fromRGB(90, 235, 110),
	Color3.fromRGB(80, 170, 255),
	Color3.fromRGB(200, 110, 255),
}

-- Hues spread over `span` (0..1) of the width, starting at `start`.
function Shared.Rainbow(start: number, span: number): ColorSequence
	span = math.clamp(span, 0.05, 1)
	start = math.clamp(start, 0, 1 - span)
	local keys = {}
	for index, color in RAINBOW_HUES do
		local t = start + span * (index - 1) / (#RAINBOW_HUES - 1)
		if index == 1 and t > 0 then
			table.insert(keys, ColorSequenceKeypoint.new(0, color))
		end
		table.insert(keys, ColorSequenceKeypoint.new(math.clamp(t, 0, 1), color))
		if index == #RAINBOW_HUES and t < 1 then
			table.insert(keys, ColorSequenceKeypoint.new(1, color))
		end
	end
	return ColorSequence.new(keys)
end

-- Top-to-bottom shade of a colour (same look as Configs.Rarities.Gradient).
function Shared.Shade(color: Color3): ColorSequence
	local h, s, v = color:ToHSV()
	return ColorSequence.new(color, Color3.fromHSV(h, math.min(1, s * 1.15 + 0.05), v * 0.78))
end

local function gradientOf(label: TextLabel): UIGradient
	local gradient = label:FindFirstChildOfClass("UIGradient")
	if not gradient then
		gradient = Instance.new("UIGradient")
		gradient.Parent = label
	end
	return gradient
end

local function fitRainbow(label: TextLabel, gradient: UIGradient)
	local width = label.AbsoluteSize.X
	local span = if width > 0 then label.TextBounds.X / width else 0.4
	local align = label.TextXAlignment
	local start = if align == Enum.TextXAlignment.Left then 0
		elseif align == Enum.TextXAlignment.Right then 1 - span
		else (1 - span) / 2
	gradient.Rotation = 0
	gradient.Color = Shared.Rainbow(start, span)
end

function Shared.PaintMutationGradient(label: TextLabel, key: string)
	label.TextColor3 = Color3.new(1, 1, 1)
	local gradient = gradientOf(label)
	-- Each paint bumps the token, so watchers from an earlier paint disconnect themselves.
	local token = (tonumber(label:GetAttribute("RainbowWatch")) or 0) + 1
	label:SetAttribute("RainbowWatch", token)
	if CreatureVariants.IsRainbow(key) then
		fitRainbow(label, gradient)
		local connections = {}
		local function refit()
			if label:GetAttribute("RainbowWatch") ~= token then
				for _, c in connections do
					c:Disconnect()
				end
				return
			end
			fitRainbow(label, gradient)
		end
		table.insert(connections, label:GetPropertyChangedSignal("TextBounds"):Connect(refit))
		table.insert(connections, label:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit))
	else
		gradient.Rotation = 90
		gradient.Color = Shared.Shade(CreatureVariants.MutationColor(key) or Color3.new(1, 1, 1))
	end
end

function Shared.PaintMutation(label: TextLabel, key: string, hideWhenPlain: boolean?)
	local text = CreatureVariants.MutationText(key)
	label.Text = if text then string.upper(text) else ""
	if hideWhenPlain then
		label.Visible = text ~= nil
	end
	Shared.PaintMutationGradient(label, key)
end

function Shared.PaintSize(label: TextLabel, key: string, hideWhenPlain: boolean?)
	local text = CreatureVariants.SizeText(key)
	label.Text = if text then string.upper(text) else ""
	if hideWhenPlain then
		label.Visible = text ~= nil
	end
	local gradient = label:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Rotation = 90
		gradient.Color = Shared.Shade(Shared.SizeColor)
		label.TextColor3 = Color3.new(1, 1, 1)
	else
		label.TextColor3 = Shared.SizeColor
	end
end

return Shared
