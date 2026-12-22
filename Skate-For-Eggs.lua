local screenGui = Instance.new("ScreenGui")
screenGui.Parent = game.Players.LocalPlayer.PlayerGui
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0.8, 0, 0.6, 0)
mainFrame.Position = UDim2.new(0.1, 0, 0.2, 0)
mainFrame.BackgroundColor3 = Color3.new(0.15, 0.15, 0.15)
mainFrame.BackgroundTransparency = 0.1
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui
mainFrame.Visible = false

local toggleButton = Instance.new("TextButton")
toggleButton.Size = UDim2.new(0.1, 0, 0.05, 0)
toggleButton.Position = UDim2.new(0.45, 0, 0.9, 0) 
toggleButton.Text = "Menu"
toggleButton.Font = Enum.Font.Gotham
toggleButton.TextSize = 18
toggleButton.TextColor3 = Color3.new(1, 1, 1)
toggleButton.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
toggleButton.BackgroundTransparency = 0.5
toggleButton.BorderSizePixel = 0
toggleButton.Parent = screenGui

local function toggleMenu()
    mainFrame.Visible = not mainFrame.Visible
    toggleButton.Text = mainFrame.Visible and "Hide" or "Menu"
end

toggleButton.MouseButton1Click:Connect(toggleMenu)

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, 0, 0.15, 0)
titleLabel.Position = UDim2.new(0, 0, 0, 0)
titleLabel.Text = "Delta TP"
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 24
titleLabel.TextColor3 = Color3.new(1, 1, 1)
titleLabel.BackgroundTransparency = 1
titleLabel.Parent = mainFrame

local bestAreaButton = Instance.new("TextButton")
bestAreaButton.Size = UDim2.new(0.8, 0, 0.2, 0)
bestAreaButton.Position = UDim2.new(0.1, 0, 0.2, 0)
bestAreaButton.Text = "Best Area"
bestAreaButton.Font = Enum.Font.Gotham
bestAreaButton.TextSize = 20
bestAreaButton.TextColor3 = Color3.new(1, 1, 1)
bestAreaButton.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
bestAreaButton.BackgroundTransparency = 0.5
bestAreaButton.BorderSizePixel = 0
bestAreaButton.Parent = mainFrame

local finishLineButton = Instance.new("TextButton")
finishLineButton.Size = UDim2.new(0.8, 0, 0.2, 0)
finishLineButton.Position = UDim2.new(0.1, 0, 0.45, 0)
finishLineButton.Text = "Finish Line"
finishLineButton.Font = Enum.Font.Gotham
finishLineButton.TextSize = 20
finishLineButton.TextColor3 = Color3.new(1, 1, 1)
finishLineButton.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
finishLineButton.BackgroundTransparency = 0.5
finishLineButton.BorderSizePixel = 0
finishLineButton.Parent = mainFrame

local startingLineButton = Instance.new("TextButton")
startingLineButton.Size = UDim2.new(0.8, 0, 0.2, 0)
startingLineButton.Position = UDim2.new(0.1, 0, 0.7, 0)
startingLineButton.Text = "Starting Line"
startingLineButton.Font = Enum.Font.Gotham
startingLineButton.TextSize = 20
startingLineButton.TextColor3 = Color3.new(1, 1, 1)
startingLineButton.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
startingLineButton.BackgroundTransparency = 0.5
startingLineButton.BorderSizePixel = 0
startingLineButton.Parent = mainFrame

local locations = {
    ["Best_Area"] = {x = 4000.2041015625, y = 504.9739074707031, z = 29.49005126953125},
    ["Finish_Line"] = {x = 1593.6796875, y = 504.9739074707031, z = 19.697956085205078},
    ["Starting_Line"] = {x = -1.4255999326705933, y = 59.887569427490234, z = -672.6676635742188}
}

bestAreaButton.MouseButton1Click:Connect(function()
    game.Players.LocalPlayer.Character.HumanoidRootPart.CFrame = CFrame.new(locations["Best_Area"].x, locations["Best_Area"].y, locations["Best_Area"].z)
end)

finishLineButton.MouseButton1Click:Connect(function()
    game.Players.LocalPlayer.Character.HumanoidRootPart.CFrame = CFrame.new(locations["Finish_Line"].x, locations["Finish_Line"].y, locations["Finish_Line"].z)
end)

startingLineButton.MouseButton1Click:Connect(function()
    game.Players.LocalPlayer.Character.HumanoidRootPart.CFrame = CFrame.new(locations["Starting_Line"].x, locations["Starting_Line"].y, locations["Starting_Line"].z)
end)
