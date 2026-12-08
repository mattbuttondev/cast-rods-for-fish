-- Stage 15 Samurai Springs creatures (2026-12-08). Built with ThemedCreatureKit; each builder returns
-- a Model at voxel scale (head -X, pivot identity). M.buildAll() -> { Model } in Index order.
local SS = game:GetService("ServerStorage")
local K = require((SS.DevTools:FindFirstChild("ThemedCreatureKit") or SS.TempGuis.ThemedCreatureKit):Clone())
local R, V3, H = K.rgb, Vector3.new, K.hash
local SIDES = { 1, -1 }

local P = {
	black = R(30, 28, 32), white = R(244, 242, 238), cream = R(236, 222, 192), red = R(198, 40, 44),
	gold = R(236, 182, 46), goldL = R(255, 218, 96), dark = R(20, 20, 26), straw = R(216, 182, 112),
	strawD = R(176, 140, 76), pink = R(248, 176, 196), indigo = R(54, 58, 104),
}

local B = {}

-- 1. Tanuki (Secret): round-bellied raccoon dog in a straw kasa hat with a sake gourd
function B.Tanuki()
	local k = K.new("Tanuki", "Tanuki")
	local fur, furD, mask = R(150, 116, 82), R(96, 72, 54), R(56, 44, 38)
	local body = k:group("Body")
	body:ellip(1, 8, 0, 6, 7, 5.5, function(x, y, z, n)
		return if n[1] < -0.3 and n[2] < 0.5 then P.cream else fur
	end)
	for _, s in SIDES do
		body:tube({ { -1, 11, 4.5 * s, 1.4 }, { -4.5, 8, 3.5 * s, 1.2 } }, furD)
		-- sake gourd tied at the hip
		body:ellip(1, 4.5, 6.2 * s, 1.8, 1.8, 1.6, if s > 0 then P.white else fur)
		if s > 0 then
			body:ellip(1, 7.2, 6.2, 1.2, 1.2, 1.1, P.white)
			body:box(0, 6, 6, 2, 6, 7, P.red)
			body:set(1, 8.6, 6.2, P.red)
		end
		local leg = k:group(s > 0 and "LegL" or "LegR", {
			Joint = CFrame.new(1, 2, 3 * s), Side = s, SwingAxis = V3(0, 0, 1), SwingDegrees = 12, SwingSpeed = 1,
		})
		leg:box(-3, 0, math.round(2 * s), 1, 1, math.round(4 * s), furD)
	end
	local head = k:joint("Head", 0, 14, 0, V3(0, 1, 0), 10, 0.6)
	head:ellip(-1, 17, 0, 4.5, 4, 4.5, fur)
	head:ellip(-5, 15.8, 0, 2, 1.6, 2, P.cream)
	head:set(-7, 16.5, 0, P.dark)
	for _, s in SIDES do
		for x = -5, -2 do
			for y = 16, 18 do
				head:surfZ(x, y, s, mask)
			end
		end
		head:eye(-5, 16, s, 2, 2, R(244, 196, 90), nil, nil, P.dark)
		head:ellip(0, 20.5, 3.2 * s, 1.3, 1.3, 0.8, furD)
	end
	-- conical straw kasa
	for y = 21, 24 do
		local r = 7.4 - (y - 21) * 2.2
		for x = math.floor(-r), math.ceil(r) do
			for z = math.floor(-r), math.ceil(r) do
				if x * x + z * z <= r * r then
					local ang = math.deg(math.atan2(z, x)) % 30
					head:set(x - 0.5, y, z, if ang < 4 then P.strawD else P.straw)
				end
			end
		end
	end
	head:set(-0.5, 25, 0, P.strawD)
	local tail = k:joint("Tail", 6, 4, 0, V3(0, 1, 0), 14, 0.8)
	tail:tube({ { 6, 4, 0, 2 }, { 9.5, 4.5, 0, 2.3 }, { 12, 6, 0, 1.6 } }, function(x)
		return if x % 3 == 0 then mask else fur
	end)
	k.mouth = V3(-7, 15.5, 0)
	return k:build()
