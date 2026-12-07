-- Tadpole idle: the head sways a little while the two tail sections wag in a travelling wave.
-- Runs on each client, driven by server time so every player sees the same pose.
-- Model attributes: TailPeriod (seconds per beat), Phase (0..1 offset).

local RunService = game:GetService("RunService")
local fish = script.Parent

local STOCK_SWING = 16   -- degrees
local FIN_SWING = 30     -- degrees, lags the stock
local TAIL_LAG = 1.2     -- radians
local BODY_SWAY = 4      -- degrees

local rad, sin, TAU = math.rad, math.sin, math.pi * 2
local pivot0 = fish:GetPivot()
local center, Q = pivot0.Position, pivot0.Rotation
local scale = fish:GetScale()

local parts, rests, groupOf = {}, {}, {}
local function add(model, group)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(parts, d)
			table.insert(rests, pivot0:ToObjectSpace(d.CFrame))
			table.insert(groupOf, group)
		end
	end
end
-- Joint attributes are in unscaled model space, so scale them here.
local function joint(name)
	local m = fish:WaitForChild(name)
	local j = m:GetAttribute("Joint") or CFrame.identity
	return m, CFrame.new(j.Position * scale) * j.Rotation
end
local stockM, stockJ = joint("TailStock")
local finM, finJ = joint("TailFin")
add(fish:WaitForChild("Body"), "body"); add(stockM, "stock"); add(finM, "fin")

local function around(j, rot) return j * rot * j:Inverse() end
local wt = TAU / (fish:GetAttribute("TailPeriod") or 0.7)
local p0 = (fish:GetAttribute("Phase") or 0) * TAU
local cframes = table.create(#parts)

RunService.RenderStepped:Connect(function()
	local beat = wt * workspace:GetServerTimeNow() + p0
	local base = CFrame.new(center) * CFrame.Angles(0, rad(BODY_SWAY) * sin(beat + math.pi), 0) * Q
	local stockX = around(stockJ, CFrame.Angles(0, rad(STOCK_SWING) * sin(beat), 0))
	local finX = stockX * around(finJ, CFrame.Angles(0, rad(FIN_SWING) * sin(beat - TAIL_LAG), 0))
	local xf = { body = base, stock = base * stockX, fin = base * finX }
	for i = 1, #parts do
		cframes[i] = xf[groupOf[i]] * rests[i]
	end
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end)
