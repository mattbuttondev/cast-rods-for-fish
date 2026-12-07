--[[
	Leaderboards
	The global top-10 boards: the lobby boards (Workspace.Leaderboards.<Id>, a SurfaceGui
	with Board.Rows + Board.Templates First/Second/Third/Other) and the Support menu's Top
	Donators list (MainFrame.SupportFrame ... LeaderboardFrame.Leaderboard). Services/Leaderboards
	writes each player's stat to an OrderedDataStore and re-reads the top entries every
	RefreshInterval seconds; Controllers/Leaderboards paints the Support menu copy.

	Studio and live servers use separate stores (Store(): "..._Develop" / "..._Live"), as the
	player data does (Data.profileStoreIndex), so test numbers never reach the live boards.

		Id       board part under Workspace.Leaderboards (and the ReplicatedStorage attribute
		         "Leaderboard_<Id>" holding its JSON entries)
		Stat     Data key ranked
		StoreId  optional store name component when the board's scoring changes
		Log      stored as log10 (OrderedDataStore only keeps integers up to 2^53; money and
		         odds can go far past that)
		Format   how a value is shown
]]

local RunService = game:GetService("RunService")

local Shared = {}

-- Seconds between refreshes (write stats + re-read the top entries). Change this one number:
-- the refresh loop and every board's footer follow it.
Shared.RefreshInterval = 120
Shared.Rows = 10
-- Ranks nobody holds yet still show a row: this name and value, and no avatar.
Shared.EmptyName = "---"
Shared.EmptyValue = "---"
Shared.Environment = if RunService:IsStudio() then "Develop" else "Live"
-- These accounts are excluded from live rankings, including Support.
Shared.HiddenUserIds = if Shared.Environment == "Live" then { 11216452326 } else {}

-- Footer text for an interval in seconds: 60 -> "Updates every minute", 600 -> "Updates every
-- 10 minutes", 3600 -> "Updates every hour", 90 -> "Updates every 90 seconds".
function Shared.FooterText(seconds: number?): string
	seconds = math.max(1, math.floor(seconds or Shared.RefreshInterval))
	local function every(amount: number, unit: string): string
		return if amount == 1 then `Updates every {unit}` else `Updates every {amount} {unit}s`
	end
	if seconds % 3600 == 0 then
		return every(seconds // 3600, "hour")
	elseif seconds % 60 == 0 then
		return every(seconds // 60, "minute")
	end
	return every(seconds, "second")
end

Shared.Boards = {
	{ Id = "TotalMoney", Stat = "totalEarned", Log = true, Format = "Money" },
	{ Id = "MostAnimals", Stat = "totalCatches", Format = "Count" },
	{ Id = "LuckiestCatch", Stat = "luckiestTraitCatch", StoreId = "LuckiestTraitCatch", Log = true, Format = "Odds" },
	{ Id = "TopDonators", Stat = "robuxDonated", Format = "Robux", SupportOnly = true },
	{ Id = "TopSpenders", Stat = "robuxSpent", Format = "Robux" },
	{ Id = "Playtime", Stat = "totalPlaytime", Format = "Duration" },
}

-- The Support menu's list shows this board.
Shared.SupportBoard = "TopDonators"

Shared.ById = {}
for _, board in Shared.Boards do
	Shared.ById[board.Id] = board
end

-- log10 scale with 12 decimal places: 1e308 -> 3.08e14, well inside 2^53.
local LOG_SCALE = 1e12

function Shared.Store(board): string
	return `Leaderboard_{board.StoreId or board.Id}_{Shared.Environment}`
end

function Shared.Attribute(id: string): string
	return `Leaderboard_{id}`
end

function Shared.Encode(board, value: number): number
	if typeof(value) ~= "number" or value ~= value or value <= 0 then
		return 0
	end
	if board.Log then
		if value == math.huge then
			return math.floor(308.25 * LOG_SCALE)
		end
		return math.floor(math.log10(1 + value) * LOG_SCALE)
	end
	return math.floor(math.min(value, 2 ^ 53))
end

function Shared.Decode(board, stored: number): number
	if typeof(stored) ~= "number" or stored <= 0 then
		return 0
	end
	if board.Log then
		local value = 10 ^ (stored / LOG_SCALE) - 1
		return if value < 1e15 then math.round(value) else value
	end
	return stored
end

-- Robux values always use the U+E002 Robux glyph (lobby boards and Support menu). `robuxGlyph`
-- is kept for call-site compatibility but no longer changes the output.
function Shared.FormatValue(board, value: number, robuxGlyph: boolean?): string
	if board.Format == "Duration" then
		local seconds = math.floor(value)
		if seconds >= 3600 then
			return `{seconds // 3600}h {(seconds // 60) % 60}m`
		elseif seconds >= 60 then
			return `{seconds // 60}m {seconds % 60}s`
		end
		return `{seconds}s`
	end
	local NumberFormat = require(script.Parent.Parent:WaitForChild("Scripts"):WaitForChild("NumberFormat"))
	local function number(amount)
		return if amount < 1e6 then NumberFormat.Commas(amount) else NumberFormat.Abbreviate(amount)
	end
	if board.Format == "Money" then
		return "$" .. NumberFormat.Abbreviate(value)
	elseif board.Format == "Odds" then
		local odds = NumberFormat.Abbreviate(value, 2):gsub("K$", "k")
		return "1 in " .. odds
	elseif board.Format == "Robux" then
		return utf8.char(0xE002) .. number(value)
	end
	return number(value)
end

return Shared
