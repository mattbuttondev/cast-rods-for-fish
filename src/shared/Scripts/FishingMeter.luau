-- The client draws the meter and the server scores taps with the same curve.
local Progression = require(script.Parent:WaitForChild("Progression"))

local FishingMeter = {
	TapGrace = 0.25,
	ResultHold = 1.15,
}

local SWEEP_TIME = 1.4
local END_BOOST = 0.2
local END_REST = 0.015

function FishingMeter.PowerAt(elapsed: number): number
	local phase = (math.max(elapsed, 0) / (SWEEP_TIME * (1 - END_BOOST))) % 2
	local t = if phase <= 1 then phase else 2 - phase
	t += END_BOOST * math.sin(2 * math.pi * t) / (2 * math.pi)
	t = math.clamp(t * (1 + 2 * END_REST) - END_REST, 0, 1)
	return t * Progression.CastMeterMaxPower
end

return table.freeze(FishingMeter)
