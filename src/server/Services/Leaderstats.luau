local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage.Data).server
local NumberFormat = require(ReplicatedStorage.Scripts.NumberFormat)
local GamepassConfig = require(ReplicatedStorage.Configs.Gamepasses)
local Progression = require(ReplicatedStorage.Scripts.Progression)
local Gamepasses = require(script.Parent.Gamepasses)
local Plots = require(script.Parent.Plots)

local Local = {}
local Shared = {}

function Local.FormatStat(value: any): string
	if typeof(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
		return "0"
	end
	return NumberFormat.Abbreviate(math.max(0, value))
end

function Local.BindStat(leaderstats: Folder, name: string, order: number, stat, prefix: string, read: (() -> number)?)
	local current = read or stat
	local value = Instance.new("StringValue")
	value.Name = name
	value.Value = prefix .. Local.FormatStat(current())

	local priority = Instance.new("NumberValue")
	priority.Name = "Priority"
	priority.Value = order
	priority.Parent = value
	value.Parent = leaderstats

	local function refresh()
		if value.Parent == leaderstats then
			value.Value = prefix .. Local.FormatStat(current())
		end
	end
	local disconnect = stat.Changed(refresh)
	leaderstats.Destroying:Once(disconnect)
	return refresh
end

function Local.CreateLeaderstats(player: Player)
	local data = Data.Service:waitForData(player)
	if not data or player.Parent ~= Players or player:FindFirstChild("leaderstats") then
		return
	end

	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	Local.BindStat(leaderstats, "Money", 3, data.money, "$")
	Local.BindStat(leaderstats, "Cast Power", 2, data.level, "", function()
		return math.round(Progression:GetPower(data.level()))
	end)
	local refreshIncome = Local.BindStat(leaderstats, "Money/s", 1, data.plotPets, "$", function()
		return Plots.IncomeRate(data) * Gamepasses.CashMultiplier(player)
	end)
	for key, pass in GamepassConfig.Passes do
		if typeof(pass.CashMultiplier) == "number" then
			local connection = player:GetAttributeChangedSignal(GamepassConfig.Attribute(key)):Connect(refreshIncome)
			leaderstats.Destroying:Once(function()
				connection:Disconnect()
			end)
		end
	end
	leaderstats.Parent = player
end

function Shared.OnStart()
	Players.PlayerAdded:Connect(Local.CreateLeaderstats)
	for _, player in Players:GetPlayers() do
		task.defer(Local.CreateLeaderstats, player)
	end
end

return Shared
