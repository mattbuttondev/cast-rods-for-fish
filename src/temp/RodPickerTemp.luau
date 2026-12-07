--[[
	RodPickerTemp (client) — TEMPORARY, admin only (Configs.Admin)
	PARKED (2026-12-02): kept in ServerStorage.TempGuis (src/temp), where it doesn't run. To use it
	again, move the file back to src/client/Controllers.
	A small panel at the right edge with one button per rod in Configs.Rods. Clicking one sends
	Remotes.Rods ("Preview", id): the server puts that rod on the character (back + cast) without
	owning or saving it, so it goes back to the saved rod on respawn.
	Delete this file (and the server's "Preview" action in Services/Rods) once the real rod shop
	exists.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Admin = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Admin"))
local RodsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Rods"))

local player = Players.LocalPlayer

local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local ON = Color3.fromRGB(70, 190, 90)
local OFF = Color3.fromRGB(45, 45, 55)

local buttons: { [string]: TextButton } = {}

function Local.Paint()
	local current = player.Character and player.Character:GetAttribute("Rod")
	for id, button in buttons do
		button.BackgroundColor3 = if id == current then ON else OFF
	end
end

function Local.Build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "RodPickerTemp"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.IgnoreGuiInset = false

	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	frame.AnchorPoint = Vector2.new(1, 0.5)
	frame.Position = UDim2.new(1, -12, 0.5, 190)
	frame.Size = UDim2.fromOffset(150, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
	frame.BackgroundTransparency = 0.25
	frame.Parent = gui
	Instance.new("UICorner").Parent = frame
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	pad.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = frame

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.LayoutOrder = 0
	title.Size = UDim2.new(1, 0, 0, 18)
	title.BackgroundTransparency = 1
	title.FontFace = FONT
	title.TextSize = 14
	title.TextColor3 = Color3.fromRGB(255, 220, 120)
	title.Text = "Rods (temp)"
	title.Parent = frame

	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Rods")
	for _, rod in RodsConfig.List do
		local button = Instance.new("TextButton")
		button.Name = rod.Id
		button.LayoutOrder = rod.Order
		button.Size = UDim2.new(1, 0, 0, 30)
		button.BackgroundColor3 = OFF
		button.AutoButtonColor = true
		button.FontFace = FONT
		button.TextSize = 14
		button.TextColor3 = Color3.new(1, 1, 1)
		button.Text = rod.Name
		Instance.new("UICorner").Parent = button
		button.Parent = frame
		button.Activated:Connect(function()
			remote:FireServer("Preview", rod.Id)
		end)
		buttons[rod.Id] = button
	end

	gui.Parent = player:WaitForChild("PlayerGui")
end

function Local.OnCharacter(character: Model)
	character:GetAttributeChangedSignal("Rod"):Connect(Local.Paint)
	Local.Paint()
end

function Shared.OnStart()
	if not Admin.IsAdmin(player) then
		return
	end
	Local.Build()
	player.CharacterAdded:Connect(Local.OnCharacter)
	if player.Character then
		Local.OnCharacter(player.Character)
	end
end

return Shared
