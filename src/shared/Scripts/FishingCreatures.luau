--[[
	FishingCreatures
	Catchable animals. Catalog (Id, DisplayName, weights, pay, rarity, size) lives in
	Configs.Creatures. Server templates are keyed by catalog Id; MouthPoint and
	joint/swing groups stay on the model.
	The head points along the model's -X, the back along +Y. Parts outside Body/Tail/Fin
	groups (shells, heads, gills...) ride rigidly with the Body.

	local id = FishingCreatures.Pick()
	local creature = FishingCreatures.Spawn(id)
	creature:Place(mouthCFrame, thrash)
	creature:Destroy()

	local pet = FishingCreatures.Wrap(placedModel)
	pet:Pose(modelCFrame, thrash, gait)

	Every function that takes a creature id also takes a variant key ("Tadpole|Gold|Big", see
	CreatureVariants): catalog data comes from the base creature, while DisplayName,
	MoneyPerSecond / SellPrice, Spawn and HaulStyle include the mutation and size.
]]

local Local = {}
local Shared = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local isServer = game:GetService("RunService"):IsServer()

local CreaturesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Creatures"))
local CreatureVariants = require(script.Parent:WaitForChild("CreatureVariants"))
local CreatureEffects = require(script.Parent:WaitForChild("CreatureEffects"))
local Rarities = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Rarities"))
local CreatureThumbnails = require(script.Parent:WaitForChild("CreatureThumbnails"))
local serverLibrary = if isServer then game:GetService("ServerStorage"):WaitForChild("Creatures") else nil
Shared.CatchDeliveryName = "CatchModelDelivery"
Shared.HeldCacheName = "HeldCreatureCache"

local V = Vector3.new
local rad, sin, TAU = math.rad, math.sin, math.pi * 2

-- Swing sizes in degrees at rest; `thrash` (0..1) scales them up for a hooked creature.
local STOCK_SWING = 12
local FIN_SWING = 22
local FIN_LAG = 1.1 -- radians the tail fin trails the tail stock
local PEC_SWING = 25
local THRASH_SWING = 2.2 -- swings are this many times bigger at full thrash...
local THRASH_SPEED = 1.8 -- ...and the beat this many times faster
local BODY_BEND = 14 -- degrees the whole body flips about the mouth at full thrash
local LEG_SWING = 22 -- degrees legs paddle at full thrash (about a third of that when calm)
local LEG_SPEED = 1.7 -- legs paddle this many times faster than the tail beat
local SEG_SWING = 7 -- degrees each body segment bends at rest (scaled up by thrash)
local SEG_LAG = 0.9 -- radians each segment trails the one before it

-- A lateral wave travels through the body and tail of these creatures.
local SEGMENT_MOTION: { [string]: { yaw: number, pitch: number, lag: number } } = {
	AbyssalCorallisk = { yaw = rad(14), pitch = rad(4), lag = 1.05 },
	PlumeSerpent = { yaw = rad(12), pitch = rad(4), lag = 0.85 },
	MagmaCoil = { yaw = rad(14), pitch = rad(3), lag = 0.95 },
}

-- Head frame (LookVector = head, UpVector = back) from model space (head = -X, back = +Y).
local MODEL_TO_HEAD = CFrame.fromMatrix(Vector3.zero, V(0, 0, 1), V(0, 1, 0), V(-1, 0, 0))
-- Upright creatures (golems, ghosts, crabs and anything else hooked on TOP rather than at the
-- front): their own up (+Y) points up the line and their front (-X) stays in profile.
local MODEL_TO_HEAD_UPRIGHT = CFrame.fromMatrix(Vector3.zero, V(0, 1, 0), V(0, 0, -1), V(-1, 0, 0))
-- ...and upright ones that are wide side to side (golems with arms out, ghosts, jellies) face the
-- camera instead, so their faces show.
local MODEL_TO_HEAD_FRONT = CFrame.fromMatrix(Vector3.zero, V(1, 0, 0), V(0, 0, -1), V(0, 1, 0))
-- Flat, wide creatures (rays, mantas, moths, winged drakes, turtles) hang head up with their back
-- (wings, shell) to the camera, so they aren't seen edge-on.
local MODEL_TO_HEAD_TOP = CFrame.fromMatrix(Vector3.zero, V(0, 0, 1), V(-1, 0, 0), V(0, -1, 0))

-- Creatures whose catch template is stored lying down (head -X for the hook) although they
-- really stand up: the rotation from a standing frame (forward -X, up +Y) into the model's
-- stored frame. Plot pets and held animals use it to stand them back up.
local STAND_UP: { [string]: CFrame } = {
	AtlanteanGuardian = CFrame.fromMatrix(Vector3.zero, V(0, -1, 0), V(0, 0, 1), V(-1, 0, 0)),
}

-- Holding: how far the animal's belly sits below the tool Handle (it rests on the palm), and how
-- far its near side may come back toward the player before it is pushed out in front.
local HOLD_PALM = 0.3
local HOLD_CLEAR = 0.6

local Creature = {}
Creature.__index = Creature

function Local.NumberAttribute(instance: Instance, name: string, default: number): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

-- Catalog entry of the base creature, for an id or a variant key.
function Local.Entry(key: any)
	if typeof(key) ~= "string" then
		return nil
	end
	return CreaturesConfig.Get(CreatureVariants.BaseOf(key))
end

function Shared.Get(id: string)
	return Local.Entry(id)
end

