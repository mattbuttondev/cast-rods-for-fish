local GuiService = game:GetService("GuiService")

local REFERENCE_HEIGHT = 1080
local REFERENCE_TEXT_SIZE = 48

local message = script.Parent
local screenGui = message:FindFirstAncestorWhichIsA("ScreenGui")
if not screenGui then
	return
end

local function updateTextSize()
	-- Use the device-safe height so the top bar inset only affects placement.
	local height = GuiService:GetInsetArea(Enum.ScreenInsets.DeviceSafeInsets).Height
	if height > 0 then
		message.TextSize = math.clamp(math.round(REFERENCE_TEXT_SIZE * height / REFERENCE_HEIGHT), 1, REFERENCE_TEXT_SIZE)
	end
end

screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateTextSize)
updateTextSize()
