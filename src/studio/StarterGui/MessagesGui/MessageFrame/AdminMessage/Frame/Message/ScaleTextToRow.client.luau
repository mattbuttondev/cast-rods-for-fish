local message = script.Parent
local row = message.Parent.Parent

local REFERENCE_ROW_HEIGHT = 60
local REFERENCE_TEXT_SIZE = 37

local function updateTextSize()
	local height = row.AbsoluteSize.Y
	if height > 0 then
		message.TextSize = math.max(1, math.round(REFERENCE_TEXT_SIZE * height / REFERENCE_ROW_HEIGHT))
	end
end

row:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateTextSize)
updateTextSize()
