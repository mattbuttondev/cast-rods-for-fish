--[[
	TutorialGate (client + server)
	While a player is in the tutorial (Configs/Tutorial: tutorialStep 1 .. Complete - 1), actions
	that aren't part of the step they're on are blocked with "You must complete the tutorial first".

	Client (shows the error itself):
		if not TutorialGate.Check("Shop") then return end
	Server (sends the error through Services/Notifications when given `notify`):
		if not TutorialGate.Allows("Sell", player, Notifications) then return end

	Allowed actions per step are in Configs/Tutorial.Allowed; anything not listed there is blocked
	for the whole tutorial. Before the player's data has loaded nothing is blocked.
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TutorialConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Tutorial"))

local TutorialGate = {}

TutorialGate.Message = TutorialConfig.BlockedMessage

local Data = nil
local function data()
	if Data == nil then
		Data = require(ReplicatedStorage:WaitForChild("Data"))
	end
	return Data
end

-- The player's tutorial step (the local player's on the client), or nil if not loaded.
function TutorialGate.Step(player: Player?): number?
	local ok, step = pcall(function()
		if RunService:IsServer() then
			local playerData = player and data().server[player]
			return playerData and playerData.tutorialStep()
		end
		return (data().client :: any).tutorialStep()
	end)
	return if ok and typeof(step) == "number" then step else nil
end

-- Whether the player is part-way through the tutorial.
function TutorialGate.InTutorial(player: Player?): boolean
	local step = TutorialGate.Step(player)
	return step ~= nil and step >= 1 and step < TutorialConfig.Complete
end

-- Whether `action` may be done now (always outside the tutorial).
function TutorialGate.Allowed(action: string, player: Player?): boolean
	if not TutorialGate.InTutorial(player) then
		return true
	end
	local steps = TutorialConfig.Allowed[action]
	return steps ~= nil and table.find(steps, TutorialGate.Step(player)) ~= nil
end

-- Client: Allowed, showing the error when it isn't.
function TutorialGate.Check(action: string): boolean
	if TutorialGate.Allowed(action) then
		return true
	end
	local Notify = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Notify"))
	Notify.Error(TutorialGate.Message)
	return false
end

-- Server: Allowed, sending the error to the player (via `notify` = Services/Notifications)
-- when it isn't.
function TutorialGate.Allows(action: string, player: Player, notify: any?): boolean
	if TutorialGate.Allowed(action, player) then
		return true
	end
	if notify then
		notify.Send(player, "Error", TutorialGate.Message)
	end
	return false
end

return TutorialGate
