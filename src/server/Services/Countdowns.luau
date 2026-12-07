local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local MessagingService = game:GetService("MessagingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local configs = ReplicatedStorage:WaitForChild("Configs")
local scripts = ReplicatedStorage:WaitForChild("Scripts")
local Admin = require(configs:WaitForChild("Admin"))
local AnnouncementConfig = require(configs:WaitForChild("Announcements"))
local Countdown = require(scripts:WaitForChild("Countdown"))
local RichText = require(scripts:WaitForChild("AnnouncementRichText"))

local Shared = {}
local TOPIC = "AdminCountdownV1"
local STATE_KEY = "Current"
local SYNC_INTERVAL = 30
local store = MemoryStoreService:GetHashMap(TOPIC)
local inStudio = RunService:IsStudio()
local revision = 0
local updating = false

local function apply(remote: RemoteFunction, state: any)
	if typeof(state) ~= "table" or typeof(state.revision) ~= "number" or state.revision <= revision
		or typeof(state.text) ~= "string" or typeof(state.endsAt) ~= "number" then
		return
	end
	revision = state.revision
	local active = state.endsAt > workspace:GetServerTimeNow()
	remote:SetAttribute(Countdown.StateAttribute, if active then HttpService:JSONEncode(state) else nil)
	if active then
		local currentRevision = revision
		task.delay(state.endsAt - workspace:GetServerTimeNow(), function()
			if revision == currentRevision then
				remote:SetAttribute(Countdown.StateAttribute, nil)
			end
		end)
	end
end

local function setState(remote: RemoteFunction, text: string, duration: number, messageColor: string?, timerColor: string?): (boolean, string)
	local now = workspace:GetServerTimeNow()
	local state = {
		text = text,
		messageColor = messageColor,
		timerColor = timerColor,
		endsAt = if duration > 0 then now + duration else 0,
		revision = math.max(revision + 1, math.floor(now * 1000)),
	}
	if inStudio then
		apply(remote, state)
		return true, if duration > 0 then "Countdown started in this Studio session." else "Countdown stopped."
	end

	local saved, snapshot = pcall(store.UpdateAsync, store, STATE_KEY, function(previous)
		if typeof(previous) == "table" and typeof(previous.revision) == "number" then
			state.revision = math.max(state.revision, previous.revision + 1)
		end
		return state
	end, Countdown.MaxSeconds + 120)
	if not saved then
		warn("[Countdowns] Could not save state:", snapshot)
		return false, "Could not update the countdown. Try again."
	end
	apply(remote, snapshot)
	local published, err = pcall(MessagingService.PublishAsync, MessagingService, TOPIC, snapshot)
	if not published then
		warn("[Countdowns] Could not broadcast state:", err)
		-- Other servers can still read the saved state on their next sync.
		return true, "Countdown updated. Other servers are syncing."
	end
	return true, if duration > 0 then "Countdown started." else "Countdown stopped."
end

local function update(remote: RemoteFunction, player: Player, action: any, text: any, duration: any, messageColor: any, timerColor: any): (boolean, string)
	if not Admin.IsAdmin(player) then
		return false, "Admin access required."
	end
	if updating then
		return false, "The countdown is updating."
	end
	if action == "Stop" then
		updating = true
		local ok, status = setState(remote, "", 0)
		updating = false
		return ok, status
	end
	if action ~= "Start" or typeof(duration) ~= "number" or duration % 1 ~= 0 or duration < 1 or duration > Countdown.MaxSeconds then
		return false, "Choose a duration between 1 second and 60 minutes."
	end
	if typeof(text) ~= "string" or #text > AnnouncementConfig.MaxBytes or not utf8.len(text) then
		return false, "Enter a shorter countdown message."
	end
	messageColor = if messageColor == nil then "Default" else messageColor
	timerColor = if timerColor == nil then "Default" else timerColor
	if not table.find(RichText.Palette, messageColor) or not table.find(RichText.Palette, timerColor) then
		return false, "Choose a valid message and timer colour."
	end
	text = RichText.Normalize(text)
	local length = utf8.len(text)
	if not length or length == 0 or length > AnnouncementConfig.MaxCharacters or text:find("%c") then
		return false, "Enter a message of up to " .. AnnouncementConfig.MaxCharacters .. " characters."
	end

	updating = true
	local filtered, clean = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId):GetNonChatStringForBroadcastAsync()
	end)
	if not filtered or typeof(clean) ~= "string" or not clean:find("%S") then
		updating = false
		return false, "Roblox could not filter this message. Try again."
	end
	local ok, status = setState(remote, clean, duration, messageColor, timerColor)
	updating = false
	return ok, status
end

function Shared.OnStart()
	local remote = Instance.new("RemoteFunction")
	remote.Name = Countdown.RemoteName
	remote.OnServerInvoke = function(player, action, text, duration, messageColor, timerColor)
		return update(remote, player, action, text, duration, messageColor, timerColor)
	end
	remote.Parent = ReplicatedStorage:WaitForChild("Remotes")

	if inStudio then
		return
	end
	task.spawn(function()
		while true do
			local subscribed, connection = pcall(MessagingService.SubscribeAsync, MessagingService, TOPIC, function(message)
				apply(remote, message.Data)
			end)
			if subscribed then
				break
			end
			warn("[Countdowns] Subscription failed:", connection)
			task.wait(15)
		end
	end)
	task.spawn(function()
		while true do
			local ok, snapshot = pcall(store.GetAsync, store, STATE_KEY)
			if ok then
				apply(remote, snapshot)
			end
			task.wait(SYNC_INTERVAL)
		end
	end)
end

return Shared
