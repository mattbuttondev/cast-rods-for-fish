local Shared = {}

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local MessagingService = game:GetService("MessagingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local AnnouncementConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Announcements"))
local remote = ReplicatedStorage:WaitForChild("ChatAnnouncement") :: RemoteEvent
-- Keep the original topic so purchases still reach servers running the previous version.
local TOPIC = "PurchaseAnnouncementsV1"
local seen: { [string]: boolean } = {}

local function deliver(payload: any)
	if typeof(payload) ~= "table" or typeof(payload.id) ~= "string" or #payload.id > 128
		or typeof(payload.text) ~= "string" or #payload.text > 300 or seen[payload.id] then
		return
	end

	-- Other servers on an older version may still publish lower-tier catches.
	local catchOdds = payload.catchOdds
	if catchOdds ~= nil and (typeof(catchOdds) ~= "number" or not AnnouncementConfig.LuckyCatchTier(catchOdds)) then
		return
	end

	seen[payload.id] = true
	task.delay(120, function()
		seen[payload.id] = nil
	end)
	remote:FireAllClients(payload.text, payload.catchOdds, payload.catchKey)
end

function Shared.Broadcast(text: string, id: string?, catchOdds: number?, catchKey: string?)
	local payload = { id = id or HttpService:GenerateGUID(false), text = text, catchOdds = catchOdds, catchKey = catchKey }
	deliver(payload)
	if not RunService:IsStudio() then
		task.defer(function()
			local published, err = pcall(MessagingService.PublishAsync, MessagingService, TOPIC, payload)
			if not published then
				warn("[ChatAnnouncements] Publish failed:", err)
			end
		end)
	end
end

local function createAnnouncementChannel()
	local channels = TextChatService:WaitForChild("TextChannels")
	local channel = Instance.new("TextChannel")
	channel.Name = "Announcements"
	channel.ShouldDeliverCallback = function()
		return false
	end
	channel.Parent = channels

	local function addReader(player: Player)
		local ok, source = pcall(channel.AddUserAsync, channel, player.UserId)
		if ok and source then
			source.CanSend = false
		end
	end

	Players.PlayerAdded:Connect(addReader)
	for _, player in Players:GetPlayers() do
		task.spawn(addReader, player)
	end
end

function Shared.OnStart()
	createAnnouncementChannel()
	if RunService:IsStudio() then
		return
	end
	while true do
		local ok, err = pcall(MessagingService.SubscribeAsync, MessagingService, TOPIC, function(message)
			deliver(message.Data)
		end)
		if ok then
			return
		end
		warn("[ChatAnnouncements] Subscription failed:", err)
		task.wait(15)
	end
end

return Shared
