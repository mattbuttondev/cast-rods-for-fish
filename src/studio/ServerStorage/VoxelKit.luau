-- VoxelKit: temporary build helper for creature models (voxel grid -> greedy-merged parts).
local Kit = {}
Kit.__index = Kit
Kit.ERASE = { erase = true }

local V3 = Vector3.new
local floor, ceil, abs, max, min = math.floor, math.ceil, math.abs, math.max, math.min
local OFF, W = 512, 1024
local function key(i, j, k) return (i + OFF) + (j + OFF) * W + (k + OFF) * W * W end
local function decode(kk)
	local a = kk % W
	local r = (kk - a) / W
	local b = r % W
	local c = (r - b) / W
	return a - OFF, b - OFF, c - OFF
end
Kit.key = key

local styles = {}
function Kit.S(group, name, color, opts)
	if typeof(color) ~= "Color3" then color = Color3.fromRGB(color[1], color[2], color[3]) end
	opts = opts or {}
	local mat = opts.mat or Enum.Material.Plastic
	local var = if opts.plain or mat ~= Enum.Material.Plastic then "" else "Studs"
	local tr = opts.tr or 0
	local k = table.concat({ group, name, color:ToHex(), mat.Name, var, tostring(tr), opts.noshadow and "ns" or "" }, "|")
	local s = styles[k]
	if not s then
		s = { g = group, name = name, c = color, mat = mat, var = var, tr = tr, key = k, noshadow = opts.noshadow }
		styles[k] = s
	end
	return s
end

function Kit.hash(a, b, c, seed)
	local h = math.sin((a or 0) * 127.1 + (b or 0) * 311.7 + (c or 0) * 74.7 + (seed or 0) * 53.3) * 43758.5453
	return h - floor(h)
end

-- Smooth curve through keys {{x, v1, v2, ...}, ...} (sorted by x). Returns f(x) -> v1, v2, ... or nil outside.
function Kit.curve(keys)
	return function(x)
		local n = #keys
		if x < keys[1][1] - 1e-6 or x > keys[n][1] + 1e-6 then return nil end
		local i = 1
		while i < n - 1 and x > keys[i + 1][1] do i += 1 end
		local p1, p2 = keys[i], keys[i + 1]
		local p0, p3 = keys[i - 1] or p1, keys[i + 2] or p2
		local t = math.clamp((x - p1[1]) / (p2[1] - p1[1]), 0, 1)
		local out = {}
		for c = 2, #p1 do
			local a, b, cc, d = p0[c], p1[c], p2[c], p3[c]
			out[c - 1] = 0.5 * ((2 * b) + (-a + cc) * t + (2 * a - 5 * b + 4 * cc - d) * t * t + (-a + 3 * b - 3 * cc + d) * t * t * t)
		end
		return table.unpack(out)
	end
end

function Kit.inPoly(x, y, pts)
	local inside = false
	local j = #pts
	for i = 1, #pts do
		local xi, yi, xj, yj = pts[i][1], pts[i][2], pts[j][1], pts[j][2]
		if ((yi > y) ~= (yj > y)) and (x < (xj - xi) * (y - yi) / (yj - yi) + xi) then inside = not inside end
		j = i
	end
	return inside
end

function Kit.new(vs, origin)
	return setmetatable({ vs = vs or 1, o = origin or Vector3.zero, v = {}, extras = {}, fillStyle = {} }, Kit)
end

function Kit:center(i, j, k) return self.o + V3(i, j, k) * self.vs end
function Kit:index(p)
	local q = (p - self.o) / self.vs
	return math.round(q.X), math.round(q.Y), math.round(q.Z)
end

function Kit:range(lo, hi)
	local o, vs = self.o, self.vs
	return ceil((lo.X - o.X) / vs - 1e-6), floor((hi.X - o.X) / vs + 1e-6),
		ceil((lo.Y - o.Y) / vs - 1e-6), floor((hi.Y - o.Y) / vs + 1e-6),
		ceil((lo.Z - o.Z) / vs - 1e-6), floor((hi.Z - o.Z) / vs + 1e-6)
