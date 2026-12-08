-- Builds themed dressing on the river-facing side of each stage's outer bank (y 9..36).
-- Usage: require(clone).buildStage(stageFolder) ; output in <Stage>.Decorations.WallDressing
local M = {}
M.CAP_BOTTOM = 32
M.FLOOR = 9
local CHECKER = "rbxassetid://6372755229"

local function rgb(r,g,b) return Color3.fromRGB(r,g,b) end

M.themes = {
  ["Fishing Pond"]      = { drip = true, accents = {}, leaf = rgb(88,160,64), flowers = { rgb(255,220,70), rgb(255,255,255) } },
  ["River Valley"]      = { drip = true, accents = {}, leaf = rgb(60,135,62), flowers = { rgb(170,110,230), rgb(255,255,255) } },
  ["Tropical Ocean"]    = { drip = true, accents = { shell = 5 }, leaf = rgb(150,180,80), flowers = { rgb(255,90,140) } },
  ["Coral Reef"]        = { drip = true, accents = { coral = 7 } },
  ["Murky Swamp"]       = { drip = true, accents = { fungus = 5 }, ledgeTop = "shroom", leaf = rgb(96,120,60), stoneMoss = true },
  ["Frozen Tundra"]     = { drip = true, accents = {} },
  ["Volcanic Waters"]   = { drip = true, accents = { lava = 5 } },
  ["Prehistoric World"] = { drip = true, accents = { fossil = 4 }, leaf = rgb(70,140,50), flowers = { rgb(255,150,60) } },
  ["Ancient Atlantis"]  = { drip = false, trim = true, pilasterEvery = 40, accents = { seaweed = 6 } },
  ["The Abyss"]         = { drip = true, accents = { kelp = 6, dots = 5 } },
  ["Lunar Lagoon"]      = { drip = true, accents = {} }, -- 2026-12-04: no gems; WallBoulder patches added by hand
  ["Future Falls"]      = { drip = false, panels = 16, stripTop = rgb(255,130,20), stripBottom = rgb(0,150,255), accents = { circuit = 5, falls = 2 } },
  ["Viking Fjords"]     = { drip = true, accents = { rune = 4 } },
  ["Pirates Paradise"]  = { drip = true, accents = { treasure = 4, shell = 3 } },
  ["Samurai Springs"]   = { drip = true, accents = { masonry = 5 } },
}

local function checker(p)
  for _,f in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right, Enum.NormalId.Top } do
    local t = Instance.new("Texture")
    t.Texture = CHECKER; t.Face = f; t.StudsPerTileU = 8; t.StudsPerTileV = 8
    t.Color3 = Color3.new(0,0,0); t.Transparency = 0.8; t.Parent = p
  end
end

-- side: { faceZ, n, x0, x1, folder, rng }
local function box(side, name, cx, y0, y1, w, out, inset, color, opt)
  opt = opt or {}
  local p = Instance.new("Part")
  p.Name = name
  p.Anchored = true; p.CanCollide = false; p.CanTouch = false; p.CanQuery = false
  p.Material = opt.material or Enum.Material.Plastic
  if opt.studs then p.MaterialVariant = "Studs" end
  p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
  p.Size = Vector3.new(w, y1 - y0, out + inset)
  local cz = side.faceZ + side.n * (out - inset) / 2 + side.n * (opt.push or 0)
  p.CFrame = CFrame.new(cx, (y0 + y1) / 2, cz)
  p.Color = color
  if opt.transparency then p.Transparency = opt.transparency end
  if opt.checker then checker(p) end
  p.Parent = side.folder
  return p
end

local function vary(c, rng, amt)
  local h, s, v = c:ToHSV()
  return Color3.fromHSV(h, s, math.clamp(v + rng:NextNumber(-amt, amt), 0, 1))
end

-- ===== accents =====
local A = {}

