-- ============================================================
-- ShokoEngine v9.0 | Opening Book + Style + Mobile GUI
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
    local st = { b = {}, side = "w", castling = "KQkq", ep = -1, hash = 0 }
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
    if type(fen) ~= "string" or #fen < 10 then return nil end
    local parts = {}
    for part in fen:gmatch("%S+") do table.insert(parts, part) end
    if #parts < 1 then return nil end

    local st = {
        b = {}, side = parts[2] or "w", castling = parts[3] or "", ep = -1, hash = 0,
    }
    for i = 0, 63 do st.b[i] = "" end
    if st.side ~= "w" and st.side ~= "b" then st.side = "w" end
    if st.castling == "-" then st.castling = "" end

    local rank, file = 0, 0
    local bstr = parts[1]
    for i = 1, #bstr do
        local c = bstr:sub(i, i)
        if c == "/" then rank = rank + 1; file = 0
        elseif c:match("%d") then file = file + tonumber(c)
        else
            local idx = rank * 8 + file
            if idx >= 0 and idx < 64 then st.b[idx] = c end
            file = file + 1
        end
    end

    if parts[4] and parts[4] ~= "-" and #parts[4] == 2 then
        local f = string.byte(parts[4], 1) - 96
        local r = tonumber(parts[4]:sub(2,2))
        if f and r and f >= 1 and f <= 8 and r >= 1 and r <= 8 then
            st.ep = (8 - r) * 8 + (f - 1)
        end
    end
    return st
end

local function stateFromUcis(ucis)
    if type(ucis) ~= "table" then return nil end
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
    local c = st.castling
    if c == "" then c = "-" end
    return table.concat(rows, "/") .. " " .. st.side .. " " .. c .. " " .. epStr .. " 0 1"
end

