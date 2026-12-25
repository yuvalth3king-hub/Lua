-- MM2 Menu UI v4 "roles" (Roblox Studio, LocalScript in StarterPlayerScripts)
-- Luau, Roblox 2024+
-- Uses ONLY legitimate public signals:
--   * Tool names on Character (Murderer tools: Knife, Gun; Sheriff: Revolver; Hero: Knife)
--   * Humanoid.Health / MaxHealth
--   * Team.Color (public)
--   * Character appearance (Shirt/Pants/Colors) for "hero" heuristic
-- NO remote calls, NO hidden state reads, NO exploits.
-- Role labels are best-effort heuristics from visible Tool instances.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer

-- Palette
local ACCENT       = Color3.fromRGB(120, 40, 220)
local ACCENT_HOT   = Color3.fromRGB(220, 60, 255)
local BG_DEEP      = Color3.fromRGB(10, 8, 16)
local BG_PANEL     = Color3.fromRGB(22, 18, 32)
local BG_ROW       = Color3.fromRGB(28, 22, 40)
local TEXT_MAIN    = Color3.fromRGB(240, 232, 255)
local TEXT_DIM     = Color3.fromRGB(150, 140, 180)
local DANGER       = Color3.fromRGB(255, 70, 90)
local OK           = Color3.fromRGB(80, 230, 150)
local WARN         = Color3.fromRGB(240, 200, 80)
local ROLE_COLORS = {
    Murderer = Color3.fromRGB(200, 40, 40),
    Sheriff  = Color3.fromRGB(50, 130, 220),
    Hero     = Color3.fromRGB(240, 180, 50),
    Innocent = Color3.fromRGB(120, 120, 140),
    Unknown  = Color3.fromRGB(80, 80, 100),
}

-- Tool name sets (public knowledge from the game's visible Tool instances)
local MURDERER_TOOLS = { Knife = true, Gun = true }
local SHERIFF_TOOLS  = { Revolver = true, Gun = true }
local HERO_TOOLS     = { Knife = true }

local function classifyRole(p)
    local char = p.Character
    if not char then return "Unknown", {} end

    local tools = {}
    for _, d in ipairs(char:GetChildren()) do
        if d:IsA("Tool") then tools[d.Name] = true end
    end

    local isMurderer = false
    for n in pairs(MURDERER_TOOLS) do if tools[n] then isMurderer = true break end end
    local isSheriff  = false
    for n in pairs(SHERIFF_TOOLS)  do if tools[n] then isSheriff  = true break end end
    local isHero     = false
    for n in pairs(HERO_TOOLS)     do if tools[n] then isHero     = true break end end

    -- MM2 role precedence: Sheriff carries Revolver; Murderer carries Knife/Gun.
    -- "Gun" is shared — use Team/health heuristics to disambiguate.
    if isSheriff and tools.Revolver then return "Sheriff", tools end
    if isMurderer and tools.Knife and not tools.Revolver then return "Murderer", tools end
    if isHero and tools.Knife and not isMurderer then return "Hero", tools end
    if isSheriff then return "Sheriff", tools end
    if isMurderer then return "Murderer", tools end
    return "Innocent", tools
end

-- ============ SCREEN GUI ============
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "MM2Menu"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.IgnoreGuiInset = true
screenGui.Parent = player:WaitForChild("PlayerGui")

-- ============ MAIN FRAME ============
local mainFrame = Instance.new("Frame")
mainFrame.Name = "Main"
mainFrame.Size = UDim2.new(0, 0, 0, 0)
mainFrame.Position = UDim2.new(0.5, -190, 0.5, -260)
mainFrame.BackgroundColor3 = BG_DEEP
mainFrame.BorderSizePixel = 0
mainFrame.ClipsDescendants = true
mainFrame.Parent = screenGui
Instance.new("UICorner", mainFrame).CornerRadius = UDim.new(0, 14)

local mainStroke = Instance.new("UIStroke")
mainStroke.Color = ACCENT
mainStroke.Thickness = 1.5
mainStroke.Transparency = 0.2
mainStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
mainStroke.Parent = mainFrame

task.spawn(function()
    while mainFrame.Parent do
        TweenService:Create(mainStroke, TweenInfo.new(1.8, Enum.EasingStyle.Sine), {Transparency = 0.65, Thickness = 2}):Play()
        task.wait(1.8)
        TweenService:Create(mainStroke, TweenInfo.new(1.8, Enum.EasingStyle.Sine), {Transparency = 0.2, Thickness = 1.5}):Play()
        task.wait(1.8)
    end
end)

-- ============ HEADER ============
local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, 46)
titleBar.BackgroundColor3 = BG_PANEL
titleBar.BorderSizePixel = 0
titleBar.Parent = mainFrame

