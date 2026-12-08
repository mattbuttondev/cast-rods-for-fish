local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Motion = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("DecorationMotion"))

local TRACK = { east = -3125, west = -3330, z = -236, radius = 26, speed = 28 }
local STRAIGHT = TRACK.east - TRACK.west
local TURN = math.pi * TRACK.radius
local LOOP = 2 * (STRAIGHT + TURN)
local ROBOT_SPEED, ROBOT_TURN, ROBOT_WAIT = 4, 0.8, 1.2

-- Cars follow two straight paths connected by semicircles.
local function track(distance: number)
	local r, e, w, z = TRACK.radius, TRACK.east, TRACK.west, TRACK.z
	distance %= LOOP
	if distance < STRAIGHT then
		return Vector3.new(e - distance, 0, z - r), -Vector3.xAxis, 0
	end
	distance -= STRAIGHT
	if distance < TURN then
		local angle = distance / r
		return Vector3.new(w - r * math.sin(angle), 0, z - r * math.cos(angle)),
			Vector3.new(-math.cos(angle), 0, math.sin(angle)), 1
	end
	distance -= TURN
	if distance < STRAIGHT then
		return Vector3.new(w + distance, 0, z + r), Vector3.xAxis, 0
	end
	local angle = (distance - STRAIGHT) / r
	return Vector3.new(e + r * math.sin(angle), 0, z + r * math.cos(angle)),
		Vector3.new(math.cos(angle), 0, -math.sin(angle)), 1
end

local function createPatrol(model: Model, origin: CFrame)
	local minX, maxX = model:GetAttribute("PatrolMin"), model:GetAttribute("PatrolMax")
	local walkTime = (maxX - minX) / ROBOT_SPEED
	local legTime = walkTime + ROBOT_WAIT + ROBOT_TURN
	local phase = math.random() * 20
	return function(now: number)
		local cycle = (now + phase) % (2 * legTime)
		local forward = cycle < legTime
		local progress = cycle % legTime
		local from = if forward then minX else maxX
		local to = if forward then maxX else minX
		local yaw = if forward then -math.pi / 2 else math.pi / 2
		local x = to
		local walking = progress < walkTime
		if walking then
			x = from + (to - from) * progress / walkTime
		elseif progress >= walkTime + ROBOT_WAIT then
			local turn = (progress - walkTime - ROBOT_WAIT) / ROBOT_TURN
			yaw += math.pi * turn * turn * (3 - 2 * turn)
		end
		local step = if walking then math.sin(now * 9) else 0
		model:PivotTo(CFrame.new(x, origin.Y + math.abs(step) * 0.25, origin.Z)
			* CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, step * math.rad(4)))
	end
end

Motion.Start(script, function(model, origin)
	if model:GetAttribute("Float") then
		local bob = Motion.Bob(model, origin)
		return function(now)
			model:PivotTo(bob(now))
		end
	end
	local speed = model.Name == "Rotor" and model.Parent:GetAttribute("Spin")
	if speed then
		return function(now)
			model:PivotTo(origin * CFrame.Angles(0, (now * speed) % (2 * math.pi), 0))
		end
	end
	if model:GetAttribute("Loop") then
		local phase = (model:GetAttribute("LoopPhase") or 0) * LOOP
		local height = model:GetAttribute("LoopHeight") or 28
		local bob = math.random() * 6
		return function(now)
			local position, direction, turn = track(now * TRACK.speed + phase)
			position += Vector3.new(0, height + math.sin(now * 1.3 + bob) * 0.8, 0)
			model:PivotTo(CFrame.lookAt(position, position + direction) * CFrame.Angles(0, math.pi / 2, 0)
				* CFrame.Angles(math.rad(-14) * turn, 0, 0))
		end
	end
	if model:GetAttribute("Wander") then
		local seed = math.random() * 100
		local lastDirection = origin.LookVector
		return function(now)
			local t = now * 0.35 + seed
			local offset = Vector3.new(math.sin(t) * 14, math.sin(t * 2.3) * 2, math.sin(t * 1.7 + 1) * 9)
			local velocity = Vector3.new(math.cos(t) * 14, 0, math.cos(t * 1.7 + 1) * 9 * 1.7)
			local direction = if velocity.Magnitude > 0.1 then velocity.Unit else lastDirection
			lastDirection = lastDirection:Lerp(direction, 0.08)
			local look = Vector3.new(lastDirection.X, 0, lastDirection.Z)
			if look.Magnitude < 0.05 then
				look = Vector3.xAxis
			end
			local position = origin.Position + offset
			model:PivotTo(CFrame.lookAt(position, position + look.Unit) * CFrame.Angles(math.rad(-8), 0, 0))
		end
	end
	if model:GetAttribute("Patrol") then
		return createPatrol(model, origin)
	end
	return nil
end)
