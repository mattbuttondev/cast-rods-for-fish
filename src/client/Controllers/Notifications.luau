--[[
	Notifications (client)
	Sets up MainGui.MessageFrame's banner templates (Scripts/Notify) and shows messages the
	server sends over Remotes.Notify (Services/Notifications) with Scripts/Notify.
]]

local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Notify = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("Notify"))

function Shared.OnStart()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	playerGui:WaitForChild("MainGui")
	Notify.Init()
	-- A rebuilt MainGui (reset on spawn) comes with its templates showing again.
	playerGui.ChildAdded:Connect(function(child)
		if child.Name == "MainGui" then
			task.defer(Notify.Init)
		end
	end)

	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify")
	remote.OnClientEvent:Connect(function(kind: any, text: any, sound: any)
		if typeof(kind) == "string" and typeof(text) == "string" then
			Notify.Show(kind, text, if typeof(sound) == "string" then sound else nil)
		end
	end)
end

return Shared
