--[[
	Gamepasses (server)
	Game pass ownership and effects (Configs.Gamepasses).

	On join each pass with a PassId is checked with UserOwnsGamePassAsync; a purchase in this server
	(PromptGamePassPurchaseFinished) counts at once. Owned passes set the player attribute
	Configs.Gamepasses.Attribute(key) (the client shows OWNED / the HUD badge from it) and apply:

		XpMultiplier    Leveling.SetXpMultiplier(player, "Gamepass" .. key, x)
		CashMultiplier  read by Plots.PayIncome / OfflineEarnings via Shared.CashMultiplier

		Gamepasses.Owns(player, key, wait?)         -- wait = yield until the join check is done
		Gamepasses.CashMultiplier(player, wait?)    -- product of owned passes' CashMultiplier
]]

local Local = {}
local Shared = {}

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Gamepasses"))
local Leveling = require(script.Parent:WaitForChild("Leveling"))
local Notifications = require(script.Parent:WaitForChild("Notifications"))
local PurchaseAnnouncements = require(script.Parent:WaitForChild("PurchaseAnnouncements"))

-- player -> pass key -> true
local owned: { [Player]: { [string]: boolean } } = {}
-- players whose join check has finished
local checked: { [Player]: boolean } = {}

function Local.Grant(player: Player, key: string)
	local pass = Config.Passes[key]
	local set = owned[player]
	if not pass or not set or set[key] then
		return
	end
	set[key] = true
	player:SetAttribute(Config.Attribute(key), true)
	if pass.XpMultiplier then
		Leveling.SetXpMultiplier(player, "Gamepass" .. key, pass.XpMultiplier)
	end
end

function Local.Check(player: Player)
	owned[player] = {}
	for key, pass in Config.Passes do
		if pass.PassId == 0 then
			continue
		end
		local ok, has = false, false
		for attempt = 1, 3 do
			ok, has = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.PassId)
			if ok or not player.Parent then
				break
			end
			task.wait(attempt)
		end
		if not ok then
			warn(`[Gamepasses] could not check {key} for {player.Name}: {has}`)
		elseif has and player.Parent then
			Local.Grant(player, key)
		end
	end
	checked[player] = true
end

function Local.WaitChecked(player: Player)
	local deadline = os.clock() + 15
	while not checked[player] and player.Parent and os.clock() < deadline do
		task.wait(0.1)
	end
end

function Shared.Owns(player: Player, key: string, wait: boolean?): boolean
	if wait then
		Local.WaitChecked(player)
	end
	local set = owned[player]
	return set ~= nil and set[key] == true
end

function Shared.CashMultiplier(player: Player, wait: boolean?): number
	if wait then
		Local.WaitChecked(player)
	end
	local total = 1
	local set = owned[player]
	if set then
		for key in set do
			local pass = Config.Passes[key]
			if pass and typeof(pass.CashMultiplier) == "number" then
				total *= pass.CashMultiplier
			end
		end
	end
	return total
end

function Shared.OnStart()
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
		if not purchased then
			return
		end
		for key, pass in Config.Passes do
			if pass.PassId ~= 0 and pass.PassId == passId then
				Local.Grant(player, key)
				Notifications.Send(player, "Success", "Pass unlocked!", "None")
				PurchaseAnnouncements.Broadcast(
					`pass:{player.UserId}:{passId}`, player.Name, passId, Enum.InfoType.GamePass
				)
				break
			end
		end
	end)
	Players.PlayerAdded:Connect(Local.Check)
	for _, player in Players:GetPlayers() do
		task.spawn(Local.Check, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
		checked[player] = nil
	end)
end

return Shared
