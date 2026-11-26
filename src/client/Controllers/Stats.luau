--[[
	Stats (client)
	Fills the stats rows on MainGui (BottomLeftFrame.Stats, via Scripts/MainGuiLayout) from the player's data.

	Cash is Data.money. Strength is the throw power: the PowerSlider's choice (Data.throwPower),
	or full power from Data.level (Scripts/Progression) when none is picked. While the slider is
	dragged, Controllers/PowerSlider writes the live value; level and XP show on the training HUD (Controllers/TrainingHud). Rainbow worms is
	Data.rainbowWorms (Services/RainbowWorms). The x2 badges are purchasable multipliers and stay as
	authored. The strength row is a button; its placeholder text is cleared so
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

function Local.Find(parent: Instance?, name: string): Instance?
	if not parent then
		return nil
	end
	return parent:FindFirstChild(name)
end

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

function Local.FormatAmount(amount: number): string
	return NumberFormat.Abbreviate(math.max(0, amount))
end

function Local.Paint(cash: TextLabel, worms: TextLabel)
	cash.Text = `${Local.FormatAmount(Local.Amount(Data.client.money))}`
	worms.Text = Local.FormatAmount(Local.Amount((Data.client :: any).rainbowWorms))
end

-- Painted only on level / saved-choice changes (not money), so it never undoes the live value
-- PowerSlider shows mid-drag.
function Local.PaintStrength(strength: TextLabel)
	local power = Progression:GetThrowPower(Local.Amount(Data.client.level), Local.Amount(Data.client.throwPower))
	strength.Text = Local.FormatAmount(math.floor(power + 0.5))
end

function Shared.OnStart()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = playerGui:WaitForChild("MainGui")
	local stats = MainGuiLayout.Stats(gui)
	local cash = MainGuiLayout.StatValue(gui, "Cash")
	local strengthRow = Local.Find(stats, "Strength")
	local strength = MainGuiLayout.StatValue(gui, "Strength")
	local worms = MainGuiLayout.StatValue(gui, "RainbowWorms")
	if not (cash and strength and worms) then
		warn("[Stats] MainGui is missing the stats labels")
		return
	end
	if strengthRow and strengthRow:IsA("TextButton") then
		strengthRow.Text = ""
	end

	local function paint()
		Local.Paint(cash, worms)
	end
	local function paintStrength()
		Local.PaintStrength(strength)
	end
	paint()
	paintStrength()
	Data.client.money.Changed(paint)
	Data.client.level.Changed(paint)
	Data.client.rainbowWorms.Changed(paint)
	Data.client.level.Changed(paintStrength)
	Data.client.throwPower.Changed(paintStrength)
end

return Shared
