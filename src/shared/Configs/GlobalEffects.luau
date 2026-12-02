local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = {}

Effects.Kinds = table.freeze({ "Luck", "Power", "Cash" })
Effects.Labels = table.freeze({ Luck = "Luck", Power = "Training Power", Cash = "Cash" })
Effects.Tiers = table.freeze({ 2, 4, 8, 16, 32 })
Effects.MinMultiplier = 1.01
Effects.MaxMultiplier = 100
Effects.DefaultMinutes = 15
Effects.MaxMinutes = 1440

function Effects.Attribute(kind: string): string
	return "GlobalEffect" .. kind
end

function Effects.ValidateMultiplier(value: any): number?
	if typeof(value) ~= "number" or not (value >= Effects.MinMultiplier and value <= Effects.MaxMultiplier) then
		return nil
	end
	local rounded = math.round(value * 100) / 100
	return if math.abs(value - rounded) < 1e-9 then rounded else nil
end

function Effects.FormatMultiplier(multiplier: number): string
	return string.format("%g", multiplier)
end

function Effects.GradientTier(multiplier: number): number
	for index = #Effects.Tiers, 2, -1 do
		local tier = Effects.Tiers[index]
		if multiplier >= tier then
			return tier
		end
	end
	return Effects.Tiers[1]
end

-- Replicate multiplier and end time together so a replacement is one attribute update.
function Effects.Encode(multiplier: number, endsAt: number): string
	return string.format("%s:%.6f", Effects.FormatMultiplier(multiplier), endsAt)
end
function Effects.GetActive(kind: string, now: number?): (number, number, string?)
	local encoded = ReplicatedStorage:GetAttribute(Effects.Attribute(kind))
	if typeof(encoded) == "string" then
		local multiplierText, deadlineText = encoded:match("^(%d+%.?%d*):(%d+%.%d+)$")
		local multiplier = Effects.ValidateMultiplier(tonumber(multiplierText))
		local deadline = tonumber(deadlineText)
		if multiplier and deadline and deadline > (now or workspace:GetServerTimeNow()) then
			return multiplier, deadline, encoded
		end
	end
	return 1, 0, nil
end

function Effects.GetMultiplier(kind: string): number
	local multiplier = Effects.GetActive(kind)
	return multiplier
end

return Effects