-- The catalog id behind an id or variant key (nil if unknown).
function Shared.BaseId(key: any): string?
	local entry = Local.Entry(key)
	return if entry then entry.Id else nil
end

-- Mutation / size of a variant key (see CreatureVariants.Parse).
function Shared.Variant(key: any)
	return CreatureVariants.Parse(key)
end

-- Recolours a creature model for its mutation and (scale = true) grows it by its size.
function Shared.ApplyLook(model: Model, key: string, scale: boolean?)
	CreatureVariants.ApplyLook(model, key, scale)
end

-- Variant key for a base id + rolled traits.
function Shared.WithTraits(id: string, traits: any): string
	return CreatureVariants.Key(id, traits)
end

-- The free repeat upgrade (Configs.Variants.RepeatUpgradeChance): when catch `key` would be an
-- exact repeat of `lastKey` (same animal, mutation and size), the key it becomes instead: the
-- next animal up in that stage's Index with the same mutation and size, or, for the stage's top
-- animal, the same animal one size up. nil when it isn't a repeat.
function Shared.RepeatUpgrade(key: string, lastKey: string?): string?
	local resolved = Shared.ResolveId(key)
	if not resolved or typeof(lastKey) ~= "string" or Shared.ResolveId(lastKey) ~= resolved then
		return nil
	end
	local base = Shared.BaseId(resolved) :: string
	local traits = CreatureVariants.TraitsOf(resolved)
	local ranks = Shared.StageRanks(Shared.StageOf(base) or 0)
	local found = false
	for _, entry in ranks do
		if found and Shared.Exists(entry.Id) then
			return CreatureVariants.Key(entry.Id, traits)
		end
		if entry.Id == base then
			found = true
		end
	end
	return if traits then CreatureVariants.Key(base, CreatureVariants.SizeUp(traits)) else nil
end

function Shared.IdOf(model: Model): string?
	local attr = model:GetAttribute("CreatureId")
	local key = if typeof(attr) == "string" then Shared.ResolveId(attr) else nil
	if key then
		return key
	end
	if CreaturesConfig.Get(model.Name) then
		return model.Name
	end
	return nil
end

-- The full catalog stays on the server. Only the current catch is delivered to the client.
function Shared.Template(key: string): Model?
	local id = Shared.BaseId(key)
	if not id then
		return nil
	end
	local container: Instance? = serverLibrary
	if not isServer then
		local player = Players.LocalPlayer
		local gui = player and player:FindFirstChildOfClass("PlayerGui")
		container = gui and gui:FindFirstChild(Shared.CatchDeliveryName)
	end
	local model = container and container:FindFirstChild(id)
	if not (model and model:IsA("Model")) then
		return nil
	end
	if not isServer then
		-- The model may arrive before its descendants.
		local expected = model:GetAttribute("DeliverySize")
		if typeof(expected) ~= "number" or #model:GetDescendants() < expected then
			return nil
		end
	end
	return model
end

function Shared.WaitForTemplate(key: string, timeout: number, current: () -> boolean): Model?
	local deadline = os.clock() + timeout
	while current() do
		local model = Shared.Template(key)
		if model or os.clock() >= deadline then
			return model
		end
		task.wait(0.08)
	end
	return nil
end

function Shared.HasThumbnail(key: string): boolean
	return CreatureThumbnails.Get(key) ~= nil
end

function Shared.ShowThumbnail(view: ImageLabel, key: string)
	CreatureThumbnails.Show(view, key)
end

function Shared.ShowCatchThumbnail(holder: GuiObject, key: string)
	local thumbnail = Instance.new("ImageLabel")
	thumbnail.Name = "CatchThumbnail"
	thumbnail.AnchorPoint = Vector2.new(0.5, 1)
	thumbnail.Position = UDim2.fromOffset(0, -160)
	thumbnail.Size = UDim2.fromOffset(152, 152)
	thumbnail.BackgroundTransparency = 1
	thumbnail.ZIndex = holder.ZIndex + 1
	Shared.ShowThumbnail(thumbnail, key)
	thumbnail.Parent = holder
end

-- The canonical form of an id or variant key, or nil if the creature or traits are unknown.
function Shared.ResolveId(key: any): string?
	if not Local.Entry(key) then
		return nil
	end
	return CreatureVariants.Canonical(key)
end

-- "Tadpole", or with traits "Gold BIG Tadpole".
function Shared.DisplayName(key: string): string
	local entry = Local.Entry(key)
	local id = CreatureVariants.BaseOf(key)
	local name = if entry and typeof(entry.DisplayName) == "string" and entry.DisplayName ~= ""
		then entry.DisplayName
		else (id:gsub("(%l)(%u)", "%1 %2"))
	local prefix = CreatureVariants.Prefix(key)
	return if prefix ~= "" then prefix .. " " .. name else name
end

-- Just the creature's own name, without mutation / size.
function Shared.BaseName(key: string): string
	return Shared.DisplayName(CreatureVariants.BaseOf(key))
end

-- Billboard lines: mutation word / size word (nil when plain), and whether it's Rainbow.
function Shared.MutationText(key: string): string?
	return CreatureVariants.MutationText(key)
end

function Shared.SizeText(key: string): string?
	return CreatureVariants.SizeText(key)
end

function Shared.MutationColor(key: string): Color3?
	return CreatureVariants.MutationColor(key)
end

function Shared.IsRainbow(key: string): boolean
	return CreatureVariants.IsRainbow(key)
end

-- "Gold BIG" etc. ("" when plain).
function Shared.VariantPrefix(key: string): string
	return CreatureVariants.Prefix(key)
