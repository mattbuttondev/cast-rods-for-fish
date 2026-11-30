local Variants = require(script.Parent:WaitForChild("Variants"))

local Config = {
	CatchCooldown = 60,
	-- One banner per reveal tier, in the same order as Variants.RevealTiers.
	LuckyCatchTiers = {
		{ Template = "LuckyCatchAnnouncement", Duration = 5, ServerWide = false },
		{ Template = "SuperLuckyCatchAnnouncement", Duration = 5, ServerWide = false },
		{ Template = "InsaneLuckCatchAnnouncement", Duration = 5, ServerWide = true },
		{ Template = "LegendaryLuckCatchAnnouncement", Duration = 5, ServerWide = true },
		{ Template = "GodlyLuckCatchAnnouncement", Duration = 5, ServerWide = true },
		{ Template = "ImpossibleLuckCatchAnnouncement", Duration = 5, ServerWide = true },
	},
	MaxCharacters = 160,
	MaxBytes = 640,
	TypewriterSpeeds = { "Slow", "Normal", "Fast" },
	SpeedMultiplier = { Slow = 0.5, Normal = 1, Fast = 2 },
	DefaultSpeed = "Normal",
	DisplayTimes = { 5, 8, 12, 20 },
	DefaultDisplayTime = 8,
}

function Config.LuckyCatchTier(oneIn: number)
	local index = Variants.RevealTier(oneIn)
	return Config.LuckyCatchTiers[index], Variants.RevealTiers[index]
end

return Config