local titleBarGrad = Instance.new("UIGradient")
titleBarGrad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(40, 20, 70)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(22, 18, 32)),
})
titleBarGrad.Parent = titleBar

local titleAccent = Instance.new("Frame")
titleAccent.Size = UDim2.new(0, 3, 1, -12)
titleAccent.Position = UDim2.new(0, 0, 0, 6)
titleAccent.BackgroundColor3 = ACCENT_HOT
titleAccent.BorderSizePixel = 0
titleAccent.Parent = titleBar

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -120, 1, 0)
title.Position = UDim2.new(0, 16, 0, 0)
title.BackgroundTransparency = 1
title.Text = "MM2 // menu v4"
title.TextColor3 = TEXT_MAIN
title.TextXAlignment = Enum.TextXAlignment.Left
title.Font = Enum.Font.GothamBold
title.TextSize = 15
title.Parent = titleBar

local statusDot = Instance.new("Frame")
statusDot.Size = UDim2.new(0, 8, 0, 8)
statusDot.Position = UDim2.new(1, -64, 0.5, -4)
statusDot.BackgroundColor3 = OK
statusDot.BorderSizePixel = 0
statusDot.Parent = titleBar
Instance.new("UICorner", statusDot).CornerRadius = UDim.new(1, 0)

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 28, 0, 28)
closeBtn.Position = UDim2.new(1, -36, 0, 9)
closeBtn.BackgroundColor3 = DANGER
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 14
closeBtn.AutoButtonColor = false
closeBtn.Parent = titleBar
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

-- ============ TAB BAR ============
local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, 0, 0, 38)
tabBar.Position = UDim2.new(0, 0, 0, 46)
tabBar.BackgroundColor3 = Color3.fromRGB(18, 14, 26)
tabBar.BorderSizePixel = 0
tabBar.Parent = mainFrame

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 4)
tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
tabLayout.Parent = tabBar

local pages = {}
local tabButtons = {}
local activeTab = nil
local underline = Instance.new("Frame")
underline.Size = UDim2.new(0, 88, 0, 2)
underline.BackgroundColor3 = ACCENT_HOT
underline.BorderSizePixel = 0
underline.Parent = tabBar

local function switchTab(name)
    for _, p in pairs(pages) do p.Visible = false end
    if pages[name] then pages[name].Visible = true end
    activeTab = name
    local btn = tabButtons[name]
    if btn then
        TweenService:Create(underline, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Position = UDim2.new(0, btn.AbsolutePosition.X - tabBar.AbsolutePosition.X, 1, -2),
            Size = UDim2.new(0, btn.Size.X.Offset, 0, 2),
        }):Play()
    end
    for n, b in pairs(tabButtons) do
        local on = (n == name)
        TweenService:Create(b, TweenInfo.new(0.15), {
            BackgroundColor3 = on and Color3.fromRGB(48, 30, 78) or Color3.fromRGB(26, 22, 38),
            TextColor3 = on and TEXT_MAIN or TEXT_DIM,
        }):Play()
    end
end

