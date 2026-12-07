--[[
	Overhead (server)
	Name tag above every player's head, styled like +1 Fat to Eat Walls' OverheadGui: an
	optional title line (gradient text, Configs.Titles) over "@username", GothamBold with a
	black outline. Roblox's own name / health display is turned off.

		Owner     Configs.Admin.IsAdmin(player) and Data.showOwnerTitle
		Donator   Data.robuxDonated > 0
		OG        a redeemed code (Configs.Codes) with Title = "OG"

	The chosen id is also set as the player's "Title" attribute, which Controllers/ChatTitles
	turns into a chat prefix. Configs.Titles.Priority supplies the automatic choice. Codes / Donations call
	Shared.Refresh(player) after changing the data; the data Changed events also repaint it.
]]

local Local = {}
local Shared = {}

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Configs = ReplicatedStorage:WaitForChild("Configs")
local Titles = require(Configs:WaitForChild("Titles"))
local Leaderboards = require(Configs:WaitForChild("Leaderboards"))
local Codes = require(game:GetService("ServerStorage"):WaitForChild("RedeemCodes"))
local Admin = require(Configs:WaitForChild("Admin"))

local GUI_NAME = "OverheadGui"
local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)

local guis: { [Player]: BillboardGui } = {}
local ranksByBoard: { [string]: { [number]: number } } = {}

function Local.Label(name: string, order: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.LayoutOrder = order
	label.Size = UDim2.fromScale(1, 0.45)
	label.BackgroundTransparency = 1
	label.FontFace = FONT
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = ""
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.new(0, 0, 0)
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label
	return label
end

function Local.Build(player: Player): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = GUI_NAME
	gui.Size = UDim2.fromScale(10.5, 1.5)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.MaxDistance = 60
	gui.LightInfluence = 0
	-- AlwaysOnTop so it draws over plot pet labels (which are not AlwaysOnTop).
	gui.AlwaysOnTop = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local frame = Instance.new("Frame")
	frame.Name = "Frame"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Parent = gui

	-- Bottom-aligned: the username stays put whether or not there's a title above it.
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0.05, 0)
	layout.Parent = frame

	local title = Local.Label("TitleLabel", 1)
	title.Visible = false
	Instance.new("UIGradient").Parent = title
	title.Parent = frame

	local username = Local.Label("UsernameLabel", 2)
	username.Text = "@" .. player.Name
	username.Parent = frame

	return gui
end

function Local.EarnedTitles(player: Player, data): { [string]: boolean }
	local earned: { [string]: boolean } = {}
	local donated = data.robuxDonated()
	if typeof(donated) == "number" and donated > 0 then
		earned.Donator = true
	end
	local redeemed = data.redeemedCodes()
	if typeof(redeemed) == "table" then
		for code, done in redeemed do
			local entry = Codes.Codes[code]
			if done == true and entry and entry.Title then
				earned[entry.Title] = true
			end
		end
	end
	-- Owner is reserved for the configured account, regardless of any earned titles.
	earned.Owner = Admin.IsAdmin(player) and data.showOwnerTitle() ~= false
	return earned
end

function Local.UnlockedTitles(player: Player, data): { string }
	local earned = Local.EarnedTitles(player, data)
	local unlocked = {}
	for _, title in Titles.Priority do
		if earned[title] and Titles.Titles[title] then
			table.insert(unlocked, title)
		end
	end

	local placements = {}
	for order, board in Leaderboards.Boards do
		local ranks = ranksByBoard[board.Id]
		local rank = ranks and ranks[player.UserId]
		if rank then
			table.insert(placements, { rank = rank, order = order, id = Titles.LeaderboardTitles[board.Id][rank] })
		end
	end
	table.sort(placements, function(a, b)
		if a.rank == b.rank then
			return a.order < b.order
		end
		return a.rank < b.rank
	end)
	local ownerOffset = if unlocked[1] == "Owner" then 1 else 0
	for index, placement in placements do
		table.insert(unlocked, ownerOffset + index, placement.id)
	end
	return unlocked
end

function Shared.CanSelectTitle(player: Player, selection: string): boolean
	local data = Data.server[player]
	if not data then
		return false
	end
	if selection == Titles.Automatic or selection == Titles.None then
		return true
	end
	return Titles.ResolveSelection(Local.UnlockedTitles(player, data), selection) ~= nil