end
-- 3. Snow Monkey (Divine): hot-spring macaque with a folded towel on its head
function B.SnowMonkey()
	local k = K.new("SnowMonkey", "Snow Monkey")
	local fur, furL, face = R(170, 160, 150), R(208, 200, 190), R(222, 104, 104)
	local body = k:group("Body")
	body:ellip(1, 9, 0, 5.5, 6.5, 5, function(x, y, z)
		return if H(x, y, z, 31) < 0.3 then furL else fur
	end)
	for _, s in SIDES do
		body:ellip(-2, 4, 3 * s, 3.5, 2.4, 2.2, fur)
		body:tube({ { 0, 12, 4.5 * s, 1.5 }, { -3.5, 7, 4 * s, 1.3 }, { -5, 5, 2.5 * s, 1.1 } }, fur)
		body:ellip(-5.5, 5, 2 * s, 1, 1, 1, face)
		local leg = k:group(s > 0 and "LegL" or "LegR", {
			Joint = CFrame.new(-2, 3, 3 * s), Side = s, SwingAxis = V3(0, 0, 1), SwingDegrees = 10, SwingSpeed = 0.8,
		})
		leg:box(-6, 0, math.round(2 * s), -3, 1, math.round(4 * s), face)
	end
	local head = k:joint("Head", 0, 15, 0, V3(0, 1, 0), 10, 0.6)
	head:ellip(-0.5, 17.5, 0, 4.2, 4, 4.2, function(x, y, z)
		return if H(x, y, z, 32) < 0.35 then furL else fur
	end)
	-- red face, wrapping round to the sides so it reads in profile
	for _, e in head.v do
		if e[1] <= -2 and (e[2] - 16.5) ^ 2 / 9 + e[3] * e[3] / 12 <= 1 then
			e[4] = face
		end
	end
	head:ellip(-4.6, 15.5, 0, 1.2, 1, 1.6, R(200, 86, 90))
	for _, s in SIDES do
		head:eye(-4, 17, s, 2, 2, R(90, 54, 40), R(170, 70, 70))
		head:ellip(0.5, 18, 4.2 * s, 1, 1.3, 0.7, face)
	end
	-- folded towel
	head:box(-2, 21, -2, 2, 22, 2, P.white)
	head:box(-2, 23, -2, 2, 23, 2, function(x, y, z)
		return if z == 0 then R(90, 130, 200) else P.white
	end)
	local tail = k:joint("Tail", 6, 5, 0, V3(0, 1, 0), 14, 0.8)
	tail:ellip(7, 6, 0, 1.4, 1.4, 1.2, fur)
	k.mouth = V3(-5.5, 15.5, 0)
	return k:build()
end

-- 4. Kitsune (Divine): white fox with red markings, three fanned tails, gold bell on a red cord
function B.Kitsune()
	local k = K.new("Kitsune", "Kitsune")
	local white, red = P.white, R(214, 52, 48)
	local body = k:group("Body")
	body:ellip(2, 11, 0, 8, 4.2, 3.8, white)
	body:tube({ { -4, 13, 0, 3 }, { -7, 15, 0, 2.8 } }, white)
	for a = 0, 345, 15 do
		local r = math.rad(a)
		body:set(-5.5, 14 + 3.1 * math.cos(r), 3.1 * math.sin(r), red)
	end
	body:ellip(-8.5, 11, 0, 1.2, 1.2, 1.2, P.gold)
	body:set(-9.5, 10.5, 0, R(150, 100, 30))
	for _, s in SIDES do
		for _, x in { 0, 2, 4 } do
			body:surfZ(x, 13, s, red)
		end
		local socks = function(x, y)
			return if y < 2 then red else white
		end
		k:leg(s > 0 and "LegFL" or "LegFR", -4, 2.3 * s, s, 10, 1.2, socks, nil)
		k:leg(s > 0 and "LegBL" or "LegBR", 8, 2.3 * s, s, 10, 1.4, socks, nil)
	end
	local head = k:joint("Head", -7, 15, 0, V3(0, 1, 0), 10, 0.6)
	head:ellip(-9, 16, 0, 3.6, 3.4, 3.4, white)
	head:tube({ { -11, 15, 0, 1.8 }, { -14.5, 14.2, 0, 0.9 } }, white)
	head:set(-15.5, 14.2, 0, P.dark)
	-- forehead flame mark
	head:surfX(18, 0, red)
	head:surfX(19, 0, red)
	for _, s in SIDES do
		head:eye(-12, 15, s, 2, 2, R(244, 192, 50), nil, nil, P.dark)
		head:surfZ(-12, 17, s, red)
		head:surfZ(-11, 17, s, red)
		head:surfZ(-10, 18, s, red)
		local z = math.round(2.2 * s)
		head:box(-10, 19, z, -8, 20, z, white)
		head:box(-9, 21, z, -8, 22, z, white)
		head:set(-8, 23, z, white)
		head:set(-9, 20, z + s, red)
		head:set(-9, 21, z + s, red)
	end
	local tail = k:joint("Tail", 9.5, 12, 0, V3(0, 1, 0), 14, 0.7)
	local tipFn = function(x, y, z, n)
		return if n[1] > 0.8 then red else white
	end
	tail:tube({ { 9.5, 12, 0, 1.6 }, { 13, 15, 0, 2.6 }, { 14, 20, 0, 2.6 }, { 12.5, 24, 0, 1.6 } }, tipFn)
	for _, s in SIDES do
		tail:tube({ { 9.5, 12, 0, 1.6 }, { 13.5, 13.5, 2.5 * s, 2.4 }, { 17, 17, 4.5 * s, 2.4 }, { 17.5, 21, 5 * s, 1.5 } }, tipFn)
	end
	k.mouth = V3(-15, 14, 0)
	return k:build()
