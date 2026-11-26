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

		CreatureVariants.Roll()                 -> traits { mutation, size, sizeMultiplier }
		CreatureVariants.Key(id, traits)        -> key
		CreatureVariants.Parse(key)             -> { id, mutation, size, sizeMultiplier }? (nil if malformed)
		CreatureVariants.BaseOf(key)            -> catalog id part
		CreatureVariants.MoneyMultiplier(key)   -> mutation + size - 1
		CreatureVariants.Prefix(key)            -> "Gold BIG" ("" for plain)
		CreatureVariants.ApplyLook(model, key, scale) -- recolour, and (scale = true) resize
]]

local Shared = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

-- Server only: one independent roll of each.
function Shared.Roll(random: Random?): Traits
	local rng = random or Random.new()
	local mutation = pick(Config.Mutations, rng)
	local size = pick(Config.Sizes, rng)
	local multiplier = size.Multiplier
	if size.OpenEnded then
		local steps = -math.log(1 - rng:NextNumber()) * Config.InfiniteMeanSteps
		multiplier = math.min(round2(size.Multiplier * Config.InfiniteStep ^ steps), Config.InfiniteMax)
	end
	return { mutation = mutation.Id, size = size.Id, sizeMultiplier = multiplier }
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
		if not multiplier or multiplier ~= multiplier or multiplier < size.Multiplier or multiplier > Config.InfiniteMax then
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

-- How much bigger the model looks: size multiplier ^ Configs.Variants.VisualExponent.
function Shared.VisualMultiplier(key: string): number
	return Shared.SizeMultiplier(key) ^ Config.VisualExponent
end

-- Money: mutation and size add (x1.5 Gold + x1.5 BIG = x2).
function Shared.MoneyMultiplier(key: string): number
	local variant = Shared.Parse(key)
	if not variant then
		return 1
	end
	return variant.mutation.Multiplier + variant.sizeMultiplier - 1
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
-- details (eyes, stripes) still read. Rainbow paints hue bands nose to tail.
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
function Shared.ApplyLook(model: Model, key: string, scale: boolean?)
	local variant = Shared.Parse(key)
	if not variant then
		return
	end
	Shared.Recolor(model, variant.mutation)
	if scale and variant.sizeMultiplier ~= 1 then
		model:ScaleTo(model:GetScale() * variant.sizeMultiplier ^ Config.VisualExponent)
	end
	model:SetAttribute("Mutation", variant.mutation.Id)
	model:SetAttribute("Size", variant.size.Id)
	model:SetAttribute("SizeMultiplier", variant.sizeMultiplier)
end

return Shared
