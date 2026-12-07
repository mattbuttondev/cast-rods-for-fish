local Shared = {}

local HttpService = game:GetService("HttpService")
local MessagingService = game:GetService("MessagingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local configs = ReplicatedStorage:WaitForChild("Configs")
local Admin = require(configs:WaitForChild("Admin"))
local Config = require(configs:WaitForChild("Announcements"))
local Notifications = require(script.Parent:WaitForChild("Notifications"))
local RichText = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("AnnouncementRichText"))

local TOPIC = "AdminAnnouncementsV1"
local seen = {}
local sending = false

local function validText(text: any): boolean
	if typeof(text) ~= "string" or #text > Config.MaxBytes or not text:find("%S") or text:find("%c") then
		return false
	end
	local length = utf8.len(text)
	return length ~= nil and length <= Config.MaxCharacters
end

local function deliver(payload: any)
	if typeof(payload) ~= "table" or typeof(payload.id) ~= "string" or #payload.id ~= 36
		or typeof(payload.animated) ~= "boolean" or not validText(payload.text) or seen[payload.id] then
		return
	end
	seen[payload.id] = true
	task.delay(120, function()
		seen[payload.id] = nil
	end)
	local speed = if typeof(payload.speed) == "string" and Config.SpeedMultiplier[payload.speed] then payload.speed else Config.DefaultSpeed
	local displayTime = if table.find(Config.DisplayTimes, payload.displayTime) then payload.displayTime else Config.DefaultDisplayTime
	local styles = if RichText.IsValid(payload.text, payload.styles) then payload.styles else nil
	local adminBanner = payload.bannerStyle == Config.AdminBannerStyle
	local senderId = if adminBanner and typeof(payload.senderId) == "number" and payload.senderId > 0
		and payload.senderId % 1 == 0 then payload.senderId else nil
	Notifications.BroadcastGeneric(payload.text, payload.animated, speed, displayTime, styles, adminBanner, senderId)
end

local function send(player: Player, text: any, animated: any, speed: any, displayTime: any, styles: any, bannerStyle: any): (boolean, string)
	if not Admin.IsAdmin(player) then
		return false, "Admin access required."
	end
	if typeof(text) ~= "string" or typeof(animated) ~= "boolean" or #text > Config.MaxBytes then
		return false, "Enter a shorter message."
	end
	if not utf8.len(text) or (styles ~= nil and not RichText.IsValid(text, styles)) then
		return false, "The message formatting is invalid."
	end
	text, styles = RichText.Normalize(text, styles)
	if not validText(text) then
		return false, "Enter a message of up to " .. Config.MaxCharacters .. " characters."
	end
	speed = if speed == nil then Config.DefaultSpeed else speed
	displayTime = if displayTime == nil then Config.DefaultDisplayTime else displayTime
	if typeof(speed) ~= "string" or not Config.SpeedMultiplier[speed] or not table.find(Config.DisplayTimes, displayTime) then
		return false, "Choose a valid typing speed and read time."
	end
	bannerStyle = if bannerStyle == nil then Config.DefaultBannerStyle else bannerStyle
	if not table.find(Config.BannerStyles, bannerStyle) then
		return false, "Choose a valid banner style."
	end
	if sending then
		return false, "An announcement is currently sending."
	end

	sending = true
	local filtered, broadcast = pcall(function()
		local result = TextService:FilterStringAsync(text, player.UserId)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not filtered or not validText(broadcast) then
		sending = false
		return false, "Roblox could not filter this message. Try again."
	end

	local payload = {
		id = HttpService:GenerateGUID(false), text = broadcast, animated = animated, speed = speed, displayTime = displayTime,
		-- Moderation can change the length or alignment of text. Only keep the styles when it leaves the text intact.
		styles = if broadcast == text then styles else nil,
		bannerStyle = if bannerStyle == Config.AdminBannerStyle then bannerStyle else nil,
		senderId = if bannerStyle == Config.AdminBannerStyle then player.UserId else nil,
	}
	if #HttpService:JSONEncode(payload) > 1024 then
		sending = false
		return false, "Roblox could not fit this announcement. Shorten it and try again."
	end
	if RunService:IsStudio() then
		deliver(payload)
		sending = false
		return true, "Sent in this Studio session."
	end

	local published, err = pcall(MessagingService.PublishAsync, MessagingService, TOPIC, payload)
	sending = false
	if not published then
		warn("[Announcements] Publish failed:", err)
		return false, "Roblox could not send the announcement. Try again."
	end
	-- Show it here even if this server's subscription is still starting.
	-- The ID also covers the copy sent back by MessagingService.
	deliver(payload)
	return true, "Sent to active servers."
end

function Shared.OnStart()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local remote = Instance.new("RemoteFunction")
	remote.Name = "SendAnnouncement"
	remote.OnServerInvoke = send
	remote.Parent = remotes

	if RunService:IsStudio() then
		return
	end
	while true do
		local ok, result = pcall(MessagingService.SubscribeAsync, MessagingService, TOPIC, function(message)
			deliver(message.Data)
		end)
		if ok then
			break
		end
		warn("[Announcements] Subscription failed:", result)
		task.wait(15)
	end
end

return Shared
