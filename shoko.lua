-- ============================================================
-- ShokoEngine v6 | FEN-direct, pcall-safe, no-TT,
--                  move verification + blacklist,
--                  threat detection + brilliant moves
-- ============================================================
print("[ShokoEngine] START")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local LocalPlayer = Players.LocalPlayer

local function safeRequire(parent, name)
    local ok, mod = pcall(function()
        local m = parent:WaitForChild(name, 10)
        if not m then return nil end
        return require(m)
    end)
    if ok then return mod end
    warn("[ShokoEngine] Failed to require " .. name)
    return nil
end

local Chess = ReplicatedStorage:FindFirstChild("Chess")
if not Chess then warn("[ShokoEngine] Chess module not found."); return end

local Engine = safeRequire(Chess, "Engine")
local Bot = safeRequire(Chess, "Bot")
local VortexBot = safeRequire(Chess, "VortexBot")

local Client = ReplicatedStorage:FindFirstChild("ChessClient")
local App = Client and safeRequire(Client, "App")
if not App then warn("[ShokoEngine] ChessClient.App not found."); return end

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

local function stateFromFen(fen)
    if type(fen) ~= "string" then return nil end
    local parts = {}
    for part in fen:gmatch("%S+") do table.insert(parts, part) end
    if #parts < 4 then return nil end

    local st = { b = {}, side = parts[2], castling = parts[3], ep = -1 }
    for i = 0, 63 do st.b[i] = "" end

    local rank, file = 0, 0
    local bstr = parts[1]
    for i = 1, #bstr do
        local c = bstr:sub(i, i)
        if c == "/" then
            rank = rank + 1
            file = 0
        elseif c:match("%d") then
            file = file + tonumber(c)
        else
            local idx = rank * 8 + file
            if idx >= 0 and idx < 64 then st.b[idx] = c end
            file = file + 1
        end
    end

    if parts[4] and parts[4] ~= "-" then
        local f = string.byte(parts[4], 1) - 96
        local r = tonumber(parts[4]:sub(2,2))
        if f and r and f >= 1 and f <= 8 and r >= 1 and r <= 8 then
            st.ep = (8 - r) * 8 + (f - 1)
        end
    end
    return st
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

        local captured = st.b[to]
        st.b[to] = piece
        st.b[from] = ""

        if pt == "P" and math.abs((to % 8) - (from % 8)) == 1 and captured == "" then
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
                st.b[from + 1] = st.b[from + 3]; st.b[from + 3] = ""
            elseif to % 8 == 2 then
                st.b[from - 1] = st.b[from - 4]; st.b[from - 4] = ""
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

local function boardToFen(st)
    local rows = {}
    for r = 0, 7 do
        local row, empty = {}, 0
        for f = 0, 7 do
            local p = st.b[r * 8 + f]
            if p == "" then empty = empty + 1
            else
                if empty > 0 then table.insert(row, tostring(empty)); empty = 0 end
                table.insert(row, p)
            end
        end
        if empty > 0 then table.insert(row, tostring(empty)) end
        table.insert(rows, table.concat(row))
    end
    local epStr = "-"
    if st.ep >= 0 then
        local f = st.ep % 8
        local r = math.floor(st.ep / 8)
        epStr = string.sub("abcdefgh", f + 1, f + 1) .. tostring(8 - r)
    end
    return table.concat(rows, "/") .. " " .. st.side .. " " .. st.castling .. " " .. epStr .. " 0 1"
end

local function syncState()
    local s = App.session
    if not s then return false end

    if type(s.fen) == "string" and #s.fen > 10 then
        local st = stateFromFen(s.fen)
        if st then
            board = st.b
            sideToMove = st.side
            castling = st.castling
            enPassant = st.ep
            return true
        end
    end

    if type(s.ucis) == "table" then
        local st = stateFromUcis(s.ucis)
        if st then
            board = st.b
            sideToMove = st.side
            castling = st.castling
            enPassant = st.ep
            return true
        end
    end
    return false
end

local function getFen()
    local s = App.session
    if s and type(s.fen) == "string" and #s.fen > 10 then
        return s.fen
    end
    if syncState() then
        return boardToFen({ b = board, side = sideToMove, castling = castling, ep = enPassant })
    end
    return nil
end

