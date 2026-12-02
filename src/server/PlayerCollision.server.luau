local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")

local CHARACTER_GROUP = "PlayerCharacters"

if not PhysicsService:IsCollisionGroupRegistered(CHARACTER_GROUP) then
	PhysicsService:RegisterCollisionGroup(CHARACTER_GROUP)
end
PhysicsService:CollisionGroupSetCollidable(CHARACTER_GROUP, CHARACTER_GROUP, false)

local function setupCharacter(character)
	local originalGroups = {}

	local function assignPart(instance)
		if instance:IsA("BasePart") and instance:IsDescendantOf(character) then
			if originalGroups[instance] == nil then
				originalGroups[instance] = instance.CollisionGroup
			end
			instance.CollisionGroup = CHARACTER_GROUP
		end
	end

	character.DescendantAdded:Connect(assignPart)
	character.DescendantRemoving:Connect(function(instance)
		local originalGroup = originalGroups[instance]
		if originalGroup then
			originalGroups[instance] = nil
			-- A part that leaves an avatar (such as a dropped tool) uses its old group.
			if instance.CollisionGroup == CHARACTER_GROUP then
				instance.CollisionGroup = originalGroup
			end
		end
	end)

	for _, instance in character:GetDescendants() do
		assignPart(instance)
	end
end

local function setupPlayer(player)
	player.CharacterAdded:Connect(setupCharacter)
	if player.Character then
		setupCharacter(player.Character)
	end
end

Players.PlayerAdded:Connect(setupPlayer)
for _, player in Players:GetPlayers() do
	setupPlayer(player)
end