end

function Kit:put(i, j, k, s)
	if s == Kit.ERASE then self.v[key(i, j, k)] = nil elseif s then self.v[key(i, j, k)] = s end
end
function Kit:get(p)
	local i, j, k = self:index(p)
	return self.v[key(i, j, k)]
end
function Kit:setAt(p, s)
	local i, j, k = self:index(p)
	self:put(i, j, k, s)
end

-- inside(p) -> truthy (a table is passed to paint as info); paint = style | function(p, info) -> style
function Kit:fill(lo, hi, inside, paint)
	local i0, i1, j0, j1, k0, k1 = self:range(lo, hi)
	for k = k0, k1 do for j = j0, j1 do for i = i0, i1 do
		local p = self:center(i, j, k)
		local info = inside(p)
		if info then
			local s = if type(paint) == "function" then paint(p, if type(info) == "table" then info else {}) else paint
			self:put(i, j, k, s)
		end
	end end end
end

function Kit:box(a, b, paint)
	self:fill(a:Min(b), a:Max(b), function() return true end, paint)
end

function Kit:ellipsoid(c, r, paint, n)
	n = n or 2
	self:fill(c - r, c + r, function(p)
		local d = (p - c) / r
		local s = abs(d.X) ^ n + abs(d.Y) ^ n + abs(d.Z) ^ n
		if s <= 1 then return { d = d, s = s } end
		return nil
	end, paint)
end

function Kit:cone(a, b, ra, rb, paint)
	rb = rb or ra
	local R = max(ra, rb)
	local RR = V3(R, R, R)
	local ab = b - a
	local L2 = ab:Dot(ab)
	self:fill(a:Min(b) - RR, a:Max(b) + RR, function(p)
		local t = if L2 > 0 then math.clamp((p - a):Dot(ab) / L2, 0, 1) else 0
		local q = a + ab * t
		if (p - q).Magnitude <= ra + (rb - ra) * t then return { t = t } end
		return nil
	end, paint)
end

function Kit:path(points, radii, paint)
	local total = 0
	for idx = 1, #points - 1 do
		local ra = if type(radii) == "table" then radii[idx] else radii
		local rb = if type(radii) == "table" then radii[idx + 1] else radii
		local seg = idx
		self:cone(points[idx], points[idx + 1], ra, rb, if type(paint) == "function" then function(p, info) return paint(p, { seg = seg, t = info.t }) end else paint)
	end
end

-- Loft along X. prof(x) -> cy, w, top, bot, n, cz. paint(p, info{u, ny, nz, s, x, cy, w, top, bot})
function Kit:loft(x0, x1, prof, paint)
	local o, vs = self.o, self.vs
	local i0, i1 = ceil((x0 - o.X) / vs - 1e-6), floor((x1 - o.X) / vs + 1e-6)
	for i = i0, i1 do
		local x = o.X + i * vs
		local cy, w, top, bot, n, cz = prof(x)
		if cy and w and w > 0 then
			n = n or 2.5
			cz = cz or 0
			local u = (x - x0) / (x1 - x0)
			local _, _, ja, jb, ka, kb = self:range(V3(x, cy - bot, cz - w), V3(x, cy + top, cz + w))
			for k = ka, kb do for j = ja, jb do
				local p = self:center(i, j, k)
				local dy = p.Y - cy
				local h = if dy >= 0 then top else bot
				local ny = if h > 0 then dy / h else 0
				local nz = (p.Z - cz) / w
				local s = abs(nz) ^ n + abs(ny) ^ n
				if s <= 1 then
					local st = if type(paint) == "function" then paint(p, { u = u, ny = ny, nz = nz, s = s, x = x, cy = cy, w = w, top = top, bot = bot }) else paint
					self:put(i, j, k, st)
				end
			end end
		end
	end
end

