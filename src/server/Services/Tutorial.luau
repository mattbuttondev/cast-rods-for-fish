--[[
	Tutorial (server)
	Moves players through the tutorial steps that aren't finished by another service
	(Configs/Tutorial). Step 1 (catch) and step 8 (throw again) are finished by
	Services/FishingServer.

		2 PlaceAnimal  -> 3 once the plot has an animal on it (data.plotPets); back to 1 if the
		                  player has no animal left to place (nothing in the backpack or on the plot)
		3 BuyZone      -> 4 once they own a training zone (data.zoneTier >= 1)
		4 StepOnZone   -> 5 once they're on their training pad (character PadTarget, set by
		                  Services/TrainingPads)
		5 ReachLevel   -> 6 at level TargetLevel
		6 PressStop    -> 7 once they're off the pad
		7 BuyBait      -> 8 once they own a bait other than the starter one

	Checked for every player twice a second, so it follows every way these change without
	hooks in each service.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local TutorialConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Tutorial"))
local BaitsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Baits"))

local CHECK_EVERY = 0.5
local Steps = TutorialConfig.Steps

function Local.Count(value: any): number
	return if typeof(value) == "number" and value == value then math.max(0, math.floor(value)) else 0
end

-- Whether the player has at least one animal in their backpack (data.inventory).
function Local.HasBackpackAnimal(data): boolean
	local inventory = data.inventory()
	if typeof(inventory) ~= "table" then
		return false
	end
	for _, count in inventory do
		if Local.Count(count) > 0 then
			return true
		end
	end
	return false
end

function Local.PlacedCount(data): number
	local pets = data.plotPets()
	return if typeof(pets) == "table" then #pets else 0
end

function Local.OnPad(player: Player): boolean
	local character = player.Character
	return character ~= nil and character:GetAttribute("PadTarget") ~= nil
end

function Local.OwnsNewBait(data): boolean
	local owned = data.ownedBaits()
	if typeof(owned) ~= "table" then
		return false
	end
	for id, has in owned do
		if has == true and id ~= BaitsConfig.Default then
			return true
		end
	end
	return false
end

-- Where the player should be now: the step after `step` if it's done, else `step`.
function Local.NextStep(player: Player, data, step: number): number
	if step == Steps.PlaceAnimal then
		if Local.PlacedCount(data) > 0 then
			return Steps.BuyZone
		elseif not Local.HasBackpackAnimal(data) then
			return Steps.FirstCatch
		end
	elseif step == Steps.BuyZone then
		local zoneTier = data.zoneTier()
		if typeof(zoneTier) == "number" and zoneTier >= 1 then
			return Steps.StepOnZone
		end
	elseif step == Steps.StepOnZone then
		if Local.OnPad(player) then
			return Steps.ReachLevel
		end
	elseif step == Steps.ReachLevel then
		local level = data.level()
		if typeof(level) == "number" and level >= TutorialConfig.TargetLevel then
			return Steps.PressStop
		end
	elseif step == Steps.PressStop then
		if not Local.OnPad(player) then
			return Steps.BuyBait
		end
	elseif step == Steps.BuyBait then
		if Local.OwnsNewBait(data) then
			return Steps.ThrowAgain
		end
	end
	return step
end

function Local.Check(player: Player)
	local data = Data.server[player]
	if not data then
		return
	end
	local step = data.tutorialStep()
	if typeof(step) ~= "number" then
		return
	end
	local nextStep = Local.NextStep(player, data, step)
	if nextStep ~= step then
		if nextStep > step then
			data.tutorialCompletedSteps(math.max(data.tutorialCompletedSteps(), step))
		end
		data.tutorialStep(nextStep)
	end
end

function Shared.OnStart()
	while true do
		for _, player in Players:GetPlayers() do
			local ok, err = pcall(Local.Check, player)
			if not ok then
				warn("[Tutorial] check failed for", player.Name, err)
			end
		end
		task.wait(CHECK_EVERY)
	end
end

return Shared