end

function Shared.Rarity(id: string): string
	local entry = Local.Entry(id)
	local rarity = entry and entry.Rarity
	return if typeof(rarity) == "string" then rarity else "Common"
end

-- Normal size (largest dimension, studs) before size mutations: Configs.Creatures.NormalSize.
function Shared.NormalSize(id: string): number
	return CreaturesConfig.NormalSize(Local.Entry(id))
end

function Shared.PlotMove(id: string): string?
	local entry = Local.Entry(id)
	local move = entry and entry.PlotMove
	return if typeof(move) == "string" then move else nil
end

-- Name of a stage number from Configs.Creatures.Stages (e.g. 1 -> "Fishing Pond").
function Shared.StageName(stage: number?): string
	local names = CreaturesConfig.Stages
	local name = if typeof(stage) == "number" and typeof(names) == "table" then names[stage] else nil
	if typeof(name) == "string" then
		return name
	end
	return if typeof(stage) == "number" then `Stage {stage}` else "Other"
end

-- Catchable entries (in the pool: CatchWeight > 0, with an active template),
-- in config order.
function Shared.All(): { any }
	local list = {}
	for _, entry in CreaturesConfig.List do
		local weight = entry.CatchWeight
		if typeof(weight) == "number" and weight > 0 and Shared.Exists(entry.Id) then
			table.insert(list, entry)
		end
	end
	return list
end

-- The stage (Configs.Creatures Stage / Configs.Stages index) a creature lives in, or nil.
function Shared.StageOf(id: string): number?
	local entry = Local.Entry(id)
	local stage = entry and entry.Stage
	return if typeof(stage) == "number" then stage else nil
end

-- The stage a cast of `distance` studs (from the cast stand) lands in: 1 .. stage count.
function Shared.StageAt(distance: number): number
	local Progression = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Progression"))
	return math.max(1, Progression:GetStageIndex(distance))
end

-- Catchable entries of one stage in Index order (config order; CatchWeight > 0). Rank = position.
-- The stage's Boss isn't ranked: it bites on its own chance (see StageBoss / BaitOdds).
function Shared.StageRanks(stage: number): { any }
	local list = {}
	for _, entry in CreaturesConfig.List do
		local weight = entry.CatchWeight
		if entry.Stage == stage and not entry.Boss and typeof(weight) == "number" and weight > 0 then
			table.insert(list, entry)
		end
	end
	return list
end

-- The stage's catchable Boss entry (Configs.Creatures Boss = true), or nil.
function Shared.StageBoss(stage: number): any?
	for _, entry in CreaturesConfig.List do
		local weight = entry.CatchWeight
		if entry.Stage == stage and entry.Boss and typeof(weight) == "number" and weight > 0 then
			return entry
		end
	end
	return nil
end

