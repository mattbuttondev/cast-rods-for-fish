--[[
	TrainingPadSpots
	Shared (client + server) geometry for training zone pads.

	A pad is a BasePart tagged "TrainingPad": each TrainingZone's (invisible) TrainingStand on
	its deck. Stepping inside your own zone's dashed floor border puts you in the middle of the
	pad, facing the zone's pond, where you cast into the pond on a loop (see the TrainingPads
	controller and service). Jumping off puts you back on the plot's walkway (GetExit).
]]

local CollectionService = game:GetService("CollectionService")

local Local = {}
local Shared = {}

Shared.TAG = "TrainingPad"

-- The trigger area is the whole zone out to its dashed floor border: the terrace footprint plus
-- this much (the outline sits 0.6 out and is 0.22 wide).
Local.Border = 0.71
-- Extra slack callers can add on top (the server allows for lag; step-off checks use more).
Local.DefaultMargin = 0

-- Area the pad's zone covers: a floor-level frame at the zone's centre and its half size.
function Local.Area(pad: BasePart): (CFrame, number, number)
	local zone = pad.Parent
	local foundation = zone and zone:FindFirstChild("Foundation")
	local terrace = foundation and foundation:FindFirstChild("LowerTerrace")
	if terrace and terrace:IsA("BasePart") then
		local floor = terrace.CFrame * CFrame.new(0, -terrace.Size.Y / 2, 0)
		return floor, terrace.Size.X / 2 + Local.Border, terrace.Size.Z / 2 + Local.Border
	end
	return pad.CFrame, pad.Size.X / 2 + 1, pad.Size.Z / 2 + 1
end

function Local.Water(pad: BasePart): BasePart?
	local zone = pad.Parent
	local pond = zone and zone:FindFirstChild("Pond")
	local water = pond and pond:FindFirstChild("Water")
	return if water and water:IsA("BasePart") then water else nil
end

-- Where the bobber lands: the middle of the zone's pond, on the surface.
function Shared.GetTarget(pad: BasePart): Vector3
	local water = Local.Water(pad)
	if water then
		local top = water.Position.Y + water.Size.Y / 2
		return Vector3.new(water.Position.X, top, water.Position.Z)
	end
	return pad.Position + pad.CFrame.LookVector * 6
end

-- Root CFrame for someone on the pad: centred on it, facing the pond.
-- `hip` is how far the root sits above the surface (HipHeight + half the root's height).
function Shared.GetStand(pad: BasePart, hip: number): CFrame
	local top = pad.Position + pad.CFrame.UpVector * (pad.Size.Y / 2)
	local stand = top + Vector3.yAxis * hip
	local target = Shared.GetTarget(pad)
	local flat = Vector3.new(target.X - stand.X, 0, target.Z - stand.Z)
	local direction = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	return CFrame.lookAt(stand, stand + direction)
end

-- Inside the zone's dashed border? `margin` widens the area (and the height band, for the
-- server's laggy view of a jump).
function Shared.IsOn(pad: BasePart, position: Vector3, margin: number?): boolean
	local slack = margin or Local.DefaultMargin
	local frame, halfX, halfZ = Local.Area(pad)
	local localPos = frame:PointToObjectSpace(position)
	return math.abs(localPos.X) <= halfX + slack
		and math.abs(localPos.Z) <= halfZ + slack
		and localPos.Y >= -1 - slack
		and localPos.Y <= 9 + slack * 3
end

-- Where to put someone who jumps off: on the plot's grey walkway beside the zone, just
-- outside the dashed border, keeping their facing. Nil if the walkway isn't loaded.
function Shared.GetExit(pad: BasePart, hip: number, look: Vector3): CFrame?
	local plots = workspace:FindFirstChild("World")
	plots = plots and plots:FindFirstChild("Lobby")
	plots = plots and plots:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	local frame = Local.Area(pad)
	local centre = frame.Position
	local stub, best = nil, math.huge
	for _, child in plots:GetChildren() do
		if child:IsA("BasePart") and child.Name == "Base" then
			local d = math.abs(child.Position.Z - centre.Z)
			if d < best then
				stub, best = child, d
			end
		end
	end
	if not stub then
		return nil
	end
	local half = stub.Size / 2
	local x = math.clamp(centre.X, stub.Position.X - half.X + 1.5, stub.Position.X + half.X - 1.5)
	local side = if centre.Z >= stub.Position.Z then 1 else -1
	local z = stub.Position.Z + side * (half.Z - 2)
	local spot = Vector3.new(x, stub.Position.Y + half.Y + hip, z)
	local flat = Vector3.new(look.X, 0, look.Z)
	local direction = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(-1, 0, 0)
	return CFrame.lookAt(spot, spot + direction)
end

-- Pads are keyed by their plot: the zone model itself is swapped when its tier changes.
function Shared.GetKey(pad: BasePart): Instance?
	local zone = pad.Parent
	return zone and zone.Parent
end

-- Only the plot's owner can train on its pad.
function Shared.IsOwner(pad: BasePart, userId: number): boolean
	local plot = Shared.GetKey(pad)
	return plot ~= nil and plot:GetAttribute("OwnerUserId") == userId
end

-- The pad the given root position is standing on, or nil. With `userId`, only that
-- player's own pad counts.
function Shared.GetPadAt(position: Vector3, margin: number?, userId: number?): BasePart?
	for _, pad in CollectionService:GetTagged(Shared.TAG) do
		if
			pad:IsA("BasePart")
			and pad:IsDescendantOf(workspace)
			and Shared.IsOn(pad, position, margin)
			and (userId == nil or Shared.IsOwner(pad, userId))
		then
			return pad
		end
	end
	return nil
end

return Shared
