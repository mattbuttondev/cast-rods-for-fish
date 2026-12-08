-- Voxel builder for the stage 13-15 creatures (Viking Fjords, Pirates Paradise, Samurai Springs).
-- 1 voxel = 1 stud, head toward -X, back +Y, sides +-Z. Built at pivot identity; groups carry the
-- Joint / Side / SwingAxis / SwingDegrees / SwingSpeed attributes FishingCreatures reads.
-- Usage: local K = require(DevTools.ThemedCreatureKit:Clone()); local k = K.new("Id", "Name")
--   local g = k:group("Body"); g:ellip(...); k:joint("Head", x, y, z, axis, deg, speed)
--   local model = k:build()   (k.mouth = Vector3 sets MouthPoint)
local K = {}
K.__index = K
local Group = {}
Group.__index = Group

local V3 = Vector3.new
local function key(x, y, z)
	return x .. "," .. y .. "," .. z
end
local function col(c, x, y, z, n)
	if typeof(c) == "function" then
		return c(x, y, z, n)
	end
	return c
end

K.rgb = Color3.fromRGB
-- deterministic 0..1 noise for patterns
function K.hash(x, y, z, seed)
	local h = math.sin(x * 12.9898 + y * 78.233 + z * 37.719 + (seed or 0) * 4.581) * 43758.5453
	return h - math.floor(h)
end

function K.new(name: string, display: string)
	return setmetatable({ name = name, display = display, groups = {}, order = {} }, K)
end

function K:group(name: string, attrs: { [string]: any }?)
	local g = self.groups[name]
	if not g then
		g = setmetatable({ name = name, attrs = {}, v = {}, extra = {} }, Group)
		self.groups[name] = g
		table.insert(self.order, g)
	end
	for k2, v in attrs or {} do
		g.attrs[k2] = v
	end
	return g
end

-- swing joint (heads, tails, wings): axis Vector3, degrees, speed
function K:joint(name: string, x, y, z, axis: Vector3, deg: number, speed: number, side: number?)
	return self:group(name, {
		Joint = CFrame.new(x, y, z),
		SwingAxis = axis,
		SwingDegrees = deg,
		SwingSpeed = speed,
		Side = side,
	})
end

function Group:set(x, y, z, c)
	x, y, z = math.round(x), math.round(y), math.round(z)
	if c then
		self.v[key(x, y, z)] = { x, y, z, c }
	end
end
function Group:has(x, y, z)
	return self.v[key(math.round(x), math.round(y), math.round(z))] ~= nil
end
function Group:get(x, y, z)
	local e = self.v[key(math.round(x), math.round(y), math.round(z))]
	return e and e[4]
end
function Group:paint(x, y, z, c)
	local e = self.v[key(math.round(x), math.round(y), math.round(z))]
	if e then
		e[4] = c
	end
end
function Group:del(x, y, z)
	self.v[key(math.round(x), math.round(y), math.round(z))] = nil
end
function Group:box(x0, y0, z0, x1, y1, z1, c)
	for x = math.min(x0, x1), math.max(x0, x1) do
		for y = math.min(y0, y1), math.max(y0, y1) do
			for z = math.min(z0, z1), math.max(z0, z1) do
				self:set(x, y, z, col(c, x, y, z))
			end
		end
	end
end
-- superellipsoid; colour fn gets (x, y, z, {nx, ny, nz, d}); `only` (x,y,z)->bool clips it
function Group:ellip(cx, cy, cz, rx, ry, rz, c, p, only)
	p = p or 2
	for x = math.floor(cx - rx), math.ceil(cx + rx) do
		for y = math.floor(cy - ry), math.ceil(cy + ry) do
			for z = math.floor(cz - rz), math.ceil(cz + rz) do
				local nx, ny, nz = (x - cx) / (rx + 0.5), (y - cy) / (ry + 0.5), (z - cz) / (rz + 0.5)
				local d = math.abs(nx) ^ p + math.abs(ny) ^ p + math.abs(nz) ^ p
				if d <= 1 and (not only or only(x, y, z)) then
					self:set(x, y, z, col(c, x, y, z, { nx, ny, nz, d }))
				end
			end
		end
	end
end
-- tube through points {x, y, z, r}; colour fn gets (x, y, z, {t along whole tube})
function Group:tube(pts, c, p)
	local total = #pts - 1
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local len = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2 + (b[3] - a[3]) ^ 2)
		local n = math.max(1, math.ceil(len * 2))
		for s = 0, n do
			local t = s / n
			local r = a[4] + (b[4] - a[4]) * t
			local tt = (i - 1 + t) / total
			local cc = c
			if typeof(c) == "function" then
				cc = function(x, y, z)
					return c(x, y, z, { tt })
				end
			end
			self:ellip(a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, r, r, r, cc, p)
		end
	end
