--[[
	Leaderboards (server)
	Global top-10 boards (Configs/Leaderboards). Keeps the lifetime stats they rank up to date
	(Data.totalEarned from every money gain, Data.totalCatches / Data.luckiestTraitCatch through
	NoteCatch, called by FishingServer), writes each player's stats to one OrderedDataStore per
	board (Studio and live servers use separate stores) and, every RefreshInterval,
	re-reads the top entries.
	The interval and the boards' footer text both come from Configs.Leaderboards.RefreshInterval,
	or live from a "RefreshInterval" number attribute (seconds) on Workspace.Leaderboards.

	Results go out two ways: the lobby boards (Workspace.Leaderboards.<Id>) are filled here, from
	their Board.Templates rows (First / Second / Third / Other), and every board's entries are
	published as JSON on ReplicatedStorage attribute "Leaderboard_<Id>"
	({ { userId, name, value } }, best first) for the Support menu (Controllers/Leaderboards).
]]

local Shared = {}

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Leaderboards"))
local FishingCreatures = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("FishingCreatures"))

local Local = {}
Local.Stores = {} :: { [string]: OrderedDataStore }
-- userId -> board id -> value last written, so unchanged stats aren't rewritten.
Local.Written = {} :: { [number]: { [string]: number } }
Local.Names = {} :: { [number]: string }

local function finite(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) ~= math.huge
end

function Local.Store(board): OrderedDataStore?
	local store = Local.Stores[board.Id]
	if store then
		return store
	end
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(Config.Store(board))
	end)
	if not ok then
		warn(`[Leaderboards] no store for {board.Id}: {result}`)
		return nil
	end
	Local.Stores[board.Id] = result
	return result
end

-- Writes one player's stats (`read(statKey)` returns the saved value). Yields.
function Local.WriteStats(userId: number, read: (string) -> any)
	if userId <= 0 then
		return -- Studio's local test players
	end
	local written = Local.Written[userId]
	if not written then
		written = {}
		Local.Written[userId] = written
	end
	for _, board in Config.Boards do
		local encoded = Config.Encode(board, read(board.Stat))
		if encoded <= 0 or written[board.Id] == encoded then
			continue
		end
		local store = Local.Store(board)
		if not store then
			continue
		end
		local ok, err = pcall(function()
			store:SetAsync(tostring(userId), encoded)
		end)
		if ok then
			written[board.Id] = encoded
		else
			warn(`[Leaderboards] {board.Id} write failed for {userId}: {err}`)
		end
	end
end

function Local.WritePlayer(player: Player)
	local data = Data.server[player]
	if not data then
		return
	end
	Local.WriteStats(player.UserId, function(key)
		return data[key]()
	end)
end

function Local.NameOf(userId: number): string
	local player = Players:GetPlayerByUserId(userId)
	if player then
		Local.Names[userId] = player.Name
		return player.Name
	end
	local cached = Local.Names[userId]
	if cached then
		return cached
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	if ok and typeof(name) == "string" then
		Local.Names[userId] = name
		return name
	end
	return "Player"
end

-- Top entries of one board, best first, or nil if the read failed.
function Local.ReadTop(board)
	local store = Local.Store(board)
	if not store then
		return nil
	end
	local ok, page = pcall(function()
		return store:GetSortedAsync(false, Config.Rows):GetCurrentPage()
	end)
	if not ok then
		warn(`[Leaderboards] {board.Id} read failed: {page}`)
		return nil
	end
	local entries = {}
	for _, item in page do
		local userId = tonumber(item.key)
		local value = Config.Decode(board, item.value)
		if userId and value > 0 then
			table.insert(entries, { userId = userId, name = Local.NameOf(userId), value = value })
		end
	end
	return entries
end

