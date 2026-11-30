--[[
	Baits (server)
	Bait shop at the plot booth. Remotes.BaitShop:
		("Buy", id)    pay Configs.Baits price from Data.money, add to Data.ownedBaits, equip it
		("Equip", id)  equip an owned bait (Data.equippedBait)
	The equipped bait is mirrored onto the character as the "Bait" attribute, which FishingCast
	reads (on every client) to hang that bait under the bobber.
]]

local Local = {}
local Shared = {}
local TutorialGate = require(game:GetService("ReplicatedStorage"):WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local BaitsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Baits"))
local Notifications = require(game:GetService("ServerScriptService"):WaitForChild("Services"):WaitForChild("Notifications"))

local REQUEST_COOLDOWN = 0.2
Local.LastRequest = {} :: { [Player]: number }

function Local.Owned(data): { [string]: boolean }
	local raw = data.ownedBaits()
	local owned = {}
	if typeof(raw) == "table" then
		for id, value in raw do
			if value == true and BaitsConfig.Get(id) then
				owned[id] = true
			end
		end
	end
	owned[BaitsConfig.Default] = true
	return owned
end

function Local.Equipped(data): string
	local id = data.equippedBait()
	if BaitsConfig.Get(id) and Local.Owned(data)[id] then
		return id
	end
	return BaitsConfig.Default
end

function Local.ShowOnCharacter(player: Player, id: string)
	local character = player.Character
	if character then
		character:SetAttribute("Bait", id)
	end
end

function Local.Equip(player: Player, data, id: string)
	data.equippedBait(id)
	Local.ShowOnCharacter(player, id)
end

function Local.OnRequest(player: Player, action: any, id: any)
	local now = os.clock()
	if Local.LastRequest[player] and now - Local.LastRequest[player] < REQUEST_COOLDOWN then
		return
	end
	Local.LastRequest[player] = now
	if not TutorialGate.Allows("BaitShop", player, Notifications) then
		return
	end

	local bait = BaitsConfig.Get(id)
	local data = Data.server[player]
	if not bait or not data then
		return
	end
	local owned = Local.Owned(data)

	if action == "Buy" then
		if owned[bait.Id] then
			Local.Equip(player, data, bait.Id)
			return
		end
		local money = data.money()
		if typeof(money) ~= "number" or money < bait.Price then
			Notifications.Send(player, "Error", "Not enough money!")
			return
		end
		data.money(money - bait.Price)
		owned[bait.Id] = true
		data.ownedBaits(owned)
		Local.Equip(player, data, bait.Id)
	elseif action == "Equip" then
		if owned[bait.Id] then
			Local.Equip(player, data, bait.Id)
		end
	end
end

function Local.Hook(player: Player)
	local function apply()
		-- Data loads a moment after joining; wait for it, then show the saved bait.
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
	local remote = remotes:FindFirstChild("BaitShop")
	if not (remote and remote:IsA("RemoteEvent")) then
		if remote then
			remote:Destroy()
		end
		remote = Instance.new("RemoteEvent")
		remote.Name = "BaitShop"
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
