-- ============================================================
-- Chess Helper | Delta Executor compatible
-- Small ♞ logo -> 8x8 board -> suggests best move
-- ============================================================

local CoreGui = game:GetService("CoreGui")

local parentGui = CoreGui
pcall(function()
    local _ = CoreGui:GetChildren()
end)
if not parentGui then
    parentGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
end

pcall(function()
    local old = parentGui:FindFirstChild("DeltaChessHelper")
    if old then old:Destroy() end
end)

-- ============================================================
-- 1. Main GUI
-- ============================================================
local gui = Instance.new("ScreenGui")
gui.Name = "DeltaChessHelper"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = parentGui

-- ♞ Logo button
local logoBtn = Instance.new("TextButton")
logoBtn.Name = "LogoBtn"
logoBtn.Size = UDim2.new(0, 54, 0, 54)
logoBtn.Position = UDim2.new(1, -70, 0, 80)
logoBtn.Text = "♞"
logoBtn.TextSize = 38
logoBtn.Font = Enum.Font.SourceSansBold
logoBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
logoBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
logoBtn.BorderSizePixel = 0
logoBtn.AutoButtonColor = true
logoBtn.Active = true
logoBtn.Draggable = true
logoBtn.Parent = gui

local logoCorner = Instance.new("UICorner")
logoCorner.CornerRadius = UDim.new(1, 0)
logoCorner.Parent = logoBtn

local logoStroke = Instance.new("UIStroke")
logoStroke.Color = Color3.fromRGB(120, 180, 255)
logoStroke.Thickness = 2
logoStroke.Parent = logoBtn

-- ============================================================
-- 2. Board window
-- ============================================================
local boardFrame = Instance.new("Frame")
boardFrame.Name = "BoardFrame"
boardFrame.Size = UDim2.new(0, 440, 0, 520)
boardFrame.Position = UDim2.new(0.5, -220, 0.5, -260)
boardFrame.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
boardFrame.BorderSizePixel = 0
boardFrame.Visible = false
boardFrame.Active = true
boardFrame.Draggable = true
boardFrame.Parent = gui

local frameCorner = Instance.new("UICorner")
frameCorner.CornerRadius = UDim.new(0, 12)
frameCorner.Parent = boardFrame

local frameStroke = Instance.new("UIStroke")
frameStroke.Color = Color3.fromRGB(80, 80, 100)
frameStroke.Thickness = 1.5
frameStroke.Parent = boardFrame

-- Title
local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -90, 0, 38)
title.Position = UDim2.new(0, 14, 0, 6)
title.Text = "♞ Chess Helper"
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.BackgroundTransparency = 1
title.Font = Enum.Font.SourceSansBold
title.TextSize = 20
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = boardFrame

-- Close button
local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 30, 0, 30)
closeBtn.Position = UDim2.new(1, -40, 0, 8)
closeBtn.Text = "✕"
closeBtn.TextSize = 16
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
closeBtn.BorderSizePixel = 0
closeBtn.Parent = boardFrame
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

-- ============================================================
-- 3. 8x8 Board grid
-- ============================================================
local boardHolder = Instance.new("Frame")
boardHolder.Size = UDim2.new(0, 400, 0, 400)
boardHolder.Position = UDim2.new(0, 20, 0, 50)
boardHolder.BackgroundTransparency = 1
boardHolder.Parent = boardFrame

local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.new(0, 50, 0, 50)
grid.CellPadding = UDim2.new(0, 0, 0, 0)
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = boardHolder

-- ============================================================
-- 4. Board state
-- ============================================================
-- index = rank*8 + file + 1  (rank 0 = bottom row, file 0 = a)
local board = {}
for i = 1, 64 do board[i] = "" end

local sideToMove = "w"
local castling = { wK = true, wQ = true, bK = true, bQ = true }
local enPassant = nil
local halfmove = 0
local fullmove = 1

