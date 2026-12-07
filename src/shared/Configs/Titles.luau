--[[
	Titles config
	Overhead name tag titles (Services/Overhead). A player shows at most one title above their
	username; Priority supplies the automatic choice when they qualify for several.

		Owner     the game owner (Configs.Admin.UserId)
		Donator   Data.robuxDonated > 0 (Services/Donations)
		OG        Data.redeemedCodes has a code whose Configs.Codes entry gives Title = "OG"
]]

local Shared = {}
local Leaderboards = require(script.Parent:WaitForChild("Leaderboards"))

Shared.Automatic = "Auto"
Shared.None = "None"

Shared.Titles = {
	Owner = {
		Name = "Owner",
		Gradient = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 60, 60)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 170, 70)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 60, 60)),
		}),
	},
	Donator = {
		Name = "Donator",
		Gradient = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 220)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(140, 110, 255)),
		}),
	},
	OG = {
		Name = "OG",
		Gradient = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 214, 90)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 248, 210)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(196, 132, 28)),
		}),
	},
}

-- First match wins.
Shared.Priority = { "Owner", "OG", "Donator" }

local boardNames = {
	TotalMoney = "Top Money",
	MostAnimals = "Most Catches",
	LuckiestCatch = "Luckiest Catch",
	TopDonators = "Top Donators",
	TopSpenders = "Top Spenders",
	Playtime = "Most Playtime",
}
local podium = {
	ColorSequence.new(Color3.fromRGB(255, 241, 168), Color3.fromRGB(236, 162, 48)),
	ColorSequence.new(Color3.fromRGB(232, 246, 255), Color3.fromRGB(148, 172, 207)),
	ColorSequence.new(Color3.fromRGB(255, 206, 164), Color3.fromRGB(193, 111, 69)),
}
local rankedGradient = ColorSequence.new(Color3.fromRGB(161, 245, 236), Color3.fromRGB(86, 163, 244))
local selectionKeys = {}
Shared.LeaderboardTitles = {}

for _, board in Leaderboards.Boards do
	local ids = {}
	local name = boardNames[board.Id] or board.Id
	Shared.LeaderboardTitles[board.Id] = ids
	for rank = 1, Leaderboards.Rows do
		local id = `Rank_{board.Id}_{rank}`
		ids[rank] = id
		selectionKeys[id] = board.Id
		Shared.Titles[id] = {
			Name = `#{rank} {name}`,
			Gradient = podium[rank] or rankedGradient,
		}
	end
end

-- Save the board choice so moving to another rank doesn't unequip that board's title.
function Shared.SelectionKey(id: string): string
	return selectionKeys[id] or id
end

function Shared.ResolveSelection(options: { string }, selection: string?): string?
	if selection == nil then
		return nil
	end
	local key = Shared.SelectionKey(selection)
	for _, id in options do
		if Shared.SelectionKey(id) == key then
			return id
		end
	end
	return nil
end

return Shared
