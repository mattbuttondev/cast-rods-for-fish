--[[
	NumberFormat
	Short display text for big numbers: 999, 1.2K, 3.4M, 5B, 6.7T, 1.2Qa, 3Qi, 4.5Sx ...
	Display only: never feed the result back into maths.

		NumberFormat.Abbreviate(1234567)  -- "1.2M"
		NumberFormat.Commas(1234567)      -- "1,234,567"
]]

local Shared = {}

-- Smallest first. Each step is 1000x the previous one.
Shared.Suffixes = { "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

-- One decimal, rounded down (so 999.99K never shows as "1000K"), trailing ".0" dropped.
function Shared.Abbreviate(amount: number): string
	if amount ~= amount then
		return "0"
	end
	local sign = if amount < 0 then "-" else ""
	amount = math.abs(amount)
	if amount == math.huge then
		return sign .. "inf"
	end
	if amount < 1000 then
		return sign .. tostring(math.floor(amount))
	end
	local tier = math.min(math.floor(math.log10(amount) / 3), #Shared.Suffixes)
	local scaled = amount / 10 ^ (tier * 3)
	-- log10 can land a hair under a boundary (e.g. 999999.9999 -> tier 1 but scaled 1000).
	if scaled >= 1000 and tier < #Shared.Suffixes then
		tier += 1
		scaled /= 1000
	end
	local text = string.format("%.1f", math.floor(scaled * 10) / 10):gsub("%.0$", "")
	return `{sign}{text}{Shared.Suffixes[tier]}`
end

-- Whole number with thousands separators.
function Shared.Commas(amount: number): string
	if amount ~= amount or math.abs(amount) == math.huge then
		return Shared.Abbreviate(amount)
	end
	local text = string.format("%.0f", math.floor(math.abs(amount)))
	while true do
		local swapped, count = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
		text = swapped
		if count == 0 then
			break
		end
	end
	return (if amount < 0 then "-" else "") .. text
end

return Shared
