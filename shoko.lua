-- Persist across teleports
pcall(function()
    queue_on_teleport([[loadstring(game:HttpGet("https://raw.githubusercontent.com/yuvalth3king-hub/Lua/refs/heads/main/shoko.lua"))()]])
end)

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local flying = false
local speed = 50
local connection, bodyVelocity, bodyGyro
local mobileDir = Vector3.zero
local menuOpen = true

-- ================= UI =================
local gui = Instance.new("ScreenGui")
gui.Name = "ModernFly"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

-- Floating toggle button (always visible)
local floatBtn = Instance.new("TextButton")
floatBtn.Size = UDim2.fromOffset(56, 56)
floatBtn.Position = UDim2.new(0, 20, 0.5, -28)
floatBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
floatBtn.Text = "✈"
floatBtn.TextColor3 = Color3.fromRGB(120, 220, 255)
floatBtn.TextSize = 28
floatBtn.Font = Enum.Font.GothamBold
floatBtn.AutoButtonColor = false
floatBtn.Parent = gui

Instance.new("UICorner", floatBtn).CornerRadius = UDim.new(1, 0)

local floatStroke = Instance.new("UIStroke", floatBtn)
floatStroke.Color = Color3.fromRGB(120, 220, 255)
floatStroke.Thickness = 1.5
floatStroke.Transparency = 0.3

-- Main panel
local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(300, 400)
panel.Position = UDim2.new(0.5, -150, 0.5, -200)
panel.BackgroundColor3 = Color3.fromRGB(25, 25, 32)
panel.BackgroundTransparency = 0.05
panel.Active = true
panel.Parent = gui

Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 16)

local panelStroke = Instance.new("UIStroke", panel)
panelStroke.Color = Color3.fromRGB(60, 60, 75)
panelStroke.Thickness = 1

-- Gradient header
local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 60)
header.BackgroundColor3 = Color3.fromRGB(35, 35, 45)
header.Parent = panel

Instance.new("UICorner", header).CornerRadius = UDim.new(0, 16)

local headerGrad = Instance.new("UIGradient")
headerGrad.Color = ColorSequence.new{
    ColorSequenceKeypoint.new(0, Color3.fromRGB(80, 120, 255)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(140, 80, 255)),
}
headerGrad.Rotation = 30
headerGrad.Parent = header

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -80, 1, 0)
title.Position = UDim2.fromOffset(20, 0)
title.BackgroundTransparency = 1
title.Text = "FLY CONTROLLER"
title.TextColor3 = Color3.new(1, 1, 1)
title.TextSize = 18
title.Font = Enum.Font.GothamBold
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = header

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(36, 36)
closeBtn.Position = UDim2.new(1, -46, 0.5, -18)
closeBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.BackgroundTransparency = 0.85
closeBtn.Text = "✕"
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.TextSize = 18
closeBtn.Font = Enum.Font.GothamBold
closeBtn.AutoButtonColor = false
closeBtn.Parent = header
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(1, 0)

-- Fly toggle
local toggle = Instance.new("TextButton")
toggle.Size = UDim2.new(1, -40, 0, 50)
toggle.Position = UDim2.fromOffset(20, 80)
toggle.BackgroundColor3 = Color3.fromRGB(50, 50, 62)
toggle.Text = "FLY: OFF"
toggle.TextColor3 = Color3.fromRGB(220, 220, 230)
toggle.Font = Enum.Font.GothamBold
toggle.TextSize = 15
toggle.AutoButtonColor = false
toggle.Parent = panel
Instance.new("UICorner", toggle).CornerRadius = UDim.new(0, 12)

local toggleStroke = Instance.new("UIStroke", toggle)
toggleStroke.Color = Color3.fromRGB(80, 80, 95)
toggleStroke.Thickness = 1

-- Speed label
local speedLabel = Instance.new("TextLabel")
speedLabel.Size = UDim2.new(1, -40, 0, 20)
speedLabel.Position = UDim2.fromOffset(20, 145)
speedLabel.BackgroundTransparency = 1
speedLabel.Text = "SPEED"
speedLabel.TextColor3 = Color3.fromRGB(160, 160, 175)
speedLabel.TextSize = 11
speedLabel.Font = Enum.Font.GothamBold
speedLabel.TextXAlignment = Enum.TextXAlignment.Left
speedLabel.Parent = panel

