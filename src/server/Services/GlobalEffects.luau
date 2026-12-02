local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local MemoryStoreService = game:GetService("MemoryStoreService")
local MessagingService = game:GetService("MessagingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local configs = ReplicatedStorage:WaitForChild("Configs")
local Admin = require(configs:WaitForChild("Admin"))
local Effects = require(configs:WaitForChild("GlobalEffects"))
local WormConfig = require(configs:WaitForChild("RainbowWorms"))
local Notifications = require(script.Parent:WaitForChild("Notifications"))
local RainbowWorms = require(script.Parent:WaitForChild("RainbowWorms"))

local EffectsService = {}
local IS_STUDIO = RunService:IsStudio()
local TOPIC = "GlobalEffectsV1"
local KEY = "ActiveEffects"
local STATE_TTL = 2 * 24 * 60 * 60
-- Roblox isolates Studio MemoryStore data from published servers.
local store = MemoryStoreService:GetHashMap(TOPIC)

local GIFT_COOLDOWN = 10
local GIFT_WINDOW = 300
local BOOST_ANNOUNCEMENT_WINDOW = 60

local state = { revision = 0, effects = {} }
local updating = false
local nextStudioGift = 0
local joinedAt: { [Player]: number } = {}
local seenGifts: { [string]: boolean } = {}

local function trackJoin(player: Player)
	joinedAt[player] = workspace:GetServerTimeNow()
end

local function deliverGift(gift: any)
	local now = workspace:GetServerTimeNow()
	if typeof(gift) ~= "table" or typeof(gift.id) ~= "string" or #gift.id ~= 36
		or typeof(gift.sentAt) ~= "number" or not (gift.sentAt <= now + 5 and gift.sentAt > now - GIFT_WINDOW)
		or typeof(gift.announce) ~= "boolean" or seenGifts[gift.id] then
		return
	end
	local quantity = WormConfig.ValidateGiftQuantity(if gift.quantity == nil then 1 else gift.quantity)
	if not quantity then
		return
	end
	seenGifts[gift.id] = true
	task.delay(GIFT_WINDOW + 5, function()
		seenGifts[gift.id] = nil
	end)

	local function grant(player: Player): boolean
		if not RainbowWorms.Grant(player, quantity) then
			return false
		end
		if gift.announce then
			Notifications.AnnounceRainbowWormGift(player, quantity)
		end
		return true
	end

	for _, player in Players:GetPlayers() do
		local joined = joinedAt[player]
		if joined and joined <= gift.sentAt and not grant(player) then
			-- Players already here may still be loading their inventory.
			task.spawn(function()
				while joinedAt[player] and workspace:GetServerTimeNow() < gift.sentAt + GIFT_WINDOW do
					task.wait(0.5)
					if not joinedAt[player] or grant(player) then
						break
					end
				end
			end)
		end
	end
end

local function validEffect(effect: any): boolean
	return typeof(effect) == "table" and Effects.ValidateMultiplier(effect.multiplier) ~= nil
		and typeof(effect.endsAt) == "number" and effect.endsAt > 0 and effect.endsAt < math.huge
end

local function apply(snapshot: any)
	if typeof(snapshot) ~= "table" then
		return
	end
	-- Gift delivery is independent of boost revisions. A poll can recover gifts missed in transit.
	if typeof(snapshot.gifts) == "table" then
		for _, gift in snapshot.gifts do
			deliverGift(gift)
		end
	end
	if typeof(snapshot.revision) ~= "number"
		or not (snapshot.revision > state.revision and snapshot.revision < math.huge)
		or typeof(snapshot.effects) ~= "table" then
		return
	end

	local previousEffects = state.effects
	state = snapshot
	local now = workspace:GetServerTimeNow()
	for _, kind in Effects.Kinds do
		local effect = snapshot.effects[kind]
		local attribute = Effects.Attribute(kind)
		if validEffect(effect) and effect.endsAt > now then
			local value = Effects.Encode(effect.multiplier, effect.endsAt)
			if ReplicatedStorage:GetAttribute(attribute) ~= value then
				ReplicatedStorage:SetAttribute(attribute, value)
				local announcedAt = effect.announcedAt
				local previous = previousEffects[kind]
				if typeof(announcedAt) == "number" and announcedAt > now - BOOST_ANNOUNCEMENT_WINDOW
					and (not previous or previous.announcedAt ~= announcedAt) then
					for _, player in Players:GetPlayers() do
						local joined = joinedAt[player]
						if joined and joined <= announcedAt then
							Notifications.AnnounceBoost(player, kind, effect.multiplier, effect.endsAt)
						end
					end
				end
				task.spawn(function()
					local remaining = effect.endsAt - workspace:GetServerTimeNow()
					while remaining > 0 and ReplicatedStorage:GetAttribute(attribute) == value do
						task.wait(remaining)
						remaining = effect.endsAt - workspace:GetServerTimeNow()
					end
					if ReplicatedStorage:GetAttribute(attribute) == value then
						ReplicatedStorage:SetAttribute(attribute, nil)
					end
				end)
			end
		else
			ReplicatedStorage:SetAttribute(attribute, nil)
		end
	end
end

local function updateEffect(kind: string, multiplier: number?, minutes: number?, expected: string?, announce: boolean?): (boolean, string)
	if updating then
		return false, "An effect is being updated. Try again in a moment."
	end

	updating = true
	local latest
	local saved, snapshot = pcall(function()
		return store:UpdateAsync(KEY, function(previous)
			latest = previous
			local now = workspace:GetServerTimeNow()
			local effects = {}
			if previous then
				for _, name in Effects.Kinds do
					local effect = previous.effects[name]
					if validEffect(effect) and effect.endsAt > now then
						effects[name] = effect
					end
				end
			end

			if multiplier and minutes then
				effects[kind] = {
					multiplier = multiplier,
					endsAt = now + minutes * 60,
					announcedAt = if announce then now else nil,
				}
			else
				local active = effects[kind]
				-- A click on an old card must never cancel its replacement.
				if not active or Effects.Encode(active.multiplier, active.endsAt) ~= expected then
					return nil
				end
				effects[kind] = nil
			end

			return {
				revision = math.max(now, if previous then previous.revision + 0.001 else 0),
				effects = effects,
				gifts = if previous then previous.gifts else nil,
			}
		end, STATE_TTL)
	end)

	if not saved then
		updating = false
		warn("[GlobalEffects] Save failed:", snapshot)
		return false, "Roblox could not update the effect. Try again."
	end
	if not snapshot then
		updating = false
		apply(latest)
		return false, "This effect expired or was replaced. Check the active effects."
	end

	apply(snapshot)
	local name = Effects.Labels[kind]
	local action = if multiplier then `Started {Effects.FormatMultiplier(multiplier)}x {name}` else `Cancelled {name}`
	if IS_STUDIO then
		updating = false
		return true, action .. " for Studio playtests."
	end

	-- Publish only the boost state. The gift history can exceed the messaging payload limit.
	local published, err = pcall(MessagingService.PublishAsync, MessagingService, TOPIC, {
		revision = snapshot.revision,
		effects = snapshot.effects,
	})
	updating = false
	if not published then
		warn("[GlobalEffects] Publish failed:", err)
		return true, action .. ". Other servers will pick it up on their next sync."
	end
	return true, action .. " globally."
end

local function activate(player: Player, kind: any, value: any, minutes: any, announce: any): (boolean, string)
	if not Admin.IsAdmin(player) then
		return false, "Admin access required."
	end
	if typeof(kind) ~= "string" or not table.find(Effects.Kinds, kind) then
		return false, "Choose an effect."
	end
	local multiplier = Effects.ValidateMultiplier(value)
	if not multiplier then
		return false, `Enter a multiplier from {Effects.MinMultiplier} to {Effects.MaxMultiplier} with up to two decimal places.`
	end
	if typeof(minutes) ~= "number" or not (minutes >= 1 and minutes <= Effects.MaxMinutes and minutes % 1 == 0) then
		return false, `Enter a whole duration from 1 to {Effects.MaxMinutes} minutes.`
	end
	if announce ~= nil and typeof(announce) ~= "boolean" then
		return false, "Choose whether to show the announcement."
	end
	return updateEffect(kind, multiplier, minutes, nil, announce == true)
end

local function cancel(player: Player, kind: any, expected: any): (boolean, string)
	if not Admin.IsAdmin(player) then
		return false, "Admin access required."
	end
	if typeof(kind) ~= "string" or not table.find(Effects.Kinds, kind)
		or typeof(expected) ~= "string" or #expected > 40 then
		return false, "Choose an active effect."
	end
	return updateEffect(kind, nil, nil, expected)
end

local function giftRainbowWorm(player: Player, announce: any, requestedQuantity: any): (boolean, string)
	if not Admin.IsAdmin(player) then
		return false, "Admin access required."
	end
	if typeof(announce) ~= "boolean" then
		return false, "Choose whether to show the announcement."
	end

	local quantity = WormConfig.ValidateGiftQuantity(if requestedQuantity == nil then 1 else requestedQuantity)
	if not quantity then
		return false, `Enter a whole number from 1 to {WormConfig.MaxGiftQuantity}.`
	end
	local amount = `{quantity} {WormConfig.GiftLabel(quantity)} per player`
	local gift = {
		id = HttpService:GenerateGUID(false),
		sentAt = workspace:GetServerTimeNow(),
		announce = announce,
		quantity = quantity,
	}
	if IS_STUDIO then
		if gift.sentAt < nextStudioGift then
			return false, "Wait a few seconds before gifting again."
		end
		nextStudioGift = gift.sentAt + GIFT_COOLDOWN
		deliverGift(gift)
		return true, `Gifted {amount} in this Studio session.`
	end

	local saved, snapshot = pcall(store.UpdateAsync, store, KEY, function(previous)
		local gifts = {}
		for _, entry in (if previous and previous.gifts then previous.gifts else {}) do
			if entry.sentAt > gift.sentAt - GIFT_COOLDOWN then
				return nil
			end
			if entry.sentAt > gift.sentAt - GIFT_WINDOW then
				table.insert(gifts, entry)
			end
		end
		table.insert(gifts, gift)
		return {
			revision = if previous then previous.revision else 0,
			effects = if previous then previous.effects else {},
			gifts = gifts,
		}
	end, STATE_TTL)
	if not saved then
		warn("[GlobalEffects] Could not save Rainbow Worm gift:", snapshot)
		return false, "Roblox could not send the gift. Try again."
	end
	if not snapshot then
		return false, "Wait a few seconds before gifting again."
	end

	apply(snapshot)
	local published, err = pcall(MessagingService.PublishAsync, MessagingService, TOPIC, { gifts = { gift } })
	if not published then
		warn("[GlobalEffects] Could not publish Rainbow Worm gift:", err)
		return true, `Queued {amount}. Other servers will pick it up on their next sync.`
	end
	return true, `Sent {amount} to active servers.`
end

function EffectsService.OnStart()
	Players.PlayerAdded:Connect(trackJoin)
	for _, player in Players:GetPlayers() do
		trackJoin(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		joinedAt[player] = nil
	end)

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	for name, handler in {
		ActivateGlobalEffect = activate,
		CancelGlobalEffect = cancel,
		GiftRainbowWorm = giftRainbowWorm,
	} do
		local remote = Instance.new("RemoteFunction")
		remote.Name = name
		remote.OnServerInvoke = handler
		remote.Parent = remotes
	end

	if not IS_STUDIO then
		task.spawn(function()
			while true do
				local ok, result = pcall(MessagingService.SubscribeAsync, MessagingService, TOPIC, function(message)
					apply(message.Data)
				end)
				if ok then
					break
				end
				warn("[GlobalEffects] Subscription failed:", result)
				task.wait(15 + math.random() * 5)
			end
		end)
	end
	while true do
		local ok, snapshot = pcall(store.GetAsync, store, KEY)
		if ok then
			apply(snapshot)
		else
			warn("[GlobalEffects] Sync failed:", snapshot)
		end
		task.wait((if ok then 30 else 8) + math.random() * 5)
	end
end

return EffectsService
