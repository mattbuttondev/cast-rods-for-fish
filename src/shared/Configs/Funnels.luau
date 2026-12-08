--[[
	Funnels
	One-time progression funnels sent to Roblox analytics (Creator Dashboard > Analytics >
	Funnels) by Services/Funnels through AnalyticsService:LogFunnelStepEvent. Each funnel is a
	list of steps in order; a player logs a step the first time they reach it (and every step
	before it they hadn't logged yet), once per account: the highest step logged is saved in
	Data.funnels[Name].

	Each funnel has:
		Name   the funnel name shown on the dashboard (don't rename a live funnel: it would
		       start a new one, and Data.funnels is keyed by it)
		Steps  { { Value, Name } } in order; Value is what the player's progress is compared to
		       (minutes, stage, bait level, zone tier, level, plot tier), Name is the step label

	Progress per funnel (Services/Funnels):
		TutorialCompletion tutorial started and completed steps (Data.tutorialCompletedSteps)
		PlaytimeV2        total seconds played (Data.totalPlaytime + this session)
		StageProgression  furthest stage a cast has landed in (Data.bestStage)
		BaitProgression   highest shop level of an owned bait (Data.ownedBaits; Earthworm = 1)
		TrainingZone      training zone tier (Data.zoneTier; 0 = none yet)
		LevelProgression  player level (Data.level)
		PlotProgression   plot fence tier (Data.plotTier; 1 = starter)

	Steps for baits, zones and stages are built from their configs, so adding one there adds a
	step here (always at the end; never insert in the middle of a live funnel).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Configs = ReplicatedStorage:WaitForChild("Configs")
local StagesConfig = require(Configs:WaitForChild("Stages"))
local BaitsConfig = require(Configs:WaitForChild("Baits"))
local TrainingZonesConfig = require(Configs:WaitForChild("TrainingZones"))
local PlotsConfig = require(Configs:WaitForChild("Plots"))
local TutorialConfig = require(Configs:WaitForChild("Tutorial"))

local Shared = {}

-- How often every player's progress is checked (seconds), and the most steps one player logs
-- per check (a returning player catching up on many steps is spread over a few checks).
Shared.CheckEvery = 2
Shared.MaxStepsPerCheck = 10

export type Step = { Value: number, Name: string }
export type Funnel = { Key: string, Name: string, Steps: { Step } }

local PLAYTIME_MINUTES = { 30, 40, 50, 60, 90, 120 }
local PLAYTIME_HOURS = { 3, 4, 5, 6, 7, 8, 9, 10, 15, 20, 25, 50 }
local LEVELS = {
	1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100,
	150, 200, 250, 300, 350, 400, 450, 500, 600, 700, 800, 900, 1000, 1250, 1500, 1750, 2000,
}

local function steps(values: { number }, label: (number, number) -> string): { Step }
	local list = {}
	for index, value in values do
		table.insert(list, { Value = value, Name = label(value, index) })
	end
	return list
end

local playtimeSteps = { { Value = 30, Name = "00:30" } }
for minute = 1, 20 do
	table.insert(playtimeSteps, { Value = minute * 60, Name = string.format("%d:00", minute) })
end
for _, minutes in PLAYTIME_MINUTES do
	table.insert(playtimeSteps, { Value = minutes * 60, Name = `{minutes}m` })
end
for _, hours in PLAYTIME_HOURS do
	table.insert(playtimeSteps, { Value = hours * 3600, Name = `{hours}h` })
end

local sessionPlaytimeMinutes = {}
for minute = 1, 20 do
	table.insert(sessionPlaytimeMinutes, minute)
end
table.insert(sessionPlaytimeMinutes, 25)

local sessionPlaytimeSteps = {
	{ Value = 0, Name = "0:00" },
	{ Value = 30, Name = "0:30" },
}
for _, minutes in sessionPlaytimeMinutes do
	table.insert(sessionPlaytimeSteps, { Value = minutes * 60, Name = `{minutes}m` })
end
-- Session thresholds use seconds and are tracked independently of saved funnel progress.
Shared.SessionPlaytime = { Name = "Session Playtime", Steps = sessionPlaytimeSteps }


local sessionPlaytimeMinutes = {}
for minute = 1, 20 do
	table.insert(sessionPlaytimeMinutes, minute)
end
table.insert(sessionPlaytimeMinutes, 25)

local sessionPlaytimeSteps = {
	{ Value = 0, Name = "0:00" },
	{ Value = 30, Name = "0:30" },
}
for _, minutes in sessionPlaytimeMinutes do
	table.insert(sessionPlaytimeSteps, { Value = minutes * 60, Name = `{minutes}m` })
end
-- Session thresholds use seconds and are tracked independently of saved funnel progress.
Shared.SessionPlaytime = { Name = "Session Playtime", Steps = sessionPlaytimeSteps }


local stageSteps = {}
for index, stage in StagesConfig.List do
	table.insert(stageSteps, { Value = index, Name = `Stage {index}: {stage.Name}` })
end

local baitSteps = {}
for _, bait in BaitsConfig.List do
	table.insert(baitSteps, { Value = bait.Level, Name = `Bait {bait.Level}: {bait.Name}` })
end

local zoneSteps = {}
for tier = 1, TrainingZonesConfig.MaxTier do
	table.insert(zoneSteps, { Value = tier, Name = `Zone {tier}: {TrainingZonesConfig.DisplayName(tier)}` })
end

local plotSteps = {}
for tier = 1, PlotsConfig.MaxTier do
	table.insert(plotSteps, { Value = tier, Name = `Plot Tier {tier}` })
end

local tutorial = TutorialConfig.Steps
local tutorialSteps = {
	{ Value = 1, Name = "Tutorial Started" },
	{ Value = tutorial.FirstCatch + 1, Name = "Caught First Animal" },
	{ Value = tutorial.PlaceAnimal + 1, Name = "Placed First Animal" },
	{ Value = tutorial.BuyZone + 1, Name = "Bought Training Zone" },
	{ Value = tutorial.StepOnZone + 1, Name = "Stepped on Training Zone" },
	{ Value = tutorial.ReachLevel + 1, Name = "Reached Training Goal" },
	{ Value = tutorial.PressStop + 1, Name = "Left Training Pad" },
	{ Value = tutorial.BuyBait + 1, Name = "Bought New Bait" },
	{ Value = tutorial.ThrowAgain + 1, Name = "Cast Again (Tutorial Complete)" },
}

Shared.List = {
	{ Key = "TutorialCompletion", Name = "Tutorial Completion", Steps = tutorialSteps },
	-- The original funnel used different step numbers and retains its own history.
	{ Key = "PlaytimeV2", Name = "Playtime V2", Steps = playtimeSteps },
	{ Key = "StageProgression", Name = "Stage Progression", Steps = stageSteps },
	{ Key = "BaitProgression", Name = "Bait Progression", Steps = baitSteps },
	{ Key = "TrainingZone", Name = "Training Zone Progression", Steps = zoneSteps },
	{ Key = "LevelProgression", Name = "Level Progression", Steps = steps(LEVELS, function(level)
		return `Level {level}`
	end) },
	{ Key = "PlotProgression", Name = "Plot Progression", Steps = plotSteps },
} :: { Funnel }

return Shared
