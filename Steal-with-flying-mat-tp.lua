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

-- Create main frame
local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0, 300, 0, 200)
mainFrame.Position = UDim2.new(0.5, -150, 0.5, -100)
mainFrame.BackgroundColor3 = Color3.new(0.2, 0.2, 0.2)
mainFrame.BackgroundTransparency = 0.2
mainFrame.Parent = screenGui

-- Create title label
local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, 0, 0, 30)
titleLabel.Position = UDim2.new(0, 0, 0, 0)
titleLabel.Text = "Cheat Menu"
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 18
titleLabel.TextColor3 = Color3.new(1, 1, 1)
titleLabel.BackgroundTransparency = 1
titleLabel.Parent = mainFrame

-- Create "Get Location" button
local getLocationButton = Instance.new("TextButton")
getLocationButton.Size = UDim2.new(0.9, 0, 0, 30)
getLocationButton.Position = UDim2.new(0.05, 0, 0, 40)
getLocationButton.Text = "Get Location"
getLocationButton.Font = Enum.Font.Gotham
getLocationButton.TextSize = 14
getLocationButton.TextColor3 = Color3.new(1, 1, 1)
getLocationButton.BackgroundColor3 = Color3.new(0.3, 0.3, 0.3)
getLocationButton.Parent = mainFrame

-- Create "Teleport" button (initially invisible)
local teleportButton = Instance.new("TextButton")
teleportButton.Size = UDim2.new(0.9, 0, 0, 30)
teleportButton.Position = UDim2.new(0.05, 0, 0, 80)
teleportButton.Text = "Teleport"
teleportButton.Font = Enum.Font.Gotham
teleportButton.TextSize = 14
teleportButton.TextColor3 = Color3.new(1, 1, 1)
teleportButton.BackgroundColor3 = Color3.new(0.3, 0.3, 0.3)
teleportButton.Visible = false
teleportButton.Parent = mainFrame

-- Create toggle button
local toggleButton = Instance.new("TextButton")
toggleButton.Size = UDim2.new(0.9, 0, 0, 30)
toggleButton.Position = UDim2.new(0.05, 0, 0, 120)
toggleButton.Text = "Toggle Menu"
toggleButton.Font = Enum.Font.Gotham
toggleButton.TextSize = 14
toggleButton.TextColor3 = Color3.new(1, 1, 1)
toggleButton.BackgroundColor3 = Color3.new(0.3, 0.3, 0.3)
toggleButton.Parent = mainFrame

-- Function to save character's position
local function savePosition()
    savedPosition = humanoidRootPart.CFrame
    teleportButton.Visible = true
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

-- Hide menu initially
mainFrame.Visible = false

-- Toggle menu with a keybind (e.g., semicolon)
UserInputService.InputBegan:Connect(function(input)
    if input.KeyCode == Enum.KeyCode.Semicolon then
        toggleMenu()
    end
end)

-- Update character and humanoidRootPart variables if character respawns
player.CharacterAdded:Connect(function(newCharacter)
    character = newCharacter
    humanoidRootPart = character:WaitForChild("HumanoidRootPart")
end)
