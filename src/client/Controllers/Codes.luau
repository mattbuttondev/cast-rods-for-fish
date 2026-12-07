--[[
	Codes (client)
	The code box in MainGui.MainFrame.ShopFrame (Container.ScrollingFrame.CodesFrame):

		CodeContent.CodeFrame.CodeInputFrame.CodeInput   TextBox the code is typed in
		CodeContent.CodeFrame.RedeemCodeButton           sends it (so does pressing Enter)

	Typing is forced to capitals and capped at MAX_LENGTH characters. Sends
	Remotes.RedeemCode(text); Services/Codes answers with a Notify banner. The box clears after
	each try.
]]

local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MainGuiLayout = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("MainGuiLayout"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local MAX_LENGTH = 10 -- characters the code box accepts
local MAX_TEXT_SIZE = 24

function Shared.OnStart()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local mainGui = playerGui:WaitForChild("MainGui")
	local shop = MainGuiLayout.Menu(mainGui, "ShopFrame")
	local codesFrame = shop and shop:FindFirstChild("CodesFrame", true)
	local codeFrame = codesFrame and codesFrame:FindFirstChild("CodeFrame", true)
	local input = codeFrame and codeFrame:FindFirstChild("CodeInput", true)
	local button = codeFrame and codeFrame:FindFirstChild("RedeemCodeButton")
	if not (input and input:IsA("TextBox") and button and button:IsA("GuiButton")) then
		warn("[Codes] ShopFrame CodesFrame is missing CodeInput / RedeemCodeButton")
		return
	end
	-- Keep short codes from growing to fill the field on mobile.
	input.TextSize = MAX_TEXT_SIZE
	local textSizeConstraint = input:FindFirstChildOfClass("UITextSizeConstraint")
	if not textSizeConstraint then
		textSizeConstraint = Instance.new("UITextSizeConstraint")
	end
	textSizeConstraint.MinTextSize = 9
	textSizeConstraint.MaxTextSize = MAX_TEXT_SIZE
	textSizeConstraint.Parent = input

	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RedeemCode") :: RemoteEvent

	-- Typed text is shown in capitals and cut off at MAX_LENGTH characters.
	input:GetPropertyChangedSignal("Text"):Connect(function()
		local cleaned = string.sub(string.upper(input.Text), 1, MAX_LENGTH)
		if cleaned ~= input.Text then
			input.Text = cleaned
			input.CursorPosition = #cleaned + 1
		end
	end)

	local function redeem()
		local text = input.Text
		if string.gsub(text, "%s", "") == "" then
			return
		end
		if not TutorialGate.Check("Codes") then
			return
		end
		input.Text = ""
		remote:FireServer(text)
	end
	button.Activated:Connect(redeem)
	input.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			redeem()
		end
	end)
end

return Shared
