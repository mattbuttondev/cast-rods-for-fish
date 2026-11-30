--[[
	Stats (client)
	Fills the stats rows on MainGui (BottomLeftFrame.Stats, via Scripts/MainGuiLayout) from the player's data.

	Cash is Data.money. Strength is the throw power: the PowerSlider's choice (Data.throwPower),
	or full power from Data.level (Scripts/Progression) when none is picked. While the slider is
	dragged, Controllers/PowerSlider writes the live value; level and XP show on the training HUD (Controllers/TrainingHud). Rainbow worms is
	Data.rainbowWorms (Services/RainbowWorms). The x2 badges follow game pass ownership.
	The strength row is a button; its placeholder text is cleared so
	it does not draw over the number.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local NumberFormat = require(Scripts:WaitForChild("NumberFormat"))
local Progression = require(Scripts:WaitForChild("Progression"))
local MainGuiLayout = require(Scripts:WaitForChild("MainGuiLayout"))
local GamepassesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Gamepasses"))

-- Data values are callable tables, not functions.
function Local.Amount(reader: any): number
	if reader == nil then
		return 0
	end
	local ok, value = pcall(function()
		return reader()
	end)
	if ok and typeof(value) == "number" then
		return math.max(0, value)
	end
	return 0
end

-- Strength updates only when its label, level or saved choice changes so cash
-- and worm updates cannot overwrite the PowerSlider's live preview.
function Shared.OnStart()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local cash: TextLabel? = nil
	local worms: TextLabel? = nil
	local strength: TextLabel? = nil

	local function paintCash()
		if cash then
			cash.Text = "$" .. NumberFormat.Abbreviate(Local.Amount(Data.client.money))
		end
	end

	local function paintWorms()
		if worms then
			worms.Text = string.format("%.0f", math.floor(Local.Amount(Data.client.rainbowWorms)))
		end
	end

	local function paintStrength()
		if strength then
			local power = Progression:GetThrowPower(Local.Amount(Data.client.level), Local.Amount(Data.client.throwPower))
			strength.Text = string.format("%.0f", math.floor(power + 0.5))
		end
	end

	local function paintPassBadge(gui: Instance?, key: string)
		local badge = gui
		for _, name in GamepassesConfig.Passes[key].Badge or {} do
			badge = badge and badge:FindFirstChild(name)
		end
		if badge and badge ~= gui and badge:IsA("GuiObject") then
			MainGuiLayout.SetStatBadgeVisible(badge, player:GetAttribute(GamepassesConfig.Attribute(key)) == true)
		end
	end

	local function bindLabels()
		local gui = playerGui:FindFirstChild("MainGui")
		for key in GamepassesConfig.Passes do
			paintPassBadge(gui, key)
		end
		local stats = gui and MainGuiLayout.Stats(gui)
		local strengthRow = stats and stats:FindFirstChild("Strength")
		if strengthRow and strengthRow:IsA("TextButton") then
			strengthRow.Text = ""
		end

		local nextCash = gui and MainGuiLayout.StatValue(gui, "Cash")
		local nextWorms = gui and MainGuiLayout.StatValue(gui, "RainbowWorms")
		local nextStrength = gui and MainGuiLayout.StatValue(gui, "Strength")
		if nextCash ~= cash then
			cash = nextCash
			paintCash()
		end
		if nextWorms ~= worms then
			worms = nextWorms
			paintWorms()
		end
		if nextStrength ~= strength then
			strength = nextStrength
			paintStrength()
		end
	end

	local function onGuiChanged(instance: Instance)
		if (instance.Name == "MainGui" and instance:IsA("ScreenGui"))
			or ((instance.Name == "Value" or instance.Name == "Multiplier") and instance:FindFirstAncestor("Stats")) then
			task.defer(bindLabels)
		end
	end

	playerGui.DescendantAdded:Connect(onGuiChanged)
	playerGui.DescendantRemoving:Connect(onGuiChanged)
	for key in GamepassesConfig.Passes do
		player:GetAttributeChangedSignal(GamepassesConfig.Attribute(key)):Connect(function()
			paintPassBadge(playerGui:FindFirstChild("MainGui"), key)
		end)
	end
	Data.client.money.Changed(paintCash)
	Data.client.rainbowWorms.Changed(paintWorms)
	Data.client.level.Changed(paintStrength)
	Data.client.throwPower.Changed(paintStrength)
	bindLabels()
end

return Shared