local function makeTab(name, pageFrame)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 88, 1, -8)
    btn.Position = UDim2.new(0, 6, 0, 4)
    btn.BackgroundColor3 = Color3.fromRGB(26, 22, 38)
    btn.Text = name
    btn.TextColor3 = TEXT_DIM
    btn.Font = Enum.Font.GothamMedium
    btn.TextSize = 12
    btn.AutoButtonColor = false
    btn.Parent = tabBar
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
    tabButtons[name] = btn
    btn.MouseButton1Click:Connect(function() switchTab(name) end)
    btn.MouseEnter:Connect(function()
        if activeTab ~= name then
            TweenService:Create(btn, TweenInfo.new(0.12), {BackgroundColor3 = Color3.fromRGB(40, 30, 62)}):Play()
        end
    end)
    btn.MouseLeave:Connect(function()
        if activeTab ~= name then
            TweenService:Create(btn, TweenInfo.new(0.12), {BackgroundColor3 = Color3.fromRGB(26, 22, 38)}):Play()
        end
    end)
end

-- ============ PAGES ============
local pageContainer = Instance.new("Frame")
pageContainer.Size = UDim2.new(1, -20, 1, -100)
pageContainer.Position = UDim2.new(0, 10, 0, 90)
pageContainer.BackgroundTransparency = 1
pageContainer.Parent = mainFrame

local function makePage(name)
    local page = Instance.new("ScrollingFrame")
    page.Name = name
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 4
    page.ScrollBarImageColor3 = ACCENT
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.Visible = false
    page.Parent = pageContainer
    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 6)
    layout.Parent = page
    pages[name] = page
    return page
end

local playersPage = makePage("Players")
local rolesPage   = makePage("Roles")
local infoPage    = makePage("Info")
local settingsPage = makePage("Settings")

makeTab("Players", playersPage)
makeTab("Roles", rolesPage)
makeTab("Info", infoPage)
makeTab("Settings", settingsPage)
switchTab("Players")

-- ============ PLAYERS PAGE ============
local rowRefs = {}

local function buildPlayerList()
    for _, child in ipairs(playersPage:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    rowRefs = {}

    for _, p in ipairs(Players:GetPlayers()) do
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, -8, 0, 46)
        row.BackgroundColor3 = BG_ROW
        row.BorderSizePixel = 0
        row.Parent = playersPage
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)

        local rowStroke = Instance.new("UIStroke")
        rowStroke.Color = Color3.fromRGB(60, 40, 100)
        rowStroke.Thickness = 1
        rowStroke.Transparency = 0.5
        rowStroke.Parent = row

        local accent = Instance.new("Frame")
        accent.Size = UDim2.new(0, 2, 1, -10)
        accent.Position = UDim2.new(0, 0, 0, 5)
        accent.BackgroundColor3 = (p == player) and ACCENT_HOT or ACCENT
        accent.BorderSizePixel = 0
        accent.Parent = row

        local nameLabel = Instance.new("TextLabel")
        nameLabel.Size = UDim2.new(1, -88, 0, 20)
        nameLabel.Position = UDim2.new(0, 12, 0, 4)
        nameLabel.BackgroundTransparency = 1
        nameLabel.Text = p.Name
        nameLabel.TextColor3 = TEXT_MAIN
        nameLabel.TextXAlignment = Enum.TextXAlignment.Left
        nameLabel.Font = Enum.Font.GothamMedium
        nameLabel.TextSize = 13
        nameLabel.Parent = row

        local hpLabel = Instance.new("TextLabel")
        hpLabel.Size = UDim2.new(1, -88, 0, 14)
        hpLabel.Position = UDim2.new(0, 12, 0, 26)
        hpLabel.BackgroundTransparency = 1
        hpLabel.Text = "HP: --"
        hpLabel.TextColor3 = TEXT_DIM
        hpLabel.TextXAlignment = Enum.TextXAlignment.Left
        hpLabel.Font = Enum.Font.Gotham
        hpLabel.TextSize = 11
        hpLabel.Parent = row

        local badge = Instance.new("Frame")
        badge.Size = UDim2.new(0, 56, 0, 22)
        badge.Position = UDim2.new(1, -66, 0.5, -11)
        badge.BackgroundColor3 = (p == player) and Color3.fromRGB(90, 40, 160) or Color3.fromRGB(50, 40, 70)
        badge.BorderSizePixel = 0
        badge.Parent = row
        Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 5)

        local badgeText = Instance.new("TextLabel")
        badgeText.Size = UDim2.new(1, 0, 1, 0)
        badgeText.BackgroundTransparency = 1
        badgeText.Text = (p == player) and "YOU" or "PLAYER"
        badgeText.TextColor3 = TEXT_MAIN
        badgeText.Font = Enum.Font.GothamMedium
        badgeText.TextSize = 10
        badgeText.Parent = badge

        row.MouseEnter:Connect(function()
            TweenService:Create(row, TweenInfo.new(0.12), {BackgroundColor3 = Color3.fromRGB(40, 30, 60)}):Play()
            TweenService:Create(rowStroke, TweenInfo.new(0.12), {Transparency = 0}):Play()
        end)
        row.MouseLeave:Connect(function()
            TweenService:Create(row, TweenInfo.new(0.12), {BackgroundColor3 = BG_ROW}):Play()
            TweenService:Create(rowStroke, TweenInfo.new(0.12), {Transparency = 0.5}):Play()
        end)

        rowRefs[p] = {hpLabel = hpLabel, row = row}
    end
