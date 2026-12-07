--[[
	SocialPrompts (client)
	Timed Roblox prompts (Configs/SocialPrompts):

		Favourite   AvatarEditorService:PromptSetFavorite for this place, first after
		            FavoriteFirstDelay, again at FavoriteSecondDelay when there are no delays,
		            then every FavoriteInterval until it is favourited
		Join group  GroupService:PromptJoinAsync once after GroupDelay, unless already a member
	Event       SocialService:PromptRsvpToEventAsync(EventId) each time the player steps into the
	            lobby event billboard's floor zone; players already going get a Notify.Error
	            (EventAlreadyFollowingText) instead (skipped, not queued,
	            if another prompt is open, during the tutorial or while casting)

	Favourite and group wait while the tutorial is running or the player is casting, and share one prompt lock.
	A recorded favourite suppresses reminders. The Roblox status check is best-effort and never
	requests inventory access.
]]

local Local = {}
local Shared = {}

local AvatarEditorService = game:GetService("AvatarEditorService")
local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Data = require(ReplicatedStorage:WaitForChild("Data")).client
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("SocialPrompts"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))
local CastGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("CastGate"))
local Notify = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Notify"))

local player = Players.LocalPlayer

local FAVORITE_PROMPT_TIMEOUT = 90

Local.Favorited = false
Local.FavoritePrompt = nil :: {}?
Local.Prompting = false -- a favourite, group or event prompt is open
Local.EventGoing = false -- already RSVP'd to Config.EventId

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
		-- An earlier dialog (outlived its timeout) is still open: not an error, try again later.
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
	Local.WaitTurn(Config.FavoriteFirstDelay)
	local nextInterval = Config.FavoriteSecondDelay - Config.FavoriteFirstDelay
	while not Local.Favorited do
		Local.PromptFavorite()
		if Local.Favorited then
			break
		end
		Local.WaitTurn(nextInterval)
		nextInterval = Config.FavoriteInterval
	end
end

function Local.GroupId(): number
	if Config.GroupId ~= 0 then
		return Config.GroupId
	end
	if game.CreatorType == Enum.CreatorType.Group then
		return game.CreatorId
	end
	return 0
end

-- true / false, or nil when Roblox couldn't tell us. Player:IsInGroup is cached from when the
-- player joined the server, so a "no" is double-checked with a fresh GetGroupsAsync (catches
-- players who joined the group on the website mid-session).
function Local.IsInGroup(groupId: number): boolean?
	local ok, cached = pcall(function()
		return player:IsInGroup(groupId)
	end)
	if ok and cached then
		return true
	end
	for attempt = 1, 3 do
		local fetched, groups = pcall(function()
			return GroupService:GetGroupsAsync(player.UserId)
		end)
		if fetched and type(groups) == "table" then
			for _, group in groups do
				if group.Id == groupId then
					return true
				end
			end
			return false
		end
		if attempt < 3 then
			task.wait(2)
		end
	end
	return if ok then false else nil
end

function Local.PromptGroup()
	local groupId = Local.GroupId()
	if groupId == 0 then
		return
	end
	local inGroup = Local.IsInGroup(groupId)
	if inGroup ~= false then
		return -- already a member, or couldn't check
	end
	Local.WaitTurn(0)
	Local.Prompting = true
	local ok, err = pcall(function()
		GroupService:PromptJoinAsync(groupId) -- yields until the prompt closes
	end)
	if not ok then
		warn("[SocialPrompts] group prompt failed:", err)
	end
	Local.Prompting = false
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

-- Shows a notice when no event is linked, otherwise opens Roblox's RSVP prompt.
function Local.PromptEvent()
	local eventId = Config.EventId
	if eventId == "" then
		Notify.Error("No events, stay tuned for updates!")
		return
	end
	if Local.Prompting then
		return
	end
	if TutorialGate.InTutorial() or CastGate.IsCasting() then
		return
	end
	Local.Prompting = true
	-- Checked on every entry (they may have un-followed on the website); falls back to what we
	-- last knew if Roblox can't tell us.
	local checked, status = pcall(function()
		return SocialService:GetEventRsvpStatusAsync(eventId)
	end)
	if checked then
		Local.EventGoing = status == Enum.RsvpStatus.Going
	end
	if Local.EventGoing then
		Notify.Error(Config.EventAlreadyFollowingText)
	elseif Local.InEventZone() then
		local ok, result = pcall(function()
			return SocialService:PromptRsvpToEventAsync(eventId) -- yields until the prompt closes
		end)
		if not ok then
			warn("[SocialPrompts] event prompt failed:", result)
		elseif result == Enum.RsvpStatus.Going then
			Local.EventGoing = true
		end
	end
	Local.Prompting = false
end

-- Handles the event once each time the player steps into the zone.
function Local.RunEventZone()
	local wasInside = false
	while true do
		local inside = Local.InEventZone()
		if inside and not wasInside then
			task.spawn(Local.PromptEvent)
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
	task.spawn(function()
		Local.WaitTurn(Config.GroupDelay)
		Local.PromptGroup()
	end)
end

-- For testing from a temporary LocalScript.
Shared.PromptFavorite = Local.PromptFavorite
Shared.PromptGroup = Local.PromptGroup
Shared.Local = Local

return Shared
