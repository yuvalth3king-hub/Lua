-- ============================================================
-- ShokoEngine v3 | FEN-driven engine + game's setArrow
-- FIXED: en passant, bot validation, PST mirror
-- ADDED: Quiescence, Iterative Deepening, MVV-LVA, Killers,
--        Zobrist Hashing, Transposition Table, Repetition,
--        Pawn Structure, Endgame Eval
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
if not Chess then
    warn("[ShokoEngine] Chess module not found.")
    return
end

local Engine = safeRequire(Chess, "Engine")
local Bot = safeRequire(Chess, "Bot")
local VortexBot = safeRequire(Chess, "VortexBot")

local Client = ReplicatedStorage:FindFirstChild("ChessClient")
local App = Client and safeRequire(Client, "App")
if not App then
    warn("[ShokoEngine] ChessClient.App not found.")
    return
end

-- ============================================================
-- Board state (0-63, 0=a8, 63=h1) + FEN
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

        local captured = st.b[to]
        st.b[to] = piece
        st.b[from] = ""

        -- en passant only when target square was EMPTY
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

local function boardToFen(st)
    local rows = {}
    for r = 0, 7 do
        local row, empty = {}, 0
        for f = 0, 7 do
            local p = st.b[r * 8 + f]
            if p == "" then
                empty = empty + 1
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

-- ============================================================
-- Zobrist Hashing (deterministic PRNG so hashes are stable)
-- ============================================================
math.randomseed(1234567)
local ZOBRIST = {
    pieces = {},       -- pieces[colorIdx][pieceType][square] = uint64
    side = 0,
    castling = {},     -- castling[key] for each of KQkq
    ep = {},           -- ep[file] = uint64
}

local PIECE_TYPES = { "P", "N", "B", "R", "Q", "K" }
for ci = 1, 2 do
    ZOBRIST.pieces[ci] = {}
    for pi, pt in ipairs(PIECE_TYPES) do
        ZOBRIST.pieces[ci][pt] = {}
        for s = 0, 63 do
            ZOBRIST.pieces[ci][pt][s] = math.random(1, 0x7FFFFFFF)
        end
    end
end
ZOBRIST.side = math.random(1, 0x7FFFFFFF)
for _, k in ipairs({"K","Q","k","q"}) do
    ZOBRIST.castling[k] = math.random(1, 0x7FFFFFFF)
end
for f = 0, 7 do
    ZOBRIST.ep[f] = math.random(1, 0x7FFFFFFF)
end

local function pieceTypeIdx(p)
    local u = p:upper()
    for i, pt in ipairs(PIECE_TYPES) do
        if pt == u then return i end
    end
    return nil
end

-- Compute hash for a whole state (used at root only)
local function computeHash(st)
    local h = 0
    for i = 0, 63 do
        local p = st.b[i]
        if p ~= "" then
            local ci = isWhitePiece(p) and 1 or 2
            local pt = pieceTypeIdx(p)
            if pt then h = h + ZOBRIST.pieces[ci][PIECE_TYPES[pt]][i] end
        end
    end
    if st.side == "b" then h = h + ZOBRIST.side end
    for k in pairs({"K","Q","k","q"}) do
        local key = ({ "K","Q","k","q" })[k]
        if st.castling:find(key, 1, true) then
            h = h + ZOBRIST.castling[key]
        end
    end
    if st.ep >= 0 then
        h = h + ZOBRIST.ep[st.ep % 8]
    end
    return h
end

print("[ShokoEngine] Part 1 ready")
-- === END PART 1 ===
-- ============================================================
-- Piece values, PST, directions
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