print("[ShokoEngine] Part 1 ready")
-- === END PART 1 ===
-- ============================================================
-- Values, PST, directions
-- ============================================================
local VALUES = { P=100, N=320, B=330, R=500, Q=900, K=0 }
local PST = {
    P = { 0,0,0,0,0,0,0,0, 50,50,50,50,50,50,50,50, 10,10,20,30,30,20,10,10, 5,5,10,25,25,10,5,5, 0,0,0,20,20,0,0,0, 5,-5,-10,0,0,-10,-5,5, 5,10,10,-20,-20,10,10,5, 0,0,0,0,0,0,0,0 },
    N = { -50,-40,-30,-30,-30,-30,-40,-50, -40,-20,0,0,0,0,-20,-40, -30,0,10,15,15,10,0,-30, -30,5,15,20,20,15,5,-30, -30,0,15,20,20,15,0,-30, -30,5,10,15,15,10,5,-30, -40,-20,0,5,5,0,-20,-40, -50,-40,-30,-30,-30,-30,-40,-50 },
    B = { -20,-10,-10,-10,-10,-10,-10,-20, -10,0,0,0,0,0,0,-10, -10,0,5,10,10,5,0,-10, -10,5,5,10,10,5,5,-10, -10,0,10,10,10,10,0,-10, -10,10,10,10,10,10,10,-10, -10,5,0,0,0,0,5,-10, -20,-10,-10,-10,-10,-10,-10,-20 },
    R = { 0,0,0,0,0,0,0,0, 5,10,10,10,10,10,10,5, -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5, -5,0,0,0,0,0,0,-5, 0,0,0,5,5,0,0,0 },
    Q = { -20,-10,-10,-5,-5,-10,-10,-20, -10,0,0,0,0,0,0,-10, -10,0,5,5,5,5,0,-10, -5,0,5,5,5,5,0,-5, 0,0,5,5,5,5,0,-5, -10,5,5,5,5,5,0,-10, -10,0,5,0,0,0,0,-10, -20,-10,-10,-5,-5,-10,-10,-20 },
    K = { -30,-40,-40,-50,-50,-40,-40,-30, -30,-40,-40,-50,-50,-40,-40,-30, -30,-40,-40,-50,-50,-40,-40,-30, -30,-40,-40,-50,-50,-40,-40,-30, -20,-30,-30,-40,-40,-30,-30,-20, -10,-20,-20,-20,-20,-20,-20,-10, 20,20,0,0,0,0,20,20, 20,30,10,0,0,10,30,20 },
}
local KING_ENDGAME_PST = { -50,-40,-30,-20,-20,-30,-40,-50, -30,-20,-10,0,0,-10,-20,-30, -30,-10,20,30,30,20,-10,-30, -30,-10,30,40,40,30,-10,-30, -30,-10,30,40,40,30,-10,-30, -30,-10,20,30,30,20,-10,-30, -30,-30,0,0,0,0,-30,-30, -50,-30,-30,-30,-30,-30,-30,-50 }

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

local function genPseudo(st)
    local b, side, moves = st.b, st.side, {}
    for i = 0, 63 do
        local p = b[i]
        if p ~= "" and colorOf(p) == side then
            local u, f, r = p:upper(), fileOf(i), rankOf(i)
            if u == "P" then
                local dir = side == "w" and -1 or 1
                local startRank = side == "w" and 6 or 1
                local promoRank = side == "w" and 0 or 7
                local oneR = r + dir
                if oneR >= 0 and oneR < 8 then
                    local one = sq(f, oneR)
                    if b[one] == "" then
                        if oneR == promoRank then
                            for _, pr in ipairs({"Q","R","B","N"}) do
                                table.insert(moves, { from=i, to=one, captured="", promo=side=="w" and pr or pr:lower(), flags="promo" })
                            end
                        else
                            table.insert(moves, { from=i, to=one, captured="", promo="", flags="" })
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
                            table.insert(moves, { from=i, to=t, captured="", promo="", flags="" })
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
                            table.insert(moves, { from=i, to=t, captured="", promo="", flags="" })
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
    local b2, opp = st.b, enemySide(side)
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
    return moves
end

local function makeMove(st, m)
    local b = st.b
    local undo = { captured = b[m.to], cf = -1, castling = st.castling, ep = st.ep, moved = b[m.from] }
    local p = b[m.from]
    if m.flags == "ep" then
        local capSq = m.to + (st.side == "w" and 8 or -8)
        undo.captured = b[capSq]; undo.cf = capSq; b[capSq] = ""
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
    st.castling = c; st.ep = -1
    if m.flags == "double" then st.ep = m.from + (st.side == "w" and -8 or 8) end
    st.side = enemySide(st.side)
    return undo
end

local function unmakeMove(st, m, undo)
    local b = st.b
    st.side = enemySide(st.side)
    b[m.from] = undo.moved
    if undo.cf >= 0 then
        b[undo.cf] = undo.captured; b[m.to] = ""
    else
        b[m.to] = undo.captured
    end
    if m.flags == "castle" then
        if m.to == 62 then b[63] = b[61]; b[61] = ""
        elseif m.to == 58 then b[56] = b[59]; b[59] = ""
        elseif m.to == 6 then b[7] = b[5]; b[5] = ""
        elseif m.to == 2 then b[0] = b[3]; b[3] = "" end
    end
    st.castling = undo.castling; st.ep = undo.ep
end

local function legalMoves(st)
    local pseudo = genPseudo(st)
    local out, mySide = {}, st.side
    for _, m in ipairs(pseudo) do
        local undo = makeMove(st, m)
        if not IsAttacked(st, findKing(st, mySide), st.side) then table.insert(out, m) end
        unmakeMove(st, m, undo)
    end
    return out
end

