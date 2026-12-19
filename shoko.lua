-- ============================================================
-- Chess Helper v11 | Uses RoChess internal modules
-- Engine + Bot + App.session
-- ============================================================
print("[Chess v11] START")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer

-- Load the game's own modules
local Chess = ReplicatedStorage:WaitForChild("Chess", 15)
if not Chess then
    warn("[Chess v11] Chess module not found. Join RoChess first.")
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

local Config = {
    useVortex = false,      -- true = server engine (stronger, slower)
    depth = 12,             -- search depth for Bot.analyse
    searchTime = 1.0,       -- seconds per analysis
    autoPlay = false,       -- auto-execute best move
    playerSide = "w",       -- "w" or "b"
    showArrow = true,
}

local state = {
    lastPly = -1,
    bestMove = nil,
    bestScore = nil,
    thinking = false,
}

print("[Chess v11] Modules loaded")
-- ============================================================
-- Board state from session.ucis (UCI moves)
-- ============================================================
local board = {}
for i = 1, 64 do board[i] = "" end
local sideToMove = "w"
local castling = { wK = true, wQ = true, bK = true, bQ = true }
local enPassant = nil

local FILES = "abcdefgh"
local function idx(f, r) return r * 8 + f + 1 end
local function fromIdx(i) return (i - 1) % 8, math.floor((i - 1) / 8) end
local function inBounds(f, r) return f >= 0 and f <= 7 and r >= 0 and r <= 7 end
local function sqName(f, r) return FILES:sub(f+1, f+1) .. tostring(r + 1) end
local function pieceColor(p) return p:sub(1,1) end
local function pieceType(p) return p:sub(2,2) end
local function cloneBoard(b) local c = {}; for i = 1, 64 do c[i] = b[i] end; return c end
local function cloneCastling(c) return { wK = c.wK, wQ = c.wQ, bK = c.bK, bQ = c.bQ } end

local function setupFromFEN(fen)
    for i = 1, 64 do board[i] = "" end
    local parts = {}
    for p in string.gmatch(fen, "[^ ]+") do table.insert(parts, p) end
    local rows = {}
    for row in string.gmatch(parts[1] or "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR", "[^/]+") do
        table.insert(rows, row)
    end
    for r = 0, 7 do
        local f = 0
        for ch in (rows[8-r] or "8"):gmatch(".") do
            local n = tonumber(ch)
            if n then f = f + n
            else
                board[idx(f, r)] = (ch:match("[A-Z]") and "w" or "b") .. ch:lower()
                f = f + 1
            end
        end
    end
    sideToMove = parts[2] or "w"
    castling = { wK = false, wQ = false, bK = false, bQ = false }
    if parts[3] and parts[3] ~= "-" then
        if parts[3]:find("K") then castling.wK = true end
        if parts[3]:find("Q") then castling.wQ = true end
        if parts[3]:find("k") then castling.bK = true end
        if parts[3]:find("q") then castling.bQ = true end
    end
    enPassant = nil
    if parts[4] and parts[4] ~= "-" then
        local f = FILES:find(parts[4]:sub(1,1))
        local r = tonumber(parts[4]:sub(2,2))
        if f and r then enPassant = { file = f-1, rank = r-1 } end
    end
end

local function applyUciMove(uci)
    local fromFile = FILES:find(uci:sub(1,1)) - 1
    local fromRank = tonumber(uci:sub(2,2)) - 1
    local toFile = FILES:find(uci:sub(3,3)) - 1
    local toRank = tonumber(uci:sub(4,4)) - 1
    local fromI = idx(fromFile, fromRank)
    local toI = idx(toFile, toRank)
    local piece = board[fromI]
    if piece == "" then return end
    local color = pieceColor(piece)
    local t = pieceType(piece)

    board[toI] = piece
    board[fromI] = ""

    -- Promotion
    local promo = uci:sub(5,5)
    if promo and promo ~= "" then
        board[toI] = color .. promo:lower()
    end

    -- En passant capture
    if t == "p" and fromFile ~= toFile then
        local capRank = (color == "w") and (toRank - 1) or (toRank + 1)
        board[idx(toFile, capRank)] = ""
    end

    -- Double pawn push -> set en passant
    if t == "p" and math.abs(toRank - fromRank) == 2 then
        enPassant = { file = fromFile, rank = (color == "w") and (fromRank + 1) or (fromRank - 1) }
    else
        enPassant = nil
    end

    -- Castling: move rook
    if t == "k" and math.abs(toFile - fromFile) == 2 then
        if toFile == 6 then -- kingside
            board[idx(5, fromRank)] = board[idx(7, fromRank)]
            board[idx(7, fromRank)] = ""
        elseif toFile == 2 then -- queenside
            board[idx(3, fromRank)] = board[idx(0, fromRank)]
            board[idx(0, fromRank)] = ""
        end
    end

    sideToMove = (sideToMove == "w") and "b" or "w"
