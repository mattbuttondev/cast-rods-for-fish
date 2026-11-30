--[[
	Leaderboards (client)
	The Support menu's leaderboard (MainFrame.SupportFrame ... LeaderboardFrame.Leaderboard): ten
	authored rows (FirstPlace ... TenthPlace, in LayoutOrder) each with Placement.Position,
	Thumbnail.ThumbnailImage, Username and Donated. Filled from the ReplicatedStorage attribute
	"Leaderboard_<Configs.Leaderboards.SupportBoard>" that Services/Leaderboards publishes every
	refresh (Configs.Leaderboards.RefreshInterval). Ranks nobody holds yet show a placeholder row. The lobby boards are filled by the
	server.
]]

local Shared = {}

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local MainGuiLayout = require(Scripts:WaitForChild("MainGuiLayout"))
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Leaderboards"))

function Shared.OnStart()
	local player = Players.LocalPlayer
	local mainGui = player:WaitForChild("PlayerGui"):WaitForChild("MainGui")
	local support = MainGuiLayout.Menu(mainGui, "SupportFrame")
	local frame = support and support:FindFirstChild("LeaderboardFrame", true)
	local list = frame and frame:FindFirstChild("Leaderboard")
	if not list then
		warn("[Leaderboards] SupportFrame is missing LeaderboardFrame.Leaderboard")
		return
	end
	local board = Config.ById[Config.SupportBoard]

	local rows = {}
	for _, child in list:GetChildren() do
		if child:IsA("GuiObject") then
			table.insert(rows, child)
		end
	end
	table.sort(rows, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)

	local attribute = Config.Attribute(board.Id)
	local function paint()
		local entries = {}
		local raw = ReplicatedStorage:GetAttribute(attribute)
		if typeof(raw) == "string" then
			local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
			if ok and typeof(decoded) == "table" then
				entries = decoded
			end
		end
		for rank, row in rows do
			-- Ranks nobody holds yet show a placeholder (Config.EmptyName / EmptyValue, no avatar).
			local entry = entries[rank]
			row.Visible = true
			local position = row:FindFirstChild("Position", true)
			if position and position:IsA("TextLabel") then
				position.Text = tostring(rank)
			end
			local image = row:FindFirstChild("ThumbnailImage", true)
			if image and image:IsA("ImageLabel") then
				image.Image = if entry then `rbxthumb://type=AvatarHeadShot&id={entry.userId}&w=150&h=150` else ""
			end
			local username = row:FindFirstChild("Username")
			if username and username:IsA("TextLabel") then
				username.Text = if entry then tostring(entry.name) else Config.EmptyName
			end
			local value = row:FindFirstChild("Donated")
			if value and value:IsA("TextLabel") then
				value.Text = if entry then Config.FormatValue(board, tonumber(entry.value) or 0, true) else Config.EmptyValue
			end
		end
	end
	paint()
	ReplicatedStorage:GetAttributeChangedSignal(attribute):Connect(paint)
end

return Shared
