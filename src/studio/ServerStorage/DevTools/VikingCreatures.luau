-- Stage 13 Viking Fjords creatures (2026-12-08). Built with ThemedCreatureKit; each builder returns
-- a Model at voxel scale (head -X, pivot identity). M.buildAll() -> { Model } in Index order.
local SS = game:GetService("ServerStorage")
local K = require((SS.DevTools:FindFirstChild("ThemedCreatureKit") or SS.TempGuis.ThemedCreatureKit):Clone())
local R, V3, H = K.rgb, Vector3.new, K.hash
local SIDES = { 1, -1 }

local P = {
	black = R(30, 30, 36), white = R(240, 240, 236), cream = R(236, 222, 190), grey = R(130, 134, 142),
	iron = R(150, 154, 162), ironD = R(92, 96, 106), gold = R(232, 176, 48), goldL = R(255, 214, 90),
	leather = R(104, 62, 34), red = R(182, 46, 40), rune = R(80, 200, 235), dark = R(22, 22, 28),
	orange = R(245, 140, 40), hoof = R(56, 50, 46),
}

local B = {}

-- 1. Horned Puffin (Mythic): upright puffin in a horned Viking helmet
function B.HornedPuffin()
	local k = K.new("HornedPuffin", "Horned Puffin")
	local body = k:group("Body")
	body:ellip(1, 10, 0, 5, 7, 4.5, function(x, y, z, n)
		return if n[1] < -0.15 and n[2] < 0.65 then P.white else P.black
	end)
	local head = k:joint("Head", 0.5, 16, 0, V3(0, 1, 0), 10, 0.6)
	head:ellip(-0.5, 19, 0, 4.5, 4.5, 4, function(x, y, z, n)
		return if n[2] > 0.45 or n[1] > 0.5 then P.black else R(226, 228, 232)
	end)
	-- big striped beak
	for x = -5, -10, -1 do
		local t = (-5 - x) / 5
		local hh, yc, hw = 2.7 * (1 - t) + 0.5, 18 - t * 1.2, math.max(0.5, 2.1 * (1 - t * 0.7))
		local c = if t < 0.18 then R(118, 130, 150) elseif t < 0.4 then R(250, 186, 56) else R(232, 78, 40)
		for y = math.round(yc - hh), math.round(yc + hh) do
			for z = -math.round(hw), math.round(hw) do
				head:set(x, y, z, if x == -8 and y >= yc then R(250, 186, 56) else c)
			end
		end
	end
	for _, s in SIDES do
		head:set(-4, 16, 3 * s, R(250, 200, 70)) -- gape rosette
		head:eye(-3, 19, s, 2, 2, P.dark, R(220, 64, 52))
		head:surfZ(-2, 22, s, R(150, 154, 162))
	end
	-- helmet: iron dome, gold band + crest, two horns
	head:ellip(-0.5, 20.5, 0, 5, 4, 4.6, function(x, y, z)
		return if y == 21 or (z == 0 and y > 23) then P.gold else P.iron
	end, 2, function(x, y)
		return y >= 21
	end)
	for _, s in SIDES do
		head:set(-5, 21, 2 * s, P.goldL)
		head:tube({ { -0.5, 22, 4.4 * s, 1.3 }, { -0.5, 22.6, 7 * s, 1.15 }, { -0.8, 24.6, 9.2 * s, 0.95 }, { -1.3, 27.4, 9.9 * s, 0.7 } }, function(x, y, z, n)
			return if n[1] > 0.78 then R(196, 180, 146) else P.cream
		end)
		head:ellip(-0.5, 22.3, 4.4 * s, 1.4, 1.4, 0.6, P.gold)
	end
	for _, s in SIDES do
		local w = k:joint(s > 0 and "WingL" or "WingR", 1.5, 15, 4 * s, V3(1, 0, 0), 18, 1.1, s)
		w:ellip(3, 11.5, 4.4 * s, 2.6, 4.4, 1.1, P.black, 2, function(x, y, z)
			return z * s >= 4
		end)
		local leg = k:group(s > 0 and "LegL" or "LegR", {
			Joint = CFrame.new(1, 4, 2 * s), Side = s, SwingAxis = V3(0, 0, 1), SwingDegrees = 14, SwingSpeed = 1,
		})
		leg:box(1, 1, 2 * s, 1, 3, 2 * s, P.orange)
		leg:box(-2, 0, math.min(1 * s, 3 * s), 2, 0, math.max(1 * s, 3 * s), P.orange)
	end
	local tail = k:joint("Tail", 5.5, 6, 0, V3(0, 1, 0), 12, 0.9)
	tail:box(6, 4, -1, 8, 5, 1, P.black)
	k.mouth = V3(-10, 17, 0)
	return k:build()
