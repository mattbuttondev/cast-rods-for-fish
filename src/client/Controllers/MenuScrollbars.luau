--[[
	Menu scrollbar styles for the Studio-authored MainGui. Each scrolling list
	keeps its own canvas sizing and reserves room on its existing scroll axis.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MainGuiLayout = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MainGuiLayout"))

local Shared = {}

local THICKNESS = 10
local THUMB_COLOR = Color3.fromRGB(178, 193, 220)
local SETTINGS_GUTTER = 12
local ORIGINAL_SETTINGS_INSET = 5

local VERTICAL_LISTS = {
	IndexFrame = { "IndexFrame", "ScrollingFrame" },
	SellFrame = { "Backpack" },
	PlotFrame = { "Animals" },
	ShopFrame = { "ScrollingFrame" },
	SupportFrame = { "ScrollingFrame" },
	SuperLuckyCastDetailsFrame = { "ScrollingFrame" },
}

local function findList(gui: Instance, menuName: string, path: { string }): ScrollingFrame?
	local menu = MainGuiLayout.Menu(gui, menuName)
	local frame = menu and menu:FindFirstChild("Frame")
	local list = frame and frame:FindFirstChild("Container")
	for _, name in path do
		list = list and list:FindFirstChild(name)
	end
	return if list and list:IsA("ScrollingFrame") then list else nil
end

local function style(list: ScrollingFrame, direction: Enum.ScrollingDirection)
	list.ScrollingDirection = direction
	list.ScrollBarThickness = THICKNESS
	list.ScrollBarImageColor3 = THUMB_COLOR
	list.ScrollBarImageTransparency = 0
	list.TopImage = "rbxasset://textures/ui/Scroll/scroll-top.png"
	list.MidImage = "rbxasset://textures/ui/Scroll/scroll-middle.png"
	list.BottomImage = "rbxasset://textures/ui/Scroll/scroll-bottom.png"
end

local function styleSettings(list: ScrollingFrame)
	style(list, Enum.ScrollingDirection.Y)
	list.VerticalScrollBarInset = Enum.ScrollBarInset.None

	-- Add the gutter to the viewport and keep the original card width and left edge.
	local size, position = list.Size, list.Position
	list.Size = UDim2.new(size.X.Scale, SETTINGS_GUTTER, size.Y.Scale, size.Y.Offset)
	list.Position = UDim2.new(position.X.Scale, SETTINGS_GUTTER / 2, position.Y.Scale, position.Y.Offset)
	for _, row in list:GetChildren() do
		if row:IsA("GuiObject") and row:FindFirstChild("Label") then
			local rowSize = row.Size
			row.Size = UDim2.new(rowSize.X.Scale, -(SETTINGS_GUTTER + ORIGINAL_SETTINGS_INSET), rowSize.Y.Scale, rowSize.Y.Offset)
		end
	end
end

function Shared.OnStart()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = playerGui:WaitForChild("MainGui")

	local settings = findList(gui, "SettingsFrame", { "ScrollingFrame" })
	if settings then
		styleSettings(settings)
	end

	for menuName, path in VERTICAL_LISTS do
		local list = findList(gui, menuName, path)
		if list then
			style(list, Enum.ScrollingDirection.Y)
			list.VerticalScrollBarInset = Enum.ScrollBarInset.Always
		end
	end

	for _, name in { "Baits", "Rods" } do
		local list = findList(gui, "FishingShopFrame", { name })
		if list then
			style(list, Enum.ScrollingDirection.X)
			list.HorizontalScrollBarInset = Enum.ScrollBarInset.Always
		end
	end
end

return Shared
