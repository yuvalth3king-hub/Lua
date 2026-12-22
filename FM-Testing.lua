-- === Services ===
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer

-- === State ===
local autoStealEnabled = false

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
main.BackgroundColor3 = Color3.fromRGB(35, 35, 42)
main.BorderSizePixel = 0
main.Active = true
main.Draggable = true
main.Parent = gui

-- === Auto Steal Section ===
local autoLabel = Instance.new("TextLabel")
autoLabel.Size = UDim2.new(1, -20, 0, 20)
autoLabel.Position = UDim2.new(0, 12, 0, 150)
autoLabel.BackgroundTransparency = 1
autoLabel.Text = "AUTOMATION"
autoLabel.TextColor3 = Color3.fromRGB(140, 140, 155)
autoLabel.Font = Enum.Font.GothamBold
autoLabel.TextSize = 11
autoLabel.TextXAlignment = Enum.TextXAlignment.Left
autoLabel.Parent = main

local autoBtn = Instance.new("TextButton")
autoBtn.Size = UDim2.new(1, -20, 0, 38)
autoBtn.Position = UDim2.new(0, 10, 0, 180)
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

local autoStroke = Instance.new("UIStroke")
autoStroke.Color = Color3.fromRGB(70, 70, 85)
autoStroke.Thickness = 1
autoStroke.Parent = autoBtn

autoBtn.MouseEnter:Connect(function()
    TweenService:Create(autoBtn, TweenInfo.new(0.15), {
        BackgroundColor3 = Color3.fromRGB(60, 60, 75)
    }):Play()
end)

autoBtn.MouseLeave:Connect(function()
    TweenService:Create(autoBtn, TweenInfo.new(0.15), {
        BackgroundColor3 = Color3.fromRGB(45, 45, 55)
    }):Play()
end)

autoBtn.MouseButton1Click:Connect(function()
    autoStealEnabled = not autoStealEnabled
    autoBtn.Text = "Auto Steal: " .. (autoStealEnabled and "ON" or "OFF")
end)

-- Auto Steal Logic
local function collectEggs()
    local character = player.Character
    if character then
        local humanoidRootPart = character:FindFirstChild("HumanoidRootPart")
        if humanoidRootPart then
            local eggs = game.Workspace:FindFirstChild("Eggs")
            if eggs then
                for _, egg in pairs(eggs:GetChildren()) do
                    if egg:IsA("BasePart") then
                        local distance = (humanoidRootPart.Position - egg.Position).Magnitude
                        if distance < 10 then
                            -- Simulate collecting the egg
                            ReplicatedStorage:WaitForChild("CollectEgg"):FireServer(egg)
                        end
                    end
                end
            end
        end
    end
end

while wait(0.5) do
    if autoStealEnabled then
        collectEggs()
    end
end