end

function Local.Paint(player: Player)
	local data = Data.server[player]
	local unlocked = {}
	local id: string? = nil
	if data then
		unlocked = Local.UnlockedTitles(player, data)
		local selection = data.selectedTitle()
		if selection ~= Titles.None then
			id = Titles.ResolveSelection(unlocked, selection) or unlocked[1]
		end
	end
	player:SetAttribute("UnlockedTitles", if data then table.concat(unlocked, ",") else nil)
	-- Controllers/ChatTitles reads this to prefix the player's chat messages.
	player:SetAttribute("Title", id)
	local gui = guis[player]
	if not (gui and gui.Parent) then
		return
	end
	local title = gui.Frame:FindFirstChild("TitleLabel") :: TextLabel
	local config = id and Titles.Titles[id]
	if config then
		title.Text = config.Name
		local gradient = title:FindFirstChildOfClass("UIGradient")
		if gradient then
			gradient.Color = config.Gradient
		end
		title.Visible = true
	else
		title.Visible = false
	end
end

-- Consume the same ordered snapshot as the board. An empty snapshot revokes all
-- titles for that board. A failed leaderboard read leaves the previous snapshot in place.
function Local.UpdateRankings(boardId: string, attribute: string)
	local raw = ReplicatedStorage:GetAttribute(attribute)
	if typeof(raw) ~= "string" then
		return
	end
	local ok, entries = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or typeof(entries) ~= "table" then
		return
	end
	local ranks = {}
	for rank, entry in ipairs(entries) do
		if rank > Leaderboards.Rows then
			break
		end
		if typeof(entry) == "table" and typeof(entry.userId) == "number" then
			ranks[entry.userId] = rank
		end
	end
	local previous = ranksByBoard[boardId] or {}
	ranksByBoard[boardId] = ranks
	for _, player in Players:GetPlayers() do
		local userId = player.UserId
		if previous[userId] ~= ranks[userId] then
			Local.Paint(player)
		end
	end
end

function Local.HideDefaultName(humanoid: Humanoid)
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.NameDisplayDistance = 0
	humanoid.HealthDisplayDistance = 0
end

function Local.OnCharacter(player: Player, character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		Local.HideDefaultName(humanoid)
	end
	local head = character:FindFirstChild("Head") or character:WaitForChild("Head", 10)
	if player.Character ~= character or not (head and head:IsA("BasePart")) then
		return
	end
	local old = guis[player]
	if old then
		old:Destroy()
	end
	local gui = Local.Build(player)
	gui.Adornee = head
	gui.Parent = head
	guis[player] = gui
	Local.Paint(player)
end

-- Repaints the player's title (after their donation total / codes change).
function Shared.Refresh(player: Player)
	Local.Paint(player)
end

function Local.OnPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		Local.OnCharacter(player, character)
	end)
	if player.Character then
		task.spawn(Local.OnCharacter, player, player.Character)
	end
	-- Data loads a moment after joining: show the title once it's in, and follow changes.
	task.spawn(function()
		while player.Parent and Data.server[player] == nil do
			task.wait(0.2)
		end
		local data = Data.server[player]
		if not data then
			return
		end
		data.selectedTitle.Changed(function()
			Local.Paint(player)
		end)
		data.robuxDonated.Changed(function()
			Local.Paint(player)
		end)
		data.redeemedCodes.Changed(function()
			Local.Paint(player)
		end)
		if Admin.IsAdmin(player) then
			data.showOwnerTitle.Changed(function()
				Local.Paint(player)
			end)
		end
		Local.Paint(player)
	end)
end

function Shared.OnStart()
	StarterPlayer.NameDisplayDistance = 0
	StarterPlayer.HealthDisplayDistance = 0
	for _, board in Leaderboards.Boards do
		local boardId = board.Id
		local attribute = Leaderboards.Attribute(boardId)
		ReplicatedStorage:GetAttributeChangedSignal(attribute):Connect(function()
			Local.UpdateRankings(boardId, attribute)
		end)
		Local.UpdateRankings(boardId, attribute)
	end
	Players.PlayerAdded:Connect(Local.OnPlayer)
	Players.PlayerRemoving:Connect(function(player)
		guis[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(Local.OnPlayer, player)
	end
end

return Shared