end

-- 2. Skog Lynx (Mythic): spotted forest lynx with a rune collar
function B.SkogLynx()
	local k = K.new("SkogLynx", "Skog Lynx")
	local fur, belly, spot = R(196, 150, 98), R(234, 210, 168), R(122, 84, 52)
	local body = k:group("Body")
	body:ellip(2, 12, 0, 9, 4.8, 4.2, function(x, y, z, n)
		if n[2] < -0.35 then
			return belly
		end
		return if H(math.floor(x / 2), math.floor(y / 2), math.floor(z / 2), 3) < 0.2 then spot else fur
	end)
	body:ellip(-5.5, 11.5, 0, 3.2, 4.2, 3.8, belly)
	body:tube({ { -5, 14, 0, 3.3 }, { -8, 16, 0, 3.1 } }, fur)
	-- leather collar with a gold rune disc
	for a = 0, 345, 15 do
		local r = math.rad(a)
		for _, x in { -7, -6 } do
			body:set(x, 15.5 + 3.4 * math.cos(r), 3.4 * math.sin(r), P.leather)
		end
	end
	body:box(-9, 10, -1, -9, 12, 1, P.gold)
	body:set(-10, 11, 0, P.rune)
	for _, s in SIDES do
		k:leg(s > 0 and "LegFL" or "LegFR", -5, 2.6 * s, s, 11, 1.7, fur, belly, V3(4, 2, 3))
		k:leg(s > 0 and "LegBL" or "LegBR", 8, 2.6 * s, s, 11, 1.9, fur, belly, V3(4, 2, 3))
	end
	local head = k:joint("Head", -8, 16, 0, V3(0, 1, 0), 10, 0.6)
	head:ellip(-10.5, 17.5, 0, 4, 3.8, 4.2, fur)
	head:ellip(-13.6, 15.8, 0, 1.9, 1.6, 2.2, belly)
	head:box(-15, 16, 0, -15, 17, 0, R(170, 96, 96))
	for _, s in SIDES do
		head:ellip(-9.5, 15, 4 * s, 2.2, 2.6, 1.6, function(x, y)
			return if y == 15 or y == 13 then spot else belly
		end)
		head:eye(-13, 18, s, 2, 2, R(214, 198, 60), R(70, 48, 30), nil, P.dark)
		-- tufted ears
		head:box(-11, 20, math.round(2.6 * s), -9, 21, math.round(2.6 * s), fur)
		head:box(-10, 22, math.round(2.6 * s), -10, 23, math.round(2.6 * s), fur)
		head:box(-10, 24, math.round(2.6 * s), -10, 25, math.round(2.6 * s), P.dark)
		head:set(-11, 21, math.round(2.6 * s), P.dark)
	end
	local tail = k:joint("Tail", 10.5, 14, 0, V3(0, 1, 0), 18, 0.8)
	tail:tube({ { 10.5, 14, 0, 1.6 }, { 13.5, 15.5, 0, 1.5 } }, fur)
	tail:ellip(14.5, 16, 0, 1.2, 1.2, 1.2, P.dark)
	k.mouth = V3(-15.5, 15.5, 0)
	return k:build()
end

