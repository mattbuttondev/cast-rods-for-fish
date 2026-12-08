-- Stage 14 Pirates Paradise creatures (2026-12-08). Built with ThemedCreatureKit; each builder returns
-- a Model at voxel scale (head -X, pivot identity). M.buildAll() -> { Model } in Index order.
local SS = game:GetService("ServerStorage")
local K = require((SS.DevTools:FindFirstChild("ThemedCreatureKit") or SS.TempGuis.ThemedCreatureKit):Clone())
local R, V3, H = K.rgb, Vector3.new, K.hash
local SIDES = { 1, -1 }

local P = {
	black = R(30, 28, 34), white = R(242, 240, 234), gold = R(236, 182, 46), goldL = R(255, 218, 96),
	goldD = R(190, 134, 30), red = R(196, 40, 40), wood = R(132, 86, 50), woodD = R(96, 60, 34),
	leather = R(104, 62, 34), steel = R(204, 210, 218), steelD = R(150, 156, 166), dark = R(20, 20, 26),
	pink = R(234, 160, 160), orange = R(242, 150, 60),
}

-- pirate tricorn on a head: brim at height y, radius r; skull on both sides of the crown
local function tricorn(g, x, y, r)
	g:ellip(x, y, 0, r, 0.4, r, P.black)
	for a = 0, 355, 5 do
		local ang = math.rad(a)
		-- three up-turned corners: low at front (-X) and the two back corners
		local corner = math.abs(math.cos(ang * 1.5))
		local cx, cz = x - r * math.cos(ang), r * math.sin(ang)
		local h = if corner > 0.7 then 1 else 2
		for d = 1, h do
			g:set(cx, y + d, cz, if d == h then P.gold else P.black)
		end
	end
	g:ellip(x + 0.3, y + 1.6, 0, r * 0.55, 1.8, r * 0.55, P.black)
	for _, s in SIDES do
		local z = g:surfZ(x, y + 2, s)
		if z then
			g:box(x - 1, y + 2, z, x, y + 3, z, P.white)
			g:set(x - 1, y + 3, z, P.dark)
			g:set(x, y + 3, z, P.dark)
		end
	end
end

local B = {}

-- 1. Bilge Rat (Mythic): ship's rat in a polka-dot bandana, eyepatch and gold earring
function B.BilgeRat()
	local k = K.new("BilgeRat", "Bilge Rat")
	local fur, furL = R(138, 126, 118), R(186, 176, 166)
	local body = k:group("Body")
	body:ellip(2, 7, 0, 7, 4, 4, function(x, y, z, n)
		return if n[2] < -0.3 then furL else fur
	end)
	for _, s in SIDES do
		k:leg(s > 0 and "LegFL" or "LegFR", -3, 2.5 * s, s, 5, 1, fur, P.pink, V3(2, 1, 2))
		k:leg(s > 0 and "LegBL" or "LegBR", 6, 2.8 * s, s, 5, 1.3, fur, P.pink, V3(3, 1, 2))
	end
	local head = k:joint("Head", -4, 8, 0, V3(0, 1, 0), 12, 0.7)
	head:ellip(-6, 8.5, 0, 3.6, 3.2, 3.2, fur)
	head:tube({ { -8, 8, 0, 2 }, { -11, 7.5, 0, 1 } }, function(x, y, z)
		return if x < -8 and y < 8 then furL else fur
	end)
	head:ellip(-11.8, 7.8, 0, 0.7, 0.7, 0.7, P.pink)
	-- bandana: red with white dots, knot + tails at the back
	head:ellip(-5.5, 9.6, 0, 3.9, 2.6, 3.6, function(x, y, z)
		return if H(x, y, z, 21) < 0.18 then P.white else P.red
	end, 2, function(x, y)
		return y >= 10
	end)
	head:box(-2, 10, 0, -1, 11, 0, P.red)
	head:tube({ { -1, 10.5, 0, 0.6 }, { 1.5, 9, 0.8, 0.5 } }, P.red)
	for _, s in SIDES do
		head:ellip(-4.5, 12.5, 3 * s, 1.7, 2, 0.6, function(x, y, z)
			return if z * s > 3 then P.pink else fur
		end)
	end
	-- eyepatch (+Z) with strap, normal eye (-Z), gold earring (-Z ear)
	head:eye(-8, 9, 1, 2, 2, P.dark, nil, false)
	for y = 7, 11 do
		head:surfZ(-6 + (y - 9), y, 1, P.dark)
	end
	head:eye(-8, 9, -1, 2, 2, P.dark, P.white)
	head:set(-4, 10.5, -4.2, P.gold)
	head:set(-4, 9.5, -4.4, P.gold)
	head:set(-4, 8.5, -4.2, P.gold)
	local tail = k:joint("Tail", 9, 7, 0, V3(0, 1, 0), 20, 0.9)
	tail:tube({ { 9, 7, 0, 1 }, { 13, 6, 0, 0.8 }, { 16, 7.5, 0, 0.6 }, { 18, 10, 0, 0.5 } }, function(x)
		return if x % 2 == 0 then P.pink else R(214, 140, 140)
	end)
	k.mouth = V3(-12, 7.5, 0)
	return k:build()
