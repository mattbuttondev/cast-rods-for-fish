--[[
	RainbowWorms (server)
	Rainbow worm stock and use (Configs.RainbowWorms). Data.rainbowWorms = owned count,
	Data.rainbowWormActive = one has been used and boosts the player's next throw.

	Remotes.UseRainbowWorm  client -> server: spend Config.UseCost worms and activate the boost
	                        (ignored while one is already active or they can't afford it).
	Developer Product Config.ProductId: grants one worm and uses it at once (if a boost is
	already active, the worm goes into stock instead so the purchase isn't wasted).

	FishingServer calls Shared.Consume(player) when the power bar is tapped: the boost is spent
	on that throw.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RainbowWorms"))
local Purchases = require(script.Parent:WaitForChild("Purchases"))

local USE_COOLDOWN = 0.5
local lastUseAt: { [Player]: number } = {}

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

function Local.Count(data): number
	local value = data.rainbowWorms()
	return if typeof(value) == "number" and value == value then math.max(0, value) else 0
end

function Local.OnUse(player: Player)
	local now = os.clock()
	if now - (lastUseAt[player] or 0) < USE_COOLDOWN then
		return
	end
	lastUseAt[player] = now
	local data = Data.server[player]
	if not data or data.rainbowWormActive() == true then
		return
	end
	local owned = Local.Count(data)
	if owned < Config.UseCost then
		return
	end
	data.rainbowWorms(owned - Config.UseCost)
	data.rainbowWormActive(true)
end

-- Spends the active boost (the throw it was for has been tapped). True if one was active.
function Shared.Consume(player: Player): boolean
	local data = Data.server[player]
	if not data or data.rainbowWormActive() ~= true then
		return false
	end
	data.rainbowWormActive(false)
	return true
end

function Shared.IsActive(player: Player): boolean
	local data = Data.server[player]
	return data ~= nil and data.rainbowWormActive() == true
end

function Shared.OnStart()
	Local.EnsureRemote("UseRainbowWorm").OnServerEvent:Connect(Local.OnUse)

	if Config.ProductId ~= 0 then
		Purchases.Register(Config.ProductId, function(player: Player): boolean
			local data = Data.server[player]
			if not data then
				return false -- data not loaded: Roblox retries the receipt later
			end
			if data.rainbowWormActive() == true then
				data.rainbowWorms(Local.Count(data) + 1)
			else
				data.rainbowWormActive(true)
			end
			return true
		end)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		lastUseAt[player] = nil
	end)
end

return Shared
