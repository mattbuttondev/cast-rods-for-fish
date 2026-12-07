local RichText = require(script.Parent:WaitForChild("AnnouncementRichText"))

local Shared = {}

function Shared.Attach(input: TextBox, preview: TextLabel, limit: number)
	local characters = {}
	local styles = {}
	local emptyStyle = 0
	local showAdminPrefix = false
	local selectionFirst, selectionLast
	local changed = Instance.new("BindableEvent")
	changed.Parent = input

	local function selection()
		return selectionFirst or 1, selectionLast or #styles
	end

	local function refresh()
		local text = table.concat(characters)
		if text == "" then
			RichText.Apply(preview, "Your formatted message will appear here.")
		elseif showAdminPrefix then
			RichText.Apply(preview, RichText.WithAdminPrefix(text, RichText.Encode(styles)))
		else
			RichText.Apply(preview, text, RichText.Encode(styles))
		end
		changed:Fire()
	end

	local function updateText()
		local text = input.Text
		local updated = if utf8.len(text) then RichText.Characters(text, limit) else {}
		selectionFirst, selectionLast = nil, nil
		if #updated == 0 then
			emptyStyle = 0
		end
		-- Preserve styles on the unchanged prefix and suffix. Insertions inherit nearby style.
		local prefix = 0
		local size = math.min(#characters, #updated)
		while prefix < size and characters[prefix + 1] == updated[prefix + 1] do
			prefix += 1
		end
		local oldEnd, newEnd = #characters, #updated
		while oldEnd > prefix and newEnd > prefix and characters[oldEnd] == updated[newEnd] do
			oldEnd -= 1
			newEnd -= 1
		end
		local inherited = styles[prefix + 1] or styles[prefix] or emptyStyle
		local nextStyles = {}
		for index = 1, #updated do
			nextStyles[index] = if index <= prefix then styles[index]
				elseif index > newEnd then styles[oldEnd + index - newEnd] else inherited
		end
		characters, styles = updated, nextStyles
		refresh()
	end

	local function updateSelection()
		local anchor, cursor = input.SelectionStart, input.CursorPosition
		if anchor > 0 and cursor > 0 and anchor ~= cursor then
			local firstByte, endByte = math.min(anchor, cursor), math.max(anchor, cursor)
			local before = if firstByte == 1 then 0 else utf8.len(input.Text, 1, firstByte - 1)
			local ending = utf8.len(input.Text, 1, endByte - 1)
			if before and ending and before < #styles then
				selectionFirst, selectionLast = before + 1, math.min(ending, #styles)
				changed:Fire()
			end
		elseif input:IsFocused() and cursor > 0 then
			-- Focus loss also resets the engine selection. Keep it for toolbar clicks.
			task.defer(function()
				if input:IsFocused() and (input.SelectionStart < 1 or input.SelectionStart == input.CursorPosition) then
					selectionFirst, selectionLast = nil, nil
					changed:Fire()
				end
			end)
		end
	end

	local function all(predicate: (number) -> boolean): boolean
		if #styles == 0 then
			return predicate(emptyStyle)
		end
		local first, last = selection()
		for index = first, last do
			if not predicate(styles[index]) then
				return false
			end
		end
		return true
	end

	local function apply(transform: (number) -> number)
		if #styles == 0 then
			emptyStyle = transform(emptyStyle)
		else
			local first, last = selection()
			for index = first, last do
				styles[index] = transform(styles[index])
			end
		end
		refresh()
	end

	input:GetPropertyChangedSignal("Text"):Connect(updateText)
	input:GetPropertyChangedSignal("CursorPosition"):Connect(updateSelection)
	input:GetPropertyChangedSignal("SelectionStart"):Connect(updateSelection)
	input.Focused:Connect(function()
		selectionFirst, selectionLast = nil, nil
		updateSelection()
	end)
	updateText()

	local editor = { Changed = changed.Event }
	function editor.SetAdminBanner(enabled: boolean)
		if showAdminPrefix ~= enabled then
			showAdminPrefix = enabled
			refresh()
		end
	end
	function editor.HasFlag(flag: number): boolean
		return all(function(style) return bit32.btest(style, flag) end)
	end
	function editor.HasColor(color: number): boolean
		return all(function(style) return bit32.rshift(style, 3) == color end)
	end
	function editor.Toggle(flag: number)
		local remove = editor.HasFlag(flag)
		apply(function(style)
			return if remove then bit32.band(style, bit32.bnot(flag)) else bit32.bor(style, flag)
		end)
	end
	function editor.SetColor(color: number)
		apply(function(style) return bit32.bor(bit32.band(style, 7), bit32.lshift(color, 3)) end)
	end
	function editor.Clear()
		apply(function() return 0 end)
	end
	function editor.Styles(): string?
		return RichText.Encode(styles)
	end
	return editor
end

return Shared