local function idx(f, r) return r * 8 + f + 1 end
local function fromIdx(i) return (i - 1) % 8, math.floor((i - 1) / 8) end
local function inBounds(f, r) return f >= 0 and f <= 7 and r >= 0 and r <= 7 end
local FILES = "abcdefgh"
local function sqName(f, r) return FILES:sub(f+1, f+1) .. tostring(r + 1) end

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
            if n then
                f = f + n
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
        local f = FILES:find(parts[4]:sub(1,1)) - 1
        local r = tonumber(parts[4]:sub(2,2)) - 1
        if f and r then enPassant = { file = f, rank = r } end
    end
    halfmove = tonumber(parts[5] or "0") or 0
    fullmove = tonumber(parts[6] or "1") or 1
end

local function toFEN()
    local rows = {}
    for r = 7, 0, -1 do
        local row, empty = {}, 0
        for f = 0, 7 do
            local p = board[idx(f, r)]
            if p == "" then
                empty = empty + 1
            else
                if empty > 0 then table.insert(row, tostring(empty)); empty = 0 end
                local color, type = p:sub(1,1), p:sub(2,2)
                local ch = type
                if color == "w" then ch = type:upper() end
                table.insert(row, ch)
            end
        end
        if empty > 0 then table.insert(row, tostring(empty)) end
        table.insert(rows, table.concat(row))
    end
    local castStr = ""
    if castling.wK then castStr = castStr .. "K" end
    if castling.wQ then castStr = castStr .. "Q" end
    if castling.bK then castStr = castStr .. "k" end
    if castling.bQ then castStr = castStr .. "q" end
    if castStr == "" then castStr = "-" end
    local epStr = "-"
    if enPassant then epStr = sqName(enPassant.file, enPassant.rank) end
    return table.concat(rows, "/") .. " " .. sideToMove .. " " .. castStr .. " " .. epStr .. " " .. halfmove .. " " .. fullmove
end

setupFromFEN("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")

-- ============================================================
-- 5. Icons + board rendering
-- ============================================================
local ICONS = {
    wp = "♙", wn = "♘", wb = "♗", wr = "♖", wq = "♕", wk = "♔",
    bp = "♟", bn = "♞", bb = "♝", br = "♜", bq = "♛", bk = "♚",
}

local buttons = {}
local selectedSquare = nil
local highlightMoves = {}

local function renderBoard()
    for i = 1, 64 do
        local btn = buttons[i]
        local piece = board[i]
        btn.Text = piece ~= "" and ICONS[piece] or ""
        if selectedSquare == i then
            btn.BackgroundColor3 = Color3.fromRGB(120, 180, 255)
        elseif highlightMoves[i] then
            btn.BackgroundColor3 = Color3.fromRGB(150, 220, 150)
        else
            local f, r = fromIdx(i)
            local isLight = (f + r) % 2 == 1
            if isLight then
                btn.BackgroundColor3 = Color3.fromRGB(240, 217, 181)
            else
                btn.BackgroundColor3 = Color3.fromRGB(181, 136, 99)
            end
        end
    end
end

for rank = 0, 7 do
    for file = 0, 7 do
        local btn = Instance.new("TextButton")
        btn.LayoutOrder = (7 - rank) * 8 + file
        btn.Text = ""
        btn.TextSize = 34
        btn.Font = Enum.Font.SourceSansBold
        btn.TextColor3 = Color3.fromRGB(0, 0, 0)
        btn.BorderSizePixel = 0
        btn.AutoButtonColor = false
        btn.Parent = boardHolder
        buttons[idx(file, rank)] = btn

        btn.MouseButton1Click:Connect(function()
            if selectedSquare == nil then
                if board[idx(file, rank)] ~= "" then
                    selectedSquare = idx(file, rank)
                    highlightMoves = {}
                    local moves = generateLegalMoves(board, sideToMove, castling, enPassant)
                    for _, m in ipairs(moves) do
                        if m.from == selectedSquare then
                            highlightMoves[m.to] = true
                        end
                    end
                    renderBoard()
                end
            else
                if idx(file, rank) == selectedSquare then
                    selectedSquare = nil; highlightMoves = {}; renderBoard()
                else
                    local moves = generateLegalMoves(board, sideToMove, castling, enPassant)
                    local chosen = nil
                    for _, m in ipairs(moves) do
                        if m.from == selectedSquare and m.to == idx(file, rank) then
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
                        local p = board[idx(file, rank)]
                        if p ~= "" and p:sub(1,1) == sideToMove then
                            selectedSquare = idx(file, rank)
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
        end)
    end
