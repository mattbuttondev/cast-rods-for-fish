--[[
	Overhead (server)
	Name tag above every player's head, styled like +1 Fat to Eat Walls' OverheadGui: an
	optional title line (gradient text, Configs.Titles) over "@username", GothamBold with a
	black outline. Roblox's own name / health display is turned off.

		Owner     Configs.Admin.IsAdmin(player) and Data.showOwnerTitle
		Donator   Data.robuxDonated > 0
		OG        a redeemed code (Configs.Codes) with Title = "OG"

	Configs.Titles.Priority picks one title when several apply. Codes / Donations call
	Shared.Refresh(player) after changing the data; the data Changed events also repaint it.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Configs = ReplicatedStorage:WaitForChild("Configs")
local Titles = require(Configs:WaitForChild("Titles"))
local Codes = require(game:GetService("ServerStorage"):WaitForChild("RedeemCodes"))
local Admin = require(Configs:WaitForChild("Admin"))

local GUI_NAME = "OverheadGui"
local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)

local guis: { [Player]: BillboardGui } = {}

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

-- Configs.Titles id the player shows, or nil for username only.
function Shared.TitleFor(player: Player): string?
	local data = Data.server[player]
	if not data then
		return nil
	end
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
	for _, id in Titles.Priority do
		if earned[id] and Titles.Titles[id] then
			return id
		end
	end
	return nil
end

function Local.Paint(player: Player)
	local gui = guis[player]
	if not (gui and gui.Parent) then
		return
	end
	local title = gui.Frame:FindFirstChild("TitleLabel") :: TextLabel
	local id = Shared.TitleFor(player)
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
	Players.PlayerAdded:Connect(Local.OnPlayer)
	Players.PlayerRemoving:Connect(function(player)
		guis[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(Local.OnPlayer, player)
	end
end

return Shared
