-- CreaturePartKit: rotated-part creature builds (smooth curves), like the hand-made originals.
local K = {}
K.__index = K
local proto = Instance.new("Part")
proto.Anchored = true proto.CanCollide = false proto.CanQuery = false proto.CanTouch = false
proto.Material = Enum.Material.Plastic proto.MaterialVariant = "Studs"
proto.TopSurface = Enum.SurfaceType.Smooth proto.BottomSurface = Enum.SurfaceType.Smooth

function K.new(name)
  local m = Instance.new("Model") m.Name = name
  return setmetatable({ model = m, groups = {} }, K)
end
function K:group(name, attrs)
  local g = Instance.new("Model") g.Name = name
  for k, v in attrs or {} do g:SetAttribute(k, v) end
  g.Parent = self.model
  self.groups[name] = g
  return g
end
function K.part(g, name, size, cf, color)
  local p = proto:Clone()
  p.Name = name p.Size = Vector3.new(math.max(size.X, 0.1), math.max(size.Y, 0.1), math.max(size.Z, 0.1))
  p.CFrame = cf p.Color = color p.Parent = g
  return p
end
-- frame at a point looking along dir (local -Z = dir, local +Y near up)
function K.frame(pos, dir, up)
  up = up or Vector3.yAxis
  if math.abs(dir.Unit:Dot(up)) > 0.98 then up = Vector3.xAxis end
  return CFrame.lookAt(pos, pos + dir, up)
end
-- boxes joining consecutive points; thick(i,f) -> (w, h) ; color(i,f)
function K.chain(g, name, pts, thick, color, up)
  local total = 0
  for i = 1, #pts - 1 do total += (pts[i + 1] - pts[i]).Magnitude end
  local run = 0
  for i = 1, #pts - 1 do
    local a, b = pts[i], pts[i + 1]
    local d = b - a
    local len = d.Magnitude
    local f = (run + len / 2) / total
    run += len
    local w, h = thick(i, f)
    K.part(g, name, Vector3.new(w, h, len + math.min(w, h) * 0.9), K.frame((a + b) / 2, d, up), color(i, f))
  end
end
-- points along a quadratic/cubic bezier
function K.bezier(p0, p1, p2, p3, n)
  local out = {}
  for i = 0, n do
    local t = i / n
    local u = 1 - t
    if p3 then
      out[#out + 1] = p0 * u * u * u + p1 * 3 * u * u * t + p2 * 3 * u * t * t + p3 * t * t * t
    else
      out[#out + 1] = p0 * u * u + p1 * 2 * u * t + p2 * t * t
    end
  end
  return out
end
function K:build(attrs)
  for k, v in attrs or {} do self.model:SetAttribute(k, v) end
  for _, g in self.groups do
    if #g:GetChildren() == 0 then g:Destroy() end
  end
  self.model.WorldPivot = CFrame.identity
  return self.model
end
return K
