-- ============================================================
-- RoChess Helper v19 | Fixed arrows using game's setArrow signature
-- ============================================================
print("[RoChess v19] START")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer

local function safeRequire(parent, name)
    local ok, mod = pcall(function()
        local m = parent:WaitForChild(name, 10)
        if not m then return nil end
        return require(m)
    end)
    if ok then return mod end
    warn("[RoChess v19] Failed to require " .. name)
    return nil
end

local Chess = ReplicatedStorage:FindFirstChild("Chess")
if not Chess then
    warn("[RoChess v19] Chess module not found.")
    return
end

local Engine = safeRequire(Chess, "Engine")
local Bot = safeRequire(Chess, "Bot")
local VortexBot = safeRequire(Chess, "VortexBot")

local Client = ReplicatedStorage:FindFirstChild("ChessClient")
local App = Client and safeRequire(Client, "App")
if not App then
    warn("[RoChess v19] ChessClient.App not found.")
    return
end

-- ============================================================
-- Board state (0-63, 0=a8, 63=h1)
-- ============================================================
local board = {}
for i = 0, 63 do board[i] = "" end
local sideToMove = "w"
local castling = "KQkq"
local enPassant = -1

local START_BACK = "RNBQKBNR"

local function newGameState()
    local st = { b = {}, side = "w", castling = "KQkq", ep = -1 }
    for i = 0, 63 do st.b[i] = "" end
    for f = 0, 7 do
        st.b[f] = START_BACK:sub(f+1, f+1):lower()
        st.b[8 + f] = "p"
        st.b[48 + f] = "P"
        st.b[56 + f] = START_BACK:sub(f+1, f+1)
    end
    return st
end

local function uciSquare(u, pos)
    local f = string.byte(u, pos) - 97
    local r = tonumber(u:sub(pos+1, pos+1))
    if not f or not r or f < 0 or f > 7 or r < 1 or r > 8 then return nil end
    return (8 - r) * 8 + f
end

local function stateFromUcis(ucis)
    local st = newGameState()
    for _, u in ipairs(ucis) do
        if type(u) ~= "string" or #u < 4 then return nil end
        local from, to = uciSquare(u, 1), uciSquare(u, 3)
        if not from or not to then return nil end
        local piece = st.b[from]
        if piece == "" then return nil end
        local color = piece:upper() == piece and "w" or "b"
        local pt = piece:upper()
        st.b[to] = piece
        st.b[from] = ""
        if pt == "P" and math.abs((to % 8) - (from % 8)) == 1 then
            local capSq = to + (color == "w" and 8 or -8)
            st.b[capSq] = ""
        end
        if pt == "P" and math.abs(math.floor(to / 8) - math.floor(from / 8)) == 2 then
            st.ep = from + (color == "w" and -8 or 8)
        else
            st.ep = -1
        end
        if pt == "K" and math.abs((to % 8) - (from % 8)) == 2 then
            if to % 8 == 6 then
                st.b[from + 1] = st.b[from + 3]
                st.b[from + 3] = ""
            elseif to % 8 == 2 then
                st.b[from - 1] = st.b[from - 4]
                st.b[from - 4] = ""
            end
        end
        if #u >= 5 then
            local pr = u:sub(5,5):lower()
            if pr == "q" or pr == "r" or pr == "b" or pr == "n" then
                st.b[to] = color == "w" and pr:upper() or pr
            end
        end
        st.side = color == "w" and "b" or "w"
    end
    return st
end

local function syncState()
    local s = App.session
    if not s then return false end
    local ucis = s.ucis
    if type(ucis) ~= "table" then return false end
    local st = stateFromUcis(ucis)
    if not st then return false end
    board = st.b
    sideToMove = st.side
    castling = st.castling
    enPassant = st.ep
    return true
end

print("[RoChess v19] Part 1 ready")
-- ============================================================
-- Local negamax engine
-- ============================================================
local VALUES = { P=100, N=320, B=330, R=500, Q=900, K=0 }

