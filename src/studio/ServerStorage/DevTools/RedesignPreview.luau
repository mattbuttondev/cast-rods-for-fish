-- Dev helper for the 2026-12-06 redesigns: audit + store source + stage in Workspace._Redesign2 + icon views.
local P = {}
local V3 = Vector3.new
function P.finish(m, id, x, folderName, noDrop)
  local A = require(game.ServerStorage.DevTools.CreatureAudit:Clone())
  local dropped = noDrop and 0 or A.dropSmall(m, 4)
  local nc, loose = A.report(m)
  local n = 0 for _, d in m:GetDescendants() do if d:IsA("BasePart") then n += 1 end end
  local cf, size = m:GetBoundingBox()
  local src = game.ServerStorage[folderName or "RedesignSources_2026-12-06"]
  local old = src:FindFirstChild(id) if old then old:Destroy() end
  m.Name = id
  m.Parent = src
  local F = workspace._Redesign2
  local o = F:FindFirstChild(id .. "_NEW") if o then o:Destroy() end
  local d = m:Clone() d.Name = id .. "_NEW"
  d:ScaleTo(24 / math.max(size.X, size.Y, size.Z))
  local c2, s2 = d:GetBoundingBox()
  d:PivotTo(d:GetPivot() + (V3(x, 300 + s2.Y/2, 3350) - c2.Position))
  d.Parent = F
  return string.format("parts %d size %s comps %d [%s] dropped %d", n, tostring(size), nc, tostring(loose), dropped)
end
-- views: list of models; renders each through CreatureIcon (big)
function P.icons(models)
  local CI = require(game.ReplicatedStorage.Scripts.CreatureIcon:Clone())
  local sg = game.StarterGui:FindFirstChild("_IconTest") or Instance.new("ScreenGui")
  sg.Name = "_IconTest" sg:ClearAllChildren() sg.DisplayOrder = 1000 sg.Parent = game.StarterGui
  local bg = Instance.new("Frame", sg) bg.Size = UDim2.fromScale(1, 1) bg.BackgroundColor3 = Color3.fromRGB(40, 44, 60)
  local sz = math.min(520, math.floor(1060 / #models))
  for i, mm in models do
    local v = Instance.new("ViewportFrame")
    v.Size = UDim2.fromOffset(sz, sz)
    v.Position = UDim2.fromOffset(20 + (i-1) * (sz + 16), 40)
    v.BackgroundColor3 = Color3.fromRGB(70, 76, 100)
    v.Parent = bg
    CI.Mount(v, mm:Clone())
  end
end
function P.clear()
  local t = game.StarterGui:FindFirstChild("_IconTest") if t then t:Destroy() end
end
-- side (from -Z) + top (from +Y) orthographic-ish views stacked
function P.side(models, top)
  local sg = game.StarterGui:FindFirstChild("_SideTest") if sg then sg:Destroy() end
  sg = Instance.new("ScreenGui") sg.Name = "_SideTest" sg.IgnoreGuiInset = true sg.DisplayOrder = 1001
  local bg = Instance.new("Frame", sg) bg.Size = UDim2.fromScale(1,1) bg.BackgroundColor3 = Color3.fromRGB(40,44,60)
  local views = {}
  for _, mm in models do table.insert(views, { mm, false }) if top then table.insert(views, { mm, true }) end end
  for i, v in views do
    local vf = Instance.new("ViewportFrame", bg)
    vf.Size = UDim2.fromScale(1 / #views, 1) vf.Position = UDim2.fromScale((i-1) / #views, 0)
    vf.BackgroundTransparency = 1 vf.Ambient = Color3.fromRGB(150,150,160) vf.LightDirection = Vector3.new(0.3,-1,0.6)
    local m = v[1]:Clone() m:PivotTo(CFrame.identity) m.Parent = vf
    local cf, size = m:GetBoundingBox()
    local cam = Instance.new("Camera", vf) cam.FieldOfView = 15 vf.CurrentCamera = cam
    local aspect = 1297 / #views / 620
    if v[2] then
      local d = math.max(size.X / aspect, size.Z) / 2 / math.tan(math.rad(7.5)) + size.Y
      cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, d, 0), cf.Position, Vector3.new(-1, 0, 0))
    else
      local d = math.max(size.X / aspect, size.Y) / 2 / math.tan(math.rad(7.5)) + size.Z
      cam.CFrame = CFrame.lookAt(cf.Position - Vector3.new(0, 0, d), cf.Position)
    end
  end
  sg.Parent = game.StarterGui
end
return P
