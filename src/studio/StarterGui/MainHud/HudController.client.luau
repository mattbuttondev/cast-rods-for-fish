local Players=game:GetService("Players")
local TweenService=game:GetService("TweenService")
local player=Players.LocalPlayer
local gui=script.Parent
for _,group in {gui.LeftNavigation,gui.RightNavigation} do
 for _,button in group:GetChildren() do
  if button:IsA("TextButton") then
   local scale=button.FeedbackScale
   local function animate(value) TweenService:Create(scale,TweenInfo.new(0.12,Enum.EasingStyle.Quad),{Scale=value}):Play() end
   button.MouseEnter:Connect(function() animate(1.04) end)
   button.MouseLeave:Connect(function() animate(1) end)
   button.MouseButton1Down:Connect(function() animate(0.96) end)
   button.MouseButton1Up:Connect(function() animate(1) end)
   button.Activated:Connect(function() gui.NavigationRequested:Fire(button.Name:gsub("Button$","")) end)
  end
 end
end
