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
local GamepassesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Gamepasses"))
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
	if userId <= 0 or table.find(Config.HiddenUserIds, userId) then
		return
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
			local key = tostring(userId)
			if board.Stat == "totalPlaytime" or board.Stat == "robuxSpent" then
				-- A final save and a refresh can overlap during a server transfer.
				store:UpdateAsync(key, function(previous)
					if previous == nil or encoded > previous then
						return encoded
					end
					return nil
				end)
			else
				store:SetAsync(key, encoded)
			end
		end)
		if ok then
			written[board.Id] = encoded
		else
			warn(`[Leaderboards] {board.Id} write failed for {userId}: {err}`)
		end
	end
end

-- Gamepasses sets ownership on the server. Add the listed value once per owned pass,
-- separately from the actual developer-product spend saved in the player's profile.
function Local.SpendingScore(player: Player, productSpend: number): number
	local total = productSpend
	for key, pass in GamepassesConfig.Passes do
		if pass.LeaderboardRobux and player:GetAttribute(GamepassesConfig.Attribute(key)) == true then
			total += pass.LeaderboardRobux
		end
	end
	return total
end

function Local.WritePlayer(player: Player)
	local data = Data.server[player]
	if not data then
		return
	end
	local totalPlaytime = data.totalPlaytime() + Data.GetSessionPlaytime(player)
	local totalSpending = Local.SpendingScore(player, data.robuxSpent())
	Local.WriteStats(player.UserId, function(key)
		if key == "totalPlaytime" then
			return totalPlaytime
		elseif key == "robuxSpent" then
			return totalSpending
		end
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
		local pageSize = math.min(100, Config.Rows + #Config.HiddenUserIds)
		return store:GetSortedAsync(false, pageSize):GetCurrentPage()
	end)
	if not ok then
		warn(`[Leaderboards] {board.Id} read failed: {page}`)
		return nil
	end
	local entries = {}
	for _, item in page do
		local userId = tonumber(item.key)
		local value = Config.Decode(board, item.value)
		if userId and value > 0 and not table.find(Config.HiddenUserIds, userId) then
			table.insert(entries, { userId = userId, name = Local.NameOf(userId), value = value })
			if #entries == Config.Rows then
				break
			end
		end
	end
	return entries
end

local function setGradient(parent: Instance?, top: Color3, bottom: Color3)
	if not parent then
		return
	end
	local gradient = parent:FindFirstChildWhichIsA("UIGradient")
	if gradient then
		gradient.Color = ColorSequence.new(top, bottom)
	end
end

local function stylePlaytimeBoard(part: BasePart, root: Instance?, header: Instance?)
	local rgb = Color3.fromRGB
	part.Color = rgb(105, 73, 187)
	setGradient(root, rgb(238, 233, 255), rgb(196, 183, 238))
	setGradient(header, rgb(114, 81, 199), rgb(59, 39, 132))
	if not header then
		return
	end
	local stripes = header:FindFirstChild("Stripes")
	if stripes and stripes:IsA("GuiObject") then
		stripes.Visible = false
	end
	setGradient(header:FindFirstChild("BottomPatch"), rgb(114, 81, 199), rgb(59, 39, 132))
	setGradient(header:FindFirstChild("Title"), rgb(255, 255, 255), rgb(224, 210, 255))
	local icon = header:FindFirstChild("Icon")
	if icon and icon:IsA("ImageLabel") then
		icon.Image = "rbxassetid://103340340369608"
	end
	local templates = root and root:FindFirstChild("Templates")
	setGradient(templates and templates:FindFirstChild("Other"), rgb(83, 69, 125), rgb(47, 38, 80))
end

-- Older versions of the place used this board for donations. The Support frame still reads
-- the original donation rankings.
function Local.UseSpendingBoard()
	local folder = workspace:FindFirstChild("Leaderboards")
	if not folder or folder:FindFirstChild("TopSpenders") then
		return
	end
	local part = folder:FindFirstChild("TopDonators")
	if not part then
		return
	end
	local root = part:FindFirstChild("Board", true)
	local header = root and root:FindFirstChild("Header")
	local title = header and header:FindFirstChild("Title")
	local subtitle = header and header:FindFirstChild("Subtitle")
	if title and title:IsA("TextLabel") then
		title.Text = "TOP SPENDERS"
	end
	if subtitle and subtitle:IsA("TextLabel") then
		subtitle.Text = "Robux spent"
	end
	part.Name = "TopSpenders"
end

-- The lobby art lives in the Studio place. Reuse its board layout if playtime has no placed board.
function Local.CreatePlaytimeBoard()
	local folder = workspace:FindFirstChild("Leaderboards")
	if not folder or folder:FindFirstChild("Playtime") then
		return
	end
	local template = folder:FindFirstChild("TopSpenders")
	if not template or not template:IsA("BasePart") then
		return
	end
	local part = template:Clone()
	local root = part:FindFirstChild("Board", true)
	local header = root and root:FindFirstChild("Header")
	local title = header and header:FindFirstChild("Title")
	local subtitle = header and header:FindFirstChild("Subtitle")
	if title and title:IsA("TextLabel") then
		title.Text = "MOST PLAYTIME"
	end
	if subtitle and subtitle:IsA("TextLabel") then
		subtitle.Text = "Total time played"
	end
	stylePlaytimeBoard(part, root, header)
	part.Name = "Playtime"
	part.CFrame = template.CFrame * CFrame.new(-(template.Size.X + 2.2), 0, 0)
	part.Parent = folder
end

function Local.Paint(board, entries)
	if board.SupportOnly then
		return
	end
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

function Local.PublishBoard(board)
	local entries = Local.ReadTop(board)
	if entries then
		Local.Paint(board, entries)
		ReplicatedStorage:SetAttribute(Config.Attribute(board.Id), HttpService:JSONEncode(entries))
	end
end

-- Saved rankings are available before player profiles finish loading. Read each board
-- independently so a slow store or name lookup doesn't hold up the other boards.
function Local.LoadInitialRankings()
	local pending = #Config.Boards
	for _, board in Config.Boards do
		task.spawn(function()
			local ok, err = pcall(Local.PublishBoard, board)
			pending -= 1
			if not ok then
				warn(`[Leaderboards] {board.Id} initial refresh failed: {err}`)
			end
		end)
	end
	while pending > 0 do
		task.wait()
	end
end

function Shared.Refresh()
	for _, player in Players:GetPlayers() do
		Local.WritePlayer(player)
	end
	for _, board in Config.Boards do
		Local.PublishBoard(board)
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
		local totalSpending = Local.SpendingScore(player, data.robuxSpent)
		task.spawn(function()
			Local.WriteStats(userId, function(key)
				if key == "robuxSpent" then
					return totalSpending
				end
				return data[key]
			end)
			Local.Written[userId] = nil
		end)
	end)

	-- Placeholder rows until the first read comes back.
	Local.UseSpendingBoard()
	Local.CreatePlaytimeBoard()
	for _, board in Config.Boards do
		Local.Paint(board, {})
	end
	Local.PaintFooters()
	local folder = workspace:FindFirstChild("Leaderboards")
	if folder then
		folder:GetAttributeChangedSignal("RefreshInterval"):Connect(Local.PaintFooters)
	end

	task.spawn(function()
		Local.LoadInitialRankings()
		while true do
			-- Checked each second, so a changed interval takes effect without waiting out the old one.
			local lastRefresh = os.clock()
			repeat
				task.wait(1)
			until os.clock() - lastRefresh >= Local.Interval()
			local ok, err = pcall(Shared.Refresh)
			if not ok then
				warn(`[Leaderboards] refresh failed: {err}`)
			end
		end
	end)
end

return Shared
