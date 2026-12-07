--[[
	BackRod (server)
	Every character carries its equipped rod (the "Rod" attribute Services/Rods sets; models from
	Configs.Rods.Template) in one of two places:

	* In the hand: each character gets a rod Tool (tag "RodTool") in its Backpack. The hotbar
	  (Satchel) pins tools with the HotbarPin attribute to slot 1, so key 1 holds / puts away the
	  rod. The Tool itself is only an invisible Handle (it gives the hold pose and the hotbar slot;
	  the slot draws the rod from its RodId attribute). Tool equips made on the client don't reach
	  the server here, so the client reports them on Remotes.RodHold (bool) and the server welds a
	  visible "HeldRod" to the right hand (character attribute "RodHeld").
	* On the back, whenever it isn't held: slung diagonally, butt by the left hip, tip up past the
	  right shoulder, reel facing out, welded to the torso (UpperTorso, or Torso on R6).

	Both are massless / non-colliding, so they don't change how the character moves. Changing the
	"Rod" attribute swaps them. The cast rod FishingCast puts in the hand is a separate,
	client-side clone; casting unequips tools, and the client hides its own back rod while that
	clone is out and re-holds the tool afterwards (Controllers/BackRod).
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RodsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Rods"))

Shared.NAME = "BackRod"
Shared.HELD_NAME = "HeldRod"
Shared.TOOL_TAG = "RodTool"
Shared.HELD_ATTR = "RodHeld"

local SCALE = 0.75 -- size of the back rod vs the same rod cast in the hand
local TILT = 35 -- degrees the rod leans off vertical (tip toward the right shoulder)
local CENTRE_HEIGHT = 0.7 -- rod's middle, studs above the torso centre
local BACK_GAP = 0.2 -- studs between the torso's back face and the rod's axis

local HELD_SCALE = 0.85 -- size of the held rod vs the same rod cast in the hand
-- The held rod's angle above the forearm (the tool-hold pose has the forearm level, so this is
-- how far the tip points up). Rod runs along the grip's -Z, reel on its -Y (hangs below).
local HELD_PITCH = 35

function Local.Prepare(rod: Model)
	for _, part in rod:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Massless = true
		end
	end
end

function Local.RodTool(container: Instance?): Tool?
	if not container then
		return nil
	end
	for _, child in container:GetChildren() do
		if child:IsA("Tool") and child:HasTag(Shared.TOOL_TAG) then
			return child
		end
	end
	return nil
end

function Local.Held(character: Model): boolean
	if character:GetAttribute(Shared.HELD_ATTR) ~= true then
		return false
	end
	for _, tool in character:GetChildren() do
		if tool:IsA("Tool") and tool:HasTag("CatchTool") then
			return false
		end
	end
	return true
end

------------------------------------------------------------------------
-- Back
------------------------------------------------------------------------
function Local.Mount(character: Model)
	local old = character:FindFirstChild(Shared.NAME)
	if old then
		old:Destroy()
	end
	if Local.Held(character) then -- held: no rod on the back
		return
	end
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if not torso or not torso:IsA("BasePart") or not character.Parent then
		return
	end

	local rod = RodsConfig.Template(character:GetAttribute("Rod")):Clone()
	rod.Name = Shared.NAME
	rod:ScaleTo(rod:GetScale() * SCALE)
	local grip = rod.PrimaryPart :: BasePart
	-- Studs from the grip to the middle of the rod (it runs along the grip's -Z); rods differ in length.
	local box = rod:GetBoundingBox()
	local middle = -grip.CFrame:PointToObjectSpace(box.Position).Z
	Local.Prepare(rod)

	-- Torso space: +Z is the back, +X the character's right. The rod points up and to the right;
	-- the reel hangs off the grip's -Y, so the grip's up vector points into the back to turn the
	-- reel outward.
	local tilt = math.rad(TILT)
	local along = Vector3.new(math.sin(tilt), math.cos(tilt), 0)
	local centre = Vector3.new(0, CENTRE_HEIGHT, torso.Size.Z / 2 + BACK_GAP)
	local gripPos = centre - along * middle
	local offset = CFrame.lookAt(gripPos, gripPos + along, Vector3.new(0, 0, -1))

	rod:PivotTo(torso.CFrame * offset)
	local weld = Instance.new("Weld")
	weld.Name = "BackRodWeld"
	weld.Part0 = torso
	weld.Part1 = grip
	weld.C0 = offset
	weld.Parent = grip
	rod.Parent = character
end

------------------------------------------------------------------------
-- Hand
------------------------------------------------------------------------
function Local.MountHeld(character: Model)
	local old = character:FindFirstChild(Shared.HELD_NAME)
	if old then
		old:Destroy()
	end
	if not Local.Held(character) then
		return
	end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not hand or not hand:IsA("BasePart") then
		return
	end

	local rod = RodsConfig.Template(character:GetAttribute("Rod")):Clone()
	rod.Name = Shared.HELD_NAME
	rod:ScaleTo(rod:GetScale() * HELD_SCALE)
	Local.Prepare(rod)
	local grip = rod.PrimaryPart :: BasePart

	-- Where a Tool's handle would sit: the hand's RightGripAttachment, pitched up.
	local attachment = hand:FindFirstChild("RightGripAttachment")
	local base = if attachment and attachment:IsA("Attachment")
		then attachment.CFrame
		else CFrame.new(0, -hand.Size.Y / 2, 0) * CFrame.Angles(math.rad(-90), 0, 0)
	local offset = base * CFrame.Angles(math.rad(HELD_PITCH), 0, 0)

	rod:PivotTo(hand.CFrame * offset)
	local weld = Instance.new("Weld")
	weld.Name = "HeldRodWeld"
	weld.Part0 = hand
	weld.Part1 = grip
	weld.C0 = offset
	weld.Parent = grip
	rod.Parent = character
end

function Local.Refresh(character: Model)
	Local.MountHeld(character)
	Local.Mount(character)
end

------------------------------------------------------------------------
-- Hotbar tool
------------------------------------------------------------------------
function Local.LabelTool(tool: Tool, id: string)
	local info = RodsConfig.Get(id) or RodsConfig.Get(RodsConfig.Default)
	tool.Name = if info then info.Name else "Fishing Rod"
	tool:SetAttribute("RodId", id) -- the hotbar draws the slot icon from this
end

function Local.GiveTool(player: Player, character: Model)
	local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 5)
	if not backpack or player.Character ~= character then
		return
	end
	if Local.RodTool(backpack) or Local.RodTool(character) then
		return
	end
	local tool = Instance.new("Tool")
	tool:AddTag(Shared.TOOL_TAG)
	tool:SetAttribute("HotbarPin", 1) -- Satchel keeps this tool in hotbar slot 1
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ManualActivationOnly = true

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.2, 0.2, 0.2)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.Parent = tool

	Local.LabelTool(tool, character:GetAttribute("Rod") or RodsConfig.Default)
	tool.Parent = backpack
