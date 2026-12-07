-- CreatureAudit: face-contact connectivity for block-built creature models.
local A = {}
function A.components(model)
	local parts = {}
	for _, d in model:GetDescendants() do if d:IsA("BasePart") then table.insert(parts, d) end end
	local n = #parts
	local mins, maxs = {}, {}
	for i, p in parts do local h = p.Size / 2 mins[i] = p.Position - h maxs[i] = p.Position + h end
	local parent = {}
	for i = 1, n do parent[i] = i end
	local function find(i) while parent[i] ~= i do parent[i] = parent[parent[i]] i = parent[i] end return i end
	for i = 1, n do for j = i + 1, n do
		local a0, a1, b0, b1 = mins[i], maxs[i], mins[j], maxs[j]
		local ox = math.min(a1.X, b1.X) - math.max(a0.X, b0.X)
		local oy = math.min(a1.Y, b1.Y) - math.max(a0.Y, b0.Y)
		local oz = math.min(a1.Z, b1.Z) - math.max(a0.Z, b0.Z)
		if ox > -0.05 and oy > -0.05 and oz > -0.05 then
			local c = (ox > 0.1 and 1 or 0) + (oy > 0.1 and 1 or 0) + (oz > 0.1 and 1 or 0)
			if c >= 2 then local ri, rj = find(i), find(j) if ri ~= rj then parent[ri] = rj end end
		end
	end end
	local comps = {}
	for i = 1, n do local r = find(i) comps[r] = comps[r] or {} table.insert(comps[r], parts[i]) end
	local list = {}
	for _, c in comps do table.insert(list, c) end
	table.sort(list, function(a, b) return #a > #b end)
	return list
end
-- Deletes detached pieces whose total volume is at most maxVol (in model units^3).
function A.dropSmall(model, maxVol)
	local s = model:GetScale()
	local removed = 0
	for k, c in A.components(model) do
		if k > 1 then
			local vol = 0
			for _, p in c do vol += p.Size.X * p.Size.Y * p.Size.Z end
			if vol / (s ^ 3) <= maxVol then for _, p in c do p:Destroy() removed += 1 end end
		end
	end
	return removed
end
function A.report(model)
	local list = A.components(model)
	local loose = {}
	for k = 2, #list do
		local p = list[k][1]
		table.insert(loose, string.format("%d@(%d,%d,%d)%s", #list[k], math.round(p.Position.X), math.round(p.Position.Y), math.round(p.Position.Z), p.Parent.Name))
	end
	return #list, table.concat(loose, " ")
end
return A