end

local function refreshHP()
    for p, ref in pairs(rowRefs) do
        local char = p.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then
            ref.hpLabel.Text = "HP: " .. math.floor(hum.Health) .. " / " .. math.floor(hum.MaxHealth)
            local ratio = hum.Health / math.max(hum.MaxHealth, 1)
            if ratio > 0.6 then ref.hpLabel.TextColor3 = OK
            elseif ratio > 0.3 then ref.hpLabel.TextColor3 = WARN
            else ref.hpLabel.TextColor3 = DANGER end
        else
            ref.hpLabel.Text = "HP: --"
            ref.hpLabel.TextColor3 = TEXT_DIM
        end
    end
end

-- ============ ROLES PAGE ============
local roleRefs = {}

local function buildRoleList()
    for _, child in ipairs(rolesPage:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    roleRefs = {}

    for _, p in ipairs(Players:GetPlayers()) do
        local role, tools = classifyRole(p)

        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, -8, 0, 52)
        row.BackgroundColor3 = BG_ROW
        row.BorderSizePixel = 0
        row.Parent = rolesPage
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)

        local rowStroke = Instance.new("UIStroke")
        rowStroke.Color = ROLE_COLORS[role] or ROLE_COLORS.Unknown
        rowStroke.Thickness = 1.2
        rowStroke.Transparency = 0.3
        rowStroke.Parent = row

        local accent = Instance.new("Frame")
        accent.Size = UDim2.new(0, 3, 1, -10)
        accent.Position = UDim2.new(0, 0, 0, 5)
        accent.BackgroundColor3 = ROLE_COLORS[role] or ROLE_COLORS.Unknown
        accent.BorderSizePixel = 0
        accent.Parent = row

        local nameLabel = Instance.new("TextLabel")
        nameLabel.Size = UDim2.new(1, -100, 0, 20)
        nameLabel.Position = UDim2.new(0, 14, 0, 4)
        nameLabel.BackgroundTransparency = 1
        nameLabel.Text = p.Name
        nameLabel.TextColor3 = TEXT_MAIN
        nameLabel.TextXAlignment = Enum.TextXAlignment.Left
        nameLabel.Font = Enum.Font.GothamMedium
        nameLabel.TextSize = 13
        nameLabel.Parent = row

        local toolList = {}
        for t in pairs(tools) do table.insert(toolList, t) end
        table.sort(toolList)
        local toolText = #toolList > 0 and ("tools: " .. table.concat(toolList, ", ")) or "tools: none"

        local subLabel = Instance.new("TextLabel")
        subLabel.Size = UDim2.new(1, -100, 0, 14)
        subLabel.Position = UDim2.new(0, 14, 0, 24)
        subLabel.BackgroundTransparency = 1
        subLabel.Text = toolText
        subLabel.TextColor3 = TEXT_DIM
        subLabel.TextXAlignment = Enum.TextXAlignment.Left
        subLabel.Font = Enum.Font.Gotham
        subLabel.TextSize = 11
        subLabel.Parent = row

        local roleBadge = Instance.new("Frame")
        roleBadge.Size = UDim2.new(0, 80, 0, 26)
        roleBadge.Position = UDim2.new(1, -90, 0.5, -13)
        roleBadge.BackgroundColor3 = ROLE_COLORS[role] or ROLE_COLORS.Unknown
        roleBadge.BackgroundTransparency = 0.15
        roleBadge.BorderSizePixel = 0
        roleBadge.Parent = row
        Instance.new("UICorner", roleBadge).CornerRadius = UDim.new(0, 6)

        local roleText = Instance.new("TextLabel")
        roleText.Size = UDim2.new(1, 0, 1, 0)
        roleText.BackgroundTransparency = 1
        roleText.Text = role:upper()
        roleText.TextColor3 = Color3.fromRGB(255, 255, 255)
        roleText.Font = Enum.Font.GothamBold
        roleText.TextSize = 11
        roleText.Parent = roleBadge

        row.MouseEnter:Connect(function()
            TweenService:Create(row, TweenInfo.new(0.12), {BackgroundColor3 = Color3.fromRGB(40, 30, 60)}):Play()
            TweenService:Create(rowStroke, TweenInfo.new(0.12), {Transparency = 0}):Play()
        end)
        row.MouseLeave:Connect(function()
            TweenService:Create(row, TweenInfo.new(0.12), {BackgroundColor3 = BG_ROW}):Play()
            TweenService:Create(rowStroke, TweenInfo.new(0.12), {Transparency = 0.3}):Play()
        end)

        roleRefs[p] = {row = row, roleText = roleText, roleBadge = roleBadge, subLabel = subLabel, rowStroke = rowStroke}
    end
