local Local = {}
local Shared = {}

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FishingCreatures = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("FishingCreatures"))

-- Lobby displays that aren't fish or whales (those have their own swim loops below) idle through
-- the shared creature rig (FishingCreatures:Pose): heads, tails, wings, claws and tentacles sway
-- on their Joint/Swing attributes, legs stand still, and the whole animal breathes / bobs gently.
-- Only displays on screen and within RIG_FAR are posed; past RIG_HALF they update every other frame.
local RIG_FAR = 220
local RIG_HALF = 110
local RIG_VIS_EVERY = 0.4 -- seconds between on-screen checks
local RIG_BOB_WALK = 0.12 -- studs a standing animal rises and falls as it breathes
local RIG_BOB_FLOAT = 0.45 -- studs a swimmer / flier bobs
local RIG_BOB_PERIOD = 3.2 -- seconds per breath / bob
local RIG_TEMPO_SIZE = 6 -- bigger than this (studs) sways slower, as plot pets do
local RIG_TEMPO_MIN = 0.45

type Rig = {
	model: Model,
	creature: any,
	pivot: CFrame,
	centre: Vector3,
	radius: number,
	bob: number,
	walker: boolean,
	phase: number,
	visible: boolean,
	distance: number,
}
local rigs: { Rig } = {}
local rigLoop: RBXScriptConnection? = nil

type FlukeTuning = {
	tailPeriod: number,
	tailSwing: number,
	flukeSwing: number,
	flukeLag: number,
	finSwing: number,
	finPeriod: number,
}

local FLUKE: { [string]: FlukeTuning } = {
	Dolphin = {
		tailPeriod = 1.1,
		tailSwing = 8,
		flukeSwing = 14,
		flukeLag = 0.9,
		finSwing = 7,
		finPeriod = 1.8,
	},
	Orca = {
		tailPeriod = 1.6,
		tailSwing = 6,
		flukeSwing = 11,
		flukeLag = 0.9,
		finSwing = 6,
		finPeriod = 2.4,
	},
}

local started: { [Model]: boolean } = {}

function Local.NumberAttribute(instance: Instance, name: string, default: number): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

function Local.Around(joint: CFrame, rotation: CFrame): CFrame
	return joint * rotation * joint:Inverse()
end

