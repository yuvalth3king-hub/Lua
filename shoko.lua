-- ============================================================
-- Chess Helper v5 | Mobile fix | Delta Executor
-- ============================================================

print("[Chess] START v5")

local player = game:GetService("Players").LocalPlayer
local UserInputService = game:GetService("UserInputService")

local parentGui
do
    local ok = pcall(function()
        local test = Instance.new("ScreenGui")
        test.Parent = game:GetService("CoreGui")
        test:Destroy()
    end)
    if ok then
        parentGui = game:GetService("CoreGui")
        print("[Chess] Using CoreGui")
    else
        parentGui = player:WaitForChild("PlayerGui")
        print("[Chess] Using PlayerGui")
    end
end
pcall(function()
    local old = parentGui:FindFirstChild("DeltaChessHelper")
    if old then old:Destroy() end
end)

local board = {}
for i = 1, 64 do board[i] = "" end

local sideToMove = "w"
local castling = { wK = true, wQ = true, bK = true, bQ = true }
local enPassant = nil
local halfmove = 0
local fullmove = 1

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
    local placement = parts[1] or "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR"
    local rows = {}
    for row in string.gmatch(placement, "[^/]+") do table.insert(rows, row) end
    for r = 0, 7 do
        local rowStr = rows[8 - r] or "8"
        local f = 0
        for ch in rowStr:gmatch(".") do
            local n = tonumber(ch)
            if n then f = f + n
            else
                local color = ch:match("[A-Z]") and "w" or "b"
                board[idx(f, r)] = color .. ch:lower()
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
        if f and r then enPassant = { file = f - 1, rank = r - 1 } end
    end
    halfmove = tonumber(parts[5] or "0") or 0
    fullmove = tonumber(parts[6] or "1") or 1
end
setupFromFEN("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")

print("[Chess] State ready")
-- ============================================================
-- Chess logic (global)
-- ============================================================

function isSquareAttacked(b, f, r, attackerColor)
    for _, d in ipairs({{1,2},{2,1},{-1,2},{-2,1},{1,-2},{2,-1},{-1,-2},{-2,-1}}) do
        local tf, tr = f + d[1], r + d[2]
        if inBounds(tf, tr) then
            local p = b[idx(tf, tr)]
            if p ~= "" and pieceColor(p) == attackerColor and pieceType(p) == "n" then return true end
        end
    end
    local pawnFromRank = r - ((attackerColor == "w") and 1 or -1)
    for _, df in ipairs({-1, 1}) do
        local tf = f + df
        if inBounds(tf, pawnFromRank) then
            local p = b[idx(tf, pawnFromRank)]
            if p ~= "" and pieceColor(p) == attackerColor and pieceType(p) == "p" then return true end
        end
    end
    for df = -1, 1 do
        for dr = -1, 1 do
            if not (df == 0 and dr == 0) then
                local tf, tr = f + df, r + dr
                if inBounds(tf, tr) then
                    local p = b[idx(tf, tr)]
                    if p ~= "" and pieceColor(p) == attackerColor and pieceType(p) == "k" then return true end
                end
            end
        end
    end
    for _, d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
        local tf, tr = f + d[1], r + d[2]
        while inBounds(tf, tr) do
            local p = b[idx(tf, tr)]
            if p ~= "" then
                if pieceColor(p) == attackerColor and (pieceType(p) == "r" or pieceType(p) == "q") then return true end
                break
            end
            tf, tr = tf + d[1], tr + d[2]
        end
    end
    for _, d in ipairs({{1,1},{1,-1},{-1,1},{-1,-1}}) do
        local tf, tr = f + d[1], r + d[2]
        while inBounds(tf, tr) do
            local p = b[idx(tf, tr)]
            if p ~= "" then
                if pieceColor(p) == attackerColor and (pieceType(p) == "b" or pieceType(p) == "q") then return true end
                break
            end
            tf, tr = tf + d[1], tr + d[2]
        end
    end
    return false
end

function findKing(b, color)
    for i = 1, 64 do
        local p = b[i]
        if p ~= "" and p:sub(1,1) == color and p:sub(2,2) == "k" then
            return fromIdx(i)
        end
    end
    return nil, nil
end

function inCheck(b, color)
    local f, r = findKing(b, color)
    if not f then return false end
    return isSquareAttacked(b, f, r, (color == "w") and "b" or "w")
