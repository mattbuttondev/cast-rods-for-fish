local Shared = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local Variants = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Variants"))
local CreatureVariants = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("CreatureVariants"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("NumberFormat"))

local PURCHASE_STYLES = {
	[" in cash!"] = { unit = "Cash", color = "84E878", decimals = 2 },
	[" Power!"] = { unit = "Power", color = "FFE36E", decimals = 1 },
	[" Rainbow Worm!"] = { unit = "Rainbow Worm" },
	[" Rainbow Worms!"] = { unit = "Rainbow Worms" },
	[" Robux!"] = { unit = "Robux", color = "FF82C8" },
}

local function escapeRichText(text: string): string
	return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function rainbowText(text: string): string
	return (text:gsub("()(%S)", function(index, character)
		local hue = (index - 1) / (#text - 1) * 0.83
		local color = Color3.fromHSV(hue, 0.62, 1):ToHex()
		return `<font color="#{color}">{character}</font>`
	end))
end

local function colorMutation(catchLine: string, catchKey: string?): string
	if typeof(catchKey) ~= "string" then
		return catchLine
	end
	local mutation = CreatureVariants.MutationText(catchKey)
	local color = CreatureVariants.MutationColor(catchKey)
	if not mutation or not color then
		return catchLine
	end

	local prefix, name = catchLine:match("^(@%S+ caught )(.+)$")
	local word = escapeRichText(mutation)
	if not prefix or name:sub(1, #word + 1) ~= word .. " " then
		return catchLine
	end
	local highlighted = if CreatureVariants.IsRainbow(catchKey)
		then rainbowText(word) else `<font color="#{color:ToHex()}">{word}</font>`
	return `{prefix}{highlighted}{name:sub(#word + 1)}`
end

local function stylePurchase(text: string): string
	local prefix, currency, amount, suffix = text:match("^(@%S+ %a+ )(%$?)(%d[%d,]*)( .+!)$")
	local style = suffix and PURCHASE_STYLES[suffix]
	if not style then
		return text
	end

	local digits = amount:gsub(",", "")
	if style.decimals then
		local value = tonumber(digits)
		if value then
			amount = NumberFormat.Abbreviate(value, style.decimals)
		end
	elseif style.unit == "Robux" then
		amount = digits
	end

	local phrase = `{currency}{amount} {style.unit}`
	local highlighted = if style.color then `<font color="#{style.color}">{phrase}</font>` else rainbowText(phrase)
	return `{prefix}{highlighted}!`
end

function Shared.OnStart()
	local remote = ReplicatedStorage:WaitForChild("ChatAnnouncement") :: RemoteEvent
	local channel = TextChatService:WaitForChild("TextChannels"):WaitForChild("Announcements") :: TextChannel

	local input = TextChatService:WaitForChild("ChatInputBarConfiguration") :: ChatInputBarConfiguration
	local inputWasEnabled: boolean? = nil
	local function updateChatInput()
		if input.TargetTextChannel == channel then
			inputWasEnabled = input.Enabled
			input.Enabled = false
		elseif inputWasEnabled ~= nil then
			input.Enabled = inputWasEnabled
			inputWasEnabled = nil
		end
	end
	input:GetPropertyChangedSignal("TargetTextChannel"):Connect(updateChatInput)
	updateChatInput()

	remote.OnClientEvent:Connect(function(text: string, catchOdds: number?, catchKey: string?)
		local tier = if typeof(catchOdds) == "number" then Variants.RevealTiers[Variants.RevealTier(catchOdds)] else nil
		local escaped = escapeRichText(text)
		if tier then
			local name, label, odds = escaped:match("^(.*) %(([^()]+) · (1 in [^()]+)%)$")
			if name then
				name = colorMutation(name, catchKey)
				escaped = `{name} (<font color="#{tier.Color:ToHex()}">{label}</font> · {odds})`
			end
		else
			escaped = stylePurchase(escaped)
		end
		local styled = `<b><font color="#FFFFFF">{escaped}</font></b>`
		channel:DisplaySystemMessage(styled, if tier then "CatchAnnouncement" else "PurchaseAnnouncement")
	end)
end

return Shared