end

-- 2. Plunder Pelican (Secret): tricorn-hatted pelican with a pouch full of gold coins
function B.PlunderPelican()
	local k = K.new("PlunderPelican", "Plunder Pelican")
	local body = k:group("Body")
	body:ellip(2, 11, 0, 6, 5, 4.5, P.white)
	body:tube({ { -1, 14, 0, 2.4 }, { -3, 19, 0, 2 } }, P.white)
	for _, s in SIDES do
		local w = k:joint(s > 0 and "WingL" or "WingR", 0, 13, 4 * s, V3(1, 0, 0), 14, 0.9, s)
		w:ellip(3.5, 12, 4.6 * s, 5, 3, 1.1, function(x)
			return if x > 6 then P.black else R(226, 226, 222)
		end, 2, function(x, y, z)
			return z * s >= 4
		end)
		local leg = k:group(s > 0 and "LegL" or "LegR", {
			Joint = CFrame.new(2, 6, 2 * s), Side = s, SwingAxis = V3(0, 0, 1), SwingDegrees = 14, SwingSpeed = 1,
		})
		leg:box(2, 1, 2 * s, 2, 6, 2 * s, P.orange)
		leg:box(-1, 0, math.min(1 * s, 3 * s), 3, 0, math.max(1 * s, 3 * s), P.orange)
	end
	local head = k:joint("Head", -3, 19, 0, V3(0, 1, 0), 10, 0.6)
	head:ellip(-4, 21, 0, 3, 2.8, 2.6, P.white)
	-- long bill + coin pouch
	head:box(-16, 21, -1, -6, 22, 1, R(246, 196, 80))
	head:box(-17, 20, -1, -16, 21, 1, R(230, 120, 50))
	head:ellip(-11, 18, 0, 4.5, 2.6, 2, function(x, y)
		return if y >= 19 and H(x, y, 0, 22) < 0.6 then P.gold else R(240, 150, 70)
	end)
	for _, s in SIDES do
		head:eye(-5, 21, s, 2, 2, R(250, 210, 60), nil, nil, P.dark)
	end
	tricorn(head, -4, 23.5, 4.2)
	local tail = k:joint("Tail", 7.5, 10, 0, V3(0, 1, 0), 10, 0.8)
	tail:box(8, 9, -1, 9, 10, 1, P.white)
	k.mouth = V3(-17, 20.5, 0)
	return k:build()
end

