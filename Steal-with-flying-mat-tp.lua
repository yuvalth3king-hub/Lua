-- Services
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

-- Variables
local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local humanoidRootPart = character:WaitForChild("HumanoidRootPart")
local savedPosition = nil
local menuVisible = false

-- Create ScreenGui
local screenGui = Instance.new("ScreenGui")
screenGui.Parent = player.PlayerGui
screenGui.IgnoreGuiInset = true

-- Create main frame
local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0.25, 0, 0.35, 0)
mainFrame.Position = UDim2.new(0.375, 0, 0.325, 0)
mainFrame.BackgroundColor3 = Color3.new(0.15, 0.15, 0.15)
mainFrame.BackgroundTransparency = 0.1
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui

-- Create title label
local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, 0, 0.15, 0)
titleLabel.Position = UDim2.new(0, 0, 0, 0)
titleLabel.Text = "Delta TP"
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 18
titleLabel.TextColor3 = Color3.new(1, 1, 1)
titleLabel.BackgroundTransparency = 1
titleLabel.Parent = mainFrame

-- Create "Get Location" button
local getLocationButton = Instance.new("TextButton")
getLocationButton.Size = UDim2.new(0.8, 0, 0.2, 0)
getLocationButton.Position = UDim2.new(0.1, 0, 0.2, 0)
getLocationButton.Text = "Get Location"
getLocationButton.Font = Enum.Font.Gotham
getLocationButton.TextSize = 14
getLocationButton.TextColor3 = Color3.new(1, 1, 1)
getLocationButton.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
getLocationButton.BackgroundTransparency = 0.5
getLocationButton.BorderSizePixel = 0
getLocationButton.Parent = mainFrame

-- Create "Teleport" button
local teleportButton = Instance.new("TextButton")
teleportButton.Size = UDim2.new(0.8, 0, 0.2, 0)
teleportButton.Position = UDim2.new(0.1, 0, 0.45, 0)
teleportButton.Text = "Teleport"
teleportButton.Font = Enum.Font.Gotham
teleportButton.TextSize = 14
teleportButton.TextColor3 = Color3.new(1, 1, 1)
teleportButton.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
teleportButton.BackgroundTransparency = 0.5
teleportButton.BorderSizePixel = 0
teleportButton.Parent = mainFrame

-- Create toggle button (outside of main frame)
local toggleButton = Instance.new("TextButton")
toggleButton.Size = UDim2.new(0.1, 0, 0.05, 0)
toggleButton.Position = UDim2.new(0.45, 0, 0.95, 0)
toggleButton.Text = "TP"
toggleButton.Font = Enum.Font.Gotham
toggleButton.TextSize = 12
toggleButton.TextColor3 = Color3.new(1, 1, 1)
toggleButton.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
toggleButton.BackgroundTransparency = 0.5
toggleButton.BorderSizePixel = 0
toggleButton.Parent = screenGui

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
