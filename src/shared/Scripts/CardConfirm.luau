--[[
	CardConfirm (client)
	"Click again" confirmation for the shop / support menu cards. Pressing a card's own buy
	button (PurchaseButton / ClaimButton) acts at once. Pressing anywhere else on the card
	selects it first:

		- the card's UIStroke (authored yellow, Transparency 1) is shown
		- the menu's ConfirmationButton (an ImageLabel + Label, one per menu, left in the menu
		  at its authored size) appears centred just above where the card was pressed, with
		  the card's text ("CLICK AGAIN TO BUY!", "CLICK AGAIN TO CLAIM!", ...). It stays
		  there (doesn't follow the pointer) and may overlap anything.

	Pressing the selected card again runs its action. Clicking anywhere else, selecting another
	card, the card moving (scrolled) or the menu closing clears it.

		local confirm = CardConfirm.new(ShopFrame)
		confirm:Add(card, function() ... end, "CLICK AGAIN TO CLAIM!")   -- text optional
		                                                                 -- (default = authored Label)
]]

local Shared = {}
Shared.__index = Shared

local UserInputService = game:GetService("UserInputService")

local BUY_BUTTONS = { "PurchaseButton", "ClaimButton" }
local POINTER_GAP = 0.01 -- menu heights between the press and the label's bottom edge

export type CardConfirm = typeof(setmetatable(
	{} :: {
		menu: GuiObject,
		label: GuiObject?,
		text: TextLabel?,
		defaultText: string,
		authoredSize: UDim2,
		selected: GuiObject?,
		pointer: Vector2,
	},
	Shared
))

function Shared.new(menu: GuiObject): CardConfirm
	local label = menu:FindFirstChild("ConfirmationButton")
	local self = setmetatable({
		menu = menu,
		label = if label and label:IsA("GuiObject") then label else nil,
		text = nil :: TextLabel?,
		defaultText = "",
		authoredSize = UDim2.new(),
		selected = nil :: GuiObject?,
		pointer = Vector2.zero,
	}, Shared)

	if self.label then
		local text = self.label:FindFirstChildWhichIsA("TextLabel")
		self.text = text
		self.defaultText = if text then text.Text else ""
		-- Authored as a share of the menu; measured against the menu each time it's shown.
		self.authoredSize = self.label.Size
		self.label.Visible = false
		self.label.ZIndex = 50
		if text then
			text.ZIndex = 51
		end
	else
		warn(`[CardConfirm] {menu.Name} has no ConfirmationButton`)
	end

	-- Where the last press landed (the card's Activated comes after this).
	UserInputService.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		self.pointer = Vector2.new(input.Position.X, input.Position.Y)
		if self.selected and not self:_inside(self.selected, self.pointer) then
			self:Clear()
		end
	end)

	menu:GetPropertyChangedSignal("Visible"):Connect(function()
		if not menu.Visible then
			self:Clear()
		end
	end)

	return self
end

-- InputObject.Position and GuiObject.AbsolutePosition are in the same space (both below the
-- top bar inset, whatever the ScreenGui's IgnoreGuiInset), so press points are used as is.
function Shared._inside(_self: CardConfirm, gui: GuiObject, p: Vector2): boolean
	local pos, size = gui.AbsolutePosition, gui.AbsoluteSize
	return p.X >= pos.X and p.X <= pos.X + size.X and p.Y >= pos.Y and p.Y <= pos.Y + size.Y
end

-- Puts the label (authored size, in the menu) centred just above the press. Set once; it
-- doesn't follow the pointer.
function Shared._place(self: CardConfirm)
	local label = self.label
	if not label then
		return
	end
	local pos, size = self.menu.AbsolutePosition, self.menu.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return
	end
	local p = self.pointer
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Size = self.authoredSize
	label.Position = UDim2.fromScale((p.X - pos.X) / size.X, (p.Y - pos.Y) / size.Y - POINTER_GAP)
end

function Shared._stroke(card: GuiObject, shown: boolean)
	local stroke = card:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = if shown then 0 else 1
	end
end

function Shared.Clear(self: CardConfirm)
	if self.selected then
		Shared._stroke(self.selected, false)
		self.selected = nil
	end
	if self.label then
		self.label.Visible = false
	end
end

function Shared.Select(self: CardConfirm, card: GuiObject, text: string?)
	if self.selected and self.selected ~= card then
		Shared._stroke(self.selected, false)
	end
	self.selected = card
	Shared._stroke(card, true)
	if self.text then
		self.text.Text = text or self.defaultText
	end
	if self.label then
		self:_place()
		self.label.Visible = true
	end
end

-- Registers a card. `action` runs from the buy button, or from a second press on the card.
function Shared.Add(self: CardConfirm, card: GuiButton, action: () -> (), text: string?)
	Shared._stroke(card, false)
	-- The label stays put, so a selected card that scrolls away is let go. Watched through the
	-- card's holder (and any scrolling frame), never the card itself: the card's own hover /
	-- press bounce (Controllers/ButtonFeedback's UIScale) moves its AbsolutePosition too, and
	-- that used to clear the selection the moment it was made.
	local function letGo()
		if self.selected == card then
			self:Clear()
		end
	end
	local holder = card.Parent
	if holder and holder:IsA("GuiBase2d") then
		holder:GetPropertyChangedSignal("AbsolutePosition"):Connect(letGo)
	end
	local scroller = card:FindFirstAncestorWhichIsA("ScrollingFrame")
	if scroller then
		scroller:GetPropertyChangedSignal("CanvasPosition"):Connect(letGo)
	end
	card.Activated:Connect(function()
		if self.selected == card then
			self:Clear()
			action()
		else
			self:Select(card, text)
		end
	end)
	for _, name in BUY_BUTTONS do
		local button = card:FindFirstChild(name)
		if button and button:IsA("GuiButton") then
			button.Activated:Connect(function()
				self:Clear()
				action()
			end)
		end
	end
end

return Shared
