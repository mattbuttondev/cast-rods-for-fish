--[[
	BackRod (client)
	1. Hides our own back / held rod (Services/BackRod) while FishingCast has the cast rod in our
	   hand (a child named "FishingRod"), so there's only ever one rod on the character. Other players
	   never see our cast rod, and casters are hidden from each other anyway (CastHiding).

	   Hidden by setting Transparency to 1 on this client only (a client's change to a server part
	   doesn't replicate) and putting each part's own value back afterwards. Not
	   LocalTransparencyModifier: Roblox's camera script resets that on every character part
	   whenever parts are added to the character, which the hand rod does.

	2. Tool equips made here don't reach the server, so holding / putting away the hotbar rod
	   (tag "RodTool", pinned to slot 1) is reported on Remotes.RodHold; the server then welds the
	   visible rod to the hand or puts it back on the back.

	3. Casting (FishingPower / FishingClient) and training pads unequip every tool. If the hotbar
	   rod (tag "RodTool", pinned to slot 1) was in hand when that happened, it's held again once
	   the cast or training is over.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Scripts = ReplicatedStorage:WaitForChild("Scripts")
local CastGate = require(Scripts:WaitForChild("CastGate"))
local MainGuiLayout = require(Scripts:WaitForChild("MainGuiLayout"))

local BACK_ROD = "BackRod"
local HELD_ROD = "HeldRod"
local HAND_ROD = "FishingRod" -- FishingCast's clone is always given this name
local ROD_TOOL_TAG = "RodTool"
local SAVED = "BackRodTransparency" -- attribute holding a part's own Transparency while hidden
local REHOLD_POLL = 0.1

local player = Players.LocalPlayer
local holdRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RodHold") :: RemoteEvent

function Local.Refresh(character: Model)
	local hide = character:FindFirstChild(HAND_ROD) ~= nil
	for _, name in { BACK_ROD, HELD_ROD } do
		local rod = character:FindFirstChild(name)
		if rod then
			Local.Hide(rod, hide)
		end
	end
end

function Local.Hide(rod: Instance, hide: boolean)
	for _, part in rod:GetDescendants() do
		if part:IsA("BasePart") then
			local saved = part:GetAttribute(SAVED)
			if hide and saved == nil then
				part:SetAttribute(SAVED, part.Transparency)
				part.Transparency = 1
			elseif not hide and saved ~= nil then
				part.Transparency = saved
				part:SetAttribute(SAVED, nil)
			end
		end
	end
end

------------------------------------------------------------------------
-- Re-hold the rod after a cast / training
------------------------------------------------------------------------
function Local.Busy(): boolean
	return CastGate.IsCasting() or MainGuiLayout.IsTraining()
end

-- The rod tool just left the character. If that was a cast or training pad putting it away
-- (their flags are set in the same step as the unequip, so check once it has finished), hold it
-- again when they're over, unless something else gets equipped or we respawn first.
function Local.WatchRehold(character: Model, tool: Tool)
	task.defer(function()
		if not Local.Busy() then
			return -- the player put it away
		end
		while Local.Busy() do
			task.wait(REHOLD_POLL)
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local backpack = player:FindFirstChildOfClass("Backpack")
		if player.Character ~= character or not humanoid or humanoid.Health <= 0 then
			return
		end
		if character:FindFirstChildOfClass("Tool") or tool.Parent ~= backpack then
			return
		end
		humanoid:EquipTool(tool)
	end)
end

function Local.OnCharacter(character: Model)
	local function changed(child: Instance)
		if child.Name == BACK_ROD or child.Name == HELD_ROD or child.Name == HAND_ROD then
			Local.Refresh(character)
		end
	end
	local function isRodTool(child: Instance): boolean
		return child:IsA("Tool") and child:HasTag(ROD_TOOL_TAG)
	end
	character.ChildAdded:Connect(function(child)
		changed(child)
		if isRodTool(child) then
			holdRemote:FireServer(true)
		elseif child:IsA("Tool") and child:HasTag("CatchTool") then
			-- A server-equipped catch can arrive while the local rod tool is still in hand.
			local backpack = player:FindFirstChildOfClass("Backpack")
			if backpack then
				for _, tool in character:GetChildren() do
					if isRodTool(tool) then
						tool.Parent = backpack
					end
				end
			end
		end
	end)
	character.ChildRemoved:Connect(function(child)
		changed(child)
		if isRodTool(child) and character.Parent then
			holdRemote:FireServer(false)
			Local.WatchRehold(character, child :: Tool)
		end
	end)
	Local.Refresh(character)
end

function Shared.OnStart()
	player.CharacterAdded:Connect(Local.OnCharacter)
	if player.Character then
		Local.OnCharacter(player.Character)
	end
end

return Shared