end

function generatePseudoMoves(b, color, castlingTbl, epTbl)
    local moves = {}
    for i = 1, 64 do
        local p = b[i]
        if p ~= "" and pieceColor(p) == color then
            local f, r = fromIdx(i)
            local t = pieceType(p)
            local function add(tf, tr, flags)
                if inBounds(tf, tr) then
                    local ti = idx(tf, tr)
                    local target = b[ti]
                    if target == "" or pieceColor(target) ~= color then
                        local m = { from = i, to = ti }
                        if flags then for k, v in pairs(flags) do m[k] = v end end
                        table.insert(moves, m)
                    end
                end
            end
            if t == "p" then
                local dir = (color == "w") and 1 or -1
                local startRank = (color == "w") and 1 or 6
                local promoRank = (color == "w") and 7 or 0
                if inBounds(f, r + dir) and b[idx(f, r + dir)] == "" then
                    if r + dir == promoRank then
                        for _, pr in ipairs({"q","r","b","n"}) do add(f, r + dir, { promo = pr }) end
                    else add(f, r + dir) end
                    if r == startRank and b[idx(f, r + 2*dir)] == "" then add(f, r + 2*dir, { doublePawn = true }) end
                end
                for _, df in ipairs({-1, 1}) do
                    local tf, tr = f + df, r + dir
                    if inBounds(tf, tr) then
                        local target = b[idx(tf, tr)]
                        if target ~= "" and pieceColor(target) ~= color then
                            if tr == promoRank then
                                for _, pr in ipairs({"q","r","b","n"}) do add(tf, tr, { promo = pr }) end
                            else add(tf, tr) end
                        elseif target == "" and epTbl and epTbl.file == tf and epTbl.rank == tr then
                            add(tf, tr, { enPassant = true })
                        end
                    end
                end
            elseif t == "n" then
                for _, d in ipairs({{1,2},{2,1},{-1,2},{-2,1},{1,-2},{2,-1},{-1,-2},{-2,-1}}) do add(f + d[1], r + d[2]) end
            elseif t == "b" or t == "r" or t == "q" then
                local dirs
                if t == "b" then dirs = {{1,1},{1,-1},{-1,1},{-1,-1}}
                elseif t == "r" then dirs = {{1,0},{-1,0},{0,1},{0,-1}}
                else dirs = {{1,1},{1,-1},{-1,1},{-1,-1},{1,0},{-1,0},{0,1},{0,-1}} end
                for _, d in ipairs(dirs) do
                    local tf, tr = f + d[1], r + d[2]
                    while inBounds(tf, tr) do
                        local target = b[idx(tf, tr)]
                        if target == "" then table.insert(moves, { from = i, to = idx(tf, tr) })
                        else
                            if pieceColor(target) ~= color then table.insert(moves, { from = i, to = idx(tf, tr) }) end
                            break
                        end
                        tf, tr = tf + d[1], tr + d[2]
                    end
                end
            elseif t == "k" then
                for df = -1, 1 do for dr = -1, 1 do
                    if not (df == 0 and dr == 0) then add(f + df, r + dr) end
                end end
                if color == "w" and r == 0 and f == 4 then
                    if castlingTbl.wK and b[idx(5,0)] == "" and b[idx(6,0)] == "" and pieceType(b[idx(7,0)]) == "r" then
                        if not isSquareAttacked(b, 4, 0, "b") and not isSquareAttacked(b, 5, 0, "b") and not isSquareAttacked(b, 6, 0, "b") then
                            table.insert(moves, { from = i, to = idx(6,0), castle = "K" })
                        end
                    end
                    if castlingTbl.wQ and b[idx(3,0)] == "" and b[idx(2,0)] == "" and b[idx(1,0)] == "" and pieceType(b[idx(0,0)]) == "r" then
                        if not isSquareAttacked(b, 4, 0, "b") and not isSquareAttacked(b, 3, 0, "b") and not isSquareAttacked(b, 2, 0, "b") then
                            table.insert(moves, { from = i, to = idx(2,0), castle = "Q" })
                        end
                    end
                elseif color == "b" and r == 7 and f == 4 then
                    if castlingTbl.bK and b[idx(5,7)] == "" and b[idx(6,7)] == "" and pieceType(b[idx(7,7)]) == "r" then
                        if not isSquareAttacked(b, 4, 7, "w") and not isSquareAttacked(b, 5, 7, "w") and not isSquareAttacked(b, 6, 7, "w") then
                            table.insert(moves, { from = i, to = idx(6,7), castle = "K" })
                        end
                    end
                    if castlingTbl.bQ and b[idx(3,7)] == "" and b[idx(2,7)] == "" and b[idx(1,7)] == "" and pieceType(b[idx(0,7)]) == "r" then
                        if not isSquareAttacked(b, 4, 7, "w") and not isSquareAttacked(b, 3, 7, "w") and not isSquareAttacked(b, 2, 7, "w") then
                            table.insert(moves, { from = i, to = idx(2,7), castle = "Q" })
                        end
                    end
                end
            end
        end
    end
    return moves
