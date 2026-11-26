local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Packages = ReplicatedStorage.Packages
local DataServiceTyped = require(Packages.DataServiceTyped)

local Local = {}

Local.Template = {
	firstJoined = 0,
	lastJoined = 0,
	totalPlaytime = 0,
	-- Creature Id -> true once the player has ever caught it (collection / NEW badge).
	index = {} :: { [string]: boolean },
	-- Creature Id -> how many the player currently owns (one Satchel tool each).
	inventory = {} :: { [string]: number },
	-- Lobby plot upgrade level (1 .. Configs.Plots.MaxTier). Plot slot itself is session-assigned.
	plotTier = 1,
	-- Training zone upgrade level (0 = no zone yet .. Configs.TrainingZones.MaxTier). Separate
	-- from plotTier.
	zoneTier = 0,
	-- Cash earned from placed plot pets (MoneyPerSecond in Configs.Creatures).
	money = 0,
	-- Offline earnings (Services/OfflineEarnings): os.time() the player last left (0 = unknown /
	-- already paid out), and the unclaimed cash + away seconds waiting on the Welcome Back popup.
	lastLeft = 0,
	offlineEarnings = 0,
	offlineSeconds = 0,
	-- Level (1+) and XP banked toward the next level (Scripts/Progression). Base power and the
	-- XP a level needs are worked out from these, never stored. XP comes from training on your
	-- plot's pad (Configs.TrainingZones), awarded by the server's Leveling service.
	level = 1,
	xp = 0,
	-- Throw power picked on the power slider (Controllers/PowerSlider); 0 = full power. Casts use
	-- it in place of full power (Progression:GetThrowPower caps it to the player's power).
	throwPower = 0,
	-- Baits bought at the booth (Configs.Baits ids -> true) and the one hung under the bobber.
	ownedBaits = { Worm = true } :: { [string]: boolean },
	equippedBait = "Worm",
	-- Rainbow worms (Services/RainbowWorms): how many the player owns, and whether one has been
	-- used and is waiting for their next throw.
	rainbowWorms = 0,
	rainbowWormActive = false,
	-- Client settings: background lobby/cast music.
	musicEnabled = true,
	-- Settings menu (Controllers/Settings): volume multipliers 0..1 for the Music / SFX sound
	-- groups, and whether placed plot pets are drawn (other players' / your own).
	musicVolume = 1,
	sfxVolume = 1,
	showOtherPets = true,
	showOwnPets = true,
	-- Overhead name tag titles (Services/Overhead): total Robux spent on donation products
	-- (Services/Donations; > 0 = "Donator"), and codes redeemed (Configs/Codes ids -> true;
	-- OG5000 = "OG").
	robuxDonated = 0,
	redeemedCodes = {} :: { [string]: boolean },
	-- Pets currently sitting on the player's plot (pad is session-assigned; list travels with them).
	-- { id, creatureId, x, y, z, yaw } — offset is plot-pivot object space.
	plotPets = {} :: {
		{
			id: string,
			creatureId: string,
			x: number,
			y: number,
			z: number,
			yaw: number,
		}
	},
}

local Shared = DataServiceTyped({
	template = Local.Template,
	profileStoreIndex = if RunService:IsStudio() then "Develop" else "Live",
})

if RunService:IsServer() then
	Local.SessionStartedAt = {} :: { [Player]: number }

	local function finite(value: any): boolean
		return typeof(value) == "number" and value == value and math.abs(value) ~= math.huge
	end

	-- Level / XP repair: a whole level >= 1 and a finite, non-negative XP balance.
	function Local.SanitizeProgression(data)
		local Progression = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Progression"))
		data.level = if finite(data.level) then Progression:ClampLevel(data.level) else 1
		data.xp = if finite(data.xp) then math.max(0, data.xp) else 0
	end

	function Shared.server.Service:onPlayerInit(player: Player, data)
		local now = os.time()
		if data.firstJoined == 0 then
			data.firstJoined = now
		end
		data.lastJoined = now
		if typeof(data.plotTier) ~= "number" then
			data.plotTier = 1
		end
		if typeof(data.zoneTier) ~= "number" then
			data.zoneTier = 0
		end
		if typeof(data.money) ~= "number" then
			data.money = 0
		end
		for _, key in { "lastLeft", "offlineEarnings", "offlineSeconds" } do
			if not finite(data[key]) or data[key] < 0 then
				data[key] = 0
			end
		end
		Local.SanitizeProgression(data)
		if not finite(data.throwPower) or data.throwPower < 0 then
			data.throwPower = 0
		end
		if typeof(data.ownedBaits) ~= "table" then
			data.ownedBaits = {}
		end
		data.ownedBaits.Worm = true -- the starter bait is always owned
		if typeof(data.equippedBait) ~= "string" or data.ownedBaits[data.equippedBait] ~= true then
			data.equippedBait = "Worm"
		end
		data.rainbowWorms = if finite(data.rainbowWorms) then math.max(0, math.floor(data.rainbowWorms)) else 0
		if typeof(data.rainbowWormActive) ~= "boolean" then
			data.rainbowWormActive = false
		end
		if typeof(data.musicEnabled) ~= "boolean" then
			data.musicEnabled = true
		end
		for _, key in { "musicVolume", "sfxVolume" } do
			if not finite(data[key]) then
				data[key] = 1
			end
			data[key] = math.clamp(data[key], 0, 1)
		end
		for _, key in { "showOtherPets", "showOwnPets" } do
			if typeof(data[key]) ~= "boolean" then
				data[key] = true
			end
		end
		data.robuxDonated = if finite(data.robuxDonated) then math.max(0, math.floor(data.robuxDonated)) else 0
		if typeof(data.redeemedCodes) ~= "table" then
			data.redeemedCodes = {}
		end
		if typeof(data.plotPets) ~= "table" then
			data.plotPets = {}
		end
		Local.SessionStartedAt[player] = now
	end

	Shared.server.Service:addPlayerRemovingCallback(function(player: Player, data)
		local startedAt = Local.SessionStartedAt[player]
		Local.SessionStartedAt[player] = nil
		data.lastLeft = os.time()
		if startedAt == nil then
			return
		end

		data.totalPlaytime += math.max(0, os.time() - startedAt)
	end)
end

return Shared