end

function syncBoard()
    local session = App and App.session
    if not session then return false end
    local ucis = session.ucis
    if type(ucis) ~= "table" then return false end
    if #ucis == state.lastPly then return false end
    state.lastPly = #ucis
    setupFromFEN("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
    for _, uci in ipairs(ucis) do
        applyUciMove(uci)
    end
    return true
end

function isMyTurn()
    local session = App and App.session
    if not session then return false end
    local ok, res = pcall(function()
        return session:isMyTurn()
    end)
    if ok then return res end
    return sideToMove == Config.playerSide
end

print("[Chess v11] Board sync ready")
-- ============================================================
-- GUI
-- ============================================================
local parentGui = LocalPlayer:WaitForChild("PlayerGui")
pcall(function()
    local old = parentGui:FindFirstChild("DeltaChessHelper")
    if old then old:Destroy() end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "DeltaChessHelper"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = parentGui

local CELL = 44
local BOARD_SIZE = CELL * 8

local logoBtn = Instance.new("TextButton")
logoBtn.Size = UDim2.new(0, 120, 0, 50)
logoBtn.Position = UDim2.new(0, 20, 0, 80)
logoBtn.Text = "♞ CHESS v11"
logoBtn.TextSize = 18
logoBtn.Font = Enum.Font.GothamBold
logoBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
logoBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
logoBtn.BorderSizePixel = 0
logoBtn.Active = true
logoBtn.ZIndex = 200
logoBtn.Parent = gui
Instance.new("UICorner", logoBtn).CornerRadius = UDim.new(0, 10)
local ls = Instance.new("UIStroke")
ls.Color = Color3.fromRGB(120, 180, 255); ls.Thickness = 3; ls.Parent = logoBtn

local boardFrame = Instance.new("Frame")
boardFrame.Size = UDim2.new(0, BOARD_SIZE + 40, 0, BOARD_SIZE + 140)
boardFrame.Position = UDim2.new(0.5, -(BOARD_SIZE+40)/2, 0.5, -(BOARD_SIZE+140)/2)
boardFrame.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
boardFrame.BorderSizePixel = 0
boardFrame.Visible = false
boardFrame.Active = true
boardFrame.ZIndex = 10
boardFrame.Parent = gui
Instance.new("UICorner", boardFrame).CornerRadius = UDim.new(0, 12)
local fs = Instance.new("UIStroke")
fs.Color = Color3.fromRGB(80, 80, 100); fs.Thickness = 1.5; fs.Parent = boardFrame

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -90, 0, 30)
title.Position = UDim2.new(0, 12, 0, 6)
title.Text = "Chess Helper v11"
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 18
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = boardFrame

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 36, 0, 36)
closeBtn.Position = UDim2.new(1, -44, 0, 3)
closeBtn.Text = "X"
closeBtn.TextSize = 18
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
closeBtn.BorderSizePixel = 0
closeBtn.Active = true
closeBtn.ZIndex = 20
closeBtn.Parent = boardFrame
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

local boardHolder = Instance.new("Frame")
boardHolder.Size = UDim2.new(0, BOARD_SIZE, 0, BOARD_SIZE)
boardHolder.Position = UDim2.new(0, 20, 0, 44)
boardHolder.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
boardHolder.BorderSizePixel = 2
boardHolder.BorderColor3 = Color3.fromRGB(80, 80, 100)
boardHolder.Active = false
boardHolder.ZIndex = 15
boardHolder.Parent = boardFrame

local arrowShaft = Instance.new("Frame")
arrowShaft.BackgroundColor3 = Color3.fromRGB(255, 220, 0)
arrowShaft.BorderSizePixel = 0
arrowShaft.Visible = false
arrowShaft.ZIndex = 50
arrowShaft.AnchorPoint = Vector2.new(0.5, 0.5)
arrowShaft.Parent = boardHolder

local arrowHead = Instance.new("Frame")
arrowHead.BackgroundColor3 = Color3.fromRGB(255, 220, 0)
arrowHead.BorderSizePixel = 0
arrowHead.Visible = false
arrowHead.ZIndex = 51
arrowHead.AnchorPoint = Vector2.new(0.5, 0.5)
arrowHead.Parent = boardHolder