local PST = {
    P = { 0,0,0,0,0,0,0,0, 50,50,50,50,50,50,50,50, 10,10,20,30,30,20,10,10, 5,5,10,25,25,10,5,5, 0,0,0,20,20,0,0,0, 5,-5,-10,0,0,-10,-5,5, 5,10,10,-20,-20,10,10,5, 0,0,0,0,0,0,0,0 },
    N = { -50,-40,-30,-30,-30,-30,-40,-50, -40,-20,0,0,0,0,-20,-40, -30,0,10,15,15,10,0,-30, -30,5,15,20,20,15,5,-30, -30,0,15,20,20,15,0,-30, -30,5,10,15,15,10,5,-30, -40,-20,0,5,5,0,-20,-40, -50,-40,-30,-30,-30,-30,-40,-50 },
    B = { -20,-10,-10,-10,-10,-10,-10,-20, -10,0,0,0,0,0,0,-10, -10,0,5,10,10,5,0,-10, -10,5,5,10,10,5,5,-10, -10,0,10,10,10,10,0,-10, -10,10,10,10,10,10,10,-10, -10,5,0,0,0,0,5,-10, -20,-10,-10,-10,-10,-10,-10,-20 },
    R = { 0,0,0,0,0,0,0,0, 5,10,10,10,10,10,10,5, -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5, 0,0,0,5,5,0,0,0 },
    Q = { -20,-10,-10,-5,-5,-10,-10,-20, -10,0,0,0,0,0,0,-10, -10,0,5,5,5,5,0,-10, -5,0,5,5,5,5,0,-5, 0,0,5,5,5,5,0,-5, -10,5,5,5,5,5,0,-10, -10,0,5,0,0,0,0,-10, -20,-10,-10,-5,-5,-10,-10,-20 },
    K = { -30,-40,-40,-50,-50,-40,-40,-30, -30,-40,-40,-50,-50,-40,-40,-30, -30,-40,-40,-50,-50,-40,-40,-30, -30,-40,-40,-50,-50,-40,-40,-30, -20,-30,-30,-40,-40,-30,-30,-20, -10,-20,-20,-20,-20,-20,-20,-10, 20,20,0,0,0,0,20,20,20,30,10,0,0,10,30,20 },
}

local KNIGHT_D = { {1,2},{2,1},{2,-1},{1,-2},{-1,-2},{-2,-1},{-2,1},{-1,2} }
local KING_D = { {1,0},{1,1},{0,1},{-1,1},{-1,0},{-1,-1},{0,-1},{1,-1} }
local BISHOP_D = { {1,1},{1,-1},{-1,1},{-1,-1} }
local ROOK_D = { {1,0},{-1,0},{0,1},{0,-1} }

local function fileOf(i) return i % 8 end
local function rankOf(i) return math.floor(i / 8) end
local function sq(f, r) return r * 8 + f end
local function isWhitePiece(p) return p ~= nil and p ~= "" and p:upper() == p end
local function colorOf(p) return isWhitePiece(p) and "w" or "b" end
local function enemySide(c) return c == "w" and "b" or "w" end

local function IsAttacked(st, target, bySide)
    local b = st.b
    local tf, tr = fileOf(target), rankOf(target)
    local pr = bySide == "w" and (tr + 1) or (tr - 1)
    if pr >= 0 and pr < 8 then
        for _, df in ipairs({ -1, 1 }) do
            local nf = tf + df
            if nf >= 0 and nf < 8 and b[sq(nf, pr)] == (bySide == "w" and "P" or "p") then return true end
        end
    end
    for _, d in ipairs(KNIGHT_D) do
        local nf, nr = tf + d[1], tr + d[2]
        if nf >= 0 and nf < 8 and nr >= 0 and nr < 8 and b[sq(nf, nr)] == (bySide == "w" and "N" or "n") then return true end
    end
    for _, d in ipairs(KING_D) do
        local nf, nr = tf + d[1], tr + d[2]
        if nf >= 0 and nf < 8 and nr >= 0 and nr < 8 and b[sq(nf, nr)] == (bySide == "w" and "K" or "k") then return true end
    end
    for _, d in ipairs(BISHOP_D) do
        local nf, nr = tf + d[1], tr + d[2]
        while nf >= 0 and nf < 8 and nr >= 0 and nr < 8 do
            local p = b[sq(nf, nr)]
            if p ~= "" then
                if colorOf(p) == bySide then
                    local u = p:upper()
                    if u == "B" or u == "Q" then return true end
                end
                break
            end
            nf = nf + d[1]; nr = nr + d[2]
        end
    end
    for _, d in ipairs(ROOK_D) do
        local nf, nr = tf + d[1], tr + d[2]
        while nf >= 0 and nf < 8 and nr >= 0 and nr < 8 do
            local p = b[sq(nf, nr)]
            if p ~= "" then
                if colorOf(p) == bySide then
                    local u = p:upper()
                    if u == "R" or u == "Q" then return true end
                end
                break
            end
            nf = nf + d[1]; nr = nr + d[2]
        end
    end
    return false
