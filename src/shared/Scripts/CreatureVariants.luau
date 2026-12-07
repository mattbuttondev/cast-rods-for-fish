--[[
	CreatureVariants
	Mutations and sizes (Configs.Variants) on a caught creature.

	A creature you own is identified by a "variant key":
		"Tadpole"                      no mutation, normal size (the plain catalog id)
		"Tadpole|Gold|Big"             Gold, BIG
		"Tadpole|None|Infinite|52.31"  INFINITE carries its rolled multiplier
	Inventory keys, hotbar tools (CreatureId attribute), plot pets and remotes all use these
	keys; FishingCreatures accepts a key wherever it takes an id and resolves the base
	creature itself.

		CreatureVariants.Roll(random?, rolls?)  -> traits { mutation, size, sizeMultiplier }
		                                           (rolls > 1: best mutation and best size of that many)
		CreatureVariants.Key(id, traits)        -> key
		CreatureVariants.Parse(key)             -> { id, mutation, size, sizeMultiplier }? (nil if malformed)
		CreatureVariants.BaseOf(key)            -> catalog id part
		CreatureVariants.MoneyMultiplier(key)   -> mutation x size ^ 1.8
		CreatureVariants.Prefix(key)            -> "Gold BIG" ("" for plain)
		CreatureVariants.ApplyLook(model, key, scale) -- recolour, and (scale = true) resize
]]

local Shared = {}
Shared.RainbowGradientTag = "RainbowCreatureGradient"

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Variants"))

export type Traits = { mutation: string, size: string, sizeMultiplier: number }
export type Variant = {
	id: string,
	mutation: any, -- Configs.Variants.Mutations entry
	size: any, -- Configs.Variants.Sizes entry
	sizeMultiplier: number,
}

Shared.Config = Config
local SEP = "|"

local function pick(list: { any }, random: Random): any
	local roll = random:NextNumber() * 100
	for _, entry in list do
		roll -= entry.Chance
		if roll < 0 then
			return entry
		end
	end
	return list[1]
end

local function round2(value: number): number
	return math.floor(value * 100 + 0.5) / 100
end

local function rank(list: { any }, entry: any): number
	return table.find(list, entry) or 0
end

local function rollSize(rng: Random): (any, number)
	local size = pick(Config.Sizes, rng)
	local multiplier = size.Multiplier
	if size.OpenEnded then
		local steps = 0
		while Config.InfiniteBaseSteps + steps < Config.InfiniteMaxSteps and rng:NextNumber() < Config.InfiniteStepChance do
			steps += 1
		end
		multiplier = math.min(round2(size.Multiplier * Config.InfiniteStep ^ steps), Config.InfiniteMax)
	end
	return size, multiplier
end