print("[ShokoEngine] Part 2 ready")
-- === END PART 2 ===
-- ============================================================
-- Evaluation (pawn structure + endgame)
-- ============================================================
local PAWN_ISOLATED_PENALTY = -12
local PAWN_DOUBLED_PENALTY = -10
local PAWN_CONNECTED_BONUS = 8

local function isEndgame(st)
    local total = 0
    for i = 0, 63 do
        local p = st.b[i]
        if p ~= "" then
            local u = p:upper()
            if u == "Q" then total = total + 9
            elseif u == "R" then total = total + 5
            elseif u == "B" or u == "N" then total = total + 3 end
        end
    end
    return total <= 13
end

local function pawnStructureEval(st)
    local score = 0
    local filesWhite, filesBlack = {0,0,0,0,0,0,0,0}, {0,0,0,0,0,0,0,0}
    local pawns = {}
    for i = 0, 63 do
        local p = st.b[i]
        if p == "P" then
            filesWhite[i % 8] = filesWhite[i % 8] + 1
            table.insert(pawns, {i = i, white = true, file = i % 8, rank = math.floor(i / 8)})
        elseif p == "p" then
            filesBlack[i % 8] = filesBlack[i % 8] + 1
            table.insert(pawns, {i = i, white = false, file = i % 8, rank = math.floor(i / 8)})
        end
    end
    for f = 0, 7 do
        if filesWhite[f] > 1 then score = score + PAWN_DOUBLED_PENALTY * (filesWhite[f] - 1) end
        if filesBlack[f] > 1 then score = score - PAWN_DOUBLED_PENALTY * (filesBlack[f] - 1) end
        if filesWhite[f] > 0 and (f == 0 or filesWhite[f-1] == 0) and (f == 7 or filesWhite[f+1] == 0) then
            score = score + PAWN_ISOLATED_PENALTY
        end
        if filesBlack[f] > 0 and (f == 0 or filesBlack[f-1] == 0) and (f == 7 or filesBlack[f+1] == 0) then
            score = score - PAWN_ISOLATED_PENALTY
        end
    end
    for i = 1, #pawns do
        for j = i + 1, #pawns do
            local a, b = pawns[i], pawns[j]
            if a.white == b.white and math.abs(a.file - b.file) == 1 and math.abs(a.rank - b.rank) <= 1 then
                score = score + (a.white and PAWN_CONNECTED_BONUS or -PAWN_CONNECTED_BONUS)
            end
        end
    end
    return score
end

local function evaluate(st)
    local score, b = 0, st.b
    local endgame = isEndgame(st)
    for i = 0, 63 do
        local p = b[i]
        if p ~= "" then
            local w, u = isWhitePiece(p), p:upper()
            local tbl = PST[u]
            if u == "K" and endgame then tbl = KING_ENDGAME_PST end
            local idx = w and i or ((7 - math.floor(i / 8)) * 8 + (i % 8))
            local v = VALUES[u] + (tbl and tbl[idx] or 0)
            if w then score = score + v else score = score - v end
        end
    end
    local ps = pawnStructureEval(st)
    score = score + (st.side == "w" and ps or -ps)
    return st.side == "w" and score or -score
end

-- ============================================================
-- Quiescence
-- ============================================================
local function quiescence(st, alpha, beta, depthLeft)
    depthLeft = depthLeft or 4
    local standPat = evaluate(st)
    if standPat >= beta then return beta end
    if standPat > alpha then alpha = standPat end
    if depthLeft == 0 then return alpha end

    local moves = genPseudo(st)
    local captures = {}
    for _, m in ipairs(moves) do
        if m.captured ~= "" or m.promo ~= "" then
            table.insert(captures, m)
        end
    end
    table.sort(captures, function(a, b)
        local va = a.captured ~= "" and VALUES[a.captured:upper()] or 0
        local vb = b.captured ~= "" and VALUES[b.captured:upper()] or 0
        if va ~= vb then return va > vb end
        local aa = VALUES[(st.b[a.from] or "P"):upper()] or 0
        local ab = VALUES[(st.b[b.from] or "P"):upper()] or 0
        return aa < ab
    end)

    local mySide = st.side
    for _, m in ipairs(captures) do
        local undo = makeMove(st, m)
        if not IsAttacked(st, findKing(st, mySide), st.side) then
            local score = -quiescence(st, -beta, -alpha, depthLeft - 1)
            unmakeMove(st, m, undo)
            if score >= beta then return beta end
            if score > alpha then alpha = score end
        else
            unmakeMove(st, m, undo)
        end
    end
    return alpha
end

-- ============================================================
-- Search (no TT)
-- ============================================================
local killers = {}
local history = {}

local function sameMove(a, b)
    return a and b and a.from == b.from and a.to == b.to and a.promo == b.promo
end

