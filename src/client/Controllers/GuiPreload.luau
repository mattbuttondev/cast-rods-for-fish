--[[
	GuiPreload (client)
	Preloads every GUI image at join so menus, cards and buttons don't pop in blank the first time
	they're shown:

		- every image in PlayerGui (all ScreenGuis cloned from StarterGui): Image, HoverImage and
		  PressedImage on ImageLabels/ImageButtons, Texture on Decals/Textures
		- images only ever set from code: Configs.Rarities card frames (Card / FoodCard), and any
		  controller that exposes Shared.PreloadImages = { "rbxassetid://..." } (Index stage
		  banners/icons, Settings switch art)

	New GUIs added to PlayerGui later (e.g. after a respawn with ResetOnSpawn) are preloaded too;
	ids already loaded are skipped. Failed fetches are retried (RETRIES) with a short back-off.
]]

local Shared = {}
local Local = {}

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rarities = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Rarities"))

local player = Players.LocalPlayer
local seen: { [string]: boolean } = {}

function Local.Add(list: { string }, id: any)
	if typeof(id) == "string" and id ~= "" and not seen[id] then
		seen[id] = true
		table.insert(list, id)
	end
end

function Local.AddFrom(list: { string }, object: Instance)
	if object:IsA("ImageLabel") then
		Local.Add(list, object.Image)
	elseif object:IsA("ImageButton") then
		Local.Add(list, object.Image)
		Local.Add(list, object.HoverImage)
		Local.Add(list, object.PressedImage)
	elseif object:IsA("Decal") then -- Textures are Decals too
		Local.Add(list, object.Texture)
	end
end

-- A big batch at join can have some fetches fail (throttled); those load fine on a retry.
local RETRIES = 3

function Local.Preload(list: { string })
	for attempt = 0, RETRIES do
		if #list == 0 then
			return
		end
		if attempt > 0 then
			task.wait(attempt)
		end
		local failed = {}
		pcall(ContentProvider.PreloadAsync, ContentProvider, list, function(id: string, status: Enum.AssetFetchStatus)
			if status == Enum.AssetFetchStatus.Failure then
				table.insert(failed, id)
			end
		end)
		list = failed
	end
end

-- Shared.PreloadImages lists exposed by the other controllers (they're already loaded, so the
-- require is just the module cache).
function Local.ControllerImages(list: { string })
	local controllers = script.Parent
	if not controllers then
		return
	end
	for _, module in controllers:GetChildren() do
		if module:IsA("ModuleScript") and module ~= script then
			local ok, controller = pcall(require, module)
			local images = ok and typeof(controller) == "table" and controller.PreloadImages
			if typeof(images) == "table" then
				for _, id in images do
					Local.Add(list, id)
				end
			end
		end
	end
end

function Shared.OnStart()
	local playerGui = player:WaitForChild("PlayerGui")

	local list = {}
	for _, object in playerGui:GetDescendants() do
		Local.AddFrom(list, object)
	end
	for _, rarity in Rarities.List do
		Local.Add(list, rarity.Card)
		Local.Add(list, rarity.FoodCard)
	end
	Local.ControllerImages(list)

	-- Later additions (new ScreenGuis, code-built cards) are batched into one preload per frame.
	local pending: { string } = {}
	local queued = false
	playerGui.DescendantAdded:Connect(function(object)
		Local.AddFrom(pending, object)
		if #pending > 0 and not queued then
			queued = true
			task.defer(function()
				queued = false
				local batch = pending
				pending = {}
				Local.Preload(batch)
			end)
		end
	end)

	Local.Preload(list)
end

Shared.Local = Local

return Shared