end

function makeMove(b, m, castlingTbl, epTbl)
    local nb = cloneBoard(b)
    local nc = cloneCastling(castlingTbl)
    local nep = nil
    local piece = nb[m.from]
    local color = pieceColor(piece)
    local t = pieceType(piece)
    nb[m.to] = piece
    nb[m.from] = ""
    if m.promo then nb[m.to] = color .. m.promo end
    if m.enPassant then
        local tf, tr = fromIdx(m.to)
        local capRank = (color == "w") and (tr - 1) or (tr + 1)
        nb[idx(tf, capRank)] = ""
    end
    if m.doublePawn then
        local tf, tr = fromIdx(m.to)
        nep = { file = tf, rank = (color == "w") and (tr - 1) or (tr + 1) }
    end
    if m.castle == "K" then
        if color == "w" then nb[idx(5,0)] = nb[idx(7,0)]; nb[idx(7,0)] = ""
        else nb[idx(5,7)] = nb[idx(7,7)]; nb[idx(7,7)] = "" end
    elseif m.castle == "Q" then
        if color == "w" then nb[idx(3,0)] = nb[idx(0,0)]; nb[idx(0,0)] = ""
        else nb[idx(3,7)] = nb[idx(0,7)]; nb[idx(0,7)] = "" end
    end
    if t == "k" then
        if color == "w" then nc.wK = false; nc.wQ = false
        else nc.bK = false; nc.bQ = false end
    end
    if t == "r" then
        local f, r = fromIdx(m.from)
        if color == "w" then
            if f == 0 and r == 0 then nc.wQ = false end
            if f == 7 and r == 0 then nc.wK = false end
        else
            if f == 0 and r == 7 then nc.bQ = false end
            if f == 7 and r == 7 then nc.bK = false end
        end
    end
    local tf, tr = fromIdx(m.to)
    if tf == 0 and tr == 0 then nc.wQ = false end
    if tf == 7 and tr == 0 then nc.wK = false end
    if tf == 0 and tr == 7 then nc.bQ = false end
    if tf == 7 and tr == 7 then nc.bK = false end
    return nb, nc, nep
end

function generateLegalMoves(b, color, castlingTbl, epTbl)
    local pseudo = generatePseudoMoves(b, color, castlingTbl, epTbl)
    local legal = {}
    for _, m in ipairs(pseudo) do
        local nb, nc, nep = makeMove(b, m, castlingTbl, epTbl)
        if not inCheck(nb, color) then table.insert(legal, m) end
    end
    return legal
end

function applyMove(b, m, castlingTbl, epTbl)
    local nb, nc, nep = makeMove(b, m, castlingTbl, epTbl)
    for i = 1, 64 do b[i] = nb[i] end
    castlingTbl.wK, castlingTbl.wQ = nc.wK, nc.wQ
    castlingTbl.bK, castlingTbl.bQ = nc.bK, nc.bQ
    enPassant = nep
end

local VALUES = { p = 100, n = 320, b = 330, r = 500, q = 900, k = 0 }

function evaluate(b)
    local score = 0
    for i = 1, 64 do
        local p = b[i]
        if p ~= "" then
            local v = VALUES[pieceType(p)] or 0
            if pieceColor(p) == "w" then score = score + v else score = score - v end
        end
    end
    return score
end

local function orderMoves(b, moves)
    table.sort(moves, function(a, c)
        local va = b[a.to] ~= "" and (VALUES[pieceType(b[a.to])] or 0) or 0
        local vc = b[c.to] ~= "" and (VALUES[pieceType(b[c.to])] or 0) or 0
        return va > vc
    end)
    return moves
