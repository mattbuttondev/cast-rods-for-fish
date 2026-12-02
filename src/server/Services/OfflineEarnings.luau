--[[
	OfflineEarnings (server)
	Pays plot income for the time a player was away (Configs/OfflineEarnings).

	On join, once their data has loaded: away = now - data.lastLeft (Data sets lastLeft when they
	leave). If that is at least MinSeconds, plot income x min(away, MaxSeconds) x RateMultiplier
	is added to data.offlineEarnings (and the away time to offlineSeconds). lastLeft is then
	cleared so the same absence can't pay twice. The client's Welcome Back popup
	(Controllers/OfflineEarnings) shows while offlineEarnings > 0.

	Remotes.ClaimOfflineEarnings  client -> server: pay offlineEarnings into money, clear it.
	2x CLAIM is the Developer Product Configs.OfflineEarnings.DoubleProductId: its receipt pays
	double (Services/Purchases routes it here).
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("OfflineEarnings"))
local Services = ServerScriptService:WaitForChild("Services")
local Plots = require(Services:WaitForChild("Plots"))
local Purchases = require(Services:WaitForChild("Purchases"))
local Gamepasses = require(Services:WaitForChild("Gamepasses"))

local CLAIM_COOLDOWN = 0.5
local lastClaimAt: { [Player]: number } = {}

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) ~= math.huge
end

function Local.Number(data, key: string): number
	local value = data[key]()
	return if finite(value) then math.max(0, value) else 0
end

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

-- Works out what the player earned while away and banks it as unclaimed.
function Local.Accrue(player: Player)
	-- x2 Cash pass (waits for the join ownership check so an owner isn't paid single).
	local cashMultiplier = Gamepasses.CashMultiplier(player, true)
	local data = Data.server[player]
	if not data then
		return
	end
	local lastLeft = Local.Number(data, "lastLeft")
	if lastLeft <= 0 then
		return
	end
	data.lastLeft(0)
	local away = os.time() - lastLeft
	if away < Config.MinSeconds then
		return
	end
	local paidSeconds = math.min(away, Config.MaxSeconds)
	local earned = Plots.IncomeRate(data) * cashMultiplier * paidSeconds * Config.RateMultiplier
	if not finite(earned) or earned <= 0 then
		return
	end
	data.offlineSeconds(Local.Number(data, "offlineSeconds") + away)
	data.offlineEarnings(Local.Number(data, "offlineEarnings") + earned)
end

-- Pays the unclaimed earnings x multiplier into money. Returns the amount paid.
function Local.Pay(player: Player, multiplier: number): number
	local data = Data.server[player]
	if not data then
		return 0
	end
	local pending = Local.Number(data, "offlineEarnings")
	local credits = Local.Number(data, "offlineDoubleCredits")
	if pending <= 0 then
		return 0
	end
	if multiplier == 1 and credits >= 1 then
		data.offlineDoubleCredits(credits - 1)
		multiplier = 2
	end
	data.offlineEarnings(0)
	data.offlineSeconds(0)
	local paid = pending * multiplier
	data.money(Local.Number(data, "money") + paid)
	return paid
end

function Local.OnClaim(player: Player)
	local now = os.clock()
	if now - (lastClaimAt[player] or 0) < CLAIM_COOLDOWN then
		return
	end
	lastClaimAt[player] = now
	Local.Pay(player, 1)
end

function Local.Hook(player: Player)
	task.spawn(function()
		while player.Parent and Data.server[player] == nil do
			task.wait()
		end
		if player.Parent then
			Local.Accrue(player)
		end
	end)
end

function Shared.OnStart()
	Local.EnsureRemote("ClaimOfflineEarnings").OnServerEvent:Connect(Local.OnClaim)

	if Config.DoubleProductId ~= 0 then
		Purchases.Register(Config.DoubleProductId, function(player: Player): boolean
			local data = Data.server[player]
			if not data then
				return false
			end
			if Local.Pay(player, 2) == 0 then
				data.offlineDoubleCredits(Local.Number(data, "offlineDoubleCredits") + 1)
			end
			return true
		end)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		lastClaimAt[player] = nil
	end)
	Players.PlayerAdded:Connect(Local.Hook)
	for _, player in Players:GetPlayers() do
		Local.Hook(player)
	end
end

Shared.Accrue = Local.Accrue
Shared.Pay = Local.Pay

return Shared