function Local.BindReef(model: Model)
	local STOCK_SWING = 12
	local TAILFIN_SWING = 22
	local TAIL_LAG = 1.1
	local BODY_SWAY = 3
	local PEC_SWING = 25
	local rad, sin, TAU = math.rad, math.sin, math.pi * 2

	local pivot0 = model:GetPivot()
	local center = pivot0.Position
	local rotation = pivot0.Rotation
	local parts, rests, groupOf = {}, {}, {}

	local function add(groupModel: Instance, group: string)
		for _, descendant in groupModel:GetDescendants() do
			if descendant:IsA("BasePart") then
				table.insert(parts, descendant)
				table.insert(rests, pivot0:ToObjectSpace(descendant.CFrame))
				table.insert(groupOf, group)
			end
		end
	end

	local scale = model:GetScale()
	local function joint(name: string): (Model, CFrame, number)
		local groupModel = model:WaitForChild(name) :: Model
		local raw = groupModel:GetAttribute("Joint")
		local jointCf = if typeof(raw) == "CFrame"
			then CFrame.new(raw.Position * scale) * raw.Rotation
			else CFrame.identity
		return groupModel, jointCf, Local.NumberAttribute(groupModel, "Side", 1)
	end

	local body = model:WaitForChild("Body")
	local stockModel, stockJoint = joint("TailStock")
	local finModel, finJoint = joint("TailFin")
	local pecLeftModel, pecLeftJoint, pecLeftSide = joint("PectoralFinL")
	local pecRightModel, pecRightJoint, pecRightSide = joint("PectoralFinR")
	add(body, "body")
	add(stockModel, "stock")
	add(finModel, "fin")
	add(pecLeftModel, "pecL")
	add(pecRightModel, "pecR")

	local tailPeriod = Local.NumberAttribute(model, "TailPeriod", 0.8)
	local phase = Local.NumberAttribute(model, "Phase", 0)
	local cframes = table.create(#parts)
	local tailWeight = TAU / tailPeriod
	local pecWeight = TAU / (tailPeriod * 1.6)
	local phase0 = phase * TAU

	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		if not model.Parent then
			connection:Disconnect()
			return
		end

		local now = workspace:GetServerTimeNow()
		local beat = tailWeight * now + phase0
		local sway = rad(BODY_SWAY) * sin(beat + math.pi)
		local base = CFrame.new(center) * CFrame.Angles(0, sway, 0) * rotation
		local stockSpin = Local.Around(stockJoint, CFrame.Angles(0, rad(STOCK_SWING) * sin(beat), 0))
		local finSpin = stockSpin * Local.Around(finJoint, CFrame.Angles(0, rad(TAILFIN_SWING) * sin(beat - TAIL_LAG), 0))
		local pecAngle = rad(PEC_SWING) * (0.5 + 0.5 * sin(pecWeight * now + phase0))
		local transforms = {
			body = base,
			stock = base * stockSpin,
			fin = base * finSpin,
			pecL = base * Local.Around(pecLeftJoint, CFrame.Angles(0, pecAngle * pecLeftSide, 0)),
			pecR = base * Local.Around(pecRightJoint, CFrame.Angles(0, pecAngle * pecRightSide, 0)),
		}
		for index = 1, #parts do
			cframes[index] = transforms[groupOf[index]] * rests[index]
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

function Local.BindFluke(model: Model)
	local tuning = FLUKE[model.Name] or FLUKE.Dolphin
	local rad, sin, TAU = math.rad, math.sin, math.pi * 2
	local pivot0 = model:GetPivot()
	local center = pivot0.Position
	local rotation = pivot0.Rotation
	local parts, rests, groupOf = {}, {}, {}

	local function add(groupModel: Instance, group: string)
		for _, descendant in groupModel:GetDescendants() do
			if descendant:IsA("BasePart") then
				table.insert(parts, descendant)
				table.insert(rests, pivot0:ToObjectSpace(descendant.CFrame))
				table.insert(groupOf, group)
			end
		end
	end

	local scale = model:GetScale()
	local function joint(name: string): (Model, CFrame, number)
		local groupModel = model:WaitForChild(name) :: Model
		local jointCf = groupModel:GetAttribute("Joint")
		if typeof(jointCf) == "CFrame" then
			jointCf = CFrame.new(jointCf.Position * scale) * jointCf.Rotation
		else
			jointCf = CFrame.identity
		end
		return groupModel, jointCf, Local.NumberAttribute(groupModel, "Side", 1)
	end

	local body = model:WaitForChild("Body")
	local tailModel, tailJoint = joint("TailStock")
	local flukeModel, flukeJoint = joint("Fluke")
	local finLeftModel, finLeftJoint, finLeftSide = joint("PectoralFinL")
	local finRightModel, finRightJoint, finRightSide = joint("PectoralFinR")
	add(body, "body")
	add(tailModel, "tail")
	add(flukeModel, "fluke")
	add(finLeftModel, "finL")
	add(finRightModel, "finR")

	local cframes = table.create(#parts)
	local tailWeight = TAU / tuning.tailPeriod
	local finWeight = TAU / tuning.finPeriod

	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		if not model.Parent then
			connection:Disconnect()
			return
		end

		local now = workspace:GetServerTimeNow()
		local base = CFrame.new(center) * rotation
		local tailSpin = Local.Around(tailJoint, CFrame.Angles(0, 0, rad(tuning.tailSwing) * sin(tailWeight * now)))
		local flukeSpin = tailSpin
			* Local.Around(flukeJoint, CFrame.Angles(0, 0, rad(tuning.flukeSwing) * sin(tailWeight * now - tuning.flukeLag)))
		local finAngle = rad(tuning.finSwing) * sin(finWeight * now + 0.6)
		local transforms = {
			body = base,
			tail = base * tailSpin,
			fluke = base * flukeSpin,
			finL = base * Local.Around(finLeftJoint, CFrame.Angles(finAngle * finLeftSide, 0, 0)),
			finR = base * Local.Around(finRightJoint, CFrame.Angles(finAngle * finRightSide, 0, 0)),
		}
		for index = 1, #parts do
			cframes[index] = transforms[groupOf[index]] * rests[index]
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

function Local.BindGuardian(model: Model)
	local TAU = math.pi * 2
	local BEAT = 3.0
	local SWAY = 0.8
	local BREATH = 0.35
	local GLOW_DIP = 0.3
	local UPPER = { Body = true, Head = true, Crest = true, ArmL = true, ArmR = true, Trident = true, BackFin = true }

	local pivot0 = model:GetPivot()
	local scale = model:GetScale()
	local parts, rests, groupOf, glow = {}, {}, {}, {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(parts, descendant)
			table.insert(rests, pivot0:ToObjectSpace(descendant.CFrame))
			table.insert(groupOf, descendant.Parent.Name)
			if descendant.Material == Enum.Material.Neon then
				table.insert(glow, { part = descendant, base = descendant.Transparency })
			end
		end
	end

	local swings = {}
	for _, child in model:GetChildren() do
		local axis, follow = child:GetAttribute("SwingAxis"), child:GetAttribute("Follow")
		if child:IsA("Model") and (typeof(axis) == "Vector3" or typeof(follow) == "string") then
			local jointCf = child:GetAttribute("Joint")
			local axis2 = child:GetAttribute("SwingAxis2")
			table.insert(swings, {
				name = child.Name,
				joint = if typeof(jointCf) == "CFrame"
					then CFrame.new(jointCf.Position * scale) * jointCf.Rotation
					else CFrame.identity,
				axis = if typeof(axis) == "Vector3" and axis.Magnitude > 0 then axis.Unit else nil,
				deg = math.rad(Local.NumberAttribute(child, "SwingDegrees", 0)),
				axis2 = if typeof(axis2) == "Vector3" and axis2.Magnitude > 0 then axis2.Unit else nil,
				deg2 = math.rad(Local.NumberAttribute(child, "SwingDegrees2", 0)),
				speed = Local.NumberAttribute(child, "SwingSpeed", 1),
				phase = Local.NumberAttribute(child, "SwingPhase", 0),
				follow = if typeof(follow) == "string" then follow else nil,
			})
		end
	end
	table.sort(swings, function(a, b)
		return a.follow == nil and b.follow ~= nil
	end)

	local cframes = table.create(#parts)
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		if not model.Parent then
			connection:Disconnect()
			return
		end

		local now = workspace:GetServerTimeNow()
		local beat = now * TAU / BEAT
		local breathe = CFrame.new(0, math.sin(beat * 0.5) * BREATH * scale, 0)
		local swung = {}
		for _, swing in swings do
			local angle = beat * swing.speed + swing.phase
			local spin = CFrame.identity
			if swing.axis then
				spin = CFrame.fromAxisAngle(swing.axis, swing.deg * SWAY * math.sin(angle))
			end
			if swing.axis2 then
				spin = spin * CFrame.fromAxisAngle(swing.axis2, swing.deg2 * SWAY * math.cos(angle * 0.83))
			end
			local transform = Local.Around(swing.joint, spin)
			if swing.follow and swung[swing.follow] then
				transform = swung[swing.follow] * transform
			end
			swung[swing.name] = transform
		end

		for index, _part in parts do
			local group = groupOf[index]
			local transform = swung[group] or CFrame.identity
			if UPPER[group] then
				transform = breathe * transform
			end
			cframes[index] = pivot0 * transform * rests[index]
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)

		local pulse = 0.5 + 0.5 * math.sin(now * 2.4)
		for _, item in glow do
			item.part.Transparency = math.clamp(item.base + GLOW_DIP * (1 - pulse), 0, 1)
		end
	end)
end

function Local.WantsRig(model: Model): boolean
	return FishingCreatures.StageOf(model.Name) ~= nil
end

local STILL_LEGS = { stride = 0, swing = 0, lift = 0 }

function Local.PoseRig(rig: Rig, now: number)
	local t = now * math.pi * 2 / RIG_BOB_PERIOD + rig.phase
	local rise = math.sin(t) * rig.bob
	-- Swimmers and fliers also pitch a little with the bob.
	local tilt = if rig.walker then CFrame.identity else CFrame.Angles(0, 0, math.rad(1.5) * math.cos(t))
	rig.creature:Pose(rig.pivot * CFrame.new(0, rise, 0) * tilt, 0, if rig.walker then STILL_LEGS else nil)
end

function Local.RigLoop()
	local nextCheck, frame = 0, 0
	rigLoop = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		frame += 1
		if now >= nextCheck then
			nextCheck = now + RIG_VIS_EVERY
			local eye = camera.CFrame.Position
			for index = #rigs, 1, -1 do
				local rig = rigs[index]
				if not rig.model.Parent then
					table.remove(rigs, index)
					continue
				end
				rig.distance = (rig.centre - eye).Magnitude
				local _, onScreen = camera:WorldToViewportPoint(rig.centre)
				-- Big animals can be on screen with their middle just off it.
				local near = rig.distance < rig.radius * 1.5
				rig.visible = rig.distance <= RIG_FAR and (onScreen or near)
			end
		end
		local serverNow = workspace:GetServerTimeNow()
		for _, rig in rigs do
			if not rig.visible then
				rig.creature.lastTime = now -- don't bank the time while out of view
			elseif rig.distance <= RIG_HALF or frame % 2 == 0 then
				Local.PoseRig(rig, serverNow)
			end
		end
	end)
end

function Local.BindRig(model: Model)
	local creature = FishingCreatures.Wrap(model, model.Name)
	if #creature.parts == 0 then
		return
	end
	local boxCf, size = model:GetBoundingBox()
	local biggest = math.max(size.X, size.Y, size.Z)
	creature.tempo = math.clamp((RIG_TEMPO_SIZE / math.max(biggest, 1e-3)) ^ 0.4, RIG_TEMPO_MIN, 1)
	local walker = #creature.legs > 0
	table.insert(rigs, {
		model = model,
		creature = creature,
		pivot = model:GetPivot(),
		centre = boxCf.Position,
		radius = size.Magnitude * 0.5,
		bob = if walker then RIG_BOB_WALK else RIG_BOB_FLOAT,
		walker = walker,
		phase = Local.NumberAttribute(model, "Phase", math.random()) * math.pi * 2,
		visible = false,
		distance = math.huge,
	})
	if not rigLoop then
		Local.RigLoop()
	end
end

function Local.Start(model: Model)
	if started[model] or not model:IsA("Model") then
		return
	end
	started[model] = true
	task.spawn(function()
		local body = model:WaitForChild("Body", 8)
		if not body or not model.Parent then
			started[model] = nil
			return
		end
		if model.Name == "AtlanteanGuardian" then
			Local.BindGuardian(model)
		elseif model:FindFirstChild("Fluke") then
			Local.BindFluke(model)
		elseif model:FindFirstChild("TailStock")
			and model:FindFirstChild("TailFin")
			and model:FindFirstChild("PectoralFinL")
			and model:FindFirstChild("PectoralFinR")
		then
			Local.BindReef(model)
		elseif Local.WantsRig(model) then
			Local.BindRig(model)
		else
			started[model] = nil
		end
	end)
end

function Shared.OnStart()
	local world = workspace:WaitForChild("World")
	-- The creature gallery was moved to ServerStorage (2026-11-30); animate it only if present.
	for _, name in { "Fish", "OldFish" } do
		local folder = world:FindFirstChild(name)
		if not folder then
			continue
		end
		for _, child in folder:GetChildren() do
			Local.Start(child)
		end
		folder.ChildAdded:Connect(function(child)
			Local.Start(child)
		end)
	end
end

return Shared