end

-- 5. Sacred Crane (Celestial): red-crowned crane, wings raised, black bustle, gold-tipped primaries
function B.SacredCrane()
	local k = K.new("SacredCrane", "Sacred Crane")
	local white, black, red, beak, legC = P.white, R(36, 36, 42), R(220, 40, 46), R(190, 180, 120), R(70, 70, 76)
	local body = k:group("Body")
	body:ellip(0, 18, 0, 6, 4, 4, white)
	body:tube({ { -4, 20, 0, 2.2 }, { -7, 25, 0, 1.6 }, { -8.5, 29, 0, 1.4 } }, function(x, y, z)
		return if x > -6 and y > 22 and math.abs(z) <= 0 then white else black
	end)
	for x = 6, 10 do
		for z = -2, 2 do
			body:box(x, math.round(18 - (x - 6) * 0.8), z, x, math.round(19 - (x - 6) * 0.5), z, black)
		end
	end
	local head = k:joint("Head", -8.5, 29, 0, V3(0, 1, 0), 10, 0.6)
	head:ellip(-10, 31, 0, 2.2, 1.9, 1.8, function(x, y, z, n)
		if n[2] > 0.45 then
			return red
		end
		return if x < -10 then black else white
	end)
	head:tube({ { -12, 30.8, 0, 0.8 }, { -17, 30, 0, 0.45 } }, beak)
	for _, s in SIDES do
		head:eye(-11, 31, s, 1, 1, P.dark, P.white)
		local w = k:joint(s > 0 and "WingL" or "WingR", 2, 20, 3.5 * s, V3(1, 0, 0), 18, 0.6, s)
		local L = 20
		w:wing(s, 2, 20, 3 * s, L, function(u)
			return 3 - u * 0.05
		end, function(u)
			return 6 - math.max(0, u - (L - 4)) * 0.8
		end, 0.38, function(t, u)
			if u > 0.94 then
				return P.gold
			end
			return if t > 0.72 or u > 0.78 then black else white
		end, 5, 5)
		local leg = k:group(s > 0 and "LegL" or "LegR", {
			Joint = CFrame.new(1, 15, 1.5 * s), Side = s, SwingAxis = V3(0, 0, 1), SwingDegrees = 12, SwingSpeed = 0.8,
		})
		leg:box(1, 1, math.round(1.5 * s), 1, 15, math.round(1.5 * s), legC)
		leg:box(-2, 0, math.round(1.5 * s), 2, 0, math.round(1.5 * s), legC)
	end
	k.mouth = V3(-17, 30, 0)
	return k:build()
end

