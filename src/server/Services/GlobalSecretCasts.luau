local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Admin = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Admin"))
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local castRemote = remotes:WaitForChild("CastRod")

local Service = {}
local IS_STUDIO = RunService:IsStudio()
local CHANNEL = "GlobalSecretCastsV1"
local KEY = "State"
local store = if IS_STUDIO then nil else DataStoreService:GetDataStore(CHANNEL)

local revision = 0
local updating = false

local function apply(state: any)
	if typeof(state) ~= "table" or typeof(state.enabled) ~= "boolean"
		or typeof(state.revision) ~= "number" or state.revision % 1 ~= 0
		or state.revision <= revision then
		return
	end

	revision = state.revision
	castRemote:SetAttribute("ForceSecretCasts", state.enabled)
end

local function setEnabled(player: Player, enabled: any): (boolean, string?)
	if not Admin.IsAdmin(player) or typeof(enabled) ~= "boolean" then
		return false, "Admin access and a valid toggle value are required."
	end
	if IS_STUDIO then
		apply({ enabled = enabled, revision = revision + 1 })
		return true
	end
	if updating then
		return false, "Secret Casts are already being updated. Try again in a moment."
	end

	updating = true
	local saved, state = pcall(function()
		return store:UpdateAsync(KEY, function(previous)
			local previousRevision = if previous then previous.revision else 0
			return { enabled = enabled, revision = math.max(previousRevision, revision) + 1 }
		end)
	end)
	updating = false
	if not saved then
		warn("[GlobalSecretCasts] Save failed:", state)
		return false, "Could not update global Secret Casts. Try again."
	end

	apply(state)
	task.defer(function()
		local published, err = pcall(MessagingService.PublishAsync, MessagingService, CHANNEL, state)
		if not published then
			warn("[GlobalSecretCasts] Publish failed:", err)
		end
	end)
	return true
end

function Service.OnStart()
	local remote = Instance.new("RemoteFunction")
	remote.Name = "SetGlobalSecretCasts"
	remote.OnServerInvoke = setEnabled
	remote.Parent = remotes

	if IS_STUDIO then
		return
	end

	task.spawn(function()
		while true do
			local subscribed, result = pcall(MessagingService.SubscribeAsync, MessagingService, CHANNEL, function(message)
				apply(message.Data)
			end)
			if subscribed then
				break
			end
			warn("[GlobalSecretCasts] Subscription failed:", result)
			task.wait(15 + math.random() * 5)
		end
	end)

	-- Read on startup and recover updates missed by MessagingService.
	while true do
		local ok, state = pcall(store.GetAsync, store, KEY)
		if ok then
			apply(state)
		else
			warn("[GlobalSecretCasts] Sync failed:", state)
		end
		task.wait((if ok then 30 else 8) + math.random() * 5)
	end
end

return Service
