--[[
	Selling (server)
	Sell booth in the lobby. Remotes.SellAnimals:
		("One", creatureId)  sell one backpack animal of that kind
		("All")              sell every backpack animal
	Each animal pays FishingCreatures.SellPrice (Configs.Creatures.SellMultiplier x its
	MoneyPerSecond). Backpack animals are Data.inventory counts mirrored as one Tool each
	(FishingServer.SyncCreatureTool); animals placed on a plot are not in the inventory.
]]

local Local = {}
local Shared = {}
local TutorialGate = require(game:GetService("ReplicatedStorage"):WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local ProfileSaves = require(script.Parent.Parent.Utils.ProfileSaves)
local FishingCreatures = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("FishingCreatures"))
local FishingServer = require(ServerScriptService:WaitForChild("Services"):WaitForChild("FishingServer"))
local Notifications = require(ServerScriptService:WaitForChild("Services"):WaitForChild("Notifications"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
local GlobalEffects = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("GlobalEffects"))

local REQUEST_COOLDOWN = 0.12
Local.LastRequest = {} :: { [Player]: number }

function Local.Pay(data, amount: number)
	if amount <= 0 then
		return
	end
	local money = data.money()
	if typeof(money) ~= "number" then
		money = 0
	end
	data.money(money + amount)
end

-- Returns what it paid (nil if nothing was sold).
function Local.SellOne(player: Player, data, creatureId: any): number?
	if typeof(creatureId) ~= "string" then
		return nil
	end
	local id = FishingCreatures.ResolveId(creatureId)
	if not id then
		return nil
	end
	local count = FishingServer.CountOf(data.inventory[id]())
	if count < 1 then
		return nil
	end
	data.inventory[id](count - 1)
	FishingServer.SyncCreatureTool(player, id, count - 1)
	local price = FishingCreatures.SellPrice(id) * GlobalEffects.GetMultiplier("Cash")
	Local.Pay(data, price)
	return price
end

-- Returns what it paid (nil if nothing was sold).
function Local.SellAll(player: Player, data): number?
	local inventory = data.inventory()
	if typeof(inventory) ~= "table" then
		return nil
	end
	local total = 0
	local sold = false
	for key, value in inventory do
		local id = if typeof(key) == "string" then FishingCreatures.ResolveId(key) else nil
		local count = FishingServer.CountOf(value)
		if id and count > 0 then
			data.inventory[id](0)
			FishingServer.SyncCreatureTool(player, id, 0)
			total += FishingCreatures.SellPrice(id) * count
			sold = true
		end
	end
	total *= GlobalEffects.GetMultiplier("Cash")
	Local.Pay(data, total)
	return if sold then total else nil
end

function Local.OnRequest(player: Player, action: any, creatureId: any)
	local now = os.clock()
	if Local.LastRequest[player] and now - Local.LastRequest[player] < REQUEST_COOLDOWN then
		return
	end
	Local.LastRequest[player] = now
	if not TutorialGate.Allows("Sell", player, Notifications) then
		return
	end

	local data = Data.server[player]
	if not data then
		return
	end
	local earned: number? = nil
	if action == "One" then
		earned = Local.SellOne(player, data, creatureId)
	elseif action == "All" then
		earned = Local.SellAll(player, data)
	end
	if earned then
		ProfileSaves.Request(player)
		Notifications.Send(player, "Success", `Sold for ${NumberFormat.Abbreviate(earned)}!`, "Purchase")
	end
end

function Shared.OnStart()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	local remote = remotes:FindFirstChild("SellAnimals")
	if not (remote and remote:IsA("RemoteEvent")) then
		if remote then
			remote:Destroy()
		end
		remote = Instance.new("RemoteEvent")
		remote.Name = "SellAnimals"
		remote.Parent = remotes
	end
	remote.OnServerEvent:Connect(Local.OnRequest)

	Players.PlayerRemoving:Connect(function(player)
		Local.LastRequest[player] = nil
	end)
end

return Shared
