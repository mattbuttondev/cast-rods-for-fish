--[[
	Rods (server)
	Owned / equipped fishing rods (Configs.Rods; Data.ownedRods, Data.equippedRod).
	Remotes.Rods:
		("Buy", id)      buy a rod with cash and equip it
		("Equip", id)    equip a rod the player owns
		("Preview", id)  ADMIN ONLY (Configs.Admin), TEMPORARY: show any rod on the character without
		                 owning or saving it (resets on respawn). Used by Controllers/RodPickerTemp.
	The equipped rod is mirrored onto the character as the "Rod" attribute, which Services/BackRod
	(rod on the back) and Scripts/FishingCast (rod in the hand) read.

]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local RodsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Rods"))
local Admin = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Admin"))

local TutorialGate = require(ReplicatedStorage.Scripts.TutorialGate)
local Notifications = require(ServerScriptService.Services.Notifications)

local REQUEST_COOLDOWN = 0.2
Local.LastRequest = {} :: { [Player]: number }

function Local.Owned(data): { [string]: boolean }
	local raw = data.ownedRods()
	local owned = {}
	if typeof(raw) == "table" then
		for id, value in raw do
			if value == true and RodsConfig.Get(id) then
				owned[id] = true
			end
		end
	end
	owned[RodsConfig.Default] = true
	return owned
end

function Local.Equipped(data): string
	local id = data.equippedRod()
	if RodsConfig.Get(id) and Local.Owned(data)[id] then
		return id
	end
	return RodsConfig.Default
end

function Local.ShowOnCharacter(player: Player, id: string)
	local character = player.Character
	if character then
		character:SetAttribute("Rod", id)
	end
end

function Shared.Equip(player: Player, id: string): boolean
	local data = Data.server[player]
	if not data or not RodsConfig.Get(id) or not Local.Owned(data)[id] then
		return false
	end
	data.equippedRod(id)
	Local.ShowOnCharacter(player, id)
	return true
end

-- Give a rod to a player and optionally equip it.
function Shared.Unlock(player: Player, id: string, equip: boolean?): boolean
	local data = Data.server[player]
	if not data or not RodsConfig.Get(id) then
		return false
	end
	local owned = Local.Owned(data)
	if not owned[id] then
		owned[id] = true
		data.ownedRods(owned)
	end
	if equip then
		Shared.Equip(player, id)
	end
	return true
end

function Shared.Owns(player: Player, id: string): boolean
	local data = Data.server[player]
	return data ~= nil and Local.Owned(data)[id] == true
end

function Local.Buy(player: Player, id: string)
	if not TutorialGate.Allows("BaitShop", player, Notifications) then
		return
	end
	local data = Data.server[player]
	local rod = RodsConfig.Get(id)
	if not data or not rod then
		return
	end
	if Local.Owned(data)[id] then
		Shared.Equip(player, id)
		return
	end
	local money = data.money()
	if typeof(money) ~= "number" or money < rod.Price then
		Notifications.Send(player, "Error", "Not enough money!")
		return
	end
	data.money(money - rod.Price)
	Shared.Unlock(player, id, true)
end

function Local.OnRequest(player: Player, action: any, id: any)
	local now = os.clock()
	if Local.LastRequest[player] and now - Local.LastRequest[player] < REQUEST_COOLDOWN then
		return
	end
	Local.LastRequest[player] = now
	if action == "Buy" and typeof(id) == "string" then
		Local.Buy(player, id)
	elseif action == "Equip" and typeof(id) == "string" then
		Shared.Equip(player, id)
	elseif action == "Preview" and Admin.IsAdmin(player) and RodsConfig.Get(id) then
		Local.ShowOnCharacter(player, id)
	end
end

function Local.Hook(player: Player)
	local function apply()
		-- Data loads a moment after joining; wait for it, then show the saved rod.
		task.spawn(function()
			while player.Parent and Data.server[player] == nil do
				task.wait(0.2)
			end
			local data = Data.server[player]
			if data then
				Local.ShowOnCharacter(player, Local.Equipped(data))
			end
		end)
	end
	player.CharacterAdded:Connect(apply)
	if player.Character then
		apply()
	end
end

function Shared.OnStart()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	local remote = remotes:FindFirstChild("Rods")
	if not (remote and remote:IsA("RemoteEvent")) then
		if remote then
			remote:Destroy()
		end
		remote = Instance.new("RemoteEvent")
		remote.Name = "Rods"
		remote.Parent = remotes
	end
	remote.OnServerEvent:Connect(Local.OnRequest)

	Players.PlayerAdded:Connect(Local.Hook)
	for _, player in Players:GetPlayers() do
		Local.Hook(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		Local.LastRequest[player] = nil
	end)
end

return Shared