-- 3. Rune Raven (Secret): Odin's raven, rune-carved wings
function B.RuneRaven()
	local k = K.new("RuneRaven", "Rune Raven")
	local dark, sheen, beak = R(28, 30, 42), R(56, 66, 102), R(118, 118, 132)
	local body = k:group("Body")
	body:ellip(0, 12, 0, 7, 4, 4, function(x, y, z, n)
		return if n[2] > 0.45 and H(x, y, z, 5) < 0.35 then sheen else dark
	end)
	local head = k:joint("Head", -6, 13, 0, V3(0, 1, 0), 12, 0.7)
	head:ellip(-8.5, 14.3, 0, 4, 3.8, 3.5, dark)
	head:ellip(-6.5, 11.5, 0, 2.6, 2.6, 3, dark)
	head:tube({ { -11.5, 14, 0, 1.5 }, { -14, 13.6, 0, 1.1 }, { -16, 12.8, 0, 0.6 } }, beak)
	head:set(-16.5, 12, 0, beak)
	for _, s in SIDES do
		head:eye(-11, 15, s, 2, 2, R(240, 184, 56), nil, nil, P.dark)
		head:surfZ(-9, 17, s, sheen)
		local w = k:joint(s > 0 and "WingL" or "WingR", -1, 14, 3.5 * s, V3(1, 0, 0), 22, 1, s)
		local L = 17
		w:wing(s, -1, 14, 3 * s, L, function(u)
			return 2.5 - u * 0.12
		end, function(u)
			return 6 + u * 0.1 - math.max(0, u - (L - 4)) * 0.7
		end, 0.45, function(t, u, x)
			local cell = math.floor(u * L)
			if u > 0.18 and u < 0.82 and t > 0.28 and t < 0.52 and (t < 0.34 or cell % 3 == 0) then
				return P.rune
			end
			return if t < 0.25 then sheen else dark
		end, 5, 5)
		local leg = k:group(s > 0 and "LegL" or "LegR", {
			Joint = CFrame.new(1, 9, 1.5 * s), Side = s, SwingAxis = V3(0, 0, 1), SwingDegrees = 14, SwingSpeed = 1,
		})
		leg:tube({ { 1, 9, 1.5 * s, 0.7 }, { 0.5, 5, 1.5 * s, 0.5 } }, beak)
		leg:set(0.5, 7, 1.5 * s, P.gold)
		leg:box(-1, 4, math.round(1.5 * s), 2, 4, math.round(1.5 * s), beak)
		leg:set(-2, 4, math.round(1.5 * s), P.dark)
	end
	local tail = k:joint("Tail", 6, 12, 0, V3(0, 1, 0), 12, 0.8)
	for x = 6, 12 do
		local w = 1 + (x - 6) * 0.45
		local y = math.round(12 - (x - 6) * 0.25)
		for z = -math.round(w), math.round(w) do
			tail:box(x, y, z, x, y + 1, z, if x >= 11 then sheen else dark)
		end
	end
	k.mouth = V3(-16, 12.5, 0)
	return k:build()
end

-- 4. Ratatoskr (Secret): the messenger squirrel of Yggdrasil, golden acorn + rune scroll
function B.Ratatoskr()
	local k = K.new("Ratatoskr", "Ratatoskr")
	local red, redD, cream = R(206, 96, 42), R(160, 66, 30), R(240, 222, 190)
	local body = k:group("Body")
	body:ellip(1, 9, 0, 5.5, 4.5, 4, function(x, y, z, n)
		return if n[1] < -0.3 and n[2] < 0.3 then cream else red
	end)
	for _, s in SIDES do
		body:ellip(3.5, 7, 2.6 * s, 3, 3.5, 2, red)
		body:tube({ { -3.5, 9.5, 1.8 * s, 0.9 }, { -6.5, 8, 1.2 * s, 0.8 } }, red)
	end
	-- satchel strap + rolled message scroll with a red seal
	for _, e in body.v do
		if math.abs(e[1] - (e[2] - 9) * 0.7 - 0.5) < 0.6 and e[4] ~= cream then
			e[4] = P.leather
		end
	end
	body:ellip(2.5, 13.8, 0, 1.2, 1.2, 3.2, function(x, y, z)
		return if z == 0 then R(180, 30, 30) else R(236, 222, 180)
	end)
	-- golden acorn
	body:ellip(-8, 7.6, 0, 2, 2.2, 2, P.gold)
	body:ellip(-8, 9.8, 0, 2.2, 0.9, 2.2, R(150, 100, 50))
	body:set(-8, 11, 0, R(110, 74, 40))
	local head = k:joint("Head", -4, 12, 0, V3(0, 1, 0), 12, 0.7)
	head:ellip(-6.5, 13.5, 0, 3.6, 3.3, 3.4, function(x, y, z, n)
		return if n[2] < -0.1 and n[1] < 0.3 then cream else red
	end)
	head:set(-10, 13.5, 0, R(70, 40, 30))
	for _, s in SIDES do
		head:eye(-8, 14, s, 2, 2, P.dark, cream)
		local z = math.round(2 * s)
		head:box(-5, 17, z, -5, 18, z, red)
		head:box(-5, 19, z, -5, 20, z, redD)
	end
	for _, s in SIDES do
		local leg = k:group(s > 0 and "LegBL" or "LegBR", {
			Joint = CFrame.new(3, 5, 2.6 * s), Side = s, SwingAxis = V3(0, 0, 1), SwingDegrees = 14, SwingSpeed = 1,
		})
		leg:tube({ { 3, 5, 2.6 * s, 1.2 }, { 2, 1.5, 2.6 * s, 1 } }, red)
		leg:box(-1, 0, math.round(2.6 * s), 3, 0, math.round(3.4 * s), cream)
	end
	local tail = k:joint("Tail", 5, 9, 0, V3(0, 1, 0), 14, 0.8)
	tail:tube({ { 5, 8, 0, 2 }, { 9, 10, 0, 3 }, { 11, 15, 0, 3.8 }, { 10, 20, 0, 4 }, { 7, 23.5, 0, 3.6 }, { 4, 24.5, 0, 2.6 } }, function(x, y, z, n)
		if n[1] > 0.86 then
			return cream
		end
		return if H(x, y, z, 9) < 0.25 then redD else red
	end)
	k.mouth = V3(-10, 12.5, 0)
	return k:build()
