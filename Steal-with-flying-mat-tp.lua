-- Services
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local DataStoreService = game:GetService("DataStoreService")
local locationDataStore = DataStoreService:GetDataStore("LocationDataStore")

-- Variables
local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local humanoidRootPart = character:WaitForChild("HumanoidRootPart")
local menuVisible = true

-- Load saved locations
local locations = {}
local function loadLocations()
    local success, result = pcall(function()
        return locationDataStore:GetAsync("Locations")
    end)
    if success then
        locations = result or {}
    else
        warn("Failed to load locations from data store: " .. tostring(result))
    end
end
loadLocations()

-- Create ScreenGui
local screenGui = Instance.new("ScreenGui")
screenGui.Parent = player.PlayerGui
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false

-- Create main frame
local mainFrame = Instance.new("Frame")
mainFrame.Size = UDim2.new(0.8, 0, 0.4, 0)
mainFrame.Position = UDim2.new(0.1, 0, 0.3, 0)
mainFrame.BackgroundColor3 = Color3.new(0.15, 0.15, 0.15)
mainFrame.BackgroundTransparency = 0.1
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui

-- Create title label
local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, 0, 0.2, 0)
titleLabel.Position = UDim2.new(0, 0, 0, 0)
titleLabel.Text = "Delta TP"
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 24
titleLabel.TextColor3 = Color3.new(1, 1, 1)
titleLabel.BackgroundTransparency = 1
titleLabel.Parent = mainFrame

-- Create "Best Area" button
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

-- Create "Starting Line" button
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

-- Create toggle button (outside of main frame)
local toggleButton = Instance.new("TextButton")
toggleButton.Size = UDim2.new(0.2, 0, 0.1, 0)
toggleButton.Position = UDim2.new(0.01, 0, 0.01, 0)
toggleButton.Text = "Hide"
toggleButton.Font = Enum.Font.Gotham
toggleButton.TextSize = 18
toggleButton.TextColor3 = Color3.new(1, 1, 1)
toggleButton.BackgroundColor3 = Color3.new(0.25, 0.25, 0.25)
toggleButton.BackgroundTransparency = 0.5
toggleButton.BorderSizePixel = 0
toggleButton.Parent = screenGui

-- Function to teleport character to Best Area
local function teleportToBestArea()
    if locations["Best_Area_zone"] then
        humanoidRootPart.CFrame = CFrame.new(locations["Best_Area_zone"].x, locations["Best_Area_zone"].y, locations["Best_Area_zone"].z)
        print("Teleported to Best Area.")
    else
        warn("No Best Area location saved.")
    end
end

-- Function to teleport character to Starting Line
local function teleportToStartingLine()
    if locations["Starting_Line"] then
        humanoidRootPart.CFrame = CFrame.new(locations["Starting_Line"].x, locations["Starting_Line"].y, locations["Starting_Line"].z)
        print("Teleported to Starting Line.")
    else
        warn("No Starting Line location saved.")
    end
end

-- Function to toggle menu visibility
local function toggleMenu()
    menuVisible = not menuVisible
    mainFrame.Visible = menuVisible
    toggleButton.Text = menuVisible and "Hide" or "Menu"
end

-- Connect button clicks to functions
bestAreaButton.MouseButton1Click:Connect(teleportToBestArea)
startingLineButton.MouseButton1Click:Connect(teleportToStartingLine)
toggleButton.MouseButton1Click:Connect(toggleMenu)

-- Update character and humanoidRootPart variables if character respawns
player.CharacterAdded:Connect(function(newCharacter)
    character = newCharacter
    humanoidRootPart = character:WaitForChild("HumanoidRootPart")
end)