end

local function findKing(st, side)
    local k = side == "w" and "K" or "k"
    for i = 0, 63 do if st.b[i] == k then return i end end
    return -1
end

local function genPseudo(st, capturesOnly)
    local b = st.b
    local side = st.side
    local moves = {}
    for i = 0, 63 do
        local p = b[i]
        if p ~= "" and colorOf(p) == side then
            local u = p:upper()
            local f, r = fileOf(i), rankOf(i)
            if u == "P" then
                local dir = side == "w" and -1 or 1
                local startRank = side == "w" and 6 or 1
                local promoRank = side == "w" and 0 or 7
                local oneR = r + dir
                if oneR >= 0 and oneR < 8 then
                    local one = sq(f, oneR)
                    if b[one] == "" then
                        if not capturesOnly then
                            if oneR == promoRank then
                                for _, pr in ipairs({"Q","R","B","N"}) do
                                    table.insert(moves, { from=i, to=one, captured="", promo=side=="w" and pr or pr:lower(), flags="promo" })
                                end
                            else
                                table.insert(moves, { from=i, to=one, captured="", promo="", flags="" })
                            end
                        end
                        if r == startRank then
                            local two = sq(f, r + 2 * dir)
                            if b[two] == "" then
                                table.insert(moves, { from=i, to=two, captured="", promo="", flags="double" })
                            end
                        end
                    end
                    for _, df in ipairs({ -1, 1 }) do
                        local nf = f + df
                        if nf >= 0 and nf < 8 then
                            local t = sq(nf, oneR)
                            local tp = b[t]
                            if tp ~= "" and colorOf(tp) ~= side then
                                if oneR == promoRank then
                                    for _, pr in ipairs({"Q","R","B","N"}) do
                                        table.insert(moves, { from=i, to=t, captured=tp, promo=side=="w" and pr or pr:lower(), flags="promo" })
                                    end
                                else
                                    table.insert(moves, { from=i, to=t, captured=tp, promo="", flags="" })
                                end
                            elseif t == st.ep and tp == "" then
                                table.insert(moves, { from=i, to=t, captured=side=="w" and "p" or "P", promo="", flags="ep" })
                            end
                        end
                    end
                end
            elseif u == "N" or u == "K" then
                for _, d in ipairs(u == "N" and KNIGHT_D or KING_D) do
                    local nf, nr = f + d[1], r + d[2]
                    if nf >= 0 and nf < 8 and nr >= 0 and nr < 8 then
                        local t = sq(nf, nr)
                        local tp = b[t]
                        if tp == "" then
                            if not capturesOnly then
                                table.insert(moves, { from=i, to=t, captured="", promo="", flags="" })
                            end
                        elseif colorOf(tp) ~= side then
                            table.insert(moves, { from=i, to=t, captured=tp, promo="", flags="" })
                        end
                    end
                end
            elseif u == "B" or u == "R" or u == "Q" then
                local dirs = {}
                if u == "B" or u == "Q" then for _, d in ipairs(BISHOP_D) do table.insert(dirs, d) end end
                if u == "R" or u == "Q" then for _, d in ipairs(ROOK_D) do table.insert(dirs, d) end end
                for _, d in ipairs(dirs) do
                    local nf, nr = f + d[1], r + d[2]
                    while nf >= 0 and nf < 8 and nr >= 0 and nr < 8 do
                        local t = sq(nf, nr)
                        local tp = b[t]
                        if tp == "" then
                            if not capturesOnly then
                                table.insert(moves, { from=i, to=t, captured="", promo="", flags="" })
                            end
                        else
                            if colorOf(tp) ~= side then
                                table.insert(moves, { from=i, to=t, captured=tp, promo="", flags="" })
                            end
                            break
                        end
                        nf = nf + d[1]; nr = nr + d[2]
                    end
                end
            end
        end
    end
    if not capturesOnly then
        local b2 = st.b
        local opp = enemySide(side)
        if side == "w" and b2[60] == "K" then
            if st.castling:find("K") and b2[61] == "" and b2[62] == "" and b2[63] == "R"
               and not IsAttacked(st, 60, opp) and not IsAttacked(st, 61, opp) and not IsAttacked(st, 62, opp) then
                table.insert(moves, { from=60, to=62, captured="", promo="", flags="castle" })
            end
            if st.castling:find("Q") and b2[59] == "" and b2[58] == "" and b2[57] == "" and b2[56] == "R"
               and not IsAttacked(st, 60, opp) and not IsAttacked(st, 59, opp) and not IsAttacked(st, 58, opp) then
                table.insert(moves, { from=60, to=58, captured="", promo="", flags="castle" })
            end
        elseif side == "b" and b2[4] == "k" then
            if st.castling:find("k") and b2[5] == "" and b2[6] == "" and b2[7] == "r"
               and not IsAttacked(st, 4, opp) and not IsAttacked(st, 5, opp) and not IsAttacked(st, 6, opp) then
                table.insert(moves, { from=4, to=6, captured="", promo="", flags="castle" })
            end
            if st.castling:find("q") and b2[3] == "" and b2[2] == "" and b2[1] == "" and b2[0] == "r"
               and not IsAttacked(st, 4, opp) and not IsAttacked(st, 3, opp) and not IsAttacked(st, 2, opp) then
                table.insert(moves, { from=4, to=2, captured="", promo="", flags="castle" })
            end
        end
    end
    return moves
