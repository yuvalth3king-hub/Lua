-- Services
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

-- Variables
local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local humanoidRootPart = character:WaitForChild("HumanoidRootPart")
local savedPosition = nil

-- Create ScreenGui
local screenGui = Instance.new("ScreenGui")
screenGui.Parent = player.PlayerGui
screenGui.IgnoreGuiInset = true

-- Create main frame
local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0.3, 0, 0.4, 0)
mainFrame.Position = UDim2.new(0.35, 0, 0.3, 0)
mainFrame.BackgroundColor3 = Color3.new(0.1, 0.1, 0.1)
mainFrame.BackgroundTransparency = 0.2
mainFrame.BorderSizePixel = 2
mainFrame.BorderColor3 = Color3.new(1, 0, 0)
mainFrame.Parent = screenGui

-- Create title label
local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, 0, 0.2, 0)
titleLabel.Position = UDim2.new(0, 0, 0, 0)
titleLabel.Text = "Delta TP"
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 20
titleLabel.TextColor3 = Color3.new(1, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Parent = mainFrame

-- Create "Get Location" button
local getLocationButton = Instance.new("TextButton")
getLocationButton.Size = UDim2.new(0.8, 0, 0.2, 0)
getLocationButton.Position = UDim2.new(0.1, 0, 0.25, 0)
getLocationButton.Text = "Get Location"
getLocationButton.Font = Enum.Font.Gotham
getLocationButton.TextSize = 16
getLocationButton.TextColor3 = Color3.new(1, 1, 1)
getLocationButton.BackgroundColor3 = Color3.new(0.3, 0.3, 0.3)
getLocationButton.Parent = mainFrame

-- Create "Teleport" button
local teleportButton = Instance.new("TextButton")
teleportButton.Size = UDim2.new(0.8, 0, 0.2, 0)
teleportButton.Position = UDim2.new(0.1, 0, 0.5, 0)
teleportButton.Text = "Teleport"
teleportButton.Font = Enum.Font.Gotham
teleportButton.TextSize = 16
teleportButton.TextColor3 = Color3.new(1, 1, 1)
teleportButton.BackgroundColor3 = Color3.new(0.3, 0.3, 0.3)
teleportButton.Parent = mainFrame

-- Create toggle button
local toggleButton = Instance.new("TextButton")
toggleButton.Size = UDim2.new(0.2, 0, 0.15, 0)
toggleButton.Position = UDim2.new(0.4, 0, 0.85, 0)
toggleButton.Text = "Toggle"
toggleButton.Font = Enum.Font.Gotham
toggleButton.TextSize = 14
toggleButton.TextColor3 = Color3.new(1, 1, 1)
toggleButton.BackgroundColor3 = Color3.new(0.3, 0.3, 0.3)
toggleButton.Parent = mainFrame

-- Function to save character's position
local function savePosition()
    savedPosition = humanoidRootPart.CFrame
    print("Position saved:", savedPosition)
end

-- Function to teleport character to saved position
local function teleportToSavedPosition()
    if savedPosition then
        humanoidRootPart.CFrame = savedPosition
        print("Teleported to saved position.")
    else
        warn("No saved position.")
    end
end

-- Function to toggle menu visibility
local menuVisible = true
local function toggleMenu()
    menuVisible = not menuVisible
    mainFrame.Visible = menuVisible
end

-- Connect button clicks to functions
getLocationButton.MouseButton1Click:Connect(savePosition)
teleportButton.MouseButton1Click:Connect(teleportToSavedPosition)
toggleButton.MouseButton1Click:Connect(toggleMenu)

-- Update character and humanoidRootPart variables if character respawns
player.CharacterAdded:Connect(function(newCharacter)
    character = newCharacter
    humanoidRootPart = character:WaitForChild("HumanoidRootPart")
end)

-- Hide menu initially
mainFrame.Visible = false

-- Toggle menu with a keybind (e.g., semicolon)
UserInputService.InputBegan:Connect(function(input)
    if input.KeyCode == Enum.KeyCode.Semicolon then
        toggleMenu()
    end
end)
