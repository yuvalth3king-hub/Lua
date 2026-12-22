-- === Services ===
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer

-- === Locations ===
local locations = {
    ["Best Area"]    = Vector3.new(41.85, 59.88, 3238.38),
    ["Starting Line"] = Vector3.new(-1.42, 59.88, -672.66),
    -- add more zones here: ["Zone Name"] = Vector3.new(x, y, z),
}

-- === State ===
local autoStealEnabled = false

-- === Helpers ===
local function teleportTo(pos)
    local char = player.Character
    if char and char:FindFirstChild("HumanoidRootPart") then
        char.HumanoidRootPart.CFrame = CFrame.new(pos)
    end
end

-- === Main GUI ===
local gui = Instance.new("ScreenGui")
gui.Name = "EggCheatUI"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

-- === Main Frame ===
local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.new(0, 260, 0, 340)
main.Position = UDim2.new(0.5, -130, 0.5, -170)
main.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
main.BorderSizePixel = 0
main.Active = true
main.Draggable = true
main.Parent = gui

local mainCorner = Instance.new("UICorner")
mainCorner.CornerRadius = UDim.new(0, 10)
mainCorner.Parent = main

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = Color3.fromRGB(60, 60, 70)
mainStroke.Thickness = 1
mainStroke.Parent = main

-- === Title Bar ===
local titleBar = Instance.new("Frame")
titleBar.Name = "TitleBar"
titleBar.Size = UDim2.new(1, 0, 0, 36)
titleBar.BackgroundColor3 = Color3.fromRGB(35, 35, 42)
titleBar.BorderSizePixel = 0
titleBar.Parent = main

local titleCorner = Instance.new("UICorner")
titleCorner.CornerRadius = UDim.new(0, 10)
titleCorner.Parent = titleBar

-- hide bottom rounded corners of title bar
local titleFix = Instance.new("Frame")
titleFix.Size = UDim2.new(1, 0, 0, 12)
titleFix.Position = UDim2.new(0, 0, 1, -12)
titleFix.BackgroundColor3 = Color3.fromRGB(35, 35, 42)
titleFix.BorderSizePixel = 0
titleFix.Parent = titleBar

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -40, 1, 0)
title.Position = UDim2.new(0, 12, 0, 0)
title.BackgroundTransparency = 1
title.Text = "🥚 Egg Cheat"
title.TextColor3 = Color3.fromRGB(240, 240, 245)
title.Font = Enum.Font.GothamBold
title.TextSize = 15
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = titleBar

-- === Close Button ===
local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 24, 0, 24)
closeBtn.Position = UDim2.new(1, -32, 0, 6)
closeBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
closeBtn.Text = "✕"
closeBtn.TextColor3 = Color3.fromRGB(240, 240, 245)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 14
closeBtn.AutoButtonColor = true
closeBtn.Parent = titleBar

local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0, 6)
closeCorner.Parent = closeBtn

closeBtn.MouseButton1Click:Connect(function()
    gui:Destroy()
end)

-- === Section Label: Zones ===
local zoneLabel = Instance.new("TextLabel")
zoneLabel.Size = UDim2.new(1, -20, 0, 20)
zoneLabel.Position = UDim2.new(0, 12, 0, 46)
zoneLabel.BackgroundTransparency = 1
zoneLabel.Text = "ZONES"
zoneLabel.TextColor3 = Color3.fromRGB(140, 140, 155)
zoneLabel.Font = Enum.Font.GothamBold
zoneLabel.TextSize = 11
zoneLabel.TextXAlignment = Enum.TextXAlignment.Left
zoneLabel.Parent = main

-- === Scrolling Frame for zones ===
local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, -20, 0, 150)
scroll.Position = UDim2.new(0, 10, 0, 68)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 4
scroll.ScrollBarImageColor3 = Color3.fromRGB(80, 80, 95)
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.Parent = main

local scrollLayout = Instance.new("UIListLayout")
scrollLayout.Padding = UDim.new(0, 6)
scrollLayout.SortOrder = Enum.SortOrder.LayoutOrder
scrollLayout.Parent = scroll

-- === Zone Button Factory ===
local function makeZoneButton(name, pos, order)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -8, 0, 34)
    btn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
    btn.Text = name
    btn.TextColor3 = Color3.fromRGB(230, 230, 240)
    btn.Font = Enum.Font.Gotham
    btn.TextSize = 14
    btn.AutoButtonColor = false
    btn.LayoutOrder = order
    btn.Parent = scroll

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = btn

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(70, 70, 85)
    stroke.Thickness = 1
    stroke.Parent = btn

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), {
            BackgroundColor3 = Color3.fromRGB(60, 60, 75)
        }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), {
            BackgroundColor3 = Color3.fromRGB(45, 45, 55)
        }):Play()
    end)

    btn.MouseButton1Click:Connect(function()
        teleportTo(pos)
    end)

    return btn
end

-- build zone buttons
local order = 1
for name, pos in pairs(locations) do
    makeZoneButton(name, pos, order)
    order += 1
end

-- === Auto Steal Section ===
local autoLabel = Instance.new("TextLabel")
autoLabel.Size = UDim2.new(1, -20, 0, 20)
autoLabel.Position = UDim2.new(0, 12, 0, 228)
autoLabel.BackgroundTransparency = 1
autoLabel.Text = "AUTOMATION"
autoLabel.TextColor3 = Color3.fromRGB(140, 140, 155)
autoLabel.Font = Enum.Font.GothamBold
autoLabel.TextSize = 11
autoLabel.TextXAlignment = Enum.TextXAlignment.Left
autoLabel.Parent = main

local autoBtn = Instance.new("TextButton")
autoBtn.Size = UDim2.new(1, -20, 0, 38)
autoBtn.Position = UDim2.new(0, 10, 0, 250)
autoBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
autoBtn.Text = "Auto Steal: OFF"
autoBtn.TextColor3 = Color3.fromRGB(230, 230, 240)
autoBtn.Font = Enum.Font.GothamBold
autoBtn.TextSize = 14
autoBtn.AutoButtonColor = false
autoBtn.Parent = main

local autoCorner = Instance.new("UICorner")
autoCorner.CornerRadius = UDim.new(0, 8)
autoCorner.Parent = autoBtn

autoBtn.MouseButton1Click:Connect(function()
    autoStealEnabled = not autoStealEnabled
    if autoStealEnabled then
        autoBtn.Text = "Auto Steal: ON"
        spawn(function()
            while autoStealEnabled do
                -- implement auto-steal logic here
                -- for example:
                local stealEvent = ReplicatedStorage:FindFirstChild("StealEgg")
                if stealEvent then
                    stealEvent:FireServer()
                end
                wait(1) -- adjust the interval as needed
            end
        end)
    else
        autoBtn.Text = "Auto Steal: OFF"
        end
        -- === Toggle Button ===
local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.new(0, 40, 0, 40)
toggleBtn.Position = UDim2.new(0, 10, 0, 10)
toggleBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
toggleBtn.Text = "🥚"
toggleBtn.TextColor3 = Color3.fromRGB(230, 230, 240)
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = 20
toggleBtn.AutoButtonColor = false
toggleBtn.Parent = gui

local toggleCorner = Instance.new("UICorner")
toggleCorner.CornerRadius = UDim.new(0, 8)
toggleCorner.Parent = toggleBtn

local isOpen = false
toggleBtn.MouseButton1Click:Connect(function()
    isOpen = not isOpen
    main.Visible = isOpen
end)

main.Visible = false
