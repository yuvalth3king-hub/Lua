-- ============================================================
-- RoChess Helper v13 | Error handling + real AutoPlay + arrow overlay
-- ============================================================
print("[RoChess v13] START")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

-- Safe require with error handling
local function safeRequire(parent, name)
    local ok, mod = pcall(function()
        local m = parent:WaitForChild(name, 10)
        if not m then return nil end
        return require(m)
    end)
    if ok then return mod end
    warn("[RoChess v13] Failed to require " .. name)
    return nil
end

local Chess = ReplicatedStorage:FindFirstChild("Chess")
if not Chess then
    warn("[RoChess v13] Chess module not found. Join RoChess first.")
    return
end

local Engine = safeRequire(Chess, "Engine")
local Bot = safeRequire(Chess, "Bot")
local VortexBot = safeRequire(Chess, "VortexBot")

local Client = ReplicatedStorage:FindFirstChild("ChessClient")
local App = Client and safeRequire(Client, "App")

if not App then
    warn("[RoChess v13] ChessClient.App not found.")
    return
end

local Config = {
    useVortex = false,
    depth = 14,
    searchTime = 1.0,
    autoPlay = false,
    moveDelay = 0.6,       -- seconds between auto-play moves
    showArrow = true,
    arrowColor = Color3.fromRGB(0, 220, 0),
}

local state = {
    lastPly = -1,
    bestUci = nil,
    bestScore = nil,
    thinking = false,
    lastAutoAttempt = 0,
}

-- Helper: UCI string -> 1-based game square (a1 = 1)
local FILES = "abcdefgh"
local function uciToGameSquares(uci)
    local f1 = FILES:find(uci:sub(1,1)) or 0
    local r1 = tonumber(uci:sub(2,2)) or 0
    local f2 = FILES:find(uci:sub(3,3)) or 0
    local r2 = tonumber(uci:sub(4,4)) or 0
    local fromSq = (r1 - 1) * 8 + f1
    local toSq   = (r2 - 1) * 8 + f2
    return fromSq, toSq
end

local PROMO_ID = { q = 5, r = 4, b = 3, n = 2 }

local function getPromoId(uci)
    local p = uci:sub(5,5)
    if p and p ~= "" then return PROMO_ID[p:lower()] end
    return nil
end

-- Safe call helper
local function safeCall(fn, ...)
    local ok, res = pcall(fn, ...)
    if not ok then
        warn("[RoChess v13] safeCall error:", res)
        return nil
    end
    return res
end

print("[RoChess v13] Modules loaded")
-- ============================================================
-- Analysis + AutoPlay + Arrow Overlay
-- ============================================================
local function getSession()
    return App.session
end

local function isMyTurn()
    local s = getSession()
    if not s then return false end
    local res = safeCall(function()
        if type(s.isMyTurn) == "function" then
            return s:isMyTurn()
        end
    end)
    if res ~= nil then return res end
    -- Fallback
    local side = s.side or s.turn
    local myColor = s.myColor or s.color
    if side and myColor then return side == myColor end
    return false
end

-- ============================================================
-- Arrow overlay (drawn on top of the real board)
-- ============================================================
local arrowGui = Instance.new("ScreenGui")
arrowGui.Name = "RoChessArrowOverlay"
arrowGui.ResetOnSpawn = false
arrowGui.IgnoreGuiInset = true
arrowGui.DisplayOrder = 9999
arrowGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local shaft = Instance.new("Frame")
shaft.BackgroundColor3 = Config.arrowColor
shaft.BorderSizePixel = 0
shaft.Visible = false
shaft.ZIndex = 9999
shaft.AnchorPoint = Vector2.new(0.5, 0.5)
shaft.Parent = arrowGui

local head = Instance.new("Frame")
head.BackgroundColor3 = Config.arrowColor
head.BorderSizePixel = 0
head.Visible = false
head.ZIndex = 9999
head.AnchorPoint = Vector2.new(0.5, 0.5)
head.Parent = arrowGui