end

local function makeMove(st, m)
    local b = st.b
    local undo = { captured = b[m.to], cf = -1, castling = st.castling, ep = st.ep, moved = b[m.from] }
    local p = b[m.from]
    if m.flags == "ep" then
        local capSq = m.to + (st.side == "w" and 8 or -8)
        undo.captured = b[capSq]
        undo.cf = capSq
        b[capSq] = ""
    end
    b[m.to] = m.promo ~= "" and m.promo or p
    b[m.from] = ""
    if m.flags == "castle" then
        if m.to == 62 then b[61] = b[63]; b[63] = ""
        elseif m.to == 58 then b[59] = b[56]; b[56] = ""
        elseif m.to == 6 then b[5] = b[7]; b[7] = ""
        elseif m.to == 2 then b[3] = b[0]; b[0] = "" end
    end
    local c = st.castling
    if p == "K" then c = c:gsub("K", ""):gsub("Q", "")
    elseif p == "k" then c = c:gsub("k", ""):gsub("q", "") end
    if m.from == 56 or m.to == 56 then c = c:gsub("Q", "") end
    if m.from == 63 or m.to == 63 then c = c:gsub("K", "") end
    if m.from == 0 or m.to == 0 then c = c:gsub("q", "") end
    if m.from == 7 or m.to == 7 then c = c:gsub("k", "") end
    st.castling = c
    st.ep = -1
    if m.flags == "double" then st.ep = m.from + (st.side == "w" and -8 or 8) end
    st.side = enemySide(st.side)
    return undo
end

local function unmakeMove(st, m, undo)
    local b = st.b
    st.side = enemySide(st.side)
    b[m.from] = undo.moved
    if undo.cf >= 0 then
        b[undo.cf] = undo.captured
        b[m.to] = ""
    else
        b[m.to] = undo.captured
    end
    if m.flags == "castle" then
        if m.to == 62 then b[63] = b[61]; b[61] = ""
        elseif m.to == 58 then b[56] = b[59]; b[59] = ""
        elseif m.to == 6 then b[7] = b[5]; b[5] = ""
        elseif m.to == 2 then b[0] = b[3]; b[3] = "" end
    end
    st.castling = undo.castling
    st.ep = undo.ep