end

-- ============================================================
-- 6. Suggestion box + buttons
-- ============================================================
local suggestLabel = Instance.new("TextLabel")
suggestLabel.Size = UDim2.new(1, -40, 0, 36)
suggestLabel.Position = UDim2.new(0, 20, 1, -46)
suggestLabel.BackgroundColor3 = Color3.fromRGB(50, 50, 62)
suggestLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
suggestLabel.Font = Enum.Font.SourceSansBold
suggestLabel.TextSize = 16
suggestLabel.Text = "Select a piece, then a target..."
suggestLabel.Parent = boardFrame
Instance.new("UICorner", suggestLabel).CornerRadius = UDim.new(0, 8)

local sideBtn = Instance.new("TextButton")
sideBtn.Size = UDim2.new(0, 130, 0, 26)
sideBtn.Position = UDim2.new(0, 20, 0, 458)
sideBtn.Text = "Side: White (switch)"
sideBtn.TextSize = 13
sideBtn.Font = Enum.Font.SourceSansBold
sideBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
sideBtn.BackgroundColor3 = Color3.fromRGB(70, 90, 130)
sideBtn.BorderSizePixel = 0
sideBtn.Parent = boardFrame
Instance.new("UICorner", sideBtn).CornerRadius = UDim.new(0, 6)

local copyFenBtn = Instance.new("TextButton")
copyFenBtn.Size = UDim2.new(0, 100, 0, 26)
copyFenBtn.Position = UDim2.new(1, -120, 0, 458)
copyFenBtn.Text = "📋 Copy FEN"
copyFenBtn.TextSize = 13
copyFenBtn.Font = Enum.Font.SourceSansBold
copyFenBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
copyFenBtn.BackgroundColor3 = Color3.fromRGB(70, 90, 130)
copyFenBtn.BorderSizePixel = 0
copyFenBtn.Parent = boardFrame
Instance.new("UICorner", copyFenBtn).CornerRadius = UDim.new(0, 6)

-- ============================================================
-- 7. Chess rules (full: castling, en passant, promotion)
-- ============================================================
local function pieceColor(p) return p:sub(1,1) end
local function pieceType(p) return p:sub(2,2) end

local function cloneBoard(b)
    local c = {}
    for i = 1, 64 do c[i] = b[i] end
    return c
end

local function cloneCastling(c)
    return { wK = c.wK, wQ = c.wQ, bK = c.bK, bQ = c.bQ }
end

local function isSquareAttacked(b, f, r, attackerColor)
    for _, d in ipairs({{1,2},{2,1},{-1,2},{-2,1},{1,-2},{2,-1},{-1,-2},{-2,-1}}) do
        local tf, tr = f + d[1], r + d[2]
        if inBounds(tf, tr) then
            local p = b[idx(tf, tr)]
            if p ~= "" and pieceColor(p) == attackerColor and pieceType(p) == "n" then
                return true
            end
        end
    end
    local pawnFromRank = r - ((attackerColor == "w") and 1 or -1)
    for _, df in ipairs({-1, 1}) do
        local tf = f + df
        if inBounds(tf, pawnFromRank) then
            local p = b[idx(tf, pawnFromRank)]
            if p ~= "" and pieceColor(p) == attackerColor and pieceType(p) == "p" then
                return true
            end
        end
    end
    for df = -1, 1 do
        for dr = -1, 1 do
            if not (df == 0 and dr == 0) then
                local tf, tr = f + df, r + dr
                if inBounds(tf, tr) then
                    local p = b[idx(tf, tr)]
                    if p ~= "" and pieceColor(p) == attackerColor and pieceType(p) == "k" then
                        return true
                    end
                end
            end
        end
    end
    for _, d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
        local tf, tr = f + d[1], r + d[2]
        while inBounds(tf, tr) do
            local p = b[idx(tf, tr)]
            if p ~= "" then
                if pieceColor(p) == attackerColor and (pieceType(p) == "r" or pieceType(p) == "q") then
                    return true
                end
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
                if pieceColor(p) == attackerColor and (pieceType(p) == "b" or pieceType(p) == "q") then
                    return true
                end
                break
            end
            tf, tr = tf + d[1], tr + d[2]
        end
    end
    return false