end

-- 5. Thunder Goat (Divine): Thor's shaggy goat, ridged horns, red saddle cloth with a bolt
function B.ThunderGoat()
	local k = K.new("ThunderGoat", "Thunder Goat")
	local white, shag, horn, bolt = R(234, 232, 226), R(194, 194, 190), R(112, 104, 98), R(255, 220, 60)
	local body = k:group("Body")
	body:ellip(2, 13, 0, 10, 5.2, 4.6, function(x, y, z, n)
		if y >= 14 and x >= -2 and x <= 7 and n[2] > -0.1 then
			return if y == 14 or x == -2 or x == 7 then P.gold else P.red
		end
		return if n[2] < -0.3 or H(x, y, z, 2) < 0.15 then shag else white
	end)
	-- shaggy belly fringe
	for x = -6, 10 do
		for z = -4, 4 do
			local q = 1 - ((x - 2) / 10.5) ^ 2 - (z / 5.1) ^ 2
			if q > 0 then
				local yb = math.round(13 - 5.7 * math.sqrt(q))
				for d = 1, 1 + math.floor(H(x, 0, z, 4) * 2.5) do
					body:set(x, yb - d, z, shag)
				end
			end
		end
	end
	-- lightning bolt on each side of the cloth
	local boltCells = { { 4, 18 }, { 5, 18 }, { 3, 17 }, { 4, 17 }, { 2, 16 }, { 3, 16 }, { 4, 16 }, { 5, 16 }, { 3, 15 }, { 4, 15 }, { 2, 14 }, { 3, 14 } }
	for _, s in SIDES do
		for _, c in boltCells do
			body:surfZ(c[1], c[2] - 1, s, bolt)
		end
	end
	body:tube({ { -6, 15, 0, 3.4 }, { -10, 19, 0, 2.8 } }, white)
	for _, s in SIDES do
		k:leg(s > 0 and "LegFL" or "LegFR", -5, 2.6 * s, s, 10, 1.3, white, P.hoof, V3(2, 2, 2))
		k:leg(s > 0 and "LegBL" or "LegBR", 8, 2.6 * s, s, 10, 1.4, white, P.hoof, V3(2, 2, 2))
	end
	local head = k:joint("Head", -9, 19, 0, V3(0, 1, 0), 10, 0.55)
	head:ellip(-11.5, 21, 0, 3.2, 3.2, 2.9, white)
	head:tube({ { -12, 20.5, 0, 2.4 }, { -15, 19, 0, 1.8 } }, white)
	for y = 19, 20 do
		head:surfX(y, 0, R(150, 126, 126))
	end
	head:tube({ { -13.5, 17, 0, 1.2 }, { -13.5, 13.5, 0, 0.9 }, { -12.8, 12, 0, 0.6 } }, shag)
	for _, s in SIDES do
		head:eye(-13, 21, s, 2, 2, R(226, 172, 56), shag, nil, P.dark)
		head:box(-10, 22, math.round(3 * s), -9, 22, math.round(4.5 * s), white)
		head:tube({ { -11, 23.5, 1.5 * s, 1.3 }, { -9, 26, 2.5 * s, 1.25 }, { -6, 26.5, 3.5 * s, 1.15 }, { -4, 24.5, 4.5 * s, 1.0 }, { -4.5, 22, 5.2 * s, 0.85 }, { -6.5, 21, 5.6 * s, 0.6 } }, function(x, y, z, n)
			local t = n[1]
			return if math.abs(t - 0.22) < 0.05 or math.abs(t - 0.5) < 0.05 then P.gold else horn
		end)
	end
	local tail = k:joint("Tail", 12, 16, 0, V3(0, 1, 0), 16, 0.9)
	tail:tube({ { 12, 16, 0, 1.2 }, { 13.5, 18.5, 0, 1 } }, white)
	k.mouth = V3(-16.5, 19, 0)
	return k:build()