local function scoreMove(m, depth)
    if m.captured ~= "" then
        local victim = VALUES[m.captured:upper()] or 0
        return 1000000 + victim * 10
    end
    if m.promo ~= "" then
        return 900000 + (VALUES[m.promo:upper()] or 0)
    end
    local k = killers[depth]
    if k then
        if sameMove(m, k[1]) then return 800000 end
        if sameMove(m, k[2]) then return 700000 end
    end
    if m.flags == "castle" then return 50000 end
    local h = history[m.from] and history[m.from][m.to] or 0
    return h
end

local function search(st, depth, alpha, beta)
    if depth == 0 then
        return quiescence(st, alpha, beta, 4)
    end

    local moves = genPseudo(st)
    table.sort(moves, function(a, b)
        return scoreMove(a, depth) > scoreMove(b, depth)
    end)

    local best, mySide = -math.huge, st.side
    local legalCount = 0

    for _, m in ipairs(moves) do
        local undo = makeMove(st, m)
        if not IsAttacked(st, findKing(st, mySide), st.side) then
            legalCount = legalCount + 1
            local score = -search(st, depth - 1, -beta, -alpha)
            unmakeMove(st, m, undo)
            if score > best then best = score end
            if score > alpha then alpha = score end
            if alpha >= beta then
                if m.captured == "" and m.promo == "" then
                    local k = killers[depth] or { nil, nil }
                    if not sameMove(k[1], m) then
                        k[2] = k[1]
                        k[1] = m
                    end
                    killers[depth] = k
                    history[m.from] = history[m.from] or {}
                    history[m.from][m.to] = (history[m.from][m.to] or 0) + depth * depth
                end
                break
            end
        else
            unmakeMove(st, m, undo)
        end
    end

    if legalCount == 0 then
        if IsAttacked(st, findKing(st, mySide), st.side) then
            return -100000 + (10 - depth)
        else
            return 0
        end
    end
    return best
end

-- ============================================================
-- UCI helpers
-- ============================================================
local function toUciString(v)
    if type(v) == "string" then return v end
    if type(v) == "table" then
        if type(v.from) == "number" and type(v.to) == "number" then
            local function idxToAlg(idx)
                local f = idx % 8
                local r = math.floor(idx / 8)
                return string.sub("abcdefgh", f+1, f+1) .. tostring(8-r)
            end
            local promo = type(v.promo) == "string" and v.promo or ""
            return idxToAlg(v.from) .. idxToAlg(v.to) .. promo
        end
        if type(v.from) == "string" and type(v.to) == "string" then
            local promo = type(v.promo) == "string" and v.promo or ""
            return v.from .. v.to .. promo
        end
    end
    return nil
end

local function uciToMove(uci)
    if type(uci) ~= "string" or #uci < 4 then return nil end
    local function parse(alg)
        local f = string.byte(alg, 1) - 96
        local r = tonumber(alg:sub(2,2))
        if not f or not r then return nil end
        return (8 - r) * 8 + (f - 1)
    end
    local from = parse(uci:sub(1,2))
    local to = parse(uci:sub(3,4))
    if not from or not to then return nil end
    local promo = uci:sub(5,5)
    return { from = from, to = to, promo = promo or "", captured = "", flags = "" }
end

local function moveToUciStr(move)
    local ff, fr = move.from % 8, math.floor(move.from / 8)
    local tf, tr = move.to % 8, math.floor(move.to / 8)
    local fromStr = string.sub("abcdefgh", ff + 1, ff + 1) .. tostring(8 - fr)
    local toStr = string.sub("abcdefgh", tf + 1, tf + 1) .. tostring(8 - tr)
    local promo = move.promo and move.promo ~= "" and move.promo:lower() or ""
    return fromStr .. toStr .. promo
end

local function tryBot(module, fen, movesTable, maxDepth)
    if not module then return nil, nil end
    local fns = {"analyse", "think", "getBestMove", "findBest", "search", "compute", "solve"}
    for _, fn in ipairs(fns) do
        if type(module[fn]) == "function" then
            local ok, res = pcall(module[fn], fen, movesTable or {}, 1.0, maxDepth or 3)
            if ok and res then
                local uci = toUciString(res.uci or res.move or res.best or res)
                if uci then
                    return uci, (type(res) == "table" and (res.score or res.eval)) or nil
                end
            end
        end
    end
    return nil, nil
end