end

local function findKing(b, color)
    for i = 1, 64 do
        local p = b[i]
        if p ~= "" and p:sub(1,1) == color and p:sub(2,2) == "k" then
            local f, r = fromIdx(i)
            return f, r
        end
    end
    return nil, nil
end

local function inCheck(b, color, castlingTbl, epTbl)
    local f, r = findKing(b, color)
    if not f then return false end
    local opp = (color == "w") and "b" or "w"
    return isSquareAttacked(b, f, r, opp)
end

local function generatePseudoMoves(b, color, castlingTbl, epTbl)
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
                        for _, pr in ipairs({"q","r","b","n"}) do
                            add(f, r + dir, { promo = pr })
                        end
                    else
                        add(f, r + dir)
                    end
                    if r == startRank and b[idx(f, r + 2*dir)] == "" then
                        add(f, r + 2*dir, { doublePawn = true })
                    end
                end
                for _, df in ipairs({-1, 1}) do
                    local tf, tr = f + df, r + dir
                    if inBounds(tf, tr) then
                        local target = b[idx(tf, tr)]
                        if target ~= "" and pieceColor(target) ~= color then
                            if tr == promoRank then
                                for _, pr in ipairs({"q","r","b","n"}) do
                                    add(tf, tr, { promo = pr })
                                end
                            else
                                add(tf, tr)
                            end
                        elseif target == "" and epTbl and epTbl.file == tf and epTbl.rank == tr then
                            add(tf, tr, { enPassant = true })
                        end
                    end
                end
            elseif t == "n" then
                for _, d in ipairs({{1,2},{2,1},{-1,2},{-2,1},{1,-2},{2,-1},{-1,-2},{-2,-1}}) do
                    add(f + d[1], r + d[2])
                end
            elseif t == "b" or t == "r" or t == "q" then
                local dirs
                if t == "b" then dirs = {{1,1},{1,-1},{-1,1},{-1,-1}}
                elseif t == "r" then dirs = {{1,0},{-1,0},{0,1},{0,-1}}
                else dirs = {{1,1},{1,-1},{-1,1},{-1,-1},{1,0},{-1,0},{0,1},{0,-1}} end
                for _, d in ipairs(dirs) do
                    local tf, tr = f + d[1], r + d[2]
                    while inBounds(tf, tr) do
                        local target = b[idx(tf, tr)]
                        if target == "" then
                            table.insert(moves, { from = i, to = idx(tf, tr) })
                        else
                            if pieceColor(target) ~= color then
                                table.insert(moves, { from = i, to = idx(tf, tr) })
                            end
                            break
                        end
                        tf, tr = tf + d[1], tr + d[2]
                    end
                end
            elseif t == "k" then
                for df = -1, 1 do
                    for dr = -1, 1 do
                        if not (df == 0 and dr == 0) then
                            add(f + df, r + dr)
                        end
                    end
                end
                if color == "w" and r == 0 and f == 4 then
                    if castlingTbl.wK and b[idx(5,0)] == "" and b[idx(6,0)] == "" and pieceType(b[idx(7,0)]) == "r" then
                        if not isSquareAttacked(b, 4, 0, "b") and not isSquareAttacked(b, 5, 0, "b") and not isSquareAttacked(b, 6, 0, "b") then
                            table.insert(moves, { from = i, to = idx(6,0), castle = "K" })
                        end
                    end
                    -- ============================================================