end

function Local.SetHeld(character: Model, hold: boolean)
	if (character:GetAttribute(Shared.HELD_ATTR) == true) ~= hold then
		character:SetAttribute(Shared.HELD_ATTR, hold or nil)
		Local.Refresh(character)
	end
end

function Local.OnHold(player: Player, hold: any)
	if typeof(hold) ~= "boolean" then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or (hold and humanoid.Health <= 0) then
		return
	end
	Local.SetHeld(character, hold)
end

------------------------------------------------------------------------
function Local.OnCharacter(player: Player, character: Model)
	character.ChildAdded:Connect(function(child)
		if child:IsA("Tool") and child:HasTag("CatchTool") then
			Local.SetHeld(character, false)
		end
	end)
	character.ChildRemoved:Connect(function(child)
		-- A rod selection can arrive before the server finishes unequipping the catch.
		if child:IsA("Tool") and child:HasTag("CatchTool") and Local.Held(character) then
			Local.Refresh(character)
		end
	end)
	character:GetAttributeChangedSignal("Rod"):Connect(function()
		local id = character:GetAttribute("Rod") or RodsConfig.Default
		local tool = Local.RodTool(character) or Local.RodTool(player:FindFirstChildOfClass("Backpack"))
		if tool then
			Local.LabelTool(tool, id)
		end
		Local.Refresh(character)
	end)

	Local.GiveTool(player, character)
	character:WaitForChild("UpperTorso", 5)
	if character.Parent then
		Local.Refresh(character)
	end
end

function Local.OnPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		Local.OnCharacter(player, character)
	end)
	if player.Character then
		task.spawn(Local.OnCharacter, player, player.Character)
	end
end

function Shared.OnStart()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	local remote = remotes:FindFirstChild("RodHold")
	if not (remote and remote:IsA("RemoteEvent")) then
		if remote then
			remote:Destroy()
		end
		remote = Instance.new("RemoteEvent")
		remote.Name = "RodHold"
		remote.Parent = remotes
	end
	remote.OnServerEvent:Connect(Local.OnHold)

	Players.PlayerAdded:Connect(Local.OnPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(Local.OnPlayer, player)
	end
end

return Shared
