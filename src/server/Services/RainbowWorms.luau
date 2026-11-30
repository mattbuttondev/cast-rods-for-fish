--[[
	RainbowWorms (server)
	Purchases add worms to the saved stock. Preparing a worm marks the current power meter
	as ready. FishingServer spends one when it accepts the player's tap.
]]

local Local = {}
local Shared = {}
local TutorialGate = require(game:GetService("ReplicatedStorage"):WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RainbowWorms"))
local Purchases = require(script.Parent:WaitForChild("Purchases"))

local USE_COOLDOWN = 0.5
local RECEIPT_SAVE_TIMEOUT = 10
local lastUseAt: { [Player]: number } = {}
local openMeters: { [Player]: Model } = {}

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

function Shared.SetMeterOpen(player: Player, open: boolean)
	openMeters[player] = if open then player.Character else nil
	if not open then
		player:SetAttribute(Config.ReadyAttribute, nil)
	end
end

function Local.Prepare(player: Player)
	local character = openMeters[player]
	if not character or character ~= player.Character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local data = Data.server[player]
	if data and Local.Count(data) >= Config.UseCost then
		player:SetAttribute(Config.ReadyAttribute, true)
	end
end

function Local.OnUse(player: Player)
	local now = os.clock()
	if now - (lastUseAt[player] or 0) < USE_COOLDOWN then
		return
	end
	lastUseAt[player] = now
	if not TutorialGate.Allows("RainbowWorm", player) then
		return
	end
	Local.Prepare(player)
end

function Shared.Consume(player: Player): boolean
	if openMeters[player] ~= player.Character or player:GetAttribute(Config.ReadyAttribute) ~= true then
		return false
	end
	local data = Data.server[player]
	if not data then
		return false
	end
	local owned = Local.Count(data)
	if owned < Config.UseCost then
		return false
	end
	data.rainbowWorms(owned - Config.UseCost)
	return true
end

local function ReceiptSaved(profile, purchaseId: string): boolean
	local receipts = profile.LastSavedData.rainbowWormReceipts
	return typeof(receipts) == "table" and receipts[purchaseId] == true
end

function Local.OnPurchase(player: Player, receipt): boolean
	local purchaseId = receipt.PurchaseId
	local data = Data.server[player]
	local profile = Data.server.Service:getProfile(player)
	if typeof(purchaseId) ~= "string" or purchaseId == "" or not data or not profile or not profile:IsActive() then
		return false
	end
	if ReceiptSaved(profile, purchaseId) then
		return true
	end

	-- ProfileStore saves the stock and the receipt ID together under its session lock.
	local receipts = profile.Data.rainbowWormReceipts
	if typeof(receipts) ~= "table" then
		receipts = {}
		profile.Data.rainbowWormReceipts = receipts
	end
	if receipts[purchaseId] ~= true then
		local newStock = Local.Count(data) + 1
		receipts[purchaseId] = true
		data.rainbowWorms(newStock)
		Local.Prepare(player)
	end

	profile:Save()
	local deadline = os.clock() + RECEIPT_SAVE_TIMEOUT
	while not ReceiptSaved(profile, purchaseId) and profile:IsActive() and os.clock() < deadline do
		task.wait(0.2)
	end
	return ReceiptSaved(profile, purchaseId)
end

function Shared.OnStart()
	Local.EnsureRemote("UseRainbowWorm").OnServerEvent:Connect(Local.OnUse)

	if Config.ProductId ~= 0 then
		Purchases.Register(Config.ProductId, Local.OnPurchase)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		lastUseAt[player] = nil
		openMeters[player] = nil
	end)
end

return Shared
