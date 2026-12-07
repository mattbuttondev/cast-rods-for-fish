--[[
	RodHook config (shared)
	Lobby horseplay: holding the rod (hotbar slot 1), click / tap another player in the lobby to
	hook them. A line snaps from your rod tip to them, they're yanked toward you and fall over,
	then get up. After getting up they can't be hooked again for ImmuneTime seconds.

	Services/RodHook validates and broadcasts; Controllers/RodHook aims, draws the line and runs
	the fall on the hooked player's own client (it owns their character's physics).
]]

local RodHook = {}

RodHook.Range = 40 -- studs between the two players' roots
RodHook.AimPixels = 90 -- how close to the click a player's body must be on screen
RodHook.Cooldown = 1 -- seconds between hooks by the same player
RodHook.FallTime = 1.8 -- seconds lying down before getting up
RodHook.ImmuneTime = 5 -- seconds after getting up before they can be hooked again
RodHook.LineTime = 0.7 -- seconds the line stays visible (from when it reaches them)
RodHook.WhipSnap = 0.2 -- seconds into the rod whip when it snaps forward and the line flies
RodHook.LineTravel = 0.14 -- seconds the bobber takes to fly out to the target (then they fall)
RodHook.PullSpeed = 22 -- studs/s the hooked player is yanked toward the hooker
RodHook.PopSpeed = 14 -- studs/s upward kick so they leave the ground
RodHook.TipSpeed = 5 -- rad/s they tip over at

-- Character attributes (replicated, set by the server)
RodHook.HOOKED_ATTR = "RodHooked" -- true while down
RodHook.IMMUNE_ATTR = "RodHookImmuneUntil" -- workspace:GetServerTimeNow() when they can be hooked again
RodHook.FORCEFIELD_NAME = "RodHookForceField" -- shown on the character through the cooldown

-- Lobby footprint = the biggest part of Workspace.World.Lobby.Ground, with some height above it.
local HEIGHT = 40
local MARGIN = 2
local floor: BasePart? = nil

local function lobbyFloor(): BasePart?
	if floor and floor.Parent then
		return floor
	end
	local world = workspace:FindFirstChild("World")
	local lobby = world and world:FindFirstChild("Lobby")
	local ground = lobby and lobby:FindFirstChild("Ground")
	if not ground then
		return nil
	end
	local best, bestArea = nil, 0
	for _, part in ground:GetDescendants() do
		if part:IsA("BasePart") then
			local area = part.Size.X * part.Size.Z
			if area > bestArea then
				best, bestArea = part, area
			end
		end
	end
	floor = best
	return best
end

function RodHook.InLobby(position: Vector3): boolean
	local part = lobbyFloor()
	if not part then
		return false
	end
	local p = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	return math.abs(p.X) <= half.X + MARGIN
		and math.abs(p.Z) <= half.Z + MARGIN
		and p.Y >= -half.Y - MARGIN
		and p.Y <= half.Y + HEIGHT
end

function RodHook.Immune(character: Model): boolean
	if character:GetAttribute(RodHook.HOOKED_ATTR) == true then
		return true
	end
	local untilTime = character:GetAttribute(RodHook.IMMUNE_ATTR)
	return typeof(untilTime) == "number" and workspace:GetServerTimeNow() < untilTime
end

return RodHook