local _diagDone = false
local function syncState(verbose)
    local s = App.session
    if not s then
        if verbose then warn("[ShokoEngine] session is nil") end
        return false
    end
    if not _diagDone then
        _diagDone = true
        local keys = {}
        for k, v in pairs(s) do
            if type(v) ~= "table" then
                table.insert(keys, k .. "=" .. tostring(v):sub(1, 40))
            else
                table.insert(keys, k .. "=<table>")
            end
        end
        print("[ShokoEngine] session fields: " .. table.concat(keys, ", "))
    end
    local fenStr = s.fen or s.FEN or s.fenString or s.FENString
    if type(fenStr) == "string" and #fenStr >= 10 then
        local st = stateFromFen(fenStr)
        if st then
            board = st.b; sideToMove = st.side
            castling = st.castling; enPassant = st.ep
            if verbose then print("[ShokoEngine] sync via FEN") end
            return true
        elseif verbose then
            warn("[ShokoEngine] FEN parse failed:", fenStr:sub(1, 80))
        end
    end
    if type(s.ucis) == "table" then
        local st = stateFromUcis(s.ucis)
        if st then
            board = st.b; sideToMove = st.side
            castling = st.castling; enPassant = st.ep
            if verbose then print("[ShokoEngine] sync via ucis, " .. #s.ucis .. " moves") end
            return true
        elseif verbose then
            warn("[ShokoEngine] ucis parse failed")
        end
    end
    if verbose then warn("[ShokoEngine] sync failed: no FEN, no ucis") end
    return false
end

local function getFen()
    local s = App.session
    if s then
        local fenStr = s.fen or s.FEN or s.fenString or s.FENString
        if type(fenStr) == "string" and #fenStr >= 10 then return fenStr end
    end
    if syncState() then
        return boardToFen({ b = board, side = sideToMove, castling = castling, ep = enPassant })
    end
    return nil
end

-- Zobrist — bit32.bxor (Lua 5.1 safe)
local bxor
if bit32 and bit32.bxor then
    bxor = bit32.bxor
else
    bxor = function(a, b)
        a, b = math.floor(a or 0), math.floor(b or 0)
        local r, p = 0, 1
        while a > 0 or b > 0 do
            local aa, bb = a % 2, b % 2
            if aa ~= bb then r = r + p end
            a = (a - aa) / 2; b = (b - bb) / 2; p = p * 2
        end
        return r
    end
end

math.randomseed(1234567)
local function rand31() return math.floor(math.random() * 2147483647) end

local PIECE_TYPES = { "P", "N", "B", "R", "Q", "K" }
local ZOBRIST = { pieces = {}, side = rand31(), castling = {}, ep = {} }
for ci = 1, 2 do
    ZOBRIST.pieces[ci] = {}
    for _, pt in ipairs(PIECE_TYPES) do
        ZOBRIST.pieces[ci][pt] = {}
        for s = 0, 63 do ZOBRIST.pieces[ci][pt][s] = rand31() end
    end
end
for _, k in ipairs({"K","Q","k","q"}) do ZOBRIST.castling[k] = rand31() end
for f = 0, 7 do ZOBRIST.ep[f] = rand31() end

local function pieceTypeIdx(p)
    local u = p:upper()
    for i, pt in ipairs(PIECE_TYPES) do
        if pt == u then return i end
    end
    return nil
end

local function computeHash(st)
    local h = 0
    for i = 0, 63 do
        local p = st.b[i]
        if p ~= "" then
            local ci = (p:upper() == p) and 1 or 2
            local pt = pieceTypeIdx(p)
            if pt then h = bxor(h, ZOBRIST.pieces[ci][PIECE_TYPES[pt]][i]) end
        end
    end
    if st.side == "b" then h = bxor(h, ZOBRIST.side) end
    for _, k in ipairs({"K","Q","k","q"}) do
        if st.castling:find(k, 1, true) then h = bxor(h, ZOBRIST.castling[k]) end
    end
    if st.ep >= 0 then h = bxor(h, ZOBRIST.ep[st.ep % 8]) end
    return h
end

print("[ShokoEngine] Part 1 ready")
-- === END PART 1 ===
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
    if target < 0 then return false end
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

-- FIX: skip captured XOR for ep (handled separately at capSq)
local function makeMove(st, m)
    local b = st.b
    local undo = { captured = b[m.to], cf = -1, castling = st.castling, ep = st.ep, moved = b[m.from], hash = st.hash }
    local p = b[m.from]
    local h = st.hash or 0

    local ci = (p:upper() == p) and 1 or 2
    local pt = pieceTypeIdx(p)
    if pt then h = bxor(h, ZOBRIST.pieces[ci][PIECE_TYPES[pt]][m.from]) end

    -- FIX: ep capture handled below; skip here to avoid wrong-square XOR
    if m.captured ~= "" and m.flags ~= "ep" then
        local cci = (m.captured:upper() == m.captured) and 1 or 2
        local cpt = pieceTypeIdx(m.captured)
        if cpt then h = bxor(h, ZOBRIST.pieces[cci][PIECE_TYPES[cpt]][m.to]) end
    end

    if m.flags == "ep" then
        local capSq = m.to + (st.side == "w" and 8 or -8)
        undo.captured = b[capSq]; undo.cf = capSq; b[capSq] = ""
        local epColor = st.side == "w" and 2 or 1
        h = bxor(h, ZOBRIST.pieces[epColor]["P"][capSq])
    end

    local dest = m.promo ~= "" and m.promo or p
    local dci = (dest:upper() == dest) and 1 or 2
    local dpt = pieceTypeIdx(dest)
    if dpt then h = bxor(h, ZOBRIST.pieces[dci][PIECE_TYPES[dpt]][m.to]) end
    b[m.to] = dest; b[m.from] = ""

    if m.flags == "castle" then
        local rFrom, rTo
        if m.to == 62 then rFrom, rTo = 63, 61
        elseif m.to == 58 then rFrom, rTo = 56, 59
        elseif m.to == 6 then rFrom, rTo = 7, 5
        elseif m.to == 2 then rFrom, rTo = 0, 3 end
        if rFrom then
            local rook = b[rFrom]
            local rci = (rook:upper() == rook) and 1 or 2
            h = bxor(h, bxor(ZOBRIST.pieces[rci]["R"][rFrom], ZOBRIST.pieces[rci]["R"][rTo]))
            b[rTo] = rook; b[rFrom] = ""
        end
    end

    local c = st.castling
    local oldC = c
    if p == "K" then c = c:gsub("K", ""):gsub("Q", "")
    elseif p == "k" then c = c:gsub("k", ""):gsub("q", "") end
    if m.from == 56 or m.to == 56 then c = c:gsub("Q", "") end
    if m.from == 63 or m.to == 63 then c = c:gsub("K", "") end
    if m.from == 0 or m.to == 0 then c = c:gsub("q", "") end
    if m.from == 7 or m.to == 7 then c = c:gsub("k", "") end
    for _, k in ipairs({"K","Q","k","q"}) do
        if oldC:find(k, 1, true) and not c:find(k, 1, true) then
            h = bxor(h, ZOBRIST.castling[k])
        end
    end
    st.castling = c

    if st.ep >= 0 then h = bxor(h, ZOBRIST.ep[st.ep % 8]) end
    st.ep = -1
    if m.flags == "double" then
        st.ep = m.from + (st.side == "w" and -8 or 8)
        h = bxor(h, ZOBRIST.ep[st.ep % 8])
    end

    h = bxor(h, ZOBRIST.side)
    st.side = enemySide(st.side)
    st.hash = h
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

local function makeNull(st)
    local undo = { side = st.side, ep = st.ep, hash = st.hash }
    local h = st.hash or 0
    if st.ep >= 0 then h = bxor(h, ZOBRIST.ep[st.ep % 8]) end
    st.ep = -1
    st.side = enemySide(st.side)
    h = bxor(h, ZOBRIST.side)
    st.hash = h
    return undo
end

local function unmakeNull(st, undo)
    st.side = undo.side; st.ep = undo.ep; st.hash = undo.hash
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
local PAWN_ISOLATED_PENALTY = -12
local PAWN_DOUBLED_PENALTY = -10
local PAWN_CONNECTED_BONUS = 8
local BISHOP_PAIR_BONUS = 30
local ROOK_OPEN_FILE_BONUS = 15
local ROOK_SEMI_OPEN_BONUS = 8
local KING_SHIELD_BONUS = 8
local PASSED_BONUS_BY_DIST = { 0, 90, 70, 50, 30, 15, 0, 0 }
local KING_DANGER_WEIGHT = { Q = 6, R = 3, B = 2, N = 2, P = 1 }
local KING_DANGER_SCALE = 3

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

local function isPassedPawn(st, sqIdx, side)
    local f = sqIdx % 8
    local r = math.floor(sqIdx / 8)
    local enemyPawn = side == "w" and "p" or "P"
    local startR, endR
    if side == "w" then startR, endR = 0, r - 1
    else startR, endR = r + 1, 7 end
    for _, df in ipairs({-1, 0, 1}) do
        local nf = f + df
        if nf >= 0 and nf < 8 then
            for rr = startR, endR do
                if rr >= 0 and rr < 8 then
                    if st.b[rr * 8 + nf] == enemyPawn then return false end
                end
            end
        end
    end
    return true
end

local function passedPawnBonus(st)
    local w, b = 0, 0
    for i = 0, 63 do
        local p = st.b[i]
        if p == "P" and isPassedPawn(st, i, "w") then
            local dist = math.floor(i / 8)
            w = w + (PASSED_BONUS_BY_DIST[dist + 1] or 0)
        elseif p == "p" and isPassedPawn(st, i, "b") then
            local dist = 7 - math.floor(i / 8)
            b = b + (PASSED_BONUS_BY_DIST[dist + 1] or 0)
        end
    end
    return w - b
end

local function kingDanger(st, side)
    local kSq = findKing(st, side)
    if kSq < 0 then return 0 end
    local kf, kr = kSq % 8, math.floor(kSq / 8)
    local danger, enemy = 0, enemySide(side)
    for i = 0, 63 do
        local p = st.b[i]
        if p ~= "" and colorOf(p) == enemy then
            local f, r = i % 8, math.floor(i / 8)
            local df, dr = math.abs(f - kf), math.abs(r - kr)
            if df <= 2 and dr <= 2 then
                local w = KING_DANGER_WEIGHT[p:upper()] or 0
                if w > 0 then
                    local dist = math.max(df, dr)
                    danger = danger + w * (3 - dist)
                end
            end
        end
    end
    return danger * KING_DANGER_SCALE
end

local function kingShield(st, kingSq, side)
    if kingSq < 0 then return 0 end
    local kf = kingSq % 8
    local kr = math.floor(kingSq / 8)
    local dir = side == "w" and -1 or 1
    local pawnChar = side == "w" and "P" or "p"
    local count = 0
    for df = -1, 1 do
        local f = kf + df
        if f >= 0 and f < 8 then
            local r1, r2 = kr + dir, kr + 2 * dir
            if r1 >= 0 and r1 < 8 and st.b[r1 * 8 + f] == pawnChar then count = count + 1
            elseif r2 >= 0 and r2 < 8 and st.b[r2 * 8 + f] == pawnChar then count = count + 1 end
        end
    end
    return count
end

local function pawnStructureEval(st)
    local score = 0
    local filesWhite, filesBlack = {}, {}
    for fi = 0, 7 do filesWhite[fi] = 0; filesBlack[fi] = 0 end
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
    return score, filesWhite, filesBlack
end

local function evaluate(st)
    local score, b = 0, st.b
    local endgame = isEndgame(st)
    local whiteBishops, blackBishops = 0, 0
    local whiteRooks, blackRooks = {}, {}
    for i = 0, 63 do
        local p = b[i]
        if p ~= "" then
            local w, u = isWhitePiece(p), p:upper()
            local tbl = PST[u]
            if u == "K" and endgame then tbl = KING_ENDGAME_PST end
            local idx = w and i or ((7 - math.floor(i / 8)) * 8 + (i % 8))
            local v = VALUES[u] + (tbl and tbl[idx] or 0)
            if w then score = score + v else score = score - v end
            if u == "B" then
                if w then whiteBishops = whiteBishops + 1 else blackBishops = blackBishops + 1 end
            elseif u == "R" then
                if w then table.insert(whiteRooks, i) else table.insert(blackRooks, i) end
            end
        end
    end
    if whiteBishops >= 2 then score = score + BISHOP_PAIR_BONUS end
    if blackBishops >= 2 then score = score - BISHOP_PAIR_BONUS end
    local ps, filesW, filesB = pawnStructureEval(st)
    score = score + (st.side == "w" and ps or -ps)
    score = score + passedPawnBonus(st)
    for _, rSq in ipairs(whiteRooks) do
        local f = rSq % 8
        if filesW[f] == 0 and filesB[f] == 0 then score = score + ROOK_OPEN_FILE_BONUS
        elseif filesW[f] == 0 then score = score + ROOK_SEMI_OPEN_BONUS end
    end
    for _, rSq in ipairs(blackRooks) do
        local f = rSq % 8
        if filesW[f] == 0 and filesB[f] == 0 then score = score - ROOK_OPEN_FILE_BONUS
        elseif filesB[f] == 0 then score = score - ROOK_SEMI_OPEN_BONUS end
    end
    if not endgame then
        local wS = kingShield(st, findKing(st, "w"), "w")
        local bS = kingShield(st, findKing(st, "b"), "b")
        score = score + wS * KING_SHIELD_BONUS - bS * KING_SHIELD_BONUS
        score = score - kingDanger(st, "w") + kingDanger(st, "b")
    end
    return st.side == "w" and score or -score
end

local function quiescence(st, alpha, beta, depthLeft)
    depthLeft = depthLeft or 4
    local standPat = evaluate(st)
    if standPat >= beta then return beta end
    if standPat > alpha then alpha = standPat end
    if depthLeft == 0 then return alpha end

    local moves = genPseudo(st)
    local captures = {}
    for _, m in ipairs(moves) do
        if m.captured ~= "" or m.promo ~= "" then table.insert(captures, m) end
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
        local skip = false
        if m.captured ~= "" and m.promo == "" then
            local capValue = VALUES[m.captured:upper()] or 0
            if standPat + capValue + 200 < alpha then skip = true end
        end
        if not skip then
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
    end
    return alpha
end

local TT_SIZE = 100000
local TT = {}
local TT_EXACT, TT_LOWER, TT_UPPER = 1, 2, 3
local ttCount = 0
local function ttClear() TT = {}; ttCount = 0 end

local function ttStore(hash, depth, score, flag, move)
    if ttCount >= TT_SIZE then
        local newTT, kept = {}, 0
        for k, v in pairs(TT) do
            if kept % 2 == 0 then newTT[k] = v; kept = kept + 1 end
        end
        TT = newTT; ttCount = kept
    end
    if TT[hash] == nil then ttCount = ttCount + 1 end
    TT[hash] = { depth = depth, score = score, flag = flag, move = move }
end

local function ttProbe(hash, depth, alpha, beta)
    local e = TT[hash]
    if not e or e.depth < depth then return nil, e and e.move or nil end
    if e.flag == TT_EXACT then return e.score, e.move end
    if e.flag == TT_LOWER and e.score >= beta then return e.score, e.move end
    if e.flag == TT_UPPER and e.score <= alpha then return e.score, e.move end
    return nil, e.move
end

local killers = {}
local history = {}

local function sameMove(a, b)
    return a and b and a.from == b.from and a.to == b.to and a.promo == b.promo
end

local function scoreMove(m, depth, ttMove)
    if ttMove and sameMove(m, ttMove) then return 2000000 end
    if m.captured ~= "" then
        local victim = VALUES[m.captured:upper()] or 0
        return 1000000 + victim * 10
    end
    if m.promo ~= "" then return 900000 + (VALUES[m.promo:upper()] or 0) end
    local k = killers[depth]
    if k then
        if sameMove(m, k[1]) then return 800000 end
        if sameMove(m, k[2]) then return 700000 end
    end
    if m.flags == "castle" then return 50000 end
    return history[m.from] and history[m.from][m.to] or 0
end

local function search(st, depth, alpha, beta, allowNull)
    if allowNull == nil then allowNull = true end
    local mySide = st.side
    local inCheck = IsAttacked(st, findKing(st, mySide), enemySide(mySide))
    if depth == 0 and inCheck then depth = 1 end
    if depth <= 0 then return quiescence(st, alpha, beta, 4) end

    if depth == 1 and not inCheck and not isEndgame(st) then
        local standPat = evaluate(st)
        if standPat + 300 < alpha then
            local qScore = quiescence(st, alpha, beta, 4)
            if qScore < alpha then return qScore end
        end
    end

    local ttScore, ttMove = ttProbe(st.hash, depth, alpha, beta)
    if ttScore then return ttScore end

    local alphaOrig = alpha

    if allowNull and not inCheck and depth >= 3 and not isEndgame(st) then
        local nullUndo = makeNull(st)
        local nullScore = -search(st, depth - 3, -beta, -beta + 1, false)
        unmakeNull(st, nullUndo)
        if nullScore >= beta then return beta end
    end

    local moves = genPseudo(st)
    table.sort(moves, function(a, b)
        return scoreMove(a, depth, ttMove) > scoreMove(b, depth, ttMove)
    end)

    local best, bestMove = -math.huge, nil
    local legalCount, moveCount = 0, 0

    for _, m in ipairs(moves) do
        moveCount = moveCount + 1
        local isQuiet = m.captured == "" and m.promo == ""
        local undo = makeMove(st, m)
        if not IsAttacked(st, findKing(st, mySide), st.side) then
            legalCount = legalCount + 1
            local reduction = 0
            if depth >= 3 and isQuiet and moveCount > 3 and not inCheck then
                reduction = 1
                if moveCount > 6 then reduction = 2 end
            end
            local score
            if reduction > 0 then
                score = -search(st, depth - 1 - reduction, -beta, -alpha, true)
                if score > alpha then
                    score = -search(st, depth - 1, -beta, -alpha, true)
                end
            else
                score = -search(st, depth - 1, -beta, -alpha, true)
            end
            unmakeMove(st, m, undo)
            if score > best then best = score; bestMove = m end
            if score > alpha then alpha = score end
            if alpha >= beta then
                if isQuiet then
                    local k = killers[depth] or { nil, nil }
                    if not sameMove(k[1], m) then k[2] = k[1]; k[1] = m end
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
        if inCheck then return -100000 + (10 - depth) else return 0 end
    end

    local flag
    if best <= alphaOrig then flag = TT_UPPER
    elseif best >= beta then flag = TT_LOWER
    else flag = TT_EXACT end
    ttStore(st.hash, depth, best, flag, bestMove)
    return best
end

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

-- Returns: bestMove, bestScore, completedDepth, rootScores (uci -> score)
local function getBestMove(fen, movesTable, maxDepth, blacklist)
    local bestUci, score
    bestUci, score = tryBot(Bot, fen, movesTable, maxDepth)
    if not bestUci then bestUci, score = tryBot(VortexBot, fen, movesTable, maxDepth) end

    if bestUci then
        local move = uciToMove(bestUci)
        if move then
            if syncState() then
                local st = { b = board, side = sideToMove, castling = castling, ep = enPassant }
                local legal = legalMoves(st)
                for _, lm in ipairs(legal) do
                    if lm.from == move.from and lm.to == move.to then return move, score, 0, nil end
                end
                warn("[ShokoEngine] Bot move rejected:", bestUci)
            else
                return move, score, 0, nil
            end
        end
    end

    if not syncState() then return nil end
    local st = { b = board, side = sideToMove, castling = castling, ep = enPassant }
    st.hash = computeHash(st)
    local moves = legalMoves(st)

    if blacklist and next(blacklist) ~= nil then
        local filtered = {}
        for _, m in ipairs(moves) do
            if not blacklist[moveToUciStr(m)] then table.insert(filtered, m) end
        end
        if #filtered > 0 then moves = filtered end
    end
    if #moves == 0 then return nil end

    killers = {}; history = {}; ttClear()
    maxDepth = maxDepth or 5
    local bestMove = moves[1]
    local bestScore = -math.huge
    local timeBudget = 2.5
    local startTime = os.clock()
    local completedDepth = 0
    local rootScores = nil

    for depth = 1, maxDepth do
        local depthBest, depthScore = nil, -math.huge
        local depthScores = {}
        local timedOut = false
        local alpha = -math.huge
        for _, m in ipairs(moves) do
            local undo = makeMove(st, m)
            local s = -search(st, depth - 1, -math.huge, -alpha, true)
            unmakeMove(st, m, undo)
            depthScores[moveToUciStr(m)] = s
            if s > alpha then alpha = s; depthBest = m; depthScore = s end
            if os.clock() - startTime > timeBudget then timedOut = true; break end
        end
        if depthBest and not timedOut then
            bestMove = depthBest; bestScore = depthScore; completedDepth = depth
            rootScores = depthScores
            print(string.format("[ShokoEngine] depth %d best=%s score=%d", depth, moveToUciStr(bestMove), math.floor(bestScore)))
        else
            break
        end
    end
    return bestMove, bestScore, completedDepth, rootScores
end

print("[ShokoEngine] Part 3 ready")
-- === END PART 3 ===
-- ============================================================
-- Opening Book DB (50 entries)
-- ============================================================
local OPENING_DB = {
    -- White e4 openings
    { sig = "e2e4", name = "King's Pawn", style = "solid", gambit = false, weight = 100 },
    { sig = "e2e4 e7e5 g1f3 b8c6 f1c4", name = "Italian Game", style = "solid", gambit = false, weight = 100 },
    { sig = "e2e4 e7e5 g1f3 b8c6 f1b5", name = "Ruy Lopez", style = "solid", gambit = false, weight = 90 },
    { sig = "e2e4 e7e5 g1f3 b8c6 d2d4", name = "Scotch Game", style = "positional", gambit = false, weight = 70 },
    { sig = "e2e4 e7e5 g1f3 b8c6 b1c3", name = "Four Knights Game", style = "solid", gambit = false, weight = 60 },
    { sig = "e2e4 e7e5 g1f3 g8f6", name = "Petrov Defense", style = "solid", gambit = false, weight = 70 },
    { sig = "e2e4 e7e5 f2f4", name = "King's Gambit", style = "aggressive", gambit = true, weight = 80 },
    { sig = "e2e4 e7e5 b1c3", name = "Vienna Game", style = "positional", gambit = false, weight = 60 },
    { sig = "e2e4 e7e5 g1f3 b8c6 d2d4 e5d4 c2c3", name = "Danish Gambit", style = "aggressive", gambit = true, weight = 70 },
    { sig = "e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 b2b4", name = "Evans Gambit", style = "aggressive", gambit = true, weight = 60 },

    -- White d4 openings
    { sig = "d2d4", name = "Queen's Pawn", style = "positional", gambit = false, weight = 100 },
    { sig = "d2d4 d7d5 c2c4", name = "Queen's Gambit", style = "positional", gambit = true, weight = 100 },
    { sig = "d2d4 d7d5 g1f3 g8f6 c1f4", name = "London System", style = "solid", gambit = false, weight = 70 },
    { sig = "d2d4 g8f6 c2c4 e7e6 g2g3", name = "Catalan Opening", style = "positional", gambit = false, weight = 60 },
    { sig = "d2d4 g8f6 c1g5", name = "Trompowsky Attack", style = "positional", gambit = false, weight = 50 },

    -- White flank openings
    { sig = "c2c4", name = "English Opening", style = "positional", gambit = false, weight = 70 },
    { sig = "g1f3", name = "Réti Opening", style = "positional", gambit = false, weight = 60 },
    { sig = "b2b3", name = "Nimzo-Larsen Attack", style = "positional", gambit = false, weight = 40 },
    { sig = "f2f4", name = "Bird's Opening", style = "aggressive", gambit = true, weight = 40 },

    -- Black responses to e4
    { sig = "e2e4 e7e5", name = "Open Game", style = "solid", gambit = false, weight = 100 },
    { sig = "e2e4 c7c5", name = "Sicilian Defense", style = "aggressive", gambit = false, weight = 100 },
    { sig = "e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6", name = "Sicilian Najdorf", style = "positional", gambit = false, weight = 90 },
    { sig = "e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 g7g6", name = "Sicilian Dragon", style = "aggressive", gambit = false, weight = 80 },
    { sig = "e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 g8f6 b1c3 e7e5", name = "Sicilian Sveshnikov", style = "positional", gambit = false, weight = 75 },
    { sig = "e2e4 e7e6", name = "French Defense", style = "solid", gambit = false, weight = 80 },
    { sig = "e2e4 c7c6", name = "Caro-Kann Defense", style = "solid", gambit = false, weight = 80 },
    { sig = "e2e4 d7d6 d2d4 g8f6 b1c3 g7g6", name = "Pirc Defense", style = "positional", gambit = false, weight = 60 },
    { sig = "e2e4 d7d5", name = "Scandinavian Defense", style = "aggressive", gambit = false, weight = 50 },
    { sig = "e2e4 g8f6", name = "Alekhine Defense", style = "positional", gambit = false, weight = 40 },
    { sig = "e2e4 g7g6", name = "Modern Defense", style = "positional", gambit = false, weight = 50 },

    -- Black responses to d4
    { sig = "d2d4 g8f6 c2c4 e7e6 b1c3 f8b4", name = "Nimzo-Indian Defense", style = "positional", gambit = false, weight = 90 },
    { sig = "d2d4 g8f6 c2c4 g7g6", name = "King's Indian Defense", style = "aggressive", gambit = false, weight = 80 },
    { sig = "d2d4 g8f6 c2c4 g7g6 b1c3 d7d5", name = "Grünfeld Defense", style = "positional", gambit = false, weight = 70 },
    { sig = "d2d4 d7d5 c2c4 e7e6", name = "Queen's Gambit Declined", style = "solid", gambit = false, weight = 90 },
    { sig = "d2d4 d7d5 c2c4 d5c4", name = "Queen's Gambit Accepted", style = "solid", gambit = false, weight = 60 },
    { sig = "d2d4 d7d5 c2c4 c7c6", name = "Slav Defense", style = "solid", gambit = false, weight = 70 },
    { sig = "d2d4 g8f6 c2c4 c7c5", name = "Benoni Defense", style = "aggressive", gambit = false, weight = 50 },
    { sig = "d2d4 f7f5", name = "Dutch Defense", style = "aggressive", gambit = false, weight = 50 },

    -- Counters (extend specific lines)
    { sig = "e2e4 e7e5 g1f3 b8c6 f1c4 g8f6", name = "Two Knights Defense", style = "aggressive", gambit = false, weight = 70 },
    { sig = "e2e4 e7e5 g1f3 b8c6 f1c4 f8c5", name = "Giuoco Piano", style = "solid", gambit = false, weight = 75 },
    { sig = "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6", name = "Ruy Lopez Morphy", style = "positional", gambit = false, weight = 80 },

    -- Black gambits
    { sig = "d2d4 g8f6 c2c4 e7e5", name = "Budapest Gambit", style = "aggressive", gambit = true, weight = 50 },
    { sig = "d2d4 g8f6 c2c4 c7c5 d4d5 b7b5", name = "Benko Gambit", style = "aggressive", gambit = true, weight = 50 },
    { sig = "d2d4 e7e5", name = "Englund Gambit", style = "aggressive", gambit = true, weight = 30 },
    { sig = "e2e4 e7e5 g1f3 f7f5", name = "Latvian Gambit", style = "aggressive", gambit = true, weight = 30 },
    { sig = "e2e4 e7e5 g1f3 d7d5", name = "Elephant Gambit", style = "aggressive", gambit = true, weight = 25 },
    { sig = "e2e4 e7e5 g1f3 b8c6 f3e5", name = "Halloween Gambit", style = "aggressive", gambit = true, weight = 20 },
    { sig = "e2e4 e7e5 g1f3 g8f6 f3e5 d7d6", name = "Cochrane Gambit", style = "aggressive", gambit = true, weight = 25 },
    { sig = "e2e4 c7c5 d2d4 c5d4 c2c3", name = "Smith-Morra Gambit", style = "aggressive", gambit = true, weight = 40 },
    { sig = "d2d4 d7d5 e2e4 d5e4 f2f3", name = "Blackmar-Diemer Gambit", style = "aggressive", gambit = true, weight = 35 },
}

-- Style modifiers
local STYLE_MODIFIERS = {
    auto = {},
    solid = { gambit = -50, solid = 30, positional = 0, aggressive = -10 },
    positional = { gambit = -40, solid = 0, positional = 40, aggressive = -10 },
    aggressive = { gambit = 50, solid = -20, positional = -10, aggressive = 40 },
}

local currentStyle = "auto"
local STYLE_LIST = { "auto", "positional", "solid", "aggressive" }
local STYLE_NAMES = { auto = "Auto", positional = "Positional", solid = "Solid", aggressive = "Aggressive" }

local BOOK_TREE = {}

local function buildBook()
    local start = newGameState()
    start.hash = computeHash(start)

    for _, entry in ipairs(OPENING_DB) do
        local st = { b = {}, side = start.side, castling = start.castling, ep = start.ep, hash = start.hash }
        for i = 0, 63 do st.b[i] = start.b[i] end

        local moves = {}
        for m in entry.sig:gmatch("%S+") do table.insert(moves, m) end

        for _, uci in ipairs(moves) do
            local h = st.hash
            if not BOOK_TREE[h] then BOOK_TREE[h] = {} end

            local existing = BOOK_TREE[h][uci]
            if not existing then
                BOOK_TREE[h][uci] = {
                    weight = entry.weight, style = entry.style,
                    name = entry.name, gambit = entry.gambit,
                }
            else
                if entry.weight > existing.weight then
                    existing.weight = entry.weight
                    existing.style = entry.style
                    existing.name = entry.name
                end
                if entry.gambit then existing.gambit = true end
            end

            local from = uciSquare(uci, 1)
            local to = uciSquare(uci, 3)
            local promo = #uci >= 5 and uci:sub(5,5) or ""
            local piece = st.b[from]
            local pt = piece:upper()
            local captured = st.b[to]
            local flags = ""
            if pt == "P" and captured == "" and math.abs((to%8)-(from%8)) == 1 then
                flags = "ep"
                captured = st.side == "w" and "p" or "P"
            elseif pt == "P" and math.abs(math.floor(to/8)-math.floor(from/8)) == 2 then
                flags = "double"
            elseif pt == "K" and math.abs((to%8)-(from%8)) == 2 then
                flags = "castle"
            end
            if promo ~= "" then flags = "promo" end
            local m = { from = from, to = to, captured = captured, promo = promo, flags = flags }
            makeMove(st, m)
        end
    end

    local count = 0
    for _ in pairs(BOOK_TREE) do count = count + 1 end
    print("[ShokoEngine] Book built: " .. count .. " positions, " .. #OPENING_DB .. " openings")
end

local function applyStyleWeight(meta)
    local mods = STYLE_MODIFIERS[currentStyle] or {}
    local mod
    if meta.gambit then mod = mods.gambit or 0
    else mod = mods[meta.style] or 0 end
    return meta.weight + mod
end

local function getBookMove(st)
    local entries = BOOK_TREE[st.hash]
    if not entries then return nil, nil end
    local best, bestW = nil, -999999
    for uci, meta in pairs(entries) do
        local w = applyStyleWeight(meta)
        if w >= 20 and w > bestW then
            bestW = w
            best = { uci = uci, meta = meta, effWeight = w }
        end
    end
    return best and best.uci, best and best.meta
end

-- Wrapper: book-first, engine-fallback
-- Returns: move, score, depth, fromBook (true/false)
local function getBestMoveWithBook(fen, movesTable, maxDepth, blacklist)
    if syncState() then
        local st = { b = board, side = sideToMove, castling = castling, ep = enPassant }
        st.hash = computeHash(st)

        local bookUci, bookMeta = getBookMove(st)
        if bookUci and bookMeta then
            -- Verify book move is legal (sanity check)
            local legal = legalMoves(st)
            local bookLegal = nil
            for _, lm in ipairs(legal) do
                if moveToUciStr(lm) == bookUci then bookLegal = lm; break end
            end

            if bookLegal then
                -- Gambit: trust book (no engine override)
                if bookMeta.gambit then
                    return bookLegal, bookMeta.weight, 0, true
                end
                -- Non-gambit: check engine override
                local engineBest, engineScore, depth, rootScores = getBestMove(fen, movesTable, maxDepth, blacklist)
                if engineBest then
                    local engineUci = moveToUciStr(engineBest)
                    if bookUci == engineUci then
                        return engineBest, engineScore, depth, true
                    end
                    local bookScore = rootScores and rootScores[bookUci]
                    if bookScore and (engineScore - bookScore) >= 150 then
                        -- Engine significantly better: override
                        return engineBest, engineScore, depth, false
                    end
                end
                return bookLegal, bookMeta.weight, 0, true
            end
        end
    end
    -- Out of book: use engine
    local m, s, d = getBestMove(fen, movesTable, maxDepth, blacklist)
    return m, s, d, false
end

-- ============================================================
-- analyzeHistory — determine opening names per color
-- ============================================================
local function applyMoveRaw(st, uci)
    local from = uciSquare(uci, 1)
    local to = uciSquare(uci, 3)
    if not from or not to then return false end
    local piece = st.b[from]
    if not piece or piece == "" then return false end
    local pt = piece:upper()
    local promo = #uci >= 5 and uci:sub(5,5) or ""
    local captured = st.b[to]
    local flags = ""
    if pt == "P" and captured == "" and math.abs((to%8)-(from%8)) == 1 then
        flags = "ep"
        captured = st.side == "w" and "p" or "P"
    elseif pt == "P" and math.abs(math.floor(to/8)-math.floor(from/8)) == 2 then
        flags = "double"
    elseif pt == "K" and math.abs((to%8)-(from%8)) == 2 then
        flags = "castle"
    end
    if promo ~= "" then flags = "promo" end
    local m = { from = from, to = to, captured = captured, promo = promo, flags = flags }
    makeMove(st, m)
    return true
end

-- Returns: myOpen (or nil), oppOpen (or nil), myColor
--   each is { name, gambit } or nil (out of book)
local function analyzeHistory(ucis)
    local st = newGameState()
    st.hash = computeHash(st)

    -- Walk through history, track last book move per color
    local whiteLast, blackLast = nil, nil
    for _, uci in ipairs(ucis) do
        local h = st.hash
        local entries = BOOK_TREE[h]
        local mover = st.side  -- "w" or "b"

        local meta = entries and entries[uci]
        if meta then
            if mover == "w" then whiteLast = { name = meta.name, gambit = meta.gambit }
            else blackLast = { name = meta.name, gambit = meta.gambit } end
        else
            -- Out of book — this color's opening is now "Unknown"
            if mover == "w" then whiteLast = false  -- sentinel for "played out of book"
            else blackLast = false end
        end

        if not applyMoveRaw(st, uci) then break end
    end

    return whiteLast, blackLast
end

-- ============================================================
-- Brilliant detection
-- ============================================================
local function isBrilliant(st, move, scoreBefore, scoreAfter)
    if not st.hash then st.hash = computeHash(st) end
    local movingPiece = st.b[move.from]
    if not movingPiece or movingPiece == "" then return false, nil end
    local capturedValue = 0
    if move.captured ~= "" then capturedValue = VALUES[move.captured:upper()] or 0 end

    local undo = makeMove(st, move)
    local pieceAtDest = st.b[move.to]
    local destValue = pieceAtDest ~= "" and (VALUES[pieceAtDest:upper()] or 0) or 0
    local destAttacked = IsAttacked(st, move.to, st.side)
    local oppKing = findKing(st, st.side)
    local oppInCheck = oppKing >= 0 and IsAttacked(st, oppKing, st.side)
    unmakeMove(st, move, undo)

    if not destAttacked then return false, nil end
    local potentialLoss = destValue - capturedValue
    if potentialLoss < 200 then return false, nil end
    if scoreBefore and scoreAfter and scoreAfter >= scoreBefore - 100 then
        return true, "sacrifice with compensation"
    end
    if oppInCheck then return true, "sacrifice with check" end
    return false, nil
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
        for _, key in pairs(ARROW_KEYS) do pcall(App.board.setArrow, App.board, key, nil) end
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
-- performMove
-- ============================================================
local function clickSquare(boardGui, idx)
    local fr = boardGui and boardGui:FindFirstChild("S" .. tostring(idx + 1))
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
        if not ok then ok, res = pcall(App.onBoardMove, fromSq, toSq, promoId) end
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

-- Build the book now
buildBook()

print("[ShokoEngine] Part 4 ready")
-- === END PART 4 ===
local function liveSession()
    local s = App and App.session
    if not s then return nil end
    if type(s.ucis) == "table" then return s end
    if type(s.fen) == "string" and #s.fen > 10 then return s end
    if type(s.FEN) == "string" and #s.FEN > 10 then return s end
    if type(s.fenString) == "string" and #s.fenString > 10 then return s end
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
        return ((#s.ucis % 2 == 0) and "w" or "b") == me
    end
    return true
end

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
panel.Size = UDim2.new(0, 290, 0, 245)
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
myMoveLabel.Size = UDim2.new(1, -24, 0, 20)
myMoveLabel.Position = UDim2.new(0, 12, 0, 56)
myMoveLabel.Text = "My move: —"
myMoveLabel.TextColor3 = Color3.fromRGB(120, 225, 140)
myMoveLabel.BackgroundTransparency = 1
myMoveLabel.Font = Enum.Font.GothamBold
myMoveLabel.TextSize = 12
myMoveLabel.TextXAlignment = Enum.TextXAlignment.Left
myMoveLabel.Parent = panel

local myBookLabel = Instance.new("TextLabel")
myBookLabel.Size = UDim2.new(1, -24, 0, 18)
myBookLabel.Position = UDim2.new(0, 12, 0, 76)
myBookLabel.Text = "My: —"
myBookLabel.TextColor3 = Color3.fromRGB(150, 150, 170)
myBookLabel.BackgroundTransparency = 1
myBookLabel.Font = Enum.Font.Gotham
myBookLabel.TextSize = 11
myBookLabel.TextXAlignment = Enum.TextXAlignment.Left
myBookLabel.Parent = panel

local oppBookLabel = Instance.new("TextLabel")
oppBookLabel.Size = UDim2.new(1, -24, 0, 18)
oppBookLabel.Position = UDim2.new(0, 12, 0, 94)
oppBookLabel.Text = "Opp: —"
oppBookLabel.TextColor3 = Color3.fromRGB(200, 140, 140)
oppBookLabel.BackgroundTransparency = 1
oppBookLabel.Font = Enum.Font.Gotham
oppBookLabel.TextSize = 11
oppBookLabel.TextXAlignment = Enum.TextXAlignment.Left
oppBookLabel.Parent = panel

-- Style button (cycles on tap, mobile-friendly)
local styleBtn = Instance.new("TextButton")
styleBtn.Size = UDim2.new(1, -24, 0, 28)
styleBtn.Position = UDim2.new(0, 12, 0, 118)
styleBtn.Text = "Style: Auto  ▾"
styleBtn.TextSize = 12
styleBtn.Font = Enum.Font.GothamBold
styleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
styleBtn.BackgroundColor3 = Color3.fromRGB(45, 55, 80)
styleBtn.BorderSizePixel = 0
styleBtn.AutoButtonColor = false
styleBtn.Active = true
styleBtn.Parent = panel
Instance.new("UICorner", styleBtn).CornerRadius = UDim.new(0, 8)

local styleIndex = 1
styleBtn.Activated:Connect(function()
    styleIndex = (styleIndex % #STYLE_LIST) + 1
    currentStyle = STYLE_LIST[styleIndex]
    styleBtn.Text = "Style: " .. (STYLE_NAMES[currentStyle] or "Auto") .. "  ▾"
end)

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
-- Display update helper
-- ============================================================
local function updateBookDisplay(ucis)
    if not ucis or #ucis == 0 then
        myBookLabel.Text = "My: —"
        oppBookLabel.Text = "Opp: —"
        return
    end
    local whiteLast, blackLast = analyzeHistory(ucis)

    -- Determine user's color (assume user is white if first move is white's)
    -- Simple heuristic: use isMyTurn to guess
    local s = App.session
    local userColor = "w"
    if s and s.side then
        -- If it's our turn and side is "b", we're black
        if isMyTurn(s) and s.side == "b" then userColor = "b"
        elseif isMyTurn(s) and s.side == "w" then userColor = "w" end
    end

    local myLast = (userColor == "w") and whiteLast or blackLast
    local oppLast = (userColor == "w") and blackLast or whiteLast

    if myLast == false then
        myBookLabel.Text = "My: Not found in the Database"
        myBookLabel.TextColor3 = Color3.fromRGB(180, 140, 90)
    elseif myLast then
        local g = myLast.gambit and " ⚔️" or ""
        myBookLabel.Text = "My: " .. myLast.name .. g
        myBookLabel.TextColor3 = myLast.gambit and Color3.fromRGB(255, 200, 100) or Color3.fromRGB(150, 200, 170)
    else
        myBookLabel.Text = "My: —"
        myBookLabel.TextColor3 = Color3.fromRGB(150, 150, 170)
    end

    if oppLast == false then
        oppBookLabel.Text = "Opp: Not found in the Database"
        oppBookLabel.TextColor3 = Color3.fromRGB(180, 140, 90)
    elseif oppLast then
        local g = oppLast.gambit and " ⚔️" or ""
        oppBookLabel.Text = "Opp: " .. oppLast.name .. g
        oppBookLabel.TextColor3 = oppLast.gambit and Color3.fromRGB(255, 160, 100) or Color3.fromRGB(200, 140, 140)
    else
        oppBookLabel.Text = "Opp: —"
        oppBookLabel.TextColor3 = Color3.fromRGB(200, 140, 140)
    end
end

-- ============================================================
-- AutoPlay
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
            moveState = "idle"; attemptedUci = nil
            return
        end
        if os.clock() - attemptedAt > 2.5 then
            warn("[auto] move FAILED:", attemptedUci, "at ply", attemptedPly)
            failedMoves[attemptedPly] = failedMoves[attemptedPly] or {}
            failedMoves[attemptedPly][attemptedUci] = true
            moveState = "idle"; attemptedUci = nil; lastPly = -1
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
    if not syncState(true) then
        warn("[auto] syncState failed")
        lastPly = -1
        return
    end
    local fen = getFen()
    if not fen then warn("[auto] no FEN"); return end

    local stCurrent = { b = board, side = sideToMove, castling = castling, ep = enPassant }
    stCurrent.hash = computeHash(stCurrent)
    local scoreBefore = evaluate(stCurrent)

    local blacklist = failedMoves[ply] or {}
    local myMove, score, depth, fromBook = getBestMoveWithBook(fen, s.moves or {}, 5, blacklist)
    if not myMove then warn("[auto] no move"); return end

    local brilliant = false
    if not fromBook then
        brilliant = isBrilliant(stCurrent, myMove, scoreBefore, score)
    end
    local myUci = moveToUciStr(myMove)

    myMoveLabel.Text = (fromBook and "📖 " or "🖥️ ") .. myUci .. (brilliant and " ⚡" or "")
    myMoveLabel.TextColor3 = brilliant and Color3.fromRGB(255, 215, 0)
        or (fromBook and Color3.fromRGB(120, 200, 255) or Color3.fromRGB(120, 225, 140))

    updateBookDisplay(s.ucis)

    clearGameArrows()
    local arrowColor = fromBook and Color3.fromRGB(80, 180, 255)
        or (brilliant and Color3.fromRGB(255, 215, 0) or Color3.fromRGB(0, 220, 0))
    drawGameArrow(myUci, arrowColor, ARROW_KEYS.myBest)

    task.wait(0.3 + math.random() * 0.7)

    local ok = performMove(myMove)
    print("[auto] performMove:", ok, myUci, "book=" .. tostring(fromBook))
    if ok then
        moveState = "confirming"
        attemptedUci = myUci; attemptedPly = ply; attemptedAt = os.clock()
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
    if not syncState(true) then status.Text = "Sync failed (see output)"; return end
    local fen = getFen()
    if not fen then status.Text = "No FEN"; return end

    local stCurrent = { b = board, side = sideToMove, castling = castling, ep = enPassant }
    stCurrent.hash = computeHash(stCurrent)
    local scoreBefore = evaluate(stCurrent)

    local myMove, score, depth, fromBook = getBestMoveWithBook(fen, s.moves or {}, 5)
    if not myMove then status.Text = "No move"; return end

    local brilliant = false
    if not fromBook then
        brilliant = isBrilliant(stCurrent, myMove, scoreBefore, score)
    end
    local myUci = moveToUciStr(myMove)

    myMoveLabel.Text = (fromBook and "📖 " or "🖥️ ") .. myUci .. (brilliant and " ⚡" or "")
    myMoveLabel.TextColor3 = brilliant and Color3.fromRGB(255, 215, 0)
        or (fromBook and Color3.fromRGB(120, 200, 255) or Color3.fromRGB(120, 225, 140))

    updateBookDisplay(s.ucis)

    clearGameArrows()
    local arrowColor = fromBook and Color3.fromRGB(80, 180, 255)
        or (brilliant and Color3.fromRGB(255, 215, 0) or Color3.fromRGB(0, 220, 0))
    drawGameArrow(myUci, arrowColor, ARROW_KEYS.myBest)

    status.Text = fromBook and "Book move" or ("Depth " .. (depth or "?") .. " (engine)")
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
        moveState = "idle"; attemptedUci = nil
    else
        lastPly = -1
    end
end)

task.spawn(function()
    while gui.Parent do
        local ok, err = pcall(autoPlayTick)
        if not ok then warn("[ShokoEngine] autoPlayTick error:", err) end
        task.wait(0.3)
    end
end)

print("[ShokoEngine] LOADED! Panel top-left.")
-- === END PART 5 ===