end
-- outermost voxel of column (x, y) on side s (+1 / -1 along Z); paints it, returns z
function Group:surfZ(x, y, s, c)
	x, y = math.round(x), math.round(y)
	local best
	for _, e in self.v do
		if e[1] == x and e[2] == y and (not best or e[3] * s > best * s) then
			best = e[3]
		end
	end
	if best and c then
		self:paint(x, y, best, c)
	end
	return best
end
-- top voxel of column (x, z)
function Group:surfY(x, z, c)
	x, z = math.round(x), math.round(z)
	local best
	for _, e in self.v do
		if e[1] == x and e[3] == z and (not best or e[2] > best) then
			best = e[2]
		end
	end
	if best and c then
		self:paint(x, best, z, c)
	end
	return best
end
-- front-most (-X) voxel of row (y, z)
function Group:surfX(y, z, c)
	y, z = math.round(y), math.round(z)
	local best
	for _, e in self.v do
		if e[2] == y and e[3] == z and (not best or e[1] < best) then
			best = e[1]
		end
	end
	if best and c then
		self:paint(best, y, z, c)
	end
	return best
end
-- an eye on side s: a flat plate (filled out to the most outward surface voxel under it, so it
-- reads crisply on a curved head). w x h iris block from (x, y) going +X / +Y; optional 1-voxel
-- ring round it; pupil (optional) at the lower back corner; one white shine at the upper front
-- corner (shine = false for none, e.g. an eyepatch)
function Group:eye(x, y, s, w, h, iris, ring, shine, pupil)
	local cells = {}
	local function put(cx, cy, c)
		cells[cx .. "," .. cy] = { cx, cy, c }
	end
	if ring then
		for i = -1, w do
			for j = -1, h do
				put(x + i, y + j, ring)
			end
		end
	end
	for i = 0, w - 1 do
		for j = 0, h - 1 do
			put(x + i, y + j, iris)
		end
	end
	if pupil then
		put(x + w - 1, y, pupil)
	end
	if shine ~= false then
		put(x, y + h - 1, shine or Color3.new(1, 1, 1))
	end
	local zmax
	for _, c in cells do
		local z = self:surfZ(c[1], c[2], s)
		if z and (not zmax or z * s > zmax * s) then
			zmax = z
		end
	end
	if not zmax then
		return
	end
	for _, c in cells do
		local z0 = self:surfZ(c[1], c[2], s) or zmax
		for z = z0, zmax, s do
			self:set(c[1], c[2], z, c[3])
		end
	end
end
-- mirror every voxel to the other side of z = 0
function Group:mirrorZ()
	local add = {}
	for _, e in self.v do
		if e[3] ~= 0 then
			table.insert(add, { e[1], e[2], -e[3], e[4] })
		end
	end
	for _, e in add do
		self:set(e[1], e[2], e[3], e[4])
	end
end
-- a free (non-voxel) part: thin blades, rings...
function Group:part(cf: CFrame, size: Vector3, c: Color3, shape: Enum.PartType?, studs: boolean?)
	table.insert(self.extra, { cf = cf, size = size, c = c, shape = shape, studs = studs })
end

-- a feathered / membrane wing on side s from the shoulder (x0, y0, z0): span L along Z,
-- front(u) / back(u) give the chord edges (studs before / behind x0) at span u, the wing rises
-- `raise` studs per stud of span; colour(t across chord 0 front..1 back, u 0..1 span) ;
-- fingers: the last `fingerLen` of span splits into `fingers` separate feathers
function Group:wing(s, x0, y0, z0, L, front, back, raise, colour, fingers, fingerLen, thick)
	thick = thick or 2
	for u = 0, L do
		local z = z0 + s * u
		local y = y0 + u * raise
		local xf, xb = x0 - front(u), x0 + back(u)
		local tipZone = fingers and u > L - (fingerLen or 0)
		for x = math.floor(xf), math.ceil(xb) do
			local t = (x - xf) / math.max(1, xb - xf)
			local ok = true
			if tipZone then
				local band = t * fingers
				ok = (band - math.floor(band)) < 0.62
			end
			if ok then
				for j = 0, thick - 1 do
					self:set(x, y + j, z, colour(t, u / L, x, math.round(y + j), z))
				end
			end
		end
	end
end

-- a leg group for quadrupeds: tube from the hip down to the ground, with a foot
function K:leg(name, x, z, side, hipY, r, c, foot, footSize, knee)
	local g = self:group(name, {
		Joint = CFrame.new(x, hipY, z),
		Side = side,
		SwingAxis = V3(0, 0, 1),
		SwingDegrees = 16,
		SwingSpeed = 0.9,
	})
	local fh = footSize and footSize.Y or 1
	local kx = knee or 0
	g:tube({ { x, hipY, z, r }, { x + kx, (hipY + fh) / 2, z, r * 0.85 }, { x, fh, z, r * 0.8 } }, c)
	if foot then
		local fx, fz = (footSize and footSize.X or 3), (footSize and footSize.Z or 3)
		g:box(math.round(x - fx / 2 - 0.5), 0, math.round(z - fz / 2 + 0.5), math.round(x + fx / 2 - 0.5), fh - 1, math.round(z + fz / 2 - 0.5), foot)
	end
	return g
