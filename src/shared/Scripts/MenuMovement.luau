--[[
	MenuMovement
	Index, the plot, and the bait shop hide the other screen GUIs while they are open.
	The thumbstick and jump button live on PlayerGui.TouchGui, so that GUI stays up and
	above the menu. A modal button freezes the character, so menu buttons are kept
	non-modal and the player controls stay enabled.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

local MenuMovement = {}

local controls: any = nil
local controlsOn = false
local raised: ScreenGui? = nil
local raisedOrder: number? = nil

function MenuMovement.KeepScreenGui(gui: Instance): boolean
	return gui.Name == "TouchGui"
end

local function clearModal(inst: Instance)
	if inst:IsA("GuiButton") and inst.Modal then
		inst.Modal = false
	end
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

local function raiseTouch(menuGui: ScreenGui)
	local playerGui = menuGui.Parent
	local touch = playerGui and playerGui:FindFirstChild("TouchGui")
	if not (touch and touch:IsA("ScreenGui")) then
		return
	end
	if raised ~= touch then
		MenuMovement.Restore()
		raised = touch
		raisedOrder = touch.DisplayOrder
	end
	if touch.DisplayOrder <= menuGui.DisplayOrder then
		touch.DisplayOrder = menuGui.DisplayOrder + 1
	end
end

function MenuMovement.Enable(menuGui: ScreenGui)
	enableControls()
	raiseTouch(menuGui)
end

function MenuMovement.Restore()
	if raised and raised.Parent and raisedOrder ~= nil then
		raised.DisplayOrder = raisedOrder
	end
	raised = nil
	raisedOrder = nil
end

return MenuMovement