function Local.Paint(board, entries)
	local folder = workspace:FindFirstChild("Leaderboards")
	local part = folder and folder:FindFirstChild(board.Id)
	local root = part and part:FindFirstChild("Board", true)
	local rows = root and root:FindFirstChild("Rows")
	local templates = root and root:FindFirstChild("Templates")
	if not (rows and templates) then
		warn(`[Leaderboards] Workspace.Leaderboards.{board.Id} is missing Board.Rows / Board.Templates`)
		return
	end
	for _, child in rows:GetChildren() do
		if child:GetAttribute("LeaderboardRow") then
			child:Destroy()
		end
	end
	-- Every rank gets a row; ranks nobody holds yet are placeholders (Config.EmptyName /
	-- EmptyValue, no avatar).
	for rank = 1, Config.Rows do
		local entry = entries[rank]
		local name = if rank == 1 then "First" elseif rank == 2 then "Second" elseif rank == 3 then "Third" else "Other"
		local template = templates:FindFirstChild(name)
		if not template then
			continue
		end
		local row = template:Clone()
		row:SetAttribute("Template", nil)
		row:SetAttribute("Rank", rank)
		row:SetAttribute("LeaderboardRow", true)
		row.Name = `Rank{rank}`
		row.LayoutOrder = rank
		row.Visible = true
		local rankLabel = row:FindFirstChild("Rank", true)
		if rankLabel and rankLabel:IsA("TextLabel") then
			rankLabel.Text = tostring(rank)
		end
		local avatar = row:FindFirstChild("Avatar")
		if avatar and avatar:IsA("ImageLabel") then
			avatar.Image = if entry then `rbxthumb://type=AvatarHeadShot&id={entry.userId}&w=150&h=150` else ""
		end
		local playerName = row:FindFirstChild("PlayerName")
		if playerName and playerName:IsA("TextLabel") then
			playerName.Text = if entry then entry.name else Config.EmptyName
		end
		local value = row:FindFirstChild("Value")
		if value and value:IsA("TextLabel") then
			value.Text = if entry then Config.FormatValue(board, entry.value) else Config.EmptyValue
		end
		row.Parent = rows
	end
end

-- Seconds between refreshes: the Workspace.Leaderboards "RefreshInterval" attribute when set
-- (change it live, e.g. in Studio or a running server's console), else the config value.
function Local.Interval(): number
	local folder = workspace:FindFirstChild("Leaderboards")
	local override = folder and folder:GetAttribute("RefreshInterval")
	if typeof(override) == "number" and override == override and override >= 1 then
		return override
	end
	return Config.RefreshInterval
end

-- Every lobby board's footer says how often it updates.
function Local.PaintFooters()
	local folder = workspace:FindFirstChild("Leaderboards")
	if not folder then
		return
	end
	local text = Config.FooterText(Local.Interval())
	for _, board in Config.Boards do
		local part = folder:FindFirstChild(board.Id)
		local root = part and part:FindFirstChild("Board", true)
		local footer = root and root:FindFirstChild("Footer")
		if footer and footer:IsA("TextLabel") then
			footer.Text = text
		end
	end
end

function Shared.Refresh()
	for _, player in Players:GetPlayers() do
		Local.WritePlayer(player)
	end
	for _, board in Config.Boards do
		local entries = Local.ReadTop(board)
		if entries then
			Local.Paint(board, entries)
			ReplicatedStorage:SetAttribute(Config.Attribute(board.Id), HttpService:JSONEncode(entries))
		end
	end
end

-- A catch landed (variant key): one more animal caught, and maybe a new luckiest catch.
function Shared.NoteCatch(player: Player, key: string, count: number?)
	local data = Data.server[player]
	if not data then
		return
	end
	local caught = data.totalCatches()
	data.totalCatches((if finite(caught) then caught else 0) + (count or 1))
	local odds = FishingCreatures.RevealOdds(key)
	if odds > data.luckiestTraitCatch() then
		data.luckiestTraitCatch(odds)
	end
end

-- Every money gain (income, selling, offline cash, packs...) adds to the lifetime total.
function Local.Hook(player: Player)
	local data = Data.server.Service:waitForData(player)
	if not data or not player.Parent then
		return
	end
	data.money.Changed(function(new, old)
		if finite(new) and finite(old) and new > old then
			local total = data.totalEarned()
			-- Not replicated: money can tick every frame and the client never reads this.
			data.totalEarned((if finite(total) then total else 0) + (new - old), false)
		end
	end)
end

function Shared.OnStart()
	Players.PlayerAdded:Connect(Local.Hook)
	for _, player in Players:GetPlayers() do
		task.spawn(Local.Hook, player)
	end
	-- Last write on the way out, from the data being saved.
	Data.server.Service:addPlayerRemovingCallback(function(player: Player, data)
		local userId = player.UserId
		task.spawn(function()
			Local.WriteStats(userId, function(key)
				return data[key]
			end)
			Local.Written[userId] = nil
		end)
	end)

	-- Placeholder rows until the first read comes back.
	for _, board in Config.Boards do
		Local.Paint(board, {})
	end
	Local.PaintFooters()
	local folder = workspace:FindFirstChild("Leaderboards")
	if folder then
		folder:GetAttributeChangedSignal("RefreshInterval"):Connect(Local.PaintFooters)
	end

	task.spawn(function()
		task.wait(5) -- let the first players' data load so they're on the first refresh
		while true do
			local ok, err = pcall(Shared.Refresh)
			if not ok then
				warn(`[Leaderboards] refresh failed: {err}`)
			end
			-- Checked each second, so a changed interval takes effect without waiting out the old one.
			local lastRefresh = os.clock()
			repeat
				task.wait(1)
			until os.clock() - lastRefresh >= Local.Interval()
		end
	end)
end

return Shared
