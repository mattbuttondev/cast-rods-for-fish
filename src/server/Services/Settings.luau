--[[
	Settings (server)
	Saves the settings menu (Controllers/Settings) to the player's data over
	Remotes.SetSetting(key, value). Only the keys below are accepted.
]]

local Local = {}
local Shared = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local RateLimit = require(script.Parent.Parent.Utils.RateLimit)
local allowRequest = RateLimit.new(8, 1)
local Admin = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Admin"))
local Titles = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Titles"))
local Overhead = require(script.Parent:WaitForChild("Overhead"))

-- key -> accepted value type
local KEYS = {
	musicVolume = "volume",
	sfxVolume = "volume",
	showOtherPets = "toggle",
	showOwnPets = "toggle",
	preventPlayerHooks = "toggle",
	selectedTitle = "title",
}

local OWNER_KEYS = {
	showAdminButton = true,
	showOwnerTitle = true,
}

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

function Local.OnSetSetting(player: Player, key: any, value: any)
	if not allowRequest(player) then
		return
	end
	if typeof(key) ~= "string" then
		return
	end
	local kind = KEYS[key]
	if OWNER_KEYS[key] and Admin.IsAdmin(player) then
		kind = "toggle"
	end
	if not kind then
		return
	end
	if kind == "volume" then
		if typeof(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
			return
		end
		value = math.clamp(math.floor(value * 100 + 0.5) / 100, 0, 1)
	elseif kind == "title" then
		if typeof(value) ~= "string" or #value > 32 or not Overhead.CanSelectTitle(player, value) then
			return
		end
		value = Titles.SelectionKey(value)
	elseif typeof(value) ~= "boolean" then
		return
	end
	local data = Data.server[player]
	if not data then
		return
	end
	if data[key]() ~= value then
		data[key](value)
		if key == "preventPlayerHooks" then
			player:SetAttribute("PreventPlayerHooks", value)
		end
	end
end

function Shared.OnStart()
	Local.EnsureRemote("SetSetting").OnServerEvent:Connect(Local.OnSetSetting)
end

return Shared
