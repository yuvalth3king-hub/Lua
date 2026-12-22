local screenGui = Instance.new("ScreenGui")
screenGui.Parent = game.Players.LocalPlayer.PlayerGui
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false

local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0.8, 0, 0.4, 0)
mainFrame.Position = UDim2.new(0.1, 0, 0.3, 0)
mainFrame.BackgroundColor3 = Color3.new(0.15, 0.15, 0.15)
mainFrame.BackgroundTransparency = 0.1
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui
mainFrame.Visible = false

local toggleButton = Instance.new("TextButton")
toggleButton.Size = UDim2.new(0, 50, 0, 50)
toggleButton.Position = UDim2.new(0.9, -25, 0.9, -25)
toggleButton.Text = "Menu"
toggleButton.Font = Enum.Font.Gotham
toggleButton.TextSize = 14
toggleButton.TextColor3 = Color3.new(1, 1, 1)
toggleButton.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
toggleButton.BackgroundTransparency = 0.5
toggleButton.BorderSizePixel = 0

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(1, 0)
corner.Parent = toggleButton

toggleButton.Parent = screenGui

local dragging = false
local dragOffset = Vector2.new(0, 0)

toggleButton.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragOffset = Vector2.new(input.Position.X - toggleButton.Position.X.Offset, input.Position.Y - toggleButton.Position.Y.Offset)
    end
end)

toggleButton.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
    end
end)

game:GetService("UserInputService").InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local mousePos = input.Position
        toggleButton.Position = UDim2.new(0, mousePos.X - dragOffset.X, 0, mousePos.Y - dragOffset.Y)
    end
end)

local function toggleMenu()
    mainFrame.Visible = not mainFrame.Visible
    toggleButton.Text = mainFrame.Visible and "Hide" or "Menu"
end

toggleButton.MouseButton1Click:Connect(toggleMenu)

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, 0, 0.2, 0)
titleLabel.Position = UDim2.new(0, 0, 0, 0)
titleLabel.Text = "Delta TP"
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 24
titleLabel.TextColor3 = Color3.new(1, 1, 1)
titleLabel.BackgroundTransparency = 1
titleLabel.Parent = mainFrame

local bestAreaButton = Instance.new("TextButton")
bestAreaButton.Size = UDim2.new(0.8, 0, 0.25, 0)
bestAreaButton.Position = UDim2.new(0.1, 0, 0.3, 0)
bestAreaButton.Text = "Best Area"
bestAreaButton.Font = Enum.Font.Gotham
bestAreaButton.TextSize = 20
bestAreaButton.TextColor3 = Color3.new(1, 1, 1)
bestAreaButton.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
bestAreaButton.BackgroundTransparency = 0.5
bestAreaButton.BorderSizePixel = 0
bestAreaButton.Parent = mainFrame

local startingLineButton = Instance.new("TextButton")
startingLineButton.Size = UDim2.new(0.8, 0, 0.25, 0)
startingLineButton.Position = UDim2.new(0.1, 0, 0.6, 0)
startingLineButton.Text = "Starting Line"
startingLineButton.Font = Enum.Font.Gotham
startingLineButton.TextSize = 20
startingLineButton.TextColor3 = Color3.new(1, 1, 1)
startingLineButton.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
startingLineButton.BackgroundTransparency = 0.5
startingLineButton.BorderSizePixel = 0
startingLineButton.Parent = mainFrame

local locations = {
    ["Best_Area_zone"] = {x = 41.854583740234375, y = 59.887577056884766, z = 3238.38916015625},
    ["Starting_Line"] = {x = -1.4255999326705933, y = 59.887569427490234, z = -672.6676635742188}
}

bestAreaButton.MouseButton1Click:Connect(function()
    if game.Players.LocalPlayer.Character and game.Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
        game.Players.LocalPlayer.Character.HumanoidRootPart.CFrame = CFrame.new(locations["Best_Area_zone"].x, locations["Best_Area_zone"].y, locations["Best_Area_zone"].z)
    end
end)

startingLineButton.MouseButton1Click:Connect(function()
    if game.Players.LocalPlayer.Character and game.Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
        game.Players.LocalPlayer.Character.HumanoidRootPart.CFrame = CFrame.new(locations["Starting_Line"].x, locations["Starting_Line"].y, locations["Starting_Line"].z)
    end
end)