-- Chess Helper | Delta Executor compatible
-- Small ♞ logo -> 8x8 board -> suggests best move
-- ============================================================

local CoreGui = game:GetService("CoreGui")

local parentGui = CoreGui
pcall(function()
    local _ = CoreGui:GetChildren()
end)
if not parentGui then
    parentGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
end

pcall(function()
    local old = parentGui:FindFirstChild("DeltaChessHelper")
    if old then old:Destroy() end
end)

-- ============================================================
-- 1. Main GUI
-- ============================================================
local gui = Instance.new("ScreenGui")
gui.Name = "DeltaChessHelper"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = parentGui

-- ♞ Logo button
local logoBtn = Instance.new("TextButton")
logoBtn.Name = "LogoBtn"
logoBtn.Size = UDim2.new(0, 54, 0, 54)
logoBtn.Position = UDim2.new(1, -70, 0, 80)
logoBtn.Text = "♞"
logoBtn.TextSize = 38
logoBtn.Font = Enum.Font.SourceSansBold
logoBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
logoBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
logoBtn.BorderSizePixel = 0
logoBtn.AutoButtonColor = true
logoBtn.Active = true
logoBtn.Draggable = true
logoBtn.Parent = gui

local logoCorner = Instance.new("UICorner")
logoCorner.CornerRadius = UDim.new(1, 0)
logoCorner.Parent = logoBtn

local logoStroke = Instance.new("UIStroke")
logoStroke.Color = Color3.fromRGB(120, 180, 255)
logoStroke.Thickness = 2
logoStroke.Parent = logoBtn

-- ============================================================
-- 2. Board window
-- ============================================================
local boardFrame = Instance.new("Frame")
boardFrame.Name = "BoardFrame"
boardFrame.Size = UDim2.new(0, 440, 0, 520)
boardFrame.Position = UDim2.new(0.5, -220, 0.5, -260)
boardFrame.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
boardFrame.BorderSizePixel = 0
boardFrame.Visible = false
boardFrame.Active = true
boardFrame.Draggable = true
boardFrame.Parent = gui

local frameCorner = Instance.new("UICorner")
frameCorner.CornerRadius = UDim.new(0, 12)
frameCorner.Parent = boardFrame

local frameStroke = Instance.new("UIStroke")
frameStroke.Color = Color3.fromRGB(80, 80, 100)
frameStroke.Thickness = 1.5
frameStroke.Parent = boardFrame

-- Title
local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -90, 0, 38)
title.Position = UDim2.new(0, 14, 0, 6)
title.Text = "♞ Chess Helper"
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.BackgroundTransparency = 1
title.Font = Enum.Font.SourceSansBold
title.TextSize = 20
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = boardFrame

-- Close button
local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 30, 0, 30)
closeBtn.Position = UDim2.new(1, -40, 0, 8)
closeBtn.Text = "✕"
closeBtn.TextSize = 16
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
closeBtn.BorderSizePixel = 0
closeBtn.Parent = boardFrame
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

-- ============================================================
-- 3. 8x8 Board grid
-- ============================================================
local boardHolder = Instance.new("Frame")
boardHolder.Size = UDim2.new(0, 400, 0, 400)
boardHolder.Position = UDim2.new(0, 20, 0, 50)
boardHolder.BackgroundTransparency = 1
boardHolder.Parent = boardFrame

local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.new(0, 50, 0, 50)
grid.CellPadding = UDim2.new(0, 0, 0, 0)
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = boardHolder

-- ============================================================
-- 4. Board state
-- ============================================================
-- index = rank*8 + file + 1  (rank 0 = bottom row, file 0 = a)
local board = {}
for i = 1, 64 do board[i] = "" end

local sideToMove = "w"
local castling = { wK = true, wQ = true, bK = true, bQ = true }
local enPassant = nil
local halfmove = 0
local fullmove = 1

