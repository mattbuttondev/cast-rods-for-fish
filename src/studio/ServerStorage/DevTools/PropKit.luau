-- Restyled stage props: bevelled blocks + a few accents. build(name, rng[, opts]) -> Model (pivot at base centre)
local M = {}
local V = Vector3.new
local function C(r,g,b) return Color3.fromRGB(r,g,b) end
local WH, BK = Color3.new(1,1,1), Color3.new(0,0,0)
local function lt(c,a) return c:Lerp(WH,a) end
local function dk(c,a) return c:Lerp(BK,a) end
local function cfr(x,y,z,rx,ry,rz) return CFrame.new(x,y,z)*CFrame.Angles(math.rad(rx or 0),math.rad(ry or 0),math.rad(rz or 0)) end
local function vary(c, r, a) local h,s,v = c:ToHSV() return Color3.fromHSV(h, s, math.clamp(v + r:NextNumber(-a,a),0,1)) end

local K = {}; K.__index = K
function K:p(name, size, cf, color, o)
  o = o or {}
  local p = Instance.new(o.wedge and "WedgePart" or "Part")
  p.Name = name; p.Anchored = true; p.Size = size
  p.CFrame = typeof(cf) == "Vector3" and CFrame.new(cf) or cf
  p.Color = color
  p.Material = o.mat or Enum.Material.Plastic
  if not o.plain and not o.mat and math.min(size.X,size.Y,size.Z) >= 0.9 then p.MaterialVariant = "Studs" end
  if o.tr then p.Transparency = o.tr end
  p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
  p.CanCollide = math.min(size.X,size.Y,size.Z) >= 1 and not o.nocollide
  p.Parent = self.m
  if o.fx then table.insert(self.fx, p) end
  return p
end
-- bevelled block: bottom-centre at pos; lighter inset cap
function K:bev(name, size, pos, color, o)
  o = o or {}
  local rot = CFrame.Angles(math.rad(o.tilt or 0), math.rad(o.yaw or 0), math.rad(o.roll or 0))
  local capH = o.capH or math.min(0.5, size.Y * 0.25)
  local inset = o.inset or math.min(0.5, size.X * 0.15)
  local base = CFrame.new(pos) * rot
  local core = self:p(name, V(size.X, size.Y - capH, size.Z), base * CFrame.new(0, (size.Y - capH)/2, 0), color, o)
  self:p(name .. "Cap", V(size.X - inset, capH, size.Z - inset), base * CFrame.new(0, size.Y - capH/2, 0), o.cap or lt(color, 0.16), { plain = size.X < 2.5, mat = o.capMat, tr = o.capTr, fx = o.capFx })
  return core
end

local B = {}

-- ===== temperate =====
local function pine(k, r, snowy)
  local trunk = snowy and C(92,66,46) or C(104,72,46)
  local needles = snowy and C(40,92,70) or C(46,112,62)
  local snow = C(240,247,252)
  k:bev("Root", V(2.8,0.6,2.8), V(0,0,0), dk(trunk,.12), {yaw = 20})
  k:p("Trunk", V(1.8,3,1.8), V(0,1.5,0), trunk)
  local tiers = {{7,2.4,2.2},{5.6,2.4,4.2},{4.2,2.2,6.2},{2.8,2,8.0}}
  for i,t in tiers do
    k:bev("Needles", V(t[1],t[2],t[1]), V(0,t[3],0), i%2==0 and lt(needles,.06) or needles,
      { yaw = (i*13) % 40 - 18, cap = snowy and snow or lt(needles,.2), capH = snowy and 0.7 or 0.45 })
  end
  k:p("Tip", V(1,1.3,1), V(0,10.65,0), snowy and snow or lt(needles,.2))
  if snowy then k:bev("Snow", V(4.2,0.5,3.6), V(0.8,0,-0.6), snow, {cap = snow}) end
end
B.Pine = function(k,r) pine(k,r,false) end
B.SnowPine = function(k,r) pine(k,r,true) end

local function boulder(k, r, rock, top, accent)
  k:bev("Rock", V(4.6,3,4.2), V(0,0,0), rock, {cap = top, capH = 0.6, yaw = r:NextInteger(-8,8)})
  k:bev("Rock", V(2.8,2,2.6), V(3.2,0,0.5), dk(rock,.05), {cap = top, yaw = 20})
  k:bev("Rock", V(1.6,1,1.4), V(-3,0,-0.8), dk(rock,.1), {cap = top, yaw = -15})
  k:p("Crack", V(0.2,1.5,0.15), cfr(0.6,1.3,-2.12,0,0,15), dk(rock,.4), {plain = true})
  if accent == "moss" then
    local moss = C(96,160,68)
    k:p("Moss", V(2.6,0.35,2.2), V(-0.4,3.17,0.3), moss, {plain = true})
    k:p("Moss", V(0.3,1.4,1.6), V(-2.4,2.3,0.3), dk(moss,.1), {plain = true})
  elseif accent == "snow" then
    local snow = C(240,247,252)
    k:p("Snow", V(4.2,0.6,3.8), V(0,3.3,0), snow)
    k:p("Snow", V(2.4,0.45,2.2), V(3.2,2.2,0.5), snow, {plain = true})
  elseif accent == "barnacle" then
    for _,pos in { V(1.2,3.15,0.8), V(-1,3.15,-0.9), V(3.6,2.1,0.2), V(-2.3,1.6,0.6) } do
      k:p("Barnacle", V(0.5,0.35,0.5), pos, C(236,230,214), {plain = true})
    end
  end
end
B.Boulder = function(k,r) boulder(k, r, C(133,131,126), C(165,163,157), "moss") end
B.SnowRock = function(k,r) boulder(k, r, C(100,108,118), C(130,140,152), "snow") end
B.BeachRock = function(k,r) boulder(k, r, C(157,147,134), C(184,176,164), "barnacle") end

