-- Reef fish idle animation (shared by Clownfish, BlueTang and Angelfish).
-- Holds the pose where the model sits in Studio. The body sways against the tail, the tail
-- stock and tail fin wag side to side, and the pectoral fins scull.
--
-- Runs on each client (RunContext = Client) so motion is smooth, and it is driven by server time
-- so every player sees the fish in the same pose.
--
-- Model attributes:
--   TailPeriod (number)  seconds per tail beat
--   Phase      (number)  0..1 beat offset so fish are not in sync

local RunService = game:GetService("RunService")
local fish = script.Parent

-- Tuning
local STOCK_SWING = 12        -- degrees
local TAILFIN_SWING = 22      -- degrees (lags the tail stock for a wave)
local TAIL_LAG = 1.1          -- radians of phase lag
local BODY_SWAY = 3           -- degrees the head sways opposite the tail
local PEC_SWING = 25          -- degrees

local rad, sin, TAU = math.rad, math.sin, math.pi * 2

local pivot0 = fish:GetPivot()
local center = pivot0.Position
local Q = pivot0.Rotation

-- Parts and their rest pose relative to the pivot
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
-- Joint attributes are positions in the model's unscaled space. ScaleTo does not
-- update CFrame attributes, so the hinge has to be scaled with the model or the
-- tail and fins orbit the wrong point whenever Scale is not 1.
local scale = fish:GetScale()
local function joint(name)
	local m = fish:WaitForChild(name)
	local j = m:GetAttribute("Joint") or CFrame.identity
	j = CFrame.new(j.Position * scale) * j.Rotation
	return m, j, m:GetAttribute("Side") or 1
end
local bodyM = fish:WaitForChild("Body")
local stockM, stockJ = joint("TailStock")
local finM, finJ = joint("TailFin")
local pecLM, pecLJ, pecLS = joint("PectoralFinL")
local pecRM, pecRJ, pecRS = joint("PectoralFinR")
add(bodyM, "body"); add(stockM, "stock"); add(finM, "fin"); add(pecLM, "pecL"); add(pecRM, "pecR")

local function around(j, rot) return j * rot * j:Inverse() end

local tailPeriod = fish:GetAttribute("TailPeriod") or 0.8
local phase = fish:GetAttribute("Phase") or 0

local cframes = table.create(#parts)
local wt = TAU / tailPeriod
local wp = TAU / (tailPeriod * 1.6)
local p0 = phase * TAU

RunService.RenderStepped:Connect(function()
	local t = workspace:GetServerTimeNow()

	local beat = wt * t + p0
	local sway = rad(BODY_SWAY) * sin(beat + math.pi)

	local base = CFrame.new(center) * CFrame.Angles(0, sway, 0) * Q

	local stockX = around(stockJ, CFrame.Angles(0, rad(STOCK_SWING) * sin(beat), 0))
	local finX = stockX * around(finJ, CFrame.Angles(0, rad(TAILFIN_SWING) * sin(beat - TAIL_LAG), 0))
	local pecA = rad(PEC_SWING) * (0.5 + 0.5 * sin(wp * t + p0))
	local xf = {
		body = base,
		stock = base * stockX,
		fin = base * finX,
		pecL = base * around(pecLJ, CFrame.Angles(0, pecA * pecLS, 0)),
		pecR = base * around(pecRJ, CFrame.Angles(0, pecA * pecRS, 0)),
	}
	for i = 1, #parts do
		cframes[i] = xf[groupOf[i]] * rests[i]
	end
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end)
