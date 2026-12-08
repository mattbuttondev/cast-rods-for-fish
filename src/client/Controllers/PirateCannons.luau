--[[
	PirateCannons (client)
	The cannons on Pirates Paradise's banks (Workspace.World.Stages["Pirates Paradise (Stage 14)"]
	.Decorations, models named "Cannon", built by ServerStorage.DevTools.PropKit) fire every few
	seconds: muzzle flash + light, a burst of smoke, the barrel recoils, a boom plays at the muzzle
	and a cannonball arcs out and splashes into the river.

	Everything is local to this client (nothing replicates), and a cannon only fires while the
	camera is within FIRE_RANGE of it. Streaming can drop cannons out, so they are re-found every
	RESCAN_EVERY seconds.

		PirateCannons.Fire(cannon)          fire one cannon now
		PirateCannons.Sound                 { id, volume } of the boom; a nil id is silent
		PirateCannons.Nearest(position)     the closest known cannon to a point, or nil
]]

local Local = {}
local Shared = {}

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local STAGE_NAME = "Pirates Paradise (Stage 14)"
local FIRE_RANGE = 450 -- studs from the camera
local RESCAN_EVERY = 3
local INTERVAL = { 6, 11 } -- seconds between shots, per cannon
local WATER_Y = 1.35 -- top of the river surface
local GRAVITY = 60
local BALL_SPEED = { 40, 50 }
local RECOIL = 0.45 -- studs per unit of model scale
local BARREL_PARTS = { Barrel = true, Muzzle = true, Band = true, Knob = true }

-- "Cannon Fire Shot Sound Effect" (lukaian3900hm), 3.8s; user pick #5 from the audition picker,
-- volume matched by measured loudness. A nil id would be silent.
Shared.Sound = { id = "rbxassetid://72411732778781" :: string?, volume = 0.53 }

type CannonState = {
	model: Model,
	muzzle: BasePart,
	attachment: Attachment,
	smoke: ParticleEmitter,
	flame: ParticleEmitter,
	sparks: ParticleEmitter,
	light: PointLight,
	barrel: { { part: BasePart, home: CFrame } },
	scale: number,
	nextShot: number,
	firing: boolean,
}

local cannons: { [Model]: CannonState } = {}
local fxFolder: Folder? = nil

function Local.Folder(): Folder
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	local f = Instance.new("Folder")
	f.Name = "PirateCannonFx"
	f.Parent = Workspace
	fxFolder = f
	return f
end

function Local.Emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.EmissionDirection = Enum.NormalId.Right -- the muzzle part's +X is the barrel's forward
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

function Local.Setup(model: Model): CannonState?
	local muzzle = model:FindFirstChild("Muzzle")
	if not (muzzle and muzzle:IsA("BasePart")) then
		return nil
	end
	local scale = model:GetScale()
	local attachment = Instance.new("Attachment")
	attachment.Name = "CannonFx"
	attachment.Position = Vector3.new(muzzle.Size.X / 2 + 0.2, 0, 0)
	attachment.Parent = muzzle

	local smoke = Local.Emitter(attachment, {
		Name = "Smoke",
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(240, 236, 228), Color3.fromRGB(165, 162, 158)),
		LightEmission = 0.05,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.2 * scale),
			NumberSequenceKeypoint.new(0.3, 3 * scale),
			NumberSequenceKeypoint.new(1, 4.5 * scale),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.6, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(1.6, 2.8),
		Speed = NumberRange.new(6 * scale, 11 * scale),
		Drag = 3,
		SpreadAngle = Vector2.new(22, 22),
		Acceleration = Vector3.new(0, 2.5, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-40, 40),
	})
	local flame = Local.Emitter(attachment, {
		Name = "Flame",
		Texture = "rbxasset://textures/particles/fire_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 90, 30)),
		LightEmission = 1,
		Size = NumberSequence.new(1.6 * scale, 0.3 * scale),
		Transparency = NumberSequence.new(0, 1),
		Lifetime = NumberRange.new(0.12, 0.22),
		Speed = NumberRange.new(10 * scale, 16 * scale),
		SpreadAngle = Vector2.new(14, 14),
	})
	local sparks = Local.Emitter(attachment, {
		Name = "Sparks",
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(255, 200, 90)),
		LightEmission = 1,
		Size = NumberSequence.new(0.35 * scale, 0),
		Lifetime = NumberRange.new(0.3, 0.6),
		Speed = NumberRange.new(10 * scale, 20 * scale),
		SpreadAngle = Vector2.new(35, 35),
		Acceleration = Vector3.new(0, -25, 0),
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 80)
	light.Range = 18
	light.Brightness = 0
	light.Shadows = false
	light.Parent = attachment

	local barrel = {}
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and BARREL_PARTS[part.Name] then
			table.insert(barrel, { part = part, home = part.CFrame })
		end
	end

	return {
		model = model,
		muzzle = muzzle,
		attachment = attachment,
		smoke = smoke,
		flame = flame,
		sparks = sparks,
		light = light,
		barrel = barrel,
		scale = scale,
		nextShot = os.clock() + math.random() * INTERVAL[2],
		firing = false,
	}