-- 3. Cutlass Lobster (Secret): one crusher claw, one cutlass blade with a gold guard
function B.CutlassLobster()
	local k = K.new("CutlassLobster", "Cutlass Lobster")
	local red, redD, redL = R(206, 50, 40), R(150, 30, 28), R(236, 96, 70)
	local body = k:group("Body")
	body:ellip(-2, 6, 0, 5, 3.5, 3.5, function(x, y, z, n)
		if n[2] < -0.3 then
			return redL
		end
		return if x == 0 or x == -4 or (n[2] > 0.6 and z == 0) then redD else red
	end)
	body:tube({ { -6, 7, 0, 1 }, { -9, 7.5, 0, 0.4 } }, redD)
	for _, s in SIDES do
		body:tube({ { -5, 8, 1.5 * s, 0.5 }, { -7, 10, 2 * s, 0.4 } }, redD)
		body:ellip(-7, 10.6, 2 * s, 1.2, 1.2, 1.2, P.dark)
		body:set(-8, 11, 3 * s, P.white)
		body:tube({ { -6, 7, 1 * s, 0.4 }, { -12, 10, 2 * s, 0.35 }, { -18, 14, 3 * s, 0.3 }, { -22, 15, 4 * s, 0.3 } }, redD)
		body:tube({ { -4, 5, 3 * s, 1 }, { -8, 5.5, 5 * s, 0.9 }, { -11, 6, 6 * s, 0.9 } }, red)
		for i = 0, 3 do
			local x = -2 + i * 1.8
			local leg = k:group((s > 0 and "LegL" or "LegR") .. (i + 1), {
				Joint = CFrame.new(x, 4, 3 * s), Side = s, SwingAxis = V3(0, 0, 1), SwingDegrees = 12, SwingSpeed = 1,
			})
			leg:tube({ { x, 4, 3 * s, 0.5 }, { x + 0.5, 3, 5 * s, 0.45 }, { x + 1, 0, 5.5 * s, 0.4 } }, redD)
		end
	end
	-- -Z crusher claw
	local crusher = k:joint("ClawR", -11, 6, -6, V3(0, 1, 0), 10, 0.8, -1)
	crusher:ellip(-14, 6, -6.5, 3.6, 2.4, 2, function(x, y, z, n)
		return if n[2] > 0.4 then redD else red
	end)
	crusher:tube({ { -16.5, 7, -6.5, 1.2 }, { -20, 7.5, -6.5, 0.7 } }, redD)
	crusher:tube({ { -16.5, 5, -6.5, 1 }, { -19.5, 4.5, -6.5, 0.6 } }, red)
	-- +Z cutlass raised high: curved steel blade, gold guard + knuckle bow, wooden grip in the claw
	local blade = k:joint("ClawL", -11, 6, 6, V3(0, 1, 0), 12, 0.9, 1)
	blade:ellip(-12.5, 6.5, 6.5, 2.2, 1.8, 1.8, function(x, y, z, n)
		return if n[2] > 0.4 then redD else red
	end)
	blade:box(-15, 6, 7, -14, 8, 7, P.wood)
	blade:box(-16, 4, 6, -16, 10, 8, P.gold)
	blade:tube({ { -16, 10, 7, 0.4 }, { -13.5, 11, 7, 0.4 }, { -12.5, 9, 7, 0.4 } }, P.gold)
	for x = -17, -32, -1 do
		local t = (-17 - x) / 15
		local yc = 8 + t * 6 + t * t * 3
		local w = if t > 0.88 then 0 else 1
		blade:box(x, math.round(yc - w), 7, x, math.round(yc + 1), 7, P.steel)
		blade:set(x, math.round(yc + 1), 7, if w > 0 then P.steelD else P.steel)
	end
	-- tail: banded segments ending in a fan
	local tail = k:joint("Tail", 3, 6, 0, V3(0, 0, 1), 10, 0.8)
	for i = 0, 4 do
		local x = 4 + i * 2.2
		tail:ellip(x, 5.5 - i * 0.3, 0, 1.4, 2.7 - i * 0.25, 3 - i * 0.25, if i % 2 == 0 then red else redD)
	end
	for z = -4, 4 do
		local len = 3 - math.abs(z) * 0.3
		tail:box(14, 4, z, math.round(14 + len), 4, z, if math.abs(z) % 2 == 0 then red else redL)
	end
	k.mouth = V3(-8, 5, 0)
	return k:build()
end

