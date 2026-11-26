--[[
	FishingZones
	Shared (client + server) helpers for fishing zones.

	A fishing zone is any BasePart tagged "FishingZone". Optional attributes on the part:
		CastDirection (Vector3)  world direction toward the water, default (-1, 0, 0)
		CastDistance  (number)   how far out the bobber lands, default 22 studs.
		                         getCastTarget can take a distance instead, for the picker.
		WaterLevel    (number)   water surface height to use if the water there isn't loaded
		                         (StreamingEnabled) and can't be found by raycast
]]

local CollectionService = game:GetService("CollectionService")

local Local = {}
local Shared = {}

Shared.TAG = "FishingZone"

Local.DefaultDirection = Vector3.new(-1, 0, 0)
Local.DefaultDistance = 22
Local.EndMargin = 8 -- keep the bobber this far from the ends of the zone (away from the banks)
Local.EdgeInset = 2 -- stand this far back from the water lip, still on the zone

function Local.CastDirection(zone: BasePart): Vector3
	local raw = zone:GetAttribute("CastDirection")
	if typeof(raw) == "Vector3" then
		local flat = Vector3.new(raw.X, 0, raw.Z)
		if flat.Magnitude >= 1e-3 then
			return flat.Unit
		end
	end
	return Local.DefaultDirection
end

-- Returns the zone part the given root position is standing on, or nil.
-- `margin` loosens the check (the server uses this to allow for latency).
function Shared.GetZoneAt(position: Vector3, margin: number?): BasePart?
	local pad = margin or 0
	for _, zone in CollectionService:GetTagged(Shared.TAG) do
		if zone:IsA("BasePart") and zone:IsDescendantOf(workspace) then
			local localPos = zone.CFrame:PointToObjectSpace(position)
			local half = zone.Size / 2
			if math.abs(localPos.X) <= half.X + pad
				and math.abs(localPos.Z) <= half.Z + pad
				and localPos.Y >= half.Y - 1
				and localPos.Y <= half.Y + 8 + pad
			then
				return zone
			end
		end
	end
	return nil
end

-- Where a cast starts: the middle of the zone, on the edge that faces the water.
-- `hip` is how far the root sits above the surface (HipHeight + half the root's height).
-- The CFrame is at the root and looks toward the water.
function Shared.GetCastStand(zone: BasePart, hip: number): CFrame
	local dir = Local.CastDirection(zone)

	local localDir = zone.CFrame:VectorToObjectSpace(dir)
	local half = zone.Size / 2
	local x, z = 0, 0
	if math.abs(localDir.X) >= math.abs(localDir.Z) then
		local sign = if localDir.X >= 0 then 1 else -1
		x = sign * math.max(half.X - Local.EdgeInset, 0)
	else
		local sign = if localDir.Z >= 0 then 1 else -1
		z = sign * math.max(half.Z - Local.EdgeInset, 0)
	end
	local surface = zone.CFrame:PointToWorldSpace(Vector3.new(x, half.Y, z))
	local stand = surface + zone.CFrame.UpVector * hip
	return CFrame.lookAt(stand, stand + dir)
end

-- Works out where the bobber should land on the water when casting from `rootPosition`.
function Shared.GetCastTarget(zone: BasePart, rootPosition: Vector3, ignore: { Instance }?, distanceOverride: number?): Vector3
	local dir = Local.CastDirection(zone)
	local distance: number
	if typeof(distanceOverride) == "number" then
		distance = distanceOverride
	else
		local attribute = zone:GetAttribute("CastDistance")
		distance = if typeof(attribute) == "number" then attribute else Local.DefaultDistance
	end

	-- Clamp along the zone's long side so casts from the very ends don't land on a bank.
	local localTarget = zone.CFrame:PointToObjectSpace(rootPosition + dir * distance)
	local half = zone.Size / 2
	if zone.Size.Z >= zone.Size.X then
		local limit = math.max(half.Z - Local.EndMargin, 0)
		localTarget = Vector3.new(localTarget.X, localTarget.Y, math.clamp(localTarget.Z, -limit, limit))
	else
		local limit = math.max(half.X - Local.EndMargin, 0)
		localTarget = Vector3.new(math.clamp(localTarget.X, -limit, limit), localTarget.Y, localTarget.Z)
	end
	local target = zone.CFrame:PointToWorldSpace(localTarget)

	-- Find the water surface. Water parts aren't queryable, so the ray hits the riverbed;
	-- if that riverbed has a sibling part named "Water", float on top of it instead.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or {}
	local origin = Vector3.new(target.X, rootPosition.Y + 40, target.Z)
	local result = workspace:Raycast(origin, Vector3.new(0, -120, 0), params)

	local waterLevel = zone:GetAttribute("WaterLevel")
	local surfaceY = if typeof(waterLevel) == "number" then waterLevel else rootPosition.Y - 5
	if result then
		surfaceY = result.Position.Y
		local water = result.Instance.Parent and result.Instance.Parent:FindFirstChild("Water")
		if water and water:IsA("BasePart") and water ~= result.Instance then
			surfaceY = math.max(surfaceY, water.Position.Y + water.Size.Y / 2)
		end
	end

	return Vector3.new(target.X, surfaceY, target.Z)
end

return Shared
