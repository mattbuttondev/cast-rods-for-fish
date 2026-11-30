--[[
	CastGate (client)
	Is the local player in a cast? From being planted at the cast stand with the power meter up,
	through the throw and the catch cinematic, until the cast is over:

		PlantedHere   (local attr, FishingClient)  power meter up
		CastingHere   (local attr, FishingClient)  throw .. cinematic over
		Casting       (replicated attr, FishingServer) the server's view of either

	Popups wait while it's true (Scripts/Notify holds banners and announcements, Controllers/
	SocialPrompts holds its Roblox prompts) and show once the cast is over.

		if CastGate.IsCasting() then ... end
		CastGate.OnClear(function() ... end)   -- each time a cast ends
		CastGate.WaitClear()                   -- yields until not casting
]]

local Players = game:GetService("Players")

local CastGate = {}

local ATTRIBUTES = { "PlantedHere", "CastingHere", "Casting" }

local player = Players.LocalPlayer
local listeners: { () -> () } = {}
local wasCasting = false
local wired = false

function CastGate.IsCasting(): boolean
	if not player then -- server: nothing to gate
		return false
	end
	for _, name in ATTRIBUTES do
		if player:GetAttribute(name) == true then
			return true
		end
	end
	return false
end

local function refresh()
	local now = CastGate.IsCasting()
	if wasCasting and not now then
		for _, listener in listeners do
			task.spawn(listener)
		end
	end
	wasCasting = now
end

local function wire()
	if wired or not player then
		return
	end
	wired = true
	wasCasting = CastGate.IsCasting()
	for _, name in ATTRIBUTES do
		player:GetAttributeChangedSignal(name):Connect(function()
			-- The attributes flip one after another as a cast ends; settle before deciding.
			task.defer(refresh)
		end)
	end
end

-- Calls `listener` each time a cast ends (all the attributes clear).
function CastGate.OnClear(listener: () -> ())
	wire()
	table.insert(listeners, listener)
end

-- Yields until the player isn't casting.
function CastGate.WaitClear()
	while CastGate.IsCasting() do
		task.wait(0.5)
	end
end

return CastGate