-- makeMove now also updates st.hash incrementally
local function makeMove(st, m)
    local b = st.b
    local undo = { captured = b[m.to], cf = -1, castling = st.castling, ep = st.ep, moved = b[m.from], hash = st.hash }
    local p = b[m.from]
    local ci = isWhitePiece(p) and 1 or 2
    local pt = pieceTypeIdx(p)

    -- remove moving piece from `from`
    if pt then st.hash = st.hash - ZOBRIST.pieces[ci][PIECE_TYPES[pt]][m.from] end
    -- remove captured piece from `to` (if any)
    if undo.captured ~= "" then
        local cci = isWhitePiece(undo.captured) and 1 or 2
        local cpt = pieceTypeIdx(undo.captured)
        if cpt then st.hash = st.hash - ZOBRIST.pieces[cci][PIECE_TYPES[cpt]][m.to] end
    end
    -- en passant capture
    if m.flags == "ep" then
        local capSq = m.to + (st.side == "w" and 8 or -8)
        undo.captured = b[capSq]; undo.cf = capSq; b[capSq] = ""
        local epPt = st.side == "w" and 2 or 1
        st.hash = st.hash - ZOBRIST.pieces[epPt]["P"][capSq]
    end
    -- place moving piece (or promoted)
    local dest = m.promo ~= "" and m.promo or p
    local dci = isWhitePiece(dest) and 1 or 2
    local dpt = pieceTypeIdx(dest)
    if dpt then st.hash = st.hash + ZOBRIST.pieces[dci][PIECE_TYPES[dpt]][m.to] end
    b[m.to] = dest
    b[m.from] = ""

    -- castling rook move
    if m.flags == "castle" then
        local rFrom, rTo
        if m.to == 62 then rFrom, rTo = 63, 61
        elseif m.to == 58 then rFrom, rTo = 56, 59
        elseif m.to == 6 then rFrom, rTo = 7, 5
        elseif m.to == 2 then rFrom, rTo = 0, 3 end
        if rFrom then
            local rook = b[rFrom]
            local rci = isWhitePiece(rook) and 1 or 2
            st.hash = st.hash - ZOBRIST.pieces[rci]["R"][rFrom] + ZOBRIST.pieces[rci]["R"][rTo]
            b[rTo] = rook; b[rFrom] = ""
        end
    end

    -- update castling rights
    local c = st.castling
    local oldC = c
    if p == "K" then c = c:gsub("K", ""):gsub("Q", "")
    elseif p == "k" then c = c:gsub("k", ""):gsub("q", "") end
    if m.from == 56 or m.to == 56 then c = c:gsub("Q", "") end
    if m.from == 63 or m.to == 63 then c = c:gsub("K", "") end
    if m.from == 0 or m.to == 0 then c = c:gsub("q", "") end
    if m.from == 7 or m.to == 7 then c = c:gsub("k", "") end
    -- update hash for castling changes
    for _, k in ipairs({"K","Q","k","q"}) do
        if oldC:find(k, 1, true) and not c:find(k, 1, true) then
            st.hash = st.hash - ZOBRIST.castling[k]
        end
    end
    st.castling = c

    -- update ep hash
    if st.ep >= 0 then st.hash = st.hash - ZOBRIST.ep[st.ep % 8] end
    st.ep = -1
    if m.flags == "double" then
        st.ep = m.from + (st.side == "w" and -8 or 8)
        st.hash = st.hash + ZOBRIST.ep[st.ep % 8]
    end

    -- side to move
    st.hash = st.hash + ZOBRIST.side
    st.side = enemySide(st.side)
    return undo
end

local function unmakeMove(st, m, undo)
    local b = st.b
    st.side = enemySide(st.side)
    st.hash = undo.hash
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
-- Evaluation (with pawn structure + endgame)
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
    return total <= 13  -- roughly < 2 queens + 2 rooks total
end

local function pawnStructureEval(st)
    local score = 0
    -- per file, count pawns of each side
    local filesWhite = {0,0,0,0,0,0,0,0}
    local filesBlack = {0,0,0,0,0,0,0,0}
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
    -- doubled / isolated
    for f = 0, 7 do
        if filesWhite[f] > 1 then
            score = score + PAWN_DOUBLED_PENALTY * (filesWhite[f] - 1)
        end
        if filesBlack[f] > 1 then
            score = score - PAWN_DOUBLED_PENALTY * (filesBlack[f] - 1)
        end
        if filesWhite[f] > 0 and (f == 0 or filesWhite[f-1] == 0) and (f == 7 or filesWhite[f+1] == 0) then
            score = score + PAWN_ISOLATED_PENALTY
        end
        if filesBlack[f] > 0 and (f == 0 or filesBlack[f-1] == 0) and (f == 7 or filesBlack[f+1] == 0) then
            score = score - PAWN_ISOLATED_PENALTY
        end
    end
    -- connected bonus (adjacent file + similar rank)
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
            -- mirror BLACK, not white
            local idx = w and i or ((7 - math.floor(i / 8)) * 8 + (i % 8))
            local v = VALUES[u] + (tbl and tbl[idx] or 0)
            if w then score = score + v else score = score - v end
        end
    end
    -- pawn structure
    local ps = pawnStructureEval(st)
    score = score + (st.side == "w" and ps or -ps)
    return st.side == "w" and score or -score