local suggestLabel = Instance.new("TextLabel")
suggestLabel.Size = UDim2.new(1, -40, 0, 34)
suggestLabel.Position = UDim2.new(0, 20, 1, -96)
suggestLabel.BackgroundColor3 = Color3.fromRGB(50, 50, 62)
suggestLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
suggestLabel.Font = Enum.Font.GothamBold
suggestLabel.TextSize = 13
suggestLabel.Text = "Tap Find Move"
suggestLabel.Parent = boardFrame
Instance.new("UICorner", suggestLabel).CornerRadius = UDim.new(0, 8)

local findBtn = Instance.new("TextButton")
findBtn.Size = UDim2.new(0, 120, 0, 30)
findBtn.Position = UDim2.new(0, 20, 1, -56)
findBtn.Text = "Find Best Move"
findBtn.TextSize = 12
findBtn.Font = Enum.Font.GothamBold
findBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
findBtn.BackgroundColor3 = Color3.fromRGB(60, 130, 90)
findBtn.BorderSizePixel = 0
findBtn.Active = true
findBtn.Parent = boardFrame
Instance.new("UICorner", findBtn).CornerRadius = UDim.new(0, 6)

local autoBtn = Instance.new("TextButton")
autoBtn.Size = UDim2.new(0, 100, 0, 30)
autoBtn.Position = UDim2.new(0, 150, 1, -56)
autoBtn.Text = "Auto Play: Off"
autoBtn.TextSize = 12
autoBtn.Font = Enum.Font.GothamBold
autoBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
autoBtn.BackgroundColor3 = Color3.fromRGB(70, 90, 130)
autoBtn.BorderSizePixel = 0
autoBtn.Active = true
autoBtn.Parent = boardFrame
Instance.new("UICorner", autoBtn).CornerRadius = UDim.new(0, 6)

local sideBtn = Instance.new("TextButton")
sideBtn.Size = UDim2.new(0, 100, 0, 30)
sideBtn.Position = UDim2.new(1, -120, 1, -56)
sideBtn.Text = "Side: White"
sideBtn.TextSize = 12
sideBtn.Font = Enum.Font.GothamBold
sideBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
sideBtn.BackgroundColor3 = Color3.fromRGB(70, 90, 130)
sideBtn.BorderSizePixel = 0
sideBtn.Active = true
sideBtn.Parent = boardFrame
Instance.new("UICorner", sideBtn).CornerRadius = UDim.new(0, 6)

print("[Chess v11] GUI built")
-- ============================================================
-- Move calculation: Bot.analyse or VortexBot
-- ============================================================
local function uciToMove(uci)
    local fromFile = FILES:find(uci:sub(1,1)) - 1
    local fromRank = tonumber(uci:sub(2,2)) - 1
    local toFile = FILES:find(uci:sub(3,3)) - 1
    local toRank = tonumber(uci:sub(4,4)) - 1
    return {
        from = idx(fromFile, fromRank),
        to = idx(toFile, toRank),
        promo = uci:sub(5,5) or "",
    }
end

local function moveToUci(m)
    local ff, fr = fromIdx(m.from)
    local tf, tr = fromIdx(m.to)
    local uci = sqName(ff, fr) .. sqName(tf, tr)
    if m.promo and m.promo ~= "" then
        uci = uci .. m.promo:lower()
    end
    return uci
end

local function findBestMove()
    if state.thinking then return end
    if not isMyTurn() then
        suggestLabel.Text = "Not your turn"
        return
    end
    state.thinking = true
    suggestLabel.Text = "Thinking..."

    local session = App and App.session
    if not session then
        suggestLabel.Text = "No session"
        state.thinking = false
        return
    end

    local fen = session.fen
    local moves = session.moves or {}
    if not fen then
        suggestLabel.Text = "No FEN"
        state.thinking = false
        return
    end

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
        suggestLabel.Text = "No move found"
        state.thinking = false
        return
    end

    state.bestMove = uciToMove(bestUci)
    state.bestScore = score
    suggestLabel.Text = string.format("Best: %s (eval %s)", bestUci, tostring(score or "?"))

    if Config.showArrow then
        drawArrow(state.bestMove.from, state.bestMove.to)
    end

    if Config.autoPlay then
        task.wait(0.3)
        local ok, res = pcall(App.onBoardMove, bestUci)
        if not ok then
            warn("[Chess v11] onBoardMove error:", res)
        end
    end

    state.thinking = false