-- 2D polygon extruded along an axis. axis "z": pts (x,y), z in [lo,hi]; "y": pts (x,z), y in [lo,hi]; "x": pts (z,y), x in [lo,hi]
function Kit:prism(axis, lo, hi, pts, paint)
	local a0, a1, b0, b1 = math.huge, -math.huge, math.huge, -math.huge
	for _, q in pts do a0 = min(a0, q[1]); a1 = max(a1, q[1]); b0 = min(b0, q[2]); b1 = max(b1, q[2]) end
	local L, H, proj
	if axis == "z" then
		L, H = V3(a0, b0, lo), V3(a1, b1, hi)
		proj = function(p) return p.X, p.Y end
	elseif axis == "y" then
		L, H = V3(a0, lo, b0), V3(a1, hi, b1)
		proj = function(p) return p.X, p.Z end
	else
		L, H = V3(lo, b0, a0), V3(hi, b1, a1)
		proj = function(p) return p.Z, p.Y end
	end
	self:fill(L, H, function(p)
		local a, b = proj(p)
		if Kit.inPoly(a, b, pts) then return { a = a, b = b } end
		return nil
	end, paint)
end

-- Recolour existing voxels: fn(p, style) -> new style | nil (keep) | Kit.ERASE
function Kit:repaint(fn)
	local changes = {}
	for kk, s in self.v do
		local i, j, k = decode(kk)
		local ns = fn(self:center(i, j, k), s)
		if ns then changes[kk] = ns end
	end
	for kk, ns in changes do
		if ns == Kit.ERASE then self.v[kk] = nil else self.v[kk] = ns end
	end
end

-- Outer surface along +Z (or -Z if side < 0) at world (x, y): returns edge coordinate or nil
function Kit:edgeZ(x, y, side)
	side = side or 1
	local i, j = math.round((x - self.o.X) / self.vs), math.round((y - self.o.Y) / self.vs)
	local best = nil
	for k = -OFF + 1, OFF - 1 do
		if self.v[key(i, j, k)] then
			local z = self.o.Z + k * self.vs
			if best == nil or z * side > best * side then best = z end
		end
	end
	return best and best + side * self.vs / 2
end
function Kit:topY(x, z)
	local i, k = math.round((x - self.o.X) / self.vs), math.round((z - self.o.Z) / self.vs)
	for j = OFF - 1, -OFF + 1, -1 do
		if self.v[key(i, j, k)] then return self.o.Y + j * self.vs + self.vs / 2 end
	end
	return nil
end
function Kit:bottomY(x, z)
	local i, k = math.round((x - self.o.X) / self.vs), math.round((z - self.o.Z) / self.vs)
	for j = -OFF + 1, OFF - 1 do
		if self.v[key(i, j, k)] then return self.o.Y + j * self.vs - self.vs / 2 end
	end
	return nil
end

function Kit:extra(s, size, cf, shape)
	table.insert(self.extras, { s = s, size = size, cf = if typeof(cf) == "Vector3" then CFrame.new(cf) else cf, shape = shape })
end

-- Both eyes from the LEFT eye's centre (z > 0). One shine on the upper / front (-X) / outer corner.
function Kit:eyes(c, size, group, opts)
	opts = opts or {}
	local black = Kit.S(group, "Eye", opts.color or { 22, 22, 26 })
	local white = Kit.S(group, "EyeShine", { 255, 255, 255 }, { plain = true })
	local sh = opts.shine or min(size.X, size.Y, size.Z) * 0.45
	local poke = sh * 0.12
	for _, side in { 1, -1 } do
		local cc = V3(c.X, c.Y, c.Z * side)
		self:extra(black, size, cc)
		local p = cc + V3(-size.X / 2 + sh / 2 - poke, size.Y / 2 - sh / 2 - (opts.shineDrop or sh * 0.25), side * (size.Z / 2 - sh / 2 + poke))
		self:extra(white, V3(sh, sh, sh), p)
	end
end

