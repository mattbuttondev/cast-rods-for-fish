--[[
	Notifications (server)
	Pop-up messages at the top of the screen (MessagesGui.MessageFrame banners, shown by the client's
	Scripts/Notify) sent over Remotes.Notify.

		Notifications.Send(player, "Success" | "Error" | "Notice", text, sound?)

	sound (optional) overrides the banner's sound with a Scripts/UiSounds name, or "None":
		Notifications.Send(player, "Success", "Sold for $360!", "Purchase")
]]

local Shared = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AnnouncementConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Announcements"))
local FishingCreatures = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("FishingCreatures"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
local ChatAnnouncements = require(script.Parent:WaitForChild("ChatAnnouncements"))
local AnnouncementRichText = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("AnnouncementRichText"))

local KINDS = { Success = true, Error = true, Notice = true, RecoveredCatch = true }
local SOUNDS = { Success = true, Error = true, Purchase = true, None = true }

local remote: RemoteEvent? = nil

local function getRemote(): RemoteEvent
	if remote and remote.Parent then
		return remote
	end
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	local found = remotes:FindFirstChild("Notify")
	if not (found and found:IsA("RemoteEvent")) then
		if found then
			found:Destroy()
		end
		found = Instance.new("RemoteEvent")
		found.Name = "Notify"
		found.Parent = remotes
	end
	remote = found :: RemoteEvent
	return remote :: RemoteEvent
end

function Shared.Send(player: Player, kind: string, text: string, sound: string?)
	if not KINDS[kind] or typeof(text) ~= "string" or text == "" then
		return
	end
	getRemote():FireClient(player, kind, text, if sound and SOUNDS[sound] then sound else nil)
end

function Shared.BroadcastGeneric(text: string, animated: boolean, speed: string, displayTime: number, styles: string?, adminBanner: boolean?, senderId: number?)
	local kind = if adminBanner then "AdminMessage" else "Generic"
	if adminBanner then
		text, styles = AnnouncementRichText.WithAdminPrefix(text, styles)
	end
	getRemote():FireAllClients(kind, text, nil, animated, speed, displayTime, styles, senderId)
end

function Shared.AnnounceBoost(player: Player, effect: string, multiplier: number, endsAt: number)
	getRemote():FireClient(player, "AdminBoost", effect, multiplier, endsAt)
end

function Shared.AnnounceRainbowWormGift(player: Player, quantity: number)
	getRemote():FireClient(player, "RainbowWormGift", quantity)
end

function Shared.AnnounceLuckyCatch(catcher: Player, key: string)
	local oneIn = FishingCreatures.RevealOdds(key)
	local tier = AnnouncementConfig.LuckyCatchTier(oneIn)
	if not tier then
		return
	end
	if tier.ServerWide then
		getRemote():FireAllClients("LuckyCatch", catcher.Name, key, oneIn)
	else
		getRemote():FireClient(catcher, "LuckyCatch", catcher.Name, key, oneIn)
	end
end

function Shared.AnnounceCatchInChat(catcher: Player, key: string)
	local oneIn = FishingCreatures.RevealOdds(key)
	local tier, revealTier = AnnouncementConfig.LuckyCatchTier(oneIn)
	if not tier or not tier.ServerWide then
		return
	end

	local name = FishingCreatures.DisplayName(key)
	local label = revealTier.Label:gsub("!+$", "")
	local odds = NumberFormat.Abbreviate(oneIn, 2):upper()
	ChatAnnouncements.Broadcast(`@{catcher.Name} caught {name}! ({label} · 1 in {odds})`, nil, oneIn, key)
end

function Shared.OnStart()
	getRemote()
end

return Shared
