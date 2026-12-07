local VK = require(game.ServerStorage.DevTools.CreatureVoxelKit:Clone())
local K = require(game.ServerStorage.DevTools.CreaturePartKit:Clone())
local V3, CF, rad = Vector3.new, CFrame.new, math.rad
local function rgb(r,g,b) return Color3.fromRGB(r,g,b) end
local BODY, SIDE, TOPC = rgb(186,170,236), rgb(204,194,244), rgb(150,130,218)
local PALE, WHITE = rgb(236,234,252), rgb(255,255,255)
local CREAM, GOLD, GOLDD, GOLDL = rgb(255,236,170), rgb(255,204,76), rgb(230,160,44), rgb(255,236,160)
local MINT, MINTL, MINTD = rgb(100,240,192), rgb(184,255,230), rgb(52,204,164)
local PEARL, CRATER, MOUTH, TONGUE, BLACK, YEL = rgb(255,244,196), rgb(236,206,140), rgb(80,26,96), rgb(236,110,170), rgb(24,14,40), rgb(255,212,52)
local T = _G.MoonTweak or {}
local XS = T.xs or 0.8

local kit = K.new("MoonDragon")
local head = kit:group("Head", { Joint = CF(-15, 11.5, 0), SwingAxis = V3(0,1,0), SwingDegrees = 5, SwingSpeed = 0.5 })
local body = kit:group("Body")
local cutsF = { 0.42, 0.6, 0.78 }
local segs, legs = {}, {}
local part, chain, frame = K.part, K.chain, K.frame
local cps = {
  {-15, 11.5, 0, 2.3, 2.0}, {-12.6, 8.0, 0.4, 2.4, 2.1}, {-8, 5.3, 1.2, 2.45, 2.15}, {-3, 5.6, 1.4, 2.4, 2.1},
  {1.5, 8.6, 0.6, 2.35, 2.05}, {6, 10.1, -0.8, 2.25, 2.0}, {11, 8.2, -1.8, 2.1, 1.88}, {16, 5.0, -1.4, 1.95, 1.74},
  {21.5, 4.4, 0, 1.75, 1.56}, {26.5, 6.0, 1.0, 1.5, 1.34}, {30.5, 8.4, 1.0, 1.22, 1.08}, {33.5, 10.8, 0.4, 0.98, 0.88},
}
for i, c in cps do if i > 1 then c[1] = -15 + (c[1] + 15) * XS end end
for _, c in cps do c[4] *= 0.8 c[5] *= 0.82 end
local spine = VK.spline(cps, 1.6)
for i, f in cutsF do
  local best for _, s in spine do if s.f >= f then best = s break end end
  segs[i] = kit:group("Segment" .. i, { Joint = CF(best.p) })
end
local function groupFor(f)
  for i = #cutsF, 1, -1 do if f >= cutsF[i] then return segs[i] end end
  return body
end
local function sampleAt(x)
  local best, bd for _, s in spine do local d = math.abs(s.p.X - x) if not bd or d < bd then best, bd = s, d end end
  return best
end
local backX = -15 + (17.5 + 15) * XS
for _, L in { {"LegFL", 1}, {"LegFR", -1}, {"LegBL", 1}, {"LegBR", -1} } do
  legs[L[1]] = kit:group(L[1], { Side = L[2], SwingAxis = V3(0,0,1), SwingDegrees = 8, SwingSpeed = 0.8 })
end

for i, s in spine do
  local g = groupFor(s.f)
  local fr = frame(s.p, s.t)
  local alt = i % 2 == 0
  local r, rs = s.r + (alt and 0.06 or 0), s.rs + (alt and 0.06 or 0)
  local len = 2.05
  part(g, "hide", V3(rs * 2, r * 2, len), fr, alt and SIDE or BODY)
  part(g, "flank", V3(rs * 2 + 0.12, r * 0.9, len * 0.96), fr * CF(0, -r * 0.5, 0), alt and PALE or WHITE)
  part(g, "dorsalPlate", V3(rs * 1.5, 0.5, len * 0.92), fr * CF(0, r + 0.05, 0), TOPC)
  part(g, "bellyPlate", V3(rs * 1.45, 0.45, len * 0.88), fr * CF(0, -r - 0.02, 0), alt and GOLD or CREAM)
  if i % 3 == 0 and s.f < 0.95 then
    part(g, "goldBand", V3(rs * 2 + 0.3, r * 2 + 0.3, 0.42), fr * CF(0, 0, 0.4), GOLDD)
  end
  if (s.f < 0.3 or i % 2 == 1) and s.f < 0.88 then
    local h = s.f < 0.3 and (5.0 - 6.5 * s.f) or (2.9 - 1.9 * ((s.f - 0.3) / 0.58))
    local w = h > 2.4 and 1.0 or 0.7
    local c
    if s.f < 0.3 then
      local base = (fr * CF(0, r + h * 0.12, 0)).Position
      c = CFrame.new(base) * CFrame.Angles(0, rad(90), 0) * CFrame.Angles(rad(36 + 30 * (s.f / 0.3)), 0, 0)
    else
      c = fr * CF(0, r + h * 0.18, 0) * CFrame.Angles(rad(58), 0, 0)
    end
    part(g, "crystal", V3(w, h, h), c, MINT)
    part(g, "crystalHi", V3(w + 0.12, h * 0.5, h * 0.5), c * CF(0, h * 0.2, -h * 0.2), MINTL)
    part(g, "crystalBase", V3(w + 0.06, h * 0.45, h * 0.45), c * CF(0, -h * 0.24, h * 0.24), MINTD)
    if s.f < 0.3 then
      local zs = (i % 2 == 0) and 1 or -1
      local c2 = c * CF(0.8 * zs, -h * 0.2, h * 0.12) * CFrame.Angles(rad(12), 0, rad(-12 * zs))
      part(g, "crystal", V3(w - 0.25, h * 0.62, h * 0.62), c2, (i % 2 == 0) and MINTL or MINTD)
    end
  end
