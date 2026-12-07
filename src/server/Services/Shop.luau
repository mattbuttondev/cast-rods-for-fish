--[[
	Shop (server)
	The free animal on the shop's free-item card (Controllers/Shop).

		Remotes.ClaimFreeAnimal()

	Once per player: grants a Capybara (same as a catch — index, inventory, a Satchel tool),
	equips it, and sets Data.freeAnimalClaimed. Claiming again does nothing. The client
	closes the shop and swaps the card to its ClaimedButton from that flag.

	Robux packs (Configs.ShopPacks): each pack's Developer Product receipt grants
		Cash   Multiplier x plot income ($/s) into Data.money
		Power  TrainingMinutes of training XP via Leveling.AwardXp
		Worms  rainbow worms into Data.rainbowWorms
]]

local Local = {}
local Shared = {}
local TutorialGate = require(game:GetService("ReplicatedStorage"):WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local FishingCreatures = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("FishingCreatures"))
local FishingServer = require(script.Parent:WaitForChild("FishingServer"))
local Notifications = require(script.Parent:WaitForChild("Notifications"))
local Purchases = require(script.Parent:WaitForChild("Purchases"))
local Plots = require(script.Parent:WaitForChild("Plots"))
local Leveling = require(script.Parent:WaitForChild("Leveling"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
local PacksConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("ShopPacks"))
local WormsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RainbowWorms"))

-- The free shop animal. The client shows this same creature.
local FREE_CREATURE = "RiverCapybara"
local COOLDOWN = 0.4
local lastAt: { [Player]: number } = {}

function Local.EnsureRemote(name: string): RemoteEvent
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	local remote = remotes:FindFirstChild(name)
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	if remote then
		remote:Destroy()
	end
	remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = remotes
	return remote
end

-- Puts the granted capybara in the player's hands (the fresh tool, if it is still tagged).
function Local.Equip(player: Player, id: string)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not humanoid or humanoid.Health <= 0 or not backpack then
		return
	end
	local fallback: Tool? = nil
	for _, tool in backpack:GetChildren() do
		if tool:IsA("Tool") and tool:GetAttribute("CreatureId") == id then
			if tool:GetAttribute("NewCatch") == true then
				humanoid:EquipTool(tool)
				return
			end
			fallback = tool
		end
	end
	if fallback then
		humanoid:EquipTool(fallback)
	end
end

function Local.OnClaim(player: Player)
	local now = os.clock()
	if now - (lastAt[player] or 0) < COOLDOWN then
		return
	end
	lastAt[player] = now
	if not TutorialGate.Allows("Shop", player, Notifications) then
		return
	end

	local data = Data.server[player]
	if not data or data.freeAnimalClaimed() == true then
		return
	end
	local id = FishingCreatures.ResolveId(FREE_CREATURE)
	if not id or not FishingCreatures.Template(id) then
		return
	end
	local base = FishingCreatures.BaseId(id)
	if base and data.index[base]() ~= true then
		data.index[base](true)
	end
	local count = FishingServer.CountOf(data.inventory[id]()) + 1
	data.inventory[id](count)
	data.freeAnimalClaimed(true)
	-- A fresh tool, so the hotbar puts the capybara in slot 1, then into their hands.
	FishingServer.SyncCreatureTool(player, id, count, true)
	Local.Equip(player, id)
	Notifications.Send(player, "Success", "Claimed a free Capybara!")
end

function Local.Number(data, key: string): number
	local value = data[key]()
	return if typeof(value) == "number" and value == value and math.abs(value) ~= math.huge then value else 0
end

-- Grants one pack. False (data not loaded) has Roblox retry the receipt later.
function Local.GrantPack(player: Player, pack): (boolean, string?)
	local data = Data.server[player]
	if not data then
		return false
	end
	if pack.Multiplier then
		local amount = PacksConfig.CashFor(pack, Plots.IncomeRate(data))
		data.money(Local.Number(data, "money") + amount)
		task.defer(Notifications.Send, player, "Success", `+${NumberFormat.Abbreviate(amount)} cash!`, "None")
		return true, `purchased ${NumberFormat.Commas(amount)} in cash`
	elseif pack.TrainingMinutes then
		local before = Leveling.GetPower(player)
		local amount = PacksConfig.CappedXpFor(
			pack,
			Local.Number(data, "zoneTier"),
			Leveling.GetLevel(player),
			Local.Number(data, "xp")
		)
		local awarded = if amount > 0 then Leveling.AwardXp(player, amount) else 0
		if amount > 0 and awarded <= 0 then
			return false -- rejected (shouldn't happen): leave the receipt for a retry
		end
		local gained = Leveling.GetPower(player) - before
		task.defer(Notifications.Send, player, "Success", `+{NumberFormat.Commas(gained)} Power!`, "None")
		return true, `purchased {NumberFormat.Commas(gained)} Power`
	elseif pack.Worms then
		data.rainbowWorms(math.max(0, Local.Number(data, "rainbowWorms")) + pack.Worms)
		local label = WormsConfig.GiftLabel(pack.Worms)
		task.defer(Notifications.Send, player, "Success", `+{pack.Worms} {label}!`, "None")
		return true, `purchased {NumberFormat.Commas(pack.Worms)} {label}`
	else
		warn(`[Shop] pack {pack.Card} grants nothing`)
		return false
	end
end

function Shared.OnStart()
	Local.EnsureRemote("ClaimFreeAnimal").OnServerEvent:Connect(Local.OnClaim)
	for _, pack in PacksConfig.Packs do
		if pack.ProductId ~= 0 then
			Purchases.Register(pack.ProductId, function(player: Player): (boolean, string?)
				return Local.GrantPack(player, pack)
			end)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		lastAt[player] = nil
	end)
end

return Shared
