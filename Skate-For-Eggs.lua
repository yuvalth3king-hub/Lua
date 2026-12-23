local screenGui = Instance.new("ScreenGui")
screenGui.Parent = game.Players.LocalPlayer.PlayerGui
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0.8, 0, 0.6, 0)
mainFrame.Position = UDim2.new(0.1, 0, 0.2, 0)
mainFrame.BackgroundColor3 = Color3.new(0.1, 0.1, 0.1)
mainFrame.BackgroundTransparency = 0.2
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui
mainFrame.Visible = false

local toggleButton = Instance.new("TextButton")
toggleButton.Size = UDim2.new(0.1, 0, 0.05, 0)
toggleButton.Position = UDim2.new(0.45, 0, 0.85, 0) 
toggleButton.Text = "Menu"
toggleButton.Font = Enum.Font.Gotham
toggleButton.TextSize = 18
toggleButton.TextColor3 = Color3.new(1, 1, 1)
toggleButton.BackgroundColor3 = Color3.new(0.2, 0.2, 0.2)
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
bestAreaButton.Size = UDim2.new(0.8, 0, 0.4, 0)
bestAreaButton.Position = UDim2.new(0.1, 0, 0.2, 0)
bestAreaButton.Text = "Best Area"
bestAreaButton.Font = Enum.Font.Gotham
bestAreaButton.TextSize = 20
bestAreaButton.TextColor3 = Color3.new(1, 1, 1)
bestAreaButton.BackgroundColor3 = Color3.new(0.2, 0.2, 0.2)
bestAreaButton.BackgroundTransparency = 0.5
bestAreaButton.BorderSizePixel = 0
bestAreaButton.Parent = mainFrame

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0.1, 0)
corner.Parent = bestAreaButton

local startingLineButton = Instance.new("TextButton")
startingLineButton.Size = UDim2.new(0.8, 0, 0.4, 0)
startingLineButton.Position = UDim2.new(0.1, 0, 0.6, 0)
startingLineButton.Text = "Starting Line"
startingLineButton.Font = Enum.Font.Gotham
startingLineButton.TextSize = 20
startingLineButton.TextColor3 = Color3.new(1, 1, 1)
startingLineButton.BackgroundColor3 = Color3.new(0.2, 0.2, 0.2)
startingLineButton.BackgroundTransparency = 0.5
startingLineButton.BorderSizePixel = 0
startingLineButton.Parent = mainFrame

local corner2 = Instance.new("UICorner")
corner2.CornerRadius = UDim.new(0.1, 0)
corner2.Parent = startingLineButton

local locations = {
    ["Best_Area"] = {x = 4000.2041015625, y = 504.9739074707031, z = 29.49005126953125},
    ["Starting_Line"] = {x = -1.4255999326705933, y = 59.887569427490234, z = -672.6676635742188}
}

bestAreaButton.MouseButton1Click:Connect(function()
    game.Players.LocalPlayer.Character.HumanoidRootPart.CFrame = CFrame.new(locations["Best_Area"].x, locations["Best_Area"].y, locations["Best_Area"].z)
end)

bestAreaButton.MouseEnter:Connect(function()
    bestAreaButton.BackgroundTransparency = 0.3
end)

bestAreaButton.MouseLeave:Connect(function()
    bestAreaButton.BackgroundTransparency = 0.5
end)

startingLineButton.MouseButton1Click:Connect(function()
    game.Players.LocalPlayer.Character.HumanoidRootPart.CFrame = CFrame.new(locations["Starting_Line"].x, locations["Starting_Line"].y, locations["Starting_Line"].z)
end)

startingLineButton.MouseEnter:Connect(function()
    startingLineButton.BackgroundTransparency = 0.3
end)

startingLineButton.MouseLeave:Connect(function()
    startingLineButton.BackgroundTransparency = 0.5
end)