-- Server only: one independent roll of each. `rolls` > 1 (a rainbow worm's lucky cast) rolls
-- the mutation and the size that many times each and keeps the best of each (the rarer
-- mutation; the bigger size, the larger multiplier for INFINITE).
function Shared.Roll(random: Random?, rolls: number?): Traits
	local rng = random or Random.new()
	local count = math.max(1, math.floor(rolls or 1))
	local mutation = pick(Config.Mutations, rng)
	local size, multiplier = rollSize(rng)
	for _ = 2, count do
		local otherMutation = pick(Config.Mutations, rng)
		if rank(Config.Mutations, otherMutation) > rank(Config.Mutations, mutation) then
			mutation = otherMutation
		end
		local otherSize, otherMultiplier = rollSize(rng)
		if rank(Config.Sizes, otherSize) > rank(Config.Sizes, size)
			or (otherSize == size and otherMultiplier > multiplier) then
			size, multiplier = otherSize, otherMultiplier
		end
	end
	return { mutation = mutation.Id, size = size.Id, sizeMultiplier = multiplier }
end

-- The same traits one size up (Normal -> BIG -> ... -> INFINITE; INFINITE grows x InfiniteStep).
function Shared.SizeUp(traits: Traits): Traits
	local size = Config.SizeById[traits.size] or Config.Sizes[1]
	local index = rank(Config.Sizes, size)
	local nextSize = Config.Sizes[index + 1]
	local multiplier
	if nextSize then
		size, multiplier = nextSize, nextSize.Multiplier
	else
		multiplier = math.min(round2((tonumber(traits.sizeMultiplier) or size.Multiplier) * Config.InfiniteStep), Config.InfiniteMax)
	end
	return { mutation = traits.mutation, size = size.Id, sizeMultiplier = multiplier }
end

function Shared.BaseOf(key: string): string
	local base = string.split(key, SEP)[1]
	return base
end

-- Canonical key for a creature id + traits (plain id when there's nothing to add).
function Shared.Key(id: string, traits: Traits?): string
	if not traits then
		return id
	end
	local mutation = Config.MutationById[traits.mutation] or Config.Mutations[1]
	local size = Config.SizeById[traits.size] or Config.Sizes[1]
	if mutation.Id == "None" and size.Id == "Normal" then
		return id
	end
	local key = id .. SEP .. mutation.Id .. SEP .. size.Id
	if size.OpenEnded then
		local multiplier = tonumber(traits.sizeMultiplier) or size.Multiplier
		multiplier = math.clamp(round2(multiplier), size.Multiplier, Config.InfiniteMax)
		key ..= SEP .. string.format("%.2f", multiplier)
	end
	return key
end

-- nil for a malformed key (unknown mutation/size, bad multiplier). Doesn't check the id.
function Shared.Parse(key: any): Variant?
	if typeof(key) ~= "string" or key == "" then
		return nil
	end
	local parts = string.split(key, SEP)
	local id = parts[1]
	if id == "" then
		return nil
	end
	if #parts == 1 then
		return { id = id, mutation = Config.Mutations[1], size = Config.Sizes[1], sizeMultiplier = 1 }
	end
	local mutation = Config.MutationById[parts[2]]
	local size = Config.SizeById[parts[3]]
	if not mutation or not size then
		return nil
	end
	local multiplier = size.Multiplier
	if size.OpenEnded then
		multiplier = tonumber(parts[4]) :: number
		if not multiplier or multiplier ~= multiplier or multiplier < size.Multiplier or multiplier > Config.InfiniteMax + 0.01 then
			return nil
		end
	elseif #parts > 3 then
		return nil
	end
	return { id = id, mutation = mutation, size = size, sizeMultiplier = multiplier }
end

-- Same key written canonically (so "Tadpole|None|Normal" and "Tadpole" are one thing), or nil.
function Shared.Canonical(key: any): string?
	local variant = Shared.Parse(key)
	if not variant then
		return nil
	end
	return Shared.Key(variant.id, {
		mutation = variant.mutation.Id,
		size = variant.size.Id,
		sizeMultiplier = variant.sizeMultiplier,
	})
end

function Shared.TraitsOf(key: string): Traits?
	local variant = Shared.Parse(key)
	if not variant then
		return nil
	end
	return { mutation = variant.mutation.Id, size = variant.size.Id, sizeMultiplier = variant.sizeMultiplier }
end

function Shared.SizeMultiplier(key: string): number
	local variant = Shared.Parse(key)
	return if variant then variant.sizeMultiplier else 1
end

-- Probability of this exact result when the best of count identical rolls is kept.
local function bestOfChance(chance: number, rarer: number, count: number): number
	if count == 1 then
		return chance
	end
	local upper = math.clamp(1 - rarer, 0, 1)
	local lower = math.max(0, upper - chance)
	-- Factor upper^count - lower^count to retain precision for tiny chances.
	local factor = 0
	for i = 0, count - 1 do
		factor += upper ^ (count - 1 - i) * lower ^ i
	end
	return chance * factor
end

local function rarerChance(list: { any }, entry: any): number
	local chance = 0
	for i = rank(list, entry) + 1, #list do
		chance += list[i].Chance / 100
	end
	return chance
end

function Shared.RollChance(key: string, rolls: number?): number
	local variant = Shared.Parse(key)
	if not variant then
		return 0
	end
	local count = math.max(1, math.floor(rolls or 1))
	local sizeChance = variant.size.Chance / 100
	local rarerSize = rarerChance(Config.Sizes, variant.size)
	if variant.size.OpenEnded then
		local maxSteps = Config.InfiniteMaxSteps - Config.InfiniteBaseSteps
		local steps = math.clamp(math.round(math.log(variant.sizeMultiplier / variant.size.Multiplier) / math.log(Config.InfiniteStep)), 0, maxSteps)
		local rolledMultiplier = math.min(round2(variant.size.Multiplier * Config.InfiniteStep ^ steps), Config.InfiniteMax)
		if variant.sizeMultiplier ~= tonumber(string.format("%.2f", rolledMultiplier)) then
			return 0
		end
		sizeChance *= Config.InfiniteStepChance ^ steps
		if steps < maxSteps then
			rarerSize += sizeChance * Config.InfiniteStepChance
			sizeChance *= 1 - Config.InfiniteStepChance
		end
	end
	local mutationChance = variant.mutation.Chance / 100
	local rarerMutation = rarerChance(Config.Mutations, variant.mutation)
	return bestOfChance(mutationChance, rarerMutation, count) * bestOfChance(sizeChance, rarerSize, count)
end

-- How much rarer this key's mutation and size make the catch reveal's "1 in N": 1 / chance of
-- the mutation (unless None) x 1 / chance of the size (unless Normal), so a plain catch shows
-- its rarity's own odds. An INFINITE also counts each extra size-up (1 / InfiniteStepChance).
function Shared.OddsMultiplier(key: string): number
	local variant = Shared.Parse(key)
	if not variant then
		return 1
	end
	local multiplier = 1
	if variant.mutation.Id ~= "None" then
		multiplier *= 100 / variant.mutation.Chance
	end
	if variant.size.Id ~= "Normal" then
		multiplier *= 100 / variant.size.Chance
	end
	if variant.size.OpenEnded then
		local steps = math.max(0, math.round(math.log(variant.sizeMultiplier / variant.size.Multiplier) / math.log(Config.InfiniteStep)))
		multiplier /= Config.InfiniteStepChance ^ math.min(steps, Config.InfiniteMaxSteps - Config.InfiniteBaseSteps)
	end
	return multiplier
end

-- How much bigger the model looks: size multiplier (up to VisualMaxMultiplier) ^ VisualExponent.
function Shared.VisualMultiplier(key: string): number
	return math.min(Shared.SizeMultiplier(key), Config.VisualMaxMultiplier) ^ Config.VisualExponent
end

-- Money: mutation x size ^ MoneySizeExponent (Gold BIG = x1.5 x 1.5^1.8 = x3.1).
function Shared.MoneyMultiplier(key: string): number
	local variant = Shared.Parse(key)
	if not variant then
		return 1
	end
	return variant.mutation.Multiplier * variant.sizeMultiplier ^ Config.MoneySizeExponent
end

-- "Gold BIG", "INFINITE (x52.31)", "" for plain.
function Shared.Prefix(key: string): string
	local variant = Shared.Parse(key)
	if not variant then
		return ""
	end
	local words = {}
	if variant.mutation.Name ~= "" then
		table.insert(words, variant.mutation.Name)
	end
	if variant.size.Name ~= "" then
		local text = variant.size.Name
		if variant.size.OpenEnded then
			text ..= string.format(" (x%s)", (string.format("%.2f", variant.sizeMultiplier):gsub("%.?0+$", "")))
		end
		table.insert(words, text)
	end
	return table.concat(words, " ")
end

-- Mutation word ("Diamond"), or nil when there's no mutation.
function Shared.MutationText(key: string): string?
	local variant = Shared.Parse(key)
	if not variant or variant.mutation.Name == "" then
		return nil
	end
	return variant.mutation.Name
end

-- Size word ("BIG", "INFINITE (x52.31)"), or nil at normal size.
function Shared.SizeText(key: string): string?
	local variant = Shared.Parse(key)
	if not variant or variant.size.Name == "" then
		return nil
	end
	local text = variant.size.Name
	if variant.size.OpenEnded then
		text ..= string.format(" (x%s)", (string.format("%.2f", variant.sizeMultiplier):gsub("%.?0+$", "")))
	end
	return text
end

-- True for the Rainbow mutation (text shows a rainbow gradient).
function Shared.IsRainbow(key: string): boolean
	local variant = Shared.Parse(key)
	return variant ~= nil and variant.mutation.Rainbow == true
end

-- Colour shown for the mutation in text (nil = none; Rainbow uses a gold stand-in).
function Shared.MutationColor(key: string): Color3?
	local variant = Shared.Parse(key)
	if not variant or variant.mutation.Id == "None" then
		return nil
	end
	return variant.mutation.Color or Color3.fromRGB(255, 120, 220)
end

------------------------------------------------------------------------
-- Look
------------------------------------------------------------------------

local function luminance(color: Color3): number
	return 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
end

-- Recolours every part toward the mutation colour, keeping each block's light/dark so the
-- details (eyes, stripes) still read. Rainbow viewport previews use a still gradient.
function Shared.Recolor(model: Model, mutation: any)
	if not mutation or mutation.Id == "None" then
		return
	end
	local parts = {}
	local minX, maxX = math.huge, -math.huge
	local pivot = model:GetPivot()
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(parts, part)
			local x = pivot:PointToObjectSpace(part.Position).X
			minX, maxX = math.min(minX, x), math.max(maxX, x)
		end
	end
	local span = math.max(maxX - minX, 1e-3)
	for _, part in parts do
		local lum = luminance(part.Color)
		if mutation.Rainbow then
			local along = (pivot:PointToObjectSpace(part.Position).X - minX) / span
			part.Color = Color3.fromHSV((along * 1.2) % 1, 0.78, math.clamp(0.45 + 0.7 * lum, 0, 1))
		else
			local k = 0.3 + 0.95 * lum
			local c = mutation.Color
			part.Color = Color3.new(math.clamp(c.R * k, 0, 1), math.clamp(c.G * k, 0, 1), math.clamp(c.B * k, 0, 1))
		end
	end
end

-- Recolours for the mutation and, if `scale`, grows the model by the visual size multiplier
-- (about its pivot). Call before welding / anchoring changes.
function Shared.ApplyLook(model: Model, key: string, scale: boolean?, preview: boolean?)
	local variant = Shared.Parse(key)
	if not variant then
		return
	end
	if not variant.mutation.Rainbow or preview then
		Shared.Recolor(model, variant.mutation)
	end
	if scale and variant.sizeMultiplier ~= 1 then
		model:ScaleTo(model:GetScale() * math.min(variant.sizeMultiplier, Config.VisualMaxMultiplier) ^ Config.VisualExponent)
	end
	model:SetAttribute("Mutation", variant.mutation.Id)
	model:SetAttribute("Size", variant.size.Id)
	model:SetAttribute("SizeMultiplier", variant.sizeMultiplier)
	if variant.mutation.Rainbow and not preview then
		CollectionService:AddTag(model, Shared.RainbowGradientTag)
	end
end

return Shared
