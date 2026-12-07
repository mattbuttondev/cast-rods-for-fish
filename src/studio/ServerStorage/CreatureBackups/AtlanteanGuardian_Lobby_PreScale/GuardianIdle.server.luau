-- Atlantean Guardian idle. Runs on each client (RunContext = Client), timed by server time
-- so everyone sees the same thing: the upper body breathes, the head looks about, the arms,
-- fins and the end of the tail sway on their joints (the same Swing* group attributes the
-- catch uses, see FishingCreatures), and the runes, eyes and gems pulse.

local RunService = game:GetService("RunService")

local model = script.Parent
local pivot0 = model:GetPivot()
local scale = model:GetScale()

local TAU = math.pi * 2
local BEAT = 3.0 -- seconds per sway
local SWAY = 0.8 -- share of each part's swing used while idle (the catch goes up to 1.8)
local BREATH = 0.35 -- studs (before scaling) the upper body rises and falls
local GLOW_DIP = 0.3 -- how far the glowing parts fade between pulses
local UPPER = { Body = true, Head = true, Crest = true, ArmL = true, ArmR = true, Trident = true, BackFin = true }

local parts, rests, groupOf, glow = {}, {}, {}, {}
for _, d in model:GetDescendants() do
	if d:IsA("BasePart") then
		table.insert(parts, d)
		table.insert(rests, pivot0:ToObjectSpace(d.CFrame))
		table.insert(groupOf, d.Parent.Name)
		if d.Material == Enum.Material.Neon then
			table.insert(glow, { part = d, base = d.Transparency })
		end
	end
end

local function number(instance: Instance, name: string, default: number): number
	local v = instance:GetAttribute(name)
	return if typeof(v) == "number" then v else default
end

local swings = {}
for _, g in model:GetChildren() do
	local axis, follow = g:GetAttribute("SwingAxis"), g:GetAttribute("Follow")
	if g:IsA("Model") and (typeof(axis) == "Vector3" or typeof(follow) == "string") then
		local j = g:GetAttribute("Joint")
		local axis2 = g:GetAttribute("SwingAxis2")
		table.insert(swings, {
			name = g.Name,
			joint = if typeof(j) == "CFrame" then CFrame.new(j.Position * scale) * j.Rotation else CFrame.identity,
			axis = if typeof(axis) == "Vector3" and axis.Magnitude > 0 then axis.Unit else nil,
			deg = math.rad(number(g, "SwingDegrees", 0)),
			axis2 = if typeof(axis2) == "Vector3" and axis2.Magnitude > 0 then axis2.Unit else nil,
			deg2 = math.rad(number(g, "SwingDegrees2", 0)),
			speed = number(g, "SwingSpeed", 1),
			phase = number(g, "SwingPhase", 0),
			follow = if typeof(follow) == "string" then follow else nil,
		})
	end
end
table.sort(swings, function(a, b)
	return a.follow == nil and b.follow ~= nil
end)

local function around(joint: CFrame, rotation: CFrame): CFrame
	return joint * rotation * joint:Inverse()
end

local cframes = table.create(#parts)
RunService.RenderStepped:Connect(function()
	local t = workspace:GetServerTimeNow()
	local beat = t * TAU / BEAT
	local breathe = CFrame.new(0, math.sin(beat * 0.5) * BREATH * scale, 0)

	local swung = {}
	for _, sw in swings do
		local a = beat * sw.speed + sw.phase
		local r = CFrame.identity
		if sw.axis then
			r = CFrame.fromAxisAngle(sw.axis, sw.deg * SWAY * math.sin(a))
		end
		if sw.axis2 then
			r = r * CFrame.fromAxisAngle(sw.axis2, sw.deg2 * SWAY * math.cos(a * 0.83))
		end
		local x = around(sw.joint, r)
		if sw.follow and swung[sw.follow] then
			x = swung[sw.follow] * x
		end
		swung[sw.name] = x
	end

	for i, part in parts do
		local group = groupOf[i]
		local x = swung[group] or CFrame.identity
		if UPPER[group] then
			x = breathe * x
		end
		cframes[i] = pivot0 * x * rests[i]
	end
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)

	local pulse = 0.5 + 0.5 * math.sin(t * 2.4)
	for _, g in glow do
		g.part.Transparency = math.clamp(g.base + GLOW_DIP * (1 - pulse), 0, 1)
	end
end)
