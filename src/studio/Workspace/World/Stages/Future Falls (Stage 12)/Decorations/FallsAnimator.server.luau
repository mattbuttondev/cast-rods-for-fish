-- Future Falls waterfalls (client only, so nothing replicates per frame).
-- Bright neon dashes run down each FallsStreak lane, the static streaks dim to guide lines,
-- and splash blocks bob in each FallsPool. Rescans because the WallDressing parts stream in/out.
local RunService = game:GetService("RunService")
local dressing = script.Parent:WaitForChild("WallDressing")

local RIVER_Z = -236
local DASHES, DASH_LEN, DASH_W, DASH_D = 3, 3.6, 0.45, 0.2
local DASH_COLOR = Color3.fromRGB(150, 230, 255)
local STREAK_DIM = 0.65
local SPLASH_COLOR = Color3.fromRGB(215, 245, 255)
local MAX_DIST = 450

local holder = Instance.new("Folder")
holder.Name = "FallsFx"
holder.Parent = workspace

local falls = {} -- [Falls part] = data

local function newPart(size, color, transparency)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = transparency or 0
	p.Size = size
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = holder
	return p
end

local function setup(sheet, bank)
	local pos = sheet.Position
	local face = (RIVER_Z - pos.Z) > 0 and 1 or -1 -- side of the sheet facing the river
	local d = { sheet = sheet, lanes = {}, splashes = {}, top = pos.Y + sheet.Size.Y / 2,
		bottom = pos.Y - sheet.Size.Y / 2, z = pos.Z + face * (sheet.Size.Z / 2 + DASH_D / 2 + 0.08), streaks = {} }
	d.span = d.top - d.bottom
	for _, s in ipairs(bank:GetChildren()) do
		if s.Name == "FallsStreak" and math.abs(s.Position.X - pos.X) <= sheet.Size.X / 2 then
			s.LocalTransparencyModifier = STREAK_DIM
			table.insert(d.streaks, s)
			local lane = { x = s.Position.X, speed = 15 + math.random() * 5, phase = math.random() * d.span, dashes = {} }
			for i = 1, DASHES do
				lane.dashes[i] = newPart(Vector3.new(DASH_W, DASH_LEN, DASH_D), DASH_COLOR, 0.05)
			end
			table.insert(d.lanes, lane)
		end
	end
	-- pool directly below this sheet
	for _, p in ipairs(bank:GetChildren()) do
		if p.Name == "FallsPool" and math.abs(p.Position.X - pos.X) < 1 then
			d.poolY = p.Position.Y + p.Size.Y / 2
			local zNear = pos.Z + face * (sheet.Size.Z / 2 + 0.9)
			for i = 1, 5 do
				local sz = 0.7 + math.random() * 0.5
				local x = pos.X + (i - 3) * (sheet.Size.X / 5.2) + (math.random() - 0.5) * 0.8
				table.insert(d.splashes, { part = newPart(Vector3.new(sz, sz, sz), SPLASH_COLOR, 0.25),
					x = x, z = zNear + face * math.random() * 0.8, size = sz, phase = math.random() * 10, rate = 4 + math.random() * 3 })
			end
		end
	end
	falls[sheet] = d
end

local function teardown(sheet)
	local d = falls[sheet]
	for _, lane in ipairs(d.lanes) do for _, p in ipairs(lane.dashes) do p:Destroy() end end
	for _, s in ipairs(d.splashes) do s.part:Destroy() end
	falls[sheet] = nil
end

local function rescan()
	for sheet in pairs(falls) do
		if not sheet:IsDescendantOf(workspace) then teardown(sheet) end
	end
	for _, bank in ipairs(dressing:GetChildren()) do
		for _, sheet in ipairs(bank:GetChildren()) do
			if sheet.Name == "Falls" and sheet:IsA("BasePart") and not falls[sheet] then
				setup(sheet, bank)
			end
		end
	end
end

dressing.DescendantAdded:Connect(function(d) if d.Name == "Falls" then task.defer(rescan) end end)
dressing.DescendantRemoving:Connect(function(d) if falls[d] then teardown(d) end end)
task.spawn(function() while true do rescan() task.wait(3) end end)

local HIDE = CFrame.new(0, -500, 0)

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	for sheet, d in pairs(falls) do
		local near = (sheet.Position - camPos).Magnitude < MAX_DIST
		local cycle = d.span + DASH_LEN
		for _, lane in ipairs(d.lanes) do
			for i, p in ipairs(lane.dashes) do
				if not near then p.CFrame = HIDE continue end
				-- head travels from top down to bottom - DASH_LEN, evenly spaced, clipped to the sheet
				local s = (t * lane.speed + lane.phase + (i - 1) * cycle / DASHES) % cycle
				local head = d.top - s
				local hi = math.min(head + DASH_LEN, d.top)
				local lo = math.max(head, d.bottom)
				local len = hi - lo
				if len < 0.05 then
					p.CFrame = HIDE
				else
					p.Size = Vector3.new(DASH_W, len, DASH_D)
					p.CFrame = CFrame.new(lane.x, (hi + lo) / 2, d.z)
				end
			end
		end
		for _, sp in ipairs(d.splashes) do
			if not near or not d.poolY then sp.part.CFrame = HIDE continue end
			local u = (t * sp.rate / 6 + sp.phase) % 1 -- 0..1 hop
			local h = math.sin(u * math.pi) * 1.4
			local scale = 1 - u * 0.5
			sp.part.Size = Vector3.one * sp.size * scale
			sp.part.Transparency = 0.2 + u * 0.6
			sp.part.CFrame = CFrame.new(sp.x, d.poolY + h + sp.size * scale / 2, sp.z) * CFrame.Angles(u * 3, u * 2, 0)
		end
	end
end)
