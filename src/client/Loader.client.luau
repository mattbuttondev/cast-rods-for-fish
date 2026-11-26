local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ModuleLoader = require(ReplicatedStorage.Libs.ModuleLoader)

task.spawn(function()
	require(ReplicatedStorage.Data)
end)

ModuleLoader()