end

function minimax(b, depth, alpha, beta, maximizing, castlingTbl, epTbl)
    if depth == 0 then return evaluate(b) end
    local color = maximizing and "w" or "b"
    local moves = generateLegalMoves(b, color, castlingTbl, epTbl)
    if #moves == 0 then
        if inCheck(b, color) then return maximizing and -100000 or 100000 end
        return 0
    end
    orderMoves(b, moves)
    if maximizing then
        local best = -math.huge
        for _, m in ipairs(moves) do
            local nb, nc, nep = makeMove(b, m, castlingTbl, epTbl)
            local v = minimax(nb, depth - 1, alpha, beta, false, nc, nep)
            if v > best then best = v end
            if best > alpha then alpha = best end
            if beta <= alpha then break end
        end
        return best
    else
        local best = math.huge
        for _, m in ipairs(moves) do
            local nb, nc, nep = makeMove(b, m, castlingTbl, epTbl)
            local v = minimax(nb, depth - 1, alpha, beta, true, nc, nep)
            if v < best then best = v end
            if best < beta then beta = best end
            if beta <= alpha then break end
        end
        return best
    end
end

local SEARCH_DEPTH = 2

function findBestMove(b, color, castlingTbl, epTbl)
    local moves = generateLegalMoves(b, color, castlingTbl, epTbl)
    if #moves == 0 then return nil end
    orderMoves(b, moves)
    local bestMove, bestVal = nil, (color == "w") and -math.huge or math.huge
    for _, m in ipairs(moves) do
        local nb, nc, nep = makeMove(b, m, castlingTbl, epTbl)
        local v = minimax(nb, SEARCH_DEPTH - 1, -math.huge, math.huge, color ~= "w", nc, nep)
        if (color == "w" and v > bestVal) or (color == "b" and v < bestVal) then
            bestVal = v; bestMove = m
        end
    end
    return bestMove, bestVal
end

print("[Chess] Logic ready")
-- ============================================================
-- GUI (mobile-friendly, top DisplayOrder)
-- ============================================================
local gui = Instance.new("ScreenGui")
gui.Name = "DeltaChessHelper"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = parentGui

local CELL = 40
local BOARD_SIZE = CELL * 8

-- ============================================================
-- Mobile drag helper (works on touch + mouse)
-- ============================================================
local function makeDraggable(frame, dragHandle)
    dragHandle = dragHandle or frame
    dragHandle.Active = true
    local dragging = false
    local dragStart, startPos

    dragHandle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
           or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = frame.Position
        end
    end)
    dragHandle.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
           or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
                          or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            frame.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
        end
    end)
end

-- ============================================================
-- Open button (big, obvious text)
-- ============================================================
local logoBtn = Instance.new("TextButton")
logoBtn.Name = "LogoBtn"
logoBtn.Size = UDim2.new(0, 110, 0, 60)
logoBtn.Position = UDim2.new(0, 20, 0, 80)
logoBtn.Text = "CHESS"
logoBtn.TextSize = 20
logoBtn.Font = Enum.Font.GothamBold
logoBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
logoBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
logoBtn.BorderSizePixel = 0
logoBtn.Active = true
logoBtn.Selectable = true
logoBtn.AutoButtonColor = true
logoBtn.ZIndex = 100
logoBtn.Parent = gui
Instance.new("UICorner", logoBtn).CornerRadius = UDim.new(0, 12)
local ls = Instance.new("UIStroke")
ls.Color = Color3.fromRGB(120, 180, 255)
ls.Thickness = 3
ls.Parent = logoBtn

-- ============================================================
-- Board window
-- ============================================================
local boardFrame = Instance.new("Frame")
boardFrame.Name = "BoardFrame"
boardFrame.Size = UDim2.new(0, 360, 0, 440)
boardFrame.Position = UDim2.new(0.5, -180, 0.5, -220)
boardFrame.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
boardFrame.BorderSizePixel = 0
boardFrame.Visible = false
boardFrame.Active = true
boardFrame.ZIndex = 10
boardFrame.Parent = gui
Instance.new("UICorner", boardFrame).CornerRadius = UDim.new(0, 12)
local fs = Instance.new("UIStroke")
fs.Color = Color3.fromRGB(80, 80, 100)
fs.Thickness = 1.5
fs.Parent = boardFrame

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -90, 0, 30)
title.Position = UDim2.new(0, 12, 0, 6)
title.Text = "Chess Helper"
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
closeBtn.AutoButtonColor = true
closeBtn.ZIndex = 20
closeBtn.Parent = boardFrame
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

