-- CreatureVoxelKit (2026-12-06 redesigns of HibiscusDragon, StarcoralPegasus, CoralChimera,
-- AbyssalCorallisk, PlumeSerpent, VoidMoth). 1 voxel = 1 stud at scale 1; head -X, back +Y.
-- Each voxel belongs to exactly one group (earlier-declared groups win), groups are greedy-merged.
local K = {}
K.__index = K
local Group = {}
Group.__index = Group
local V3 = Vector3.new
local floor, ceil, round, abs = math.floor, math.ceil, math.round, math.abs

local function key(x, y, z) return x .. "," .. y .. "," .. z end
K.key = key
local function C(c) if typeof(c) == "string" then return Color3.fromHex(c) end return c end
K.C = C

function K.new(name) return setmetatable({ name = name, groups = {}, order = {}, attrs = {} }, K) end
function K:group(name, attrs)
	local g = setmetatable({ name = name, attrs = attrs or {}, v = {}, kit = self }, Group)
	self.groups[name] = g
	table.insert(self.order, g)
	return g
end

function Group:set(x, y, z, c)
	x, y, z = round(x), round(y), round(z)
	if c then self.v[key(x, y, z)] = { x, y, z, C(c) } end
end
function Group:add(x, y, z, c) -- only fills empty cells
	x, y, z = round(x), round(y), round(z)
	local k = key(x, y, z)
	if c and not self.v[k] then self.v[k] = { x, y, z, C(c) } end
end
function Group:get(x, y, z) local e = self.v[key(round(x), round(y), round(z))] return e and e[4] end
function Group:paint(x, y, z, c) local e = self.v[key(round(x), round(y), round(z))] if e and c then e[4] = C(c) end end
function Group:del(x, y, z) self.v[key(round(x), round(y), round(z))] = nil end
local function col(c, ...) if typeof(c) == "function" then return c(...) end return c end
function Group:box(x0, y0, z0, x1, y1, z1, c)
	for x = math.min(x0, x1), math.max(x0, x1) do for y = math.min(y0, y1), math.max(y0, y1) do for z = math.min(z0, z1), math.max(z0, z1) do
		self:set(x, y, z, col(c, x, y, z))
	end end end
end
function Group:ellip(cx, cy, cz, rx, ry, rz, c, p)
	p = p or 2
	for x = floor(cx - rx - 1), ceil(cx + rx + 1) do for y = floor(cy - ry - 1), ceil(cy + ry + 1) do for z = floor(cz - rz - 1), ceil(cz + rz + 1) do
		local nx, ny, nz = (x - cx) / (rx + 0.5), (y - cy) / (ry + 0.5), (z - cz) / (rz + 0.5)
		local d = abs(nx) ^ p + abs(ny) ^ p + abs(nz) ^ p
		if d <= 1 then self:set(x, y, z, col(c, x, y, z, nx, ny, nz, d)) end
	end end end
