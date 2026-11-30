--[[
	Progression
	Level / XP / base power maths. Pure functions, shared by server (authority) and client (UI).
	Settings: Configs.Progression. Stage distances: Configs.Stages. Nothing here depends on how
	many stages or training zones exist; adding stages only adds entries to Configs.Stages.

		local Progression = require(Scripts.Progression)
		Progression:GetPower(level)              -- base power (level only, no boosts)
		Progression:GetStagePosition(power)      -- 0 = start of stage 1, 1.5 = halfway through stage 2
		Progression:GetDistanceForPower(power)   -- where in the world that power lands (studs)
		Progression:GetRequiredXP(level)         -- XP to go from level to level + 1
		Progression:GetXPBetweenLevels(a, b)     -- XP from level a to level b
		Progression:ApplyXp(level, xp, amount)   -- -> level, xp, levelsGained, finished
		Progression:GetProgress(level, xp)       -- 0..1 for the XP bar
		Progression:GetThrowPower(level, chosen)  -- power a throw uses (the PowerSlider choice, capped)
		Progression:GetCastDistance(level, bonus, chosen) -- studs a cast flies (throw power + meter bonus)
		Progression:GetStageIndex(distance)       -- which stage (1..n) a world distance lands in

	Power and distance are different units: power (18 at level 1, +5 a level) is placed in a
	stage by the stage's PowerStart / PowerLength (the Throw Food For Animals lane), and the
	cast lands that same fraction of the way through the stage's world Start / Length. Stages
	without PowerStart use their world Start / Length for both.

	Progression.new(stages, settings) builds a separate calculator (used by tests to try
	extra stages without touching the real config).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Configs = ReplicatedStorage:WaitForChild("Configs")
local StagesConfig = require(Configs:WaitForChild("Stages"))
local ProgressionConfig = require(Configs:WaitForChild("Progression"))

local Progression = {}
Progression.__index = Progression

-- Doubles hold every integer exactly only up to here.
Progression.MAX_EXACT_INTEGER = 2 ^ 53

export type Stage = { Name: string, Start: number, Length: number, PowerStart: number?, PowerLength: number?, [any]: any }
export type Settings = {
	BasePower: number,
	PowerPerLevel: number,
	BaseXP: number,
	XPPerStage: number,
	Pace: { number },
	EndOfContent: string?,
	MaxLevel: number?,
	MaxXpPerAward: number?,
	MaxLevelUpsPerStep: number?,
}

local function isFinite(value: any): boolean
	return typeof(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

------------------------------------------------------------------------
-- End-of-content behaviour: what the stage position does past the last stage's end.
-- Kept apart from the core formula so it can change on its own later.
------------------------------------------------------------------------
local END_OF_CONTENT = {
	-- Hold at the very end of the last stage. No made-up stage distances.
	Clamp = function(stageIndex: number, _depth: number): number
		return stageIndex
	end,
}

function Progression.new(stages: { Stage }, settings: Settings)
	assert(typeof(stages) == "table" and #stages > 0, "Progression: no stages configured")
	for index, stage in stages do
		assert(isFinite(stage.Start), `Progression: stage {index} has no valid Start`)
		assert(isFinite(stage.Length) and stage.Length > 0, `Progression: stage {index} needs Length > 0`)
		local previous = stages[index - 1]
		if previous then
			assert(
				stage.Start >= previous.Start + previous.Length - 1e-6,
				`Progression: stage {index} ({stage.Name}) starts before stage {index - 1} ends`
			)
		end
	end

	local pace = settings.Pace
	assert(
		typeof(pace) == "table" and #pace >= #stages + 1,
		`Progression: {#stages} stages need {#stages + 1} pace values but Configs.Progression.Pace has {if typeof(
			pace
		) == "table" then #pace else 0}. Add pacing values for the new stages.`
	)
	for index, value in pace do
		assert(isFinite(value) and value > 0, `Progression: Pace[{index}] must be a positive number`)
	end
	assert(isFinite(settings.BaseXP) and settings.BaseXP > 0, "Progression: BaseXP must be > 0")
	assert(isFinite(settings.XPPerStage) and settings.XPPerStage > 0, "Progression: XPPerStage must be > 0")
	assert(isFinite(settings.BasePower), "Progression: BasePower must be a number")
	assert(isFinite(settings.PowerPerLevel), "Progression: PowerPerLevel must be a number")

	local endMode = settings.EndOfContent or "Clamp"
	local self = setmetatable({
		Stages = stages,
		Settings = settings,
		Pace = pace,
		BasePower = settings.BasePower,
		PowerPerLevel = settings.PowerPerLevel,
		BaseXP = settings.BaseXP,
		XPPerStage = settings.XPPerStage,
		MaxLevel = settings.MaxLevel,
		MaxXpPerAward = settings.MaxXpPerAward or Progression.MAX_EXACT_INTEGER,
		MaxLevelUpsPerStep = settings.MaxLevelUpsPerStep or 10000,
		CastMeterMaxPower = (settings :: any).CastMeterMaxPower or 20,
		_endOfContent = assert(END_OF_CONTENT[endMode], `Progression: unknown EndOfContent "{endMode}"`),
	}, Progression)
	-- Each stage's span in power units (PowerStart / PowerLength, else its world Start / Length).
	local lane = {}
	for index, stage in stages do
		local start = if isFinite(stage.PowerStart) then stage.PowerStart else stage.Start
		local length = if isFinite(stage.PowerLength) and (stage.PowerLength :: number) > 0 then stage.PowerLength else stage.Length
		lane[index] = { Start = start, Length = length }
	end
	self.Lane = lane
	self.InitialPosition = self:GetStagePosition(self.BasePower)
	return self
end

------------------------------------------------------------------------
-- Power and stage position
------------------------------------------------------------------------

function Progression.ClampLevel(self: any, level: number): number
	local whole = if isFinite(level) then math.max(1, math.floor(level)) else 1
	if self.MaxLevel then
		whole = math.min(whole, self.MaxLevel)
	end
	return whole
end

-- Base power from level alone (no boosts, equipment or other modifiers).
function Progression.GetPower(self: any, level: number): number
	return self.BasePower + self.PowerPerLevel * (self:ClampLevel(level) - 1)
end

-- Zero-based fractional stage position: (stage index - 1) + depth through that stage.
function Progression.GetStagePosition(self: any, power: number): number
	local lane = self.Lane
	local last = #lane
	for index = last, 1, -1 do
		local stage = lane[index]
		if power >= stage.Start then
			local depth = (power - stage.Start) / stage.Length
			if index == last and depth > 1 then
				return self._endOfContent(index, depth)
			end
			return (index - 1) + math.clamp(depth, 0, 1)
		end
	end
	return 0 -- before the first stage
end

-- World distance (studs from the cast stand) that `power` lands at: the same fraction through
-- the same stage as in power units. Short of stage 1 it scales linearly from the stand.
function Progression.GetDistanceForPower(self: any, power: number): number
	local lane, stages = self.Lane, self.Stages
	local first = lane[1]
	if power < first.Start then
		return math.max(power, 0) * stages[1].Start / math.max(first.Start, 1e-9)
	end
	for index = #lane, 1, -1 do
		local span = lane[index]
		if power >= span.Start then
			local depth = (power - span.Start) / span.Length
			if index < #lane then
				depth = math.min(depth, 1)
			end
			local stage = stages[index]
			return stage.Start + depth * stage.Length
		end
	end
	return 0
end

-- Index (1-based) of the stage a power value is in, or 0 before the first stage.
function Progression.GetStageIndex(self: any, power: number): number
	for index = #self.Stages, 1, -1 do
		if power >= self.Stages[index].Start then
			return index
		end
	end
	return 0
end

-- Geometric blend of the pace values either side of a stage position.
function Progression.GetPaceMultiplier(self: any, position: number): number
	local pace = self.Pace
	local stageCount = #self.Stages
	local index = math.clamp(math.floor(position) + 1, 1, stageCount)
	local depth = math.clamp(position - (index - 1), 0, 1)
	return math.exp(math.log(pace[index]) * (1 - depth) + math.log(pace[index + 1]) * depth)
end

-- Where the last configured stage ends (studs from the cast stand).
function Progression.GetContentEnd(self: any): number
	local last = self.Stages[#self.Stages]
	return last.Start + last.Length
end

-- How far a cast flies (world studs): base power plus the power meter's bonus (clamped to
-- 0 .. CastMeterMaxPower), placed in the world by GetDistanceForPower, stopping just short
-- of the end of the last stage.
-- Power a throw uses. `chosen` is the player's throw power from the power slider (Data
-- throwPower): kept between the level-1 power and their full power; nil / 0 = full power.
function Progression.GetThrowPower(self: any, level: number, chosen: number?): number
	local full = self:GetPower(level)
	if not isFinite(chosen) or (chosen :: number) <= 0 then
		return full
	end
	return math.clamp(chosen :: number, math.min(self:GetPower(1), full), full)
end

function Progression.GetCastDistance(self: any, level: number, meterBonus: number?, chosen: number?): number
	local bonus = if isFinite(meterBonus) then math.clamp(meterBonus :: number, 0, self.CastMeterMaxPower) else 0
	return math.min(self:GetDistanceForPower(self:GetThrowPower(level, chosen) + bonus), self:GetContentEnd() - 1)
end

------------------------------------------------------------------------
-- XP requirements
------------------------------------------------------------------------

-- XP needed to go from `level` to `level + 1`.
function Progression.GetRequiredXP(self: any, level: number): number
	local position = self:GetStagePosition(self:GetPower(level))
	local required = self.BaseXP
		* self.XPPerStage ^ (position - self.InitialPosition)
		* self:GetPaceMultiplier(position)
	return math.max(1, math.floor(required + 0.5))
end

-- Total XP to go from `fromLevel` up to `toLevel`.
function Progression.GetXPBetweenLevels(self: any, fromLevel: number, toLevel: number): number
	local total = 0
	for level = self:ClampLevel(fromLevel), math.floor(toLevel) - 1 do
		total += self:GetRequiredXP(level)
	end
	return total
end

------------------------------------------------------------------------
-- Awards and levelling
------------------------------------------------------------------------

-- A usable XP award: a finite number above 0 and within MaxXpPerAward.
function Progression.IsValidXpAward(self: any, amount: any): boolean
	return isFinite(amount) and amount > 0 and amount <= self.MaxXpPerAward
end

function Progression.IsAtMaxLevel(self: any, level: number): boolean
	return self.MaxLevel ~= nil and level >= self.MaxLevel
end

-- Adds `amount` to the balance and levels up while it covers the requirement; leftover XP
-- carries over. Stops after `maxSteps` level-ups (default MaxLevelUpsPerStep) so a huge
-- award can't stall the server: `finished` is false then, and calling again with amount 0
-- carries on. Returns the new level, new XP balance, levels gained and finished.
function Progression.ApplyXp(
	self: any,
	level: number,
	xp: number,
	amount: number,
	maxSteps: number?
): (number, number, number, boolean)
	level = self:ClampLevel(level)
	xp = if isFinite(xp) then math.max(0, xp) else 0
	if isFinite(amount) and amount > 0 then
		xp += amount
	end
	local limit = maxSteps or self.MaxLevelUpsPerStep
	local gained = 0
	while not self:IsAtMaxLevel(level) do
		local required = self:GetRequiredXP(level)
		if xp < required then
			break
		end
		if gained >= limit then
			return level, xp, gained, false
		end
		xp -= required
		level += 1
		gained += 1
	end
	return level, xp, gained, true
end

-- XP bar fill, 0..1.
function Progression.GetProgress(self: any, level: number, xp: number): number
	local required = self:GetRequiredXP(level)
	return math.clamp((if isFinite(xp) then xp else 0) / required, 0, 1)
end

-- The game's calculator, built from Configs.Stages and Configs.Progression.
return Progression.new(StagesConfig.List, ProgressionConfig)
