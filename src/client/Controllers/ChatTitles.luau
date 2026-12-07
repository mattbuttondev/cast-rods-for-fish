--[[
	ChatTitles (client)
	Puts a speaker's overhead title in front of their chat messages, e.g. "[OG] Username: hi".
	Services/Overhead sets the player's "Title" attribute (a Configs.Titles id, nil for none);
	the tag is one solid colour: the average of that title's name-tag Gradient, so it matches
	the overall colour above the player's head without being a gradient itself.

	Owns TextChatService.OnIncomingMessage (only one callback can be set, so add any other
	chat prefix/colour rules here rather than in another script).
]]

local Shared = {}
local Local = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Titles = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Titles"))

local cache: { [string]: string } = {}

-- Overall colour of a ColorSequence: its average along 0..1.
function Local.Average(sequence: ColorSequence): Color3
	local points = sequence.Keypoints
	local r, g, b = 0, 0, 0
	local STEPS = 32
	for step = 0, STEPS - 1 do
		local t = (step + 0.5) / STEPS
		local colour = points[#points].Value
		for i = 1, #points - 1 do
			local a, c = points[i], points[i + 1]
			if t <= c.Time then
				local span = c.Time - a.Time
				colour = a.Value:Lerp(c.Value, if span > 0 then (t - a.Time) / span else 0)
				break
			end
		end
		r += colour.R
		g += colour.G
		b += colour.B
	end
	return Color3.new(r / STEPS, g / STEPS, b / STEPS)
end

-- "[Name]" in one solid colour matching the title's gradient, as rich text.
function Local.Tag(id: string): string?
	if cache[id] then
		return cache[id]
	end
	local config = Titles.Titles[id]
	if not config then
		return nil
	end
	local colour = Local.Average(config.Gradient)
	local tag = string.format('<b><font color="#%s">[%s]</font></b>', colour:ToHex(), config.Name)
	cache[id] = tag
	return tag
end

function Shared.OnStart()
	TextChatService.OnIncomingMessage = function(message: TextChatMessage)
		local properties = Instance.new("TextChatMessageProperties")
		local source = message.TextSource
		local player = source and Players:GetPlayerByUserId(source.UserId)
		local id = player and player:GetAttribute("Title")
		local tag = typeof(id) == "string" and Local.Tag(id)
		if tag then
			properties.PrefixText = tag .. " " .. message.PrefixText
		end
		return properties
	end
end

return Shared
