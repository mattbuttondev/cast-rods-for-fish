--[[
	Rarities
	The rarity ladder, lowest first, shared by creatures and baits. Everything that depends on a
	rarity reads it from here: card frames (Index, plot panel, sell shop, food shop), text
	colour, catch-reveal luck lines, normal size and the catch odds / income rule used to fill
	Configs.Creatures.

		Id          key used in configs ("Mythic" is shown as "Mythical")
		Card        animal card frame (Index / plot / sell)
		FoodCard    bait card frame, when the food shop has no authored one for this rarity
		Tint        rarities with no card art of their own (Eternal and up) borrow the plain
		            Common card tinted this colour, in the food shop and the buy banners
		Luck        how far up the reveal's luck lines a catch of this rarity climbs
		Odds        the catch reveal's "1 in N" for a plain catch of this rarity (a mutation
		            and a size multiply it, see FishingCreatures.CatchOdds). Display only:
		            what actually bites is the bait roll (Configs.Baits)
		Size        normal-size factor within a stage (Configs.Creatures.NormalSize)
		Weight      log10 CatchWeight at stage 1 and stage 10 (straight line between; later
		            stages carry on along it); each further creature of the same rarity in a
		            stage is WeightStep lower
		Money       MoneyPerSecond at stage 1; x (1 + MoneyPerStage x (stage - 1))
]]

local Shared = {}

Shared.List = {
	{ Id = "Common", Name = "Common", Color = Color3.fromRGB(236, 240, 246), Card = "rbxassetid://117710649061908", Luck = 0, Odds = 2, Size = 0.8, Weight = { 3.2, 2.5 }, Money = 6 },
	{ Id = "Uncommon", Name = "Uncommon", Color = Color3.fromRGB(126, 220, 86), Card = "rbxassetid://89096446123965", Luck = 1, Odds = 10, Size = 0.9, Weight = { 2.85, 2.1 }, Money = 30 },
	{ Id = "Rare", Name = "Rare", Color = Color3.fromRGB(88, 176, 255), Card = "rbxassetid://86911953335101", Luck = 2, Odds = 100, Size = 1, Weight = { 0.15, -1.6 }, Money = 135 },
	{ Id = "Epic", Name = "Epic", Color = Color3.fromRGB(196, 120, 255), Card = "rbxassetid://88830553587661", Luck = 3, Odds = 1e3, Size = 1.12, Weight = { -2.45, -3.9 }, Money = 450 },
	{ Id = "Legendary", Name = "Legendary", Color = Color3.fromRGB(255, 196, 72), Card = "rbxassetid://87835359810730", Luck = 4, Odds = 1e4, Size = 1.25, Weight = { -4, -7.2 }, Money = 2200 },
	{ Id = "Mythic", Name = "Mythical", Color = Color3.fromRGB(255, 84, 96), Card = "rbxassetid://106061437564352", Luck = 5, Odds = 1e5, Size = 1.4, Weight = { -8.2, -10.5 }, Money = 8000 },
	{ Id = "Secret", Name = "Secret", Color = Color3.fromRGB(255, 96, 196), Card = "rbxassetid://110518581371289", FoodCard = "rbxassetid://85261862116580", Luck = 6, Odds = 1e6, Size = 1.6, Weight = { -11, -13 }, Money = 30000 },
	{ Id = "Divine", Name = "Divine", Color = Color3.fromRGB(255, 236, 140), Card = "rbxassetid://75719855284142", Luck = 7, Odds = 1e7, Size = 1.8, Weight = { -13.5, -15 }, Money = 120000 },
	{ Id = "Celestial", Name = "Celestial", Color = Color3.fromRGB(140, 228, 255), Card = "rbxassetid://74625972584438", Luck = 8, Odds = 1e8, Size = 2, Weight = { -16, -17.5 }, Money = 480000 },
	-- Throw Food For Animals' top food rarities (colours from that game). No animals use them yet
	-- and they have no card art: they wear the Common card tinted their colour (Tint).
	{ Id = "Eternal", Name = "Eternal", Color = Color3.fromRGB(175, 80, 255), Card = "rbxassetid://117710649061908", Tint = Color3.fromRGB(175, 80, 255), Luck = 9, Odds = 1e9, Size = 2.2, Weight = { -18.5, -20 }, Money = 1920000 },
	{ Id = "Cosmic", Name = "Cosmic", Color = Color3.fromRGB(70, 110, 255), Card = "rbxassetid://117710649061908", Tint = Color3.fromRGB(70, 110, 255), Luck = 10, Odds = 1e10, Size = 2.4, Weight = { -21, -22.5 }, Money = 7680000 },
	{ Id = "Supreme", Name = "Supreme", Color = Color3.fromRGB(120, 255, 50), Card = "rbxassetid://117710649061908", Tint = Color3.fromRGB(120, 255, 50), Luck = 11, Odds = 1e11, Size = 2.6, Weight = { -23.5, -25 }, Money = 30720000 },
	{ Id = "Sovereign", Name = "Sovereign", Color = Color3.fromRGB(246, 190, 58), Card = "rbxassetid://117710649061908", Tint = Color3.fromRGB(246, 190, 58), Luck = 12, Odds = 1e12, Size = 2.8, Weight = { -26, -27.5 }, Money = 122880000 },
}

Shared.WeightStep = 0.15
Shared.MoneyPerStage = 0.5

Shared.ById = {}
for index, entry in Shared.List do
	entry.Order = index
	Shared.ById[entry.Id] = entry
end
-- The shown name works as a key too ("Mythical" -> the Mythic entry).
for _, entry in Shared.List do
	if entry.Name ~= entry.Id then
		Shared.ById[entry.Name] = entry
	end
end

-- Entry for a rarity id or name; Common for anything unknown.
function Shared.Get(rarity: any)
	return if typeof(rarity) == "string" and Shared.ById[rarity] then Shared.ById[rarity] else Shared.List[1]
end

function Shared.Color(rarity: any): Color3
	return Shared.Get(rarity).Color
end

function Shared.Name(rarity: any): string
	return Shared.Get(rarity).Name
end

function Shared.Card(rarity: any): string
	return Shared.Get(rarity).Card
end

-- Colour to tint a rarity's card with (white = untinted; only rarities without card art have one).
function Shared.Tint(rarity: any): Color3
	return Shared.Get(rarity).Tint or Color3.new(1, 1, 1)
end

-- Rarity colour as a top-to-bottom gradient (light -> a darker shade), for name text that
-- wears a UIGradient.
function Shared.Gradient(rarity: any): ColorSequence
	local color = Shared.Color(rarity)
	local h, s, v = color:ToHSV()
	return ColorSequence.new(color, Color3.fromHSV(h, math.min(1, s * 1.15 + 0.05), v * 0.78))
end

-- 1 = Common ... (for sorting).
function Shared.Rank(rarity: any): number
	return Shared.Get(rarity).Order
end

-- Catch odds / income rule (used to fill Configs.Creatures; see the header).
-- `nth` = 1 for the first creature of this rarity in its stage, 2 for the next...
function Shared.CatchWeight(rarity: any, stage: number, nth: number?): number
	local band = Shared.Get(rarity).Weight
	local log = band[1] + (band[2] - band[1]) * (stage - 1) / 9 - Shared.WeightStep * ((nth or 1) - 1)
	return 10 ^ log
end

function Shared.MoneyPerSecond(rarity: any, stage: number): number
	return Shared.Get(rarity).Money * (1 + Shared.MoneyPerStage * (stage - 1))
end

return Shared