local function idx(f, r) return r * 8 + f + 1 end
local function fromIdx(i) return (i - 1) % 8, math.floor((i - 1) / 8) end
local function inBounds(f, r) return f >= 0 and f <= 7 and r >= 0 and r <= 7 end
local FILES = "abcdefgh"
local function sqName(f, r) return FILES:sub(f+1, f+1) .. tostring(r + 1) end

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
            if n then
                f = f + n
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
        local f = FILES:find(parts[4]:sub(1,1)) - 1
        local r = tonumber(parts[4]:sub(2,2)) - 1
        if f and r then enPassant = { file = f, rank = r } end
    end
    halfmove = tonumber(parts[5] or "0") or 0
    fullmove = tonumber(parts[6] or "1") or 1
end

local function toFEN()
    local rows = {}
    for r = 7, 0, -1 do
        local row, empty = {}, 0
        for f = 0, 7 do
            local p = board[idx(f, r)]
            if p == "" then
                empty = empty + 1
            else
                if empty > 0 then table.insert(row, tostring(empty)); empty = 0 end
                local color, type = p:sub(1,1), p:sub(2,2)
                local ch = type
                if color == "w" then ch = type:upper() end
                table.insert(row, ch)
            end
        end
        if empty > 0 then table.insert(row, tostring(empty)) end
        table.insert(rows, table.concat(row))
    end
    local castStr = ""
    if castling.wK then castStr = castStr .. "K" end
    if castling.wQ then castStr = castStr .. "Q" end
    if castling.bK then castStr = castStr .. "k" end
    if castling.bQ then castStr = castStr .. "q" end
    if castStr == "" then castStr = "-" end
    local epStr = "-"
    if enPassant then epStr = sqName(enPassant.file, enPassant.rank) end
    return table.concat(rows, "/") .. " " .. sideToMove .. " " .. castStr .. " " .. epStr .. " " .. halfmove .. " " .. fullmove
end

setupFromFEN("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")

-- ============================================================
-- 5. Icons + board rendering
-- ============================================================
local ICONS = {
    wp = "♙", wn = "♘", wb = "♗", wr = "♖", wq = "♕", wk = "♔",
    bp = "♟", bn = "♞", bb = "♝", br = "♜", bq = "♛", bk = "♚",
}

local buttons = {}
local selectedSquare = nil
local highlightMoves = {}

local function renderBoard()
    for i = 1, 64 do
        local btn = buttons[i]
        local piece = board[i]
        btn.Text = piece ~= "" and ICONS[piece] or ""
        if selectedSquare == i then
            btn.BackgroundColor3 = Color3.fromRGB(120, 180, 255)
        elseif highlightMoves[i] then
            btn.BackgroundColor3 = Color3.fromRGB(150, 220, 150)
        else
            local f, r = fromIdx(i)
            local isLight = (f + r) % 2 == 1
            if isLight then
                btn.BackgroundColor3 = Color3.fromRGB(240, 217, 181)
            else
                btn.BackgroundColor3 = Color3.fromRGB(181, 136, 99)
            end
        end
    end
end

for rank = 0, 7 do
    for file = 0, 7 do
        local btn = Instance.new("TextButton")
        btn.LayoutOrder = (7 - rank) * 8 + file
        btn.Text = ""
        btn.TextSize = 34
        btn.Font = Enum.Font.SourceSansBold
        btn.TextColor3 = Color3.fromRGB(0, 0, 0)
        btn.BorderSizePixel = 0
        btn.AutoButtonColor = false
        btn.Parent = boardHolder
        buttons[idx(file, rank)] = btn

        btn.MouseButton1Click:Connect(function()
            if selectedSquare == nil then
                if board[idx(file, rank)] ~= "" then
                    selectedSquare = idx(file, rank)
                    highlightMoves = {}
                    local moves = generateLegalMoves(board, sideToMove, castling, enPassant)
                    for _, m in ipairs(moves) do
                        if m.from == selectedSquare then
                            highlightMoves[m.to] = true
                        end
                    end
                    renderBoard()
                end
            else
                if idx(file, rank) == selectedSquare then
                    selectedSquare = nil; highlightMoves = {}; renderBoard()
                else
                    local moves = generateLegalMoves(board, sideToMove, castling, enPassant)
                    local chosen = nil
                    for _, m in ipairs(moves) do
                        if m.from == selectedSquare and m.to == idx(file, rank) then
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
                        local p = board[idx(file, rank)]
                        if p ~= "" and p:sub(1,1) == sideToMove then
                            selectedSquare = idx(file, rank)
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
        end)
    end
