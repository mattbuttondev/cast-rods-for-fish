--[[
	Titles config
	Overhead name tag titles (Services/Overhead). A player shows at most one title above their
	username; Priority picks which when they qualify for several. No title = username only.

		Donator   Data.robuxDonated > 0 (Services/Donations)
		OG        Data.redeemedCodes has a code whose Configs.Codes entry gives Title = "OG"
]]

local Shared = {}

Shared.Titles = {
	Donator = {
		Name = "Donator",
		Gradient = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 220)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(140, 110, 255)),
		}),
	},
	OG = {
		Name = "OG",
		Gradient = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 214, 90)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 248, 210)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(196, 132, 28)),
		}),
	},
}

-- First match wins.
Shared.Priority = { "OG", "Donator" }

return Shared
