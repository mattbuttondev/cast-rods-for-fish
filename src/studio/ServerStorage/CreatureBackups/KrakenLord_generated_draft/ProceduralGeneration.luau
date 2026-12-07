--!strict
-- generationId: 508e258b-1055-41af-a099-16d93a884e6e
local CSG = require(script.Dependencies.ConstructiveSolidGeometry)
local GP = require(script.Dependencies.GeometryPrimitives)
local SO = require(script.Dependencies.SmartObject)
local MU = require(script.Dependencies.MathUtils)


local KrakenLord = {}

type Parameters = {
	Size: Vector3,
	Attributes: {
		StoneColor: Color3?,
		DarkStoneColor: Color3?,
		GlowColor: Color3?,
		GoldColor: Color3?,
	},
}
local startTime = 0
local timerThread : thread = task.spawn(function()
while true do
	if not script:IsDescendantOf(game) then
		startTime = 0
		return
	end
	if startTime > 0 then
		local elapsed = tick() - startTime
		print("[ProceduralModel] " .. script:GetFullName() .. " rendering... " .. string.format("%.0f", elapsed) .. " seconds")
	end
	task.wait(3)
end
end)
script.Destroying:Connect(function()
	task.cancel(timerThread)
end)

KrakenLord.OnGenerate = function(parameters: Parameters, targetContainer: Instance)
	-- Timer setup
	startTime = tick()

	local myModel = GP.model("KrakenLord", nil)-- Fix orientation of the model
	myModel.WorldPivot = CFrame.identity
	
	
	-- Smart Scaling
	local smartWidth = parameters.Size.X
	local smartHeight = parameters.Size.Y
	local smartDepth = parameters.Size.Z
	local scale = math.min(smartWidth, smartHeight, smartDepth) / 10
	
	-- Attributes
	local stoneColor = parameters.Attributes.StoneColor or Color3.fromRGB(45, 55, 90)
	local darkStoneColor = parameters.Attributes.DarkStoneColor or Color3.fromRGB(30, 40, 70)
	local glowColor = parameters.Attributes.GlowColor or Color3.fromRGB(0, 255, 255)
	local goldColor = parameters.Attributes.GoldColor or Color3.fromRGB(180, 160, 90)
	
	local matStone = "Concrete"
	local matGlow = "Neon"
	local matGold = "Metal"
	
	-- Top-level models EXACTLY as requested
	local tail = GP.model("tail", myModel)
	local body = GP.model("body", myModel)
	local head = GP.model("head", myModel)
	
	-- ==========================================
	-- BODY
	-- ==========================================
	local coreCenter = Vector3.new(0, 5 * scale, 0)
	GP.sphere("Core", coreCenter, 3.5 * scale, darkStoneColor, matStone, body)
	
	-- ==========================================
	-- HEAD
	-- ==========================================
	local headCenter = coreCenter + Vector3.new(0, 1 * scale, -2 * scale)
	
	-- Main Face Plate (Angular block)
	GP.axisAlignedBlockFromCorners("FacePlate",
	    headCenter + Vector3.new(-2.5 * scale, -1.5 * scale, -0.5 * scale),
	    headCenter + Vector3.new(2.5 * scale, 2.5 * scale, 0.5 * scale),
	    stoneColor, matStone, head)
	
	-- Glowing Eyes (Recessed and angled)
	local eyeY = headCenter.Y - 0.2 * scale
	local eyeZ = headCenter.Z - 0.6 * scale
	GP.taperedCylinder("EyeLeft", 
	    Vector3.new(-1.2 * scale, eyeY + 0.5 * scale, eyeZ), 
	    Vector3.new(-1.8 * scale, eyeY - 0.2 * scale, eyeZ), 
	    0.4 * scale, 0.1 * scale, glowColor, matGlow, head)
	GP.taperedCylinder("EyeRight", 
	    Vector3.new(1.2 * scale, eyeY + 0.5 * scale, eyeZ), 
	    Vector3.new(1.8 * scale, eyeY - 0.2 * scale, eyeZ), 
	    0.4 * scale, 0.1 * scale, glowColor, matGlow, head)
	
	-- Face Armor / Cheeks
	GP.pyramid("CheekLeft", 
	    headCenter + Vector3.new(-1.0 * scale, -1.5 * scale, 0),
	    headCenter + Vector3.new(-3.0 * scale, 0.5 * scale, 0.5 * scale),
	    headCenter + Vector3.new(-4.0 * scale, -2.5 * scale, -1.5 * scale),
	    stoneColor, matStone, head)
	GP.pyramid("CheekRight", 
	    headCenter + Vector3.new(1.0 * scale, -1.5 * scale, 0),
	    headCenter + Vector3.new(3.0 * scale, 0.5 * scale, 0.5 * scale),
	    headCenter + Vector3.new(4.0 * scale, -2.5 * scale, -1.5 * scale),
	    stoneColor, matStone, head)
	
	-- Crown Crest (Gold trim and spikes)
	local crestY = headCenter.Y + 2.5 * scale
	local crestZ = headCenter.Z - 0.2 * scale
	GP.pyramid("CrestCenter", 
	    Vector3.new(-1.5 * scale, crestY, crestZ + 0.5 * scale),
	    Vector3.new(1.5 * scale, crestY, crestZ - 0.5 * scale),
	    Vector3.new(0, crestY + 3.5 * scale, crestZ - 0.5 * scale),
	    stoneColor, matStone, head)
	GP.pyramid("CrestGoldTrim", 
	    Vector3.new(-1.6 * scale, crestY - 0.2 * scale, crestZ + 0.6 * scale),
	    Vector3.new(1.6 * scale, crestY - 0.2 * scale, crestZ - 0.6 * scale),
	    Vector3.new(0, crestY + 3.6 * scale, crestZ - 0.6 * scale),
	    goldColor, matGold, head)
	
	-- Diamond Glowing Crest (Using 4-sided regularPrism pointing along Z)
	local diamondZStart = crestZ - 0.4 * scale
	local diamondZEnd = crestZ - 0.8 * scale
	local diamondCenterY = crestY + 1.2 * scale
	GP.regularPrism("DiamondCrestOuter",
	    Vector3.new(0, diamondCenterY, diamondZStart),
	    Vector3.new(0, diamondCenterY, diamondZEnd),
	    1.0 * scale, 4, stoneColor, matStone, head)
	GP.regularPrism("DiamondCrestInner",
	    Vector3.new(0, diamondCenterY, diamondZStart - 0.05 * scale),
	    Vector3.new(0, diamondCenterY, diamondZEnd + 0.05 * scale),
	    0.7 * scale, 4, glowColor, matGlow, head)
	
	-- Halo (Floating ring above the head)
	local haloCenter = headCenter + Vector3.new(0, 6.0 * scale, 0)
	GP.hollowCylinder("HaloRing", 
	    haloCenter + Vector3.new(0, -0.2 * scale, 0),
	    haloCenter + Vector3.new(0, 0.2 * scale, 0),
	    4.5 * scale, 0.8 * scale, stoneColor, matStone, head)
	
	-- Inner Halo Glow
	GP.hollowCylinder("HaloGlow", 
	    haloCenter + Vector3.new(0, -0.15 * scale, 0),
	    haloCenter + Vector3.new(0, 0.15 * scale, 0),
	    3.8 * scale, 0.2 * scale, glowColor, matGlow, head)
	
	-- Halo Spikes
	for i = 1, 8 do
	    local angle = (i / 8) * math.pi * 2
	    local sx = math.cos(angle) * 4.5 * scale
	    local sz = math.sin(angle) * 4.5 * scale
	    local base = haloCenter + Vector3.new(sx, 0, sz)
	    local tip = haloCenter + Vector3.new(sx * 1.3, 1.0 * scale, sz * 1.3)
	    GP.cone("HaloSpike_" .. i, base, tip, 0.4 * scale, stoneColor, matStone, head)
	end
	
	-- Mouth Tentacles (Beard)
	local mouthY = headCenter.Y - 1.5 * scale
	local mouthZ = headCenter.Z - 0.2 * scale
	for i = -2, 2 do
	    if i ~= 0 then
	        local bx = i * 0.5 * scale
	        local bBase = Vector3.new(bx, mouthY, mouthZ)
	        local bTip = Vector3.new(bx * 1.5, mouthY - 2.5 * scale, mouthZ - 1.5 * scale)
	        GP.taperedCylinder("Beard_" .. i, bBase, bTip, 0.4 * scale, 0.1 * scale, darkStoneColor, matStone, head)
	    end
	end
	
	-- ==========================================
	-- TAIL (TENTACLES)
	-- ==========================================
	local function buildTentacle(name, p0, p1, p2, p3, baseRadius, tipRadius, segmentCount, addPillar)
	    local tModel = GP.model(name, tail)
	    local pts = MU.sampleBezierPoints(p0, p1, p2, p3, segmentCount)
	    
	    for i = 1, #pts - 1 do
	        local ptA = pts[i]
	        local ptB = pts[i+1]
	        
	        local tRatioA = (i - 1) / segmentCount
	        local tRatioB = i / segmentCount
	        
	        local rA = MU.lerp(baseRadius, tipRadius, tRatioA)
	        local rB = MU.lerp(baseRadius, tipRadius, tRatioB)
	        
	        local dir = (ptB - ptA).Unit
	        local dist = (ptB - ptA).Magnitude
	        
	        -- Create a gap between segments for articulation
	        local gap = dist * 0.15
	        local pStart = ptA + dir * gap
	        local pEnd = ptB - dir * gap
	        
	        -- Main stone block segment (4-sided prism approximates a block)
	        GP.regularPrism("Segment_" .. i, pStart, pEnd, rA, 4, stoneColor, matStone, tModel)
	        
	        -- Glowing rune band (slightly larger, thin slice in the middle)
	        local midDist = dist * 0.5
	        local bandThick = dist * 0.15
	        local gStart = ptA + dir * (midDist - bandThick/2)
	        local gEnd = ptA + dir * (midDist + bandThick/2)
	        
	        GP.regularPrism("Glow_" .. i, gStart, gEnd, rA * 1.06, 4, glowColor, matGlow, tModel)
	    end
	    
	    -- Optional: Add a pillar remnant at the end of the tentacle
	    if addPillar then
	        local lastPt = pts[#pts]
	        local dir = (pts[#pts] - pts[#pts-1]).Unit
	        local pillarBase = lastPt + dir * (tipRadius * 2)
	        local pillarTop = pillarBase + dir * (tipRadius * 6)
	        
	        -- Pillar Base
	        GP.regularPrism("PillarBase", lastPt, pillarBase, tipRadius * 1.8, 4, darkStoneColor, matStone, tModel)
	        -- Pillar Shaft
	        GP.regularPrism("PillarShaft", pillarBase, pillarTop, tipRadius * 1.2, 4, stoneColor, matStone, tModel)
	        -- Pillar Cap
	        GP.regularPrism("PillarCap", pillarTop, pillarTop + dir * (tipRadius * 1.5), tipRadius * 1.8, 4, darkStoneColor, matStone, tModel)
	        
	        -- Glowing rune on pillar
	        local pMid = (pillarBase + pillarTop) / 2
	        GP.regularPrism("PillarGlow", pMid - dir*(tipRadius*0.5), pMid + dir*(tipRadius*0.5), tipRadius * 1.25, 4, glowColor, matGlow, tModel)
	    end
	end
	
	-- Generate swirling tentacles around the body
	local tBaseY = coreCenter.Y - 2 * scale
	local tBaseZ = coreCenter.Z
	
	-- Left Front (sweeping down and forward)
	buildTentacle("Tentacle_LF", 
	    Vector3.new(-3 * scale, tBaseY, tBaseZ),
	    Vector3.new(-8 * scale, tBaseY + 2 * scale, tBaseZ - 4 * scale),
	    Vector3.new(-12 * scale, tBaseY - 4 * scale, tBaseZ - 6 * scale),
	    Vector3.new(-6 * scale, tBaseY - 8 * scale, tBaseZ - 10 * scale),
	    1.8 * scale, 0.6 * scale, 8, true)
	
	-- Right Front (sweeping down and forward)
	buildTentacle("Tentacle_RF", 
	    Vector3.new(3 * scale, tBaseY, tBaseZ),
	    Vector3.new(8 * scale, tBaseY + 2 * scale, tBaseZ - 4 * scale),
	    Vector3.new(12 * scale, tBaseY - 4 * scale, tBaseZ - 6 * scale),
	    Vector3.new(6 * scale, tBaseY - 8 * scale, tBaseZ - 10 * scale),
	    1.8 * scale, 0.6 * scale, 8, true)
	
	-- Left Upper (curling up and out)
	buildTentacle("Tentacle_LU", 
	    Vector3.new(-3.5 * scale, tBaseY + 3 * scale, tBaseZ - 1 * scale),
	    Vector3.new(-10 * scale, tBaseY + 8 * scale, tBaseZ - 2 * scale),
	    Vector3.new(-16 * scale, tBaseY + 2 * scale, tBaseZ - 4 * scale),
	    Vector3.new(-12 * scale, tBaseY - 2 * scale, tBaseZ - 2 * scale),
	    1.5 * scale, 0.5 * scale, 7, false)
	
	-- Right Upper (curling up and out)
	buildTentacle("Tentacle_RU", 
	    Vector3.new(3.5 * scale, tBaseY + 3 * scale, tBaseZ - 1 * scale),
	    Vector3.new(10 * scale, tBaseY + 8 * scale, tBaseZ - 2 * scale),
	    Vector3.new(16 * scale, tBaseY + 2 * scale, tBaseZ - 4 * scale),
	    Vector3.new(12 * scale, tBaseY - 2 * scale, tBaseZ - 2 * scale),
	    1.5 * scale, 0.5 * scale, 7, false)
	
	-- Left Back (sweeping far left and back)
	buildTentacle("Tentacle_LB", 
	    Vector3.new(-2 * scale, tBaseY, tBaseZ + 2 * scale),
	    Vector3.new(-8 * scale, tBaseY - 2 * scale, tBaseZ + 6 * scale),
	    Vector3.new(-14 * scale, tBaseY - 6 * scale, tBaseZ + 2 * scale),
	    Vector3.new(-10 * scale, tBaseY - 8 * scale, tBaseZ - 4 * scale),
	    1.6 * scale, 0.4 * scale, 9, true)
	
	-- Right Back (sweeping far right and back)
	buildTentacle("Tentacle_RB", 
	    Vector3.new(2 * scale, tBaseY, tBaseZ + 2 * scale),
	    Vector3.new(8 * scale, tBaseY - 2 * scale, tBaseZ + 6 * scale),
	    Vector3.new(14 * scale, tBaseY - 6 * scale, tBaseZ + 2 * scale),
	    Vector3.new(10 * scale, tBaseY - 8 * scale, tBaseZ - 4 * scale),
	    1.6 * scale, 0.4 * scale, 9, true)
	
	myModel.Parent = targetContainer
	-- reposition
	for _, part in targetContainer:GetDescendants() do
		if part:IsA("BasePart") then
			part.CFrame -= Vector3.yAxis * parameters.Size.Y / 2
		end
	end
	for _, model in targetContainer:GetDescendants() do
		if model:IsA("Model") then
			model.WorldPivot -= Vector3.yAxis * parameters.Size.Y / 2
		end
	end

	-- Stop timer when generation completes
	local timeElapsed = tick() - startTime
	startTime = 0
	if timeElapsed > 3 and script:IsDescendantOf(game) then
		print("[ProceduralModel] " .. script:GetFullName() .. " rendering completed")
	end

end

return KrakenLord