end

local function legalMoves(st)
    local pseudo = genPseudo(st, false)
    local out = {}
    local mySide = st.side
    for _, m in ipairs(pseudo) do
        local undo = makeMove(st, m)
        if not IsAttacked(st, findKing(st, mySide), st.side) then
            table.insert(out, m)
        end
        unmakeMove(st, m, undo)
    end
    return out
end

local function evaluate(st)
    local score = 0
    local b = st.b
    for i = 0, 63 do
        local p = b[i]
        if p ~= "" then
            local w = isWhitePiece(p)
            local u = p:upper()
            local tbl = PST[u]
            local v = VALUES[u] + (tbl and tbl[w and (7 - math.floor(i / 8)) * 8 + (i % 8) or i] or 0)
            if w then score = score + v else score = score - v end
        end
    end
    return st.side == "w" and score or -score
end

local function search(st, depth, alpha, beta, ply)
    if depth == 0 then return evaluate(st) end
    local moves = genPseudo(st, false)
    table.sort(moves, function(a, b2)
        local va = a.captured ~= "" and VALUES[a.captured:upper()] or 0
        local vb = b2.captured ~= "" and VALUES[b2.captured:upper()] or 0
        return va > vb
    end)
    local best = -math.huge
    local mySide = st.side
    for _, m in ipairs(moves) do
        local undo = makeMove(st, m)
        local ksq = findKing(st, mySide)
        if not IsAttacked(st, ksq, st.side) then
            local score = -search(st, depth - 1, -beta, -alpha, ply + 1)
            unmakeMove(st, m, undo)
            if score > best then best = score end
            if score > alpha then alpha = score end
            if alpha >= beta then break end
        else
            unmakeMove(st, m, undo)
        end
    end
    return best
end

print("[RoChess v19] Part 2 ready")
-- ============================================================
-- Coordinate + notation helpers
-- ============================================================
local function mirrorW(i)
    return (7 - math.floor(i / 8)) * 8 + (i % 8)
end

local function toGameSquare(idx0)
    return mirrorW(idx0) + 1
end

local function indexToAlg(idx0)
    local f = idx0 % 8
    local r = math.floor(idx0 / 8)
    return string.sub("abcdefgh", f + 1, f + 1) .. tostring(8 - r)
end

local function formatNotation(move, boardRef)
    if not move then return "-" end
    local piece = boardRef[move.from] or ""
    local letter = piece:upper()
    if letter == "P" then letter = "" end
    local from = indexToAlg(move.from)
    local to = indexToAlg(move.to)
    local sep = (move.captured and move.captured ~= "") and "x" or "-"
    local notation = letter .. from .. sep .. to
    if move.promo and move.promo ~= "" then
        notation = notation .. "=" .. move.promo:upper()
    end
    return notation
end

local function moveToUci(move)
    local ff, fr = move.from % 8, math.floor(move.from / 8)
    local tf, tr = move.to % 8, math.floor(move.to / 8)
    local fromStr = string.sub("abcdefgh", ff + 1, ff + 1) .. tostring(8 - fr)
    local toStr = string.sub("abcdefgh", tf + 1, tf + 1) .. tostring(8 - tr)
    local promo = move.promo and move.promo ~= "" and move.promo:lower() or ""
    return fromStr .. toStr .. promo
end

-- ============================================================
-- Panel
-- ============================================================
local parentGui = LocalPlayer:WaitForChild("PlayerGui")
pcall(function()
    local old = parentGui:FindFirstChild("RoChessHelperV19")
    if old then old:Destroy() end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "RoChessHelperV19"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.Parent = parentGui

local panel = Instance.new("Frame")
panel.Size = UDim2.new(0, 250, 0, 160)
panel.Position = UDim2.new(0, 20, 0, 80)
panel.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
panel.BorderSizePixel = 0
panel.Active = true
panel.Draggable = true
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 10)

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -20, 0, 20)
status.Position = UDim2.new(0, 10, 0, 6)
status.Text = "RoChess v19"
status.TextColor3 = Color3.fromRGB(200, 200, 200)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 11
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = panel

