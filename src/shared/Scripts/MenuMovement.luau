--[[
	MenuMovement
	Index, the plot, and the bait shop hide the other screen GUIs while they are open.
	The thumbstick and jump button live on PlayerGui.TouchGui, so that GUI stays up and
	the player can still walk while a menu is open. A modal button freezes the character,
	so menu buttons are kept non-modal and the player controls stay enabled.

	Mobile: the dynamic thumbstick's touch area covers the whole bottom-left of the screen.
	If TouchGui sits above a menu it swallows scroll drags on the menu (the player walks
	instead of scrolling). So every watched menu panel is made Active (it sinks touches,
	which keeps them away from the thumbstick) and, while any watched panel is on screen,
	its ScreenGui stays above TouchGui and the global effects. Touches outside the panel still move the player.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local MenuMovement = {}

local controls: any = nil
local controlsOn = false

-- ScreenGuis menus never switch off: touch controls, flying money, the message banners
-- (MessagesGui) and anything marked KeepWithMenus (the tutorial's pointer, Controllers/Tutorial).
function MenuMovement.KeepScreenGui(gui: Instance): boolean
	return gui.Name == "TouchGui"
		or gui.Name == "MoneyFly"
		or gui.Name == "MessagesGui"
		or gui:GetAttribute("KeepWithMenus") == true
end

local function clearModal(inst: Instance)
	if inst:IsA("GuiButton") and inst.Modal then
		inst.Modal = false
	end
end

-- Watched menu panels -> true. Checked every frame to keep visible menus on top.
local watched: { [GuiObject]: boolean } = {}
-- ScreenGui we lifted -> { from = original DisplayOrder, to = the order we set }.
local lifted: { [ScreenGui]: { from: number, to: number } } = {}
local loopStarted = false

local function onScreen(root: GuiObject): ScreenGui?
	local node: Instance? = root
	while node and node:IsA("GuiObject") do
		if not node.Visible then
			return nil
		end
		node = node.Parent
	end
	if node and node:IsA("ScreenGui") and node.Enabled then
		return node
	end
	return nil
end

local function update()
	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	local touch = playerGui and playerGui:FindFirstChild("TouchGui")
	local effects = playerGui and playerGui:FindFirstChild("GlobalEffectsGui")
	local minimumOrder = -math.huge
	if touch and touch:IsA("ScreenGui") then
		minimumOrder = touch.DisplayOrder + 1
	end
	if effects and effects:IsA("ScreenGui") then
		minimumOrder = math.max(minimumOrder, effects.DisplayOrder + 1)
	end

	local want: { [ScreenGui]: boolean } = {}
	if minimumOrder > -math.huge then
		for root in watched do
			if root.Parent == nil then
				watched[root] = nil
			else
				local gui = onScreen(root)
				if gui then
					want[gui] = true
				end
			end
		end
	end

	for gui in want do
		local entry = lifted[gui]
		if not entry then
			entry = { from = gui.DisplayOrder, to = gui.DisplayOrder }
			lifted[gui] = entry
		end
		if gui.DisplayOrder < minimumOrder then
			gui.DisplayOrder = minimumOrder
			entry.to = gui.DisplayOrder
		end
	end

	for gui, entry in lifted do
		if not want[gui] then
			-- Only undo our own change if the display order is still the value we set.
			if gui.Parent and gui.DisplayOrder == entry.to then
				gui.DisplayOrder = entry.from
			end
			lifted[gui] = nil
		end
	end
end

local function startLoop()
	if loopStarted or not RunService:IsClient() then
		return
	end
	loopStarted = true
	RunService.RenderStepped:Connect(update)
end

-- Cloned cards can arrive after the menu opens. None of them may freeze movement.
function MenuMovement.Watch(root: Instance)
	clearModal(root)
	for _, descendant in root:GetDescendants() do
		clearModal(descendant)
	end
	root.DescendantAdded:Connect(function(descendant)
		clearModal(descendant)
		for _, nested in descendant:GetDescendants() do
			clearModal(nested)
		end
	end)
	if root:IsA("GuiObject") then
		root.Active = true -- touches on the panel never reach the thumbstick
		watched[root] = true
		startLoop()
	end
end

local function enableControls()
	GuiService.TouchControlsEnabled = true
	if controlsOn then
		return
	end
	if controls then
		controls:Enable()
		controlsOn = true
		return
	end
	local player = Players.LocalPlayer
	local scripts = player and player:FindFirstChild("PlayerScripts")
	local module = scripts and scripts:FindFirstChild("PlayerModule")
	if not (module and module:IsA("ModuleScript")) then
		return
	end
	local ok, playerModule = pcall(require, module)
	if not ok or typeof(playerModule) ~= "table" or typeof(playerModule.GetControls) ~= "function" then
		return
	end
	local okControls, result = pcall(function()
		return playerModule:GetControls()
	end)
	if okControls and typeof(result) == "table" and typeof(result.Enable) == "function" then
		controls = result
		controls:Enable()
		controlsOn = true
	end
end

-- Called by menus as they open (and every frame while open). Watch handles draw order.
function MenuMovement.Enable(_menuGui: ScreenGui)
	enableControls()
end

-- Kept for callers; the Watch loop restores the draw order once no panel is on screen.
function MenuMovement.Restore() end

return MenuMovement
