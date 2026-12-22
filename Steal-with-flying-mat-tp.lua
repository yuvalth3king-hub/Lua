-- Services
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

-- Variables
local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local humanoidRootPart = character:WaitForChild("HumanoidRootPart")
local savedPosition1 = nil
local savedPosition2 = nil
local menuVisible = false

-- Create ScreenGui
local screenGui = Instance.new("ScreenGui")
screenGui.Parent = player.PlayerGui
screenGui.IgnoreGuiInset = true

-- Create main frame
local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0.25, 0, 0.5, 0)
mainFrame.Position = UDim2.new(0.375, 0, 0.25, 0)
mainFrame.BackgroundColor3 = Color3.new(0.15, 0.15, 0.15)
mainFrame.BackgroundTransparency = 0.1
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui

-- Create title label
local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, 0, 0.1, 0)
titleLabel.Position = UDim2.new(0, 0, 0, 0)
titleLabel.Text = "Delta TP"
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 18
titleLabel.TextColor3 = Color3.new(1, 1, 1)
titleLabel.BackgroundTransparency = 1
titleLabel.Parent = mainFrame

-- Create "Get Location 1" button
local getLocationButton1 = Instance.new("TextButton")
getLocationButton1.Size = UDim2.new(0.8, 0, 0.15, 0)
getLocationButton1.Position = UDim2.new(0.1, 0, 0.15, 0)
getLocationButton1.Text = "Get Location 1"
getLocationButton1.Font = Enum.Font.Gotham
getLocationButton1.TextSize = 14
getLocationButton1.TextColor3 = Color3.new(1, 1, 1)
getLocationButton1.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
getLocationButton1.BackgroundTransparency = 0.5
getLocationButton1.BorderSizePixel = 0
getLocationButton1.Parent = mainFrame

-- Create "Teleport 1" button
local teleportButton1 = Instance.new("TextButton")
teleportButton1.Size = UDim2.new(0.8, 0, 0.15, 0)
teleportButton1.Position = UDim2.new(0.1, 0, 0.3, 0)
teleportButton1.Text = "Teleport 1"
teleportButton1.Font = Enum.Font.Gotham
teleportButton1.TextSize = 14
teleportButton1.TextColor3 = Color3.new(1, 1, 1)
teleportButton1.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
teleportButton1.BackgroundTransparency = 0.5
teleportButton1.BorderSizePixel = 0
teleportButton1.Parent = mainFrame

-- Create "Get Location 2" button
local getLocationButton2 = Instance.new("TextButton")
getLocationButton2.Size = UDim2.new(0.8, 0, 0.15, 0)
getLocationButton2.Position = UDim2.new(0.1, 0, 0.45, 0)
getLocationButton2.Text = "Get Location 2"
getLocationButton2.Font = Enum.Font.Gotham
getLocationButton2.TextSize = 14
getLocationButton2.TextColor3 = Color3.new(1, 1, 1)
getLocationButton2.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
getLocationButton2.BackgroundTransparency = 0.5
getLocationButton2.BorderSizePixel = 0
getLocationButton2.Parent = mainFrame

-- Create "Teleport 2" button
local teleportButton2 = Instance.new("TextButton")
teleportButton2.Size = UDim2.new(0.8, 0, 0.15, 0)
teleportButton2.Position = UDim2.new(0.1, 0, 0.6, 0)
teleportButton2.Text = "Teleport 2"
teleportButton2.Font = Enum.Font.Gotham
teleportButton2.TextSize = 14
teleportButton2.TextColor3 = Color3.new(1, 1, 1)
teleportButton2.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
teleportButton2.BackgroundTransparency = 0.5
teleportButton2.BorderSizePixel = 0
teleportButton2.Parent = mainFrame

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

-- Function to save character's position 1
local function savePosition1()
    savedPosition1 = humanoidRootPart.CFrame
    print("Position 1 saved:", savedPosition1)
end

-- Function to teleport character to saved position 1
local function teleportToSavedPosition1()
    if savedPosition1 then
        humanoidRootPart.CFrame = savedPosition1
        print("Teleported to saved position 1.")
    else
        warn("No saved position 1.")
    end
end

-- Function to save character's position 2
local function savePosition2()
    savedPosition2 = humanoidRootPart.CFrame
    print("Position 2 saved:", savedPosition2)
end

-- Function to teleport character to saved position 2
local function teleportToSavedPosition2()
    if savedPosition2 then
        humanoidRootPart.CFrame = savedPosition2
        print("Teleported to saved position 2.")
    else
        warn("No saved position 2.")
    end
end

-- Function to toggle menu visibility
local function toggleMenu()
    menuVisible = not menuVisible
    mainFrame.Visible = menuVisible
end

-- Connect button clicks to functions
getLocationButton1.MouseButton1Click:Connect(savePosition1)
teleportButton1.MouseButton1Click:Connect(teleportToSavedPosition1)
getLocationButton2.MouseButton1Click:Connect(savePosition2)
teleportButton2.MouseButton1Click:Connect(teleportToSavedPosition2)
toggleButton.MouseButton1Click:Connect(toggleMenu)

-- Update character and humanoidRootPart variables if character respawns
player.CharacterAdded:Connect(function(newCharacter)
    character = newCharacter
    humanoidRootPart = character:WaitForChild("HumanoidRootPart")
end)

-- Hide menu initially
mainFrame.Visible = false
