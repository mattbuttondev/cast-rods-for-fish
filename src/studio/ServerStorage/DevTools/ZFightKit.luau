-- coplanar overlapping-face finder/fixer for axis-aligned block models (2026-12-04)
local Z={}
local AX={"X","Y","Z"}
local function boxes(model)
 local out={} for _,p in model:GetDescendants() do if p:IsA("Part") and p.Shape==Enum.PartType.Block then
  local r=p.CFrame-p.CFrame.Position local ok=r:FuzzyEq(CFrame.identity,1e-4)
  if ok then local c,s=p.Position,p.Size table.insert(out,{p=p,lo=c-s/2,hi=c+s/2}) end end end return out end
local function inside(B,pt,skip)
 for _,b in B do if b~=skip and pt.X>b.lo.X+1e-3 and pt.X<b.hi.X-1e-3 and pt.Y>b.lo.Y+1e-3 and pt.Y<b.hi.Y-1e-3 and pt.Z>b.lo.Z+1e-3 and pt.Z<b.hi.Z-1e-3 then return true end end return false end
function Z.find(model)
 local B=boxes(model) local buckets={}
 for _,b in B do for ai,a in AX do for _,sg in {1,-1} do
  local plane=sg==1 and b.hi[a] or b.lo[a] local k=ai..","..sg..","..math.round(plane*50)
  buckets[k]=buckets[k] or {} table.insert(buckets[k],{b=b,a=a,ai=ai,sg=sg,plane=plane}) end end end
 local hits={}
 for _,L in buckets do if #L>1 then for i=1,#L do for j=i+1,#L do local f,g=L[i],L[j]
  if math.abs(f.plane-g.plane)<0.01 then
   local o={} local ok=true local u,v
   for _,a in AX do if a~=f.a then local lo=math.max(f.b.lo[a],g.b.lo[a]) local hi=math.min(f.b.hi[a],g.b.hi[a]) if hi-lo<0.02 then ok=false break end o[a]={lo,hi} end end
   if ok then -- exposed?
    local exposed=false local keys={} for a in o do table.insert(keys,a) end
    local a1,a2=keys[1],keys[2]
    for si=0,4 do for sj=0,4 do local pt={}
     pt[a1]=o[a1][1]+(o[a1][2]-o[a1][1])*(si+0.5)/5 pt[a2]=o[a2][1]+(o[a2][2]-o[a2][1])*(sj+0.5)/5 pt[f.a]=f.plane+f.sg*0.01
     if not inside(B,Vector3.new(pt.X,pt.Y,pt.Z)) then exposed=true break end end if exposed then break end end
    if exposed then table.insert(hits,{f,g}) end end end end end end end
 return hits,B end
function Z.fix(model,maxPass)
 local total=0 local passes=0
 for pass=1,maxPass or 10 do local hits=Z.find(model) passes=pass if #hits==0 then return total,passes,0 end
  total+=#hits
  -- per face: smaller grows above highest larger face it overlaps
  local target={} -- part..axis..sign -> new plane
  local function area(f) local s=f.b.hi-f.b.lo local t=1 for _,a in AX do if a~=f.a then t*=s[a] end end return t end
  for _,h in hits do local f,g=h[1],h[2] local small,big=f,g
   if area(f)>area(g) or (area(f)==area(g) and f.b.p:GetFullName()>g.b.p:GetFullName()) then small,big=g,f end
   local key=small.b.p local id=small.a..small.sg
   target[key]=target[key] or {} local cur=target[key][id]
   local want=big.plane+small.sg*0.02
   if not cur or (small.sg==1 and want>cur.plane) or (small.sg==-1 and want<cur.plane) then target[key][id]={plane=want,f=small} end end
  for p,ids in target do for _,t in ids do local f=t.f local d=math.abs(t.plane-f.plane)
   local axisV=Vector3.new(f.a=="X" and 1 or 0,f.a=="Y" and 1 or 0,f.a=="Z" and 1 or 0)
   p.Size+=axisV*d p.CFrame+=axisV*(d/2*f.sg) end end
  task.wait() end
 return total,passes,#Z.find(model) end
return Z
