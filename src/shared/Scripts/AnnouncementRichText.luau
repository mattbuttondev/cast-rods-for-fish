local Shared = {}

local ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUV"
Shared.Palette = { "Default", "Gold", "Cyan", "Pink" }
local COLORS = { "#FFD85C", "#76E7FF", "#FF9DD1" }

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
	return typeof(styles) == "string" and #styles == utf8.len(text) and not styles:find("[^0-9A-V]")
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

local function renderRun(text: string, style: number): string
	-- Only these server-defined tags can enter a RichText label.
	local escaped = text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
	if bit32.btest(style, 1) then escaped = "<b>" .. escaped .. "</b>" end
	if bit32.btest(style, 2) then escaped = "<i>" .. escaped .. "</i>" end
	if bit32.btest(style, 4) then escaped = "<u>" .. escaped .. "</u>" end
	local color = COLORS[bit32.rshift(style, 3)]
	if color then
		escaped = '<font color="' .. color .. '">' .. escaped .. "</font>"
	end
	return escaped
end

function Shared.Render(text: string, styles: string?): (string, boolean)
	if not styles or not Shared.IsValid(text, styles) or not styles:find("[^0]") then
		return text, false
	end

	local characters = Shared.Characters(text)
	local output = {}
	local first = 1
	while first <= #characters do
		local symbol = styles:sub(first, first)
		local following = first + 1
		while styles:sub(following, following) == symbol do
			following += 1
		end
		local style = (ALPHABET:find(symbol, 1, true) :: number) - 1
		table.insert(output, renderRun(table.concat(characters, "", first, following - 1), style))
		first = following
	end
	return table.concat(output), true
end

return Shared
