--[[
	CastHiding (client)
	Players can't see each other while casting, from either side:
		- while WE are casting, every other player is hidden on this client;
		- while ANOTHER player is casting, they are hidden on this client.

	"Casting" is a replicated Player attribute the server sets while a player is planted on a
	fishing zone with the power meter up (FishingServer "Plant") and from the throw until their
	cinematic is over ("Done"), or until their character goes. Our own meter and cast also set the
	local-only "PlantedHere" / "CastingHere" attributes (FishingClient), so others vanish at once,
	without waiting on the server.

	Hiding is local only: parts and decals made invisible (LocalTransparencyModifier), collisions
	off (casters share the zone's cast stand, so they'd shove each other), and billboards
	(overhead title), highlights and effects switched off. Everything goes back as it was.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")

local player = Players.LocalPlayer

type Hidden = {
	enabled: { [Instance]: boolean }, -- Enabled before hiding (billboards, effects ...)
	collide: { [BasePart]: boolean }, -- CanCollide before hiding
	added: RBXScriptConnection,
}

local hidden: { [Model]: Hidden } = {}

local function hasEnabled(inst: Instance): boolean
	return inst:IsA("Highlight")
		or inst:IsA("BillboardGui")
		or inst:IsA("SurfaceGui")
		or inst:IsA("ParticleEmitter")
		or inst:IsA("Trail")
		or inst:IsA("Beam")
		or inst:IsA("Light")
end

function Local.IsCasting(who: Player): boolean
	if who:GetAttribute("Casting") == true then
		return true
	end
	return who == player and (player:GetAttribute("CastingHere") == true or player:GetAttribute("PlantedHere") == true)
end

function Local.HideOne(inst: Instance, state: Hidden)
	if inst:IsA("BasePart") then
		inst.LocalTransparencyModifier = 1
		if state.collide[inst] == nil then
			state.collide[inst] = inst.CanCollide
		end
		inst.CanCollide = false
	elseif inst:IsA("Decal") then
		inst.LocalTransparencyModifier = 1
	elseif hasEnabled(inst) then
		local target = inst :: any
		if state.enabled[inst] == nil then
			state.enabled[inst] = target.Enabled
		end
		target.Enabled = false
	end
end

function Local.Hide(character: Model)
	if hidden[character] then
		return
	end
	local state: Hidden = { enabled = {}, collide = {}, added = nil :: any }
	state.added = character.DescendantAdded:Connect(function(inst)
		Local.HideOne(inst, state)
	end)
	hidden[character] = state
	for _, inst in character:GetDescendants() do
		Local.HideOne(inst, state)
	end
end

function Local.Show(character: Model)
	local state = hidden[character]
	if not state then
		return
	end
	hidden[character] = nil
	state.added:Disconnect()
	for _, inst in character:GetDescendants() do
		if inst:IsA("BasePart") or inst:IsA("Decal") then
			(inst :: any).LocalTransparencyModifier = 0
		end
	end
	for part, collide in state.collide do
		if part.Parent then
			part.CanCollide = collide
		end
	end
	for inst, enabled in state.enabled do
		if inst.Parent then
			(inst :: any).Enabled = enabled
		end
	end
end

function Local.Refresh()
	local weCast = Local.IsCasting(player)
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if other ~= player and character then
			if weCast or Local.IsCasting(other) then
				Local.Hide(character)
			else
				Local.Show(character)
			end
		end
	end
	-- Characters that went away (respawn / leaving).
	for character, state in hidden do
		if not character.Parent then
			state.added:Disconnect()
			hidden[character] = nil
		end
	end
end

function Local.Watch(who: Player)
	who:GetAttributeChangedSignal("Casting"):Connect(Local.Refresh)
	who.CharacterAdded:Connect(function()
		task.defer(Local.Refresh)
	end)
end

function Shared.OnStart()
	player:GetAttributeChangedSignal("CastingHere"):Connect(Local.Refresh)
	player:GetAttributeChangedSignal("PlantedHere"):Connect(Local.Refresh)
	Players.PlayerAdded:Connect(Local.Watch)
	Players.PlayerRemoving:Connect(function()
		task.defer(Local.Refresh)
	end)
	for _, who in Players:GetPlayers() do
		Local.Watch(who)
	end
	Local.Refresh()
end

return Shared