end

function Local.Rescan()
	for model in cannons do
		if not model:IsDescendantOf(Workspace) or not model:FindFirstChild("Muzzle") then
			cannons[model] = nil
		end
	end
	local world = Workspace:FindFirstChild("World")
	local stages = world and world:FindFirstChild("Stages")
	local stage = stages and stages:FindFirstChild(STAGE_NAME)
	local deco = stage and stage:FindFirstChild("Decorations")
	if not deco then
		return
	end
	for _, model in deco:GetDescendants() do
		if model:IsA("Model") and model.Name == "Cannon" and not cannons[model] then
			local state = Local.Setup(model)
			if state then
				cannons[model] = state
			end
		end
	end
end

function Local.PlayBoom(state: CannonState)
	local info = Shared.Sound
	if not info.id then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = "CannonBoom"
	sound.SoundId = info.id
	sound.Volume = info.volume
	sound.PlaybackSpeed = 0.92 + math.random() * 0.16
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 40
	sound.RollOffMaxDistance = FIRE_RANGE
	sound.Parent = state.attachment
	sound:Play()
	Debris:AddItem(sound, 8)
end

-- barrel kicks back fast, then eases home
function Local.Recoil(state: CannonState)
	local back = -state.muzzle.CFrame.RightVector * RECOIL * state.scale
	local start = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		local k
		if t < 0.06 then
			k = t / 0.06
		elseif t < 0.7 then
			local u = (t - 0.06) / 0.64
			k = 1 - u * u * (3 - 2 * u)
		else
			k = 0
		end
		for _, entry in state.barrel do
			if entry.part.Parent then
				entry.part.CFrame = entry.home + back * k
			end
		end
		if t >= 0.7 then
			conn:Disconnect()
		end
	end)
end

function Local.Flash(state: CannonState)
	local flash = Instance.new("Part")
	flash.Name = "MuzzleFlash"
	flash.Shape = Enum.PartType.Ball
	flash.Material = Enum.Material.Neon
	flash.Color = Color3.fromRGB(255, 190, 80)
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.CastShadow = false
	flash.Size = Vector3.one * 1.2 * state.scale
	flash.CFrame = state.attachment.WorldCFrame
	flash.Parent = Local.Folder()
	local start = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - start) / 0.16
		if t >= 1 then
			conn:Disconnect()
			flash:Destroy()
			state.light.Brightness = 0
			return
		end
		flash.Size = Vector3.one * (1.2 + 2.4 * t) * state.scale
		flash.Transparency = t
		state.light.Brightness = 6 * (1 - t)
	end)
end