local function getBestMove(fen, movesTable, maxDepth, blacklist)
    local bestUci, score

    bestUci, score = tryBot(Bot, fen, movesTable, maxDepth)
    if not bestUci then
        bestUci, score = tryBot(VortexBot, fen, movesTable, maxDepth)
    end

    if bestUci then
        local move = uciToMove(bestUci)
        if move then
            if syncState() then
                local st = { b = board, side = sideToMove, castling = castling, ep = enPassant }
                local legal = legalMoves(st)
                local found = false
                for _, lm in ipairs(legal) do
                    if lm.from == move.from and lm.to == move.to then
                        found = true
                        break
                    end
                end
                if found then
                    return move, score
                else
                    warn("[ShokoEngine] Bot move rejected as illegal:", bestUci)
                end
            else
                return move, score
            end
        end
    end

    syncState()
    local st = { b = board, side = sideToMove, castling = castling, ep = enPassant }
    local moves = legalMoves(st)

    if blacklist and next(blacklist) ~= nil then
        local filtered = {}
        for _, m in ipairs(moves) do
            local uci = moveToUciStr(m)
            if not blacklist[uci] then
                table.insert(filtered, m)
            end
        end
        if #filtered > 0 then
            moves = filtered
        else
            warn("[ShokoEngine] All moves blacklisted — clearing")
        end
    end

    if #moves == 0 then return nil end

    killers = {}
    history = {}
    maxDepth = maxDepth or 3
    local bestMove = moves[1]
    local bestScore = -math.huge
    local timeBudget = 2.5
    local startTime = os.clock()

    for depth = 1, maxDepth do
        local depthBest, depthScore = nil, -math.huge
        local timedOut = false
        for _, m in ipairs(moves) do
            local undo = makeMove(st, m)
            local s = -search(st, depth - 1, -math.huge, math.huge)
            unmakeMove(st, m, undo)
            if s > depthScore then
                depthScore = s
                depthBest = m
            end
            if os.clock() - startTime > timeBudget then
                timedOut = true
                break
            end
        end
        if depthBest and not timedOut then
            bestMove = depthBest
            bestScore = depthScore
        else
            break
        end
    end

    return bestMove, bestScore
end

print("[ShokoEngine] Part 3 ready")
-- === END PART 3 ===
-- ============================================================
-- Threat Detection + Brilliant Detection
-- ============================================================
local function materialCount(st, side)
    local total = 0
    for i = 0, 63 do
        local p = st.b[i]
        if p ~= "" and colorOf(p) == side then
            local u = p:upper()
            total = total + (VALUES[u] or 0)
        end
    end
    return total
end

local function findAttacks(st, bySide)
    local b, attacks = st.b, {}
    local mySide = bySide

    for i = 0, 63 do
        local p = b[i]
        if p ~= "" and colorOf(p) == mySide then
            local u, f, r = p:upper(), i % 8, math.floor(i / 8)
            local function addAttack(t)
                if t < 0 or t > 63 then return end
                local tp = b[t]
                if tp ~= "" and colorOf(tp) ~= mySide then
                    table.insert(attacks, {
                        square = t, piece = tp,
                        attacker = p, attackerSquare = i,
                        value = VALUES[tp:upper()] or 0
                    })
                end
            end

            if u == "P" then
                local dir = mySide == "w" and -1 or 1
                for _, df in ipairs({-1, 1}) do
                    local nf = f + df
                    if nf >= 0 and nf < 8 then addAttack((r + dir) * 8 + nf) end
                end
            elseif u == "N" then
                for _, d in ipairs(KNIGHT_D) do
                    local nf, nr = f + d[1], r + d[2]
                    if nf >= 0 and nf < 8 and nr >= 0 and nr < 8 then addAttack(nr * 8 + nf) end
                end
            elseif u == "K" then
                for _, d in ipairs(KING_D) do
                    local nf, nr = f + d[1], r + d[2]
                    if nf >= 0 and nf < 8 and nr >= 0 and nr < 8 then addAttack(nr * 8 + nf) end
                end
            elseif u == "B" or u == "R" or u == "Q" then
                local dirs = {}
                if u == "B" or u == "Q" then for _, d in ipairs(BISHOP_D) do table.insert(dirs, d) end end
                if u == "R" or u == "Q" then for _, d in ipairs(ROOK_D) do table.insert(dirs, d) end end
                for _, d in ipairs(dirs) do
                    local nf, nr = f + d[1], r + d[2]
                    while nf >= 0 and nf < 8 and nr >= 0 and nr < 8 do
                        local t = nr * 8 + nf
                        local tp = b[t]
                        if tp == "" then
                            nf = nf + d[1]; nr = nr + d[2]
                        else
                            if colorOf(tp) ~= mySide then addAttack(t) end
                            break
                        end
                    end
                end
            end
        end
    end
    return attacks
end

local function totalThreatValue(st, side)
    local attacks = findAttacks(st, enemySide(side))
    local total = 0
    for _, a in ipairs(attacks) do
        if colorOf(a.piece) == side then total = total + a.value end
    end
    return total, attacks
end

local function isBrilliant(st, move, scoreBefore, scoreAfter)
    local sideBefore = st.side
    local matBefore = materialCount(st, sideBefore)
    local undo = makeMove(st, move)
    local matAfter = materialCount(st, sideBefore)
    local materialLost = matBefore - matAfter

    local capturedValue = 0
    if move.captured ~= "" then
        capturedValue = VALUES[move.captured:upper()] or 0
    end
    local netSacrifice = materialLost - capturedValue

    local oppSide = enemySide(sideBefore)
    local oppKing = findKing(st, oppSide)
    local oppInCheck = oppKing >= 0 and IsAttacked(st, oppKing, sideBefore)

    unmakeMove(st, move, undo)

    if netSacrifice < 200 then return false, nil end

    if scoreAfter and scoreBefore then
        if scoreAfter >= scoreBefore - 50 then
            return true, "sacrifice paid off"
        end
    end
    if oppInCheck then
        return true, "sacrifice with check"
    end
    return false, nil
