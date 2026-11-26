--[[
	Progression
	Settings for levels, XP and base power. The maths is in Scripts/Progression; stage
	distances come from Configs.Stages. Training XP rates are in Configs.TrainingZones and
	never change how much XP a level needs.

		Power      = BasePower + PowerPerLevel * (Level - 1)
		RequiredXP = max(1, floor(BaseXP * XPPerStage^(pos - pos0) * pace + 0.5))
			pos  = fractional stage position of the level's base power (0 = start of stage 1)
			pos0 = the same at level 1
			pace = Pace[i]^(1 - depth) * Pace[i + 1]^depth inside stage i
]]

local Shared = {}

Shared.BasePower = 18
Shared.PowerPerLevel = 5
Shared.BaseXP = 32.5
Shared.XPPerStage = 4

-- Pace multipliers at consecutive stage boundaries: stage i runs from Pace[i] to Pace[i + 1].
-- Only the first (stage count + 1) apply today; the rest wait for future stages. Keep these
-- as they are when stages are added; add more at the end if the stages outgrow them.
Shared.Pace = {
	0.15,
	0.08,
	0.30,
	0.36,
	0.42,
	0.50,
	0.62,
	0.75,
	0.90,
	1.00,
	1.00,
	1.00,
	1.00,
	1.00,
	1.60,
	38.40,
	54.00,
	2000.00,
}

-- What happens once base power passes the end of the last configured stage.
-- "Clamp": stay at the end of the last stage (XP per level stops growing until a stage is added).
Shared.EndOfContent = "Clamp"

-- Highest level a player can reach. nil = no cap. A capped player keeps earning XP into
-- their balance, so raising the cap later lets them level straight away.
Shared.MaxLevel = nil :: number?

-- Casting: the bobber flies (base power + meter bonus) studs, the bonus being what the power
-- meter (Scripts/FishingPower) lands on, 0 .. CastMeterMaxPower. Never past the last stage.
Shared.CastMeterMaxPower = 20

-- Safety limits for the server's XP awards.
Shared.MaxXpPerAward = 1e15 -- any single award above this is rejected (keeps sums exact; < 2^53)
Shared.MaxLevelUpsPerStep = 10000 -- level-ups done per award before yielding; the rest follow next frame

return Shared