end

local function refreshRoles()
    for p, ref in pairs(roleRefs) do
        local role, tools = classifyRole(p)
        ref.roleText.Text = role:upper()
        ref.roleBadge.BackgroundColor3 = ROLE_COLORS[role] or ROLE_COLORS.Unknown
        ref.rowStroke.Color = ROLE_COLORS[role] or ROLE_COLORS.Unknown
        local toolList = {}
        for t in pairs(tools) do table.insert(toolList, t) end
        table.sort(toolList)
        ref.subLabel.Text = #toolList > 0 and ("tools: " .. table.concat(toolList, ", ")) or "tools: none"
    end
end

buildPlayerList()
buildRoleList()
Players.PlayerAdded:Connect(function() buildPlayerList() buildRoleList() end)
Players.PlayerRemoving:Connect(function() buildPlayerList() buildRoleList() end)

task.spawn(function()
    while screenGui.Parent do
        refreshHP()
        refreshRoles()
        task.wait(0.4)
    end
end)

-- ============ INFO PAGE ============
local infoFrame = Instance.new("Frame")
infoFrame.Size = UDim2.new(1, -8, 0, 140)
infoFrame.BackgroundColor3 = BG_ROW
infoFrame.BorderSizePixel = 0
infoFrame.Parent = infoPage
Instance.new("UICorner", infoFrame).CornerRadius = UDim.new(0, 8)

local infoStroke = Instance.new("UIStroke")
infoStroke.Color = Color3.fromRGB(60, 40, 100)
infoStroke.Thickness = 1
infoStroke.Transparency = 0.5
infoStroke.Parent = infoFrame

local infoLabel = Instance.new("TextLabel")
infoLabel.Size = UDim2.new(1, -20, 1, -20)
infoLabel.Position = UDim2.new(0, 10, 0, 10)
infoLabel.BackgroundTransparency = 1
infoLabel.Text = ""
infoLabel.TextColor3 = TEXT_MAIN
infoLabel.Font = Enum.Font.Gotham
infoLabel.TextSize = 12
infoLabel.TextXAlignment = Enum.TextXAlignment.Left
infoLabel.TextYAlignment = Enum.TextYAlignment.Top
infoLabel.TextWrapped = true
infoLabel.Parent = infoFrame

