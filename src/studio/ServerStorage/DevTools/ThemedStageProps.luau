-- Places PropKit props on the themed stages (13-15). Deterministic per stage seed, so it can be re-run.
-- Usage: require(clone).build(stageFolder) or .buildAll() ; output in <Stage>.Decorations.NorthBank/SouthBank/Floaters
-- Each bank: 5 props on the top (y 36) and 7 on the bottom bank (y 9); no back-to-back repeats, at most 4 of a kind per side.
-- (cloned so PropKit edits reload; also works when this module itself is required from a clone)
local PropKit = require(game:GetService("ServerStorage").DevTools.PropKit:Clone())

local M = {}

M.stages = {
	["Viking Fjords"] = {
		seed = 13,
		top = { Longhouse = 1.3, WatchTower = 1.3, FjordPine = 1.5 },
		bottom = { RuneStone = 2.1, ShieldRack = 1.9, Brazier = 2.1, MeadBarrels = 2.1 },
		sail = { { kind = "Longship", scale = 1.25, n = 2, speed = 10, r = 18, y = 0.1 } },
	},
	["Pirates Paradise"] = {
		seed = 14,
		top = { SkullRock = 1.3, Lookout = 1.6, Palm = 1.75 },
		bottom = { Cannon = 2.2, TreasureChest = 2.2, Jetty = 1.3, RumBarrels = 2.1 },
		sail = { { kind = "PirateShip", scale = 1.1, n = 1, speed = 8, r = 18, y = 0.1 } },
	},
	["Samurai Springs"] = {
		seed = 15,
		top = { Torii = 1.3, Pagoda = 1.3, CherryTree = 1.5 },
		bottom = { StoneLantern = 2.1, Bamboo = 1.6, HotSpring = 1.7 },
		float = { kind = "PaperLantern", scale = 1.3, n = 6, y0 = 24, y1 = 34, amp = 1.5 },
	},
}

-- buildings / faces keep a square yaw; everything else gets a little jitter
local NO_JITTER = {
	Longhouse = true, WatchTower = true, Torii = true, Pagoda = true, Jetty = true, SkullRock = true,
	Lookout = true, Cannon = true,
}

local SIDES = {
	{ name = "NorthBank", topZ = -172, botZ = -188, jettyZ = -190, yaw = 0 },
	{ name = "SouthBank", topZ = -299, botZ = -284, jettyZ = -282, yaw = 180 },
}

local function pickSeq(rng: Random, kinds, n: number)
	local names = {}
	for k in kinds do
		table.insert(names, k)
	end
	table.sort(names)
	local seq, counts, prev = {}, {}, nil
	for i = 1, n do
		local opts = {}
		for _, k in names do
			if k ~= prev and (counts[k] or 0) < 4 then
				table.insert(opts, k)
			end
		end
		table.sort(opts, function(a, b)
			return (counts[a] or 0) < (counts[b] or 0)
		end)
		local lo = counts[opts[1]] or 0
		local best = {}
		for _, k in opts do
			if (counts[k] or 0) == lo then
				table.insert(best, k)
			end
		end
		local k = best[rng:NextInteger(1, #best)]
		seq[i] = k
		counts[k] = (counts[k] or 0) + 1
		prev = k
	end
	return seq
end

function M.build(stage: Folder): number
	local title = stage.Name:gsub("%s*%(Stage %d+%)", "")
	local d = M.stages[title]
	assert(d, "no prop layout for " .. title)
	local deco = stage.Decorations
	for _, fn in { "NorthBank", "SouthBank", "Floaters" } do
		local old = deco:FindFirstChild(fn)
		if old then
			old:Destroy()
		end
	end
	local cx = stage.Water.Water.Position.X
	local east, west = cx + 140, cx - 140
	local rng = Random.new(d.seed * 101)
	local count = 0
	for _, side in SIDES do
		local f = Instance.new("Folder")
		f.Name = side.name
		for _, tier in { { kinds = d.top, n = 5, z = side.topZ, y = 36, margin = 14 }, { kinds = d.bottom, n = 7, z = side.botZ, y = 9, margin = 12 } } do
			local seq = pickSeq(rng, tier.kinds, tier.n)
			local step = ((east - tier.margin) - (west + tier.margin)) / tier.n
			for i, kind in seq do
				local x = east - tier.margin - step * (i - 0.5) + rng:NextNumber(-step * 0.18, step * 0.18)
				local m = PropKit.build(kind, Random.new(d.seed * 1000 + count * 17 + (side.yaw > 0 and 7 or 0)))
				local z = kind == "Jetty" and side.jettyZ or tier.z
				local yaw = side.yaw + (NO_JITTER[kind] and 0 or rng:NextInteger(-12, 12))
				m:ScaleTo(tier.kinds[kind])
				m:PivotTo(CFrame.new(x, tier.y, z) * CFrame.Angles(0, math.rad(yaw), 0))
				m.Parent = f
				count += 1
			end
		end
		f.Parent = deco
	end
	local fl = Instance.new("Folder")
	fl.Name = "Floaters"
	for _, s in d.sail or {} do
		for i = 1, s.n do
			local m = PropKit.build(s.kind, Random.new(d.seed * 77 + i))
			m:ScaleTo(s.scale)
			m:SetAttribute("Sail", true)
			m:SetAttribute("SailEast", east - 35)
			m:SetAttribute("SailWest", west + 35)
			m:SetAttribute("SailZ", -236)
			m:SetAttribute("SailR", s.r)
			m:SetAttribute("SailSpeed", s.speed)
			m:SetAttribute("SailPhase", (i - 1) / s.n + rng:NextNumber(0, 0.1))
			m:SetAttribute("SailY", s.y)
			m:SetAttribute("SailBob", s.bob or 0.25)
			m:PivotTo(CFrame.new(east - 35 - (i - 1) * 60, s.y, -236 - s.r))
			m.Parent = fl
			count += 1
		end
	end
	if d.float then
		local s = d.float
		for i = 1, s.n do
			local m = PropKit.build(s.kind, Random.new(d.seed * 55 + i))
			m:ScaleTo(s.scale)
			m:SetAttribute("Float", true)
			m:SetAttribute("FloatAmp", s.amp)
			m:SetAttribute("FloatPeriod", rng:NextNumber(4, 6.5))
			local x = east - 20 - (i - 0.5) * (240 / s.n) + rng:NextNumber(-10, 10)
			local z = -236 + rng:NextNumber(-26, 26)
			-- faceX: front (local -Z) turned toward +X, i.e. toward the cast stand
			local yaw = s.faceX and (-90 + rng:NextInteger(-30, 30)) or rng:NextInteger(0, 359)
			m:PivotTo(CFrame.new(x, rng:NextNumber(s.y0, s.y1), z) * CFrame.Angles(0, math.rad(yaw), 0))
			m.Parent = fl
			count += 1
		end
	end
	fl.Parent = deco
	return count
end

function M.buildAll(): { [string]: number }
	local out = {}
	for _, stage in workspace.World.Stages:GetChildren() do
		local title = stage.Name:gsub("%s*%(Stage %d+%)", "")
		if M.stages[title] then
			out[stage.Name] = M.build(stage)
		end
	end
	return out
end

return M