end

-- Fallback: local evaluation if Bot is unavailable
function drawArrow(fromIdxNum, toIdxNum)
    arrowShaft.Visible = false
    arrowHead.Visible = false
    local x1, y1 = cellCenter(fromIdxNum)
    local x2, y2 = cellCenter(toIdxNum)
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx*dx + dy*dy)
    if len < 1 then return end
    local startPad = CELL * 0.30
    local endPad = CELL * 0.35
    local sx = x1 + dx/len * startPad
    local sy = y1 + dy/len * startPad
    local ex = x2 - dx/len * endPad
    local ey = y2 - dy/len * endPad
    local shaftLen = math.sqrt((ex-sx)^2 + (ey-sy)^2)
    local angle = math.deg(math.atan2(dy, dx))
    arrowShaft.Size = UDim2.new(0, shaftLen, 0, 10)
    arrowShaft.Position = UDim2.new(0, (sx+ex)/2, 0, (sy+ey)/2)
    arrowShaft.Rotation = angle
    arrowShaft.Visible = true
    arrowHead.Size = UDim2.new(0, 18, 0, 18)
    arrowHead.Position = UDim2.new(0, ex, 0, ey)
    arrowHead.Rotation = angle + 45
    arrowHead.Visible = true
end

function cellCenter(i)
    local f, r = fromIdx(i)
    return f * CELL + CELL / 2, (7 - r) * CELL + CELL / 2
end

print("[Chess v11] Engine ready")
-- ============================================================
-- Board cells, handlers, init
-- ============================================================
local buttons = {}

local GLYPH = {
    wp="♙", wn="♘", wb="♗", wr="♖", wq="♕", wk="♔",
    bp="♟", bn="♞", bb="♝", br="♜", bq="♛", bk="♚",
}

function renderBoard()
    for i = 1, 64 do
        local btn = buttons[i]
        if btn then
            local piece = board[i]
            btn.Text = piece ~= "" and GLYPH[piece] or ""
            local f, r = fromIdx(i)
            if (f + r) % 2 == 1 then
                btn.BackgroundColor3 = Color3.fromRGB(240, 217, 181)
            else
                btn.BackgroundColor3 = Color3.fromRGB(181, 136, 99)
            end
            if piece ~= "" and piece:sub(1,1) == "w" then
                btn.TextColor3 = Color3.fromRGB(255, 255, 255)
            else
                btn.TextColor3 = Color3.fromRGB(15, 15, 15)
            end
        end
    end
end

for rank = 0, 7 do
    for file = 0, 7 do
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, CELL, 0, CELL)
        btn.Position = UDim2.new(0, file * CELL, 0, (7 - rank) * CELL)
        btn.Text = ""
        btn.TextSize = 30
        btn.Font = Enum.Font.SourceSansBold
        btn.TextColor3 = Color3.fromRGB(0, 0, 0)
        btn.BackgroundColor3 = Color3.fromRGB(240, 217, 181)
        btn.BorderSizePixel = 0
        btn.AutoButtonColor = false
        btn.Active = true
        btn.ZIndex = 16
        btn.Parent = boardHolder
        buttons[idx(file, rank)] = btn
    end
end

-- Auto-refresh board when session updates
task.spawn(function()
    while gui.Parent do
        if syncBoard() then
            renderBoard()
        end
        task.wait(0.5)
    end
end)

-- Buttons
logoBtn.Activated:Connect(function()
    boardFrame.Visible = not boardFrame.Visible
    if boardFrame.Visible then
        syncBoard()
        renderBoard()
    end
end)

closeBtn.Activated:Connect(function() boardFrame.Visible = false end)

findBtn.Activated:Connect(function()
    syncBoard()
    renderBoard()
    findBestMove()
end)

autoBtn.Activated:Connect(function()
    Config.autoPlay = not Config.autoPlay
    autoBtn.Text = Config.autoPlay and "Auto Play: On" or "Auto Play: Off"
    if Config.autoPlay then
        task.spawn(function()
            while Config.autoPlay and gui.Parent do
                if isMyTurn() then
                    findBestMove()
                end
                task.wait(1.0)
            end
        end)
    end
end)

sideBtn.Activated:Connect(function()
    Config.playerSide = (Config.playerSide == "w") and "b" or "w"
    sideBtn.Text = (Config.playerSide == "w") and "Side: White" or "Side: Black"
end)

-- Init
syncBoard()
renderBoard()
print("[Chess v11] LOADED! Tap ♞ CHESS v11 button.")