-- Find a square frame by 1-based index (a1=1)
local function findSquareFrame(sq)
    local gui = LocalPlayer:FindFirstChild("PlayerGui")
    if not gui then return nil end
    local chessUI = gui:FindFirstChild("ChessUI")
    if not chessUI then return nil end
    local root = chessUI:FindFirstChild("Root")
    if not root then return nil end
    local board = root:FindFirstChild("Board")
    if not board then return nil end
    local squares = board:FindFirstChild("Squares")
    if not squares then return nil end
    local frame = squares:FindFirstChild("S" .. tostring(sq))
    if frame and frame:IsA("GuiObject") then return frame end
    return nil
end

local function drawArrow(fromSq, toSq)
    local fromFrame = findSquareFrame(fromSq)
    local toFrame = findSquareFrame(toSq)
    if not fromFrame or not toFrame then
        shaft.Visible = false
        head.Visible = false
        return
    end

    local a1 = fromFrame.AbsolutePosition
    local a2 = toFrame.AbsolutePosition
    local s1 = fromFrame.AbsoluteSize
    local s2 = toFrame.AbsoluteSize

    local x1, y1 = a1.X + s1.X / 2, a1.Y + s1.Y / 2
    local x2, y2 = a2.X + s2.X / 2, a2.Y + s2.Y / 2
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx*dx + dy*dy)
    if len < 1 then return end

    local cell = s1.X
    local startPad = cell * 0.30
    local endPad = cell * 0.35
    local sx = x1 + dx/len * startPad
    local sy = y1 + dy/len * startPad
    local ex = x2 - dx/len * endPad
    local ey = y2 - dy/len * endPad
    local shaftLen = math.sqrt((ex-sx)^2 + (ey-sy)^2)
    local angle = math.deg(math.atan2(dy, dx))

    shaft.Size = UDim2.new(0, shaftLen, 0, math.max(6, cell * 0.18))
    shaft.Position = UDim2.new(0, (sx + ex) / 2, 0, (sy + ey) / 2)
    shaft.Rotation = angle
    shaft.Visible = true

    head.Size = UDim2.new(0, cell * 0.35, 0, cell * 0.35)
    head.Position = UDim2.new(0, ex, 0, ey)
    head.Rotation = angle + 45
    head.Visible = true
end

local function clearArrow()
    shaft.Visible = false
    head.Visible = false
end

-- Keep arrow synced while the board moves
RunService.RenderStepped:Connect(function()
    if not Config.showArrow or not state.bestUci then
        if shaft.Visible then clearArrow() end
        return
    end
    local fromSq, toSq = uciToGameSquares(state.bestUci)
    drawArrow(fromSq, toSq)
end)

-- ============================================================
-- Analysis
-- ============================================================
local function findBestMove()
    if state.thinking then return end
    if not isMyTurn() then return end
    state.thinking = true

    local s = getSession()
    if not s then state.thinking = false; return end

    local fen = s.fen
    local moves = s.moves or {}
    if not fen then state.thinking = false; return end

    local bestUci, score

    if Config.useVortex and VortexBot and type(VortexBot.analyse) == "function" then
        local res = safeCall(function()
            return VortexBot.analyse(fen, moves, Config.searchTime, Config.depth)
        end)
        if res then
            bestUci = res.uci or res.move or res.best
            score = res.score or res.eval
        end
    end

    if not bestUci and Bot and type(Bot.analyse) == "function" then
        local res = safeCall(function()
            return Bot.analyse(fen, moves, Config.searchTime, Config.depth)
        end)
        if res then
            bestUci = res.uci or res.move or res.best
            score = res.score or res.eval
        end
    end

    if not bestUci then
        state.thinking = false
        return
    end

    state.bestUci = bestUci
    state.bestScore = score
    state.thinking = false
end

-- ============================================================
-- AutoPlay: execute move via game's own API
-- ============================================================
local function performMove(uci)
    local s = getSession()
    if not s then return false end

    local fromSq, toSq = uciToGameSquares(uci)
    local promoId = getPromoId(uci)

    local ok, res = pcall(function()
        if type(App.onBoardMove) == "function" then
            return App.onBoardMove(fromSq, toSq, promoId)
        elseif type(App.playMove) == "function" then
            return App.playMove(fromSq, toSq, promoId)
        end
    end)

    if not ok then
        warn("[RoChess v13] performMove error:", res)
        return false
    end
    return res ~= false
end

