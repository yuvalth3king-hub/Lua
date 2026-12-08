pcall(function()
    queue_on_teleport([[loadstring(game:HttpGet("https://raw.githubusercontent.com/yuvalth3king-hub/Lua/refs/heads/main/shoko.lua"))()]])
end)

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local flying = false
local speed = 50
local connection, bodyVelocity, bodyGyro
local mobileDir = Vector3.zero   -- extra direction from mobile buttons

-- UI
local gui = Instance.new("ScreenGui")
gui.Name = "FlyController"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(280, 340)
frame.Position = UDim2.new(0.5, -140, 0.5, -170)
frame.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
frame.Active = true
frame.Parent = gui

Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 12)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 40)
title.BackgroundTransparency = 1
title.Text = "Fly Controller"
title.TextColor3 = Color3.new(1, 1, 1)
title.TextSize = 20
title.Font = Enum.Font.GothamBold
title.Parent = frame

local toggle = Instance.new("TextButton")
toggle.Size = UDim2.new(1, -30, 0, 40)
toggle.Position = UDim2.fromOffset(15, 50)
toggle.Text = "FLY: OFF"
toggle.BackgroundColor3 = Color3.fromRGB(170, 55, 55)
toggle.TextColor3 = Color3.new(1, 1, 1)
toggle.Font = Enum.Font.GothamBold
toggle.Parent = frame

local speedLabel = Instance.new("TextLabel")
speedLabel.Size = UDim2.new(1, -30, 0, 25)
speedLabel.Position = UDim2.fromOffset(15, 100)
speedLabel.BackgroundTransparency = 1
speedLabel.TextColor3 = Color3.new(1, 1, 1)
speedLabel.Text = "Speed: 50"
speedLabel.TextXAlignment = Enum.TextXAlignment.Left
speedLabel.Parent = frame

local slider = Instance.new("TextBox")
slider.Size = UDim2.new(1, -30, 0, 35)
slider.Position = UDim2.fromOffset(15, 130)
slider.Text = "50"
slider.PlaceholderText = "Speed (1-200)"
slider.BackgroundColor3 = Color3.fromRGB(55, 55, 65)
slider.TextColor3 = Color3.new(1, 1, 1)
slider.Parent = frame

-- Mobile buttons (only visible on touch devices)
local mobileBtns = {}
if UIS.TouchEnabled then
    local function mkBtn(txt, x, y)
        local b = Instance.new("TextButton")
        b.Size = UDim2.fromOffset(55, 55)
        b.Position = UDim2.fromOffset(x, y)
        b.BackgroundColor3 = Color3.fromRGB(55, 55, 65)
        b.BackgroundTransparency = 0.25
        b.TextColor3 = Color3.new(1, 1, 1)
        b.Text = txt
        b.Font = Enum.Font.GothamBold
        b.TextSize = 20
        b.Parent = frame
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
        return b
    end
    mobileBtns.Up    = mkBtn("↑", 115, 180)
    mobileBtns.Down  = mkBtn("↓", 115, 300)
    mobileBtns.Left  = mkBtn("←", 50,  240)
    mobileBtns.Right = mkBtn("→", 180, 240)
end

slider.FocusLost:Connect(function()
    local v = tonumber(slider.Text)
    if v then
        speed = math.clamp(v, 1, 200)
        slider.Text = tostring(speed)
        speedLabel.Text = "Speed: " .. speed
    else
        slider.Text = tostring(speed)
    end
end)

local function stopFlying()
    flying = false
    if connection then connection:Disconnect(); connection = nil end
    if bodyVelocity then bodyVelocity:Destroy(); bodyVelocity = nil end
    if bodyGyro then bodyGyro:Destroy(); bodyGyro = nil end
    local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if hum then hum.PlatformStand = false end
    toggle.Text = "FLY: OFF"
    toggle.BackgroundColor3 = Color3.fromRGB(170, 55, 55)
end

local function startFlying()
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not root or not humanoid then return end

    flying = true
    humanoid.PlatformStand = true

    bodyVelocity = Instance.new("BodyVelocity")
    bodyVelocity.MaxForce = Vector3.new(1e6, 1e6, 1e6)
    bodyVelocity.Velocity = Vector3.zero
    bodyVelocity.Parent = root

    bodyGyro = Instance.new("BodyGyro")
    bodyGyro.MaxTorque = Vector3.new(1e6, 1e6, 1e6)
    bodyGyro.P = 10000
    bodyGyro.CFrame = root.CFrame
    bodyGyro.Parent = root

    toggle.Text = "FLY: ON"
    toggle.BackgroundColor3 = Color3.fromRGB(55, 160, 85)

    connection = RunService.Heartbeat:Connect(function()
        if not flying or not root.Parent then stopFlying(); return end

        local camera = workspace.CurrentCamera
        local direction = Vector3.zero

        -- Keyboard
        if UIS:IsKeyDown(Enum.KeyCode.W) then direction += camera.CFrame.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.S) then direction -= camera.CFrame.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.A) then direction -= camera.CFrame.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.D) then direction += camera.CFrame.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.Space) then direction += Vector3.new(0, 1, 0) end
        if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then direction -= Vector3.new(0, 1, 0) end

        -- Mobile buttons (world-relative to camera)
        if mobileDir.Magnitude > 0 then
            local camLook = camera.CFrame.LookVector
            local camRight = camera.CFrame.RightVector
            direction += camLook * mobileDir.Z
            direction += camRight * mobileDir.X
            direction += Vector3.new(0, 1, 0) * mobileDir.Y
        end

        if direction.Magnitude > 0 then direction = direction.Unit end
        bodyVelocity.Velocity = direction * speed
        bodyGyro.CFrame = camera.CFrame
    end)
end

toggle.MouseButton1Click:Connect(function()
    if flying then stopFlying() else startFlying() end
end)

-- Mobile button binding
if UIS.TouchEnabled then
    local function bind(btn, vec)
        btn.MouseButton1Down:Connect(function() mobileDir += vec end)
        btn.MouseButton1Up:Connect(function() mobileDir -= vec end)
        btn.MouseLeave:Connect(function() mobileDir -= vec end)
    end
    bind(mobileBtns.Up,    Vector3.new(0, 0, 1))
    bind(mobileBtns.Down,  Vector3.new(0, 0, -1))
    bind(mobileBtns.Left,  Vector3.new(-1, 0, 0))
    bind(mobileBtns.Right, Vector3.new(1, 0, 0))
end

player.CharacterAdded:Connect(stopFlying)

-- Drag
local dragging, dragStart, startPos = false, nil, nil
title.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = frame.Position
    end
end)
UIS.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then
        local d = input.Position - dragStart
        frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                                   startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)
UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)