local boardHolder = Instance.new("Frame")
boardHolder.Size = UDim2.new(0, BOARD_SIZE, 0, BOARD_SIZE)
boardHolder.Position = UDim2.new(0, 20, 0, 44)
boardHolder.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
boardHolder.BorderSizePixel = 0
boardHolder.Active = false
boardHolder.ClipsDescendants = false
boardHolder.ZIndex = 15
boardHolder.Parent = boardFrame

local arrowLayer = Instance.new("Frame")
arrowLayer.Size = UDim2.new(1, 0, 1, 0)
arrowLayer.BackgroundTransparency = 1
arrowLayer.ZIndex = 50
arrowLayer.Active = false
arrowLayer.Parent = boardHolder

local arrowShaft = Instance.new("Frame")
arrowShaft.BackgroundColor3 = Color3.fromRGB(255, 200, 0)
arrowShaft.BorderSizePixel = 0
arrowShaft.Visible = false
arrowShaft.ZIndex = 50
arrowShaft.AnchorPoint = Vector2.new(0.5, 0.5)
arrowShaft.Parent = arrowLayer

local arrowHead = Instance.new("Frame")
arrowHead.BackgroundColor3 = Color3.fromRGB(255, 200, 0)
arrowHead.BorderSizePixel = 0
arrowHead.Visible = false
arrowHead.ZIndex = 51
arrowHead.AnchorPoint = Vector2.new(0.5, 0.5)
arrowHead.Parent = arrowLayer

local suggestLabel = Instance.new("TextLabel")
suggestLabel.Size = UDim2.new(1, -40, 0, 34)
suggestLabel.Position = UDim2.new(0, 20, 1, -42)
suggestLabel.BackgroundColor3 = Color3.fromRGB(50, 50, 62)
suggestLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
suggestLabel.Font = Enum.Font.GothamBold
suggestLabel.TextSize = 14
suggestLabel.Text = "Select a piece, then a target..."
suggestLabel.Parent = boardFrame
Instance.new("UICorner", suggestLabel).CornerRadius = UDim.new(0, 8)

local sideBtn = Instance.new("TextButton")
sideBtn.Size = UDim2.new(0, 120, 0, 30)
sideBtn.Position = UDim2.new(0, 20, 0, 370)
sideBtn.Text = "Side: White"
sideBtn.TextSize = 13
sideBtn.Font = Enum.Font.GothamBold
sideBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
sideBtn.BackgroundColor3 = Color3.fromRGB(70, 90, 130)
sideBtn.BorderSizePixel = 0
sideBtn.Active = true
sideBtn.AutoButtonColor = true
sideBtn.Parent = boardFrame
Instance.new("UICorner", sideBtn).CornerRadius = UDim.new(0, 6)

local clearArrowBtn = Instance.new("TextButton")
clearArrowBtn.Size = UDim2.new(0, 110, 0, 30)
clearArrowBtn.Position = UDim2.new(1, -130, 0, 370)
clearArrowBtn.Text = "Clear arrow"
clearArrowBtn.TextSize = 13
clearArrowBtn.Font = Enum.Font.GothamBold
clearArrowBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
clearArrowBtn.BackgroundColor3 = Color3.fromRGB(70, 90, 130)
clearArrowBtn.BorderSizePixel = 0
clearArrowBtn.Active = true
clearArrowBtn.AutoButtonColor = true
clearArrowBtn.Parent = boardFrame
Instance.new("UICorner", clearArrowBtn).CornerRadius = UDim.new(0, 6)

makeDraggable(boardFrame, title)
makeDraggable(logoBtn)

print("[Chess] GUI built")
-- ============================================================
-- Pieces (ASCII)
-- ============================================================
local GLYPH = {
    wp = "P", wn = "N", wb = "B", wr = "R", wq = "Q", wk = "K",
    bp = "p", bn = "n", bb = "b", br = "r", bq = "q", bk = "k",
}

local buttons = {}
local selectedSquare = nil
local highlightMoves = {}

