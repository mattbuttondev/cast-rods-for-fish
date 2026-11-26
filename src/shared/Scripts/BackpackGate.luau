--[[
	BackpackGate (client)
	Fully hides Satchel (hotbar ScreenGui + Inventory topbar icon) while any reason is
	active — fishing, training, etc. Reasons are counted so one activity ending does not
	bring the backpack back while another still needs it hidden.
]]

local Local = {}
local Shared = {}

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SatchelRoot = ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Satchel"):WaitForChild("SatchelLoader"):WaitForChild("Satchel")
local Satchel = require(SatchelRoot)
local Icon = require(SatchelRoot.Packages.topbarplus)

local reasons: { [string]: boolean } = {}
local hooked = false

function Local.InventoryIcon()
	local ok, icon = pcall(function()
		return Icon.getIcon("Inventory")
	end)
	return if ok then icon else nil
end

function Local.BackpackGui(): ScreenGui?
	local player = Players.LocalPlayer
	if not player then
		return nil
	end
	local gui = player:FindFirstChild("PlayerGui")
	gui = gui and gui:FindFirstChild("BackpackGui")
	return if gui and gui:IsA("ScreenGui") then gui else nil
end

function Local.Apply()
	local hidden = next(reasons) ~= nil
	Satchel:SetBackpackEnabled(not hidden)

	local gui = Local.BackpackGui()
	if gui then
		gui.Enabled = not hidden
	end

	local icon = Local.InventoryIcon()
	if icon then
		if hidden then
			pcall(function()
				icon:deselect()
			end)
			icon:setEnabled(false)
		else
			icon:setEnabled(true)
		end
	end
end

function Local.EnsureHooks()
	if hooked then
		return
	end
	hooked = true
	-- Satchel re-shows itself when the Roblox menu closes; re-apply our gate after that.
	GuiService.MenuClosed:Connect(function()
		task.defer(Local.Apply)
	end)
	local player = Players.LocalPlayer
	if player then
		local playerGui = player:WaitForChild("PlayerGui")
		playerGui.ChildAdded:Connect(function(child)
			if child.Name == "BackpackGui" and next(reasons) ~= nil then
				task.defer(Local.Apply)
			end
		end)
	end
end

function Shared.Hide(reason: string)
	Local.EnsureHooks()
	reasons[reason] = true
	Local.Apply()
end

function Shared.Show(reason: string)
	Local.EnsureHooks()
	reasons[reason] = nil
	Local.Apply()
end

function Shared.IsHidden(): boolean
	return next(reasons) ~= nil
end

return Shared