-- 6. Baku (Celestial): the dream-eating tapir; indigo with a lavender saddle of cloud swirls
function B.Baku()
	local k = K.new("Baku", "Baku")
	local ind, lav, swirl, ivory = R(60, 58, 108), R(218, 210, 242), R(246, 186, 214), R(246, 240, 222)
	local body = k:group("Body")
	body:ellip(2, 12, 0, 10, 5.5, 5, function(x, y, z, n)
		if x > -3 and x < 8 and n[2] > -0.5 then
			local cx = if x < 3 then 0 else 5
			local d = math.sqrt((x - cx) ^ 2 + (y - 13) ^ 2)
			if math.abs(d - 2.2) < 0.55 and not (x > cx and y < 13) then
				return swirl
			end
			return lav
		end
		return ind
	end)
	for _, s in SIDES do
		k:leg(s > 0 and "LegFL" or "LegFR", -5, 3 * s, s, 9, 1.8, ind, R(40, 38, 70), V3(3, 1, 3))
		k:leg(s > 0 and "LegBL" or "LegBR", 9, 3 * s, s, 9, 1.9, ind, R(40, 38, 70), V3(3, 1, 3))
	end
	-- red tassel + gold bell
	body:tube({ { -7, 10, 0, 0.5 }, { -8, 7, 0, 0.4 } }, P.red)
	body:ellip(-8.2, 6.2, 0, 1, 1, 1, P.gold)
	local head = k:joint("Head", -8, 13, 0, V3(0, 1, 0), 10, 0.55)
	head:ellip(-10.5, 13, 0, 4, 3.8, 3.6, ind)
	head:tube({ { -13.5, 12, 0, 1.8 }, { -16, 10, 0, 1.4 }, { -16.5, 7.5, 0, 1.1 }, { -15, 6.5, 0, 0.8 } }, ind)
	for _, s in SIDES do
		-- sleepy closed eye: a curved line
		head:eye(-13, 13, s, 2, 2, R(250, 214, 110), nil, nil, P.dark)
		head:tube({ { -13, 10, 1.8 * s, 0.8 }, { -14.5, 7.5, 2.6 * s, 0.6 } }, ivory)
		head:ellip(-9, 17, 2.8 * s, 1.2, 1.3, 0.8, function(x, y, z)
			return if z * s > 3 then swirl else ind
		end)
	end
	local tail = k:joint("Tail", 12, 13, 0, V3(0, 1, 0), 14, 0.8)
	tail:tube({ { 12, 13, 0, 0.8 }, { 13.5, 12, 0, 0.6 } }, ind)
	k.mouth = V3(-15.5, 6.5, 0)
	return k:build()
end

-- 7. Komainu (Eternal): jade guardian lion-dog, curly gold-dotted mane, open fanged roar,
--    red tassel collar
function B.Komainu()
	local k = K.new("Komainu", "Komainu")
	local jade, jadeD, jadeL = R(86, 168, 138), R(44, 112, 94), R(140, 206, 176)
	local body = k:group("Body")
	body:ellip(2, 12, 0, 9, 5.5, 5, function(x, y, z, n)
		return if n[2] < -0.4 then jadeL else jade
	end)
	-- curly mane
	body:ellip(-5, 16, 0, 4.5, 6.5, 6, function(x, y, z)
		local cx, cy = math.floor(x / 3) * 3 + 1, math.floor(y / 3) * 3 + 1
		if (x - cx) ^ 2 + (y - cy) ^ 2 <= 0.5 then
			return P.gold
		end
		return if (x + y + z) % 3 == 0 then jadeD else jade
	end)
	for a = 0, 345, 15 do
		local r = math.rad(a)
		body:set(-6.5, 12.5 + 5.2 * math.cos(r), 5.2 * math.sin(r), P.red)
	end
	body:ellip(-10, 9, 0, 1.3, 1.3, 1.3, P.gold)
	body:tube({ { -9.5, 8, 0, 0.5 }, { -9.5, 5, 0, 0.4 } }, P.red)
	for _, s in SIDES do
		k:leg(s > 0 and "LegFL" or "LegFR", -6, 3 * s, s, 9, 2, jade, jadeD, V3(4, 2, 3))
		k:leg(s > 0 and "LegBL" or "LegBR", 9, 3 * s, s, 9, 2, jade, jadeD, V3(4, 2, 3))
	end
	local head = k:joint("Head", -7, 17, 0, V3(0, 1, 0), 8, 0.5)
	head:ellip(-9, 18.5, 0, 4.5, 4.2, 4.6, jade)
	head:ellip(-12.6, 16.6, 0, 2.4, 2.4, 3.2, jadeL)
	head:box(-15, 14, -2, -13, 15, 2, P.dark)
	for _, s in SIDES do
		head:set(-14, 15, 1.5 * s, P.white)
		head:set(-14, 14, 2 * s, P.white)
		head:eye(-12, 19, s, 2, 2, P.gold, nil, nil, P.dark)
		head:surfZ(-12, 21, s, P.gold)
		head:surfZ(-11, 22, s, P.gold)
		head:ellip(-7, 22, 3.6 * s, 1.2, 1.4, 1, jadeD)
	end
	head:surfX(18, 0, P.dark)
	local tail = k:joint("Tail", 10.5, 14, 0, V3(0, 1, 0), 12, 0.7)
	tail:tube({ { 10.5, 14, 0, 1.6 }, { 13, 18, 0, 2 }, { 12, 22, 0, 2.2 }, { 9.5, 23.5, 0, 1.4 } }, function(x, y, z, n)
		return if n[1] > 0.7 then P.gold elseif (x + y) % 3 == 0 then jadeD else jade
	end)
	k.mouth = V3(-14.5, 15, 0)
	return k:build()