end

-- ============================================================
-- 6. Suggestion box + buttons
-- ============================================================
local suggestLabel = Instance.new("TextLabel")
suggestLabel.Size = UDim2.new(1, -40, 0, 36)
suggestLabel.Position = UDim2.new(0, 20, 1, -46)
suggestLabel.BackgroundColor3 = Color3.fromRGB(50, 50, 62)
suggestLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
suggestLabel.Font = Enum.Font.SourceSansBold
suggestLabel.TextSize = 16
suggestLabel.Text = "Select a piece, then a target..."
suggestLabel.Parent = boardFrame
Instance.new("UICorner", suggestLabel).CornerRadius = UDim.new(0, 8)

local sideBtn = Instance.new("TextButton")
sideBtn.Size = UDim2.new(0, 130, 0, 26)
sideBtn.Position = UDim2.new(0, 20, 0, 458)
sideBtn.Text = "Side: White (switch)"
sideBtn.TextSize = 13
sideBtn.Font = Enum.Font.SourceSansBold
sideBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
sideBtn.BackgroundColor3 = Color3.fromRGB(70, 90, 130)
sideBtn.BorderSizePixel = 0
sideBtn.Parent = boardFrame
Instance.new("UICorner", sideBtn).CornerRadius = UDim.new(0, 6)

local copyFenBtn = Instance.new("TextButton")
copyFenBtn.Size = UDim2.new(0, 100, 0, 26)
copyFenBtn.Position = UDim2.new(1, -120, 0, 458)
copyFenBtn.Text = "📋 Copy FEN"
copyFenBtn.TextSize = 13
copyFenBtn.Font = Enum.Font.SourceSansBold
copyFenBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
copyFenBtn.BackgroundColor3 = Color3.fromRGB(70, 90, 130)
copyFenBtn.BorderSizePixel = 0
copyFenBtn.Parent = boardFrame
Instance.new("UICorner", copyFenBtn).CornerRadius = UDim.new(0, 6)

-- ============================================================
-- 7. Chess rules (full: castling, en passant, promotion)
-- ============================================================
local function pieceColor(p) return p:sub(1,1) end
local function pieceType(p) return p:sub(2,2) end

local function cloneBoard(b)
    local c = {}
    for i = 1, 64 do c[i] = b[i] end
    return c
end

local function cloneCastling(c)
    return { wK = c.wK, wQ = c.wQ, bK = c.bK, bQ = c.bQ }
end

local function isSquareAttacked(b, f, r, attackerColor)
    for _, d in ipairs({{1,2},{2,1},{-1,2},{-2,1},{1,-2},{2,-1},{-1,-2},{-2,-1}}) do
        local tf, tr = f + d[1], r + d[2]
        if inBounds(tf, tr) then
            local p = b[idx(tf, tr)]
            if p ~= "" and pieceColor(p) == attackerColor and pieceType(p) == "n" then
                return true
            end
        end
    end
    local pawnFromRank = r - ((attackerColor == "w") and 1 or -1)
    for _, df in ipairs({-1, 1}) do
        local tf = f + df
        if inBounds(tf, pawnFromRank) then
            local p = b[idx(tf, pawnFromRank)]
            if p ~= "" and pieceColor(p) == attackerColor and pieceType(p) == "p" then
                return true
            end
        end
    end
    for df = -1, 1 do
        for dr = -1, 1 do
            if not (df == 0 and dr == 0) then
                local tf, tr = f + df, r + dr
                if inBounds(tf, tr) then
                    local p = b[idx(tf, tr)]
                    if p ~= "" and pieceColor(p) == attackerColor and pieceType(p) == "k" then
                        return true
                    end
                end
            end
        end
    end
    for _, d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
        local tf, tr = f + d[1], r + d[2]
        while inBounds(tf, tr) do
            local p = b[idx(tf, tr)]
            if p ~= "" then
                if pieceColor(p) == attackerColor and (pieceType(p) == "r" or pieceType(p) == "q") then
                    return true
                end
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
                if pieceColor(p) == attackerColor and (pieceType(p) == "b" or pieceType(p) == "q") then
                    return true
                end
                break
            end
            tf, tr = tf + d[1], tr + d[2]
        end
    end
    return false
