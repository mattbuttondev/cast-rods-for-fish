--[[
	Plots
	Lobby plot pads: five claimable plots, each with six fence tiers.
	Tier templates are the StudFence models already on the pads (sorted small → large), plus
	tier 6 (Diamond) from ServerStorage.ExtraPlotFences (FenceTier attribute).
	The walk path (Base parts) is separate scenery and does not change with tier.
	Training ponds are Configs.TrainingZones (separate upgrade from fence tier).
]]

local Local = {}
local Shared = {}

Shared.MaxTier = 6
Shared.DefaultTier = 1

-- The full fence footprint accepts placement, including the edge of the boundary.
function Shared.PlacementFrame(plot: Model): (CFrame, Vector3)
	local fence = plot:FindFirstChild("StudFence")
	if fence and fence:IsA("Model") then
		return fence:GetBoundingBox()
	end
	return plot:GetPivot(), Vector3.new(24, 8, 24)
end

function Shared.InPlacementBounds(frame: CFrame, size: Vector3, position: Vector3): boolean
	local point = frame:PointToObjectSpace(position)
	-- Allow for rounding when a ray lands exactly on the fence.
	return math.abs(point.X) <= size.X * 0.5 + 0.01 and math.abs(point.Z) <= size.Z * 0.5 + 0.01
end

-- After sorting fences small→large, swap these 1-based ranks before naming TierN.
Shared.FenceRankSwap = { { 2, 3 } }

-- Placed pets are shown this many times their catch size (normal size x size-variant visual
-- multiplier)...
Shared.PetScale = 1.3
-- The display approaches its size tier's soft limit. PlotPetMotion keeps a pet's
-- centre inside the fence even when its model overhangs it.
Shared.PetDisplayMax = 90
Shared.PetDisplayMaxBySize = {
	Titanic = 94,
	Monstrous = 98,
	Cosmic = 102,
	Infinite = 106,
}
Shared.PetDisplaySoftness = 3

-- Outline around pets you own on a plot (client Highlight).
Shared.PetHighlight = {
	Outline = Color3.fromRGB(0, 0, 0),
	Fill = Color3.fromRGB(0, 0, 0),
	OutlineTransparency = 0,
	FillTransparency = 1,
}

-- Overhead billboard on owned pets (mutation / name / size / income). Sized in studs, so it is a fixed size in the
-- world and looks smaller further away, like the pet does. Text sizes are fractions of the
-- label's height.
-- Lines: mutation (if any), name (rarity colour), size (if any), income. Each line is LineStuds
-- tall; text sizes are fractions of a line.
Shared.PetLabel = {
	MaxDistance = 140,
	StudWidth = 10.5,
	LineStuds = 1.15, -- tighter than the text so the lines sit close together
	Font = Font.fromEnum(Enum.Font.FredokaOne),
	NameTextScale = 0.91,
	TagTextScale = 0.78,
	IncomeTextScale = 1,
	-- Black outline thickness in pixels on StrokeTextSize-pixel text; it scales with the text, so
	-- the outline keeps the same look near and far.
	StrokeTextSize = 32,
	NameStroke = 6,
	IncomeStroke = 6,
	TagStroke = 4, -- mutation and size
	NameColor = Color3.fromRGB(255, 255, 255),
	SizeColor = Color3.fromRGB(255, 226, 110),
	IncomeColor = Color3.fromRGB(120, 255, 150),
}

-- Big billboard over a claimed plot: owner headshot, username, plot income. Sized in studs.
Shared.OwnerBillboard = {
	StudWidth = 28,
	StudHeight = 9,
	Height = 22, -- studs above the top of the fence
	MaxDistance = 300,
	Font = Font.fromEnum(Enum.Font.FredokaOne),
	NameColor = Color3.fromRGB(255, 255, 255),
	IncomeColor = Color3.fromRGB(120, 255, 150),
	Stroke = Color3.fromRGB(0, 0, 0),
	Ring = Color3.fromRGB(255, 255, 255),
	-- Scaled with the billboard. A fixed pixel width stays the same on screen while the
	-- sign shrinks, so the outline looks thicker the further away you stand.
	-- TextThickness is a fraction of the font size; RingThickness is a fraction of the headshot.
	TextThickness = 0.1,
	RingThickness = 0.04,
	-- Your own plot's billboard (client-side restyle, Controllers/PlotOwnerBillboard).
	SelfRing = Color3.fromRGB(255, 232, 130),
	SelfNameGradient = ColorSequence.new(Color3.fromRGB(255, 249, 205), Color3.fromRGB(255, 222, 110)),
}

-- How often placed pets pay out cash (seconds).
Shared.IncomeInterval = 1

-- Max placed pets allowed on a claimed plot at each tier.
Shared.MaxPetsForTier = {
	10,
	12,
	14,
	16,
	18,
	20,
}

function Shared.PetCap(tier: number): number
	local capped = math.clamp(math.floor(tier), 1, Shared.MaxTier)
	return Shared.MaxPetsForTier[capped] or Shared.MaxPetsForTier[1]
end

-- Price to upgrade FROM tier N to N+1 (shown on the plot's UpgradeSign).
Shared.UpgradeCosts = {
	40e6, -- -> 2
	200e12, -- -> 3
	50e18, -- -> 4
	100e21, -- -> 5
	15e24, -- -> 6 (max)
}

-- nil when already at max tier.
function Shared.UpgradeCost(tier: number): number?
	local capped = math.clamp(math.floor(tier), 1, Shared.MaxTier)
	if capped >= Shared.MaxTier then
		return nil
	end
	return Shared.UpgradeCosts[capped]
end

return Shared