end

-- 6. Golden Boar (Divine): Gullinbursti, the golden-bristled boar
function B.GoldenBoar()
	local k = K.new("GoldenBoar", "Golden Boar")
	local gold, goldD, goldL, bristle = R(226, 168, 40), R(184, 122, 26), R(255, 212, 92), R(255, 232, 130)
	local ivory, pink = R(246, 240, 220), R(226, 150, 128)
	local body = k:group("Body")
	local function coat(x, y, z, n)
		if x == -6 or x == -5 then
			return if n[2] > 0.1 and (y + z) % 3 == 0 then P.rune else P.leather
		end
		if n[2] < -0.25 then
			return goldD
		end
		return if H(x, y, z, 6) < 0.12 then goldL else gold
	end
	body:ellip(-3, 12, 0, 7, 7, 5.6, coat)
	body:ellip(6, 10.5, 0, 7, 5.5, 5.2, coat)
	-- bristle crest down the spine
	for x = -8, 9 do
		local top = body:surfY(x, 0)
		if top then
			local h = 1 + (if H(x, 0, 0, 7) > 0.5 then 2 else 1) + (if x < 2 then 1 else 0)
			for d = 1, h do
				body:set(x, top + d, 0, if d == h then bristle else goldL)
				if d <= 1 then
					body:set(x, top + d, 1, goldL)
					body:set(x, top + d, -1, goldL)
				end
			end
		end
	end
	for _, s in SIDES do
		k:leg(s > 0 and "LegFL" or "LegFR", -5, 3 * s, s, 7, 1.7, gold, R(70, 50, 30), V3(3, 2, 3))
		k:leg(s > 0 and "LegBL" or "LegBR", 9, 3 * s, s, 7, 1.7, gold, R(70, 50, 30), V3(3, 2, 3))
	end
	local head = k:joint("Head", -8, 11, 0, V3(0, 1, 0), 9, 0.55)
	head:ellip(-11.5, 10.5, 0, 4.5, 4.5, 4.2, gold)
	head:tube({ { -13, 9, 0, 2.8 }, { -17, 8.5, 0, 2.2 } }, gold)
	for y = 7, 10 do
		for z = -2, 2 do
			head:surfX(y, z, pink)
		end
	end
	head:surfX(9, 1, R(120, 60, 50))
	head:surfX(9, -1, R(120, 60, 50))
	for _, s in SIDES do
		head:tube({ { -15.5, 7.5, 2.6 * s, 1 }, { -17, 10, 3.4 * s, 0.85 }, { -16.5, 13, 3.8 * s, 0.6 } }, ivory)
		head:tube({ { -9, 14, 2.5 * s, 1.2 }, { -8, 16.5, 3.5 * s, 0.8 } }, goldD)
		head:eye(-14, 11, s, 2, 2, P.dark, goldD)
	end
	local tail = k:joint("Tail", 12.5, 12, 0, V3(0, 1, 0), 18, 1)
	tail:tube({ { 12.5, 12, 0, 0.6 }, { 14, 13, 0, 0.5 }, { 14.5, 11.5, 0, 0.5 } }, gold)
	tail:ellip(14.5, 10.5, 0, 0.8, 1, 0.8, bristle)
	k.mouth = V3(-19, 8.5, 0)
	return k:build()
end

