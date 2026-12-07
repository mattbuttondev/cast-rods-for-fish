local K = require(game.ServerStorage.DevTools.CreaturePartKit:Clone())
local V3, CF, rad = Vector3.new, CFrame.new, math.rad
local function rgb(r,g,b) return Color3.fromRGB(r,g,b) end
local BACK, BACKL = rgb(22,150,110), rgb(36,176,128)
local SIDE, SIDE2 = rgb(30,192,198), rgb(66,214,212)
local BELLY, BELLY2 = rgb(255,222,100), rgb(255,204,70)
local WHITE, EYE = rgb(250,250,250), rgb(20,20,32)
local BEAK, BEAKT, LOWER = rgb(255,198,44), rgb(240,140,24), rgb(62,56,72)
local RED, RED2, YEL, GRN = rgb(228,34,42), rgb(200,22,38), rgb(255,208,32), rgb(64,192,72)
local BLUE, BLUED, SKYB = rgb(30,98,232), rgb(18,58,168), rgb(44,152,242)
local T = _G.WingTweak or {}
local part, chain, frame = K.part, K.chain, K.frame

local kit = K.new("Parrotwing")
local body = kit:group("Body")
local stock = kit:group("TailStock", { Joint = CF(10, 10, 0) })
local tail = kit:group("TailFin", { Joint = CF(12.6, 10, 0) })
local YC = 10
local function profile(x)
  local t = (x + 0.5) / (x < -0.5 and 10.6 or 12.2)
  local k = math.max(0, 1 - math.abs(t) ^ 2.4) ^ 0.55
  return 5.4 * k, 3.3 * k
end

-- body: octagonal slices (narrow tall core + wide short band)
local i = 0
for x = -9.6, 10.4, 1.25 do
  i += 1
  local hh, hd = profile(x)
  hh, hd = math.max(hh, 1.6), math.max(hd, 1.1)
  local e = (i % 2 == 0) and 0.1 or -0.1
  part(body, "Back", V3(1.24, hh + e, 2 * hd * 0.62), CF(x, YC + (hh + e) / 2, 0), (i % 2 == 0) and BACK or BACKL)
  part(body, "Belly", V3(1.18, hh + e, 2 * hd * 0.58), CF(x, YC - (hh + e) / 2, 0), (i % 2 == 0) and BELLY or BELLY2)
  part(body, "Side", V3(1.3, 2 * hh * 0.66 + e, 2 * hd + e * 0.7 + (i % 3) * 0.05), CF(x, YC + 0.15, 0), (i % 2 == 0) and SIDE or SIDE2)
end
-- face patch + eye
for _, sd in { 1, -1 } do
  local _, hd = profile(-6.6)
  local z = (hd + 0.12) * sd
  part(body, "FacePatch", V3(3.2, 3.2, 0.3), CF(-6.9, 11.3, z), WHITE)
  part(body, "Eye", V3(1.7, 1.9, 0.3), CF(-7.1, 11.4, z + 0.06 * sd), EYE)
  part(body, "EyeShine", V3(0.6, 0.6, 0.3), CF(-7.5, 11.95, z + 0.12 * sd), WHITE)
end
-- hooked parrot beak
part(body, "Beak", V3(2.6, 2.6, 2.8), CF(-10.8, 10.9, 0), BEAK)
chain(body, "BeakHook", { V3(-11.6, 11.7, 0), V3(-13.2, 11.5, 0), V3(-14.1, 10.3, 0), V3(-13.9, 8.9, 0) },
  function(i, f) local w = 2.1 - 0.9 * f return w, 1.9 - 0.6 * f end, function(i, f) return f > 0.7 and BEAKT or BEAK end, Vector3.zAxis)
part(body, "LowerBeak", V3(2.4, 1.4, 2.2), CF(-11.6, 8.6, 0), LOWER)
-- red crest
for k, a in { 84, 64, 46 } do
  local hh = profile(-8.4 + k)
  local o = V3(-9.4 + k * 1.1, YC + hh - 0.7, 0)
  local d = V3(math.cos(rad(a)), math.sin(rad(a)), 0)
  local L = ({ 3.6, 4.4, 3.6 })[k]
  part(body, "Crest", V3(1.5, 0.5 + k * 0.08, L), frame(o + d * L / 2, d, Vector3.zAxis), YEL)
  part(body, "CrestTip", V3(1.1, 0.58 + k * 0.08, 1.1), frame(o + d * (L + 0.3), d, Vector3.zAxis), RED)
end
-- small yellow belly fins
for k, a in { -100, -125 } do
  local o = V3(-1.5 + k * 0.6, YC - 4.6, 0)
  local d = V3(math.cos(rad(a)), math.sin(rad(a)), 0)
  for _, sd in { 1, -1 } do
    part(body, "BellyFin", V3(1.2, 0.4, 2.8), frame(o + d * 1.4 + V3(0, 0, 0.9 * sd + 0.05 * k), d, Vector3.zAxis), YEL)
  end
