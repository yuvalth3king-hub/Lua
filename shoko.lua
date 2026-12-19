-- ============================================================
-- RoChess Helper v12 | Reads game's own board, no custom board
-- Uses: Chess.Engine, Chess.Bot, Chess.VortexBot, ChessClient.App
-- ============================================================
print("[RoChess v12] START")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer

-- Load the game's own modules
local Chess = ReplicatedStorage:WaitForChild("Chess", 15)
if not Chess then
    warn("[RoChess v12] Chess module not found. Join RoChess first.")
    return
end

local Engine = require(Chess:WaitForChild("Engine"))
local Bot = require(Chess:WaitForChild("Bot"))

local VortexBot
pcall(function()
    VortexBot = require(Chess:WaitForChild("VortexBot"))
end)

local App
pcall(function()
    App = require(ReplicatedStorage:WaitForChild("ChessClient"):WaitForChild("App"))
end)

if not App then
    warn("[RoChess v12] ChessClient.App not found.")
    return
end

local Config = {
    useVortex = false,      -- true = server engine (stronger)
    depth = 14,
    searchTime = 1.0,
    autoPlay = false,
    showArrow = true,
    arrowColor = Color3.fromRGB(0, 200, 0),
}

local state = {
    lastPly = -1,
    bestUci = nil,
    bestScore = nil,
    thinking = false,
    lastArrow = nil,
}

print("[RoChess v12] Modules loaded")
-- ============================================================
-- Move calculation using game's Bot / VortexBot
-- ============================================================
local function getSession()
    return App.session
end

local function isMyTurn()
    local s = getSession()
    if not s then return false end
    local ok, res = pcall(function()
        if type(s.isMyTurn) == "function" then return s:isMyTurn() end
        return nil
    end)
    if ok and res ~= nil then return res end
    -- fallback: compare side
    local side = s.side or s.turn
    if side then
        local myColor = s.myColor or s.color or "w"
        return side == myColor
    end
    return false
end

local function findBestMove()
    if state.thinking then return end
    if not isMyTurn() then
        return
    end
    state.thinking = true

    local s = getSession()
    if not s then state.thinking = false; return end

    local fen = s.fen
    local moves = s.moves or {}
    if not fen then state.thinking = false; return end

    local bestUci, score

    if Config.useVortex and VortexBot then
        local ok, res = pcall(function()
            return VortexBot.analyse(fen, moves, Config.searchTime, Config.depth)
        end)
        if ok and res then
            bestUci = res.uci or res.move or res.best
            score = res.score or res.eval
        end
    end

    if not bestUci and Bot then
        local ok, res = pcall(function()
            return Bot.analyse(fen, moves, Config.searchTime, Config.depth)
        end)
        if ok and res then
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

    -- Draw arrow on the game's own board
    if Config.showArrow then
        drawGameArrow(bestUci, Config.arrowColor)
    end

    -- Auto play
    if Config.autoPlay then
        task.wait(0.2)
        local ok, err = pcall(function()
            if type(App.onBoardMove) == "function" then
                return App.onBoardMove(bestUci)
            elseif type(App.playMove) == "function" then
                return App.playMove(bestUci)
            end
        end)
        if not ok then
            warn("[RoChess v12] onBoardMove error:", err)
        end
    end

    state.thinking = false
end

-- Draw arrow using the game's own board API (if available)
function drawGameArrow(uci, color)
    local s = getSession()
    if not s or not s.board then return end

    local fromFile = uci:sub(1,1)
    local fromRank = uci:sub(2,2)
    local toFile = uci:sub(3,3)
    local toRank = uci:sub(4,4)

    -- Try App.board.setArrow (game's own arrow API)
    pcall(function()
        if App.board and type(App.board.setArrow) == "function" then
            App.board.setArrow(fromFile .. fromRank, toFile .. toRank, color)
        end
    end)

    -- Fallback: try Engine.algToIndex64 + board:setArrow
    pcall(function()
        if Engine.algToIndex64 and App.board and type(App.board.setArrow) == "function" then
            local fromIdx = Engine.algToIndex64(fromFile .. fromRank)
            local toIdx = Engine.algToIndex64(toFile .. toRank)
            App.board.setArrow(fromIdx, toIdx, color)
        end
    end)
end

function clearGameArrow()
    pcall(function()
        if App.board and type(App.board.setArrow) == "function" then
            App.board.setArrow(nil, nil, nil)
        end
    end)
end

print("[RoChess v12] Engine ready")
-- ============================================================
-- Small control panel + auto loop
-- ============================================================
local parentGui = LocalPlayer:WaitForChild("PlayerGui")
pcall(function()
    local old = parentGui:FindFirstChild("RoChessHelperV12")
    if old then old:Destroy() end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "RoChessHelperV12"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.Parent = parentGui

local panel = Instance.new("Frame")
panel.Size = UDim2.new(0, 220, 0, 130)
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
title.Text = "RoChess Helper v12"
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

local autoBtn = Instance.new("TextButton")
autoBtn.Size = UDim2.new(0, 95, 0, 28)
autoBtn.Position = UDim2.new(0, 10, 1, -38)
autoBtn.Text = "Auto Play: Off"
autoBtn.TextSize = 11
autoBtn.Font = Enum.Font.GothamBold
autoBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
autoBtn.BackgroundColor3 = Color3.fromRGB(70, 90, 130)
autoBtn.BorderSizePixel = 0
autoBtn.Active = true
autoBtn.Parent = panel
Instance.new("UICorner", autoBtn).CornerRadius = UDim.new(0, 6)

local findBtn = Instance.new("TextButton")
findBtn.Size = UDim2.new(0, 95, 0, 28)
findBtn.Position = UDim2.new(1, -105, 1, -38)
findBtn.Text = "Find Move"
findBtn.TextSize = 11
findBtn.Font = Enum.Font.GothamBold
findBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
findBtn.BackgroundColor3 = Color3.fromRGB(60, 130, 90)
findBtn.BorderSizePixel = 0
findBtn.Active = true
findBtn.Parent = panel
Instance.new("UICorner", findBtn).CornerRadius = UDim.new(0, 6)

-- Handlers
findBtn.Activated:Connect(function()
    statusLabel.Text = "Thinking..."
    findBestMove()
    if state.bestUci then
        statusLabel.Text = "Best: " .. state.bestUci
    end
end)

autoBtn.Activated:Connect(function()
    Config.autoPlay = not Config.autoPlay
    autoBtn.Text = Config.autoPlay and "Auto Play: On" or "Auto Play: Off"
    if Config.autoPlay then
        task.spawn(function()
            while Config.autoPlay and gui.Parent do
                if isMyTurn() then
                    statusLabel.Text = "Thinking..."
                    findBestMove()
                    if state.bestUci then
                        statusLabel.Text = "Played: " .. state.bestUci
                    end
                else
                    statusLabel.Text = "Waiting for your turn..."
                end
                task.wait(1.5)
            end
        end)
    end
end)

closeBtn.Activated:Connect(function()
    Config.autoPlay = false
    clearGameArrow()
    gui:Destroy()
end)

-- Auto-sync loop
task.spawn(function()
    while gui.Parent do
        local s = getSession()
        if s and s.ucis then
            local ply = #s.ucis
            if ply ~= state.lastPly then
                state.lastPly = ply
                clearGameArrow()
                if isMyTurn() then
                    statusLabel.Text = "Your turn - tap Find Move"
                else
                    statusLabel.Text = "Opponent's turn..."
                end
            end
        end
        task.wait(1.0)
    end
end)

print("[RoChess v12] LOADED! Panel top-left.")
