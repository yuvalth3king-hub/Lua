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

-- ... (rest of the code remains the same)

autoBtn.MouseButton1Click:Connect(function()
    autoStealEnabled = not autoStealEnabled
    if autoStealEnabled then
        autoBtn.Text = "Auto Steal: ON"
        spawn(function()
            while autoStealEnabled do
                local stealEvent = ReplicatedStorage:FindFirstChild("StealEgg")
                if stealEvent then
                    stealEvent:FireServer()
                else
                    warn("StealEgg event not found")
                end
                wait(1) -- adjust the wait time as needed
            end
        end)
    else
        autoBtn.Text = "Auto Steal: OFF"
    end
end)