-- 7. Yggdrasil Stag (Celestial): world-tree stag, antlers are leafy branches with golden apples
function B.YggdrasilStag()
	local k = K.new("YggdrasilStag", "Yggdrasil Stag")
	local coat, coatL, white = R(122, 88, 60), R(176, 138, 96), R(240, 236, 224)
	local bark, moss, leaf, leafL, apple = R(96, 70, 46), R(104, 150, 70), R(70, 160, 76), R(132, 204, 96), R(250, 196, 50)
	local body = k:group("Body")
	body:ellip(3, 17, 0, 10, 5.3, 4.4, function(x, y, z, n)
		if n[2] < -0.35 then
			return white
		end
		return if n[2] > 0.3 and H(x, y, z, 8) < 0.14 then white else coat
	end)
	body:ellip(-6, 18, 0, 3.5, 4, 3.8, function(x, y, z, n)
		return if n[1] < -0.4 then white else coatL
	end)
	body:tube({ { -5, 19, 0, 3.2 }, { -9, 25, 0, 2.4 } }, coat)
	-- gold torc round the neck
	for a = 0, 345, 15 do
		local r = math.rad(a)
		body:set(-7.6 + 0.5 * math.cos(r), 22 + 2.9 * math.cos(r), 2.9 * math.sin(r), P.gold)
	end
	for _, s in SIDES do
		local socks = function(x, y)
			return if y < 4 then white else coat
		end
		k:leg(s > 0 and "LegFL" or "LegFR", -5, 2.5 * s, s, 14, 1.5, socks, P.hoof, V3(3, 2, 3))
		k:leg(s > 0 and "LegBL" or "LegBR", 10, 2.5 * s, s, 14, 1.6, socks, P.hoof, V3(3, 2, 3))
	end
	local head = k:joint("Head", -8, 24, 0, V3(0, 1, 0), 8, 0.5)
	head:ellip(-11, 26.5, 0, 3.7, 3.3, 3, coat)
	head:tube({ { -12.5, 25.5, 0, 2.3 }, { -16, 24.3, 0, 1.7 } }, coatL)
	for y = 24, 25 do
		head:surfX(y, 0, P.dark)
	end
	local barkFn = function(x, y, z)
		return if H(x, y, z, 11) < 0.22 then moss else bark
	end
	for _, s in SIDES do
		head:eye(-13, 26, s, 2, 2, P.dark, coatL)
		head:tube({ { -9, 28, 2 * s, 0.9 }, { -7.5, 29, 4 * s, 0.7 } }, coat)
		head:tube({ { -10, 28.5, 1.3 * s, 0.9 }, { -9.5, 32, 2.8 * s, 0.8 }, { -8, 36, 4.5 * s, 0.7 }, { -5.5, 39, 6 * s, 0.6 }, { -3, 41, 7 * s, 0.5 } }, barkFn)
		head:tube({ { -9.3, 32, 2.8 * s, 0.6 }, { -12, 34.5, 3.5 * s, 0.5 } }, barkFn)
		head:tube({ { -8, 36, 4.5 * s, 0.55 }, { -10, 39.5, 5.5 * s, 0.45 } }, barkFn)
		head:tube({ { -5.5, 39, 6 * s, 0.5 }, { -6, 42.5, 8 * s, 0.4 } }, barkFn)
		local leafFn = function(x, y, z)
			return if H(x, y, z, 12) < 0.35 then leafL else leaf
		end
		head:ellip(-12.5, 35.5, 3.6 * s, 1.8, 1.4, 1.6, leafFn)
		head:ellip(-10.3, 40.5, 5.6 * s, 1.8, 1.4, 1.6, leafFn)
		head:ellip(-6, 43.5, 8.2 * s, 1.8, 1.4, 1.8, leafFn)
		head:ellip(-2.5, 42, 7.3 * s, 1.8, 1.4, 1.6, leafFn)
		head:ellip(-7, 34.3, 5.2 * s, 0.9, 0.9, 0.9, apple)
	end
	local tail = k:joint("Tail", 13, 19, 0, V3(0, 1, 0), 14, 0.9)
	tail:ellip(13.8, 19, 0, 1.2, 1.6, 1.2, white)
	k.mouth = V3(-16, 24, 0)
	return k:build()
