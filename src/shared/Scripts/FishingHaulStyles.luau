--[[
	FishingHaulStyles
	How a hooked creature is brought out of the water. It goes by the creature's size (its
	largest dimension in studs: Configs.Creatures.NormalSize, times the catch's visual size
	multiplier), up the ladder in Configs.HaulStyles.SizeLadder:
		flick            Cast Pull: a quick yank on the rod
		tugOfWar         Struggle Cast Pull: it fights first, then is heaved out on the rod
		crane            a crane drives in and winches it out
		helicopter       a helicopter flies in and lifts it out
		cargoHelicopter  a twin-rotor cargo helicopter lifts it out
		ufo              a UFO's tractor beam floats it up
	A HaulStyle on Configs.Creatures (vacuum for slimes and slugs, magnet for metal ones) wins
	over the size.

	Timings live in Configs.HaulStyles.

	local style = FishingHaulStyles.ForCreature(id)
	local size = FishingHaulStyles.SizeOf(id)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Local = {}
local Shared = {}

local CreaturesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Creatures"))
local HaulStyles = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("HaulStyles"))

Local.Styles = HaulStyles.Styles
Local.Sizes = {} -- id -> largest dimension at normal size (cached)

Shared.Styles = Local.Styles

-- The creature's largest dimension (studs) at its normal size.
function Shared.SizeOf(id: string): number
	local cached = Local.Sizes[id]
	if cached then
		return cached
	end
	-- Normal size is the largest dimension already (Configs.Creatures.NormalSize).
	local size = CreaturesConfig.NormalSize(CreaturesConfig.Get(id))
	Local.Sizes[id] = size
	return size
end

-- `scale`: the catch's visual size multiplier (Configs.Variants); a bigger catch climbs the ladder.
function Shared.ForCreature(id: string, scale: number?)
	local entry = CreaturesConfig.Get(id)
	local override = entry and entry.HaulStyle
	if typeof(override) == "string" and (Local.Styles :: any)[override] then
		return (Local.Styles :: any)[override]
	end
	local size = Shared.SizeOf(id) * (if typeof(scale) == "number" and scale > 0 then scale else 1)
	for _, step in HaulStyles.SizeLadder do
		if size < step[1] then
			return (Local.Styles :: any)[step[2]] or Local.Styles.flick
		end
	end
	return Local.Styles.flick
end

return Shared
