local RunService = game:GetService("RunService")

local Shared = {}
local MAX_DISTANCE = 600

type Animation = (number) -> ()

function Shared.Bob(model: Model, origin: CFrame): (number) -> CFrame
	local amplitude = model:GetAttribute("FloatAmp") or 1
	local period = model:GetAttribute("FloatPeriod") or 5
	local phase = math.random() * 2 * math.pi
	return function(now)
		local wave = now * 2 * math.pi / period + phase
		return origin * CFrame.new(0, math.sin(wave) * amplitude, 0)
			* CFrame.Angles(0, 0, math.sin(wave * 0.5) * math.rad(3))
	end
end

function Shared.Start(owner: Script, createAnimation: (Model, CFrame) -> Animation?)
	local decorations = owner.Parent
	local animations: { [Model]: { origin: Vector3, animate: Animation } } = {}
	local function refresh()
		for model in animations do
			if not model:IsDescendantOf(decorations) then
				animations[model] = nil
			end
		end
		-- Models can stream in after the script starts. Use the server's authored pivot
		-- so reloading a prop never uses a previously animated position as its origin.
		for _, model in decorations:GetDescendants() do
			if not model:IsA("Model") or animations[model] then
				continue
			end
			local origin = model:GetAttribute("DecorationAnimationOrigin")
			if typeof(origin) == "CFrame" and model:FindFirstChildWhichIsA("BasePart", true) then
				local animate = createAnimation(model, origin)
				if animate then
					animations[model] = { origin = origin.Position, animate = animate }
				end
			end
		end
	end

	refresh()
	local elapsed = 0
	local connection = RunService.PreRender:Connect(function(deltaTime)
		elapsed += deltaTime
		if elapsed >= 1 then
			elapsed = 0
			refresh()
		end
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local now = workspace:GetServerTimeNow()
		local cameraPosition = camera.CFrame.Position
		for model, animation in animations do
			if model:IsDescendantOf(decorations) and (animation.origin - cameraPosition).Magnitude <= MAX_DISTANCE then
				animation.animate(now)
			end
		end
	end)
	owner.Destroying:Once(function()
		connection:Disconnect()
	end)
end

return Shared