local myMoveLabel = Instance.new("TextLabel")
myMoveLabel.Size = UDim2.new(1, -20, 0, 22)
myMoveLabel.Position = UDim2.new(0, 10, 0, 28)
myMoveLabel.Text = "My move: -"
myMoveLabel.TextColor3 = Color3.fromRGB(120, 220, 120)
myMoveLabel.BackgroundTransparency = 1
myMoveLabel.Font = Enum.Font.GothamBold
myMoveLabel.TextSize = 13
myMoveLabel.TextXAlignment = Enum.TextXAlignment.Left
myMoveLabel.Parent = panel

local oppMoveLabel = Instance.new("TextLabel")
oppMoveLabel.Size = UDim2.new(1, -20, 0, 22)
oppMoveLabel.Position = UDim2.new(0, 10, 0, 50)
oppMoveLabel.Text = "Opp pred: -"
oppMoveLabel.TextColor3 = Color3.fromRGB(255, 130, 130)
oppMoveLabel.BackgroundTransparency = 1
oppMoveLabel.Font = Enum.Font.GothamBold
oppMoveLabel.TextSize = 13
oppMoveLabel.TextXAlignment = Enum.TextXAlignment.Left
oppMoveLabel.Parent = panel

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

-- ============================================================
-- Arrow drawing: PotentChess signature
-- App.board:setArrow(key, from, to, color, alpha)
-- from/to are 1-64 (a1=1)
-- ============================================================
local ARROW_KEYS = {
    myBest = "rochess_my_best",
    oppPred = "rochess_opp_pred",
}

local function uciToIndices(uci)
    local fromStr = uci:sub(1,2)
    local toStr = uci:sub(3,4)
    if Engine and type(Engine.algToIndex64) == "function" then
        local ok, fromIdx, toIdx = pcall(function()
            return Engine.algToIndex64(fromStr), Engine.algToIndex64(toStr)
        end)
        if ok and fromIdx and toIdx then return fromIdx, toIdx end
    end
    -- fallback
    local function parse(alg)
        local f = string.byte(alg, 1) - 96
        local r = tonumber(alg:sub(2,2))
        if not f or not r then return nil end
        return (r - 1) * 8 + f
    end
    return parse(fromStr), parse(toStr)
end

local function clearGameArrows()
    if App and App.board and type(App.board.setArrow) == "function" then
        for _, key in pairs(ARROW_KEYS) do
            pcall(function()
                App.board:setArrow(key, nil)
            end)
        end
    end
end

local function drawGameArrow(uci, color, key)
    if not uci or #uci < 4 then return end
    local fromIdx, toIdx = uciToIndices(uci)
    if not fromIdx or not toIdx then return end
    if not (App and App.board and type(App.board.setArrow) == "function") then return end

    local ok, err = pcall(function()
        App.board:setArrow(key, fromIdx, toIdx, color, 0.5)
    end)
    if not ok then
        warn("[RoChess v19] setArrow error:", err)
    end
end

-- ============================================================
-- Session helpers
-- ============================================================
local function liveSession()
    local s = App and App.session
    if s and (s.kind == "online" or s.kind == "bot") then return s end
    return nil
end

local function isMyTurn(s)
    if not s then return false end
    local ok, res = pcall(function()
        if type(s.isMyTurn) == "function" then return s:isMyTurn() end
        if s.isMyTurn ~= nil then return s.isMyTurn end
        if s.myTurn ~= nil then return s.myTurn end
        return nil
    end)
    return ok and res or false
end

-- ============================================================
-- Best move + opponent prediction
-- ============================================================
local SEARCH_DEPTH = 3