function Local.Splash(position: Vector3, scale: number)
	local anchor = Instance.new("Part")
	anchor.Name = "CannonSplash"
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Size = Vector3.new(1, 0.2, 1)
	anchor.CFrame = CFrame.new(position)
	anchor.Parent = Local.Folder()
	local drops = Instance.new("ParticleEmitter")
	drops.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	drops.Color = ColorSequence.new(Color3.fromRGB(235, 250, 255))
	drops.LightEmission = 0.3
	drops.Size = NumberSequence.new(0.9 * scale, 0.3 * scale)
	drops.Transparency = NumberSequence.new(0, 0.6)
	drops.Lifetime = NumberRange.new(0.6, 1)
	drops.Speed = NumberRange.new(14, 24)
	drops.SpreadAngle = Vector2.new(22, 22)
	drops.Acceleration = Vector3.new(0, -45, 0)
	drops.EmissionDirection = Enum.NormalId.Top
	drops.Rate = 0
	drops.Parent = anchor
	drops:Emit(28)
	local mist = Instance.new("ParticleEmitter")
	mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
	mist.Color = ColorSequence.new(Color3.fromRGB(230, 245, 255))
	mist.Size = NumberSequence.new(1.5 * scale, 4 * scale)
	mist.Transparency = NumberSequence.new(0.4, 1)
	mist.Lifetime = NumberRange.new(0.8, 1.4)
	mist.Speed = NumberRange.new(3, 6)
	mist.SpreadAngle = Vector2.new(60, 60)
	mist.EmissionDirection = Enum.NormalId.Top
	mist.Rate = 0
	mist.Parent = anchor
	mist:Emit(8)
	-- expanding ripple ring
	local ring = Instance.new("Part")
	ring.Name = "Ripple"
	ring.Shape = Enum.PartType.Cylinder
	ring.Color = Color3.fromRGB(235, 250, 255)
	ring.Material = Enum.Material.SmoothPlastic
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.CFrame = CFrame.new(position + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = anchor
	local start = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - start) / 0.9
		if t >= 1 then
			conn:Disconnect()
			ring:Destroy()
			return
		end
		local d = (2 + 10 * t) * scale
		ring.Size = Vector3.new(0.1, d, d)
		ring.Transparency = 0.3 + 0.7 * t
	end)
	Debris:AddItem(anchor, 3)
end

function Local.Ball(state: CannonState)
	local forward = state.muzzle.CFrame.RightVector
	local origin = state.attachment.WorldPosition
	local speed = BALL_SPEED[1] + math.random() * (BALL_SPEED[2] - BALL_SPEED[1])
	local velocity = forward * speed
	local ball = Instance.new("Part")
	ball.Name = "Cannonball"
	ball.Shape = Enum.PartType.Ball
	ball.Color = Color3.fromRGB(36, 36, 44)
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Size = Vector3.one * 0.95 * state.scale
	ball.CFrame = CFrame.new(origin)
	ball.Parent = Local.Folder()
	local trail = Instance.new("ParticleEmitter")
	trail.Texture = "rbxasset://textures/particles/smoke_main.dds"
	trail.Color = ColorSequence.new(Color3.fromRGB(200, 198, 194))
	trail.Size = NumberSequence.new(0.6 * state.scale, 1.6 * state.scale)
	trail.Transparency = NumberSequence.new(0.5, 1)
	trail.Lifetime = NumberRange.new(0.4, 0.7)
	trail.Speed = NumberRange.new(0)
	trail.Rate = 40
	trail.Parent = ball
	local start = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		local pos = origin + velocity * t + Vector3.new(0, -0.5 * GRAVITY * t * t, 0)
		if pos.Y <= WATER_Y or t > 4 then
			conn:Disconnect()
			ball:Destroy()
			Local.Splash(Vector3.new(pos.X, WATER_Y, pos.Z), state.scale / 2)
			return
		end
		ball.CFrame = CFrame.new(pos)
	end)
end

function Shared.Fire(model: Model)
	local state = cannons[model]
	if not state then
		state = Local.Setup(model)
		if not state then
			return
		end
		cannons[model] = state
	end
	if state.firing or not state.muzzle.Parent then
		return
	end
	state.firing = true
	Local.PlayBoom(state)
	Local.Flash(state)
	state.flame:Emit(14)
	state.sparks:Emit(16)
	state.smoke:Emit(16)
	task.delay(0.12, function()
		if state.smoke.Parent then
			state.smoke:Emit(8)
		end
	end)
	Local.Recoil(state)
	Local.Ball(state)
	task.delay(0.8, function()
		state.firing = false
	end)
end

function Shared.Nearest(position: Vector3): Model?
	Local.Rescan()
	local best, bestDist = nil, math.huge
	for model, state in cannons do
		local d = (state.muzzle.Position - position).Magnitude
		if d < bestDist then
			best, bestDist = model, d
		end
	end
	return best
end

function Shared.OnStart()
	local lastScan = 0
	while true do
		local now = os.clock()
		if now - lastScan > RESCAN_EVERY then
			lastScan = now
			Local.Rescan()
		end
		local camera = Workspace.CurrentCamera
		local eye = camera and camera.CFrame.Position
		for model, state in cannons do
			if now >= state.nextShot then
				state.nextShot = now + INTERVAL[1] + math.random() * (INTERVAL[2] - INTERVAL[1])
				if eye and (state.muzzle.Position - eye).Magnitude <= FIRE_RANGE and model.Parent then
					Shared.Fire(model)
				end
			end
		end
		task.wait(0.2)
	end
end

return Shared