end
-- 9. Fenrir (Boss, Eternal): the giant wolf of Ragnarok: slate fur with a dark saddle and pale chest,
--    one glowing frost rune per flank, glowing eyes, a snarl of fangs, iron shackles on the forelegs
function B.Fenrir()
	local k = K.new("Fenrir", "Fenrir")
	local fur, furL, furD = R(78, 86, 108), R(176, 184, 202), R(46, 50, 66)
	local rune, iron = R(90, 215, 255), R(150, 154, 166)
	local gum, fang = R(130, 30, 46), R(250, 250, 244)
	local coat = function(x, y, z, n)
		if n[2] > 0.6 then
			return furD
		end
		return if n[2] < -0.4 then furL else fur
	end
	local body = k:group("Body")
	body:ellip(3, 17, 0, 12, 6, 5.5, coat)
	-- shaggy ruff, pale at the chest
	body:ellip(-7, 18.5, 0, 6.5, 7.5, 6.2, function(x, y, z, n)
		if n[1] < -0.3 and n[2] < 0.3 then
			return furL
		end
		return if n[2] > 0.6 then furD else fur
	end)
	-- three hackle spikes down the back
	for i, x in { -3, 2, 7 } do
		local top = body:surfY(x, 0) or 22
		local h = 3.5 - i * 0.6
		body:tube({ { x, top, 0, 1.6 }, { x + 2, top + h, 0, 0.6 } }, furD)
	end
	-- one big glowing algiz rune on each flank
	local glyph = {
		{ 4, 12 }, { 4, 13 }, { 4, 14 }, { 4, 15 }, { 4, 16 }, { 4, 17 }, { 4, 18 }, { 4, 19 },
		{ 3, 17 }, { 2, 18 }, { 1, 19 }, { 5, 17 }, { 6, 18 }, { 7, 19 },
	}
	for _, s in SIDES do
		for _, p in glyph do
			body:surfZ(p[1], p[2], s, rune)
		end
	end
	for _, s in SIDES do
		local zc = math.round(3.4 * s)
		local fl = k:leg(s > 0 and "LegFL" or "LegFR", -8, 3.4 * s, s, 14, 2.2, fur, furD, V3(5, 2, 4))
		k:leg(s > 0 and "LegBL" or "LegBR", 10, 3.4 * s, s, 15, 2.5, fur, furD, V3(5, 2, 4))
		for dz = -1, 1 do
			fl:set(-11, 0, zc + dz, fang)
		end
		-- iron shackle with a rune stud and one snapped link
		fl:ellip(-8, 6.5, 3.4 * s, 2.9, 0.6, 2.9, iron)
		fl:set(-11, 6, zc, rune)
		fl:set(-11, 7, zc, rune)
		fl:box(-8, 4, zc + 3 * s, -8, 5, zc + 3 * s, iron)
	end
	local head = k:joint("Head", -12, 22, 0, V3(0, 1, 0), 8, 0.5)
	head:ellip(-16, 25, 0, 5.5, 5, 5, function(x, y, z, n)
		if n[2] > 0.6 then
			return furD
		end
		return if n[2] < -0.45 then furL else fur
	end)
	-- muzzle (pale underneath) with the lower jaw dropped open
	head:ellip(-22.5, 23.5, 0, 4, 2.2, 2.8, function(x, y, z, n)
		return if n[2] < -0.2 then furL else fur
	end)
	head:ellip(-21, 17.8, 0, 3.5, 1, 2.3, furL)
	head:box(-24, 19, -1, -17, 21, 1, gum)
	for _, s in SIDES do
		local z = 2 * s
		head:set(-25, 21, z, fang)
		head:set(-25, 20, z, fang)
		head:set(-23, 19, z, fang)
		head:set(-23, 20, z, fang)
		head:eye(-20, 25, s, 2, 2, rune)
		for x = -21, -18 do
			head:surfZ(x, 27 + (if x >= -19 then 1 else 0), s, furD)
		end
		head:tube({ { -14, 29, 3 * s, 1.8 }, { -13, 33, 3.4 * s, 1 }, { -12.5, 35, 3.6 * s, 0.4 } }, furD)
	end
	head:ellip(-26.2, 24.5, 0, 0.9, 0.8, 1.2, P.dark)
	local tail = k:joint("Tail", 14, 20, 0, V3(0, 1, 0), 14, 0.6)
	tail:tube({ { 14, 20, 0, 2.4 }, { 19, 23, 0, 2.8 }, { 24, 23, 0, 2.4 }, { 28, 20, 0, 1.4 } }, function(x, y, z, t)
		return if t[1] > 0.75 then furL else fur
	end)
	k.mouth = V3(-24, 21, 0)
	return k:build()
end

local M = {}
M.Order = { "HornedPuffin", "SkogLynx", "RuneRaven", "Ratatoskr", "ThunderGoat", "GoldenBoar", "YggdrasilStag", "Fenrir" }
M.Builders = B
function M.buildAll()
	local out = {}
	for _, id in M.Order do
		table.insert(out, B[id]())
	end
	return out
end
return M