local function findBestWithOpp()
    local st = { b = board, side = sideToMove, castling = castling, ep = enPassant }
    local moves = legalMoves(st)
    if #moves == 0 then return nil, nil, "-", "-" end

    local best, bestScore = nil, -math.huge
    for _, m in ipairs(moves) do
        local undo = makeMove(st, m)
        local score = -search(st, SEARCH_DEPTH - 1, -math.huge, math.huge, 0)
        unmakeMove(st, m, undo)
        if score > bestScore then bestScore = score; best = m end
    end
    if not best then return nil, nil, "-", "-" end

    local myNot = formatNotation(best, st.b)
    local undo = makeMove(st, best)
    local oppMoves = legalMoves(st)
    local oppBest, oppBestScore = nil, -math.huge
    for _, m in ipairs(oppMoves) do
        local undo2 = makeMove(st, m)
        local score = -search(st, SEARCH_DEPTH - 1, -math.huge, math.huge, 0)
        unmakeMove(st, m, undo2)
        if score > oppBestScore then oppBestScore = score; oppBest = m end
    end
    local oppNot = oppBest and formatNotation(oppBest, st.b) or "-"
    unmakeMove(st, best, undo)

    return best, oppBest, myNot, oppNot
end

-- ============================================================
-- Execute move
-- ============================================================
local function performMove(move)
    local fromSq = toGameSquare(move.from)
    local toSq = toGameSquare(move.to)
    local promoId = nil
    if move.promo and move.promo ~= "" then
        local p = move.promo:lower()
        if p == "q" then promoId = 5
        elseif p == "r" then promoId = 4
        elseif p == "b" then promoId = 3
        elseif p == "n" then promoId = 2 end
    end
    local ok, res = pcall(App.onBoardMove, fromSq, toSq, promoId, false)
    if not ok then
        ok, res = pcall(App.onBoardMove, fromSq, toSq, promoId)
    end
    if not ok then
        warn("[RoChess v19] performMove error:", res)
        return false
    end
    return res ~= false
end

-- ============================================================
-- Auto Play
-- ============================================================
local autoPlay = false
local lastPly = -1

local function autoPlayTick()
    if not autoPlay then return end
    local s = liveSession()
    if not s or not s.ucis then return end
    local ply = #s.ucis
    if ply == lastPly then return end
    if not isMyTurn(s) then return end
    lastPly = ply
    if not syncState() then return end
    local myMove, oppMove, myNot, oppNot = findBestWithOpp()
    if not myMove then return end
    myMoveLabel.Text = "My move: " .. myNot
    oppMoveLabel.Text = "Opp pred: " .. oppNot

    clearGameArrows()
    drawGameArrow(moveToUci(myMove), Color3.fromRGB(0, 220, 0), ARROW_KEYS.myBest)
    if oppMove then
        drawGameArrow(moveToUci(oppMove), Color3.fromRGB(255, 80, 80), ARROW_KEYS.oppPred)
    end

    performMove(myMove)
end

-- ============================================================
-- Button handlers
-- ============================================================
findBtn.Activated:Connect(function()
    local s = liveSession()
    if not s then status.Text = "No live session"; return end
    status.Text = "Thinking..."
    if not syncState() then status.Text = "Sync failed"; return end
    local myMove, oppMove, myNot, oppNot = findBestWithOpp()
    if myMove then
        myMoveLabel.Text = "My move: " .. myNot
        oppMoveLabel.Text = "Opp pred: " .. oppNot
        clearGameArrows()
        drawGameArrow(moveToUci(myMove), Color3.fromRGB(0, 220, 0), ARROW_KEYS.myBest)
        if oppMove then
            drawGameArrow(moveToUci(oppMove), Color3.fromRGB(255, 80, 80), ARROW_KEYS.oppPred)
        end
        status.Text = "Best found"
    else
        status.Text = "No move"
    end
end)

autoBtn.Activated:Connect(function()
    autoPlay = not autoPlay
    autoBtn.Text = autoPlay and "Auto: On" or "Auto: Off"
    if not autoPlay then
        clearGameArrows()
        myMoveLabel.Text = "My move: -"
        oppMoveLabel.Text = "Opp pred: -"
    else
        lastPly = -1
    end
end)

task.spawn(function()
    while gui.Parent do
        autoPlayTick()
        task.wait(0.3)
    end
end)

print("[RoChess v19] LOADED! Panel top-left.")
