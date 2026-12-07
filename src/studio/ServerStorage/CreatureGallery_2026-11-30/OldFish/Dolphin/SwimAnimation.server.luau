-- Dolphin idle animation.
-- Holds the pose where the model sits in Studio. The tail and flukes beat, and the pectoral fins sway.
--
-- Runs on each client (RunContext = Client) so motion is smooth, and it is driven by server time
-- so every player sees the dolphin in the same pose.

local RunService = game:GetService("RunService")
local model = script.Parent

-- Tuning
local TAIL_PERIOD = 1.1       -- seconds per tail beat
local TAILSTOCK_SWING = 8     -- degrees
local FLUKE_SWING = 14        -- degrees (lags the tail stock for a wave)
local FLUKE_LAG = 0.9         -- radians of phase lag
local FIN_SWING = 7           -- degrees
local FIN_PERIOD = 1.8

local rad, sin, TAU = math.rad, math.sin, math.pi * 2

local pivot0 = model:GetPivot()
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
local scale = model:GetScale()
local function joint(name)
	local m = model:WaitForChild(name)
	local j = m:GetAttribute("Joint")
	if typeof(j) == "CFrame" then
		j = CFrame.new(j.Position * scale) * j.Rotation
	end
	return m, j, m:GetAttribute("Side") or 1
end
local bodyM = model:WaitForChild("Body")
local tailM, tailJ = joint("TailStock")
local flukeM, flukeJ = joint("Fluke")
local finLM, finLJ, finLS = joint("PectoralFinL")
local finRM, finRJ, finRS = joint("PectoralFinR")
add(bodyM, "body"); add(tailM, "tail"); add(flukeM, "fluke"); add(finLM, "finL"); add(finRM, "finR")

local function around(j, rot) return j * rot * j:Inverse() end

local cframes = table.create(#parts)
local wt, wf = TAU / TAIL_PERIOD, TAU / FIN_PERIOD

RunService.RenderStepped:Connect(function()
	local t = workspace:GetServerTimeNow()

	local base = CFrame.new(center) * Q

	local tailX = around(tailJ, CFrame.Angles(0, 0, rad(TAILSTOCK_SWING) * sin(wt * t)))
	local flukeX = tailX * around(flukeJ, CFrame.Angles(0, 0, rad(FLUKE_SWING) * sin(wt * t - FLUKE_LAG)))
	local finA = rad(FIN_SWING) * sin(wf * t + 0.6)
	local xf = {
		body = base,
		tail = base * tailX,
		fluke = base * flukeX,
		finL = base * around(finLJ, CFrame.Angles(finA * finLS, 0, 0)),
		finR = base * around(finRJ, CFrame.Angles(finA * finRS, 0, 0)),
	}
	for i = 1, #parts do
		cframes[i] = xf[groupOf[i]] * rests[i]
	end
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end)