end

-- 8. Byakko (Eternal): the White Tiger of the West in red lacquer shoulder armour and a gold crest
function B.Byakko()
	local k = K.new("Byakko", "Byakko")
	local white, stripe, lac = R(246, 246, 244), R(34, 34, 42), R(184, 34, 40)
	local striped = function(x, y, z, n)
		if n and n[2] and n[2] < -0.45 then
			return white
		end
		return if (x + math.round(y * 0.6) + math.round(math.abs(z) * 0.3)) % 5 == 0 then stripe else white
	end
	local body = k:group("Body")
	body:ellip(2, 13, 0, 11, 5.5, 5, function(x, y, z, n)
		-- red lacquer saddle cloth with gold trim
		if x >= 0 and x <= 8 and y >= 12 and n[2] > -0.2 then
			return if x == 0 or x == 8 or y == 12 then P.gold else lac
		end
		return striped(x, y, z, n)
	end)
	body:ellip(-6, 14, 0, 5, 5.8, 5.2, striped)
	for _, s in SIDES do
		k:leg(s > 0 and "LegFL" or "LegFR", -6, 3 * s, s, 11, 2.1, striped, white, V3(4, 2, 3))
		k:leg(s > 0 and "LegBL" or "LegBR", 9, 3.2 * s, s, 11, 2.3, striped, white, V3(4, 2, 3))
		-- gold mon (crest circle) on the saddle cloth
		for a = 0, 345, 30 do
			local r = math.rad(a)
			body:surfZ(4 + 1.6 * math.cos(r), 15 + 1.6 * math.sin(r), s, P.gold)
		end
		body:surfZ(4, 15, s, P.gold)
	end
	local head = k:joint("Head", -10, 17, 0, V3(0, 1, 0), 8, 0.5)
	head:ellip(-12, 18, 0, 5, 4.5, 4.6, function(x, y, z, n)
		if y >= 20 and x < -12 and x > -16 and (y == 20 or y == 22) and math.abs(z) <= 1 then
			return stripe
		end
		return if (x + y) % 4 == 0 and n[1] > -0.4 and n[2] > -0.2 then stripe else white
	end)
	head:ellip(-16, 16, 0, 2.4, 2, 3, white)
	head:box(-18, 16, -1, -18, 17, 1, R(230, 150, 160))
	for _, s in SIDES do
		head:eye(-15, 18, s, 2, 2, R(90, 176, 244), P.dark, nil, P.dark)
		head:ellip(-10, 22.5, 3.2 * s, 1.5, 1.5, 0.9, function(x, y, z)
			return if z * s > 3.4 then stripe else white
		end)
		-- gold crescent crest (maedate)
		head:tube({ { -15, 22, 0.8 * s, 0.6 }, { -16, 24.5, 2.5 * s, 0.6 }, { -15.5, 27, 4 * s, 0.5 } }, P.gold)
	end
	head:ellip(-15.2, 21.5, 0, 1, 1, 1.2, lac)
	local tail = k:joint("Tail", 13, 15, 0, V3(0, 1, 0), 14, 0.7)
	tail:tube({ { 13, 15, 0, 1.5 }, { 17, 17, 0, 1.4 }, { 19, 21, 0, 1.3 }, { 18, 24, 0, 1.2 } }, function(x, y, z)
		return if (x + y) % 3 == 0 then stripe else white
	end)
	k.mouth = V3(-18, 15.5, 0)
	return k:build()
end

