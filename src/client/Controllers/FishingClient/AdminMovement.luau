local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ENABLED_ATTRIBUTE = "AdminNoclipEnabled"
local TOGGLE_KEY = Enum.KeyCode.E
local MIN_SPEED, MAX_SPEED, DEFAULT_SPEED = 18, 700, 50
local SPEED_STEP = 5

local AdminMovement = {}

function AdminMovement.Mount(page, player, box, button, label, purple, pale, tile, white)
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("SetAdminNoclip")
	local speed = DEFAULT_SPEED

	local content = box(page, "NoclipControls")
	content.Position = UDim2.fromOffset(10, 8)
	content.Size = UDim2.new(1, -20, 0, 174)

	local title = label(content, "Title", string.format("Noclip [%s]", TOGGLE_KEY.Name), 20)
	title.Size = UDim2.new(1, -87, 0, 42)

	local toggle = button(content, "NoclipToggle", "Off", 16)
	toggle.Position = UDim2.new(1, -83, 0, 0)
	toggle.Size = UDim2.fromOffset(83, 42)

	local hint = label(content, "Hint", "Move as usual. Look up or down while moving to change altitude.", 14)
	hint.Position = UDim2.fromOffset(0, 49)
	hint.Size = UDim2.new(1, 0, 0, 44)
	hint.TextWrapped = true
	hint.TextColor3 = pale

	local speedLabel = label(content, "SpeedValue", "", 16)
	speedLabel.Position = UDim2.fromOffset(0, 101)
	speedLabel.Size = UDim2.new(1, 0, 0, 25)

	local decrease = button(content, "DecreaseSpeed", "[", 16)
	decrease.Position = UDim2.fromOffset(0, 129)
	decrease.Size = UDim2.fromOffset(40, 42)

	local increase = button(content, "IncreaseSpeed", "]", 16)
	increase.Position = UDim2.new(1, -40, 0, 129)
	increase.Size = UDim2.fromOffset(40, 42)

	local slider = button(content, "SpeedSlider", "", 16)
	slider.Position = UDim2.fromOffset(49, 129)
	slider.Size = UDim2.new(1, -98, 0, 42)
	slider.BackgroundTransparency = 1
	slider.AutoButtonColor = false
	slider.Selectable = false

	local track = box(slider, "Track", tile, 4)
	track.Position = UDim2.fromOffset(10, 17)
	track.Size = UDim2.new(1, -20, 0, 8)
	local fill = box(track, "Fill", purple, 4)
	local thumb = box(track, "Thumb", white, 10)
	thumb.Size = UDim2.fromOffset(20, 20)
	thumb.AnchorPoint = Vector2.new(0.5, 0.5)

	local function setSpeed(value)
		speed = math.clamp(math.round(value), MIN_SPEED, MAX_SPEED)
		local alpha = (speed - MIN_SPEED) / (MAX_SPEED - MIN_SPEED)
		speedLabel.Text = string.format("Speed  %d studs/s", speed)
		fill.Size = UDim2.fromScale(alpha, 1)
		thumb.Position = UDim2.fromScale(alpha, 0.5)
	end
	setSpeed(DEFAULT_SPEED)
	decrease.Activated:Connect(function() setSpeed(speed - SPEED_STEP) end)
	increase.Activated:Connect(function() setSpeed(speed + SPEED_STEP) end)

	local function setSpeedAt(x)
		local width = track.AbsoluteSize.X
		if width > 0 then
			local alpha = math.clamp((x - track.AbsolutePosition.X) / width, 0, 1)
			setSpeed(MIN_SPEED + alpha * (MAX_SPEED - MIN_SPEED))
		end
	end

	local drag
	local function endDrag()
		drag = nil
		page.ScrollingEnabled = true
	end

	slider.InputBegan:Connect(function(input)
		if drag or (input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch) then
			return
		end
		drag = input
		page.ScrollingEnabled = false
		setSpeedAt(input.Position.X)
	end)
	UserInputService.InputChanged:Connect(function(input)
		if drag and (input == drag or (drag.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement)) then
			setSpeedAt(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == drag then
			endDrag()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(endDrag)

	local character
	local attributeChanged
	local flightStep
	local attachment
	local velocity

	local function stopFlight()
		if flightStep then
			flightStep:Disconnect()
			flightStep = nil
		end
		if velocity then
			velocity:Destroy()
			velocity = nil
		end
		if attachment then
			local root = attachment.Parent
			attachment:Destroy()
			attachment = nil
			if root and root:IsA("BasePart") and not root.Anchored then
				root.AssemblyLinearVelocity = Vector3.zero
			end
		end
	end

	local function startFlight(humanoid, root)
		attachment = Instance.new("Attachment")
		attachment.Name = "AdminNoclipAttachment"
		attachment.Parent = root
		velocity = Instance.new("LinearVelocity")
		velocity.Name = "AdminNoclipVelocity"
		velocity.Attachment0 = attachment
		velocity.RelativeTo = Enum.ActuatorRelativeTo.World
		velocity.ForceLimitsEnabled = false
		velocity.Parent = root
		flightStep = RunService.PreSimulation:Connect(function()
			local move = humanoid.MoveDirection
			local camera = workspace.CurrentCamera
			if camera and camera.CameraType ~= Enum.CameraType.Scriptable and humanoid.Health > 0 and humanoid.WalkSpeed > 0 then
				local look = camera.CFrame.LookVector
				local flatForward = Vector3.new(look.X, 0, look.Z)
				if flatForward.Magnitude > 0.001 then
					flatForward = flatForward.Unit
					move += (look - flatForward) * move:Dot(flatForward)
				end
				velocity.VectorVelocity = move * speed
			else
				velocity.VectorVelocity = Vector3.zero
			end
		end)
	end

	local function updateToggle()
		local target = character
		local enabled = target ~= nil and target:GetAttribute(ENABLED_ATTRIBUTE) == true
		toggle.Text = if enabled then "On" else "Off"
		toggle.BackgroundColor3 = if enabled then purple else tile
		if not enabled then
			stopFlight()
		elseif not flightStep then
			local root = target:FindFirstChild("HumanoidRootPart")
			local humanoid = target:FindFirstChildOfClass("Humanoid")
			if root and humanoid then
				startFlight(humanoid, root)
			end
		end
	end

	local function bindCharacter(target)
		if attributeChanged then
			attributeChanged:Disconnect()
			attributeChanged = nil
		end
		stopFlight()
		character = target
		if target then
			attributeChanged = target:GetAttributeChangedSignal(ENABLED_ATTRIBUTE):Connect(updateToggle)
		end
		updateToggle()
	end

	local function requestToggle()
		if character then
			remote:FireServer(character, character:GetAttribute(ENABLED_ATTRIBUTE) ~= true)
		end
	end

	toggle.Activated:Connect(requestToggle)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == TOGGLE_KEY then
			requestToggle()
		elseif input.KeyCode == Enum.KeyCode.LeftBracket then
			setSpeed(speed - SPEED_STEP)
		elseif input.KeyCode == Enum.KeyCode.RightBracket then
			setSpeed(speed + SPEED_STEP)
		end
	end)
	player.CharacterAdded:Connect(bindCharacter)
	player.CharacterRemoving:Connect(function(target)
		if character == target then
			bindCharacter(nil)
		end
	end)
	bindCharacter(player.Character)
end

return AdminMovement