-- 4. Buccaneer Lionfish (Divine): striped spines, huge fan fins, black skull bandana
function B.BuccaneerLionfish()
	local k = K.new("BuccaneerLionfish", "Buccaneer Lionfish")
	local red, cream, pinkM, redD = R(214, 74, 46), R(250, 232, 210), R(244, 196, 176), R(156, 40, 30)
	local stripe = function(x)
		return if math.floor((x + 40) / 2) % 2 == 0 then red else cream
	end
	local body = k:group("Body")
	body:ellip(0, 10, 0, 7, 5, 2.8, function(x, y, z, n)
		return stripe(x + (y % 3 == 0 and 1 or 0))
	end)
	body:ellip(-6, 9, 0, 2.5, 2.5, 2.2, stripe)
	for i = 0, 8 do
		local x = -4 + i * 1.3
		local top = body:surfY(x, 0) or 14
		local h = 9 - i * 0.6
		for d = 1, math.round(h) do
			body:set(x, top + d, 0, if d % 2 == 0 then red else cream)
		end
		for d = 1, math.round(h * 0.35) do
			body:set(x + 0.7, top + d, 0, pinkM)
		end
	end
	for i = 0, 3 do
		local x = 1 + i * 1.5
		local bot = 10 - 4.5
		for d = 1, 4 - i do
			body:set(x, bot - d, 0, if d % 2 == 0 then red else cream)
		end
	end
	local head = k:joint("Head", -4, 10, 0, V3(0, 1, 0), 0, 1)
	head:ellip(-5.5, 10.5, 0, 2.8, 3.6, 2.6, function(x, y)
		return if y < 9 then cream else red
	end)
	head:ellip(-5.5, 13, 0, 2.9, 1.8, 2.8, function(x, y, z)
		return if H(x, y, z, 23) < 0.12 then P.white else P.black
	end, 2, function(x, y)
		return y >= 13
	end)
	head:box(-3, 13, 0, -2, 14, 0, P.black)
	for _, s in SIDES do
		head:eye(-7, 11, s, 2, 2, R(250, 210, 60), P.white, nil, P.dark)
		head:set(-4, 9, 3 * s, P.gold)
		head:set(-4, 8, 3.2 * s, P.gold)
		-- pectoral fan fins
		local f = k:group(s > 0 and "PectoralFinL" or "PectoralFinR", {
			Joint = CFrame.new(-1, 7, 2.8 * s), Side = s, SwingAxis = V3(1, 0, 0), SwingDegrees = 14 * s, SwingSpeed = 0.9,
		})
		for a = -110, -10, 4 do
			local ang = math.rad(a)
			for r = 1, 8 do
				local x, y = -1 + r * math.cos(ang), 7 + r * math.sin(ang)
				local ray = (a + 110) % 12 == 0
				local c = if ray then (if r % 3 == 0 then red else cream) else pinkM
				if ray or r < 6 then
					f:set(x, y, math.round(3.4 * s), c)
				end
			end
		end
	end
	local stock = k:group("TailStock", { Joint = CFrame.new(6, 10, 0) })
	stock:ellip(7.5, 10, 0, 2, 2.4, 1.6, stripe)
	local fin = k:group("TailFin", { Joint = CFrame.new(9, 10, 0) })
	for x = 9, 14 do
		local half = 1.5 + (x - 9) * 0.7
		for y = math.round(10 - half), math.round(10 + half) do
			fin:set(x, y, 0, if (x + y) % 3 == 0 then red else cream)
		end
	end
	k.mouth = V3(-8.5, 9.5, 0)
	return k:build()
end

-- 5. Sea Dog (Divine): sea lion captain, bicorne hat, red coat and gold epaulettes
function B.SeaDog()
	local k = K.new("SeaDog", "Sea Dog")
	local fur, belly = R(122, 90, 66), R(176, 138, 100)
	local coat = R(178, 36, 40)
	local body = k:group("Body")
	body:tube({ { 12, 3, 0, 2.6 }, { 5, 5, 0, 4.6 }, { -2, 9, 0, 4.4 }, { -4.5, 14, 0, 3.2 } }, function(x, y, z)
		if x < 2 and y > 4 and y < 13 then
			if math.abs(z) <= 0 and x < -3 and y % 2 == 0 then
				return P.gold
			end
			return if x < -4 and math.abs(z) <= 1 then P.white else coat
		end
		return if y < 4 then belly else fur
	end)
	for _, s in SIDES do
		-- gold epaulettes with fringe
		body:ellip(-1.5, 12.2, 3.6 * s, 1.8, 0.7, 1.4, P.gold)
		for x = -3, 0 do
			body:set(x, 11, math.round(4.6 * s), P.goldL)
		end
		local f = k:group(s > 0 and "LegFL" or "LegFR", {
			Joint = CFrame.new(-2, 7, 3.5 * s), Side = s, SwingAxis = V3(0, 0, 1), SwingDegrees = 14, SwingSpeed = 0.9,
		})
		f:tube({ { -2, 7, 3.5 * s, 1.4 }, { -4, 2, 4.5 * s, 1.1 } }, fur)
		f:box(-7, 0, math.round(4 * s), -3, 0, math.round(5.5 * s), R(90, 66, 48))
		local b = k:group(s > 0 and "LegBL" or "LegBR", {
			Joint = CFrame.new(12, 2, 1.5 * s), Side = s, SwingAxis = V3(0, 1, 0), SwingDegrees = 12, SwingSpeed = 0.9,
		})
		b:box(13, 0, math.round(1.5 * s), 16, 1, math.round(3.5 * s), R(90, 66, 48))
	end
	local head = k:joint("Head", -4.5, 15, 0, V3(0, 1, 0), 12, 0.6)
	head:ellip(-6, 17.5, 0, 3.2, 3, 3, fur)
	head:ellip(-9, 16.6, 0, 2, 1.6, 2, belly)
	head:set(-11, 17, 0, P.dark)
	for _, s in SIDES do
		head:eye(-8, 18, s, 2, 2, P.dark, belly)
		head:surfZ(-10, 16, s, P.white)
		head:surfZ(-9, 15, s, P.white)
	end
	-- bicorne: wide across the head, gold trim, skull on the front
	head:ellip(-5.5, 20.5, 0, 2.6, 2.4, 6, function(x, y, z, n)
		return if n[4] > 0.78 and y > 20 then P.gold else P.black
	end, 2, function(x, y)
		return y >= 20
	end)
	head:box(-8, 21, -1, -8, 22, 1, P.white)
	head:set(-8, 22, 0, P.dark)
	k.mouth = V3(-11, 16.5, 0)
	return k:build()