function renderBoard()
    for i = 1, 64 do
        local btn = buttons[i]
        if btn then
            local piece = board[i]
            btn.Text = piece ~= "" and GLYPH[piece] or ""
            if selectedSquare == i then
                btn.BackgroundColor3 = Color3.fromRGB(120, 180, 255)
            elseif highlightMoves[i] then
                btn.BackgroundColor3 = Color3.fromRGB(150, 220, 150)
            else
                local f, r = fromIdx(i)
                local isLight = (f + r) % 2 == 1
                if isLight then btn.BackgroundColor3 = Color3.fromRGB(240, 217, 181)
                else btn.BackgroundColor3 = Color3.fromRGB(181, 136, 99) end
            end
            if piece ~= "" and piece:sub(1,1) == "w" then
                btn.TextColor3 = Color3.fromRGB(255, 255, 255)
            else
                btn.TextColor3 = Color3.fromRGB(0, 0, 0)
            end
        end
    end
end

local function handleSquareClick(i)
    if selectedSquare == nil then
        if board[i] ~= "" and board[i]:sub(1,1) == sideToMove then
            selectedSquare = i
            highlightMoves = {}
            local moves = generateLegalMoves(board, sideToMove, castling, enPassant)
            for _, m in ipairs(moves) do
                if m.from == selectedSquare then highlightMoves[m.to] = true end
            end
            renderBoard()
        end
    else
        if i == selectedSquare then
            selectedSquare = nil; highlightMoves = {}; renderBoard()
        else
            local moves = generateLegalMoves(board, sideToMove, castling, enPassant)
            local chosen = nil
            for _, m in ipairs(moves) do
                if m.from == selectedSquare and m.to == i then
                    chosen = m; break
                end
            end
            if chosen then
                applyMove(board, chosen, castling, enPassant)
                sideToMove = sideToMove == "w" and "b" or "w"
                if sideToMove == "w" then fullmove = fullmove + 1 end
                selectedSquare = nil; highlightMoves = {}
                renderBoard()
                suggestBestMove()
            else
                local p = board[i]
                if p ~= "" and p:sub(1,1) == sideToMove then
                    selectedSquare = i
                    highlightMoves = {}
                    local mv = generateLegalMoves(board, sideToMove, castling, enPassant)
                    for _, m in ipairs(mv) do
                        if m.from == selectedSquare then highlightMoves[m.to] = true end
                    end
                    renderBoard()
                end
            end
        end
    end
end

-- Helper: attach tap handler using InputBegan (works on touch + mouse)
local function attachTap(btn, callback)
    btn.Active = true
    local lastTouch = 0
    btn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch then
            local now = tick()
            if now - lastTouch > 0.1 then
                lastTouch = now
                callback()
            end
        elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
            callback()
        end
    end)
end

for rank = 0, 7 do
    for file = 0, 7 do
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, CELL, 0, CELL)
        btn.Position = UDim2.new(0, file * CELL, 0, (7 - rank) * CELL)
        btn.Text = ""
        btn.TextSize = 26
        btn.Font = Enum.Font.GothamBold
        btn.TextColor3 = Color3.fromRGB(0, 0, 0)
        btn.BackgroundColor3 = Color3.fromRGB(240, 217, 181)
        btn.BorderSizePixel = 0
        btn.AutoButtonColor = false
        btn.Active = true
        btn.Selectable = true
        btn.ZIndex = 16
        btn.Parent = boardHolder
        local i = idx(file, rank)
        buttons[i] = btn

        local tstroke = Instance.new("UIStroke")
        tstroke.Color = Color3.fromRGB(0, 0, 0)
        tstroke.Thickness = 1
        tstroke.ApplyStrokeMode = Enum.ApplyStrokeMode.TextColorContext
        tstroke.Parent = btn

        attachTap(btn, function()
            handleSquareClick(i)
        end)
    end
end

print("[Chess] Board buttons ready")

-- ============================================================
-- Arrow
-- ============================================================
function cellCenter(i)
    local f, r = fromIdx(i)
    local x = f * CELL + CELL / 2
    local y = (7 - r) * CELL + CELL / 2
    return x, y
end

function clearArrow()
    arrowShaft.Visible = false
    arrowHead.Visible = false
end