end

-- ============================================================
-- Quiescence Search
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
-- Transposition Table (simple bounded table)
-- ============================================================
local TT_SIZE = 100000
local TT = {}       -- hash -> { depth, score, flag, move }
local TT_FLAG_EXACT = 1
local TT_FLAG_LOWER = 2
local TT_FLAG_UPPER = 3
local ttCount = 0

local function ttClear()
    TT = {}
    ttCount = 0
end

local function ttStore(hash, depth, score, flag, move)
    if ttCount >= TT_SIZE then
        -- simple eviction: clear half
        local newTT = {}
        local kept = 0
        for k, v in pairs(TT) do
            if kept % 2 == 0 then
                newTT[k] = v
                kept = kept + 1
            end
        end
        TT = newTT
        ttCount = kept
    end
    if TT[hash] == nil then ttCount = ttCount + 1 end
    TT[hash] = { depth = depth, score = score, flag = flag, move = move }
end

local function ttProbe(hash, depth, alpha, beta)
    local e = TT[hash]
    if not e or e.depth < depth then return nil end
    if e.flag == TT_FLAG_EXACT then return e.score end
    if e.flag == TT_FLAG_LOWER and e.score >= beta then return e.score end
    if e.flag == TT_FLAG_UPPER and e.score <= alpha then return e.score end
    return nil
end

-- ============================================================
-- Main search with killers + TT + quiescence
-- ============================================================
local killers = {}
local history = {}  -- history[from][to] = score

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
    local hash = st.hash
    local ttHit = ttProbe(hash, depth, alpha, beta)
    if ttHit then return ttHit end

    if depth == 0 then
        return quiescence(st, alpha, beta, 4)
    end

    local moves = genPseudo(st)
    table.sort(moves, function(a, b)
        return scoreMove(a, depth) > scoreMove(b, depth)
    end)

    local best, mySide = -math.huge, st.side
    local legalCount = 0
    local alphaOrig = alpha
    local bestMove = nil

    for _, m in ipairs(moves) do
        local undo = makeMove(st, m)
        if not IsAttacked(st, findKing(st, mySide), st.side) then
            legalCount = legalCount + 1
            local score = -search(st, depth - 1, -beta, -alpha)
            unmakeMove(st, m, undo)
            if score > best then
                best = score
                bestMove = m
            end
            if score > alpha then alpha = score end
            if alpha >= beta then
                if m.captured == "" and m.promo == "" then
                    local k = killers[depth] or { nil, nil }
                    if not sameMove(k[1], m) then
                        k[2] = k[1]
                        k[1] = m
                    end
                    killers[depth] = k
                    -- history bonus
                    history[m.from] = history[m.from] or {}
                    history[m.from][m.to] = (history[m.from][m.to] or 0) + depth * depth
                end
                break
            end
        else
            unmakeMove(st, m, undo)
        end
    end

    local flag
    if best <= alphaOrig then flag = TT_FLAG_UPPER
    elseif best >= beta then flag = TT_FLAG_LOWER
    else flag = TT_FLAG_EXACT end
    ttStore(hash, depth, best, flag, bestMove)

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
-- UCI parsing + getBestMove (Iterative Deepening + TT)
-- ============================================================
local function uciToMove(uci)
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

