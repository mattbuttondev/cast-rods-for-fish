--[[
	Leveling (server)
	The only place that hands out XP. Other services call AwardXp with the base reward (e.g.
	TrainingPads with Configs.TrainingZones.XpFor(tier)); this applies the player's XP
	multipliers, checks the result, adds it to Data.xp and levels up while the balance covers
	Scripts/Progression's requirement, carrying any excess over. Several levels can come from
	one award. There is no remote: clients can't award, set or spend XP, level or power.

		Leveling.AwardXp(player, baseXp)           -> awarded XP (0 if rejected), levels gained
		Leveling.SetXpMultiplier(player, source, x, seconds?)  -- seconds = temporary
		Leveling.GetXpMultiplier(player)            -- product of every active source
		Leveling.GetLevel(player) / GetPower(player)

	Saved: Data.level and Data.xp (XP toward the next level). Base power is derived from level.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Progression = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Progression"))

-- player -> source -> { value, expiresAt? } (expiresAt in os.clock time; nil = permanent)
Local.Multipliers = {} :: { [Player]: { [string]: { value: number, expiresAt: number? } } }
-- players with level-ups still queued from a very large award
Local.Pending = {} :: { [Player]: boolean }

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) ~= math.huge
end

function Local.Read(data, key: string, default: number): number
	local value = data[key]()
	return if finite(value) then value else default
end

-- Levels up as far as one step allows; queues the rest for the next frame.
function Local.Settle(player: Player, amount: number): number
	local data = Data.server[player]
	if not data then
		return 0
	end
	local level = Local.Read(data, "level", 1)
	local xp = Local.Read(data, "xp", 0)
	local newLevel, newXp, gained, finished = Progression:ApplyXp(level, xp, amount)
	if newLevel ~= level then
		data.level(newLevel)
	end
	data.xp(newXp)
	if not finished and not Local.Pending[player] then
		Local.Pending[player] = true
		task.defer(function()
			Local.Pending[player] = nil
			if player.Parent then
				Local.Settle(player, 0)
			end
		end)
	end
	return gained
end

------------------------------------------------------------------------
-- Multipliers (permanent and temporary sources multiply together)
------------------------------------------------------------------------

function Shared.SetXpMultiplier(player: Player, source: string, value: number?, seconds: number?)
	assert(typeof(source) == "string", "Leveling.SetXpMultiplier: source must be a string")
	local sources = Local.Multipliers[player]
	if not sources then
		sources = {}
		Local.Multipliers[player] = sources
	end
	if value == nil or value == 1 then
		sources[source] = nil
		return
	end
	assert(finite(value) and (value :: number) > 0, "Leveling.SetXpMultiplier: multiplier must be > 0")
	local expiresAt = if finite(seconds) and (seconds :: number) > 0 then os.clock() + (seconds :: number) else nil
	sources[source] = { value = value :: number, expiresAt = expiresAt }
end

function Shared.GetXpMultiplier(player: Player): number
	local sources = Local.Multipliers[player]
	if not sources then
		return 1
	end
	local now = os.clock()
	local total = 1
	for source, entry in sources do
		if entry.expiresAt and now >= entry.expiresAt then
			sources[source] = nil
		else
			total *= entry.value
		end
	end
	return total
end

------------------------------------------------------------------------
-- Awards
------------------------------------------------------------------------

-- baseXp is the reward before multipliers. Rejects anything that isn't a finite number above
-- 0, or that comes out above Configs.Progression.MaxXpPerAward once multiplied.
function Shared.AwardXp(player: Player, baseXp: number): (number, number)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or not finite(baseXp) or baseXp <= 0 then
		return 0, 0
	end
	local amount = baseXp * Shared.GetXpMultiplier(player)
	if not Progression:IsValidXpAward(amount) then
		warn(`[Leveling] rejected XP award of {amount} for {player.Name}`)
		return 0, 0
	end
	if not Data.server[player] then
		return 0, 0 -- data not loaded yet
	end
	return amount, Local.Settle(player, amount)
end

function Shared.GetLevel(player: Player): number
	local data = Data.server[player]
	return if data then Progression:ClampLevel(Local.Read(data, "level", 1)) else 1
end

function Shared.GetPower(player: Player): number
	return Progression:GetPower(Shared.GetLevel(player))
end

function Shared.OnStart()
	Players.PlayerRemoving:Connect(function(player)
		Local.Multipliers[player] = nil
		Local.Pending[player] = nil
	end)
end

return Shared
