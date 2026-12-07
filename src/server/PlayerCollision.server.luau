local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Admin = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Admin"))
local CHARACTER_GROUP = "PlayerCharacters"
local NOCLIP_GROUP = "AdminNoclip"
local ENABLED_ATTRIBUTE = "AdminNoclipEnabled"

for _, groupName in { CHARACTER_GROUP, NOCLIP_GROUP } do
	if not PhysicsService:IsCollisionGroupRegistered(groupName) then
		PhysicsService:RegisterCollisionGroup(groupName)
	end
end
PhysicsService:CollisionGroupSetCollidable(CHARACTER_GROUP, CHARACTER_GROUP, false)

local function makeNoclipNonCollidable()
	for _, group in PhysicsService:GetRegisteredCollisionGroups() do
		PhysicsService:CollisionGroupSetCollidable(NOCLIP_GROUP, group.name, false)
	end
end
makeNoclipNonCollidable()

local noclipRemote = Instance.new("RemoteEvent")
noclipRemote.Name = "SetAdminNoclip"
noclipRemote.OnServerEvent:Connect(function(player, character, enabled)
	if not Admin.IsAdmin(player) or typeof(enabled) ~= "boolean" then
		return
	end
	if not character or character ~= player.Character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or (character:GetAttribute(ENABLED_ATTRIBUTE) == true) == enabled then
		return
	end
	if enabled then
		makeNoclipNonCollidable()
	end
	character:SetAttribute(ENABLED_ATTRIBUTE, enabled)
end)
noclipRemote.Parent = ReplicatedStorage:WaitForChild("Remotes")

local function setupCharacter(player, character)
	local originalGroups = {}
	local isAdmin = Admin.IsAdmin(player)
	local activeGroup = CHARACTER_GROUP

	local function assignPart(instance)
		if instance:IsA("BasePart") and instance:IsDescendantOf(character) then
			if originalGroups[instance] == nil then
				originalGroups[instance] = instance.CollisionGroup
			end
			instance.CollisionGroup = activeGroup
		end
	end

	character.DescendantAdded:Connect(assignPart)
	character.DescendantRemoving:Connect(function(instance)
		local originalGroup = originalGroups[instance]
		if originalGroup then
			originalGroups[instance] = nil
			-- Dropped tools and other parts leaving the avatar regain their original group.
			if instance.CollisionGroup == CHARACTER_GROUP or instance.CollisionGroup == NOCLIP_GROUP then
				instance.CollisionGroup = originalGroup
			end
		end
	end)

	if isAdmin then
		character:SetAttribute(ENABLED_ATTRIBUTE, false)
		character:GetAttributeChangedSignal(ENABLED_ATTRIBUTE):Connect(function()
			activeGroup = if character:GetAttribute(ENABLED_ATTRIBUTE) then NOCLIP_GROUP else CHARACTER_GROUP
			for part in originalGroups do
				assignPart(part)
			end
		end)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid then
			humanoid.Died:Connect(function()
				character:SetAttribute(ENABLED_ATTRIBUTE, false)
			end)
		end
	end

	for _, instance in character:GetDescendants() do
		assignPart(instance)
	end
end

local function setupPlayer(player)
	player.CharacterAdded:Connect(function(character)
		setupCharacter(player, character)
	end)
	if player.Character then
		setupCharacter(player, player.Character)
	end
end

Players.PlayerAdded:Connect(setupPlayer)
for _, player in Players:GetPlayers() do
	setupPlayer(player)
end