end
for k, a in { -70, -45 } do
  local o = V3(6 + k * 0.8, YC - 3.6, 0)
  local d = V3(math.cos(rad(a)), math.sin(rad(a)), 0)
  part(body, "AnalFin", V3(1.3, 0.4 + 0.06 * k, 2.6), frame(o + d * 1.3, d, Vector3.zAxis), YEL)
end

-- tail stock + parrot tail feathers
for k, x in { 11.0, 12.2 } do
  part(stock, "Stock", V3(1.4, 3.4 - k * 0.6, 2.4 - k * 0.4), CF(x, YC, 0), k == 1 and SIDE or SIDE2)
end
local zc = { 0.12, 0.04, -0.04, -0.12 }
for k, a in { -30, -15, 0, 15, 30 } do
  local d = V3(math.cos(rad(a)), math.sin(rad(a)), 0)
  local L = 8.6 - math.abs(a) / 15 * 0.9
  local o = V3(12.3, YC, zc[k % 4 + 1])
  part(tail, "TailFeather", V3(1.9, 0.4, L * 0.72), frame(o + d * L * 0.36, d, Vector3.zAxis), (k % 2 == 0) and RED2 or RED)
  part(tail, "TailTip", V3(1.5, 0.46, L * 0.34), frame(o + d * L * 0.86, d, Vector3.zAxis), BLUE)
end

-- wings: macaw-style, in the pectoral groups so they flap
local ELEV = rad(T.elev or 56)
local SWEEP = T.sweep or 0.28
for _, sd in { 1, -1 } do
  local hh = profile(-1.5)
  local sh = V3(-1.8, YC + hh - 0.9, 1.3 * sd)
  local g = kit:group(sd == 1 and "PectoralFinL" or "PectoralFinR", {
    Joint = CFrame.fromMatrix(sh, V3(0, 1, 0), V3(1, 0, 0)), Side = sd })
  local S = V3(SWEEP, math.sin(ELEV), math.cos(ELEV) * sd).Unit
  local C = (V3(1, 0, 0) - S * S.X).Unit
  local N = (sd == 1) and C:Cross(S) or S:Cross(C)
  local function at(s, c, n) return sh + S * s + C * c + N * n end
  local lvl = 0
  local function feather(name, s, c, th, L, w, n, col, tipCol, tipLen)
    lvl += 1
    local d = (C * math.cos(rad(th)) + S * math.sin(rad(th))).Unit
    local nn = n + (lvl % 3) * 0.045
    local o = at(s, c, nn)
    local body = tipCol and L * (1 - (tipLen or 0.3)) or L
    part(g, name, V3(w, 0.36, body), frame(o + d * body / 2, d, N), col)
    if tipCol then
      local tl = L * (tipLen or 0.3)
      part(g, name .. "Tip", V3(w * 0.8, 0.4, tl), frame(o + d * (body + tl / 2 - 0.1), d, N), tipCol)
    end
  end
  local SPAN = T.span or 10
  -- flight feathers (bottom layer)
  for k = 0, 4 do
    local s = 0.8 + k * 1.15
    feather("Secondary", s, 1.2, 6 + k * 3, 6.0 + k * 0.15, 1.7, 0, (k % 2 == 0) and BLUE or SKYB, BLUED, 0.25)
  end
  for k = 0, 4 do
    local s = 6.4 + k * 0.9
    feather("Primary", s, 0.6, 26 + k * 10, 6.4 + k * 0.4, 1.6, 0.02, (k % 2 == 0) and SKYB or BLUE, BLUED, 0.25)
  end
  -- yellow coverts with green tips
  for k = 0, 6 do
    local s = 0.6 + k * 1.45
    feather("Covert", s, 0.8, 8 + k * 4, 3.0, 1.8, 0.4, YEL, GRN, 0.3)
  end
  -- red shoulder coverts
  for k = 0, 6 do
    local s = 0.3 + k * 1.45
    feather("Shoulder", s, -0.2, 6 + k * 4, 2.2, 1.8, 0.75, (k % 2 == 0) and RED or RED2)
  end
  -- leading edge
  chain(g, "WingEdge", { at(-0.4, -0.6, 0.6), at(SPAN * 0.55, -0.9, 0.62), at(SPAN, -0.2, 0.5) },
    function(i, f) return 1.4 - 0.4 * f, 1.0 end, function() return RED end, N)
end

return kit:build({ Phase = 0.62, DisplayName = "Parrotwing", MouthPoint = V3(-13.6, 9.6, 0),
  TailPeriod = 0.9, SwimSpeed = 6, Forward = V3(-1, 0, 0), SwimArea = Vector2.new(50, 50) })
