--[[
	SocialPrompts (client)
	Timed Roblox prompts (Configs/SocialPrompts):

		Favourite   AvatarEditorService:PromptSetFavorite for this place once after FavoriteDelay.
		Event       SocialService:PromptRsvpToEventAsync(EventId) when the player enters the
		            billboard's floor zone, with a timed reminder after EventPromptDelay if no
		            prompt has opened yet. Players already going get EventAlreadyFollowingText.

	The timed prompts wait while the tutorial is running or the player is casting, and share one prompt lock.
	A recorded favourite suppresses reminders. The Roblox status check is best-effort and never
	requests inventory access.
]]

local Local = {}
local Shared = {}

local AvatarEditorService = game:GetService("AvatarEditorService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Data = require(ReplicatedStorage:WaitForChild("Data")).client
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("SocialPrompts"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))
local CastGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("CastGate"))
local MainGuiLayout = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MainGuiLayout"))
local Notify = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Notify"))

local player = Players.LocalPlayer

local FAVORITE_PROMPT_TIMEOUT = 90

Local.Favorited = false
Local.FavoritePrompt = nil :: {}?
Local.Prompting = false -- a favourite or event prompt is open
Local.EventGoing = false -- already RSVP'd to Config.EventId
Local.EventPromptShown = false

-- Waits `seconds`, then until the tutorial is over, the player isn't casting and no other prompt
-- is open.
function Local.WaitTurn(seconds: number)
	task.wait(seconds)
	while TutorialGate.InTutorial() or CastGate.IsCasting() or Local.Prompting do
		task.wait(2)
	end
end

function Local.RememberFavorite()
	Local.Favorited = true
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("MarkGameFavorited") :: RemoteEvent
	remote:FireServer()
end

function Local.ClearFavoritePrompt()
	Local.FavoritePrompt = nil
	Local.Prompting = false
end

function Local.PromptFavorite()
	if Local.Favorited or game.PlaceId <= 0 then
		return
	end
	if Data.gameFavorited() == true then
		Local.Favorited = true
		return
	end
	local checked, favorited = pcall(function()
		return AvatarEditorService:GetFavoriteAsync(game.PlaceId, Enum.AvatarItemType.Asset)
	end)
	if checked and favorited == true then
		Local.RememberFavorite()
		return
	end

	-- The status check can yield, so wait for the gates again before opening the dialog.
	Local.WaitTurn(0)
	if Local.Favorited then
		return
	end

	local attempt = {}
	Local.FavoritePrompt = attempt
	Local.Prompting = true
	local ok, err = pcall(function()
		AvatarEditorService:PromptSetFavorite(game.PlaceId, Enum.AvatarItemType.Asset, true)
	end)
	if not ok then
		-- Roblox can reject a request while another favourite dialog is still open.
		if not string.find(tostring(err), "in progress", 1, true) then
			warn("[SocialPrompts] favourite prompt failed:", err)
		end
		Local.ClearFavoritePrompt()
		return
	end
	task.delay(FAVORITE_PROMPT_TIMEOUT, function()
		if Local.FavoritePrompt == attempt then
			Local.ClearFavoritePrompt()
		end
	end)
end

function Local.RunFavorite()
	if game.PlaceId <= 0 then
		return
	end
	Local.WaitTurn(Config.FavoriteDelay)
	Local.PromptFavorite()
end

-- The blue floor zone around the lobby event billboard (WoodenBillboard.FloorMarking.Fill).
function Local.InEventZone(): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local world = workspace:FindFirstChild("World")
	local lobby = world and world:FindFirstChild("Lobby")
	local billboard = lobby and lobby:FindFirstChild("WoodenBillboard")
	local marking = billboard and billboard:FindFirstChild("FloorMarking")
	local fill = marking and marking:FindFirstChild("Fill")
	if not (root and root:IsA("BasePart") and fill and fill:IsA("BasePart")) then
		return false
	end
	local offset = fill.CFrame:PointToObjectSpace(root.Position)
	return math.abs(offset.X) <= fill.Size.X / 2
		and math.abs(offset.Z) <= fill.Size.Z / 2
		and offset.Y > -1
		and offset.Y < 9
end

function Local.EventBlocked(fromBillboard: boolean): boolean
	return TutorialGate.InTutorial() or CastGate.IsCasting() or (not fromBillboard and MainGuiLayout.IsTraining())
end

-- Returns false when the timed prompt should wait for a less disruptive moment.
function Local.PromptEvent(fromBillboard: boolean): boolean
	local eventId = Config.EventId
	if eventId == "" then
		if fromBillboard then
			Notify.Error("No events, stay tuned for updates!")
		end
		return true
	end
	if not fromBillboard and Local.EventPromptShown then
		return true
	end
	if Local.Prompting or Local.EventBlocked(fromBillboard) then
		return false
	end
	Local.Prompting = true
	-- Refresh the RSVP state in case the player changed it on the website.
	local checked, status = pcall(function()
		if not fromBillboard then
			local event = SocialService:GetExperienceEventAsync(eventId)
			if not event or event.HasEnded then
				return nil
			end
		end
		return SocialService:GetEventRsvpStatusAsync(eventId)
	end)
	if not fromBillboard and (not checked or status == nil) then
		Local.Prompting = false
		return true
	end
	if Local.EventBlocked(fromBillboard) then
		Local.Prompting = false
		return false
	end
	if checked and status ~= nil then
		Local.EventGoing = status == Enum.RsvpStatus.Going
	end
	if Local.EventGoing then
		if fromBillboard then
			Notify.Error(Config.EventAlreadyFollowingText)
		end
	elseif not fromBillboard or Local.InEventZone() then
		local ok, result = pcall(function()
			return SocialService:PromptRsvpToEventAsync(eventId) -- yields until the prompt closes
		end)
		if not ok then
			warn("[SocialPrompts] event prompt failed:", result)
		else
			Local.EventPromptShown = true
			Local.EventGoing = result == Enum.RsvpStatus.Going
		end
	end
	Local.Prompting = false
	return true
end

function Local.RunEventPrompt()
	if Config.EventId == "" then
		return
	end
	task.wait(Config.EventPromptDelay)
	while not Local.PromptEvent(false) do
		task.wait(2)
	end
end

-- Handles the event once each time the player steps into the zone.
function Local.RunEventZone()
	local wasInside = false
	while true do
		local inside = Local.InEventZone()
		if inside and not wasInside then
			task.spawn(Local.PromptEvent, true)
		end
		wasInside = inside
		task.wait(0.25)
	end
end

function Shared.OnStart()
	AvatarEditorService.PromptSetFavoriteCompleted:Connect(function(result: Enum.AvatarPromptResult)
		if Local.FavoritePrompt == nil then
			return
		end
		Local.ClearFavoritePrompt()
		if result == Enum.AvatarPromptResult.Success then
			Local.RememberFavorite()
		end
	end)

	task.spawn(Local.RunFavorite)
	task.spawn(Local.RunEventZone)
	task.spawn(Local.RunEventPrompt)
end

-- For testing from a temporary LocalScript.
Shared.PromptFavorite = Local.PromptFavorite
Shared.Local = Local

return Shared
