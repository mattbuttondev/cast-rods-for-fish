local Variants = require(script.Parent:WaitForChild("Variants"))

local Config = {
	CatchCooldown = 60,
	-- Only announce Legendary Luck and above. Keys match Variants.RevealTiers.
	LuckyCatchTiers = {
		[4] = { Template = "LegendaryLuckCatchAnnouncement", Duration = 5, ServerWide = true },
		[5] = { Template = "GodlyLuckCatchAnnouncement", Duration = 5, ServerWide = true },
		[6] = { Template = "ImpossibleLuckCatchAnnouncement", Duration = 5, ServerWide = true },
	},
	MaxCharacters = 160,
	MaxBytes = 640,
	TypewriterSpeeds = { "VerySlow", "Slow", "Normal", "Fast", "VeryFast" },
	SpeedMultiplier = { VerySlow = 0.25, Slow = 0.5, Normal = 1, Fast = 2, VeryFast = 3 },
	DefaultSpeed = "Normal",
	DisplayTimes = { 3, 5, 8, 12, 20, 30, 45, 60 },
	DefaultDisplayTime = 8,
	BannerStyles = { "Standard", "Admin banner" },
	DefaultBannerStyle = "Standard",
	AdminBannerStyle = "Admin banner",
}

function Config.TypewriterTiming(text: string, speed: string?): (number, number)
	local graphemes = 0
	for _ in utf8.graphemes(text) do
		graphemes += 1
	end
	local multiplier = Config.SpeedMultiplier[speed or Config.DefaultSpeed] or 1
	return math.clamp(graphemes * 0.025, 0.25, 3) / multiplier, graphemes
end

function Config.LuckyCatchTier(oneIn: number)
	local index = Variants.RevealTier(oneIn)
	return Config.LuckyCatchTiers[index], Variants.RevealTiers[index]
end

return Config