end

-- 6. Doubloon Sunfish (Celestial): a giant gold-coin mola with a rimmed, cross-stamped side
function B.DoubloonSunfish()
	local k = K.new("DoubloonSunfish", "Doubloon Sunfish")
	local gold, goldD, goldL = P.gold, P.goldD, P.goldL
	local body = k:group("Body")
	body:ellip(0, 14, 0, 9, 10, 3.5, function(x, y, z, n)
		local rr = n[1] * n[1] + n[2] * n[2]
		if math.abs(z) >= 2 then
			if rr > 0.62 and rr < 0.78 then
				return goldD
			end
			-- stamped cross (pieces of eight)
			if (math.abs(x - 1) <= 1 and math.abs(y - 14) <= 5) or (math.abs(y - 14) <= 1 and math.abs(x - 1) <= 5) then
				return goldD
			end
			if (x == 5 or x == -3) and (y == 18 or y == 10) then
				return goldL
			end
		end
		return if H(x, y, z, 24) < 0.1 then goldL else gold
	end)
	for _, s in SIDES do
		body:eye(-7, 16, s, 2, 2, P.dark, R(250, 246, 230))
	end
	body:box(-10, 12, -1, -10, 13, 1, goldD)
	local top = k:joint("FinTop", 3, 23, 0, V3(1, 0, 0), 16, 0.6)
	top:tube({ { 2, 22, 0, 2 }, { 3.5, 28, 0, 1.5 }, { 5, 33, 0, 0.8 } }, function(x, y)
		return if y > 31 then goldL else gold
	end)
	local bot = k:joint("FinBottom", 3, 5, 0, V3(1, 0, 0), 16, 0.6)
	bot:tube({ { 2, 6, 0, 2 }, { 3.5, 0, 0, 1.5 }, { 5, -5, 0, 0.8 } }, function(x, y)
		return if y < -3 then goldL else gold
	end)
	local fin = k:group("TailFin", { Joint = CFrame.new(9, 14, 0) })
	for y = 5, 23 do
		local bump = if math.floor((y - 5) / 3) % 2 == 0 then 2 else 1
		fin:box(9, y, -1, 9 + bump, y, 1, if bump == 2 then goldL else gold)
	end
	k.mouth = V3(-10, 12.5, 0)
	return k:build()