-- Speed value
local speedValue = Instance.new("TextLabel")
speedValue.Size = UDim2.new(1, -40, 0, 24)
speedValue.Position = UDim2.fromOffset(20, 165)
speedValue.BackgroundTransparency = 1
speedValue.Text = "50"
speedValue.TextColor3 = Color3.fromRGB(120, 220, 255)
speedValue.TextSize = 22
speedValue.Font = Enum.Font.GothamBold
speedValue.TextXAlignment = Enum.TextXAlignment.Left
speedValue.Parent = panel

-- Slider track
local track = Instance.new("Frame")
track.Size = UDim2.new(1, -40, 0, 6)
track.Position = UDim2.fromOffset(20, 200)
track.BackgroundColor3 = Color3.fromRGB(60, 60, 75)
track.Parent = panel
Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

local fill = Instance.new("Frame")
fill.Size = UDim2.new(0.25, 0, 1, 0)
fill.BackgroundColor3 = Color3.fromRGB(120, 220, 255)
fill.Parent = track
Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

local knob = Instance.new("TextButton")
knob.Size = UDim2.fromOffset(18, 18)
knob.Position = UDim2.new(0.25, -9, 0.5, -9)
knob.BackgroundColor3 = Color3.new(1, 1, 1)
knob.Text = ""
knob.AutoButtonColor = false
knob.Parent = track
Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

-- Mobile controls container
local mobileFrame = Instance.new("Frame")
mobileFrame.Size = UDim2.new(1, -40, 0, 130)
mobileFrame.Position = UDim2.fromOffset(20, 220)
mobileFrame.BackgroundTransparency = 1
mobileFrame.Parent = panel

local function mkBtn(txt, pos)
    local b = Instance.new("TextButton")
    b.Size = UDim2.fromOffset(50, 50)
    b.Position = pos
    b.BackgroundColor3 = Color3.fromRGB(50, 50, 62)
    b.Text = txt
    b.TextColor3 = Color3.fromRGB(220, 220, 230)
    b.TextSize = 20
    b.Font = Enum.Font.GothamBold
    b.AutoButtonColor = false
    b.Parent = mobileFrame
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 10)
    local s = Instance.new("UIStroke", b)
    s.Color = Color3.fromRGB(80, 80, 95)
    s.Thickness = 1
    return b
end

local btnUp    = mkBtn("↑", UDim2.fromOffset(95, 0))
local btnDown  = mkBtn("↓", UDim2.fromOffset(95, 75))
local btnLeft  = mkBtn("←", UDim2.fromOffset(30, 40))
local btnRight = mkBtn("→", UDim2.fromOffset(160, 40))

-- ================= Fly logic =================
local function stopFlying()
    flying = false
    if connection then connection:Disconnect(); connection = nil end
    if bodyVelocity then bodyVelocity:Destroy(); bodyVelocity = nil end
    if bodyGyro then bodyGyro:Destroy(); bodyGyro = nil end
    local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if hum then
        hum.PlatformStand = false
    end
    toggle.Text = "FLY: OFF"
    TweenService:Create(toggle, TweenInfo.new(0.2),
        {BackgroundColor3 = Color3.fromRGB(50, 50, 62)}):Play()
    TweenService:Create(toggleStroke, TweenInfo.new(0.2),
        {Color = Color3.fromRGB(80, 80, 95)}):Play()
end

local function startFlying()
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not root or not humanoid then return end

    flying = true
    -- IMPORTANT: set velocity zero FIRST so it doesn't shoot up
    root.AssemblyLinearVelocity = Vector3.zero
    humanoid.PlatformStand = true

    bodyVelocity = Instance.new("BodyVelocity")
    bodyVelocity.MaxForce = Vector3.new(1e6, 1e6, 1e6)
    bodyVelocity.Velocity = Vector3.zero
    bodyVelocity.P = 1250
    bodyVelocity.Parent = root

    bodyGyro = Instance.new("BodyGyro")
    bodyGyro.MaxTorque = Vector3.new(1e6, 1e6, 1e6)
    bodyGyro.P = 10000
    bodyGyro.D = 500
    bodyGyro.CFrame = root.CFrame
    bodyGyro.Parent = root

    toggle.Text = "FLY: ON"
    TweenService:Create(toggle, TweenInfo.new(0.2),
        {BackgroundColor3 = Color3.fromRGB(45, 160, 90)}):Play()
    TweenService:Create(toggleStroke, TweenInfo.new(0.2),
        {Color = Color3.fromRGB(70, 220, 130)}):Play()

    connection = RunService.Heartbeat:Connect(function()
        if not flying or not root.Parent then stopFlying(); return end

        local camera = workspace.CurrentCamera
        local direction = Vector3.zero

        if UIS:IsKeyDown(Enum.KeyCode.W) then direction += camera.CFrame.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.S) then direction -= camera.CFrame.LookVector end
        if UIS:IsKeyDown(Enum.KeyCode.A) then direction -= camera.CFrame.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.D) then direction += camera.CFrame.RightVector end
        if UIS:IsKeyDown(Enum.KeyCode.Space) then direction += Vector3.new(0, 1, 0) end
        if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then direction -= Vector3.new(0, 1, 0) end

        if mobileDir.Magnitude > 0 then
            direction += camera.CFrame.LookVector * mobileDir.Z
            direction += camera.CFrame.RightVector * mobileDir.X
            direction += Vector3.new(0, 1, 0) * mobileDir.Y
        end

        -- KEY FIX: zero out if no input (prevents drifting up)
        if direction.Magnitude > 0 then
            direction = direction.Unit
        else
            direction = Vector3.zero
        end

        bodyVelocity.Velocity = direction * speed
        bodyGyro.CFrame = camera.CFrame
    end)