local function autoPlayTick()
    if not Config.autoPlay then return end
    if state.thinking then return end
    if not isMyTurn() then return end
    if os.clock() - state.lastAutoAttempt < Config.moveDelay then return end

    state.lastAutoAttempt = os.clock()
    findBestMove()

    if state.bestUci then
        local ok = performMove(state.bestUci)
        if not ok then
            warn("[RoChess v13] AutoPlay move failed")
        end
    end
end

print("[RoChess v13] Engine + AutoPlay ready")
-- ============================================================
-- GUI + sync loop
-- ============================================================
local parentGui = LocalPlayer:WaitForChild("PlayerGui")
pcall(function()
    local old = parentGui:FindFirstChild("RoChessHelperV13")
    if old then old:Destroy() end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "RoChessHelperV13"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.Parent = parentGui

local panel = Instance.new("Frame")
panel.Size = UDim2.new(0, 230, 0, 140)
panel.Position = UDim2.new(0, 20, 0, 80)
panel.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
panel.BorderSizePixel = 0
panel.Active = true
panel.Draggable = true
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -50, 0, 28)
title.Position = UDim2.new(0, 10, 0, 4)
title.Text = "RoChess Helper v13"
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 26, 0, 26)
closeBtn.Position = UDim2.new(1, -30, 0, 3)
closeBtn.Text = "X"
closeBtn.TextSize = 14
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
closeBtn.BorderSizePixel = 0
closeBtn.Active = true
closeBtn.Parent = panel
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -20, 0, 24)
statusLabel.Position = UDim2.new(0, 10, 0, 36)
statusLabel.Text = "Waiting for your turn..."
statusLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
statusLabel.BackgroundTransparency = 1
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 12
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.Parent = panel

local findBtn = Instance.new("TextButton")
findBtn.Size = UDim2.new(0, 100, 0, 30)
findBtn.Position = UDim2.new(0, 10, 1, -40)
findBtn.Text = "Find Move"
findBtn.TextSize = 12
findBtn.Font = Enum.Font.GothamBold
findBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
findBtn.BackgroundColor3 = Color3.fromRGB(60, 130, 90)
findBtn.BorderSizePixel = 0
findBtn.Active = true
findBtn.Parent = panel
Instance.new("UICorner", findBtn).CornerRadius = UDim.new(0, 6)

local autoBtn = Instance.new("TextButton")
autoBtn.Size = UDim2.new(0, 100, 0, 30)
autoBtn.Position = UDim2.new(1, -110, 1, -40)
autoBtn.Text = "Auto: Off"
autoBtn.TextSize = 12
autoBtn.Font = Enum.Font.GothamBold
autoBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
autoBtn.BackgroundColor3 = Color3.fromRGB(70, 90, 130)
autoBtn.BorderSizePixel = 0
autoBtn.Active = true
autoBtn.Parent = panel
Instance.new("UICorner", autoBtn).CornerRadius = UDim.new(0, 6)

-- Handlers
findBtn.Activated:Connect(function()
    statusLabel.Text = "Thinking..."
    findBestMove()
    if state.bestUci then
        statusLabel.Text = "Best: " .. state.bestUci
    else
        statusLabel.Text = "No move found"
    end
end)

autoBtn.Activated:Connect(function()
    Config.autoPlay = not Config.autoPlay
    autoBtn.Text = Config.autoPlay and "Auto: On" or "Auto: Off"
    if Config.autoPlay then
        statusLabel.Text = "AutoPlay enabled"
    else
        statusLabel.Text = "AutoPlay disabled"
        clearArrow()
    end
end)

closeBtn.Activated:Connect(function()
    Config.autoPlay = false
    clearArrow()
    arrowGui:Destroy()
    gui:Destroy()
end)

-- Sync loop: detect new plies, update status, run AutoPlay
task.spawn(function()
    while gui.Parent do
        local s = getSession()
        if s and s.ucis then
            local ply = #s.ucis
            if ply ~= state.lastPly then
                state.lastPly = ply
                state.bestUci = nil
                clearArrow()
                if isMyTurn() then
                    statusLabel.Text = "Your turn"
                else
                    statusLabel.Text = "Opponent's turn..."
                end
            end
        end
        -- AutoPlay tick
        if Config.autoPlay then
            autoPlayTick()
        end
        task.wait(0.5)
    end
end)

print("[RoChess v13] LOADED! Panel top-left.")