-- 9. Orochi (Boss, Cosmic): Yamata no Orochi, the eight-headed serpent: a crimson coiled body, a
--    sacred shimenawa rope round the neck roots, eight horned open-jawed heads fanned out wide
function B.Orochi()
	local k = K.new("Orochi", "Orochi")
	local scale, scaleD, belly = R(184, 38, 52), R(120, 22, 40), R(242, 214, 156)
	local eyeC, gum, fang = R(255, 214, 60), R(110, 16, 30), R(250, 248, 236)
	-- scaled tube with darker bands every few studs (n bands along its length)
	local function snake(g, pts, n)
		g:tube(pts, function(x, y, z, t)
			return if math.floor(t[1] * n) % 3 == 0 then scaleD else scale
		end)
	end
	-- the body: a coil stacked three loops high
	local body = k:group("Body")
	local pts = {}
	for a = 0, 1080, 20 do
		local t = a / 1080
		local r = 9 - 4.5 * t
		local rad = math.rad(a)
		local tr = if t < 0.15 then 1.2 + t / 0.15 * 2 else 3.2 - 0.8 * t
		table.insert(pts, { 6 + r * math.cos(rad), 3 + 9 * t, r * math.sin(rad), tr })
	end
	snake(body, pts, 42)
	body:ellip(6, 7, 0, 5, 6, 5, scale)
	-- sacred straw rope round the neck roots, with zigzag paper shide
	local rope = {}
	for a = 0, 360, 15 do
		local rad = math.rad(a)
		table.insert(rope, { 5 + 5.5 * math.cos(rad), 14, 5.5 * math.sin(rad), 1.2 })
	end
	body:tube(rope, function(x, y, z)
		return if (x + z + y) % 3 == 0 then P.strawD else P.straw
	end)
	for a = 0, 315, 45 do
		local rad = math.rad(a)
		local x, z = 5 + 6.8 * math.cos(rad), 6.8 * math.sin(rad)
		body:set(x, 12, z, P.white)
		body:set(x + 0.6, 11, z, P.white)
		body:set(x, 10, z, P.white)
	end
	-- eight necks fanned out wide in a half circle, heads all looking forward
	for i = 1, 8 do
		local th = math.rad(-78 + (i - 1) * (156 / 7))
		local R0 = 19
		local hx = -9 - (if i % 2 == 0 then 3 else 0)
		local hy, hz = 14 + R0 * math.cos(th), R0 * 1.1 * math.sin(th)
		local neck = k:group("Neck" .. i, {
			Joint = CFrame.new(4, 14, 0), SwingAxis = V3(0, 0, 1), SwingDegrees = 5, SwingSpeed = 0.7,
			SwingPhase = i * 0.37,
		})
		snake(neck, {
			{ 4, 13, 0.2 * hz, 2.2 },
			{ hx + 7, 14 + 0.6 * (hy - 14), 0.7 * hz, 1.8 },
			{ hx + 3, hy, hz, 1.5 },
		}, 10)
		neck:ellip(hx, hy + 0.3, hz, 3, 2.2, 2.3, function(x, y, z, nn)
			return if nn[2] > 0.55 then scaleD else scale
		end)
		neck:ellip(hx - 3.4, hy + 0.3, hz, 2.4, 1, 1.7, scale)
		neck:ellip(hx - 3, hy - 2.2, hz, 2.2, 0.6, 1.4, belly)
		neck:box(hx - 5, hy - 1.2, hz - 1, hx - 1, hy - 1.2, hz + 1, gum)
		for _, s in SIDES do
			neck:set(hx - 5.4, hy - 1.2, hz + s, fang)
			neck:tube({ { hx + 1.5, hy + 2, hz + 1.1 * s, 0.6 }, { hx + 4.5, hy + 3.2, hz + 1.7 * s, 0.4 } }, P.gold)
			neck:eye(hx - 2, hy + 0.6, s, 2, 2, eyeC, nil, nil, P.dark)
		end
	end
	k.mouth = V3(-17.5, 31.4, -4)
	return k:build()
end

local M = {}
M.Order = { "Tanuki", "SnowMonkey", "Kitsune", "SacredCrane", "Baku", "Komainu", "Byakko", "Orochi" }
M.Builders = B
function M.buildAll()
	local out = {}
	for _, id in M.Order do
		table.insert(out, B[id]())
	end
	return out
end
return M
