--[[
	Codes (server)
	Remotes.RedeemCode(text) from the shop's code box (Controllers/Codes). Looks the code up in
	Configs.Codes (case and spaces ignored), records it in Data.redeemedCodes (once per
	player) and refreshes the overhead title (Services/Overhead). Feedback goes back as a
	Notify banner (Services/Notifications).
]]

local Local = {}
local Shared = {}
local TutorialGate = require(game:GetService("ReplicatedStorage"):WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Codes"))
local Notifications = require(script.Parent:WaitForChild("Notifications"))
local Overhead = require(script.Parent:WaitForChild("Overhead"))

local COOLDOWN = 1
local lastAt: { [Player]: number } = {}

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

-- Configs.Codes key for typed text, or nil.
function Local.Find(text: string): string?
	local wanted = string.upper((string.gsub(text, "%s", "")))
	for code in Config.Codes do
		if string.upper(code) == wanted then
			return code
		end
	end
	return nil
end

function Local.OnRedeem(player: Player, text: any)
	if typeof(text) ~= "string" or #text > 50 then
		return
	end
	if not TutorialGate.Allows("Codes", player, Notifications) then
		return
	end
	local now = os.clock()
	if now - (lastAt[player] or 0) < COOLDOWN then
		return
	end
	lastAt[player] = now
	local data = Data.server[player]
	if not data then
		return
	end
	local code = Local.Find(text)
	if not code then
		Notifications.Send(player, "Error", "That code doesn't exist!")
		return
	end
	local entry = Config.Codes[code]
	if entry.Repeatable then
		Notifications.Send(player, "Success", entry.Message or "Code redeemed!")
		return
	end
	local redeemed = data.redeemedCodes()
	if typeof(redeemed) == "table" and redeemed[code] == true then
		Notifications.Send(player, "Error", "You've already redeemed this code!")
		return
	end
	local copy = if typeof(redeemed) == "table" then table.clone(redeemed) else {}
	copy[code] = true
	data.redeemedCodes(copy)
	Overhead.Refresh(player)
	Notifications.Send(player, "Success", Config.Codes[code].Message or "Code redeemed!")
end

function Shared.OnStart()
	Local.EnsureRemote("RedeemCode").OnServerEvent:Connect(Local.OnRedeem)
	Players.PlayerRemoving:Connect(function(player)
		lastAt[player] = nil
	end)
end

return Shared
