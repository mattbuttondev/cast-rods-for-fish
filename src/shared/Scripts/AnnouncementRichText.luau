local Shared = {}

local ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_~"
local ADMIN_NAME = "Squishy"
local ADMIN_NAME_COLOR = "#47ACFF"
local ADMIN_NAME_STYLES = string.rep("!", #ADMIN_NAME)
local ADMIN_PREFIX = ADMIN_NAME .. ": "

local function hasAdminPrefix(text: string): boolean
	return text == ADMIN_NAME .. ":" or text:sub(1, #ADMIN_PREFIX) == ADMIN_PREFIX
end

function Shared.WithAdminPrefix(text: string, styles: string?): (string, string)
	if not hasAdminPrefix(text) then
		text = ADMIN_PREFIX .. text
		styles = if styles then string.rep("0", #ADMIN_PREFIX) .. styles else nil
	end
	local nameEnd = #ADMIN_NAME
	local suffixStyles = if styles then styles:sub(nameEnd + 1) else string.rep("0", (utf8.len(text) or #text) - nameEnd)
	return text, ADMIN_NAME_STYLES .. suffixStyles
end

Shared.Palette = { "Default", "Gold", "Cyan", "Pink", "Red", "Green", "Purple", "Rainbow" }
Shared.PaletteColors = {
	Gold = "#FFD85C",
	Cyan = "#76E7FF",
	Pink = "#FF9DD1",
	Red = "#FF898D",
	Green = "#86ECA4",
	Purple = "#C8A5FF",
}

local RAINBOW_INDEX = #Shared.Palette - 1
local RAINBOW_FRAME_TIME = 1 / 20
local animations: { [TextLabel]: {} } = {}

function Shared.ColorSymbol(name: string?): string
	local index = table.find(Shared.Palette, name) or 1
	local position = (index - 1) * 8 + 1
	return ALPHABET:sub(position, position)
end

function Shared.Characters(text: string, limit: number?): {string}
	local characters = {}
	for _, codepoint in utf8.codes(text) do
		table.insert(characters, utf8.char(codepoint))
		if limit and #characters >= limit then
			break
		end
	end
	return characters
end

function Shared.Encode(styles: {number}): string?
	local encoded = {}
	local formatted = false
	for index, style in styles do
		encoded[index] = ALPHABET:sub(style + 1, style + 1)
		formatted = formatted or style ~= 0
	end
	return if formatted then table.concat(encoded) else nil
end

function Shared.IsValid(text: string, styles: any): boolean
	return typeof(styles) == "string" and #styles == utf8.len(text) and not styles:find("[^0-9A-Za-z_~]")
end

-- Trim the draft and collapse whitespace without moving formatting onto a different character.
function Shared.Normalize(text: string, styles: string?): (string, string?)
	local clean = {}
	local normalizedStyles = {}
	local pendingSpace
	for index, character in Shared.Characters(text) do
		local style = if styles then styles:sub(index, index) else "0"
		if character:match("%s") then
			if #clean > 0 and not pendingSpace then
				pendingSpace = style
			end
		else
			if pendingSpace then
				table.insert(clean, " ")
				table.insert(normalizedStyles, pendingSpace)
				pendingSpace = nil
			end
			table.insert(clean, character)
			table.insert(normalizedStyles, style)
		end
	end
	local formatted = table.concat(normalizedStyles)
	return table.concat(clean), if formatted:find("[^0]") then formatted else nil
end

local function renderRun(text: string, style: number, color: string?): string
	-- Only these server-defined tags can enter a RichText label.
	local escaped = text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
	if bit32.btest(style, 1) then escaped = "<b>" .. escaped .. "</b>" end
	if bit32.btest(style, 2) then escaped = "<i>" .. escaped .. "</i>" end
	if bit32.btest(style, 4) then escaped = "<u>" .. escaped .. "</u>" end
	if color then
		escaped = '<font color="' .. color .. '">' .. escaped .. "</font>"
	end
	return escaped
end

function Shared.Render(text: string, styles: string?, phase: number?): (string, boolean, boolean)
	if not styles then
		return text, false, false
	end

	-- The reserved name style is only valid on the fixed announcement prefix.
	local nameEnd = #ADMIN_NAME
	local showAdminName = hasAdminPrefix(text) and styles:sub(1, nameEnd) == ADMIN_NAME_STYLES
	local editableStyles = if showAdminName then string.rep("0", nameEnd) .. styles:sub(nameEnd + 1) else styles
	if not Shared.IsValid(text, editableStyles) or not styles:find("[^0]") then
		return text, false, false
	end

	local characters = Shared.Characters(text)
	local output = {}
	local rainbow = false
	local first = 1
	if showAdminName then
		table.insert(output, renderRun(ADMIN_NAME, 0, ADMIN_NAME_COLOR))
		first = nameEnd + 1
	end
	while first <= #characters do
		local symbol = styles:sub(first, first)
		local following = first + 1
		while styles:sub(following, following) == symbol do
			following += 1
		end
		local style = (ALPHABET:find(symbol, 1, true) :: number) - 1
		local colorIndex = bit32.rshift(style, 3)
		local run = table.concat(characters, "", first, following - 1)
		if colorIndex == RAINBOW_INDEX then
			rainbow = true
			local position = first
			for from, to in utf8.graphemes(run) do
				local hue = (position / 12 - (phase or 0)) % 1
				local color = "#" .. Color3.fromHSV(hue, 0.56, 1):ToHex()
				table.insert(output, renderRun(run:sub(from, to), style, color))
				position += 1
			end
		else
			local name = Shared.Palette[colorIndex + 1]
			table.insert(output, renderRun(run, style, Shared.PaletteColors[name]))
		end
		first = following
	end
	return table.concat(output), true, rainbow
end

function Shared.Apply(label: TextLabel, text: string, styles: string?, rainbowStart: number?)
	local start = rainbowStart or os.clock()
	local markup, rich, rainbow = Shared.Render(text, styles, (os.clock() - start) * 0.5)
	animations[label] = nil
	label.RichText = rich
	label.Text = markup
	if not rainbow then
		return
	end

	local animation = {}
	animations[label] = animation
	task.spawn(function()
		while animations[label] == animation do
			task.wait(RAINBOW_FRAME_TIME)
			if animations[label] ~= animation or not label.Parent then
				break
			end
			label.Text = Shared.Render(text, styles, (os.clock() - start) * 0.5)
		end
		if animations[label] == animation then
			animations[label] = nil
		end
	end)
end

return Shared