end

function K:build(): Model
	local model = Instance.new("Model")
	model.Name = self.name
	model:SetAttribute("DisplayName", self.display)
	model:SetAttribute("Phase", math.round(Random.new(#self.name * 7919):NextNumber() * 100) / 100)
	if self.mouth then
		model:SetAttribute("MouthPoint", self.mouth)
	end
	-- every voxel cell belongs to one group only (Body first, then creation order): two groups
	-- filling the same cell make coplanar faces that z-fight
	local ordered = {}
	for _, g in self.order do
		if g.name == "Body" then
			table.insert(ordered, 1, g)
		else
			table.insert(ordered, g)
		end
	end
	local claimed = {}
	for _, g in ordered do
		for k2 in g.v do
			if claimed[k2] then
				g.v[k2] = nil
			end
		end
		for k2 in g.v do
			claimed[k2] = true
		end
	end
	for _, g in self.order do
		local gm = Instance.new("Model")
		gm.Name = g.name
		for k2, v in g.attrs do
			gm:SetAttribute(k2, v)
		end
		local V = g.v
		-- hidden voxels take the group's commonest colour so they merge
		local counts, common, best = {}, nil, 0
		for _, e in V do
			local h = e[4]:ToHex()
			counts[h] = (counts[h] or 0) + 1
			if counts[h] > best then
				best, common = counts[h], e[4]
			end
		end
		local layers, ymin, ymax = {}, math.huge, -math.huge
		for _, e in V do
			local x, y, z = e[1], e[2], e[3]
			local inner = V[key(x + 1, y, z)] and V[key(x - 1, y, z)] and V[key(x, y + 1, z)] and V[key(x, y - 1, z)]
				and V[key(x, y, z + 1)] and V[key(x, y, z - 1)]
			layers[y] = layers[y] or {}
			layers[y][x .. "," .. z] = inner and common or e[4]
			ymin, ymax = math.min(ymin, y), math.max(ymax, y)
		end
		local rects = {}
		for y, L in layers do
			local used = {}
			local minx, maxx, minz, maxz = math.huge, -math.huge, math.huge, -math.huge
			for k2 in L do
				local a, b = k2:match("(-?%d+),(-?%d+)")
				a, b = tonumber(a), tonumber(b)
				minx, maxx, minz, maxz = math.min(minx, a), math.max(maxx, a), math.min(minz, b), math.max(maxz, b)
			end
			rects[y] = {}
			for z = minz, maxz do
				for x = minx, maxx do
					local c = L[x .. "," .. z]
					if c and not used[x .. "," .. z] then
						local x1 = x
						while L[(x1 + 1) .. "," .. z] == c and not used[(x1 + 1) .. "," .. z] do
							x1 += 1
						end
						local z1 = z
						while true do
							local ok = true
							for xx = x, x1 do
								if L[xx .. "," .. (z1 + 1)] ~= c or used[xx .. "," .. (z1 + 1)] then
									ok = false
									break
								end
							end
							if not ok then
								break
							end
							z1 += 1
						end
						for xx = x, x1 do
							for zz = z, z1 do
								used[xx .. "," .. zz] = true
							end
						end
						table.insert(rects[y], { x, x1, z, z1, c, y, y })
					end
				end
			end
		end
		local open, final = {}, {}
		if ymin <= ymax then
			for y = ymin, ymax + 1 do
				local R = rects[y] or {}
				local nextOpen, idx = {}, {}
				for _, r in R do
					idx[r[1] .. "," .. r[2] .. "," .. r[3] .. "," .. r[4] .. "," .. r[5]:ToHex()] = r
				end
				for k2, r in open do
					local m2 = idx[k2]
					if m2 then
						r[7] = y
						nextOpen[k2] = r
						idx[k2] = nil
					else
						table.insert(final, r)
					end
				end
				for k2, r in idx do
					nextOpen[k2] = r
				end
				open = nextOpen
			end
		end
		local function newPart(c: Color3)
			local p = Instance.new("Part")
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth
			p.Material = Enum.Material.Plastic
			p.Color = c
			return p
		end
		for _, r in final do
			local p = newPart(r[5])
			p.MaterialVariant = "Studs"
			p.Size = V3(r[2] - r[1] + 1, r[7] - r[6] + 1, r[4] - r[3] + 1)
			p.CFrame = CFrame.new((r[1] + r[2]) / 2, (r[6] + r[7]) / 2, (r[3] + r[4]) / 2)
			p.Parent = gm
		end
		for _, e in g.extra do
			local p = newPart(e.c)
			if e.shape then
				p.Shape = e.shape
			end
			if e.studs then
				p.MaterialVariant = "Studs"
			end
			p.Size = e.size
			p.CFrame = e.cf
			p.Parent = gm
		end
		gm.Parent = model
	end
	model.WorldPivot = CFrame.identity
	return model
end

return K
