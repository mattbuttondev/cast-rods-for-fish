local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Motion = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("DecorationMotion"))

Motion.Start(script, function(model, origin)
	if not model:GetAttribute("Float") then
		return nil
	end
	local bob = Motion.Bob(model, origin)
	return function(now)
		model:PivotTo(bob(now))
	end
end)