local function reeds(k, r, stemC, headC, nHeads, nStems)
  k:bev("Tuft", V(1.8,0.6,1.4), V(0,0,0), dk(stemC,.15))
  local tops = {}
  for i = 1, nStems do
    local h = r:NextNumber(2.6, 4.6)
    local x, z = -0.75 + (i-1) * (1.5/(nStems-1)), r:NextNumber(-0.4,0.4)
    local cf = cfr(x, 0.4 + h/2, z, r:NextNumber(-8,8), 0, -x*8 + r:NextNumber(-5,5))
    k:p("Stem", V(0.35,h,0.35), cf, vary(stemC, r, .08), {plain = true})
    table.insert(tops, {h = h, cf = cf})
  end
  table.sort(tops, function(a,b) return a.h > b.h end)
  for i = 1, math.min(nHeads, #tops) do
    local t = tops[i]
    local top = t.cf * CFrame.new(0, t.h/2 + 0.65, 0)
    k:p("Cattail", V(0.7,1.3,0.7), top, headC, {plain = true})
    k:p("Spike", V(0.15,0.6,0.15), top * CFrame.new(0,0.95,0), stemC, {plain = true})
  end
  k:p("Leaf", V(0.2,2.8,0.7), cfr(0.45,1.7,0.35,0,30,-18), lt(stemC,.12), {plain = true})
  k:p("Leaf", V(0.2,2.2,0.6), cfr(-0.5,1.4,-0.3,0,-20,20), lt(stemC,.05), {plain = true})
end
B.Reeds = function(k,r) reeds(k, r, C(86,136,62), C(112,72,42), 2, 5) end
B.Cattails = function(k,r) reeds(k, r, C(110,132,72), C(96,62,36), 3, 5) end

B.Stump = function(k,r)
  local wood, grain, ring, root = C(104,72,46), C(220,178,122), C(176,126,80), C(96,66,42)
  k:bev("Stump", V(3,1.9,3), V(0,0,0), wood, {cap = grain, capH = 0.3, inset = 0.3})
  k:p("Ring", V(1.6,0.08,1.6), V(0,1.94,0), ring, {plain = true})
  k:p("Ring", V(0.6,0.1,0.6), V(0,1.95,0), dk(ring,.2), {plain = true})
  k:p("Bark", V(0.25,1.4,1.4), V(1.55,0.8,0.3), dk(wood,.2), {plain = true})
  k:p("Bark", V(1.2,1.2,0.25), V(-0.4,0.7,-1.55), dk(wood,.2), {plain = true})
  k:p("Root", V(1.2,0.7,1.6), V(1.9,0.35,-0.6), root)
  k:p("Root", V(1.4,0.6,1.0), V(-1.9,0.3,0.7), root)
  k:p("Root", V(1.0,0.6,1.3), V(0.3,0.3,1.9), root)
  k:p("ShroomStem", V(0.3,0.6,0.3), V(-1.75,0.9,-0.9), C(236,226,200), {plain = true})
  k:p("ShroomCap", V(0.9,0.35,0.9), V(-1.75,1.3,-0.9), C(220,70,60), {plain = true})
end

B.Log = function(k,r)
  local wood, grain, ring = C(104,72,46), C(220,178,122), C(176,126,80)
  k:p("Log", V(2,2,7), V(0,1,0), wood)
  for _,s in {-1,1} do
    k:p("EndGrain", V(1.6,1.6,0.15), V(0,1,s*3.55), grain, {plain = true})
    k:p("Ring", V(0.7,0.7,0.2), V(0,1,s*3.56), ring, {plain = true})
  end
  k:p("Bark", V(0.6,0.15,5), V(0.4,2.05,0), dk(wood,.18), {plain = true})
  k:p("Moss", V(1.3,0.3,2.6), V(-0.3,2.1,-1.4), C(96,160,68), {plain = true})
  k:p("Stub", V(1.2,0.6,0.6), V(1.5,1.3,1.2), dk(wood,.08), {plain = true})
end

B.Bush = function(k,r, o)
  local leaf = (o and o.leaf) or C(88,160,64)
  k:bev("Leaves", V(3.6,2,3), V(0,0,0), leaf, {yaw = r:NextInteger(-10,10)})
  k:bev("Leaves", V(2.4,1.6,2.2), V(0.4,1.6,0.2), lt(leaf,.06), {yaw = 15})
  k:bev("Leaves", V(2,1.4,2), V(-1.6,0,0.8), dk(leaf,.06), {yaw = -10})
  local berry = r:NextNumber() < 0.5 and C(230,60,70) or C(255,255,255)
  k:p("Berry", V(0.5,0.5,0.5), V(1.2,2.2,-1.15), berry, {plain = true})
  k:p("Berry", V(0.5,0.5,0.5), V(-0.8,1.5,-1.55), berry, {plain = true})
  k:p("Berry", V(0.5,0.5,0.5), V(-2.3,1.1,0.2), berry, {plain = true})
end

local function tuft(k, r, c, n, hmin, hmax)
  k:p("Tuft", V(1.4,0.3,1.2), V(0,0.15,0), dk(c,.12), {plain = true})
  for i = 1, n do
    local h = r:NextNumber(hmin, hmax)
    local a = (i / n) * 360
    local x, z = math.cos(math.rad(a)) * 0.35, math.sin(math.rad(a)) * 0.3
    k:p("Blade", V(0.25,h,0.6), cfr(x, 0.3 + h/2, z, r:NextNumber(-14,14), a, r:NextNumber(-14,14)), vary(c, r, .1), {plain = true, wedge = true})
  end
end
B.GrassTuft = function(k,r,o) tuft(k, r, (o and o.leaf) or C(104,156,70), 6, 1.2, 2.4) end
B.BeachGrass = function(k,r) tuft(k, r, C(176,196,96), 7, 1.6, 3.0) end

-- low clump of leaves with flowers poking up (ground cover)
B.FlowerPatch = function(k, r, o)
  local leaf = (o and o.leaf) or C(88,160,64)
  local flowers = (o and o.flowers) or { C(255,220,70), C(255,255,255) }
  k:bev("Leaves", V(3.4,0.8,2.4), V(0,0,0), dk(leaf,.08), {yaw = r:NextInteger(-12,12)})
  k:bev("Leaves", V(2,0.6,1.6), V(-0.5,0.8,0.2), leaf, {yaw = 20})
  for i = 1, 5 do
    local a = math.rad(i * 72 + r:NextNumber(-20,20))
    local d = r:NextNumber(0.4, 1.3)
    local x, z = math.cos(a) * d, math.sin(a) * d * 0.7
    local h = r:NextNumber(0.8, 1.8)
    k:p("Stem", V(0.25,h,0.25), V(x, 0.8 + h/2, z), leaf, {plain = true})
    local fc = flowers[r:NextInteger(1, #flowers)]
    k:p("Bloom", V(0.8,0.5,0.8), V(x, 0.8 + h + 0.25, z), fc, {plain = true})
    k:p("BloomEye", V(0.35,0.12,0.35), V(x, 0.8 + h + 0.55, z), C(255,200,60), {plain = true})
  end
end

-- ===== tropical / reef =====
B.Palm = function(k,r)
  local trunk, frond, nut = C(178,134,86), C(62,166,66), C(110,76,44)
  local x, y = 0, 0
  for i = 1, 6 do
    local w = 1.9 - i * 0.08
    k:p("Trunk", V(w,1.9,w), V(x, y + 0.95, 0), i % 2 == 0 and C(156,114,72) or trunk)
    y += 1.85; x += 0.12 * i
  end
  local top = V(x, y, 0)
  k:bev("Crown", V(2.2,1.2,2.2), top, frond, {yaw = 45})
  local c = CFrame.new(top + V(0,0.9,0))
  for i = 0, 5 do
    local base = c * CFrame.Angles(0, math.rad(i*60 + r:NextNumber(-8,8)), 0) * CFrame.Angles(math.rad(-10), 0, 0)
    local col = vary(frond, r, .07)
    k:p("Frond", V(1.8,0.35,4.6), base * CFrame.new(0,0,-2.3), col, {plain = true})
    k:p("FrondTip", V(1.3,0.3,3), base * CFrame.new(0,0,-4.6) * CFrame.Angles(math.rad(-38),0,0) * CFrame.new(0,0,-1.4), lt(col,.08), {plain = true})
  end
  for _,o in { V(0.7,-0.5,0.5), V(-0.6,-0.5,0.6), V(0.1,-0.5,-0.8) } do k:p("Coconut", V(0.9,0.9,0.9), top + o, nut, {plain = true}) end
end

B.Starfish = function(k,r)
  local c = C(240,104,128)
  k:p("Center", V(1.3,0.5,1.3), V(0,0.25,0), c, {plain = true})
  k:p("Dot", V(0.5,0.12,0.5), V(0,0.55,0), lt(c,.35), {plain = true})
  for i = 0, 4 do
    local cf = CFrame.Angles(0, math.rad(i*72), 0)
    k:p("Arm", V(0.8,0.42,1.5), cf * CFrame.new(0,0.21,-1.2), c, {plain = true})
    k:p("ArmTip", V(0.5,0.34,0.6), cf * CFrame.new(0,0.17,-2.2), lt(c,.25), {plain = true})
  end
end

B.BranchCoral = function(k,r)
  local base, br, tip = C(191,105,52), C(255,140,70), C(255,180,134)
  k:bev("Base", V(3.6,1.2,3.2), V(0,0,0), base)
  k:p("Branch", V(1.3,4,1.3), V(0,3.2,0), br)
  k:p("Branch", V(1,3,1), V(0,6.7,0), br)
  k:p("Tip", V(1.3,0.9,1.3), V(0,8.65,0), tip)
  local dirs = { {1,0,4.5,4.6}, {-1,0,3.4,4.0}, {0,1,3.0,5.2}, {0,-1,2.4,3.6} }
  for _,d in dirs do
    local y = d[3]
    local ox, oz = d[1]*1.6, d[2]*1.6
    k:p("Fork", V(d[1]~=0 and 2.2 or 1, 1, d[2]~=0 and 2.2 or 1), V(d[1]*1.1, y, d[2]*1.1), br)
    local h = d[4]
    k:p("Branch", V(1,h,1), V(ox + d[1]*0.5, y + h/2, oz + d[2]*0.5), vary(br, r, .05))
    k:p("Tip", V(1.3,0.9,1.3), V(ox + d[1]*0.5, y + h + 0.45, oz + d[2]*0.5), tip)
  end
end

B.SeaFan = function(k,r)
  local web, stalk, rib = C(215,87,140), C(166,46,96), C(208,58,120)
  k:bev("Base", V(2.4,0.8,2), V(0,0,0), dk(stalk,.15))
  k:p("Stalk", V(1,2.6,0.8), V(0,2.1,0), stalk)
  local widths = {3,5,6.6,7.8,8.6,8.6,7.6,5.6,3}
  for j,w in widths do
    k:p("Web", V(w,1.1,0.3), V(0, 3.4 + (j-1)*1.1 + 0.55, 0), j % 2 == 0 and lt(web,.08) or web, {plain = true})
  end
  for _,a in {-48,-24,0,24,48} do
    k:p("Rib", V(0.35,8.6,0.5), CFrame.new(0,3.4,0) * CFrame.Angles(0,0,math.rad(a)) * CFrame.new(0,4.3,0), rib, {plain = true})
  end
end

B.BrainCoral = function(k,r)
  local dome, groove = C(226,176,121), C(156,119,76)
  k:bev("Dome", V(6.6,2.4,6.6), V(0,0,0), dome, {capH = 0.4})
  k:bev("Dome", V(5,1.6,5), V(0,2.4,0), lt(dome,.05), {capH = 0.4})
  k:bev("Dome", V(3,1.1,3), V(0,4,0), lt(dome,.1), {capH = 0.35})
  for _,g in { {0,5.12,0,2.4,0}, {-1.8,4.02,0.4,0.25,3.2}, {1.8,4.02,-0.4,0.25,3.2}, {0.4,4.02,1.9,3.0,0.25}, {-2.9,2.42,-1,0.25,3.6}, {2.9,2.42,1,0.25,3.6} } do
    k:p("Groove", V(g[4] > 0.3 and g[4] or 0.25, 0.1, g[5] > 0.3 and g[5] or 0.25), V(g[1],g[2],g[3]), groove, {plain = true})
  end
  for _,s in {-1,1} do
    k:p("Groove", V(0.25,1.6,0.12), V(s*1.2,1.1,-3.31), groove, {plain = true})
    k:p("Groove", V(0.12,1.6,0.25), V(3.31,1.1,s*1.6), groove, {plain = true})
  end
end

B.Shell = function(k,r)
  local shell, ridge = C(251,241,216), C(212,200,170)
  k:p("Hinge", V(1.3,0.45,0.6), V(0,0.22,1.1), ridge, {plain = true})
  for i = -2, 2 do
    local len = 2.6 - math.abs(i) * 0.35
    local h = 0.6 - math.abs(i) * 0.08
    local cf = CFrame.new(0, h/2, 1.0) * CFrame.Angles(0, math.rad(i * 22), 0) * CFrame.new(0, 0, -len/2)
    k:p(i % 2 == 0 and "Shell" or "Ridge", V(0.62,h,len), cf, i % 2 == 0 and shell or ridge, {plain = true})
  end
end

-- ===== swamp =====
B.SwampTree = function(k,r)
  local trunk, root, canopy, moss = C(70,56,40), C(63,50,36), C(74,98,50), C(128,140,100)
  k:p("Trunk", V(3,12,3), V(0,6,0), trunk)
  for i = 0, 3 do
    local cf = CFrame.Angles(0, math.rad(i*90 + 20), 0)
    k:p("Buttress", V(1.4,3,2), cf * CFrame.new(0,1.5,-2.2), dk(trunk,.05))
    k:p("Root", V(1,0.8,2.6), cf * CFrame.new(0,0.4,-4.2), root)
  end
  k:p("Branch", V(4.2,1.2,1.2), cfr(2.4,10.5,0,0,0,25), trunk)
  k:p("Branch", V(3.6,1.1,1.1), cfr(-2.2,11.2,0.4,0,30,-25), trunk)
  k:bev("Canopy", V(11,1.6,10), V(0,12.4,0), canopy, {yaw = 8})
  k:bev("Canopy", V(8,1.4,7.4), V(0.4,14,-0.3), lt(canopy,.06), {yaw = 22})
  k:bev("Canopy", V(4.8,1.2,4.6), V(-0.2,15.4,0.2), lt(canopy,.1), {yaw = 40})
  for i = 1, 6 do
    local a = math.rad(i * 60 + 15)
    local h = r:NextNumber(2.4, 4.6)
    k:p("HangingMoss", V(0.6,h,0.6), V(math.cos(a)*4.4, 12.4 - h/2, math.sin(a)*4.0), vary(moss, r, .06), {plain = true})
  end
end

B.Mushrooms = function(k,r)
  local stem, cap = C(226,216,190), C(110,230,190)
  for _,m in { {0,-1.2,1.5,1.7}, {0.4,0.2,2.1,2.0}, {-0.3,1.4,1.0,1.3} } do
    k:p("Stem", V(0.5,m[3],0.5), V(m[1], m[3]/2, m[2]), stem, {plain = true})
    k:p("Cap", V(m[4],0.5,m[4]), V(m[1], m[3] + 0.25, m[2]), cap, {mat = Enum.Material.Neon, fx = true})
    k:p("CapTop", V(m[4]*0.6,0.3,m[4]*0.6), V(m[1], m[3] + 0.65, m[2]), lt(cap,.25), {mat = Enum.Material.Neon})
  end
end

B.MossyLog = function(k,r)
  local log, grain, moss, fungus = C(70,56,40), C(150,120,80), C(104,126,70), C(214,170,90)
  k:p("Log", V(7,2.2,2.4), V(0,1.1,0), log)
  for _,s in {-1,1} do
    k:p("EndGrain", V(0.15,1.9,2.0), V(s*3.55,1.1,0), grain, {plain = true})
    k:p("Ring", V(0.16,0.9,0.9), V(s*3.56,1.1,0), dk(grain,.25), {plain = true})
  end
  k:p("Moss", V(4,0.35,1.9), V(-0.8,2.37,0), moss, {plain = true})
  k:p("Moss", V(2.6,0.9,0.25), V(-1.2,1.8,-1.3), dk(moss,.08), {plain = true})
  k:p("Fungus", V(1.3,0.25,0.8), V(0.8,1.4,1.55), fungus, {plain = true})
  k:p("Fungus", V(0.9,0.22,0.6), V(1.6,0.9,1.5), lt(fungus,.15), {plain = true})
  -- frog on top
  local fx, fy = 2.0, 2.2
  local body, leg = C(96,170,70), C(81,144,59)
  k:p("FrogBody", V(1.2,0.8,1.0), V(fx, fy + 0.4, 0), body, {plain = true})
  k:p("FrogHead", V(0.8,0.6,0.9), V(fx + 0.85, fy + 0.6, 0), body, {plain = true})
  for _,s in {-1,1} do
    k:p("Eye", V(0.35,0.35,0.35), V(fx + 1.0, fy + 1.0, s*0.3), C(240,230,120), {plain = true})
    k:p("Pupil", V(0.12,0.2,0.2), V(fx + 1.18, fy + 1.0, s*0.3), C(20,20,20), {plain = true})
    k:p("Leg", V(0.7,0.3,0.4), V(fx - 0.3, fy + 0.15, s*0.6), leg, {plain = true})
  end
end

B.RottedStump = function(k,r)
  local wood, moss, puddle = C(70,56,40), C(104,126,70), C(70,84,52)
  k:p("Puddle", V(4.8,0.1,4), V(0.3,0.05,0.2), puddle, {plain = true})
  k:p("Stump", V(3.6,3,3.2), V(0,1.5,0), wood)
  k:p("Hollow", V(2.2,0.1,1.8), V(0,3.0,0), dk(wood,.45), {plain = true})
  for _,s in { {1.4,1.2,2.2}, {-1.4,0.6,1.0}, {0.3,-1.2,1.6}, {-0.6,1.25,0.8}, {1.45,-0.8,0.9} } do
    k:p("Shard", V(0.8,s[3],0.8), V(s[1], 3 + s[3]/2, s[2]), dk(wood,.05))
  end
  k:p("Moss", V(2.2,0.3,1.4), V(-0.5,3.05,-0.9), moss, {plain = true})
  k:p("Moss", V(0.25,1.6,1.8), V(1.9,2.0,0.4), dk(moss,.1), {plain = true})
  for i = 0, 2 do
    k:p("Root", V(1,0.7,1.8), CFrame.Angles(0, math.rad(i*120 + 30), 0) * CFrame.new(0,0.35,-2.2), dk(wood,.1))
  end
end

-- ===== frozen =====
B.IceCrystals = function(k,r)
  local shard, tip, snow = C(150,214,245), C(200,236,255), C(240,247,252)
  k:bev("SnowBase", V(4.6,0.8,4.2), V(0,0,0), snow, {cap = snow})
  for _,s in { {0,0,7.5,0,0,1.4}, {1.3,0.6,5,12,-15,1.1}, {-1.2,0.4,4.2,-10,12,1.1}, {0.4,-1.3,3.4,14,8,1.0}, {-0.6,1.4,2.6,-12,-10,0.8} } do
    local cf = CFrame.new(s[1], 0.6, s[2]) * CFrame.Angles(math.rad(s[4]), math.rad(30), math.rad(s[5]))
    k:p("Shard", V(s[6], s[3], s[6]), cf * CFrame.new(0, s[3]/2, 0), shard, {mat = Enum.Material.Glass, tr = 0.2})
    k:p("ShardTip", V(s[6]*0.6, 0.9, s[6]*0.6), cf * CFrame.new(0, s[3] + 0.45, 0), tip, {mat = Enum.Material.Glass, tr = 0.2})
  end
end

B.SnowDrift = function(k,r)
  local core, cap = C(226,236,246), C(240,247,252)
  k:bev("Drift", V(6,1.2,4), V(0,0,0), core, {cap = cap})
  k:bev("Drift", V(4,1,3), V(-0.6,1.2,0.2), core, {cap = cap, yaw = 8})
  k:bev("Drift", V(2,0.8,1.8), V(-1,2.2,0), core, {cap = cap, yaw = -6})
  k:p("IceChip", V(0.5,0.4,0.5), V(2.2,1.4,-0.8), C(170,220,245), {plain = true})
  k:p("IceChip", V(0.4,0.3,0.4), V(1.2,2.35,0.6), C(170,220,245), {plain = true})
end

-- ===== volcanic =====
local LAVA, LAVACORE = C(255,104,24), C(255,190,64)
B.BasaltColumns = function(k,r)
  local col, top = C(46,40,42), C(62,57,59)
  local spots = { {0,0,10}, {2,0,7.5}, {-2,0,6}, {0,2,8.5}, {0,-2,5}, {2,2,4}, {-2,2,6.8}, {2,-2,3}, {-2,-2,4.5} }
  for _,s in spots do
    k:bev("Column", V(1.9, s[3] * r:NextNumber(0.9,1.05), 1.9), V(s[1], 0, s[2]), vary(col, r, .03), {cap = top, capH = 0.4})
  end
  k:p("Glow", V(5.2,0.15,0.3), V(0,0.08,-3.3), LAVA, {mat = Enum.Material.Neon, plain = true})
  k:p("Glow", V(0.3,0.15,3.6), V(3.3,0.08,0.4), LAVA, {mat = Enum.Material.Neon, plain = true})
end

B.LavaPit = function(k,r)
  local rim = C(46,40,42)
  k:p("Lava", V(7,0.3,5), V(0,0.55,0), LAVA, {mat = Enum.Material.Neon, fx = true})
  k:p("LavaCore", V(3.2,0.32,2.2), V(0.4,0.57,-0.3), LAVACORE, {mat = Enum.Material.Neon})
  local rocks = { {-4,0,2.4,1.6,6}, {4,0,2.4,1.3,6}, {0,-3,8,1.2,2}, {0,3,8,1.8,2}, {-3.4,-2.6,2.2,2.0,2.2}, {3.4,2.6,2.2,1.5,2.2}, {3.3,-2.4,1.6,1.0,1.6}, {-3.3,2.5,1.8,1.2,1.8} }
  for _,q in rocks do
    k:bev("Rim", V(q[3], q[4], q[5]), V(q[1], 0, q[2]), vary(rim, r, .04), {cap = C(62,57,59), capH = 0.35})
  end
end

B.Obsidian = function(k,r)
  local shard, tip = C(34,24,46), C(70,46,96)
  k:bev("Rubble", V(4.2,0.6,3.8), V(0,0,0), C(40,34,38))
  for _,s in { {0,0,10,0,0,1.6}, {1.3,0.5,6.5,10,-12,1.2}, {-1.2,-0.4,5.5,-12,10,1.2}, {0.2,-1.3,4,14,6,1.0} } do
    local cf = CFrame.new(s[1], 0.5, s[2]) * CFrame.Angles(math.rad(s[4]), math.rad(20), math.rad(s[5]))
    k:p("Shard", V(s[6], s[3], s[6]), cf * CFrame.new(0, s[3]/2, 0), shard, {mat = Enum.Material.Glass, tr = 0})
    k:p("ShardTip", V(s[6]*0.6, 0.9, s[6]*0.6), cf * CFrame.new(0, s[3] + 0.45, 0), tip, {mat = Enum.Material.Glass})
  end
  k:p("Seam", V(0.25,4,0.15), cfr(0.3,3.5,-0.82,0,20,4), LAVA, {mat = Enum.Material.Neon, plain = true})
  k:p("Seam", V(0.25,2.5,0.15), cfr(-1.1,2.5,-1.0,0,20,-8), LAVA, {mat = Enum.Material.Neon, plain = true})
end

B.CharredTree = function(k,r)
  local trunk, root = C(34,28,28), C(30,24,24)
  k:p("EmberBed", V(4,0.25,4), V(0,0.12,0), LAVA, {mat = Enum.Material.Neon, fx = true, plain = true})
  k:p("Trunk", V(2,10,2), V(0,5,0), trunk)
  k:p("Trunk", V(1.4,3,1.4), V(0.3,11.5,0), trunk)
  for i = 0, 2 do
    k:p("Roots", V(1,0.9,2.4), CFrame.Angles(0, math.rad(i*120), 0) * CFrame.new(0,0.45,-1.8), root)
  end
  k:p("Branch", V(0.9,5,0.9), cfr(-1.9,9.5,0,0,0,40), trunk)
  k:p("Branch", V(0.8,4.4,0.8), cfr(1.8,10.5,0.3,0,0,-35), trunk)
  k:p("Branch", V(0.8,3.6,0.8), cfr(0,9,1.7,-35,0,0), trunk)
  k:p("Twig", V(0.5,2,0.5), cfr(-3.5,11.8,0,0,0,-10), C(40,32,32), {plain = true})
  k:p("Twig", V(0.5,1.8,0.5), cfr(3.2,12.6,0.3,0,0,15), C(40,32,32), {plain = true})
  k:p("Ember", V(0.3,3,0.12), V(0.3,4.5,-1.02), LAVA, {mat = Enum.Material.Neon, plain = true})
  k:p("Ember", V(0.3,2,0.12), V(-0.4,7.5,-1.02), LAVA, {mat = Enum.Material.Neon, plain = true})
  k:p("Ember", V(0.12,2.4,0.3), V(1.02,3,0.2), LAVA, {mat = Enum.Material.Neon, plain = true})
end

B.Fissure = function(k,r)
  local scorch = C(30,24,24)
  k:p("Scorch", V(16,0.15,4.5), V(0,0.08,0), scorch, {plain = true})
  k:p("Scorch", V(8,0.16,8.5), V(-1,0.08,0.4), dk(scorch,.1), {plain = true})
  local x, z = -7, 0
  for i = 1, 6 do
    local nz = (i % 2 == 0) and 1.2 or -1.2
    local len = 2.6
    local ang = math.deg(math.atan2(nz - z, len))
    k:p("Lava", V(len + 0.6, 0.22, 0.7), CFrame.new(x + len/2, 0.2, (z + nz)/2) * CFrame.Angles(0, math.rad(-ang), 0), LAVA, {mat = Enum.Material.Neon, plain = true})
    x += len; z = nz
  end
  k:p("Lava", V(0.7,0.22,3), V(-1,0.2,2.6), LAVA, {mat = Enum.Material.Neon, plain = true})
  k:p("LavaCore", V(1.2,0.24,0.4), V(0.4,0.21,0), LAVACORE, {mat = Enum.Material.Neon, plain = true})
end

-- ===== prehistoric =====
B.GiantFern = function(k,r)
  local base, frond, tip = C(64,116,42), C(80,166,54), C(122,192,83)
  k:bev("Base", V(2.4,1,2.4), V(0,0,0), base)
  for i = 0, 6 do
    local root = CFrame.new(0,0.9,0) * CFrame.Angles(0, math.rad(i * (360/7) + r:NextNumber(-8,8)), 0) * CFrame.Angles(math.rad(42), 0, 0)
    k:p("Frond", V(1.4,0.3,4.6), root * CFrame.new(0,0,-2.3), vary(frond, r, .06), {plain = true})
    k:p("FrondTip", V(1.1,0.25,3.4), root * CFrame.new(0,0,-4.6) * CFrame.Angles(math.rad(-45),0,0) * CFrame.new(0,0,-1.6), tip, {plain = true})
  end
end

B.AmberRock = function(k,r)
  local rock, amber = C(132,120,106), C(255,166,40)
  k:bev("Rock", V(4.4,3,3.6), V(0,0,0), rock, {cap = lt(rock,.15)})
  k:bev("Rock", V(2,1.4,1.8), V(2.6,0,0.6), dk(rock,.06), {cap = lt(rock,.15), yaw = 18})
  local cf = CFrame.new(-0.4, 2.6, 0) * CFrame.Angles(0, math.rad(25), math.rad(12))
  k:p("Amber", V(1.8,2.6,1.6), cf * CFrame.new(0,1.3,0), amber, {mat = Enum.Material.Glass, tr = 0.2})
  k:p("Amber", V(1.1,0.8,1.0), cf * CFrame.new(0,3.0,0), lt(amber,.25), {mat = Enum.Material.Glass, tr = 0.2})
  k:p("Bug", V(0.4,0.3,0.6), cf * CFrame.new(0,1.3,0), C(40,30,20), {plain = true})
  k:p("Wing", V(0.7,0.08,0.4), cf * CFrame.new(0,1.48,0.1), C(200,200,190), {plain = true, tr = 0.4})
  k:p("Moss", V(1.8,0.3,1.4), V(1.0,3.05,-0.7), C(100,164,60), {plain = true})
end

-- ===== atlantis =====
local MARBLE, MARBLE2, GOLD = C(236,232,220), C(214,210,196), C(226,186,76)
B.Amphorae = function(k,r)
  local clay, band = C(196,104,62), C(40,30,26)
  local function jar(x, z, s, tipped)
    local root = CFrame.new(x, 0, z)
    if tipped then root = CFrame.new(x, 0.95 * s, z) * CFrame.Angles(0, 0, math.rad(90)) * CFrame.new(0, -1.75 * s, 0) end
    local function at(y) return root * CFrame.new(0, y * s, 0) end
    k:p("Foot", V(0.9,0.3,0.9) * s, at(0.15), dk(clay,.1), {plain = true})
    k:p("Belly", V(1.9,1.8,1.9) * s, at(1.2), clay)
    k:p("Band", V(1.95,0.25,1.95) * s, at(1.3), band, {plain = true})
    k:p("Shoulder", V(1.3,0.45,1.3) * s, at(2.32), clay, {plain = true})
    k:p("Neck", V(0.7,0.9,0.7) * s, at(2.95), clay, {plain = true})
    k:p("Lip", V(1.0,0.25,1.0) * s, at(3.5), lt(clay,.1), {plain = true})
    for _,sd in {-1,1} do k:p("Handle", V(0.22,0.9,0.3) * s, at(2.7) * CFrame.new(sd * 0.6 * s, 0, 0), clay, {plain = true}) end
  end
  jar(-1.2, 0.3, 1.1, false)
  jar(1.0, -0.6, 0.85, false)
  jar(1.4, 1.4, 0.75, true)
end

B.OrbPedestal = function(k,r)
  k:bev("Step", V(3.8,0.6,3.8), V(0,0,0), MARBLE2)
  k:bev("Step", V(3,0.5,3), V(0,0.6,0), MARBLE)
  k:p("Pillar", V(1.8,3.6,1.8), V(0,2.9,0), MARBLE)
  for _,s in { {0.92,0}, {-0.92,0}, {0,0.92}, {0,-0.92} } do
    k:p("Flute", V(s[1] ~= 0 and 0.12 or 0.3, 3.0, s[2] ~= 0 and 0.12 or 0.3), V(s[1], 2.9, s[2]), MARBLE2, {plain = true})
  end
  k:p("Bowl", V(2.4,0.6,2.4), V(0,5.0,0), GOLD)
  for i = 0, 3 do
    k:p("Prong", V(0.3,1.2,0.3), CFrame.Angles(0, math.rad(i*90 + 45), 0) * CFrame.new(0,5.7,-1.0) * CFrame.Angles(math.rad(-20),0,0), GOLD, {plain = true})
  end
  k:p("Orb", V(1.4,1.4,1.4), V(0,6.1,0), C(90,230,240), {mat = Enum.Material.Neon, fx = true})
end

B.ToppledColumn = function(k,r)
  local seaweed = C(64,140,90)
  k:p("Drum", V(3.2,2.6,2.6), V(-3.6,1.3,0), MARBLE)
  k:p("Drum", V(3.0,2.6,2.6), cfr(-0.3,1.3,0.3,0,8,0), MARBLE)
  k:p("Drum", V(2.4,2.6,2.6), cfr(3.0,1.3,0.9,0,-12,0), lt(MARBLE2,.2))
  for _,x in {-3.6,-0.3} do
    for _,z in {-0.65,0.65} do k:p("Flute", V(2.8,0.12,0.25), V(x,2.62,z), MARBLE2, {plain = true}) end
  end
  k:p("Capital", V(1.6,3.6,3.6), cfr(5.3,1.8,1.4,0,-12,8), MARBLE)
  k:p("GoldBand", V(0.3,3.0,3.0), cfr(4.4,1.6,1.25,0,-12,8), GOLD, {plain = true})
  k:p("Seaweed", V(0.5,2.2,0.5), V(-2,3.7,0.6), seaweed, {plain = true})
  k:p("Seaweed", V(0.5,1.4,0.5), V(-1.6,1.0,-1.6), lt(seaweed,.1), {plain = true})
end

-- ===== abyss =====
B.RockSpire = function(k,r)
  local rock, lichen = C(30,32,44), C(160,110,255)
  local tiers = { {9,6,9.5,0,0}, {7,6,7,0.6,10}, {5,6,5,1.0,22}, {3.2,5,3.2,0.6,34}, {1.6,3,1.6,0.2,46} }
  local y = 0
  for i,t in tiers do
    k:bev("Rock", V(t[1], t[2], t[3]), V(t[4], y, -t[4]*0.5), vary(rock, r, .03), {yaw = t[5], cap = lt(rock,.08)})
    y += t[2]
  end
  for _,l in { {3,6.02,1.5,1.6,1.2}, {-2.2,12.02,-0.9,1.2,1.0}, {1.6,18.02,0.9,1.0,0.8} } do
    k:p("Lichen", V(l[4],0.2,l[5]), V(l[1],l[2],l[3]), lichen, {mat = Enum.Material.Neon, plain = true})
  end
  k:p("Lichen", V(0.3,3,0.15), V(-1,3,-4.8), lichen, {mat = Enum.Material.Neon, plain = true})
  k:p("Lichen", V(0.3,2.4,0.15), V(1.3,14,-2.3), lichen, {mat = Enum.Material.Neon, plain = true})
end

B.GiantClam = function(k,r)
  local shell, ridge, flesh = C(92,100,130), C(130,140,170), C(120,70,160)
  k:bev("LowerShell", V(7,1.6,5.4), V(0,0,0), shell, {cap = ridge, capH = 0.3})
  k:p("Flesh", V(6,0.6,4.4), V(0,1.75,0.2), flesh, {plain = true})
  k:p("Pearl", V(1.4,1.4,1.4), V(0,2.6,0.2), C(230,250,255), {mat = Enum.Material.Neon, fx = true})
  local hinge = CFrame.new(0, 1.6, 2.7) * CFrame.Angles(math.rad(42), 0, 0)
  k:p("UpperShell", V(7,1.3,5.4), hinge * CFrame.new(0, 0.65, -2.7), shell)
  for i = -2, 2 do
    k:p("Ridge", V(0.45,0.25,5), hinge * CFrame.new(i * 1.3, 1.42, -2.7), ridge, {plain = true})
  end
end

B.BlackSmoker = function(k,r)
  local mound, chim = C(30,32,44), C(38,40,54)
  k:bev("Mound", V(7.5,2,7.5), V(0,0,0), mound, {cap = lt(mound,.08)})
  k:bev("Chimney", V(3.2,4,3.2), V(0,2,0), chim, {cap = lt(chim,.1)})
  k:bev("Chimney", V(2.6,4,2.6), V(0.3,6,-0.2), chim, {cap = lt(chim,.1), yaw = 12})
  k:bev("Chimney", V(2,3,2), V(0.5,10,-0.3), chim, {cap = lt(chim,.1), yaw = -8})
  k:p("Glow", V(1.4,0.3,1.4), V(0.5,13.1,-0.3), C(255,120,50), {mat = Enum.Material.Neon, fx = true, plain = true})
  for i = 0, 4 do
    local h = r:NextNumber(1.5, 2.6)
    local cf = CFrame.Angles(0, math.rad(i*72 + 20), 0) * CFrame.new(0, 2 + h/2, -3)
    k:p("Tube", V(0.4,h,0.4), cf, C(232,228,220), {plain = true})
    k:p("Plume", V(0.65,0.5,0.65), cf * CFrame.new(0, h/2 + 0.25, 0), C(220,40,50), {plain = true})
  end
end

B.AbyssCrystals = function(k,r)
  local crystal, core = C(160,110,255), C(200,150,255)
  k:bev("Base", V(5,1,4.6), V(0,0,0), C(38,40,54))
  for i,s in { {0,0,6.5,0,0,1.6}, {1.5,0.6,4.4,12,-16,1.2}, {-1.4,0.3,3.8,-12,14,1.2}, {0.3,-1.4,3.0,16,6,1.0}, {-0.8,1.5,2.4,-14,-10,0.8} } do
    local cf = CFrame.new(s[1], 0.8, s[2]) * CFrame.Angles(math.rad(s[4]), math.rad(30), math.rad(s[5]))
    k:p("Crystal", V(s[6], s[3], s[6]), cf * CFrame.new(0, s[3]/2, 0), crystal, {mat = Enum.Material.Glass, tr = 0.2, fx = i == 1})
    if i <= 2 then k:p("Core", V(s[6]*0.4, s[3]*0.7, s[6]*0.4), cf * CFrame.new(0, s[3]*0.4, 0), core, {mat = Enum.Material.Neon, plain = true}) end
    k:p("CrystalTip", V(s[6]*0.6, 0.8, s[6]*0.6), cf * CFrame.new(0, s[3] + 0.4, 0), lt(crystal,.3), {mat = Enum.Material.Glass, tr = 0.2})
  end
end

-- ===== lunar =====
B.MoonRock = function(k,r)
  local rock, top = C(104,104,112), C(140,140,148)
  boulder(k, r, rock, top)
  for _,s in { {0.9,0.6,1.3}, {-1.3,-0.8,0.9}, {3.3,0.6,0.8} } do
    local y = s[1] > 3 and 2 or 3
    k:p("PitRim", V(s[3]+0.5,0.12,s[3]+0.5), V(s[1], y + 0.06, s[2]), lt(top,.1), {plain = true})
    k:p("Pit", V(s[3],0.14,s[3]), V(s[1], y + 0.08, s[2]), dk(rock,.45), {plain = true})
  end
end

-- irregular rim of chunky blocks around a dark sunken floor, a little rubble outside
B.Crater = function(k,r)
  local rim, floor = C(138,138,146), C(74,74,82)
  k:p("CraterFloor", V(7,0.3,7), V(0,0.15,0), floor, {plain = true})
  k:p("CraterFloor", V(3,0.1,2.4), V(r:NextNumber(-1.2,1.2),0.33,r:NextNumber(-1.2,1.2)), dk(floor,.25), {plain = true})
  local n = 10
  for i = 0, n - 1 do
    local a = (i / n) * math.pi * 2 + r:NextNumber(-0.12, 0.12)
    local rad = 4.6 + r:NextNumber(-0.3, 0.4)
    local w = r:NextNumber(2.6, 3.6)
    local h = r:NextNumber(0.9, 1.9)
    local c = (i % 3 == 0) and dk(rim,.06) or rim
    k:bev("Rim", V(w, h, 2), V(math.cos(a) * rad, 0, math.sin(a) * rad), c, {yaw = -math.deg(a) + 90, cap = lt(rim,.12), capH = 0.35})
  end
  for _ = 1, 3 do
    local a = r:NextNumber(0, math.pi * 2)
    local s = r:NextNumber(0.8, 1.3)
    k:bev("Rubble", V(s, s*0.7, s), V(math.cos(a) * 6.6, 0, math.sin(a) * 6.6), dk(rim,.1), {yaw = r:NextInteger(0,90)})
  end
end

-- jagged grey rock column: offset, twisting tiers with pocked caps and a leaning side slab
B.MoonSpire = function(k,r)
  local rock, top = C(112,112,120), C(150,150,158)
  local tiers = { {7,4,6.5,0,0}, {5.6,4,5.4,0.7,14}, {4.4,3.6,4.2,0.2,-10}, {3,3.2,3,0.9,24}, {1.6,2,1.6,0.5,6} }
  local y = 0
  for i,t in tiers do
    k:bev("Rock", V(t[1], t[2], t[3]), V(t[4], y, -t[4]*0.4), (i % 2 == 0) and dk(rock,.06) or rock, {yaw = t[5], cap = top, capH = 0.5})
    y += t[2]
  end
  k:bev("Slab", V(2.6,6,2.2), V(-3.6,0,1.2), dk(rock,.1), {yaw = 18, roll = -12, cap = top})
  k:bev("Rubble", V(1.8,1.1,1.6), V(3.8,0,-1.6), dk(rock,.08), {yaw = 30, cap = top})
  k:bev("Rubble", V(1.1,0.8,1.0), V(-1.5,0,-4), dk(rock,.12), {yaw = -20, cap = top})
  for _,s in { {1.2,4.02,1.6,1.2}, {-1.4,8.02,-0.6,0.9}, {0.6,11.62,0.8,0.8} } do
    k:p("Pit", V(s[4],0.12,s[4]), V(s[1],s[2],s[3]), dk(rock,.45), {plain = true})
  end
  k:p("Crack", V(0.2,2.6,0.15), cfr(0.8,1.6,-3.3,0,0,12), dk(rock,.45), {plain = true})
end

-- low scatter of pitted grey boulders
B.MoonBoulders = function(k,r)
  local rock, top = C(100,100,108), C(138,138,146)
  local set = { {0,0,4,2.6,3.6}, {3.6,0.8,2.6,1.8,2.4}, {-3.2,-0.6,2.2,1.5,2}, {1.2,-3,1.4,0.9,1.3}, {-1.4,2.8,1.2,0.8,1.1} }
  for i,s in set do
    k:bev("Rock", V(s[3],s[4],s[5]), V(s[1],0,s[2]), vary(rock, r, .03), {yaw = r:NextInteger(-30,30), cap = top, capH = math.min(0.5, s[4]*0.3)})
  end
  k:p("PitRim", V(1.5,0.12,1.5), V(0.4,2.66,0.2), lt(top,.1), {plain = true})
  k:p("Pit", V(1,0.14,1), V(0.4,2.68,0.2), dk(rock,.45), {plain = true})
  k:p("Pit", V(0.7,0.14,0.7), V(3.6,1.88,0.8), dk(rock,.45), {plain = true})
end

-- yoke on a mast, stepped bowl (rings grow toward the front), three-strut feed with a beacon
B.RadarDish = function(k,r)
  local metal, dish = C(140,146,164), C(232,236,244)
  k:bev("Base", V(4.4,1.2,4.4), V(0,0,0), dk(metal,.2), {cap = metal})
  k:bev("Mast", V(1.6,4.4,1.6), V(0,1.2,0), metal)
  local yaw = math.rad(r:NextInteger(0,359))
  local pivot = CFrame.new(0,6.4,0) * CFrame.Angles(0, yaw, 0)
  k:p("Yoke", V(5.2,0.8,1.4), pivot, dk(metal,.15))
  for _,sx in { -2.3, 2.3 } do k:p("YokeArm", V(0.8,2,1.4), pivot * CFrame.new(sx,1,0), dk(metal,.15)) end
  local cf = pivot * CFrame.new(0,1.6,0) * CFrame.Angles(math.rad(-50), 0, 0)
  k:p("DishBack", V(2.4,0.8,2.4), cf, dk(dish,.15))
  for i, s in { {4.4,0.6}, {6.4,1.2}, {8,1.8} } do
    local w, up = s[1], s[2]
    local t = 1.0
    for _, side in { {0, (w-t)/2, w, t}, {0, -(w-t)/2, w, t}, {(w-t)/2, 0, t, w-2*t}, {-(w-t)/2, 0, t, w-2*t} } do
      k:p("Dish", V(side[3], 0.7, side[4]), cf * CFrame.new(side[1], up, side[2]), i == 3 and dish or dk(dish,.06*(3-i)))
    end
  end
  k:p("DishInner", V(3.4,0.3,3.4), cf * CFrame.new(0,0.5,0), dk(dish,.25), {plain = true})
  local tip = cf * CFrame.new(0,4.6,0)
  for _, a in { 0, 120, 240 } do
    local foot = cf * CFrame.Angles(0, math.rad(a), 0) * CFrame.new(0,1.8,-3.6)
    local mid = foot.Position:Lerp(tip.Position, 0.5)
    k:p("Strut", V(0.25,0.25,(tip.Position - foot.Position).Magnitude), CFrame.lookAt(mid, tip.Position), dk(metal,.1), {plain = true})
  end
  k:p("Feed", V(0.9,0.9,0.9), tip, dk(metal,.2), {plain = true})
  k:p("Beacon", V(0.6,0.6,0.6), tip * CFrame.new(0,0.7,0), C(255,80,90), {mat = Enum.Material.Neon, plain = true, fx = true})
end

B.Rocket = function(k,r)
  local white, red, pad = C(238,240,246), C(222,64,74), C(110,112,130)
  k:bev("Pad", V(9,0.8,9), V(0,0,0), pad, {cap = lt(pad,.15)})
  for _,d in { V(1,0,0), V(-1,0,0), V(0,0,1), V(0,0,-1) } do
    local pos = d * 3.6 + V(0, 3.2, 0)
    k:p("Fin", V(0.6,4.6,2.8), CFrame.lookAt(pos, pos + d), red, {wedge = true})
  end
  k:bev("Body", V(4.2,5,4.2), V(0,0.8,0), white)
  k:bev("Band", V(4.4,1.2,4.4), V(0,5.8,0), red)
  k:bev("Body", V(4,5.4,4), V(0,7,0), white)
  k:p("Window", V(1.8,1.8,0.3), V(0,10,-2.05), C(110,200,255), {mat = Enum.Material.Glass, plain = true})
  k:p("WindowRim", V(2.3,2.3,0.2), V(0,10,-1.98), C(180,184,200), {plain = true})
  k:bev("Nose", V(3.2,2,3.2), V(0,12.4,0), red)
  k:bev("Nose", V(2,1.8,2), V(0,14.4,0), red)
  k:p("Tip", V(0.9,1.2,0.9), V(0,16.8,0), C(255,220,90), {mat = Enum.Material.Neon, plain = true})
end

-- chunky leaning trunk, two-tier canopy with glow bulbs on top and hanging underneath
B.AlienTree = function(k,r)
  local bark, leaf = C(104,70,150), C(150,96,206)
  local bulb = ({ C(110,255,200), C(255,120,220), C(150,220,255) })[r:NextInteger(1,3)]
  k:bev("Root", V(4,1,4), V(0,0,0), dk(bark,.15), {yaw = 45})
  local h = r:NextInteger(9, 12)
  local lean = r:NextNumber() < 0.5 and 1 or -1
  local y, x = 1, 0
  for i = 1, 3 do
    local sh = (h - 1) / 3
    k:bev("Trunk", V(2.2 - i*0.2, sh, 2.2 - i*0.2), V(x, y, 0), vary(bark, r, 0.05), {capH = 0.01, inset = 0})
    y += sh; x += lean * 0.5
  end
  k:bev("Canopy", V(8,1.8,8), V(x, y, 0), leaf, {cap = lt(leaf,.15), yaw = 45})
  k:bev("Canopy", V(5.4,1.6,5.4), V(x, y + 1.8, 0), lt(leaf,.08), {cap = lt(leaf,.22), yaw = 0})
  k:p("Bulb", V(2,2,2), V(x, y + 4.4, 0), bulb, {mat = Enum.Material.Neon, plain = true, fx = true})
  for _, a in { 20, 140, 260 } do
    local d = CFrame.Angles(0, math.rad(a), 0) * CFrame.new(0, 0, -3.4)
    k:p("Vine", V(0.5,1.4,0.5), V(x, y - 0.7, 0) + d.Position, dk(leaf,.2), {plain = true})
    k:p("Bulb", V(1.2,1.2,1.2), V(x, y - 1.9, 0) + d.Position, bulb, {mat = Enum.Material.Neon, plain = true})
  end
  for _, a in { 70, 200, 320 } do
    local d = CFrame.Angles(0, math.rad(a), 0) * CFrame.new(0, 0, -2.8)
    k:p("Spot", V(0.9,0.2,0.9), V(x, y + 1.85, 0) + d.Position, bulb, {mat = Enum.Material.Neon, plain = true})
  end
end

-- stout stems with a leafy base; each glowing pod sits in a darker petal collar
B.GlowPods = function(k,r)
  local stem, leaf, mound = C(90,64,140), C(112,76,170), C(112,114,138)
  local glow = ({ C(40,235,170), C(255,70,190) })[r:NextInteger(1,2)]
  k:bev("Mound", V(4.4,0.8,4), V(0,0,0), mound)
  for _, a in { 30, 120, 210, 300 } do
    k:p("Leaf", V(2,0.5,3.6), cfr(0,1.2,0,0,a,0) * CFrame.new(0,0.3,-2.2) * CFrame.Angles(math.rad(28),0,0), leaf, {plain = true})
  end
  for _,s in { {0,0,4.6}, {1.4,0.8,3.2}, {-1.4,0.5,3.8}, {0.5,-1.3,2.4} } do
    k:p("Stem", V(0.9,s[3],0.9), V(s[1], 0.8 + s[3]/2, s[2]), stem)
    local top = 0.8 + s[3]
    k:p("Collar", V(2,0.6,2), V(s[1], top + 0.1, s[2]), dk(leaf,.1), {plain = true})
    k:bev("Pod", V(1.6,2,1.6), V(s[1], top + 0.4, s[2]), glow, {mat = Enum.Material.Neon, cap = lt(glow,.3), capMat = Enum.Material.Neon})
  end
end

B.MoonCrystals = function(k,r)
  local crystal, core = C(110,250,200), C(190,255,230)
  k:bev("Base", V(5,1,4.6), V(0,0,0), C(120,122,144))
  for i,s in { {0,0,6,0,0,1.6}, {1.5,0.6,4.2,12,-16,1.2}, {-1.4,0.3,3.6,-12,14,1.2}, {0.3,-1.4,2.8,16,6,1.0} } do
    local cf = CFrame.new(s[1], 0.8, s[2]) * CFrame.Angles(math.rad(s[4]), math.rad(30), math.rad(s[5]))
    k:p("Crystal", V(s[6], s[3], s[6]), cf * CFrame.new(0, s[3]/2, 0), crystal, {mat = Enum.Material.Glass, tr = 0.2, fx = i == 1})
    if i <= 2 then k:p("Core", V(s[6]*0.4, s[3]*0.7, s[6]*0.4), cf * CFrame.new(0, s[3]*0.4, 0), core, {mat = Enum.Material.Neon, plain = true}) end
    k:p("CrystalTip", V(s[6]*0.6, 0.8, s[6]*0.6), cf * CFrame.new(0, s[3] + 0.4, 0), lt(crystal,.3), {mat = Enum.Material.Glass, tr = 0.2})
  end
end

-- rounded voxel planet (core + three slabs), wide tilted square ring, tiny moon
B.MiniPlanet = function(k,r)
  local body = ({ C(255,150,90), C(150,120,255), C(110,210,160) })[r:NextInteger(1,3)]
  local c = V(0,3,0)
  k:p("Planet", V(5,5,5), c, body)
  k:p("Planet", V(6,3.6,3.6), c, lt(body,.08))
  k:p("Planet", V(3.6,6,3.6), c, lt(body,.08))
  k:p("Planet", V(3.6,3.6,6), c, lt(body,.08))
  k:p("Band", V(5.2,0.9,5.2), c + V(0,1,0), dk(body,.15), {plain = true})
  k:p("Band", V(5.2,0.6,5.2), c + V(0,-1.1,0), dk(body,.1), {plain = true})
  local tilt = CFrame.new(c) * CFrame.Angles(math.rad(28), math.rad(r:NextInteger(0,90)), math.rad(14))
  local ring, rw, ro = C(255,214,140), 1.8, 5.6
  for _, s in { {0, ro}, {0, -ro} } do
    k:p("Ring", V(ro*2 + rw, 0.9, rw), tilt * CFrame.new(s[1], 0, s[2]), ring, {plain = true, nocollide = true})
  end
  for _, s in { {ro, 0}, {-ro, 0} } do
    k:p("Ring", V(rw, 0.9, ro*2 - rw), tilt * CFrame.new(s[1], 0, s[2]), dk(ring,.08), {plain = true, nocollide = true})
  end
  k:p("Moon", V(1.2,1.2,1.2), tilt * CFrame.new(ro + 2.2, 1.4, -1), C(220,222,236), {plain = true, nocollide = true})
end

-- ===== Future Falls (stage 12): white panels, dark steel, saturated neon =====
local FW, FS, FN, FP = C(240,242,246), C(46,50,62), C(255,130,20), C(0,150,255)

-- metal trunk, three square glass tiers with neon bands under each
B.HoloTree = function(k,r)
  local glow = r:NextNumber() < 0.6 and FN or FP
  local leaf = glow == FN and C(70,190,230) or C(200,90,220)
  k:bev("Root", V(3.6,1,3.6), V(0,0,0), FS, {cap = lt(FS,.2), yaw = 45})
  k:bev("Trunk", V(1.6,5,1.6), V(0,1,0), C(150,158,178), {capH = 0.01, inset = 0})
  k:p("TrunkGlow", V(1.7,0.4,1.7), V(0,3.4,0), glow, {mat = Enum.Material.Neon, plain = true})
  local y = 5
  for i, w in { 7.4, 5.6, 3.8 } do
    k:p("Band", V(w + 0.3, 0.4, w + 0.3), V(0, y + 0.2, 0), glow, {mat = Enum.Material.Neon, plain = true, fx = i == 1})
    k:bev("Leaves", V(w, 2.2, w), V(0, y + 0.4, 0), i % 2 == 0 and lt(leaf,.08) or leaf, {mat = Enum.Material.Glass, tr = 0.15, cap = lt(leaf,.3), capMat = Enum.Material.Glass, yaw = (i % 2) * 45})
    y += 2.6
  end
  k:p("Tip", V(1,1,1), V(0, y + 0.6, 0), glow, {mat = Enum.Material.Neon, plain = true})
end

-- slim white skyscraper: glass window bands, setback top, antenna with a beacon
B.Tower = function(k,r)
  local glass = C(60,140,210)
  local glow = r:NextNumber() < 0.5 and FN or FP
  k:bev("Plinth", V(7,1,7), V(0,0,0), FS, {cap = lt(FS,.2)})
  local h = r:NextInteger(12, 15)
  k:bev("Body", V(5,h,5), V(0,1,0), FW, {capH = 0.6})
  for y = 3, h - 1, 3 do
    k:p("Windows", V(5.2,1.4,4.2), V(0, y, 0), glass, {mat = Enum.Material.Glass, plain = true})
    k:p("Windows", V(4.2,1.4,5.2), V(0, y, 0), glass, {mat = Enum.Material.Glass, plain = true})
  end
  k:p("Stripe", V(0.4, h - 1, 5.2), V(0, 1 + h/2, 0), glow, {mat = Enum.Material.Neon, plain = true})
  k:bev("Top", V(3.6,4,3.6), V(0, 1 + h, 0), lt(FW,.0), {cap = C(200,206,220)})
  k:p("TopRing", V(3.9,0.5,3.9), V(0, 3.2 + h, 0), glow, {mat = Enum.Material.Neon, plain = true, fx = true})
  k:p("Antenna", V(0.4,4,0.4), V(0, 7 + h, 0), C(150,158,178), {plain = true})
  k:p("Beacon", V(0.8,0.8,0.8), V(0, 9.3 + h, 0), C(255,70,80), {mat = Enum.Material.Neon, plain = true})
end

-- energy pylon: square foot, slim column through floating neon rings, glowing orb on top
B.Pylon = function(k,r)
  local glow = r:NextNumber() < 0.6 and FN or FP
  k:bev("Foot", V(4.4,1.2,4.4), V(0,0,0), FS, {cap = lt(FS,.2)})
  k:bev("Foot", V(3,1,3), V(0,1.2,0), FW, {yaw = 45})
  k:bev("Column", V(1.2,10,1.2), V(0,2.2,0), C(170,176,196), {capH = 0.01, inset = 0})
  for i, y in { 5, 7.6, 10.2 } do
    local w = 3.6 - i * 0.5
    for _, s in { {0, w/2, w + 0.5, 0.5}, {0, -w/2, w + 0.5, 0.5}, {w/2, 0, 0.5, w - 0.5}, {-w/2, 0, 0.5, w - 0.5} } do
      k:p("Ring", V(s[3], 0.4, s[4]), V(s[1], y, s[2]), glow, {mat = Enum.Material.Neon, plain = true, nocollide = true})
    end
  end
  k:p("Cradle", V(2.4,0.6,2.4), V(0,12.5,0), FW)
  k:p("Orb", V(2.6,2.6,2.6), V(0,14.1,0), glow, {mat = Enum.Material.Neon, plain = true, fx = true}).Shape = Enum.PartType.Ball
end

-- framed capsule with a glowing core
B.PowerCell = function(k,r)
  local glow = r:NextNumber() < 0.6 and FN or FP
  k:bev("Base", V(4,1,4), V(0,0,0), FS, {cap = lt(FS,.2)})
  k:p("Core", V(1.8,4.2,1.8), V(0,3.1,0), glow, {mat = Enum.Material.Neon, plain = true, fx = true})
  k:p("Glass", V(2.6,4.2,2.6), V(0,3.1,0), C(170,220,255), {mat = Enum.Material.Glass, tr = 0.6, plain = true})
  for _, s in { {1,1}, {1,-1}, {-1,1}, {-1,-1} } do
    k:p("Post", V(0.6,4.2,0.6), V(s[1]*1.5, 3.1, s[2]*1.5), FW)
  end
  k:bev("Lid", V(3.8,1,3.8), V(0,5.2,0), FW, {cap = C(200,206,220)})
  k:p("LidGlow", V(1.2,0.3,1.2), V(0,6.35,0), glow, {mat = Enum.Material.Neon, plain = true})
end

-- sleek street lamp: pole, overhanging arm, neon light bar
B.LampPost = function(k,r)
  local glow = r:NextNumber() < 0.7 and FN or FP
  k:bev("Base", V(2.4,0.8,2.4), V(0,0,0), FS, {cap = lt(FS,.2)})
  k:p("Pole", V(0.8,9,0.8), V(0,5.3,0), FW)
  k:p("PoleGlow", V(0.9,3,0.9), V(0,3,0), glow, {mat = Enum.Material.Neon, plain = true})
  k:p("Arm", V(0.8,0.8,3.6), V(0,9.4,-1.4), FW)
  k:p("Head", V(1.4,0.6,3), V(0,9.1,-2.6), FS, {plain = true})
  k:p("Light", V(1,0.25,2.4), V(0,8.7,-2.6), glow, {mat = Enum.Material.Neon, plain = true, fx = true})
end

-- two or three stacked cargo crates with neon seams
B.TechCrate = function(k,r)
  local glow = r:NextNumber() < 0.6 and FN or FP
  local function crate(sz, pos, yaw)
    local base = CFrame.new(pos) * CFrame.Angles(0, math.rad(yaw), 0)
    k:p("Crate", V(sz, sz, sz), base * CFrame.new(0, sz/2, 0), FW)
    for _, s in { {sz/2, 0}, {-sz/2, 0} } do
      k:p("Edge", V(0.5, sz + 0.1, sz + 0.1), base * CFrame.new(s[1], sz/2, 0), FS, {plain = true})
    end
    k:p("Seam", V(sz + 0.15, 0.35, sz + 0.15), base * CFrame.new(0, sz/2, 0), glow, {mat = Enum.Material.Neon, plain = true})
  end
  crate(3.6, V(0,0,0), r:NextInteger(-10,10))
  crate(3, V(3.6,0,0.6), r:NextInteger(10,30))
  if r:NextNumber() < 0.6 then crate(2.6, V(0.3,3.6,0), r:NextInteger(-25,25)) end
end

-- hover car: white body, glass canopy, side fins, neon underglow
B.HoverCar = function(k,r)
  local body = ({ FW, C(255,90,110), C(255,200,70) })[r:NextInteger(1,3)]
  local glow = r:NextNumber() < 0.6 and FN or FP
  local c = V(0,3,0)
  k:p("Body", V(8,1.6,4), c, body)
  k:p("Nose", V(2,1,3.4), c + V(4.6,-0.2,0), body)
  k:p("Tail", V(1.6,2.2,4.2), c + V(-3.6,0.6,0), dk(body,.08))
  k:p("Canopy", V(3.6,1.4,3), c + V(0.6,1.4,0), C(80,170,230), {mat = Enum.Material.Glass, tr = 0.2, plain = true})
  for _, s in { 2.6, -2.6 } do
    k:p("Fin", V(3,0.5,1.4), c + V(-2.4,0,s), FS, {plain = true, nocollide = true})
  end
  k:p("Underglow", V(7,0.3,3.4), c + V(0,-0.95,0), glow, {mat = Enum.Material.Neon, plain = true, nocollide = true, fx = true})
  k:p("Thruster", V(0.4,1.2,2.6), c + V(-4.6,0.4,0), glow, {mat = Enum.Material.Neon, plain = true, nocollide = true})
end

-- white wind turbine; blades + hub in a "Rotor" model (spun by the stage's FloatAnimator via the Spin attribute)
B.WindTurbine = function(k,r)
  k:bev("Foot", V(4,1,4), V(0,0,0), FS, {cap = lt(FS,.2)})
  k:p("Mast", V(1.4,6,1.4), V(0,4,0), FW)
  k:p("Mast", V(1.1,6,1.1), V(0,10,0), FW)
  k:p("MastGlow", V(1.5,0.5,1.5), V(0,7,0), FN, {mat = Enum.Material.Neon, plain = true})
  k:bev("Nacelle", V(1.8,1.8,3.6), V(0,13,0.4), FW, {cap = C(214,218,228)})
  local rotor = Instance.new("Model"); rotor.Name = "Rotor"
  local hubCF = CFrame.new(0, 13.9, -1.8)
  local hub = k:p("Hub", V(1.4,1.4,1.2), hubCF, FN, {mat = Enum.Material.Neon, plain = true})
  hub.Parent = rotor
  for i = 0, 2 do
    local a = CFrame.Angles(0, 0, math.rad(i * 120 + r:NextInteger(0, 119)))
    local b = k:p("Blade", V(0.9, 6.5, 0.3), hubCF * a * CFrame.new(0, 3.9, 0), FW, {plain = true, nocollide = true})
    b.Parent = rotor
    local t = k:p("BladeTip", V(0.95, 1, 0.35), hubCF * a * CFrame.new(0, 6.7, 0), FN, {plain = true, nocollide = true})
    t.Parent = rotor
  end
  rotor.PrimaryPart = hub
  rotor.Parent = k.m
  k.m:SetAttribute("Spin", r:NextNumber(0.6, 1.1))
end

-- two posts holding a glowing screen with a few dark "text" bars
B.HoloSign = function(k,r)
  local glow = r:NextNumber() < 0.5 and FN or FP
  for _, sx in { -3.4, 3.4 } do
    k:bev("Post", V(1,8,1), V(sx,0,0), FS, {cap = lt(FS,.2), capH = 0.3})
  end
  k:p("Frame", V(8.6,5.2,1), V(0,8.4,0), FW)
  k:p("Screen", V(7.6,4.2,1.1), V(0,8.4,0), glow, {mat = Enum.Material.Neon, plain = true, fx = true})
  for i, w in { 5.4, 3.6, 4.6 } do
    k:p("Text", V(w, 0.5, 1.15), V(-3.8 + 0.4 + w/2, 9.8 - i * 0.9, 0), dk(glow, .55), {plain = true})
  end
  k:p("Roof", V(9.2,0.5,1.6), V(0,11.25,0), FS, {plain = true})
end

-- cute boxy robot: tread base, white body with chest light, head with visor, antenna
B.Robot = function(k,r)
  local glow = r:NextNumber() < 0.5 and FN or FP
  for _, sx in { -1.3, 1.3 } do k:bev("Tread", V(1.2,1.2,3.2), V(sx,0,0), FS, {cap = lt(FS,.2), capH = 0.3}) end
  k:p("Hip", V(2,0.6,1.6), V(0,1.5,0), FS, {plain = true})
  k:bev("Body", V(3.2,3,2.4), V(0,1.8,0), FW, {cap = C(214,218,228)})
  k:p("Chest", V(1.2,1.2,0.2), V(0,3.2,-1.25), glow, {mat = Enum.Material.Neon, plain = true, fx = true})
  for _, sx in { -1.95, 1.95 } do
    k:p("Arm", V(0.7,2.4,0.7), cfr(sx,3,-0.2,-20,0,sx > 0 and -10 or 10), C(200,204,216), {plain = true})
    k:p("Hand", V(0.9,0.6,0.9), cfr(sx * 1.05,1.8,-0.6,-20,0,0), FS, {plain = true})
  end
  k:p("Neck", V(0.8,0.4,0.8), V(0,5,0), FS, {plain = true})
  k:bev("Head", V(2.6,2,2.2), V(0,5.2,0), FW, {cap = C(214,218,228), capH = 0.3})
  k:p("Visor", V(2,0.7,0.2), V(0,6.2,-1.15), FP, {mat = Enum.Material.Neon, plain = true})
  k:p("Antenna", V(0.2,1.2,0.2), V(0.6,7.8,0), FS, {plain = true})
  k:p("AntennaTip", V(0.5,0.5,0.5), V(0.6,8.5,0), FN, {mat = Enum.Material.Neon, plain = true})
end

-- small quad drone: body, four arms with rotor discs, a light underneath
B.Drone = function(k,r)
  local c = V(0,2,0)
  k:p("Body", V(2.6,1,2.6), c, FW)
  k:p("Dome", V(1.6,0.6,1.6), c + V(0,0.8,0), FP, {mat = Enum.Material.Glass, plain = true})
  for _, d in { V(1,0,1), V(1,0,-1), V(-1,0,1), V(-1,0,-1) } do
    k:p("Arm", V(0.4,0.3,2.4), CFrame.lookAt(c + d * 1.1, c + d * 2.2), FS, {plain = true, nocollide = true})
    k:p("Rotor", V(2,0.15,2), c + d * 1.9 + V(0,0.4,0), C(200,204,216), {plain = true, nocollide = true, tr = 0.3})
  end
  k:p("Light", V(0.8,0.3,0.8), c + V(0,-0.6,0), FN, {mat = Enum.Material.Neon, plain = true, fx = true})
end

M.builders = B
function M.has(name) return B[name] ~= nil end
function M.build(name, rng, o)
  local k = setmetatable({ m = Instance.new("Model"), fx = {} }, K)
  k.m.Name = name
  B[name](k, rng or Random.new(), o)
  k.m.WorldPivot = CFrame.new()
  return k.m, k.fx
end
return M