end

toggle.MouseButton1Click:Connect(function()
    if flying then stopFlying() else startFlying() end
end)

-- ================= Speed slider =================
local function setSpeed(v)
    speed = math.clamp(v, 1, 200)
    speedValue.Text = tostring(speed)
    local pct = (speed - 1) / 199
    TweenService:Create(fill, TweenInfo.new(0.15),
        {Size = UDim2.new(pct, 0, 1, 0)}):Play()
    TweenService:Create(knob, TweenInfo.new(0.15),
        {Position = UDim2.new(pct, -9, 0.5, -9)}):Play()
end

local draggingSlider = false
local function updateSlider(input)
    local rel = (input.Position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X
    setSpeed(math.floor(rel * 199 + 1))
end

knob.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        draggingSlider = true
    end
end)

UIS.InputChanged:Connect(function(input)
    if draggingSlider and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then
        updateSlider(input)
    end
end)

UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        draggingSlider = false
    end
end)

-- ================= Mobile buttons =================
local function bindHold(btn, vec)
    btn.MouseButton1Down:Connect(function()
        mobileDir += vec
        btn.BackgroundColor3 = Color3.fromRGB(120, 220, 255)
        btn.TextColor3 = Color3.fromRGB(20, 20, 25)
    end)
    btn.MouseButton1Up:Connect(function()
        mobileDir -= vec
        btn.BackgroundColor3 = Color3.fromRGB(50, 50, 62)
        btn.TextColor3 = Color3.fromRGB(220, 220, 230)
    end)
    btn.MouseLeave:Connect(function()
        mobileDir -= vec
        btn.BackgroundColor3 = Color3.fromRGB(50, 50, 62)
        btn.TextColor3 = Color3.fromRGB(220, 220, 230)
    end)
end

bindHold(btnUp,    Vector3.new(0, 0, 1))
bindHold(btnDown,  Vector3.new(0, 0, -1))
bindHold(btnLeft,  Vector3.new(-1, 0, 0))
bindHold(btnRight, Vector3.new(1, 0, 0))

-- ================= Menu open/close =================
local function openMenu()
    menuOpen = true
    panel.Visible = true
    panel.Size = UDim2.fromOffset(0, 0)
    panel.Position = UDim2.new(0.5, 0, 0.5, 0)
    TweenService:Create(panel, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
        Size = UDim2.fromOffset(300, 400),
        Position = UDim2.new(0.5, -150, 0.5, -200),
    }):Play()
end

local function closeMenu()
    menuOpen = false
    TweenService:Create(panel, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
        Size = UDim2.fromOffset(0, 0),
        Position = UDim2.new(0.5, 0, 0.5, 0),
    }):Play()
    task.delay(0.2, function()
        if not menuOpen then panel.Visible = false end
    end)
end

floatBtn.MouseButton1Click:Connect(function()
    if menuOpen then closeMenu() else openMenu() end
end)

closeBtn.MouseButton1Click:Connect(closeMenu)

-- ================= Character reset =================
player.CharacterAdded:Connect(stopFlying)

-- ================= Dragging =================
local dragging, dragStart, startPos = false, nil, nil
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = panel.Position
    end
end)
UIS.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then
        local d = input.Position - dragStart
        panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                                   startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)
UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)
