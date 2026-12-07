local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Packages = ReplicatedStorage.Packages
local DataServiceTyped = require(Packages.DataServiceTyped)
local RainbowWormsConfig = require(ReplicatedStorage.Configs.RainbowWorms)
local Titles = require(ReplicatedStorage.Configs.Titles)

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
	-- Paid double claims queued when no offline payout is available.
	offlineDoubleCredits = 0,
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
	-- Rods (Configs.Rods ids -> true) and the one equipped (on the back and cast with).
	ownedRods = { Basic = true } :: { [string]: boolean },
	equippedRod = "Basic",
	-- Rainbow worms (Services/RainbowWorms): how many the player owns.
	rainbowWorms = 0,
	rainbowWormActive = false, -- legacy flag for a worm previously deducted before a cast
	rainbowWormReceipts = {} :: { [string]: boolean },
	-- The player's previous catch (variant key; "" = none), for the free repeat upgrade
	-- (Services/FishingServer, FishingCreatures.RepeatUpgrade).
	lastCatch = "",
	-- New-player tutorial step (Configs/Tutorial; Controllers + Services/Tutorial). 1 = first step;
	-- 0 = not set yet (worked out on load, see onPlayerInit).
	tutorialStep = 0,
	-- Highest tutorial step actually completed, including across a reset to the first step.
	tutorialCompletedSteps = 0,
	-- Favourite status recorded after a Roblox lookup or successful native prompt.
	gameFavorited = false,
	-- Free shop animal (Services/Shop): claimed once, grants a Capybara.
	freeAnimalClaimed = false,
	-- Client settings: background lobby/cast music.
	musicEnabled = true,
	-- Settings menu (Controllers/Settings): volume multipliers 0..1 for the Music / SFX sound
	-- groups, and whether placed plot pets are drawn (other players' / your own).
	musicVolume = 1,
	sfxVolume = 1,
	showOtherPets = true,
	showOwnPets = true,
	preventPlayerHooks = false,
	-- Visibility preferences for the account in Configs.Admin.
	showAdminButton = true,
	showOwnerTitle = true,
	selectedTitle = Titles.Automatic,
	-- Overhead name tag titles (Services/Overhead): total Robux spent on donation products
	-- (Services/Donations; > 0 = "Donator"), and codes redeemed (Configs/Codes ids -> true;
	-- OG5000 = "OG").
	robuxDonated = 0,
	-- Older profiles can seed spending from their recorded donations on first load.
	robuxSpent = -1,
	redeemedCodes = {} :: { [string]: boolean },
	-- Lifetime leaderboard stats: total money gained, animals caught, and the rarest
	-- mutation and size combination (FishingCreatures.RevealOdds).
	totalEarned = 0,
	totalCatches = 0,
	luckiestCatch = 0, -- legacy species-weighted score
	luckiestTraitCatch = 0,
	-- Analytics funnels (Services/Funnels, Configs/Funnels): furthest stage a cast has landed in
	-- (0 = never cast; set by Services/FishingServer), and funnel Key -> highest step logged.
	bestStage = 0,
	funnels = {} :: { [string]: number },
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

	function Shared.GetSessionPlaytime(player: Player): number
		local startedAt = Local.SessionStartedAt[player]
		return if startedAt then math.max(0, os.time() - startedAt) else 0
	end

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
		if typeof(data.ownedRods) ~= "table" then
			data.ownedRods = {}
		end
		data.ownedRods.Basic = true -- the starter rod is always owned
		if typeof(data.equippedRod) ~= "string" or data.ownedRods[data.equippedRod] ~= true then
			data.equippedRod = "Basic"
		end
		data.rainbowWorms = if finite(data.rainbowWorms) then math.max(0, math.floor(data.rainbowWorms)) else 0
		if data.rainbowWormActive == true then
			data.rainbowWorms += RainbowWormsConfig.UseCost
		end
		data.rainbowWormActive = false
		if typeof(data.freeAnimalClaimed) ~= "boolean" then
			data.freeAnimalClaimed = false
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
		for _, key in { "showOtherPets", "showOwnPets", "showAdminButton", "showOwnerTitle" } do
			if typeof(data[key]) ~= "boolean" then
				data[key] = true
			end
		end
		local title = if typeof(data.selectedTitle) == "string" then Titles.SelectionKey(data.selectedTitle) else nil
		if
			title == nil
			or (
				title ~= Titles.Automatic
				and title ~= Titles.None
				and not Titles.Titles[title]
				and not Titles.LeaderboardTitles[title]
			)
		then
			title = Titles.Automatic
		end
		data.selectedTitle = title
		data.preventPlayerHooks = data.preventPlayerHooks == true
		player:SetAttribute("PreventPlayerHooks", data.preventPlayerHooks)
		data.robuxDonated = if finite(data.robuxDonated) then math.max(0, math.floor(data.robuxDonated)) else 0
		data.robuxSpent = if finite(data.robuxSpent) and data.robuxSpent >= 0
			then math.floor(data.robuxSpent)
			else data.robuxDonated
		data.totalPlaytime = if finite(data.totalPlaytime) then math.max(0, math.floor(data.totalPlaytime)) else 0
		if typeof(data.redeemedCodes) ~= "table" then
			data.redeemedCodes = {}
		end
		for _, key in { "totalEarned", "totalCatches", "luckiestCatch", "luckiestTraitCatch" } do
			if not finite(data[key]) or data[key] < 0 then
				data[key] = 0
			end
		end
		-- Saves from before the stats existed: start from what can still be seen (money held,
		-- animals owned).
		if data.totalEarned < data.money and finite(data.money) then
			data.totalEarned = data.money
		end
		if data.totalCatches == 0 and typeof(data.inventory) == "table" then
			local owned = 0
			for _, count in data.inventory do
				if finite(count) and count > 0 then
					owned += math.floor(count)
				end
			end
			if typeof(data.plotPets) == "table" then
				owned += #data.plotPets
			end
			data.totalCatches = owned
		end
		if typeof(data.plotPets) ~= "table" then
			data.plotPets = {}
		end
		-- The old score cannot identify a catch's traits. Recover the best variant key
		-- still available in the profile before the leaderboard reads this save.
		if data.luckiestTraitCatch == 0 then
			local FishingCreatures = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("FishingCreatures"))
			local best = 0
			local function consider(key)
				if typeof(key) == "string" and FishingCreatures.Exists(key) then
					best = math.max(best, FishingCreatures.RevealOdds(key))
				end
			end
			consider(data.lastCatch)
			if typeof(data.inventory) == "table" then
				for key, count in data.inventory do
					if finite(count) and count > 0 then
						consider(key)
					end
				end
			end
			for _, pet in data.plotPets do
				if typeof(pet) == "table" then
					consider(pet.creatureId)
				end
			end
			data.luckiestTraitCatch = best
		end
		data.bestStage = if finite(data.bestStage) then math.max(0, math.floor(data.bestStage)) else 0
		if typeof(data.funnels) ~= "table" then
			data.funnels = {}
		end
		-- Tutorial: a save loading for the first time since the tutorial was added (step 0) skips
		-- it if it has already caught something; otherwise it starts at step 1. Only step 0 is
		-- checked, so a tutorial player sent back to step 1 (lost their animal) isn't skipped.
		local TutorialConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Tutorial"))
		if not finite(data.tutorialStep) or data.tutorialStep < 1 then
			local caughtBefore = typeof(data.index) == "table" and next(data.index) ~= nil
			data.tutorialStep = if caughtBefore then TutorialConfig.Complete else TutorialConfig.Steps.FirstCatch
		end
		local completed = if finite(data.tutorialCompletedSteps)
			then math.clamp(math.floor(data.tutorialCompletedSteps), 0, TutorialConfig.LastStep)
			else 0
		-- In-progress saves can prove which steps they passed. Older Complete saves may have skipped it.
		if data.tutorialStep <= TutorialConfig.LastStep then
			completed = math.max(completed, math.floor(data.tutorialStep) - 1)
		end
		data.tutorialCompletedSteps = completed
		Local.SessionStartedAt[player] = now
	end

	Shared.server.Service:addPlayerRemovingCallback(function(player: Player, data)
		data.totalPlaytime += Shared.GetSessionPlaytime(player)
		Local.SessionStartedAt[player] = nil
		data.lastLeft = os.time()
	end)
end

return Shared