end
do
  local s = spine[#spine]
  local g = segs[3]
  local E = s.p + s.t * 0.6
  for k, a in { -55, -27, 0, 27, 55 } do
    local L = ({ 3.6, 4.6, 5.2, 4.6, 3.6 })[k]
    local dir = (CFrame.fromAxisAngle(Vector3.zAxis, rad(a)) * s.t).Unit
    local zoff = (k % 2 == 0) and 0.15 or -0.15
    part(g, "tailCrystal", V3(1.6, 0.5, L * 0.7), frame(E + dir * L * 0.3 + V3(0, 0, zoff), dir, Vector3.zAxis), MINT)
    part(g, "tailCrystalTip", V3(1.0, 0.56, L * 0.42), frame(E + dir * L * 0.76 + V3(0, 0, zoff), dir, Vector3.zAxis), MINTL)
  end
end

local H = V3(-17, 13.5, 0)
part(head, "cranium", V3(5.2, 4.4, 4.4), CF(H), BODY)
part(head, "craniumTop", V3(4.6, 0.5, 3.6), CF(H + V3(0.2, 2.2, 0)), TOPC)
part(head, "neckRuff", V3(3.0, 3.6, 4.8), CF(H + V3(2.2, -0.8, 0)), SIDE)
part(head, "snout", V3(5.4, 2.2, 3.4), CF(-21.6, 13.8, 0), BODY)
part(head, "snoutTop", V3(5.0, 0.45, 2.7), CF(-21.4, 15.0, 0), TOPC)
part(head, "nose", V3(1.4, 2.6, 3.6), CF(-24.0, 14.0, 0), SIDE)
for _, sd in { 1, -1 } do part(head, "nostril", V3(0.55, 0.3, 0.6), CF(-24.1, 15.32, 0.9 * sd), MOUTH) end
part(head, "upperLip", V3(6.6, 0.5, 3.2), CF(-21.0, 12.75, 0), PALE)
for _, sd in { 1, -1 } do
  part(head, "fang", V3(0.5, 1.1, 0.5), CF(-23.3, 12.1, 1.15 * sd), WHITE)
  part(head, "fang", V3(0.45, 0.8, 0.45), CF(-20.6, 12.2, 1.25 * sd), WHITE)
end
local hinge = V3(-17.6, 12.3, 0)
local jaw = CF(hinge) * CFrame.Angles(0, 0, rad(24))
part(head, "jaw", V3(6.6, 1.3, 3.0), jaw * CF(-3.3, -0.65, 0), BODY)
part(head, "jawBelly", V3(6.0, 0.4, 2.5), jaw * CF(-3.1, -1.4, 0), PALE)
part(head, "tongue", V3(4.4, 0.35, 1.5), jaw * CF(-3.4, 0.08, 0), TONGUE)
for _, sd in { 1, -1 } do
  part(head, "fang", V3(0.45, 0.9, 0.45), jaw * CF(-6.0, 0.4, 1.05 * sd), WHITE)
  part(head, "fang", V3(0.4, 0.7, 0.4), jaw * CF(-3.8, 0.3, 1.1 * sd), WHITE)
end
part(head, "mouth", V3(6.0, 2.6, 2.4), CF(hinge) * CFrame.Angles(0, 0, rad(12)) * CF(-3.1, 0.15, 0), MOUTH)
for _, sd in { 1, -1 } do
  local z = 2.2 * sd
  part(head, "eyeRim", V3(2.7, 2.3, 0.3), CF(-17.9, 14.2, z + 0.05 * sd), BLACK)
  part(head, "eye", V3(2.1, 1.7, 0.3), CF(-17.9, 14.2, z + 0.1 * sd), YEL)
  part(head, "pupil", V3(0.6, 1.5, 0.3), CF(-17.7, 14.15, z + 0.15 * sd), BLACK)
  part(head, "shine", V3(0.5, 0.5, 0.3), CF(-18.4, 14.65, z + 0.2 * sd), WHITE)
  part(head, "brow", V3(3.2, 0.6, 0.9), CF(-17.6, 15.7, 1.85 * sd) * CFrame.Angles(0, 0, rad(-12)), TOPC)
  local arc = K.bezier(V3(-15.8, 15.4, 1.2 * sd), V3(-15.6, 18.8, 1.35 * sd), V3(-13.2, 20.8, 1.5 * sd), V3(-9.6, 21.0, 1.6 * sd), 8)
  chain(head, "antler", arc, function(i, f) local t = 0.9 - 0.45 * f return t, t end, function(i, f) return f > 0.8 and GOLDL or GOLD end, Vector3.zAxis)
  chain(head, "antler", { arc[4], arc[4] + V3(-0.9, 2.0, 0) }, function() return 0.55, 0.55 end, function() return GOLDL end, Vector3.zAxis)
  chain(head, "antler", { arc[7], arc[7] + V3(-0.3, 1.7, 0) }, function() return 0.48, 0.48 end, function() return GOLDL end, Vector3.zAxis)
  local wh = K.bezier(V3(-23.6, 13.0, 1.9 * sd), V3(-22.2, 10.2, 3.6 * sd), V3(-16, 9.2, 4.3 * sd), V3(-10.5, 10.6, 4.1 * sd), 10)
  chain(head, "whisker", wh, function() return 0.36, 0.36 end, function(i, f) return f > 0.85 and GOLDL or GOLD end)
  for k, a in { -28, 0, 28 } do
    local dir = V3(math.cos(rad(a)), math.sin(rad(a)) + 0.25, 0).Unit
    local o = V3(-15.6, 12.4, 2.25 * sd)
    local L = k == 2 and 3.4 or 2.6
    part(head, "frill", V3(1.0, 0.3, L), frame(o + dir * L / 2, dir, Vector3.zAxis), k == 2 and MINTL or MINT)
  end
end

for name, g in legs do
  local sd = name:sub(-1) == "L" and 1 or -1
  local front = name:sub(4, 4) == "F"
  local s = sampleAt(front and -7 or backX)
  local top = s.p - V3(0, s.r * 0.6, 0) + V3(0, 0, (s.rs + 0.1) * sd)
  g:SetAttribute("Joint", CF(top))
  if name == "LegFL" then
    local hand = V3(-10.0, 3.6, 0.9)
    chain(g, "arm", { top, top + V3(-0.6, -1.6, 0.3), hand }, function() return 1.2, 1.2 end, function() return BODY end)
    local pc = V3(-12.4, 3.4, 0)
    part(g, "pearl", V3(3.2, 2.4, 2.4), CF(pc), PEARL)
    part(g, "pearl", V3(2.4, 3.2, 2.4), CF(pc), PEARL)
    part(g, "pearl", V3(2.4, 2.4, 3.2), CF(pc), PEARL)
    for _, zz in { 1.65, -1.65 } do
      part(g, "crater", V3(0.7, 0.7, 0.2), CF(pc + V3(-0.4, 0.5, zz)), CRATER)
      part(g, "crater", V3(0.5, 0.5, 0.2), CF(pc + V3(0.6, -0.5, zz)), CRATER)
      part(g, "pearlShine", V3(0.6, 0.6, 0.2), CF(pc + V3(-0.7, 0.9, zz * 1.03)), WHITE)
    end
    for k, dy in { 0.8, -0.2 } do part(g, "claw", V3(1.0, 0.35, 0.4), CF(hand + V3(-0.9, dy, 0.35)), GOLD) end
  else
    local foot = V3(top.X - 0.4, 0.35, top.Z + 0.3 * sd)
    chain(g, "leg", { top, top + V3(0.5, -(top.Y - 1.2) * 0.55, 0.2 * sd), V3(foot.X, 1.0, foot.Z) }, function() return 1.15, 1.15 end, function() return BODY end)
    part(g, "foot", V3(2.0, 0.7, 1.5), CF(foot + V3(-0.3, 0, 0)), SIDE)
    for _, dz in { -0.5, 0, 0.5 } do part(g, "claw", V3(0.5, 0.4, 0.3), CF(foot + V3(-1.5, -0.1, dz)), GOLD) end
  end
end
local function grow(parts, centre, k)
  for _, p in parts do
    local rot = p.CFrame.Rotation
    p.Size *= k
    p.CFrame = CFrame.new(centre + (p.Position - centre) * k) * rot
  end
end
local J = V3(-15, 11.5, 0)
local HS = T.head or 1.2
grow(head:GetChildren(), J, HS)
local pearl = {}
for _, p in legs.LegFL:GetChildren() do if p.Name:find("pearl") or p.Name == "crater" then table.insert(pearl, p) end end
grow(pearl, V3(-12.4, 3.4, 0), T.pearl or 1.3)
return kit:build({ Phase = 0.84, DisplayName = "Moon Dragon", MouthPoint = J + (V3(-23, 11.6, 0) - J) * HS })
