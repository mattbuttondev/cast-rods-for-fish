-- Voxel builder used for the 2026-12-04 extra cyber creatures. 1 voxel = 1 stud.
local K={}
K.Pal={W=Color3.fromHex("f0f2f7"),L=Color3.fromHex("d6dae4"),C=Color3.fromHex("303440"),D=Color3.fromHex("20232d"),M=Color3.fromHex("464c5c"),G=Color3.fromHex("6e7486"),
 O=Color3.fromHex("ff8214"),OD=Color3.fromHex("d65a0a"),B=Color3.fromHex("0096ff"),BL=Color3.fromHex("6ec8ff"),E=Color3.fromHex("100a1e"),S=Color3.fromHex("ffffff")}
local Group={} Group.__index=Group
function K.new(name) local m={name=name,groups={},order={}} return setmetatable(m,{__index=K}) end
function K:group(name,base,attrs) local g=setmetatable({name=name,base=base,attrs=attrs or {},v={}},Group) self.groups[name]=g table.insert(self.order,g) return g end
local function key(x,y,z) return x..","..y..","..z end
local function col(c,x,y,z,n) if typeof(c)=="function" then return c(x,y,z,n) end return c end
function Group:set(x,y,z,c) x,y,z=math.round(x),math.round(y),math.round(z) if c then self.v[key(x,y,z)]={x,y,z,c} end end
function Group:has(x,y,z) return self.v[key(math.round(x),math.round(y),math.round(z))]~=nil end
function Group:paint(x,y,z,c) local e=self.v[key(math.round(x),math.round(y),math.round(z))] if e then e[4]=c end end
function Group:del(x,y,z) self.v[key(math.round(x),math.round(y),math.round(z))]=nil end
function Group:box(x0,y0,z0,x1,y1,z1,c) for x=math.min(x0,x1),math.max(x0,x1) do for y=math.min(y0,y1),math.max(y0,y1) do for z=math.min(z0,z1),math.max(z0,z1) do self:set(x,y,z,col(c,x,y,z)) end end end end
function Group:ellip(cx,cy,cz,rx,ry,rz,c,p) p=p or 2
 for x=math.floor(cx-rx),math.ceil(cx+rx) do for y=math.floor(cy-ry),math.ceil(cy+ry) do for z=math.floor(cz-rz),math.ceil(cz+rz) do
  local nx,ny,nz=(x-cx)/(rx+0.5),(y-cy)/(ry+0.5),(z-cz)/(rz+0.5)
  local d=math.abs(nx)^p+math.abs(ny)^p+math.abs(nz)^p
  if d<=1 then self:set(x,y,z,col(c,x,y,z,{nx,ny,nz,d})) end end end end end
-- tube through points {x,y,z,r}
function Group:tube(pts,c,p)
 for i=1,#pts-1 do local a,b=pts[i],pts[i+1] local len=math.sqrt((b[1]-a[1])^2+(b[2]-a[2])^2+(b[3]-a[3])^2) local n=math.max(1,math.ceil(len*2))
  for s=0,n do local t=s/n local r=a[4]+(b[4]-a[4])*t
   self:ellip(a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t,a[3]+(b[3]-a[3])*t,r,r,r,c,p) end end end
-- eye screen on a side face: centre (x,y), z face, size w x h, shine upper-front
function Group:eye(x,y,z,w,h,frame)
 local s=z>0 and 1 or -1
 if frame then for i=-1,w do for j=-1,h do self:set(x+i,y+j,z,frame) end end end
 for i=0,w-1 do for j=0,h-1 do self:set(x+i,y+j,z+s*(frame and 1 or 0),K.Pal.B) end end
 self:set(x,y+h-1,z+s*(frame and 1 or 0),K.Pal.S) end
function K:build()
 local model=Instance.new("Model") model.Name=self.name
 for _,g in self.order do
  local gm=Instance.new("Model") gm.Name=g.name
  for k,v in g.attrs do gm:SetAttribute(k,v) end
  -- interior voxels take base colour
  local V=g.v
  local cells={}
  for k,e in V do local x,y,z=e[1],e[2],e[3]
   local inner=V[key(x+1,y,z)] and V[key(x-1,y,z)] and V[key(x,y+1,z)] and V[key(x,y-1,z)] and V[key(x,y,z+1)] and V[key(x,y,z-1)]
   cells[k]={x,y,z,(inner and g.base) or e[4]} end
  -- per-layer greedy rectangles
  local layers={} local ymin,ymax=math.huge,-math.huge
  for _,e in cells do layers[e[2]]=layers[e[2]] or {} layers[e[2]][e[1]..","..e[3]]=e[4] ymin=math.min(ymin,e[2]) ymax=math.max(ymax,e[2]) end
  local rects={} -- y -> list
  for y,L in layers do local used={} local xs,zs={},{}
   local minx,maxx,minz,maxz=math.huge,-math.huge,math.huge,-math.huge
   for k in L do local a,b=k:match("(-?%d+),(-?%d+)") a,b=tonumber(a),tonumber(b) minx=math.min(minx,a) maxx=math.max(maxx,a) minz=math.min(minz,b) maxz=math.max(maxz,b) end
   rects[y]={}
   for z=minz,maxz do for x=minx,maxx do local c=L[x..","..z] if c and not used[x..","..z] then
    local x1=x while L[(x1+1)..","..z]==c and not used[(x1+1)..","..z] do x1+=1 end
    local z1=z
    while true do local ok=true for xx=x,x1 do if L[xx..","..(z1+1)]~=c or used[xx..","..(z1+1)] then ok=false break end end if not ok then break end z1+=1 end
    for xx=x,x1 do for zz=z,z1 do used[xx..","..zz]=true end end
    table.insert(rects[y],{x,x1,z,z1,c,y,y}) end end end end
  -- vertical merge
  local open={} local final={}
  for y=ymin,ymax+1 do local R=rects[y] or {} local nextOpen={}
   local idx={} for _,r in R do idx[r[1]..","..r[2]..","..r[3]..","..r[4]..","..r[5]:ToHex()]=r end
   for k,r in open do local m2=idx[k] if m2 then r[7]=y nextOpen[k]=r idx[k]=nil else table.insert(final,r) end end
   for k,r in idx do nextOpen[k]=r end open=nextOpen end
  for _,r in final do
   local p=Instance.new("Part") p.Anchored=true p.CanQuery=false p.CanTouch=false p.TopSurface=0 p.BottomSurface=0
   p.Material=Enum.Material.Plastic p.MaterialVariant="Studs" p.Color=r[5]
   p.Size=Vector3.new(r[2]-r[1]+1,r[7]-r[6]+1,r[4]-r[3]+1)
   p.CFrame=CFrame.new((r[1]+r[2])/2,(r[6]+r[7])/2,(r[3]+r[4])/2) p.Parent=gm end
  gm.Parent=model end
 model.WorldPivot=CFrame.identity return model end
return K