function A.vine(side, x, yTop, th)
  local rng = side.rng
  local len = rng:NextInteger(9, 17)
  local leaf = th.leaf or rgb(80,150,60)
  box(side, "Vine", x, yTop - len, yTop, 1.2, 1.0, 0.2, vary(leaf, rng, 0.08) :Lerp(rgb(60,90,40), 0.35))
  local y, flip = yTop - 1.5, 1
  while y > yTop - len + 0.5 do
    local lx = x + flip * 1.3
    local col = vary(leaf, rng, 0.1)
    local isFlower = th.flowers and rng:NextNumber() < 0.28
    if isFlower then
      local fc = th.flowers[rng:NextInteger(1, #th.flowers)]
      box(side, "Flower", lx, y - 0.9, y + 0.9, 1.8, 1.6, 0.1, fc)
      box(side, "FlowerEye", lx, y - 0.35, y + 0.35, 0.7, 1.8, 0.1, rgb(255,200,60))
    else
      box(side, "Leaf", lx, y - 0.7, y + 0.7, 2.2, 1.5, 0.1, col)
    end
    flip = -flip
    y -= rng:NextNumber(2.2, 3.2)
  end
end

function A.shell(side, x, yTop, th)
  local rng = side.rng
  local y = rng:NextNumber(14, math.min(26, yTop - 3))
  local c = ({ rgb(255,205,200), rgb(255,240,220), rgb(250,180,140) })[rng:NextInteger(1,3)]
  box(side, "Shell", x, y - 0.9, y + 0.9, 2.2, 0.5, 0.2, c)
  box(side, "ShellTop", x, y + 0.9, y + 1.5, 1.4, 0.45, 0.2, c)
  for i = -1, 1 do
    box(side, "ShellRib", x + i * 0.6, y - 0.9, y + 1.2, 0.2, 0.6, 0.1, c:Lerp(rgb(160,100,90), 0.4))
  end
end

function A.coral(side, x, yTop, th)
  local rng = side.rng
  local pal = th.coralColors or { rgb(255,140,40), rgb(150,80,220), rgb(255,215,60), rgb(40,190,190) }
  local c = pal[rng:NextInteger(1, #pal)]
  local y = rng:NextNumber(13, 25)
  box(side, "CoralBase", x, y, y + 2.4, 4.4, 2, 0.2, c, { studs = true })
  local n = rng:NextInteger(3, 4)
  for i = 1, n do
    local bx = x + (i - (n + 1) / 2) * 1.5
    local h = rng:NextNumber(2.5, 5.5)
    local out = rng:NextNumber(1.4, 2.6)
    box(side, "CoralBranch", bx, y + 2.4, y + 2.4 + h, 1.1, out, 0.1, c)
    box(side, "CoralTip", bx, y + 2.4 + h, y + 3.4 + h, 1.4, out + 0.1, 0.1, c:Lerp(Color3.new(1,1,1), 0.35))
  end
end

function A.moss(side, x, yTop, th)
  local rng = side.rng
  local len = rng:NextInteger(8, 16)
  local c = rgb(104,128,66)
  box(side, "MossStrand", x, yTop - len, yTop, 1.2, 0.7, 0.2, vary(c, rng, 0.06))
  local y = yTop - 2
  while y > yTop - len + 1 do
    box(side, "MossClump", x + rng:NextNumber(-0.5, 0.5), y - 0.7, y + 0.7, 2, 1.1, 0.1, vary(c, rng, 0.08))
    y -= rng:NextNumber(3, 4.5)
  end
  box(side, "MossTip", x, yTop - len - 1.2, yTop - len, 0.6, 0.5, 0.1, c)
end

function A.fungus(side, x, yTop, th)
  local rng = side.rng
  local y = rng:NextNumber(14, 24)
  local c = rgb(212,176,120)
  box(side, "Shelf", x, y, y + 0.7, 3.6, 2.2, 0.2, c)
  box(side, "ShelfRim", x, y + 0.7, y + 1, 3.0, 2.3, 0.1, c:Lerp(rgb(255,240,200), 0.4))
  box(side, "Shelf", x + 1.4, y + 2, y + 2.6, 2.4, 1.6, 0.2, c)
  box(side, "Shelf", x - 1.1, y - 1.8, y - 1.3, 2, 1.3, 0.2, c:Lerp(rgb(150,110,70), 0.3))
end

function A.icicle(side, x, yTop, th)
  local rng = side.rng
  local c = rgb(190,228,246)
  local tiers = { { 2.4, 2.4 }, { 1.6, 2 }, { 0.9, 1.6 } }
  if rng:NextNumber() < 0.4 then table.remove(tiers, 2) end
  local y = yTop
  for i, t in tiers do
    local w, h = t[1], t[2] * rng:NextNumber(0.9, 1.4)
    box(side, "Icicle", x, y - h, y, w, w, 0.1, c:Lerp(Color3.new(1,1,1), (i - 1) * 0.15), { transparency = 0.1, material = Enum.Material.Ice })
    y -= h
  end
end

function A.lava(side, x, yTop, th)
  local rng = side.rng
  local y = yTop - rng:NextNumber(0.5, 2)
  local bottom = M.FLOOR + rng:NextNumber(1, 6)
  local cx = x
  local c = rgb(255,120,30)
  while y > bottom do
    local h = math.min(rng:NextNumber(2.5, 4.5), y - bottom)
    box(side, "LavaSeam", cx, y - h, y, 0.8, 0.1, 0.3, c, { material = Enum.Material.Neon })
    box(side, "LavaGlow", cx, y - h - 0.2, y + 0.2, 1.8, 0.05, 0.3, rgb(140,50,20))
    y -= h
    local nx = cx + rng:NextNumber(-1.4, 1.4)
    if y > bottom then
      box(side, "LavaSeam", (cx + nx) / 2, y - 0.4, y + 0.4, math.abs(nx - cx) + 0.8, 0.1, 0.3, c, { material = Enum.Material.Neon })
    end
    cx = nx
  end
end

function A.fossil(side, x, yTop, th)
  local rng = side.rng
  local y = rng:NextNumber(15, 24)
  local c = rgb(236,226,200)
  local len = rng:NextNumber(4.5, 6.5)
  local parts = { box(side, "Bone", x, y - 0.4, y + 0.4, len, 0.25, 0.2, c) }
  for _, s in { -1, 1 } do
    table.insert(parts, box(side, "BoneKnob", x + s * len / 2, y + 0.1, y + 1.1, 1.1, 0.3, 0.2, c))
    table.insert(parts, box(side, "BoneKnob", x + s * len / 2, y - 1.1, y - 0.1, 1.1, 0.3, 0.2, c))
  end
  -- tilt the bone within the wall plane (about the face normal) so they don't all lie flat
  local ang = rng:NextNumber(20, 70) * (rng:NextNumber() < 0.5 and -1 or 1)
  if rng:NextNumber() < 0.2 then ang = rng:NextNumber(-10, 10) end
  local pivot = CFrame.new(x, y, side.faceZ)
  local rot = pivot * CFrame.Angles(0, 0, math.rad(ang)) * pivot:Inverse()
  for _, p in parts do p.CFrame = rot * p.CFrame end
end

local function riser(side, x, name, c, opt)
  local rng = side.rng
  local h = rng:NextInteger(7, 13)
  local y, cx = M.FLOOR, x
  local seg = 0
  while y < M.FLOOR + h do
    local sh = math.min(rng:NextNumber(2, 3), M.FLOOR + h - y)
    seg += 1
    box(side, name, cx, y, y + sh, 1, 0.9, 0.1, vary(c, rng, 0.06), opt)
    y += sh
    cx += (seg % 2 == 0 and 0.6 or -0.6)
  end
  box(side, name .. "Tip", cx, y, y + 0.8, 0.6, 0.7, 0.1, c, opt)
end

function A.seaweed(side, x) riser(side, x, "Seaweed", rgb(62,150,112)) ; riser(side, x + 1.6, "Seaweed", rgb(80,170,120)) end
function A.kelp(side, x) riser(side, x, "GlowKelp", rgb(70,220,170), { material = Enum.Material.Neon }) end

-- glowing crystal shards set into the wall face (Lunar Lagoon)
function A.gem(side, x, yTop, th)
  local rng = side.rng
  local y = rng:NextNumber(14, math.min(22, yTop - 6))
  local c = ({ rgb(40,235,170), rgb(70,190,255), rgb(255,70,190) })[rng:NextInteger(1,3)]
  box(side, "GemSocket", x, y - 3, y + 3, 8, 0.2, 0.2, side.dirt:Lerp(Color3.new(0,0,0), 0.25), { studs = true })
  box(side, "Gem", x, y - 2.4, y + 3.4, 2.4, 1.2, 0.2, c, { material = Enum.Material.Neon })
  box(side, "Gem", x - 2.2, y - 2.4, y + 1, 1.8, 0.9, 0.2, c:Lerp(Color3.new(0,0,0), 0.12), { material = Enum.Material.Neon })
  box(side, "Gem", x + 2.2, y - 2.4, y + 2, 1.8, 1, 0.2, c, { material = Enum.Material.Neon })
end

-- right-angled neon circuit trace ending in square pads (Future Falls)
function A.circuit(side, x, yTop, th)
  local rng = side.rng
  local c = rng:NextNumber() < 0.6 and rgb(255,130,20) or rgb(0,150,255)
  local y = yTop - rng:NextNumber(1, 3)
  local bottom = M.FLOOR + rng:NextNumber(3, 8)
  local cx = x
  box(side, "CircuitPad", cx, y - 0.6, y + 0.6, 1.6, 0.15, 0.2, c, { material = Enum.Material.Neon })
  while y > bottom do
    local h = math.min(rng:NextNumber(3, 6), y - bottom)
    box(side, "Circuit", cx, y - h, y, 0.5, 0.1, 0.2, c, { material = Enum.Material.Neon })
    y -= h
    if y > bottom + 2 then
      local nx = cx + (rng:NextNumber() < 0.5 and -1 or 1) * rng:NextNumber(2, 4)
      box(side, "Circuit", (cx + nx) / 2, y - 0.25, y + 0.25, math.abs(nx - cx) + 0.5, 0.1, 0.2, c, { material = Enum.Material.Neon })
      cx = nx
    end
  end
  box(side, "CircuitPad", cx, y - 0.8, y + 0.8, 1.6, 0.15, 0.2, c, { material = Enum.Material.Neon })
end

-- glowing waterfall: dark outlet under the cap, glass sheet with neon streaks, splash pool on the inner bank
function A.falls(side, x, yTop, th)
  local w = 12
  local water = rgb(70,190,255)
  box(side, "FallsOutlet", x, yTop - 2, yTop, w + 2, 0.6, 0.2, side.dirt:Lerp(Color3.new(0,0,0), 0.35), { studs = true })
  local sheet = box(side, "Falls", x, M.FLOOR, yTop - 1, w, 0.5, 0.2, water, { material = Enum.Material.Glass, transparency = 0.2 })
  for _, dx in { -4.2, -1.4, 1.6, 4.4 } do
    box(side, "FallsStreak", x + dx, M.FLOOR, yTop - 1.4, 0.4, 0.55, 0.1, rgb(0,150,255), { material = Enum.Material.Neon })
  end
  local pool = box(side, "FallsPool", x, M.FLOOR - 0.1, M.FLOOR + 0.25, w + 4, 5, 0, water, { material = Enum.Material.Glass, transparency = 0.15 })
  box(side, "FallsRim", x, M.FLOOR - 0.1, M.FLOOR + 0.2, w + 5, 5.5, 0, rgb(255,130,20), { material = Enum.Material.Neon })
  local pe = Instance.new("ParticleEmitter")
  pe.Name = "Flow"; pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
  pe.Color = ColorSequence.new(rgb(150,230,255)); pe.LightEmission = 0.8
  pe.Size = NumberSequence.new(0.6, 0.2); pe.Transparency = NumberSequence.new(0.3, 1)
  pe.Lifetime = NumberRange.new(1.2, 1.8); pe.Rate = 18; pe.Speed = NumberRange.new(0)
  pe.Acceleration = Vector3.new(0, -12, 0); pe.Parent = sheet
  local mist = Instance.new("ParticleEmitter")
  mist.Name = "Mist"; mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
  mist.Color = ColorSequence.new(rgb(180,235,255)); mist.LightEmission = 0.4
  mist.Size = NumberSequence.new(1.5, 4); mist.Transparency = NumberSequence.new(0.7, 1)
  mist.Lifetime = NumberRange.new(1.5, 2.5); mist.Rate = 6; mist.Speed = NumberRange.new(1, 2)
  mist.SpreadAngle = Vector2.new(40, 40); mist.Parent = pool
end

-- flat stroke in the wall plane, centred at (x, y), `len` long, rotated `ang` degrees about the face normal
local function stroke(side, name, x, y, len, w, out, ang, color, opt)
  local p = box(side, name, x, y - len / 2, y + len / 2, w, out, 0.2, color, opt)
  local face = CFrame.new(x, y, side.faceZ)
  p.CFrame = face * CFrame.Angles(0, 0, math.rad(ang)) * face:Inverse() * p.CFrame
  return p
end

-- a short inscription of red-painted runes (Viking Fjords)
local RUNES = {
  { {0,0,5,0}, {0.8,1.5,2,-45}, {0.8,0.2,2,-45} },          -- fehu
  { {0,0,5,0}, {-0.75,1.7,2,-45}, {0.75,1.7,2,45} },        -- tiwaz
  { {0,0,5,0}, {-0.75,1.2,2,45}, {0.75,1.2,2,-45} },        -- algiz
  { {0,0,5,40}, {0,0,5,-40} },                              -- gebo
  { {-0.6,1.4,2.4,-40}, {0,0,2.4,40}, {0.6,-1.4,2.4,-40} }, -- sowilo
  { {-0.9,0,5,0}, {0.9,0,5,0}, {0,0.6,2.6,-50} },           -- mannaz
}
function A.rune(side, x, yTop, th)
  local rng = side.rng
  local y = rng:NextNumber(17, math.min(23, yTop - 4))
  local paint = rgb(178,58,46)
  local n = rng:NextInteger(3, 4)
  for i = 1, n do
    local rx = x + (i - (n + 1) / 2) * 3.4
    for _, s in RUNES[rng:NextInteger(1, #RUNES)] do
      stroke(side, "Rune", rx + s[1], y + s[2], s[3], 0.45, 0.06, s[4], paint)
    end
  end
  box(side, "RuneLine", x, y - 3.3, y - 2.95, n * 3.4, 0.06, 0.2, paint)
end

-- gold coins and a gem set into the wall (Pirates Paradise)
function A.treasure(side, x, yTop, th)
  local rng = side.rng
  local y = rng:NextNumber(13, math.min(24, yTop - 3))
  local gold = rgb(255,202,52)
  for i = 1, rng:NextInteger(5, 7) do
    local d = rng:NextNumber(0.9, 1.4)
    local cy = y + rng:NextNumber(-1.4, 1.4)
    local p = box(side, "Coin", x + rng:NextNumber(-2.2, 2.2), cy - d / 2, cy + d / 2, d, 0.15, 0.2, i % 2 == 0 and gold or gold:Lerp(rgb(200,140,30), 0.3))
    p.Size = Vector3.new(p.Size.Z, d, d); p.Shape = Enum.PartType.Cylinder
    p.CFrame = CFrame.new(p.Position) * CFrame.Angles(0, math.rad(90), 0)
  end
  local gem = ({ rgb(220,40,60), rgb(40,200,110), rgb(60,120,255) })[rng:NextInteger(1, 3)]
  stroke(side, "Gem", x + rng:NextNumber(-1, 1), y + 0.4, 1.2, 1.2, 0.3, 45, gem)
end

-- ishigaki-style dry stone patch at the wall foot (Samurai Springs)
function A.masonry(side, x, yTop, th)
  local rng = side.rng
  local w = rng:NextInteger(10, 16)
  local top = M.FLOOR + rng:NextInteger(6, 11)
  local y = M.FLOOR
  local row = 0
  while y < top - 0.5 do
    local h = math.min(rng:NextNumber(1.6, 2.4), top - y)
    local inset = row * 0.6
    local cx = x - w / 2 + inset
    local right = x + w / 2 - inset
    while cx < right - 0.6 do
      local bw = math.min(rng:NextNumber(2, 3.6), right - cx)
      box(side, "Stone", cx + bw / 2, y + 0.12, y + h - 0.12, bw - 0.24, 0.35, 0.2, vary(rgb(168,164,156), rng, 0.08), { studs = bw > 1.5 })
      cx += bw
    end
    y += h; row += 1
  end
end

function A.dots(side, x, yTop, th)
  local rng = side.rng
  local y = rng:NextNumber(14, 28)
  for i = 1, rng:NextInteger(3, 5) do
    local c = rng:NextNumber() < 0.6 and rgb(90,230,255) or rgb(190,120,255)
    local s = rng:NextNumber(0.5, 0.9)
    local dx, dy = rng:NextNumber(-2, 2), rng:NextNumber(-2, 2)
    box(side, "GlowDot", x + dx, y + dy - s / 2, y + dy + s / 2, s, 0.15, 0.1, c, { material = Enum.Material.Neon })
  end
end

-- small grass-topped ledge jutting from the wall, with tufts / flowers / glowing shrooms on top
-- itemBox: thing standing on a ledge/bank, centred `c` studs out from the face, `d` deep
local function itemBox(side, name, x, y0, y1, w, c, d, color, opt)
  return box(side, name, x, y0, y1, w, c + d / 2, -(c - d / 2), color, opt)
end
function A.ledge(side, x, yTop, th)
  local rng = side.rng
  local w = ({6, 8, 12})[rng:NextInteger(1, 3)]
  local y = math.floor(rng:NextNumber(15, math.min(25, yTop - 5)))
  local out = 3
  box(side, "Ledge", x, y - 3, y, w, out - 0.2, 0.2, side.dirt, { studs = true, checker = true })
  box(side, "LedgeTop", x, y, y + 1, w + 0.2, out, 0.2, side.cap, { studs = true, checker = true })
  box(side, "LedgeDrip", x - w / 4, y - 4, y - 3, w / 2, out - 0.6, 0.2, side.dirt:Lerp(Color3.new(0,0,0), 0.08), { studs = true })
  local leaf = th.leaf or rgb(90,150,60)
  local items = math.max(2, math.floor(w / 2.5))
  for i = 1, items do
    local ix = x - w / 2 + (i - 0.5) * (w / items) + rng:NextNumber(-0.3, 0.3)
    local c = rng:NextNumber(1.1, 1.9)
    local yb = y + 1
    if th.ledgeTop == "shroom" then
      local h = rng:NextNumber(0.9, 2.0)
      itemBox(side, "ShroomStem", ix, yb, yb + h, 0.5, c, 0.5, rgb(226,216,190))
      itemBox(side, "ShroomCap", ix, yb + h, yb + h + 0.6, 1.6, c, 1.6, rgb(110,230,190), { material = Enum.Material.Neon })
      itemBox(side, "ShroomCap", ix, yb + h + 0.6, yb + h + 0.9, 0.9, c, 0.9, rgb(170,245,215), { material = Enum.Material.Neon })
    elseif th.flowers and rng:NextNumber() < 0.55 then
      local fc = th.flowers[rng:NextInteger(1, #th.flowers)]
      local h = rng:NextNumber(1.2, 2)
      itemBox(side, "Stem", ix, yb, yb + h, 0.35, c, 0.35, leaf)
      itemBox(side, "Leaf", ix + 0.4, yb + h * 0.4, yb + h * 0.4 + 0.4, 0.7, c, 0.5, leaf)
      itemBox(side, "Bloom", ix, yb + h, yb + h + 1.1, 1.2, c, 1.2, fc)
      itemBox(side, "BloomEye", ix, yb + h + 0.35, yb + h + 0.75, 0.5, c, 1.3, rgb(255,200,60))
    else
      for b = -1, 1 do
        local h = rng:NextNumber(1.1, 2.2)
        itemBox(side, "Blade", ix + b * 0.45, yb, yb + h, 0.35, c + b * 0.25, 0.35, leaf:Lerp(Color3.new(1,1,1), rng:NextNumber(0, 0.15)))
      end
    end
  end
end

-- flower clump standing on the inner bank against the wall foot
function A.flowerbed(side, x, yTop, th)
  local rng = side.rng
  local leaf = th.leaf or rgb(90,150,60)
  local w = rng:NextInteger(5, 8)
  box(side, "Clump", x, M.FLOOR, M.FLOOR + 1.2, w, 2.4, 0, leaf:Lerp(Color3.new(0,0,0), 0.12), { studs = true })
  box(side, "Clump", x + 0.5, M.FLOOR + 1.2, M.FLOOR + 2, w - 2, 1.6, 0, leaf, { studs = true })
  local flowers = th.flowers or { rgb(255,255,255) }
  for i = 1, w - 1 do
    local fx = x - w / 2 + i + rng:NextNumber(-0.25, 0.25)
    local h = rng:NextNumber(1.6, 3.2)
    local c = rng:NextNumber(0.8, 2.0)
    itemBox(side, "Stem", fx, M.FLOOR + 1.2, M.FLOOR + 1.2 + h, 0.35, c, 0.35, leaf)
    itemBox(side, "Bloom", fx, M.FLOOR + 1.2 + h, M.FLOOR + 2.2 + h, 1.1, c, 1.1, flowers[rng:NextInteger(1, #flowers)])
    itemBox(side, "BloomEye", fx, M.FLOOR + 1.5 + h, M.FLOOR + 1.9 + h, 0.45, c, 1.2, rgb(255,200,60))
  end
end

-- bevelled stone set into the wall face
function A.stone(side, x, yTop, th)
  local rng = side.rng
  local w, h = rng:NextInteger(3, 6), rng:NextInteger(3, 4)
  local y = rng:NextNumber(12, math.min(25, yTop - h - 1))
  local c = rgb(140,138,132):Lerp(side.dirt, 0.15)
  box(side, "Stone", x, y, y + h, w, 1.2, 0.3, c, { studs = true })
  box(side, "StoneTop", x, y + h, y + h + 0.5, w - 0.6, 0.9, 0.2, c:Lerp(Color3.new(1,1,1), 0.2), { studs = w > 3 })
  box(side, "Stone", x + w / 2 + 0.6, y - 0.2, y + 1.4, 1.6, 0.8, 0.3, c:Lerp(Color3.new(0,0,0), 0.08), { studs = true })
  if th.stoneMoss then box(side, "StoneMoss", x - 0.4, y + h + 0.5, y + h + 0.8, w - 1.4, 0.8, 0.2, rgb(104,128,66)) end
end

-- ===== drips =====
-- sci-fi panelled wall face: dark seams every `panels` studs, mid seam, neon strip under the cap and at the foot
local function panelWall(side, th)
  local seam = side.dirt:Lerp(Color3.new(0,0,0), 0.45)
  local len = side.x1 - side.x0
  local mid = (side.x0 + side.x1) / 2
  box(side, "NeonStrip", mid, 30.4, 31.2, len, 0.15, 0.2, th.stripTop, { material = Enum.Material.Neon })
  box(side, "NeonStrip", mid, M.FLOOR + 1.2, M.FLOOR + 1.6, len, 0.15, 0.2, th.stripBottom, { material = Enum.Material.Neon })
  box(side, "PanelSeam", mid, 20.3, 20.9, len, 0.1, 0.2, seam)
  local x = side.x1 - th.panels
  while x > side.x0 + 1 do
    box(side, "PanelSeam", x, M.FLOOR, 30.4, 0.6, 0.1, 0.2, seam)
    x -= th.panels
  end
end

local function drips(side, capColor)
  local rng = side.rng
  local cells = math.floor((side.x1 - side.x0) / 4)
  local lens, prev = {}, 1
  for i = 1, cells do
    local L
    repeat
      local r = rng:NextNumber()
      L = (r < 0.18 and 0) or (r < 0.55 and 1) or (r < 0.88 and 2) or 3
    until not (L == 3 and prev == 3) and not (L == 0 and prev == 0)
    lens[i] = L; prev = L
  end
  local i = 1
  while i <= cells do
    local L = lens[i]
    local run = 1
    if i < cells and lens[i + 1] == L and rng:NextNumber() < 0.5 then run = 2 end
    if L > 0 then
      local xr = side.x1 - (i - 1) * 4
      local xl = xr - run * 4
      box(side, "GrassDrip", (xl + xr) / 2, M.CAP_BOTTOM - 4 * L - 0.05, M.CAP_BOTTOM, run * 4 + 0.1, 0.05, 4, capColor, { studs = true, checker = true })
    end
    i += run
  end
  return lens
end

function M.buildStage(stage)
  local name = stage.Name:gsub("%s*%(Stage %d+%)", "")
  local th = M.themes[name]
  assert(th, "no theme for " .. name)
  local deco = stage:FindFirstChild("Decorations")
  local old = deco:FindFirstChild("WallDressing"); if old then old:Destroy() end
  local root = Instance.new("Folder"); root.Name = "WallDressing"
  local stats = {}
  for sideName, def in { NorthBank = { faceZ = -170, n = -1 }, SouthBank = { faceZ = -301, n = 1 } } do
    local bank = stage.Banks[sideName]
    local dirt, cap
    for _, p in bank:GetChildren() do
      if p.Name == "DirtWall" and p.Position.Y > 10 then dirt = p end
      if p.Name == "GrassTop" and p.Position.Y > 30 then cap = p end
    end
    local f = Instance.new("Folder"); f.Name = sideName
    local side = { faceZ = def.faceZ, n = def.n, x0 = dirt.Position.X - dirt.Size.X / 2, x1 = dirt.Position.X + dirt.Size.X / 2,
      dirt = dirt.Color, cap = cap.Color, folder = f, rng = Random.new(#name * 1000 + (def.n > 0 and 7 or 3) + (stage:GetAttribute("StageNumber") or 0) * 31) }
    local lens = th.drip and drips(side, cap.Color) or nil
    if th.panels then panelWall(side, th) end
    if th.trim then
      box(side, "Trim", (side.x0 + side.x1) / 2, 30.8, 32, side.x1 - side.x0, 0.6, 0.2, cap.Color, { studs = true, checker = true })
    end
    local pil = {}
    if th.pilasterEvery then
      local x = side.x1 - th.pilasterEvery / 2
      while x > side.x0 + 4 do
        table.insert(pil, x)
        box(side, "Pilaster", x, M.FLOOR + 1.6, 30.8, 3.6, 1.2, 0.2, cap.Color, { studs = true, checker = true })
        box(side, "PilasterBase", x, M.FLOOR, M.FLOOR + 1.6, 5.2, 1.8, 0.2, cap.Color, { studs = true })
        box(side, "PilasterCap", x, 29.6, 31.2, 5.2, 1.8, 0.2, cap.Color, { studs = true })
        for _, dx in { -0.9, 0.9 } do
          box(side, "Flute", x + dx, M.FLOOR + 2.4, 29, 0.4, 1.3, 0.1, cap.Color:Lerp(Color3.new(0,0,0), 0.15))
        end
        x -= th.pilasterEvery
      end
    end
    -- slots for accents
    local kinds = {}
    for k, n in th.accents do for _ = 1, n do table.insert(kinds, k) end end
    -- shuffle, then fix back-to-back repeats
    for i = #kinds, 2, -1 do local j = side.rng:NextInteger(1, i); kinds[i], kinds[j] = kinds[j], kinds[i] end
    for i = 2, #kinds do
      if kinds[i] == kinds[i - 1] then
        for j = i + 1, #kinds do if kinds[j] ~= kinds[i] then kinds[i], kinds[j] = kinds[j], kinds[i]; break end end
      end
    end
    local span = side.x1 - side.x0
    local step = span / (#kinds + 1)
    for i, k in kinds do
      local x = side.x1 - step * i + side.rng:NextNumber(-step * 0.25, step * 0.25)
      -- keep off pilasters
      for _, px in pil do if math.abs(x - px) < 6 then x = px + (x >= px and 6 or -6) end end
      x = math.round(x)
      local yTop = M.CAP_BOTTOM
      if lens then
        local cell = math.clamp(math.floor((side.x1 - x) / 4) + 1, 1, #lens)
        yTop = M.CAP_BOTTOM - 4 * lens[cell]
      end
      A[k](side, x, yTop, th)
      stats[k] = (stats[k] or 0) + 1
    end
    f.Parent = root
  end
  root.Parent = deco
  local n = 0 for _, d in root:GetDescendants() do if d:IsA("BasePart") then n += 1 end end
  return n, stats
end

return M