end
-- Powder Kong (Boss, Cosmic): captain gorilla, tricorn, cannonball bandolier, peg leg, gold earring
function B.PowderKong()
	local k = K.new("PowderKong", "Powder Kong")
	local fur, furL, skin = R(66, 60, 60), R(120, 112, 112), R(122, 98, 88)
	local body = k:group("Body")
	local sash = function(x, y)
		return math.abs((y - 17) + (x - 1) * 1.1) < 1.8
	end
	body:ellip(1, 17, 0, 8, 8, 7, function(x, y, z, n)
		if sash(x, y) then
			return R(156, 100, 56)
		end
		return if n[1] < -0.45 and n[2] < 0.4 then furL else fur
	end)
	body:ellip(8, 13, 0, 5, 5, 5.5, fur)
	for _, s in SIDES do
		for _, t in { -4.5, -1.5, 1.5, 4.5 } do
			local x, y = 1 + t, 17 - t * 1.1
			local z = body:surfZ(x, y, s)
			if z then
				body:ellip(x, y, z + 0.8 * s, 1.3, 1.3, 1.3, R(22, 22, 26))
				body:set(x - 1, y + 1, z + 1.5 * s, R(150, 154, 166))
			end
		end
		local arm = k:group(s > 0 and "LegFL" or "LegFR", {
			Joint = CFrame.new(-3, 22, 6.5 * s), Side = s, SwingAxis = V3(0, 0, 1), SwingDegrees = 12, SwingSpeed = 0.7,
		})
		arm:tube({ { -3, 22, 7 * s, 3 }, { -5, 12, 8 * s, 2.6 }, { -6, 4, 8 * s, 2.3 } }, fur)
		arm:ellip(-6.5, 2.5, 8 * s, 2.8, 2.5, 2.6, skin)
		local leg = k:group(s > 0 and "LegBL" or "LegBR", {
			Joint = CFrame.new(9, 11, 4 * s), Side = s, SwingAxis = V3(0, 0, 1), SwingDegrees = 12, SwingSpeed = 0.7,
		})
		leg:tube({ { 9, 11, 4 * s, 2.5 }, { 9, 6, 4.5 * s, 2.2 } }, fur)
		if s > 0 then
			-- peg leg
			leg:tube({ { 9, 5, 4.5, 1.2 }, { 9, 0.5, 4.5, 0.9 } }, P.wood)
			leg:ellip(9, 4.6, 4.5, 1.6, 0.6, 1.6, P.goldD)
		else
			leg:tube({ { 9, 6, -4.5, 2 }, { 9, 2, -4.5, 1.8 } }, fur)
			leg:box(6, 0, -6, 10, 1, -3, skin)
		end
	end
	local head = k:joint("Head", -5, 23, 0, V3(0, 1, 0), 10, 0.5)
	head:ellip(-7, 24, 0, 4.5, 4.5, 4.2, fur)
	head:ellip(-10.5, 22, 0, 2.6, 2.6, 3.4, skin)
	head:box(-11, 26, -3, -10, 26, 3, skin)
	head:ellip(-6, 27.5, 0, 3, 1.5, 3.2, fur)
	for _, s in SIDES do
		head:eye(-11, 23, s, 2, 2, R(236, 168, 52), nil, nil, P.dark)
		head:surfX(23, s, P.dark)
	end
	head:set(-5, 22, -4.6, P.gold)
	head:set(-5, 21, -4.8, P.gold)
	head:set(-5, 20, -4.6, P.gold)
	tricorn(head, -6.5, 28.5, 5.2)
	-- red feather in the hat
	head:tube({ { -4, 30.5, 3, 0.7 }, { -1, 33, 4, 0.6 }, { 2, 34, 4.5, 0.4 } }, P.red)
	k.mouth = V3(-12.5, 21, 0)
	return k:build()
end

