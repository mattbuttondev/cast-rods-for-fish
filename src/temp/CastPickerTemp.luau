--[[
	CastPickerTemp (client) — TEMPORARY, admin only (Configs.Admin)
	PARKED (2026-12-02): kept in ServerStorage.TempGuis (src/temp), where it doesn't run. To use it
	again, move the file back to src/client/Controllers.
	A panel at the left with one button per alternative cast animation
	(FishingCastStyles.PickerOrder), plus "Normal cast" and "Rod's own". Clicking one:
		- sets the local Player attribute "CastStyleTemp", which FishingCastStyles.For uses for
		  this player's own casts (fishing zone too) until they leave;
		- plays a preview of it on the spot (bobber thrown 40 studs ahead, reeled back in).
	"Replay" plays the selected one again. Delete this file and Scripts/FishingCastStylesNew
	once the casts are picked.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Admin = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("Admin"))
local Scripts = ReplicatedStorage:WaitForChild("Scripts")

local player = Players.LocalPlayer

local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local ON = Color3.fromRGB(70, 190, 90)
local OFF = Color3.fromRGB(45, 45, 55)
local PREVIEW_DISTANCE = 40
local PREVIEW_HOLD = 1.2 -- seconds the bobber sits on the "water" before reeling in

local buttons: { [string]: TextButton } = {}
local preview = nil -- FishingCast instance playing a preview
local previewId = 0

function Local.Paint()
	local current = player:GetAttribute("CastStyleTemp") or "Rod"
	for id, button in buttons do
		button.BackgroundColor3 = if id == current then ON else OFF
	end
end

-- Already casting at a fishing zone, or fishing on a training pad (TrainingPads sets PadTarget).
function Local.Busy(): boolean
	local character = player.Character
	return player:GetAttribute("CastingHere") == true
		or player:GetAttribute("PlantedHere") == true
		or (character ~= nil and character:GetAttribute("PadTarget") ~= nil)
end

function Local.Preview()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or Local.Busy() then
		return
	end
	local FishingCast = require(Scripts:WaitForChild("FishingCast"))
	if preview then
		preview:destroy()
	end
	previewId += 1
	local id = previewId
	local caster = FishingCast.new(character)
	preview = caster
	local target = (root.CFrame * CFrame.new(0, -3, -PREVIEW_DISTANCE)).Position
	caster:cast(target, {
		music = false,
		onDone = function()
			task.delay(PREVIEW_HOLD, function()
				if previewId == id then
					caster:reel()
					task.delay(1, function()
						if previewId == id then
							caster:destroy()
							preview = nil
						end
					end)
				end
			end)
		end,
	})
end

function Local.Select(id: string)
	player:SetAttribute("CastStyleTemp", if id == "Rod" then nil else id)
	Local.Preview()
end

function Local.Button(parent: Instance, id: string, text: string, order: number): TextButton
	local button = Instance.new("TextButton")
	button.Name = id
	button.LayoutOrder = order
	button.Size = UDim2.new(1, 0, 0, 24)
	button.BackgroundColor3 = OFF
	button.AutoButtonColor = true
	button.FontFace = FONT
	button.TextSize = 13
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Text = text
	Instance.new("UICorner").Parent = button
	button.Parent = parent
	return button
end

function Local.Build()
	local CastStyles = require(Scripts:WaitForChild("FishingCastStyles"))

	local gui = Instance.new("ScreenGui")
	gui.Name = "CastPickerTemp"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50

	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	frame.AnchorPoint = Vector2.new(0, 0.5)
	frame.Position = UDim2.new(0, 175, 0.5, 0)
	frame.Size = UDim2.fromOffset(160, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
	frame.BackgroundTransparency = 0.25
	frame.Parent = gui
	Instance.new("UICorner").Parent = frame
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	pad.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = frame

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.LayoutOrder = 0
	title.Size = UDim2.new(1, 0, 0, 18)
	title.BackgroundTransparency = 1
	title.FontFace = FONT
	title.TextSize = 14
	title.TextColor3 = Color3.fromRGB(255, 220, 120)
	title.Text = "Casts (temp)"
	title.Parent = frame

	buttons.Rod = Local.Button(frame, "Rod", "Rod's own", 1)
	buttons.Default = Local.Button(frame, "Default", "Normal cast", 2)
	for i, entry in CastStyles.PickerOrder do
		buttons[entry.Id] = Local.Button(frame, entry.Id, ("%d. %s"):format(i, entry.Name), 10 + i)
	end
	for id, button in buttons do
		button.Activated:Connect(function()
			Local.Select(id)
		end)
	end

	local replay = Local.Button(frame, "Replay", "Replay", 100)
	replay.BackgroundColor3 = Color3.fromRGB(60, 90, 160)
	replay.Activated:Connect(Local.Preview)

	gui.Parent = player:WaitForChild("PlayerGui")
	player:GetAttributeChangedSignal("CastStyleTemp"):Connect(Local.Paint)
	Local.Paint()
end

function Shared.OnStart()
	if not Admin.IsAdmin(player) then
		return
	end
	Local.Build()
	player.CharacterAdded:Connect(function()
		if preview then
			preview:destroy()
			preview = nil
		end
	end)
end

return Shared
