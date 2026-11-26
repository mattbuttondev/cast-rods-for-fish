--[[
	FishingStages
	Which named stage a world point is over. Stages live in Workspace.World.Stages, and
	each one's Water part is its footprint on the river. Bounds are remembered when a
	stage streams in, so a cast can still name a stage that has since dropped out.

	local info = FishingStages.GetAt(position) -- { name, title, number, label?, color? } or nil

	label/color are copied from the stage's own transition sign
	(Stages.<stage>.Transition.Veil.Front.ZoneName), so the cast banner matches it.
]]

local Local = {}
local Shared = {}

local stagesFolder = workspace:WaitForChild("World"):WaitForChild("Stages")

Local.NearMargin = 40 -- studs: the dock sits just upstream of the first stage's water

type StageBox = {
	name: string,
	title: string,
	number: string,
	cf: CFrame,
	halfX: number,
	halfZ: number,
}

local boxes: { StageBox } = {}

-- stage name -> { text, color } from its transition sign
local signs: { [string]: { text: string, color: Color3 } } = {}

function Local.SplitName(name: string): (string, string)
	local title, number = string.match(name, "^(.-)%s*%(%s*Stage%s+(%d+)%s*%)$")
	if title and number and title ~= "" then
		return title, number
	end
	return name, ""
end

-- The stage water part: Stages.<stage>.Water.Water
function Local.StageWater(inst: Instance): BasePart?
	if inst:IsA("BasePart") and inst.Name == "Water" then
		local folder = inst.Parent
		local stage = folder and folder.Parent
		if folder and folder.Name == "Water" and stage and stage.Parent == stagesFolder then
			return inst
		end
	end
	return nil
end

function Local.Remember(part: BasePart)
	local stage = part.Parent and part.Parent.Parent
	if not stage then
		return
	end
	local title, number = Local.SplitName(stage.Name)
	local box: StageBox = {
		name = stage.Name,
		title = title,
		number = number,
		cf = part.CFrame,
		halfX = part.Size.X / 2,
		halfZ = part.Size.Z / 2,
	}
	for index, existing in boxes do
		if existing.name == box.name then
			boxes[index] = box
			return
		end
	end
	table.insert(boxes, box)
end

-- The transition sign label: Stages.<stage>.Transition.Veil.<face>.ZoneName
function Local.RememberSign(inst: Instance)
	if not (inst:IsA("TextLabel") and inst.Name == "ZoneName") then
		return
	end
	local transition = inst.Parent and inst.Parent.Parent and inst.Parent.Parent.Parent
	local stage = transition and transition.Parent
	if not (transition and transition.Name == "Transition" and stage and stage.Parent == stagesFolder) then
		return
	end
	signs[stage.Name] = { text = inst.Text, color = inst.TextColor3 }
end

function Local.Consider(inst: Instance)
	local part = Local.StageWater(inst)
	if part then
		Local.Remember(part)
	end
	Local.RememberSign(inst)
end

for _, inst in stagesFolder:GetDescendants() do
	Local.Consider(inst)
end
stagesFolder.DescendantAdded:Connect(Local.Consider)

-- The stage under `position`, ignoring height (the bobber arcs, and the catch shot
-- goes under the surface). Just off the water, the nearest stage within NEAR_MARGIN.
function Shared.GetAt(
	position: Vector3
): { name: string, title: string, number: string, label: string?, color: Color3? }?
	local flat = Vector3.new(position.X, 0, position.Z)
	local inside: StageBox? = nil
	local insideSlack = 0
	local near: StageBox? = nil
	local nearDist = Local.NearMargin
	for _, box in boxes do
		local localPos = box.cf:PointToObjectSpace(Vector3.new(flat.X, box.cf.Position.Y, flat.Z))
		local dx = math.abs(localPos.X) - box.halfX
		local dz = math.abs(localPos.Z) - box.halfZ
		if dx <= 0 and dz <= 0 then
			local slack = math.max(dx, dz)
			if not inside or slack < insideSlack then
				inside, insideSlack = box, slack
			end
		else
			local dist = math.sqrt(math.max(dx, 0) ^ 2 + math.max(dz, 0) ^ 2)
			if dist <= nearDist then
				near, nearDist = box, dist
			end
		end
	end
	local box = inside or near
	if not box then
		return nil
	end
	local sign = signs[box.name]
	return {
		name = box.name,
		title = box.title,
		number = box.number,
		label = sign and sign.text,
		color = sign and sign.color,
	}
end

return Shared
