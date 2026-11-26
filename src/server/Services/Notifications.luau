--[[
	Notifications (server)
	Pop-up messages at the top of the screen (MainGui.MessageFrame banners, shown by the client's
	Scripts/Notify) sent over Remotes.Notify.

		Notifications.Send(player, "Success" | "Error" | "Notice", text, sound?)

	sound (optional) overrides the banner's sound with a Scripts/UiSounds name, or "None":
		Notifications.Send(player, "Success", "Sold for $360!", "Purchase")
]]

local Shared = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KINDS = { Success = true, Error = true, Notice = true }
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

function Shared.OnStart()
	getRemote()
end

return Shared