end

local function summarizeThreats(attacks, side)
    local best, bestVal = nil, 0
    for _, a in ipairs(attacks) do
        if colorOf(a.piece) == side and a.value > bestVal then
            best = a
            bestVal = a.value
        end
    end
    if not best then return nil end
    local u = best.piece:upper()
    local names = { P="pawn", N="knight", B="bishop", R="rook", Q="queen", K="king" }
    return "⚠️ " .. (names[u] or "piece") .. " threatened"
end

-- ============================================================
-- Arrows
-- ============================================================
local ARROW_KEYS = { myBest = "shokoengine_my_best" }

local function algToIndex64(alg)
    if Engine and type(Engine.algToIndex64) == "function" then
        local ok, idx = pcall(Engine.algToIndex64, alg)
        if ok and type(idx) == "number" then return idx end
    end
    local f = string.byte(alg, 1) - 96
    local r = tonumber(alg:sub(2,2))
    if not f or not r then return nil end
    return (r - 1) * 8 + f
end

local function clearGameArrows()
    if App and App.board and type(App.board.setArrow) == "function" then
        for _, key in pairs(ARROW_KEYS) do
            pcall(App.board.setArrow, App.board, key, nil)
        end
    end
end

local function drawGameArrow(uci, color, key)
    if not uci or #uci < 4 then return end
    local fromIdx = algToIndex64(uci:sub(1,2))
    local toIdx = algToIndex64(uci:sub(3,4))
    if not fromIdx or not toIdx then return end
    if not (App and App.board and type(App.board.setArrow) == "function") then return end
    pcall(App.board.setArrow, App.board, key, fromIdx, toIdx, color, 0.5)
end

-- ============================================================
-- Session helpers
-- ============================================================
local function liveSession()
    local s = App and App.session
    if not s then return nil end
    if type(s.ucis) == "table" then return s end
    if type(s.fen) == "string" and #s.fen > 10 then return s end
    return nil
end

local function isMyTurn(s)
    if not s then return false end

    if type(s.isMyTurn) == "function" then
        local ok, res = pcall(s.isMyTurn, s)
        if ok and type(res) == "boolean" then return res end
    end
    if type(s.isMyTurn) == "boolean" then return s.isMyTurn end
    if type(s.myTurn) == "boolean" then return s.myTurn end

    local side = s.side or s.turn or s.sideToMove
    local me = s.myColor or s.color or s.playerColor or s.me
    if side and me then return side == me end

    if type(s.ucis) == "table" and me then
        local ply = #s.ucis
        local sideToMove = (ply % 2 == 0) and "w" or "b"
        return sideToMove == me
    end

    return true
end

-- ============================================================
-- performMove
-- ============================================================
local function clickSquare(board, idx)
    local fr = board and board:FindFirstChild("S" .. tostring(idx + 1))
    if not fr or not fr:IsA("GuiObject") then return false end
    local ap, as = fr.AbsolutePosition, fr.AbsoluteSize
    local x, y = ap.X + as.X / 2, ap.Y + as.Y / 2
    VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
    task.wait(0.08)
    VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
    return true
end

local function performMove(move)
    local function mirrorW(i) return (7 - math.floor(i / 8)) * 8 + (i % 8) end
    local fromSq = mirrorW(move.from) + 1
    local toSq = mirrorW(move.to) + 1
    local promoId = nil
    if move.promo and move.promo ~= "" then
        local p = move.promo:lower()
        if p == "q" then promoId = 5
        elseif p == "r" then promoId = 4
        elseif p == "b" then promoId = 3
        elseif p == "n" then promoId = 2 end
    end

    if type(App.onBoardMove) ~= "function" then
        warn("[ShokoEngine] App.onBoardMove not found")
    else
        local ok, res = pcall(App.onBoardMove, fromSq, toSq, promoId, false)
        if not ok then
            ok, res = pcall(App.onBoardMove, fromSq, toSq, promoId)
        end
        if ok and res ~= false then return true end
    end

    local pgui = LocalPlayer:FindFirstChild("PlayerGui")
    local chessUI = pgui and pgui:FindFirstChild("ChessUI")
    local root = chessUI and chessUI:FindFirstChild("Root")
    local boardGui = root and root:FindFirstChild("Board")
    if boardGui then
        clickSquare(boardGui, fromSq - 1)
        task.wait(0.25)
        clickSquare(boardGui, toSq - 1)
        return true
    end
    return false
end

print("[ShokoEngine] Part 4 ready")
-- === END PART 4 ===
-- ============================================================
-- GUI
-- ============================================================
local parentGui = LocalPlayer:WaitForChild("PlayerGui")
pcall(function()
    local old = parentGui:FindFirstChild("ShokoEngineHelper")
    if old then old:Destroy() end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "ShokoEngineHelper"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.Parent = parentGui

local panel = Instance.new("Frame")
panel.Size = UDim2.new(0, 290, 0, 195)
panel.Position = UDim2.new(0, 20, 0, 80)
panel.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
panel.BorderSizePixel = 0
panel.Active = true
panel.Draggable = true
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 14)

