--[[
	Progression tests. Not synced by Rojo (outside src/). Run in Studio's Edit DataModel via the
	command bar or MCP execute_luau: paste this file; it returns a report string.
	Requires fresh clones so edits are picked up without restarting Studio.
]]

local RS = game:GetService("ReplicatedStorage")

local function fresh(module: ModuleScript)
	local copy = module:Clone()
	copy.Parent = module.Parent
	local ok, result = pcall(require, copy)
	copy:Destroy()
	assert(ok, result)
	return result
end

local Progression = fresh(RS.Scripts.Progression)
local NumberFormat = fresh(RS.Scripts.NumberFormat)
local StagesConfig = fresh(RS.Configs.Stages)
local ProgressionConfig = fresh(RS.Configs.Progression)
local TrainingZones = fresh(RS.Configs.TrainingZones)

local lines, passed, failed = {}, 0, 0
local function check(name: string, ok: boolean, detail: any?)
	if ok then
		passed += 1
	else
		failed += 1
		table.insert(lines, `FAIL {name}{if detail ~= nil then " :: " .. tostring(detail) else ""}`)
	end
end
local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-9) * math.max(1, math.abs(b))
end

local P = Progression
local stages = StagesConfig.List

-- Start
check("level 1 power", P:GetPower(1) == 18)
check("level 2 power", P:GetPower(2) == 23)
check("level 0 clamps to 1", P:GetPower(0) == 18)
check("power from level 101", P:GetPower(101) == 518)
check("stage count from config", #P.Stages == #stages)

-- Fractional stage position (power units: the Throw Food For Animals lane, PowerStart / PowerLength)
check("before first stage", P:GetStagePosition(0) == 0 and P:GetStagePosition(-50) == 0)
check("start stage 1", P:GetStagePosition(5) == 0)
check("half stage 1", near(P:GetStagePosition(5 + 84), 0.5))
check("start stage 2", P:GetStagePosition(173) == 1)
check("half stage 2", near(P:GetStagePosition(257), 1.5))
check("start stage 3", P:GetStagePosition(341) == 2)
check("start stage 6 (190 long)", P:GetStagePosition(845) == 5 and near(P:GetStagePosition(940), 5.5))
check("half stage 10", near(P:GetStagePosition(1755 + 145), 9.5))
check("end of stage 10", P:GetStagePosition(2045) == 10)
check("past content clamps", P:GetStagePosition(1e9) == 10)
check("initial position dynamic", near(P.InitialPosition, (18 - 5) / 168), P.InitialPosition)

-- Power -> world distance: same fraction of the same stage
check("stage 1 start in world", near(P:GetDistanceForPower(5), 2))
check("half stage 2 in world", near(P:GetDistanceForPower(257), 281 + 140))
check("half stage 6 in world", near(P:GetDistanceForPower(940), 1401 + 140))
check("before stage 1 scales", near(P:GetDistanceForPower(2.5), 1))
check("cast clamps to the world end", P:GetCastDistance(100000, 20) == P:GetContentEnd() - 1)
check("level 28 perfect throw reaches stage 2", P:GetStageIndex(P:GetCastDistance(28, 20)) == 2 and P:GetStageIndex(P:GetCastDistance(27, 20)) == 1)
check("XP 1 -> 129 = 54.8K (Throw Food For Animals)", math.abs(P:GetXPBetweenLevels(1, 129) - 54786) < 100, P:GetXPBetweenLevels(1, 129))

-- Geometric interpolation
local pace = ProgressionConfig.Pace
check("pace at 0", near(P:GetPaceMultiplier(0), pace[1]))
check("pace geometric mid stage 1", near(P:GetPaceMultiplier(0.5), math.sqrt(pace[1] * pace[2])))
check("pace stage 2 at 0.25", near(P:GetPaceMultiplier(1.25), pace[2] ^ 0.75 * pace[3] ^ 0.25))
check("pace not linear", not near(P:GetPaceMultiplier(0.5), (pace[1] + pace[2]) / 2))
check("pace end of stage 10", near(P:GetPaceMultiplier(10), pace[11]))
check("pace continuous at boundary", near(P:GetPaceMultiplier(1 - 1e-12), P:GetPaceMultiplier(1), 1e-9))

-- XP formula + rounding (independent re-derivation)
local function expected(level: number): number
	local pos = P:GetStagePosition(18 + 5 * (level - 1)) -- power units
	local i = math.clamp(math.floor(pos) + 1, 1, #stages)
	local d = math.clamp(pos - (i - 1), 0, 1)
	local m = pace[i] ^ (1 - d) * pace[i + 1] ^ d
	return math.max(1, math.floor(32.5 * 4 ^ (pos - P.InitialPosition) * m + 0.5))
end
local formulaOk = true
for level = 1, 700 do
	if P:GetRequiredXP(level) ~= expected(level) then
		formulaOk = false
		table.insert(lines, `  mismatch at level {level}: {P:GetRequiredXP(level)} vs {expected(level)}`)
		break
	end
end
check("required XP matches formula, levels 1-700", formulaOk)
local wholeOk = true
for level = 1, 700 do
	local r = P:GetRequiredXP(level)
	if r ~= math.floor(r) or r < 1 then
		wholeOk = false
	end
end
check("required XP whole and >= 1", wholeOk)
local tiny = P.new(stages, table.clone(ProgressionConfig))
tiny.BaseXP = 1e-6
check("minimum 1 XP", tiny:GetRequiredXP(1) == 1)

-- Levelling
local r1 = P:GetRequiredXP(1)
local lv, xp, gained, done = P:ApplyXp(1, 0, r1 + 3)
check("carry over", lv == 2 and xp == 3 and gained == 1 and done, `{lv} {xp}`)
lv, xp = P:ApplyXp(1, 0, r1 - 1)
check("not enough stays", lv == 1 and xp == r1 - 1)
local to10 = P:GetXPBetweenLevels(1, 10)
local leftover = P:GetRequiredXP(10) - 1 -- just short of another level
lv, xp, gained = P:ApplyXp(1, 0, to10 + leftover)
check("multi level up", lv == 10 and xp == leftover and gained == 9, `{lv} {xp} {gained}`)
lv, xp = P:ApplyXp(1, 0, to10)
check("exact boundary", lv == 10 and xp == 0)
lv, xp, gained, done = P:ApplyXp(1, 0, P:GetXPBetweenLevels(1, 50), 5)
check("step cap pauses", lv == 6 and not done, `{lv}`)
local guard = 0
while not done and guard < 100 do
	lv, xp, gained, done = P:ApplyXp(lv, xp, 0, 5)
	guard += 1
end
check("step cap resumes to same result", lv == 50 and xp == 0, `{lv} {xp}`)
local capped = P.new(stages, table.clone(ProgressionConfig))
capped.MaxLevel = 5
lv, xp = capped:ApplyXp(1, 0, 1e9)
check("configured level cap holds XP", lv == 5 and xp > 0, `{lv} {xp}`)

-- Invalid awards
for _, bad in { 0, -1, 0 / 0, math.huge, -math.huge, 1e16, "10", nil, {} } do
	check(`reject award {tostring(bad)}`, not P:IsValidXpAward(bad))
end
check("accept award 1", P:IsValidXpAward(1))
check("accept fractional award", P:IsValidXpAward(0.5))
lv, xp = P:ApplyXp(3, 0 / 0, 0 / 0)
check("NaN balance repaired", lv == 3 and xp == 0)

-- Training rewards (unchanged, separate from requirements)
local tiers = {}
for tier = 1, TrainingZones.MaxTier do
	tiers[tier] = TrainingZones.XpFor(tier)
end
check("training tiers double", tiers[1] == 1 and tiers[2] == 2 and tiers[5] == 16 and tiers[TrainingZones.MaxTier] == 2 ^ (TrainingZones.MaxTier - 1), table.concat(tiers, ","))
check("one zone per tier", #TrainingZones.List == TrainingZones.MaxTier)
local before = P:GetRequiredXP(37)
local zonesMore = fresh(RS.Configs.TrainingZones)
local nextTier = zonesMore.MaxTier + 1
zonesMore.MaxTier = nextTier
table.insert(zonesMore.List, { Tier = nextTier, Id = "TestZone", DisplayName = "Test Zone" })
check("extra zone via config", zonesMore.XpFor(nextTier) == 2 ^ (nextTier - 1))
check("extra zone leaves requirements", P:GetRequiredXP(37) == before)
check("multiplied award", P:IsValidXpAward(TrainingZones.XpFor(5) * 2))

-- Beyond the final stage
local endLevel = math.ceil((stages[#stages].PowerStart + stages[#stages].PowerLength - 18) / 5) + 1
check("plateau after content", P:GetRequiredXP(endLevel) == P:GetRequiredXP(endLevel + 1000))

-- Appending stages keeps existing requirements
local extended = table.clone(stages)
for i = 1, 7 do
	local last = extended[#extended]
	table.insert(extended, { Name = `Future {i}`, Start = last.Start + last.Length, Length = 280,
		PowerStart = last.PowerStart + last.PowerLength, PowerLength = 300 })
end
local P17 = P.new(extended, ProgressionConfig)
local sameOk = true
for level = 1, endLevel - 1 do
	if P17:GetRequiredXP(level) ~= P:GetRequiredXP(level) then
		sameOk = false
	end
end
check("appended stages keep old requirements", sameOk)
check("appended stage recognised", P17:GetStagePosition(2045 + 150) == 10.5)
check("appended stage uses Pace[11..12]", near(P17:GetPaceMultiplier(10.5), math.sqrt(pace[11] * pace[12])))
local tooMany = table.clone(extended)
table.insert(tooMany, { Name = "F18", Start = 4761, Length = 280, PowerStart = 4145, PowerLength = 300 })
table.insert(tooMany, { Name = "F19", Start = 5041, Length = 280, PowerStart = 4445, PowerLength = 300 })
check("19 stages need more pace values", not pcall(P.new, tooMany, ProgressionConfig))

-- Precision
local maxReq17 = P17:GetRequiredXP(math.ceil((4145 - 18) / 5) + 5)
check("17-stage max requirement < 2^53", maxReq17 < 2 ^ 53, maxReq17)
check("XP balance arithmetic exact at max", (maxReq17 - 1) + 1 == maxReq17)

-- Number formatting (display only)
local fmt = {
	{ 999, "999" },
	{ 1000, "1K" },
	{ 1250, "1.2K" },
	{ 999999, "999.9K" },
	{ 1e6, "1M" },
	{ 2.5e9, "2.5B" },
	{ 3e12, "3T" },
	{ 4.56e15, "4.5Qa" },
	{ 7e18, "7Qi" },
	{ 1.2e21, "1.2Sx" },
}
for _, case in fmt do
	local got = NumberFormat.Abbreviate(case[1])
	check(`format {case[1]}`, got == case[2], got)
end
check("commas", NumberFormat.Commas(1234567) == "1,234,567")

table.insert(lines, 1, `Progression tests: {passed} passed, {failed} failed`)
return table.concat(lines, "\n")
