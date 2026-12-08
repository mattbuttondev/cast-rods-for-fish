--[[
	Funnels (server)
	Logs the one-time progression funnels in Configs/Funnels to Roblox analytics
	(AnalyticsService:LogFunnelStepEvent, no funnel session id = one-time funnel). Every
	CheckEvery seconds each player's progress is read from their data; any step reached but not
	logged yet is logged, in order, and the highest logged step saved in Data.funnels[Key], so a
	step is logged once per account however many sessions it takes.

	Checked by polling (like Services/Tutorial) so every way progress changes (purchases, codes,
	admin, Robux packs) is followed without hooks in each service. The one value data didn't
	already keep, the furthest stage a cast has landed in, is Data.bestStage (set by
	Services/FishingServer when a cast lands).
]]

local Local = {}
local Shared = {}

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local FunnelsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Funnels"))
local BaitsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Baits"))
local TutorialConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Tutorial"))

-- os.time() each player's data was first seen this session (playtime = saved total + this).
Local.SessionStart = {} :: { [Player]: number }

type PlaytimeSession = { Id: string, StartedAt: number, LastStep: number }
local playtimeSessions: { [Player]: PlaytimeSession } = {}

local function count(value: any): number
	return if typeof(value) == "number" and value == value and math.abs(value) ~= math.huge
		then math.max(0, math.floor(value))
		else 0
end

function Local.HighestBait(data): number
	local owned = data.ownedBaits()
	local best = 1 -- the starter bait is always owned
	if typeof(owned) == "table" then
		for id, has in owned do
			local bait = has == true and BaitsConfig.Get(id)
			if bait and bait.Level > best then
				best = bait.Level
			end
		end
	end
	return best
end

-- The player's current progress for funnel `key`, in the units of its step Values.
function Local.Progress(player: Player, data, key: string): number
	if key == "TutorialCompletion" then
		local completed = math.min(TutorialConfig.LastStep, count(data.tutorialCompletedSteps()))
		local activeStep = count(data.tutorialStep())
		if completed > 0 or (activeStep >= TutorialConfig.Steps.FirstCatch and activeStep <= TutorialConfig.LastStep) then
			return completed + 1 -- funnel step 1 is starting the tutorial
		end
	elseif key == "Playtime" then
		local session = os.time() - (Local.SessionStart[player] or os.time())
		return math.floor((count(data.totalPlaytime()) + math.max(0, session)) / 60)
	elseif key == "StageProgression" then
		return count(data.bestStage())
	elseif key == "BaitProgression" then
		return Local.HighestBait(data)
	elseif key == "TrainingZone" then
		return count(data.zoneTier())
	elseif key == "LevelProgression" then
		return count(data.level())
	elseif key == "PlotProgression" then
		return count(data.plotTier())
	end
	return 0
end

local function logStep(player: Player, funnelName: string, sessionId: string?, stepIndex: number, stepName: string): boolean
	local ok, err = pcall(
		AnalyticsService.LogFunnelStepEvent,
		AnalyticsService,
		player,
		funnelName,
		sessionId,
		stepIndex,
		stepName
	)
	if not ok then
		warn(`[Funnels] {funnelName} step {stepIndex} failed for {player.Name}: {err}`)
	end
	return ok
end

local function checkSessionPlaytime(player: Player)
	local session = playtimeSessions[player]
	if not session then
		session = { Id = HttpService:GenerateGUID(false), StartedAt = time(), LastStep = 0 }
		playtimeSessions[player] = session
	end

	local funnel = FunnelsConfig.SessionPlaytime
	local elapsed = time() - session.StartedAt
	for stepIndex = session.LastStep + 1, #funnel.Steps do
		local step = funnel.Steps[stepIndex]
		if step.Value > elapsed or not logStep(player, funnel.Name, session.Id, stepIndex, step.Name) then
			break
		end
		session.LastStep = stepIndex
	end
end

function Local.Check(player: Player)
	checkSessionPlaytime(player)
	local data = Data.server[player]
	if not data then
		return
	end
	if not Local.SessionStart[player] then
		Local.SessionStart[player] = os.time()
	end
	local saved = data.funnels()
	local logged = if typeof(saved) == "table" then table.clone(saved) else {}
	local budget = FunnelsConfig.MaxStepsPerCheck
	local changed = false
	for _, funnel in FunnelsConfig.List do
		local done = count(logged[funnel.Key])
		local progress = Local.Progress(player, data, funnel.Key)
		while budget > 0 and done < #funnel.Steps and funnel.Steps[done + 1].Value <= progress do
			local stepIndex = done + 1
			if not logStep(player, funnel.Name, nil, stepIndex, funnel.Steps[stepIndex].Name) then
				break -- try again next check
			end
			done = stepIndex
			logged[funnel.Key] = done
			budget -= 1
			changed = true
		end
	end
	if changed then
		data.funnels(logged)
	end
end

function Shared.OnStart()
	Players.PlayerAdded:Connect(checkSessionPlaytime)
	Players.PlayerRemoving:Connect(function(player)
		Local.SessionStart[player] = nil
		playtimeSessions[player] = nil
	end)
	while true do
		for _, player in Players:GetPlayers() do
			local ok, err = pcall(Local.Check, player)
			if not ok then
				warn("[Funnels] check failed for", player.Name, err)
			end
		end
		task.wait(FunnelsConfig.CheckEvery)
	end
end

return Shared