local function getBestMove(fen, movesTable, maxDepth)
    local bestUci, score

    if Bot and type(Bot.analyse) == "function" then
        local ok, res = pcall(Bot.analyse, fen, movesTable or {}, 1.0, maxDepth or 3)
        if ok and res then
            bestUci = res.uci or res.move or res.best
            score = res.score or res.eval
        end
    end

    if not bestUci and Bot and type(Bot.think) == "function" then
        local ok, res = pcall(Bot.think, fen, movesTable or {}, "normal")
        if ok and res then
            bestUci = res.uci or res.move or res.best
            score = res.score or res.eval
        end
    end

    if bestUci then
        local move = uciToMove(bestUci)
        if move then
            if syncState() then
                local st = { b = board, side = sideToMove, castling = castling, ep = enPassant }
                local legal = legalMoves(st)
                for _, lm in ipairs(legal) do
                    if lm.from == move.from and lm.to == move.to then
                        return move, score
                    end
                end
                warn("[ShokoEngine] Ignoring illegal Bot.analyse move:", tostring(bestUci))
            else
                return move, score
            end
        end
    end

    syncState()
    local st = { b = board, side = sideToMove, castling = castling, ep = enPassant }
    st.hash = computeHash(st)
    local moves = legalMoves(st)
    if #moves == 0 then return nil end

    killers = {}
    history = {}
    -- TT persists between moves; only clear when huge
    if ttCount > TT_SIZE * 0.9 then ttClear() end

    maxDepth = maxDepth or 4
    local bestMove = moves[1]
    local bestScore = -math.huge
    local timeBudget = 2.0
    local startTime = os.clock()

    for depth = 1, maxDepth do
        local depthBest, depthScore = nil, -math.huge
        for _, m in ipairs(moves) do
            local undo = makeMove(st, m)
            local s = -search(st, depth - 1, -math.huge, math.huge)
            unmakeMove(st, m, undo)
            if s > depthScore then
                depthScore = s
                depthBest = m
            end
            if os.clock() - startTime > timeBudget then break end
        end
        if depthBest then
            bestMove = depthBest
            bestScore = depthScore
        end
        if os.clock() - startTime > timeBudget then break end
    end

    return bestMove, bestScore
end

print("[ShokoEngine] Part 3 ready")
-- === END PART 3 ===
-- ============================================================
-- Arrow drawing (game's setArrow)
-- ============================================================
local ARROW_KEYS = { myBest = "shokoengine_my_best", oppPred = "shokoengine_opp_pred" }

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

local function moveToUci(move)
    local ff, fr = move.from % 8, math.floor(move.from / 8)
    local tf, tr = move.to % 8, math.floor(move.to / 8)
    local fromStr = string.sub("abcdefgh", ff + 1, ff + 1) .. tostring(8 - fr)
    local toStr = string.sub("abcdefgh", tf + 1, tf + 1) .. tostring(8 - tr)
    local promo = move.promo and move.promo ~= "" and move.promo:lower() or ""
    return fromStr .. toStr .. promo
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
    local fromStr = uci:sub(1,2)
    local toStr = uci:sub(3,4)
    local fromIdx = algToIndex64(fromStr)
    local toIdx = algToIndex64(toStr)
    if not fromIdx or not toIdx then return end
    if not (App and App.board and type(App.board.setArrow) == "function") then return end
    local ok, err = pcall(App.board.setArrow, App.board, key, fromIdx, toIdx, color, 0.5)
    if not ok then warn("[ShokoEngine] setArrow error:", err) end
end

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
-- Repetition Detection (threefold within live game)
-- ============================================================
local function isRepetition(ucis)
    if not ucis or #ucis < 8 then return false end
    -- Replay from start, collect hashes after each move, detect threefold
    local st = newGameState()
    st.hash = computeHash(st)
    local seen = {}
    local reps = 0
    for _, u in ipairs(ucis) do
        if type(u) ~= "string" or #u < 4 then break end
        local from, to = uciSquare(u, 1), uciSquare(u, 3)
        if not from or not to then break end
        local piece = st.b[from]
        if piece == "" then break end
        local pt = piece:upper()
        local color = piece:upper() == piece and "w" or "b"
        -- build a pseudo-move (makeMove needs captured/promo/flags)
        local flags = ""
        local promo = ""
        if pt == "P" and math.abs((to % 8) - (from % 8)) == 1 and st.b[to] == "" then
            flags = "ep"
        elseif pt == "P" and math.abs(math.floor(to / 8) - math.floor(from / 8)) == 2 then
            flags = "double"
        elseif pt == "K" and math.abs((to % 8) - (from % 8)) == 2 then
            flags = "castle"
        end
        if #u >= 5 then promo = u:sub(5,5):lower() end
        local m = { from=from, to=to, captured=st.b[to], promo=promo, flags=flags }
        makeMove(st, m)
        if seen[st.hash] then
            reps = reps + 1
            if reps >= 2 then return true end
        else
            seen[st.hash] = true
        end
    end
    return false
end

-- ============================================================
-- Perform move: onBoardMove + fallback clickSquare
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

    local ok, res = pcall(App.onBoardMove, fromSq, toSq, promoId, false)
    if not ok then
        ok, res = pcall(App.onBoardMove, fromSq, toSq, promoId)
    end
    if ok and res ~= false then
        return true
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

-- ============================================================
-- GUI (polished)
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
panel.Size = UDim2.new(0, 270, 0, 185)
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
oppMoveLabel.Text = "Opp pred: —"
oppMoveLabel.TextColor3 = Color3.fromRGB(255, 140, 140)
oppMoveLabel.BackgroundTransparency = 1
oppMoveLabel.Font = Enum.Font.GothamBold
oppMoveLabel.TextSize = 13
oppMoveLabel.TextXAlignment = Enum.TextXAlignment.Left
oppMoveLabel.Parent = panel

local function makeButton(text, baseColor, xOff)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 116, 0, 34)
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
local autoBtn = makeButton("Auto: Off", Color3.fromRGB(72, 92, 138), 142)

