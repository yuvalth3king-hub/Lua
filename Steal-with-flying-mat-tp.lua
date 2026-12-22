-- Services
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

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
mainFrame.Size = UDim2.new(1, 0, 1, 0)
mainFrame.BackgroundColor3 = Color3.new(0.1, 0.1, 0.1)
mainFrame.BackgroundTransparency = 0.5
mainFrame.Parent = screenGui

-- Create title label
local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, 0, 0, 50)
titleLabel.Position = UDim2.new(0, 0, 0, 0)
titleLabel.Text = "Delta Mobile"
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 24
titleLabel.TextColor3 = Color3.new(1, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Parent = mainFrame

-- Create "Get Location" button
local getLocationButton = Instance.new("TextButton")
getLocationButton.Size = UDim2.new(0.8, 0, 0, 50)
getLocationButton.Position = UDim2.new(0.1, 0, 0, 70)
getLocationButton.Text = "Get Location"
getLocationButton.Font = Enum.Font.Gotham
getLocationButton.TextSize = 18
getLocationButton.TextColor3 = Color3.new(1, 1, 1)
getLocationButton.BackgroundColor3 = Color3.new(0.3, 0.3, 0.3)
getLocationButton.Parent = mainFrame

-- Create "Teleport" button (initially invisible)
local teleportButton = Instance.new("TextButton")
teleportButton.Size = UDim2.new(0.8, 0, 0, 50)
teleportButton.Position = UDim2.new(0.1, 0, 0, 140)
teleportButton.Text = "Teleport"
teleportButton.Font = Enum.Font.Gotham
teleportButton.TextSize = 18
teleportButton.TextColor3 = Color3.new(1, 1, 1)
teleportButton.BackgroundColor3 = Color3.new(0.3, 0.3, 0.3)
teleportButton.Visible = false
teleportButton.Parent = mainFrame

-- Create toggle button
local toggleButton = Instance.new("ImageButton")
toggleButton.Size = UDim2.new(0.1, 0, 0.1, 0)
toggleButton.Position = UDim2.new(0.9, 0, 0, 0)
toggleButton.Image = "rbxassetid://3926305904"
toggleButton.ImageColor3 = Color3.new(1, 0, 0)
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
    mainFrame.BackgroundTransparency = menuVisible and 0.5 or 1
    titleLabel.Visible = menuVisible
    getLocationButton.Visible = menuVisible
    teleportButton.Visible = menuVisible and teleportButton.Visible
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