-- Megalodon (Eternal, top animal before the boss): a colossal pirate-ship shark: countershaded body with a dark back,
--    a gaping jaw of white teeth (one gold), a Jolly Roger sail behind its dorsal fin and a deck cannon
function B.Megalodon()
	local k = K.new("Megalodon", "Megalodon")
	local top, back, belly, gill = R(92, 116, 140), R(60, 76, 98), R(236, 238, 234), R(36, 44, 58)
	local gum, fang, scar = R(120, 28, 40), R(252, 252, 246), R(206, 188, 190)
	local skin = function(x, y, z, n)
		if n[2] < -0.12 then
			return belly
		end
		return if n[2] > 0.7 then back else top
	end
	local body = k:group("Body")
	body:ellip(0, 14, 0, 16, 7.5, 7, skin)
	for _, s in SIDES do
		for _, x in { -11, -9, -7 } do
			for y = 12, 16 do
				body:surfZ(x, y, s, gill)
			end
		end
	end
	-- deck cannon across the back: wooden carriage, black barrel, gold muzzle rings
	body:box(10, 19, -2, 14, 20, 2, P.wood)
	body:tube({ { 12, 21.5, -6, 1.2 }, { 12, 21.5, 6, 1.2 } }, R(34, 34, 40))
	for _, s in SIDES do
		body:ellip(12, 21.5, 6.4 * s, 1.5, 1.5, 0.4, P.gold)
	end
	local head = k:joint("Head", -14, 14, 0, V3(0, 1, 0), 5, 0.5)
	-- upper head and lower jaw with a two-voxel gape between them
	head:ellip(-19, 15.5, 0, 8.5, 5.5, 6, skin, nil, function(x, y)
		return y >= 12
	end)
	head:ellip(-18, 9.5, 0, 7.5, 3, 5.4, belly, nil, function(x, y)
		return y <= 9
	end)
	head:box(-22, 10, -3, -13, 11, 3, gum)
	for _, s in SIDES do
		for x = -26, -14, 2 do
			local zu = head:surfZ(x, 12, s)
			if zu then
				head:set(x, 11, zu, if s > 0 and x == -20 then P.gold else fang)
			end
			local zl = head:surfZ(x + 1, 9, s)
			if zl then
				head:set(x + 1, 10, zl, fang)
			end
		end
		head:eye(-21, 15, s, 2, 2, P.dark)
		-- old scar across the snout
		for _, p in { { -25, 18 }, { -24, 17 }, { -23, 16 } } do
			head:surfZ(p[1], p[2], s, scar)
		end
	end
	for z = -2, 2, 2 do
		local x = head:surfX(12, z)
		if x then
			head:set(x, 11, z, fang)
		end
	end
	local stock = k:group("TailStock", { Joint = CFrame.new(14, 14, 0) })
	stock:ellip(18, 14, 0, 5, 3.5, 3, skin)
	-- crescent tail: two solid swept lobes, thick at the root
	local fin = k:group("TailFin", { Joint = CFrame.new(22, 14, 0) })
	local function lobe(x0, y0, x1, y1, r0, r1, c)
		for i = 0, 16 do
			local t = i / 16
			local r = r0 + (r1 - r0) * t
			fin:ellip(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, 0, r, r, math.min(r * 0.5, 1), c)
		end
	end
	lobe(22, 15, 29, 30, 2.6, 0.7, top)
	lobe(22, 13, 28, 3, 2.4, 0.7, top)
	-- pectoral fins: solid swept plates, angled down
	for _, s in SIDES do
		local f = k:group(s > 0 and "PectoralFinL" or "PectoralFinR", {
			Joint = CFrame.new(-6, 9, 5.5 * s), Side = s, SwingAxis = V3(1, 0, 0), SwingDegrees = 10 * s, SwingSpeed = 0.6,
		})
		for i = 0, 14 do
			local t = i / 14
			local r = 2.6 - 1.8 * t
			f:ellip(-6 + 6 * t, 9 - 3 * t, (5.5 + 6 * t) * s, r, math.max(r * 0.5, 1), r, top)
		end
	end
	-- dorsal fin, with the mast stepped behind it carrying the Jolly Roger
	local dorsal = k:joint("FinTop", 0, 21, 0, V3(1, 0, 0), 4, 0.5)
	for i = 0, 14 do
		local t = i / 14
		local r = 3.4 - 2.8 * t
		dorsal:ellip(-1 + 4 * t, 21 + 8 * t, 0, r, r, math.min(r * 0.4, 1), back)
	end
	dorsal:box(5, 21, 0, 5, 40, 0, P.wood)
	dorsal:box(-1, 38, 0, 11, 38, 0, P.woodD)
	local skull = {
		[35] = { 4, 5, 6 },
		[34] = { 3, 4, 5, 6, 7 },
		[33] = { 3, 5, 7 },
		[32] = { 3, 4, 5, 6, 7 },
		[31] = { 4, 6 },
		[30] = { 2, 8 },
		[29] = { 3, 7 },
		[28] = { 4, 5, 6 },
		[27] = { 3, 7 },
		[26] = { 2, 8 },
	}
	for y = 25, 37 do
		for x = -1, 11 do
			local white = skull[y] and table.find(skull[y], x)
			dorsal:set(x, y, -1, if white then P.white else P.black)
		end
	end
	dorsal:box(6, 39, 0, 9, 40, 0, P.red)
	k.mouth = V3(-26, 10.5, 0)
	return k:build()
end

local M = {}
M.Order = { "BilgeRat", "PlunderPelican", "CutlassLobster", "BuccaneerLionfish", "SeaDog", "DoubloonSunfish", "Megalodon", "PowderKong" }
M.Builders = B
function M.buildAll()
	local out = {}
	for _, id in M.Order do
		table.insert(out, B[id]())
	end
	return out
end
return M