local shadow = Instance.new("ImageLabel")
shadow.Size = UDim2.new(1, 24, 1, 24)
shadow.Position = UDim2.new(0, -12, 0, -6)
shadow.BackgroundTransparency = 1
shadow.Image = "rbxassetid://5028857084"
shadow.ImageColor3 = Color3.fromRGB(0, 0, 0)
shadow.ImageTransparency = 0.6
shadow.ScaleType = Enum.ScaleType.Slice
shadow.SliceCenter = Rect.new(24, 24, 276, 276)
shadow.ZIndex = 0
shadow.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -20, 0, 26)
title.Position = UDim2.new(0, 12, 0, 6)
title.Text = "⚡ ShokoEngine"
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = panel
local grad = Instance.new("UIGradient")
grad.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(130, 210, 255)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 140, 255)),
})
grad.Rotation = 15
grad.Parent = title

local divider = Instance.new("Frame")
divider.Size = UDim2.new(1, -24, 0, 1)
divider.Position = UDim2.new(0, 12, 0, 34)
divider.BackgroundColor3 = Color3.fromRGB(55, 55, 65)
divider.BorderSizePixel = 0
divider.Parent = panel

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -24, 0, 16)
status.Position = UDim2.new(0, 12, 0, 38)
status.Text = "Ready"
status.TextColor3 = Color3.fromRGB(150, 150, 160)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 10
status.TextXAlignment = Enum.TextXAlignment.Left
status.Parent = panel

local myMoveLabel = Instance.new("TextLabel")
myMoveLabel.Size = UDim2.new(1, -24, 0, 22)
myMoveLabel.Position = UDim2.new(0, 12, 0, 60)
myMoveLabel.Text = "My move: —"
myMoveLabel.TextColor3 = Color3.fromRGB(120, 225, 140)
myMoveLabel.BackgroundTransparency = 1
myMoveLabel.Font = Enum.Font.GothamBold
myMoveLabel.TextSize = 13
myMoveLabel.TextXAlignment = Enum.TextXAlignment.Left
myMoveLabel.Parent = panel

local oppMoveLabel = Instance.new("TextLabel")
oppMoveLabel.Size = UDim2.new(1, -24, 0, 22)
oppMoveLabel.Position = UDim2.new(0, 12, 0, 84)
oppMoveLabel.Text = "Threats: —"
oppMoveLabel.TextColor3 = Color3.fromRGB(150, 150, 160)
oppMoveLabel.BackgroundTransparency = 1
oppMoveLabel.Font = Enum.Font.GothamBold
oppMoveLabel.TextSize = 13
oppMoveLabel.TextXAlignment = Enum.TextXAlignment.Left
oppMoveLabel.Parent = panel

local function makeButton(text, baseColor, xOff)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 126, 0, 34)
    btn.Position = UDim2.new(0, xOff, 1, -46)
    btn.Text = text
    btn.TextSize = 12
    btn.Font = Enum.Font.GothamBold
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.BackgroundColor3 = baseColor
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Active = true
    btn.Parent = panel
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15),
            { BackgroundColor3 = baseColor:Lerp(Color3.new(1, 1, 1), 0.12) }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15),
            { BackgroundColor3 = baseColor }):Play()
    end)
    return btn
end

local findBtn = makeButton("Find Move", Color3.fromRGB(58, 138, 92), 12)
local autoBtn = makeButton("Auto: Off", Color3.fromRGB(72, 92, 138), 152)

-- ============================================================
-- AutoPlay with verification + blacklist + anti-cheat delay
-- ============================================================
local autoPlay = false
local lastPly = -1
local moveState = "idle"
local attemptedUci = nil
local attemptedPly = -1
local attemptedAt = 0
local failedMoves = {}