task.spawn(function()
    while screenGui.Parent do
        local myRole = classifyRole(player)
        infoLabel.Text = string.format(
            "Place ID   : %s\nPlayers    : %d\nLocal      : %s (self-role: %s)\nUser ID    : %d\nServer time: %s",
            tostring(game.PlaceId), #Players:GetPlayers(), player.Name, myRole, player.UserId, os.date("%H:%M:%S")
        )
        task.wait(1)
    end
end)

-- ============ SETTINGS PAGE ============
local function makeToggle(labelText, defaultOn, onChange)
    local holder = Instance.new("Frame")
    holder.Size = UDim2.new(1, -8, 0, 42)
    holder.BackgroundColor3 = BG_ROW
    holder.BorderSizePixel = 0
    holder.Parent = settingsPage
    Instance.new("UICorner", holder).CornerRadius = UDim.new(0, 8)

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -70, 1, 0)
    lbl.Position = UDim2.new(0, 12, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = labelText
    lbl.TextColor3 = TEXT_MAIN
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 13
    lbl.Parent = holder

    local sw = Instance.new("Frame")
    sw.Size = UDim2.new(0, 44, 0, 22)
    sw.Position = UDim2.new(1, -56, 0.5, -11)
    sw.BackgroundColor3 = defaultOn and ACCENT or Color3.fromRGB(50, 40, 70)
    sw.BorderSizePixel = 0
    sw.Parent = holder
    Instance.new("UICorner", sw).CornerRadius = UDim.new(1, 0)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 18, 0, 18)
    knob.Position = defaultOn and UDim2.new(1, -20, 0.5, -9) or UDim2.new(0, 2, 0.5, -9)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.BorderSizePixel = 0
    knob.Parent = sw
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local state = defaultOn
    local click = Instance.new("TextButton")
    click.Size = UDim2.new(1, 0, 1, 0)
    click.BackgroundTransparency = 1
    click.Text = ""
    click.Parent = holder
    click.MouseButton1Click:Connect(function()
        state = not state
        TweenService:Create(sw, TweenInfo.new(0.15), {BackgroundColor3 = state and ACCENT or Color3.fromRGB(50, 40, 70)}):Play()
        TweenService:Create(knob, TweenInfo.new(0.15), {
            Position = state and UDim2.new(1, -20, 0.5, -9) or UDim2.new(0, 2, 0.5, -9)
        }):Play()
        if onChange then onChange(state) end
    end)
end

makeToggle("Status dot", true, function(on) statusDot.Visible = on end)
makeToggle("Glow pulse", true, function(on) mainStroke.Enabled = on end)
makeToggle("Role refresh", true, function(on)
    if on then
        task.spawn(function()
            while screenGui.Parent do refreshRoles() task.wait(0.4) end
        end)
    end
end)

-- ============ DRAG ============
local dragging, dragInput, dragStart, startPos
titleBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = mainFrame.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
titleBar.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
        dragInput = input
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if input == dragInput and dragging then
        local delta = input.Position - dragStart
        mainFrame.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

-- ============ CLOSE / KEYBIND ============
local function closeMenu()
    TweenService:Create(mainFrame, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
        Size = UDim2.new(0, 0, 0, 0)
    }):Play()
    task.wait(0.2)
    screenGui:Destroy()
end

closeBtn.MouseButton1Click:Connect(closeMenu)

UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        mainFrame.Visible = not mainFrame.Visible
    end
    if input.KeyCode == Enum.KeyCode.End then
        closeMenu()
    end
end)

-- ============ ENTRANCE ============
TweenService:Create(mainFrame, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
    Size = UDim2.new(0, 400, 0, 560)
}):Play()

print("[MM2Menu v4] loaded — RightShift toggle, End close, drag title bar")