local NEIGH = { { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
function Kit:mesh(emit)
	local v, vs = self.v, self.vs
	local i0, i1, j0, j1, k0, k1 = math.huge, -math.huge, math.huge, -math.huge, math.huge, -math.huge
	local counts = {}
	for kk, s in v do
		local i, j, k = decode(kk)
		i0 = min(i0, i); i1 = max(i1, i); j0 = min(j0, j); j1 = max(j1, j); k0 = min(k0, k); k1 = max(k1, k)
		local gc = counts[s.g]
		if not gc then gc = {}; counts[s.g] = gc end
		gc[s] = (gc[s] or 0) + 1
	end
	local fill = {}
	for g, gc in counts do
		if self.fillStyle[g] then
			fill[g] = self.fillStyle[g]
		else
			local best, bn = nil, -1
			for s, n in gc do
				if s.tr == 0 and s.mat ~= Enum.Material.Neon and n > bn then best, bn = s, n end
			end
			fill[g] = best
		end
	end
	local cell = {}
	for kk, s in v do
		local i, j, k = decode(kk)
		local interior = fill[s.g] ~= nil and s.tr == 0
		if interior then
			for _, d in NEIGH do
				local n = v[key(i + d[1], j + d[2], k + d[3])]
				if not n or n.g ~= s.g or n.tr > 0 then interior = false break end
			end
		end
		cell[kk] = if interior then fill[s.g] else s
	end
	local used = {}
	local function ok(a, b, c, s)
		local q = key(a, b, c)
		return cell[q] == s and not used[q]
	end
	for k = k0, k1 do for j = j0, j1 do for i = i0, i1 do
		local kk = key(i, j, k)
		local s = cell[kk]
		if s and not used[kk] then
			local ie = i
			while ok(ie + 1, j, k, s) do ie += 1 end
			local je = j
			while true do
				local good = true
				for a = i, ie do if not ok(a, je + 1, k, s) then good = false break end end
				if not good then break end
				je += 1
			end
			local ke = k
			while true do
				local good = true
				for b = j, je do
					for a = i, ie do if not ok(a, b, ke + 1, s) then good = false break end end
					if not good then break end
				end
				if not good then break end
				ke += 1
			end
			for c = k, ke do for b = j, je do for a = i, ie do used[key(a, b, c)] = true end end end
			local lo, hi = self:center(i, j, k), self:center(ie, je, ke)
			emit(s, (hi - lo) + V3(vs, vs, vs), CFrame.new((lo + hi) / 2))
		end
	end end end
end

-- groups: { [name] = { joint = Vector3?, side = number? } }
function Kit.assemble(name, kits, groups)
	local model = Instance.new("Model")
	model.Name = name
	local folders = {}
	local function folder(g)
		local f = folders[g]
		if not f then
			f = Instance.new("Model")
			f.Name = g
			local spec = groups and groups[g]
			if spec then
				if spec.joint then f:SetAttribute("Joint", CFrame.new(spec.joint)) end
				if spec.side then f:SetAttribute("Side", spec.side) end
			end
			f.Parent = model
			folders[g] = f
		end
		return f
	end
	local count = 0
	local function emit(s, size, cf, shape)
		local p = if shape == "Wedge" then Instance.new("WedgePart") else Instance.new("Part")
		if shape == "Cylinder" then p.Shape = Enum.PartType.Cylinder elseif shape == "Ball" then p.Shape = Enum.PartType.Ball end
		p.Name = s.name
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = s.mat
		p.MaterialVariant = s.var
		p.Color = s.c
		p.Transparency = s.tr
		if s.noshadow then p.CastShadow = false end
		p.Size = size
		p.CFrame = cf
		p.Parent = folder(s.g)
		count += 1
	end
	if groups then for g in groups do folder(g) end end
	for _, kit in kits do
		kit:mesh(emit)
		for _, e in kit.extras do emit(e.s, e.size, e.cf, e.shape) end
	end
	model.WorldPivot = CFrame.identity
	return model, count
end

return Kit