end
-- Catmull-Rom samples through pts {x,y,z,r[,rs]}: { p, t (tangent), s (arc length), f (0..1), r, rs, i }
function K.spline(pts, step)
	step = step or 0.4
	local out, s = {}, 0
	local P = {}
	for i, q in pts do P[i] = V3(q[1], q[2], q[3]) end
	local last
	for i = 1, #pts - 1 do
		local p0, p1, p2, p3 = P[math.max(1, i - 1)], P[i], P[i + 1], P[math.min(#pts, i + 2)]
		local n = math.max(2, ceil((p2 - p1).Magnitude / step))
		for j = (i == 1 and 0 or 1), n do
			local t = j / n
			local t2, t3 = t * t, t * t * t
			local p = 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
			local a, b = pts[i], pts[i + 1]
			local r = a[4] + (b[4] - a[4]) * t
			local rs = (a[5] or a[4]) + ((b[5] or b[4]) - (a[5] or a[4])) * t
			if last then s += (p - last).Magnitude end
			table.insert(out, { p = p, s = s, r = r, rs = rs, i = i + t })
			last = p
		end
	end
	for i, smp in out do
		local a, b = out[math.max(1, i - 1)].p, out[math.min(#out, i + 1)].p
		smp.t = (b - a).Magnitude > 1e-6 and (b - a).Unit or V3(-1, 0, 0)
		smp.f = smp.s / math.max(s, 1e-6)
	end
	return out, s
end
-- Tube along spline samples. opts: up (Vector3, default +Y), p (cross-section exponent),
-- color(info) -> Color3|nil  with info {x,y,z,u (up -1..1), w (side -1..1), s, f, d, smp}
function Group:tube(samples, opts)
	local up0 = opts.up or V3(0, 1, 0)
	local p = opts.p or 2
	local best = {}
	for _, smp in samples do
		local T = smp.t
		local U = up0 - T * T:Dot(up0)
		if U.Magnitude < 1e-3 then U = V3(0, 0, 1) - T * T.Z end
		U = U.Unit
		local S = T:Cross(U)
		local ru, rs = smp.r, smp.rs or smp.r
		local R = math.max(ru, rs)
		local c = smp.p
		for x = floor(c.X - R - 1), ceil(c.X + R + 1) do for y = floor(c.Y - R - 1), ceil(c.Y + R + 1) do for z = floor(c.Z - R - 1), ceil(c.Z + R + 1) do
			local off = V3(x, y, z) - c
			local a = off:Dot(T) / (R + 0.5)
			local u = off:Dot(U) / (ru + 0.5)
			local w = off:Dot(S) / (rs + 0.5)
			local d = abs(u) ^ p + abs(w) ^ p + a * a
			if d <= 1 then
				local k = key(x, y, z)
				local b = best[k]
				if not b or d < b.d then best[k] = { x = x, y = y, z = z, u = u, w = w, d = d, s = smp.s, f = smp.f, smp = smp } end
			end
		end end end
	end
	for _, b in best do
		local c = opts.color(b)
		if c then self:set(b.x, b.y, b.z, c) end
	end
	return best
end
-- Flat slab: point = O + A*u + B*v + N*w (A, B orthonormalised, N = A x B), |w| <= h.
-- inside(u, v) -> truthy (passed to color), color(u, v, w, inside) -> Color3|nil
function Group:plate(O, A, B, u0, u1, v0, v1, h, inside, color)
	A = A.Unit
	B = (B - A * A:Dot(B)).Unit
	local N = A:Cross(B)
	local mn, mx = V3(math.huge, math.huge, math.huge), V3(-math.huge, -math.huge, -math.huge)
	for _, u in { u0, u1 } do for _, v in { v0, v1 } do for _, w in { -h, h } do
		local q = O + A * u + B * v + N * w
		mn, mx = mn:Min(q), mx:Max(q)
	end end end
	for x = floor(mn.X), ceil(mx.X) do for y = floor(mn.Y), ceil(mx.Y) do for z = floor(mn.Z), ceil(mx.Z) do
		local off = V3(x, y, z) - O
		local w = off:Dot(N)
		if abs(w) <= h then
			local u, v = off:Dot(A), off:Dot(B)
			if u >= u0 - 0.5 and u <= u1 + 0.5 and v >= v0 - 0.5 and v <= v1 + 0.5 then
				local ins = inside(u, v)
				if ins then
					local c = color(u, v, w, ins)
					if c then self:set(x, y, z, c) end
				end
			end
		end
	end end end
	return N
end
-- 2D helpers -------------------------------------------------------------------------------
-- stroke(pts {u,v,hw}) -> fn(u,v) -> {t = 0..1 along, d = 0..1 across, side = signed} or nil
function K.stroke(pts)
	local L, acc = {}, 0
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local len = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
		L[i] = { a = a, b = b, len = len, s0 = acc }
		acc += len
	end
	return function(u, v)
		local best
		for _, sg in L do
			local a, b = sg.a, sg.b
			local dx, dy = b[1] - a[1], b[2] - a[2]
			local t = sg.len > 0 and math.clamp(((u - a[1]) * dx + (v - a[2]) * dy) / (sg.len * sg.len), 0, 1) or 0
			local px, py = a[1] + dx * t, a[2] + dy * t
			local hw = a[3] + (b[3] - a[3]) * t
			local dist = math.sqrt((u - px) ^ 2 + (v - py) ^ 2)
			local d = dist / math.max(hw, 1e-3)
			if d <= 1 and (not best or d < best.d) then
				local cross = dx * (v - a[2]) - dy * (u - a[1])
				best = { t = (sg.s0 + sg.len * t) / math.max(acc, 1e-6), d = d, side = cross >= 0 and 1 or -1 }
			end
		end
		return best
	end
end
function K.poly(pts)
	return function(u, v)
		local inside = false
		local j = #pts
		for i = 1, #pts do
			local a, b = pts[i], pts[j]
			if (a[2] > v) ~= (b[2] > v) and u < (b[1] - a[1]) * (v - a[2]) / (b[2] - a[2]) + a[1] then inside = not inside end
			j = i
		end
		return inside
	end
end
-- Outermost voxel of a group along +-Z at (x, y) (for eyes and markings).
function Group:sideZ(x, y, sd, from)
	for z = (from or 40) * sd, 0, -sd do
		if self.v[key(x, y, z)] then return z end
	end
end
function Group:topY(x, z, from)
	for y = from or 80, -20, -1 do if self.v[key(x, y, z)] then return y end end
end
-- Build ---------------------------------------------------------------------------------------
-- Drops voxels with no face neighbour in any group (stray tips that would float).
function K:clean()
	local all = {}
	for _, g in self.order do for k in g.v do all[k] = true end end
	local removed = 0
	for _, g in self.order do
		for k, e in g.v do
			local x, y, z = e[1], e[2], e[3]
			if not (all[key(x + 1, y, z)] or all[key(x - 1, y, z)] or all[key(x, y + 1, z)] or all[key(x, y - 1, z)] or all[key(x, y, z + 1)] or all[key(x, y, z - 1)]) then
				g.v[k] = nil
				removed += 1
			end
		end
	end
	return removed
end
function K:build(plain)
	self:clean()
	plain = plain or {}
	local model = Instance.new("Model")
	model.Name = self.name
	local owner = {}
	for _, g in self.order do
		for k in g.v do if owner[k] then g.v[k] = nil else owner[k] = g end end
	end
	for _, g in self.order do
		local gm = Instance.new("Model")
		gm.Name = g.name
		for k, v in g.attrs do gm:SetAttribute(k, v) end
		local Vv = g.v
		local layers, ymin, ymax = {}, math.huge, -math.huge
		for _, e in Vv do
			local x, y, z = e[1], e[2], e[3]
			local c = e[4]
			if g.base and Vv[key(x + 1, y, z)] and Vv[key(x - 1, y, z)] and Vv[key(x, y + 1, z)] and Vv[key(x, y - 1, z)] and Vv[key(x, y, z + 1)] and Vv[key(x, y, z - 1)] then c = C(g.base) end
			layers[y] = layers[y] or {}
			layers[y][x .. "," .. z] = c
			ymin, ymax = math.min(ymin, y), math.max(ymax, y)
		end
		local rects = {}
		for y, L in layers do
			local used = {}
			local minx, maxx, minz, maxz = math.huge, -math.huge, math.huge, -math.huge
			for k in L do
				local a, b = k:match("(-?%d+),(-?%d+)")
				a, b = tonumber(a), tonumber(b)
				minx, maxx, minz, maxz = math.min(minx, a), math.max(maxx, a), math.min(minz, b), math.max(maxz, b)
			end
			rects[y] = {}
			for z = minz, maxz do for x = minx, maxx do
				local c = L[x .. "," .. z]
				if c and not used[x .. "," .. z] then
					local x1 = x
					while L[(x1 + 1) .. "," .. z] == c and not used[(x1 + 1) .. "," .. z] do x1 += 1 end
					local z1 = z
					while true do
						local ok = true
						for xx = x, x1 do if L[xx .. "," .. (z1 + 1)] ~= c or used[xx .. "," .. (z1 + 1)] then ok = false break end end
						if not ok then break end
						z1 += 1
					end
					for xx = x, x1 do for zz = z, z1 do used[xx .. "," .. zz] = true end end
					table.insert(rects[y], { x, x1, z, z1, c, y, y })
				end
			end end
		end
		local open, final = {}, {}
		if ymin <= ymax then
			for y = ymin, ymax + 1 do
				local R = rects[y] or {}
				local nextOpen, idx = {}, {}
				for _, r in R do idx[r[1] .. "," .. r[2] .. "," .. r[3] .. "," .. r[4] .. "," .. r[5]:ToHex()] = r end
				for k, r in open do
					local m2 = idx[k]
					if m2 then r[7] = y nextOpen[k] = r idx[k] = nil else table.insert(final, r) end
				end
				for k, r in idx do nextOpen[k] = r end
				open = nextOpen
			end
		end
		for _, r in final do
			local p = Instance.new("Part")
			p.Anchored = true p.CanCollide = false p.CanQuery = false p.CanTouch = false
			p.TopSurface = Enum.SurfaceType.Smooth p.BottomSurface = Enum.SurfaceType.Smooth
			p.Material = Enum.Material.Plastic
			p.MaterialVariant = plain[r[5]:ToHex()] and "" or "Studs"
			p.Color = r[5]
			p.Size = V3(r[2] - r[1] + 1, r[7] - r[6] + 1, r[4] - r[3] + 1)
			p.CFrame = CFrame.new((r[1] + r[2]) / 2, (r[6] + r[7]) / 2, (r[3] + r[4]) / 2)
			p.Parent = gm
		end
		gm.Parent = model
	end
	for k, v in self.attrs do model:SetAttribute(k, v) end
	model.WorldPivot = CFrame.identity
	return model
end
return K