-- ============================================================
-- AutoPlay with awaitingPly + repetition guard
-- ============================================================
local autoPlay = false
local lastPly = -1
local awaitingPly = nil
local awaitingSince = 0

local function autoPlayTick()
    if not autoPlay then return end
    local s = liveSession()
    if not s or not s.ucis then return end
    local ply = #s.ucis

    if awaitingPly then
        if ply >= awaitingPly then
            awaitingPly = nil
        elseif os.clock() - awaitingSince > 6 then
            awaitingPly = nil
            lastPly = -1
            return
        else
            return
        end
    end

    if ply == lastPly then return end
    if not isMyTurn(s) then return end
    lastPly = ply

    -- Repetition guard: if we detect a draw, stop
    if isRepetition(s.ucis) then
        status.Text = "Repetition detected — stopping"
        autoPlay = false
        autoBtn.Text = "Auto: Off"
        clearGameArrows()
        return
    end

    syncState()
    local fen = getFen()
    if not fen then return end

    local myMove, score = getBestMove(fen, s.moves or {}, 3)
    if not myMove then return end

    local myUci = moveToUci(myMove)
    myMoveLabel.Text = "My move: " .. myUci
    clearGameArrows()
    drawGameArrow(myUci, Color3.fromRGB(0, 220, 0), ARROW_KEYS.myBest)

    local ok = performMove(myMove)
    if ok then
        awaitingPly = ply + 1
        awaitingSince = os.clock()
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
    local myMove, score = getBestMove(fen, s.moves or {}, 3)
    if not myMove then status.Text = "No move"; return end
    local myUci = moveToUci(myMove)
    myMoveLabel.Text = "My move: " .. myUci
    clearGameArrows()
    drawGameArrow(myUci, Color3.fromRGB(0, 220, 0), ARROW_KEYS.myBest)
    status.Text = "Best found"
end

findBtn.Activated:Connect(findAndDraw)

autoBtn.Activated:Connect(function()
    autoPlay = not autoPlay
    autoBtn.Text = autoPlay and "Auto: On" or "Auto: Off"
    if not autoPlay then
        clearGameArrows()
        myMoveLabel.Text = "My move: —"
        awaitingPly = nil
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

print("[ShokoEngine] LOADED! Panel top-left.")
-- === END PART 4 ===