end

local function findKing(b, color)
    for i = 1, 64 do
        local p = b[i]
        if p ~= "" and p:sub(1,1) == color and p:sub(2,2) == "k" then
            local f, r = fromIdx(i)
            return f, r
        end
    end
    return nil, nil
end

local function inCheck(b, color, castlingTbl, epTbl)
    local f, r = findKing(b, color)
    if not f then return false end
    local opp = (color == "w") and "b" or "w"
    return isSquareAttacked(b, f, r, opp)
end

local function generatePseudoMoves(b, color, castlingTbl, epTbl)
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
                        for _, pr in ipairs({"q","r","b","n"}) do
                            add(f, r + dir, { promo = pr })
                        end
                    else
                        add(f, r + dir)
                    end
                    if r == startRank and b[idx(f, r + 2*dir)] == "" then
                        add(f, r + 2*dir, { doublePawn = true })
                    end
                end
                for _, df in ipairs({-1, 1}) do
                    local tf, tr = f + df, r + dir
                    if inBounds(tf, tr) then
                        local target = b[idx(tf, tr)]
                        if target ~= "" and pieceColor(target) ~= color then
                            if tr == promoRank then
                                for _, pr in ipairs({"q","r","b","n"}) do
                                    add(tf, tr, { promo = pr })
                                end
                            else
                                add(tf, tr)
                            end
                        elseif target == "" and epTbl and epTbl.file == tf and epTbl.rank == tr then
                            add(tf, tr, { enPassant = true })
                        end
                    end
                end
            elseif t == "n" then
                for _, d in ipairs({{1,2},{2,1},{-1,2},{-2,1},{1,-2},{2,-1},{-1,-2},{-2,-1}}) do
                    add(f + d[1], r + d[2])
                end
            elseif t == "b" or t == "r" or t == "q" then
                local dirs
                if t == "b" then dirs = {{1,1},{1,-1},{-1,1},{-1,-1}}
                elseif t == "r" then dirs = {{1,0},{-1,0},{0,1},{0,-1}}
                else dirs = {{1,1},{1,-1},{-1,1},{-1,-1},{1,0},{-1,0},{0,1},{0,-1}} end
                for _, d in ipairs(dirs) do
                    local tf, tr = f + d[1], r + d[2]
                    while inBounds(tf, tr) do
                        local target = b[idx(tf, tr)]
                        if target == "" then
                            table.insert(moves, { from = i, to = idx(tf, tr) })
                        else
                            if pieceColor(target) ~= color then
                                table.insert(moves, { from = i, to = idx(tf, tr) })
                            end
                            break
                        end
                        tf, tr = tf + d[1], tr + d[2]
                    end
                end
            elseif t == "k" then
                for df = -1, 1 do
                    for dr = -1, 1 do
                        if not (df == 0 and dr == 0) then
                            add(f + df, r + dr)
                        end
                    end
                end
                if color == "w" and r == 0 and f == 4 then
                    if castlingTbl.wK and b[idx(5,0)] == "" and b[idx(6,0)] == "" and pieceType(b[idx(7,0)]) == "r" then
                        if not isSquareAttacked(b, 4, 0, "b") and not isSquareAttacked(b, 5, 0, "b") and not isSquareAttacked(b, 6, 0, "b") then
                            table.insert(moves, { from = i, to = idx(6,0), castle = "K" })
                        end
                                        end