local function autoPlayTick()
    if not autoPlay then return end
    local s = liveSession()
    if not s then status.Text = "No session"; return end

    local ply = (type(s.ucis) == "table") and #s.ucis or 0

    if moveState == "confirming" then
        if ply >= attemptedPly + 1 then
            print("[auto] confirmed at ply", ply)
            moveState = "idle"
            attemptedUci = nil
            return
        end
        if os.clock() - attemptedAt > 2.5 then
            warn("[auto] move FAILED:", attemptedUci, "at ply", attemptedPly)
            failedMoves[attemptedPly] = failedMoves[attemptedPly] or {}
            failedMoves[attemptedPly][attemptedUci] = true
            moveState = "idle"
            attemptedUci = nil
            lastPly = -1
            return
        end
        return
    end

    if ply == lastPly then return end
    if not isMyTurn(s) then return end

    for p in pairs(failedMoves) do
        if p < ply - 3 then failedMoves[p] = nil end
    end

    lastPly = ply
    syncState()
    local fen = getFen()
    if not fen then warn("[auto] no FEN"); return end

    local stCurrent = { b = board, side = sideToMove, castling = castling, ep = enPassant }
    local threatVal, threatList = totalThreatValue(stCurrent, sideToMove)
    local threatText = summarizeThreats(threatList, sideToMove)
    local scoreBefore = evaluate(stCurrent)

    local blacklist = failedMoves[ply] or {}
    local myMove, score = getBestMove(fen, s.moves or {}, 3, blacklist)
    if not myMove then warn("[auto] no move"); return end

    local brilliant, reason = isBrilliant(stCurrent, myMove, scoreBefore, score)
    local myUci = moveToUciStr(myMove)

    local badge = ""
    if brilliant then
        badge = "⚡ BRILLIANT"
        print("[auto] BRILLIANT:", myUci, "—", reason)
    elseif threatText then
        badge = threatText
    end

    myMoveLabel.Text = (badge ~= "" and badge .. "  —  " or "") .. myUci
    myMoveLabel.TextColor3 = brilliant
        and Color3.fromRGB(255, 215, 0)
        or (threatText and Color3.fromRGB(255, 160, 80) or Color3.fromRGB(120, 225, 140))

    local _, oppThreatList = totalThreatValue(stCurrent, enemySide(sideToMove))
    local oppThreatText = summarizeThreats(oppThreatList, enemySide(sideToMove))
    oppMoveLabel.Text = oppThreatText or "Threats: —"
    oppMoveLabel.TextColor3 = oppThreatText
        and Color3.fromRGB(255, 140, 140)
        or Color3.fromRGB(150, 150, 160)

    clearGameArrows()
    drawGameArrow(myUci, brilliant and Color3.fromRGB(255, 215, 0) or Color3.fromRGB(0, 220, 0), ARROW_KEYS.myBest)

    task.wait(0.3 + math.random() * 0.7)

    local ok = performMove(myMove)
    print("[auto] performMove:", ok, myUci)
    if ok then
        moveState = "confirming"
        attemptedUci = myUci
        attemptedPly = ply
        attemptedAt = os.clock()
    else
        lastPly = -1
    end
end

-- ============================================================
-- Handlers
-- ============================================================
local function findAndDraw()
    local s = liveSession()
    if not s then status.Text = "No live session"; return end
    status.Text = "Thinking..."
    syncState()
    local fen = getFen()
    if not fen then status.Text = "No FEN"; return end

    local stCurrent = { b = board, side = sideToMove, castling = castling, ep = enPassant }
    local scoreBefore = evaluate(stCurrent)

    local myMove, score = getBestMove(fen, s.moves or {}, 3)
    if not myMove then status.Text = "No move"; return end

    local brilliant, reason = isBrilliant(stCurrent, myMove, scoreBefore, score)
    local myUci = moveToUciStr(myMove)

    local _, threatList = totalThreatValue(stCurrent, sideToMove)
    local threatText = summarizeThreats(threatList, sideToMove)

    local badge = ""
    if brilliant then
        badge = "⚡ BRILLIANT"
        print("[find] BRILLIANT:", myUci, "—", reason)
    elseif threatText then
        badge = threatText
    end

    myMoveLabel.Text = (badge ~= "" and badge .. "  —  " or "") .. myUci
    myMoveLabel.TextColor3 = brilliant
        and Color3.fromRGB(255, 215, 0)
        or (threatText and Color3.fromRGB(255, 160, 80) or Color3.fromRGB(120, 225, 140))

    local _, oppThreatList = totalThreatValue(stCurrent, enemySide(sideToMove))
    local oppThreatText = summarizeThreats(oppThreatList, enemySide(sideToMove))
    oppMoveLabel.Text = oppThreatText or "Threats: —"
    oppMoveLabel.TextColor3 = oppThreatText
        and Color3.fromRGB(255, 140, 140)
        or Color3.fromRGB(150, 150, 160)

    clearGameArrows()
    drawGameArrow(myUci, brilliant and Color3.fromRGB(255, 215, 0) or Color3.fromRGB(0, 220, 0), ARROW_KEYS.myBest)
    status.Text = brilliant and "BRILLIANT found!" or "Best found"
end

findBtn.Activated:Connect(function()
    local ok, err = pcall(findAndDraw)
    if not ok then
        warn("[ShokoEngine] findAndDraw error:", err)
        status.Text = "Error (see output)"
    end
end)

autoBtn.Activated:Connect(function()
    autoPlay = not autoPlay
    autoBtn.Text = autoPlay and "Auto: On" or "Auto: Off"
    if not autoPlay then
        clearGameArrows()
        myMoveLabel.Text = "My move: —"
        moveState = "idle"
        attemptedUci = nil
    else
        lastPly = -1
    end
end)

task.spawn(function()
    while gui.Parent do
        local ok, err = pcall(autoPlayTick)
        if not ok then
            warn("[ShokoEngine] autoPlayTick error:", err)
        end
        task.wait(0.3)
    end
end)

print("[ShokoEngine] LOADED! Panel top-left.")
-- === END PART 5 ===