function drawArrow(fromIdxNum, toIdxNum)
    clearArrow()
    local x1, y1 = cellCenter(fromIdxNum)
    local x2, y2 = cellCenter(toIdxNum)
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx*dx + dy*dy)
    if len < 1 then return end

    local startPad = CELL * 0.35
    local endPad = CELL * 0.45
    local sx = x1 + dx / len * startPad
    local sy = y1 + dy / len * startPad
    local ex = x2 - dx / len * endPad
    local ey = y2 - dy / len * endPad
    local shaftLen = math.sqrt((ex-sx)^2 + (ey-sy)^2)
    local angle = math.deg(math.atan2(dy, dx))

    arrowShaft.Size = UDim2.new(0, shaftLen, 0, 6)
    arrowShaft.Position = UDim2.new(0, (sx + ex) / 2, 0, (sy + ey) / 2)
    arrowShaft.Rotation = angle
    arrowShaft.Visible = true

    arrowHead.Size = UDim2.new(0, 14, 0, 14)
    arrowHead.Position = UDim2.new(0, x2 - dx / len * endPad, 0, y2 - dy / len * endPad)
    arrowHead.Rotation = angle + 45
    arrowHead.Visible = true
end

print("[Chess] Arrow ready")
-- ============================================================
-- Suggest + handlers
-- ============================================================
function suggestBestMove()
    if inCheck(board, sideToMove) then
        local moves = generateLegalMoves(board, sideToMove, castling, enPassant)
        if #moves == 0 then
            suggestLabel.Text = "Checkmate! " .. (sideToMove == "w" and "Black wins" or "White wins")
            clearArrow()
            return
        end
    end
    suggestLabel.Text = "Thinking..."
    task.wait(0.05)
    local move, val = findBestMove(board, sideToMove, castling, enPassant)
    if not move then
        suggestLabel.Text = "No legal moves (stalemate?)"
        clearArrow()
        return
    end
    local ff, fr = fromIdx(move.from)
    local tf, tr = fromIdx(move.to)
    local promo = move.promo and ("=" .. move.promo:upper()) or ""
    local castle = move.castle == "K" and " (O-O)" or (move.castle == "Q" and " (O-O-O)" or "")
    local ep = move.enPassant and " (ep)" or ""
    local prefix = (sideToMove == "w") and "White" or "Black"
    suggestLabel.Text = string.format("%s: %s -> %s%s%s%s", prefix, sqName(ff, fr), sqName(tf, tr), promo, castle, ep)
    drawArrow(move.from, move.to)
end

-- ============================================================
-- Logo toggle - BOTH Activated and InputBegan for maximum reliability
-- ============================================================
local function toggleBoard()
    print("[Chess] toggleBoard called")
    boardFrame.Visible = not boardFrame.Visible
    print("[Chess] Board visible = " .. tostring(boardFrame.Visible))
    if boardFrame.Visible then
        renderBoard()
        boardFrame.ZIndex = 10
    end
end

logoBtn.Activated:Connect(toggleBoard)
attachTap(logoBtn, toggleBoard)

closeBtn.Activated:Connect(function()
    boardFrame.Visible = false
end)
attachTap(closeBtn, function()
    boardFrame.Visible = false
end)

sideBtn.Activated:Connect(function()
    sideToMove = sideToMove == "w" and "b" or "w"
    sideBtn.Text = (sideToMove == "w") and "Side: White" or "Side: Black"
    selectedSquare = nil; highlightMoves = {}
    clearArrow()
    renderBoard()
    suggestBestMove()
end)
attachTap(sideBtn, function()
    sideToMove = sideToMove == "w" and "b" or "w"
    sideBtn.Text = (sideToMove == "w") and "Side: White" or "Side: Black"
    selectedSquare = nil; highlightMoves = {}
    clearArrow()
    renderBoard()
    suggestBestMove()
end)

clearArrowBtn.Activated:Connect(function()
    clearArrow()
end)
attachTap(clearArrowBtn, function()
    clearArrow()
end)

-- Keyboard shortcut "K" (PC)
UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if input.KeyCode == Enum.KeyCode.K then
        toggleBoard()
    end
end)

-- ============================================================
-- Init
-- ============================================================
renderBoard()
suggestLabel.Text = "Select a piece, then a target..."

print("[Chess] LOADED SUCCESSFULLY (v5 mobile)")
print("[Chess] Tap the CHESS button (top-left) or press K")