-- Chance (0..1) of the stage's Boss biting on a cast landing `depth` into the stage: BossChance in
-- the back third (nil depth counts as the back), 0 elsewhere or when the stage has no boss.
function Local.BossChance(stage: number, depth: number?): (any?, number)
	local boss = Shared.StageBoss(stage)
	if not boss or not Shared.Exists(boss.Id) then
		return nil, 0
	end
	local BaitsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Baits"))
	if BaitsConfig.ThirdAt(depth) ~= BaitsConfig.Thirds[#BaitsConfig.Thirds] then
		return boss, 0
	end
	local chance = CreaturesConfig.BossChance
	return boss, if typeof(chance) == "number" then math.clamp(chance, 0, 1) else 0
end

-- How far (0 = front .. 1 = back) a cast of `distance` studs lands into its stage.
function Shared.DepthAt(distance: number): number
	local StagesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Stages"))
	local stage = StagesConfig.List[Shared.StageAt(distance)]
	if not stage or stage.Length <= 0 then
		return 1
	end
	return math.clamp((distance - stage.Start) / stage.Length, 0, 1)
end

-- Last catches per catcher (a Player, or anything else as a key): { newest, the one before }.
local recentCatches: { [any]: { string } } = setmetatable({}, { __mode = "k" }) :: any

-- Remembers a catch for the repeat penalty (Configs.Baits.RepeatPenalty).
function Shared.NoteCatch(who: any, key: string)
	local id = Shared.BaseId(key)
	if who == nil or not id then
		return
	end
	local list = recentCatches[who] or {}
	table.insert(list, 1, id)
	while #list > 2 do
		table.remove(list)
	end
	recentCatches[who] = list
end

function Shared.ForgetCatches(who: any)
	recentCatches[who] = nil
end

-- Chance (0..1) of each creature in `stage` biting on bait `baitId`, as { id = chance }.
-- `depth` (0..1, see DepthAt; nil = no cap) caps the rank; `who` applies their repeat penalty.
function Shared.BaitOdds(baitId: string?, stage: number, depth: number?, who: any?): { [string]: number }
	local BaitsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Baits"))
	local ranks = Shared.StageRanks(stage)
	local cap = BaitsConfig.RankCap(depth, #ranks)
	local aim = BaitsConfig.AimRank(baitId, stage, #ranks, depth) -- may sit above the cap
	local recent = if who ~= nil then recentCatches[who] else nil
	local total, odds = 0, {}
	for rank, entry in ranks do
		if rank <= cap and Shared.Exists(entry.Id) then
			local weight = BaitsConfig.RankWeight(rank, aim)
			if recent then
				for index, id in recent do
					if id == entry.Id then
						weight /= BaitsConfig.RepeatPenalty[index] or 1
					end
				end
			end
			odds[entry.Id] = weight
			total += weight
		end
	end
	-- the stage's Boss takes its own small slice off the top
	local boss, bossChance = Local.BossChance(stage, depth)
	local rest = if boss and bossChance > 0 and total > 0 then 1 - bossChance else 1
	for id, weight in odds do
		odds[id] = if total > 0 then weight / total * rest else 0
	end
	if boss and bossChance > 0 then
		odds[boss.Id] = if total > 0 then bossChance else 1
	end
	return odds
end

-- An independent bite per call, using the same bait, depth and recent-catch odds for the cast.
function Shared.BaitRoller(baitId: string?, stage: number, depth: number?, who: any?): (() -> string?, { [string]: number })
	local odds = Shared.BaitOdds(baitId, stage, depth, who)
	local ranks = table.clone(Shared.StageRanks(stage))
	local boss = Shared.StageBoss(stage)
	if boss then
		table.insert(ranks, boss)
	end
	return function()
		local roll, last = math.random(), nil
		for _, entry in ranks do
			local chance = odds[entry.Id]
			if chance then
				last = entry.Id
				roll -= chance
				if roll <= 0 then
					return entry.Id
				end
			end
		end
		return last
	end, odds
end

-- Picks which creature bites in `stage`; returns the selected Id and its odds table.
function Shared.Pick(baitId: string?, stage: number?, depth: number?, who: any?): (string?, { [string]: number })
	if typeof(stage) ~= "number" then
		return nil, {}
	end
	local bite, odds = Shared.BaitRoller(baitId, stage, depth, who)
	return bite(), odds
end

function Shared.Exists(id: string): boolean
	if isServer then
		return Shared.Template(id) ~= nil
	end
	local base = Shared.BaseId(id)
	return base ~= nil and Shared.HasThumbnail(base)
end

-- Income of an id or variant key: base x mutation x size^1.8, rounded to a whole number.
function Shared.MoneyPerSecond(key: string): number
	local entry = Local.Entry(key)
	local value = entry and entry.MoneyPerSecond
	if typeof(value) ~= "number" then
		return 0
	end
	return math.floor(math.max(0, value) * CreatureVariants.MoneyMultiplier(key) + 0.5)
end

-- What the sell booth pays for one of these (Configs.Creatures.SellMultiplier x income).
function Shared.SellPrice(id: string): number
	local multiplier = CreaturesConfig.SellMultiplier
	if typeof(multiplier) ~= "number" then
		multiplier = 20
	end
	return Shared.MoneyPerSecond(id) * multiplier
end

-- Rounded "1 in N" odds from CatchWeight within the creature's own stage, for the catch reveal.
function Shared.Odds(id: string): number
	local entry = Local.Entry(id)
	local weight = entry and entry.CatchWeight
	if typeof(weight) ~= "number" or weight <= 0 then
		return 1
	end
	if entry.Boss then
		local chance = CreaturesConfig.BossChance
		return if typeof(chance) == "number" and chance > 0 then math.round(1 / chance) else 1
	end
	local total = 0
	for _, other in CreaturesConfig.List do
		local otherWeight = if other.Stage == entry.Stage then other.CatchWeight else 0
		if typeof(otherWeight) == "number" and otherWeight > 0 and Shared.Exists(other.Id) then
			total += otherWeight
		end
	end
	return math.max(1, math.round(total / weight))
end

-- Base mutation and size odds used by the catch reveal and Luckiest Catch leaderboard.
function Shared.RevealOdds(key: string): number
	return math.max(1, math.round(CreatureVariants.OddsMultiplier(key)))
end

-- Species and trait rarity score used to rank global Luck candidates. Bite probabilities come from BaitOdds.
function Shared.CatchOdds(key: string): number
	local entry = Local.Entry(key)
	if not entry then
		return 1
	end
	local base = Rarities.Get(entry.Rarity).Odds or 1
	return math.max(1, math.round(base * CreatureVariants.OddsMultiplier(key)))
end

function Shared.TailPeriod(id: string): number
	local entry = Local.Entry(id)
	local period = entry and entry.TailPeriod
	return if typeof(period) == "number" then period else 1
end

-- How it's hauled out of the water (see FishingHaulStyles), e.g. for the catch shot's timing.
function Shared.HaulStyle(key: string)
	local id = Shared.BaseId(key) or key
	return require(script.Parent:WaitForChild("FishingHaulStyles")).ForCreature(id, CreatureVariants.VisualMultiplier(key))
end

-- Odds the catch card counts through before the catch lands.
function Shared.RevealLadder(id: string, landAt: number)
	local target = math.max(1, Shared.Odds(id))
	local top = math.max(1, target - 1)
	local finish = math.max(landAt - 0.35, 0.4)
	local values = { 1 }
	local times = { 0 }
	if top > 1 then
		local steps = math.clamp(math.floor(math.log(top) / math.log(2)), 1, 8)
		for step = 1, steps do
			local value = math.floor(top ^ (step / steps))
			if value > values[#values] and value < target then
				table.insert(values, value)
				table.insert(times, finish * (step / steps))
			end
		end
	end
	return {
		values = values,
		times = times,
		start = 0,
		finish = finish,
		span = finish,
	}
end

-- A new catch reveal (see FishingReveal). Reached through here because FishingClient is
-- at Luau's local-register limit.
function Shared.Reveal(playerGui: Instance, options)
	return require(script.Parent:WaitForChild("FishingReveal")).new(playerGui, options)
end

-- The part closest to `point` (distance to its box; 0 when inside it).
function Local.NearestPart(model: Model, point: Vector3): BasePart?
	local best, bestDistance = nil, math.huge
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local p = part.CFrame:PointToObjectSpace(point)
			local h = part.Size * 0.5
			local d = V(math.max(math.abs(p.X) - h.X, 0), math.max(math.abs(p.Y) - h.Y, 0), math.max(math.abs(p.Z) - h.Z, 0)).Magnitude
			if d < bestDistance then
				best, bestDistance = part, d
			end
		end
	end
	return best
end

-- Nose-to-tail extent along X (templates face -X).
function Local.XExtents(model: Model): (number, number, BasePart?)
	local minX, maxX, front = math.huge, -math.huge, nil
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local r, s = part.CFrame, part.Size * 0.5
			local halfX = math.abs(r.XVector.X) * s.X + math.abs(r.YVector.X) * s.Y + math.abs(r.ZVector.X) * s.Z
			if part.Position.X - halfX < minX then
				minX, front = part.Position.X - halfX, part
			end
			maxX = math.max(maxX, part.Position.X + halfX)
		end
	end
	return minX, maxX, front
end

-- Box (lo, hi corners) of the model's parts in the frame `frame` x (model pivot)^-1, i.e. as
-- if the pivot were turned by `frame`.
function Local.BoxIn(model: Model, frame: CFrame): (Vector3, Vector3)
	local pivot = model:GetPivot()
	local lo, hi = V(math.huge, math.huge, math.huge), V(-math.huge, -math.huge, -math.huge)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local r = frame * pivot:ToObjectSpace(part.CFrame)
			local s = part.Size * 0.5
			local half = V(
				math.abs(r.XVector.X) * s.X + math.abs(r.YVector.X) * s.Y + math.abs(r.ZVector.X) * s.Z,
				math.abs(r.XVector.Y) * s.X + math.abs(r.YVector.Y) * s.Y + math.abs(r.ZVector.Y) * s.Z,
				math.abs(r.XVector.Z) * s.X + math.abs(r.YVector.Z) * s.Y + math.abs(r.ZVector.Z) * s.Z
			)
			lo = lo:Min(r.Position - half)
			hi = hi:Max(r.Position + half)
		end
	end
	return lo, hi
end

-- Largest dimension of a model (studs), from its own bounding box.
function Local.LargestDimension(model: Model): number
	local _, size = model:GetBoundingBox()
	return math.max(size.X, size.Y, size.Z)
end

-- Scales a fresh clone (template orientation) to its creature's normal size.
function Shared.ScaleToNormalSize(model: Model, id: string)
	local target = Shared.NormalSize(id)
	local current = Local.LargestDimension(model)
	if current > 1e-3 then
		model:ScaleTo(model:GetScale() * target / current)
	end
end

-- Held size for a model `size` studs big (Configs.Creatures HoldKnee / HoldExponent / HoldMaxSize):
-- real size up to the knee, then squeezed on a power curve, capped at HoldMaxSize.
function Shared.HeldSize(size: number): number
	local knee = CreaturesConfig.HoldKnee or 6
	local exponent = CreaturesConfig.HoldExponent or 0.4
	local limit = CreaturesConfig.HoldMaxSize or 14
	if size <= knee then
		return size
	end
	return math.min(knee * (size / knee) ^ exponent, limit)
end

-- Rotation from a standing frame (forward -X, up +Y) into the creature's stored model frame
-- (identity for everything stored standing).
function Shared.StandUp(key: string): CFrame
	local id = Shared.BaseId(key)
	return (id and STAND_UP[id]) or CFrame.identity
end

-- Where a held creature's pivot goes in its tool Handle's frame (-Z out in front of the player,
-- +Y up): standing, side-on across the front of the player with its head to their right (so the
-- camera behind them sees its profile), centred over the hand with its belly on the palm, and
-- pushed out in front only as far as it needs to clear the player's body.
function Shared.HoldPivot(model: Model, key: string): CFrame
	local rotation = CFrame.Angles(0, math.pi, 0) * Shared.StandUp(key)
	local lo, hi = Local.BoxIn(model, rotation)
	local halfZ = (hi.Z - lo.Z) * 0.5
	local offset = V(-(lo.X + hi.X) * 0.5, -HOLD_PALM - lo.Y, math.min(halfZ, HOLD_CLEAR) - hi.Z)
	return CFrame.new(offset) * rotation
end

-- Resizes a model for holding it (see HeldSize).
function Shared.FitToHold(model: Model)
	local current = Local.LargestDimension(model)
	if current > 1e-3 then
		local held = Shared.HeldSize(current)
		if held < current then
			model:ScaleTo(model:GetScale() * held / current)
		end
	end
end

function Shared.AttachHeldModel(model: Model, handle: BasePart)
	local offset = model:GetAttribute("HeldOffset")
	assert(typeof(offset) == "CFrame", "Held model has no prepared offset")
	model:PivotTo(handle.CFrame * offset)
	for _, instance in model:GetDescendants() do
		if instance:IsA("BasePart") then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = instance
			weld.Parent = instance
		end
	end
end

-- Clones the creature at its normal size (grown by its size and recoloured for its mutation
-- when `id` is a variant key), into `parent` (default workspace).
function Shared.Spawn(id: string, parent: Instance?)
	local template = Shared.Template(id)
	if not template then
		return nil
	end
	local creatureId = Shared.BaseId(id) :: string
	local model = template:Clone()
	model.Name = creatureId
	model:SetAttribute("CreatureId", Shared.ResolveId(id) or creatureId)
	model:PivotTo(CFrame.new())
	Shared.ScaleToNormalSize(model, creatureId)
	CreatureVariants.ApplyLook(model, id, true)
	local minX, maxX, front = Local.XExtents(model)

	local self = setmetatable({}, Creature)
	self.model = model
	self.id = creatureId
	self.name = creatureId
	self.length = maxX - minX
	-- Bounding box in model space (head -X, back +Y), for resting it on something centred.
	local boxCf, boxSize = model:GetBoundingBox()
	self.center = boxCf.Position
	self.size = boxSize
	-- The hook sits at the template's MouthPoint, else in the very front of the head.
	local mouthPoint = template:GetAttribute("MouthPoint")
	if typeof(mouthPoint) == "Vector3" then
		self.mouth = mouthPoint * model:GetScale()
		self.mouthPart = Local.NearestPart(model, self.mouth) or front
	else
		self.mouth = V(minX, front and front.Position.Y or 0, 0)
		self.mouthPart = front
	end
	-- Hang it upright when it's built standing (much taller than it is long: golems, ghosts,
	-- seahorses, jellies) or is hooked on top (the mouth point sits more above the middle than in
	-- front of it: anchors, krakens). A template's HangUpright attribute (true/false) overrides.
	local fromCentre = self.mouth - self.center
	local upright = template:GetAttribute("HangUpright")
	if typeof(upright) ~= "boolean" then
		upright = boxSize.Y > boxSize.X * 1.3 or fromCentre.Y > math.abs(fromCentre.X)
	end
	self.toHead = if upright
		then (if boxSize.Z >= boxSize.X then MODEL_TO_HEAD_FRONT else MODEL_TO_HEAD_UPRIGHT)
		elseif boxSize.Z > boxSize.Y * 1.5 then MODEL_TO_HEAD_TOP
		else MODEL_TO_HEAD
	self.tailPeriod = Shared.TailPeriod(creatureId)
	self.phase = math.random() * TAU
	self.clock = 0
	self.lastTime = os.clock()
	Local.Bind(self, model, CFrame.identity, true)
	model.Parent = parent or workspace
	return self
end

-- Wraps a creature model that is already in the world (a pet placed on a plot) so it can be
-- posed with :Pose. Rest poses are taken relative to the model's current pivot; part flags
-- (CanQuery etc.) are left alone.
function Shared.Wrap(model: Model, id: string?)
	local resolved = if typeof(id) == "string" then Shared.ResolveId(id) else nil
	if not resolved then
		resolved = Shared.IdOf(model)
	end
	local creatureId = resolved
	local self = setmetatable({}, Creature)
	self.model = model
	self.id = creatureId
	self.name = creatureId
	self.tailPeriod = if creatureId then Shared.TailPeriod(creatureId) else 1
	self.phase = math.random() * TAU
	self.clock = 0
	self.lastTime = os.clock()
	Local.Bind(self, model, model:GetPivot(), false)
	return self
end

-- Collects the model's parts by group with their rest pose in model space (relative to
-- `frame`), and its joints. `claim` anchors the parts and turns off collisions and queries.
function Local.Bind(self, model: Model, frame: CFrame, claim: boolean)
	local scale = model:GetScale()
	self.parts, self.rests, self.groups, self.cframes = {}, {}, {}, {}
	local taken = {}
	local function add(groupName: string, group: string)
		local m = model:FindFirstChild(groupName)
		if not m then
			return nil
		end
		for _, part in (if m:IsA("BasePart") then { m } else m:GetDescendants()) do
			if part:IsA("BasePart") then
				if claim then
					part.Anchored = true
					part.CanCollide = false
					part.CanQuery = false
					part.CanTouch = false
				end
				table.insert(self.parts, part)
				table.insert(self.rests, frame:ToObjectSpace(part.CFrame))
				table.insert(self.groups, group)
				taken[part] = true
			end
		end
		-- Joint attributes are in unscaled model space.
		local joint = m:GetAttribute("Joint")
		if typeof(joint) == "CFrame" then
			return CFrame.new(joint.Position * scale) * joint.Rotation, Local.NumberAttribute(m, "Side", 1)
		end
		return CFrame.identity, Local.NumberAttribute(m, "Side", 1)
	end
	add("Body", "body")
	self.stockJoint = add("TailStock", "stock")
	-- Fish wag their tail side to side; whales and dolphins beat their flukes up and down.
	self.fluked = model:FindFirstChild("Fluke") ~= nil
	self.finJoint = add(if self.fluked then "Fluke" else "TailFin", "fin")
	self.pecLJoint, self.pecLSide = add("PectoralFinL", "pecL")
	self.pecRJoint, self.pecRSide = add("PectoralFinR", "pecR")
	-- Legs: diagonal pairs (front-left with back-right) paddle together. Each leg also knows
	-- which way it points (hip to the middle of the leg), so walking can swing it fore and aft
	-- about the right axis (legs splayed sideways swing about Y, legs hanging down about Z).
	self.legs = {}
	for _, child in model:GetChildren() do
		if child:IsA("Model") and child.Name:sub(1, 3) == "Leg" then
			local key = "leg:" .. child.Name
			local first = #self.parts + 1
			local joint, side = add(child.Name, key)
			local centre, count = Vector3.zero, 0
			for index = first, #self.parts do
				centre += self.rests[index].Position
				count += 1
			end
			local dir = if count > 0 then centre / count - joint.Position else V(0, -1, 0)
			dir = if dir.Magnitude > 1e-3 then dir.Unit else V(0, -1, 0)
			local foreAxis = dir:Cross(V(1, 0, 0))
			foreAxis = if foreAxis.Magnitude > 1e-3 then foreAxis.Unit else V(0, 0, 1)
			local follow = child:GetAttribute("FollowSegment")
			table.insert(self.legs, {
				key = key,
				joint = joint,
				side = side,
				x = joint.Position.X,
				phase = 0, -- set below, once every leg is known
				foreAxis = foreAxis,
				follow = if typeof(follow) == "string" then "seg:" .. follow else nil,
				-- Turning about the body's long axis this way raises the foot.
				liftSign = if dir.Z > 0 then -1 else 1,
			})
		end
	end
	-- Front or back pair: judged from the middle of the legs, as many templates have their pivot
	-- at the nose (so every hip has X > 0 and they all paddled as back legs).
	if #self.legs > 0 then
		local midX = 0
		for _, leg in self.legs do
			midX += leg.x
		end
		midX /= #self.legs
		for _, leg in self.legs do
			local front = leg.x < midX
			leg.phase = if front == (leg.side > 0) then 0 else math.pi
		end
	end
	-- Many-legged walkers (shrimp, crayfish) walk with a wave running along each side, the two
	-- sides half a cycle apart (the catch paddle keeps the diagonal pairs).
	if #self.legs > 4 then
		local minX, maxX = math.huge, -math.huge
		for _, leg in self.legs do
			minX, maxX = math.min(minX, leg.x), math.max(maxX, leg.x)
		end
		for _, leg in self.legs do
			local t = if maxX > minX then (leg.x - minX) / (maxX - minX) else 0
			leg.walkPhase = (if leg.side > 0 then 0 else math.pi) + t * math.pi * 1.5
		end
	end
	-- Body segments, head to tail.
	local baseId = if self.id then CreatureVariants.BaseOf(self.id) else ""
	self.segmentMotion = SEGMENT_MOTION[baseId]
	self.segments = {}
	while true do
		local name = "Segment" .. (#self.segments + 1)
		local segment = model:FindFirstChild(name)
		if not segment then
			break
		end
		local key = "seg:" .. name
		table.insert(self.segments, {
			key = key,
			joint = add(name, key),
			bendScale = Local.NumberAttribute(segment, "BendScale", 1),
		})
	end
	-- Swinging parts: heads, arms, fins, tail tips that sway (and flail when it thrashes).
	self.swings = {}
	local handled = { Body = true, TailStock = true, TailFin = true, Fluke = true, PectoralFinL = true, PectoralFinR = true }
	for _, child in model:GetChildren() do
		local axis, follow = child:GetAttribute("SwingAxis"), child:GetAttribute("Follow")
		if child:IsA("Model") and (typeof(axis) == "Vector3" or typeof(follow) == "string")
			and not handled[child.Name] and child.Name:sub(1, 3) ~= "Leg" and child.Name:sub(1, 7) ~= "Segment" then
			local key = "swing:" .. child.Name
			local joint = add(child.Name, key)
			local axis2 = child:GetAttribute("SwingAxis2")
			table.insert(self.swings, {
				name = child.Name,
				key = key,
				joint = joint,
				axis = if typeof(axis) == "Vector3" and axis.Magnitude > 0 then axis.Unit else nil,
				deg = rad(Local.NumberAttribute(child, "SwingDegrees", 0)),
				axis2 = if typeof(axis2) == "Vector3" and axis2.Magnitude > 0 then axis2.Unit else nil,
				deg2 = rad(Local.NumberAttribute(child, "SwingDegrees2", 0)),
				speed = Local.NumberAttribute(child, "SwingSpeed", 1),
				phase = Local.NumberAttribute(child, "SwingPhase", 0),
				follow = if typeof(follow) == "string" then follow else nil,
			})
		end
	end
	-- Groups that ride on another's swing go after it.
	table.sort(self.swings, function(a, b)
		return a.follow == nil and b.follow ~= nil
	end)
	-- Anything else (shells, heads, legs, gills, flowers...) moves rigidly with the body.
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and not taken[part] then
			if claim then
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
			end
			table.insert(self.parts, part)
			table.insert(self.rests, frame:ToObjectSpace(part.CFrame))
			table.insert(self.groups, "body")
		end
	end
	self.effects = CreatureEffects.Bind(model, baseId, frame, self.parts, self.rests)
end

function Local.Around(joint: CFrame, rotation: CFrame): CFrame
	return joint * rotation * joint:Inverse()
end

-- Poses the creature with its mouth on `mouthCFrame` and moves its tail and fins.
-- `thrash` 0..1: how hard it fights (bigger, faster beats and a body flip about the mouth).
function Creature:Place(mouthCFrame: CFrame, thrash: number?)
	-- 0 calm .. 1 hooked and fighting; up to 2 for the wild fights before a big haul.
	thrash = math.clamp(thrash or 0, 0, 2)
	local now = os.clock()
	local dt = math.min(now - self.lastTime, 0.1)
	self.lastTime = now
	local speed = 1 + (THRASH_SPEED - 1) * thrash
	self.clock += dt * speed * TAU / self.tailPeriod
	local beat = self.clock + self.phase

	local bend = CFrame.Angles(rad(BODY_BEND) * thrash * sin(beat + math.pi), 0, 0)
	self:Pose(mouthCFrame * bend * (self.toHead or MODEL_TO_HEAD) * CFrame.new(-self.mouth), thrash, nil, true)
end

-- Poses the creature with its model frame (head -X, back +Y) at `base`. `thrash` as in :Place.
-- `gait` (optional) drives the legs for walking: { stride = radians of leg cycle, swing = degrees
-- fore/aft, lift = degrees the foot rises while it swings forward }.
function Creature:Pose(base: CFrame, thrash: number?, gait: { stride: number, swing: number, lift: number? }?, ticked: boolean?)
	thrash = math.clamp(thrash or 0, 0, 2)
	if not ticked then
		local now = os.clock()
		local dt = math.min(now - self.lastTime, 0.1)
		self.lastTime = now
		self.clock += dt * (self.tempo or 1) * (1 + (THRASH_SPEED - 1) * thrash) * TAU / self.tailPeriod
	end
	local beat = self.clock + self.phase
	local swing = 1 + (THRASH_SWING - 1) * thrash

	-- Tail: side to side for fish, up and down for flukes.
	local function tailRotation(degrees: number, lag: number): CFrame
		local a = rad(degrees * swing) * sin(beat - lag)
		return if self.fluked then CFrame.Angles(0, 0, a * 0.65) else CFrame.Angles(0, a, 0)
	end
	local stockX = if self.stockJoint then Local.Around(self.stockJoint, tailRotation(STOCK_SWING, 0)) else CFrame.identity
	local finX = stockX
	if self.finJoint then
		finX = stockX * Local.Around(self.finJoint, tailRotation(FIN_SWING, FIN_LAG))
	end
	local pec = rad(PEC_SWING * swing) * (0.5 + 0.5 * sin(beat * 0.6))
	local function pecRotation(joint: CFrame?, side: number?): CFrame
		if not joint then
			return CFrame.identity
		end
		return Local.Around(joint, if self.fluked then CFrame.Angles(pec * 0.4 * (side or 1), 0, 0) else CFrame.Angles(0, pec * (side or 1), 0))
	end
	local transforms = {
		body = base,
		stock = base * stockX,
		fin = base * finX,
		pecL = base * pecRotation(self.pecLJoint, self.pecLSide),
		pecR = base * pecRotation(self.pecRJoint, self.pecRSide),
	}
	-- Each segment inherits the previous bend, so the wave travels from the root to the tip.
	local chain = CFrame.identity
	local count = #self.segments
	local motion = self.segmentMotion
	local lag = if motion then motion.lag else SEG_LAG
	local yaw = if motion then motion.yaw else rad(SEG_SWING) * 0.3
	local pitch = if motion then motion.pitch else rad(SEG_SWING)
	local strength = if motion then 1 + 0.55 * thrash else swing
	local pitchLead = if motion then 0.8 else 0
	for i, seg in self.segments do
		local phase = beat * 1.3 - i * lag
		local amplitude = strength * (0.6 + 0.8 * i / count) * seg.bendScale
		local rotation = CFrame.Angles(0, yaw * amplitude * sin(phase), pitch * amplitude * sin(phase + pitchLead))
		chain = chain * Local.Around(seg.joint, rotation)
		transforms[seg.key] = base * chain
	end
	-- Legs paddle about the hip: fore and aft with a little in and out, harder when thrashing.
	if #self.legs > 0 then
		if gait then
			-- Walking: the foot sweeps back along the ground, then lifts and swings forward.
			local legSwing, legLift = rad(gait.swing), rad(gait.lift or 0)
			for _, leg in self.legs do
				local a = gait.stride + (leg.walkPhase or leg.phase)
				local fore = CFrame.fromAxisAngle(leg.foreAxis, -legSwing * sin(a))
				local lift = CFrame.Angles(leg.liftSign * legLift * math.max(0, math.cos(a)), 0, 0)
				local parent = transforms[leg.follow] or base
				transforms[leg.key] = parent * Local.Around(leg.joint, lift * fore)
			end
		else
			local legSwing = rad(LEG_SWING) * (0.35 + 0.65 * thrash)
			for _, leg in self.legs do
				local a = beat * LEG_SPEED + leg.phase
				local parent = transforms[leg.follow] or base
				transforms[leg.key] = parent * Local.Around(leg.joint, CFrame.Angles(legSwing * 0.35 * leg.side * math.cos(a), 0, legSwing * sin(a)))
			end
		end
	end
	-- Swinging parts: a slow sway when calm, flailing when it thrashes.
	if #self.swings > 0 then
		local amp = 0.6 + 1.2 * thrash
		local swung = {}
		for _, sw in self.swings do
			local a = beat * sw.speed + sw.phase
			local r = CFrame.identity
			if sw.axis then
				r = CFrame.fromAxisAngle(sw.axis, sw.deg * amp * sin(a))
			end
			if sw.axis2 then
				r = r * CFrame.fromAxisAngle(sw.axis2, sw.deg2 * amp * math.cos(a * 0.83))
			end
			local x = Local.Around(sw.joint, r)
			if sw.follow and swung[sw.follow] then
				x = swung[sw.follow] * x
			end
			swung[sw.name] = x
			transforms[sw.key] = base * x
		end
	end
	for i, part in self.parts do
		self.cframes[i] = transforms[self.groups[i]] * self.rests[i]
	end
	if self.effects then
		CreatureEffects.Step(self.effects, self.cframes, os.clock() + self.phase)
	end
	workspace:BulkMoveTo(self.parts, self.cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

function Creature:Destroy()
	self.model:Destroy()
end

return Shared
