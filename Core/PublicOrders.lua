-- Grudgekeeper - the public board's orders (#20, part of #13): what goes over the board's channel (Core/Public.lua) and
-- what a receiver believes of it. The rules are numbered in docs/public-board-rules.md.
-- Three messages, each about the sender's own things, nothing relayed and no ask and answer (rules 5.1, 8.5):
--   W;1;id;rev;name;class;raceFile;sex;level;reward;expires;state;hunter;why;side;mylevel
--        my public order as it stands. state: o open, c claimed (hunter: by whom), p paid, x withdrawn, e expired;
--        why: c camping, g ganking, k killed me; side: A or H; rev: my counter, the higher wins
--   G;1;poster;id;copper;mylevel   my pledge on that order (0: I take it back)
--   K;1;poster;id;mylevel          I killed its target, by my own killing blow
-- Public.lua puts the sum on the end and checks it, and hands over every field cleaned. New fields go on the end.
-- Not here yet: the seal, proofs and witnesses (choices 12 and 13, drafts); the level history (rule 5.3, draft); the
-- honor award beside a claim (rule 3.1, which waits on a game check: no one has seen what Forever's honor events do);
-- paying, debts and disputes (rules 4.x); the pages and cards (#21).
-- Worst case, per side: 60 open orders and 100 closed, 10 pledges and one claim each, 200 targets paused and the
-- counts of 300 posters and 300 hunters. Our own orders, and those we backed or claimed, are never dropped for room.
local ADDON, GK = ...
local LIB = GK.Lib or LibStub("LibForever-1.0")

local PROTO = 1
local MAX_REWARD = 50 * 10000           -- gold from the poster (rule 2.4, choice 4)
local MAX_PLEDGE = 10 * 10000           -- from each backer
local MAX_BACKERS = 10
local MAX_OPEN_PER_POSTER = 3           -- rule 2.6
local MAX_NEW_PER_DAY = 5
local MAX_POSTERS_PER_TARGET = 3
local LASTS = 48 * 3600                 -- rule 2.5
local PAUSE = 24 * 3600                 -- rule 2.7: after a claimed kill, nobody posts the target
local GRUDGE_FOR = 7 * GK.DAY           -- rule 2.2: killed you or your guild this lately
local CLAIMS_PER_HOUR, CLAIMS_PER_DAY = 3, 10   -- rule 3.4
local MAX_OPEN, MAX_CLOSED = 60, 100
local KEEP_CLOSED, KEEP_OURS = 7 * GK.DAY, 30 * GK.DAY
local NEW_POSTERS_PER_HOUR = 20         -- rule 8.5: posters we hold nothing from
local MAX_COUNTED, MAX_PAUSED = 300, 200
local SAY_AGAIN, SAY_JITTER = 15 * 60, 3 * 60   -- rule 8.5: our own, said again
local AFTER_JOIN = 60
local PLEDGE_GAP = 5 * 60               -- a backer changes a pledge at most this often
local WHYS = { c = true, g = true, k = true }
-- An order only moves forward: open, then claimed, then paid; or open, then withdrawn or expired.
local RANK = { o = 0, c = 1, p = 2, x = 2, e = 2 }
-- A name as a character's: no digit and no ASCII punctuation, at most one space between two words. Bytes over 127 are
-- letters (Cyrillic, Korean, "ø"), so no %d, %p or %c here: under a Latin-1 locale those take UTF-8 bytes too.
local NAME_BAD = "[!-@[-`{-~]"         -- 0x21-0x40, 0x5B-0x60, 0x7B-0x7E: no escape before a range, or it is none

-- ---------------------------------------------------------------------------
-- Where it is kept
-- ---------------------------------------------------------------------------
local function Side()
    local f = UnitFactionGroup("player")
    return f == "Alliance" and "A" or f == "Horde" and "H" or nil
end

--- The board of our side: an account plays both sides, and a board is one side's (check (b), 2026-11-30). Made only
--- when the board is on: a player who never turns it on keeps nothing of it.
local function Store()
    local side = Side()
    if not (side and GK.db) then return nil end
    local s = type(GK.db.publicOrders) == "table" and GK.db.publicOrders[side]
    if type(s) ~= "table" then
        if not (GK.PublicActive and GK.PublicActive()) then return nil end
        GK.db.publicOrders = type(GK.db.publicOrders) == "table" and GK.db.publicOrders or {}
        s = {}
        GK.db.publicOrders[side] = s
    end
    s.orders, s.pause, s.posted, s.claims = s.orders or {}, s.pause or {}, s.posted or {}, s.claims or {}
    return s
end

local function Me() return LIB.Me() end
local function Key(poster, id) return poster .. "#" .. id end

local function Int(v, lo, hi)
    v = tonumber(v)
    if not v or v ~= math.floor(v) or v < lo or v > hi then return nil end
    return v
end

local function Count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

local function LooksLikeName(s)
    if type(s) ~= "string" or #s < 2 or #s > 48 or s:find(NAME_BAD) then return false end
    if s:find("^ ") or s:find(" $") or s:find("  ", 1, true) then return false end
    local _, spaces = s:gsub(" ", "")
    return spaces <= 1
end

local function Msg(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        parts[i] = v == nil and "" or tostring(v)
    end
    return table.concat(parts, ";")
end

local function MyLevel()
    local l = UnitLevel and UnitLevel("player")
    return GK.ValidLevel(l) or ""
end

--- Ours, or one we backed or claimed: never dropped to make room.
local function Kept(o)
    local me = Me()
    return o.poster == me or o.hunter == me or (o.pot and o.pot[me] ~= nil)
end

--- What a claim on this order would cost us: our reward as its poster, or our pledge as a backer.
local function MyShare(o)
    local me = Me()
    if o.poster == me then return o.reward or 0 end
    return o.pot and o.pot[me] and o.pot[me].c or 0
end

--- A claim on an order we put gold on, by someone else: what we owe them, kept with the order, and a letter for it
--- (rule 1.6: only those with gold on it hear of a claim). Each payer decides alone whether to pay (rule 4.1).
local function Owe(o, now)
    local share = MyShare(o)
    if share <= 0 or o.owed or not o.hunter or o.hunter == Me() then return end
    o.owed = { to = o.hunter, share = share, t = now }
    if GK.PublicClaimLetter then GK.PublicClaimLetter(o, share) end
end

--- A count for one name, by the hour and by the day (posters' new orders, hunters' claims). Kept for MAX_COUNTED names.
local function Tally(t, who, now)
    local c = t[who]
    if type(c) ~= "table" then
        if Count(t) >= MAX_COUNTED then
            for k, x in pairs(t) do
                if type(x) ~= "table" or now - (x.d or 0) >= GK.DAY then t[k] = nil end
            end
        end
        c = { h = now, hn = 0, d = now, dn = 0 }
        t[who] = c
    end
    if now - c.h >= 3600 then c.h, c.hn = now, 0 end
    if now - c.d >= GK.DAY then c.d, c.dn = now, 0 end
    return c
end

-- ---------------------------------------------------------------------------
-- Who can be on the board
-- ---------------------------------------------------------------------------
--- Why this player can't be on our side's board, or nil (rules 2.2 and 2.3): never you, the poster, a guildie, a friend,
--- or anyone of our own side.
local function NotForTheBoard(key, poster, rf)
    if key == Me() then return "you" end
    if key == poster then return "the poster" end
    if LIB.KnownGuildie(key) then return "a guildie" end
    if GK.IsFriend and GK.IsFriend(key) then return "a friend" end
    if GK.EnemyRace(rf) == false or GK.EnemyRace(GK.FaceOf and GK.FaceOf(key).rf) == false then return "our side" end
    return nil
end

--- Killed you, or one of your guild, in the last 7 days, as your own client saw it (rule 2.2, choice 2).
local function KilledUsLately(key, now)
    local f = GK.char and GK.char.foes and GK.char.foes[key]
    if f and (f.lastDeath or 0) >= now - GRUDGE_FOR then return true end
    local g = GK.Store()
    for _, list in ipairs({ g.feed or {}, g.fights or {} }) do
        for _, e in ipairs(list) do
            if type(e) == "table" and e.kind == "D" and e.n == key and (e.t or 0) >= now - GRUDGE_FOR then return true end
        end
    end
    return false
end

local function OpenOf(s, poster)
    local n = 0
    for _, o in pairs(s.orders) do
        if o.poster == poster and o.state == "o" then n = n + 1 end
    end
    return n
end

--- The posters with an open order on this target, but this one.
local function PostersOn(s, target, but)
    local n = 0
    for _, o in pairs(s.orders) do
        if o.n == target and o.state == "o" and o.poster ~= but then n = n + 1 end
    end
    return n
end

local function OpenCount(s)
    local n = 0
    for _, o in pairs(s.orders) do
        if o.state == "o" then n = n + 1 end
    end
    return n
end

local function Paused(s, target, now)
    return (tonumber(s.pause[target]) or 0) > now
end

local function Pause(s, target, now)
    s.pause[target] = now + PAUSE
    if Count(s.pause) > MAX_PAUSED then
        local oldest, oldKey
        for k, t in pairs(s.pause) do
            if not oldest or (tonumber(t) or 0) < oldest then oldest, oldKey = tonumber(t) or 0, k end
        end
        if oldKey then s.pause[oldKey] = nil end
    end
end

local function Close(o, state, now)
    o.state = state
    o.closedAt = o.closedAt or now
end

-- ---------------------------------------------------------------------------
-- Saying our own
-- ---------------------------------------------------------------------------
local function SayOrder(o)
    return GK.PublicSend(Msg("W", PROTO, o.id, o.rev, o.n, o.c, o.rf, o.sx, o.l, o.reward, o.expires, o.state, o.hunter,
        o.why, o.side, MyLevel()), "W#" .. o.id)
end

local function SayPledge(o, copper)
    return GK.PublicSend(Msg("G", PROTO, o.poster, o.id, copper, MyLevel()), "G#" .. Key(o.poster, o.id))
end

--- Our open orders, and our pledges on open orders, said again: no one asks (rule 8.5), so a client that joins later
--- hears them this way. A backer says theirs as the poster says the order, or a late client never sees the pot.
local function SayAll()
    local s = Store()
    if not (s and GK.PublicActive and GK.PublicActive()) then return end
    local me = Me()
    for _, o in pairs(s.orders) do
        if o.state == "o" then
            if o.poster == me then SayOrder(o)
            elseif o.pot and o.pot[me] then SayPledge(o, o.pot[me].c) end
        end
    end
end

--- Can we post a public order on this player (t: { key, c, rf, sx, l })? true, or false and why in a player's words.
function GK.PublicCanPost(t)
    local s = Store()
    if not (s and GK.PublicActive and GK.PublicActive()) then return false, "The public board is off." end
    local key = type(t) == "table" and t.key
    if not LooksLikeName(key) then return false, "Not a player's name." end
    local now, me = time(), Me()
    local no = NotForTheBoard(key, me, t.rf)
    if no then return false, "Not on the public board: " .. no .. "." end
    if not KilledUsLately(key, now) then return false, "Only someone who killed you or your guild in the last 7 days." end
    if Paused(s, key, now) then return false, "Someone got them for the board in the last 24 hours." end
    for _, o in pairs(s.orders) do
        if o.poster == me and o.n == key and o.state == "o" then return false, "You have one on them already." end
    end
    if OpenOf(s, me) >= MAX_OPEN_PER_POSTER then return false, "You have 3 public orders up." end
    if Tally(s.posted, me, now).dn >= MAX_NEW_PER_DAY then return false, "You posted 5 public orders today." end
    if PostersOn(s, key, me) >= MAX_POSTERS_PER_TARGET then return false, "3 players have one on them: add to one." end
    return true
end

--- Post a public order: reward in copper (up to 50g), why one of c, g, k. The order, or nil and why.
function GK.PublicPost(t, reward, why)
    local ok, whyNot = GK.PublicCanPost(t)
    if not ok then return nil, whyNot end
    reward = Int(reward, 0, MAX_REWARD)
    if not reward then return nil, "At most 50 gold." end
    if not WHYS[why] then return nil, "Pick why: camping, ganking or killed me." end
    local s, now, me = Store(), time(), Me()
    local id = Int(GK.char.boardNextId, 1, 1e6) or 1
    GK.char.boardNextId = id + 1
    local o = { poster = me, id = id, rev = 1, n = t.key, c = GK.ValidClass(t.c), rf = t.rf, sx = Int(t.sx, 2, 3),
        l = GK.ValidLevel(t.l), reward = reward, expires = now + LASTS, state = "o", why = why, side = Side(),
        heard = now, pot = {} }
    s.orders[Key(me, id)] = o
    local c = Tally(s.posted, me, now)
    c.dn = c.dn + 1
    SayOrder(o)
    return o
end

--- Take our order down, before anyone claims it. true when it was ours and open.
function GK.PublicWithdraw(id)
    local s = Store()
    local o = s and s.orders[Key(Me(), id)]
    if not o or o.state ~= "o" then return false end
    Close(o, "x", time())
    o.rev = o.rev + 1
    SayOrder(o)
    return true
end

--- Put gold on someone else's open order, or take it back with 0. true, or false and why.
function GK.PublicPledge(poster, id, copper)
    local s = Store()
    if not (s and GK.PublicActive and GK.PublicActive()) then return false, "The public board is off." end
    local o = s.orders[Key(poster, id)]
    local me, now = Me(), time()
    if not o or o.state ~= "o" then return false, "That order is not open." end
    if o.poster == me then return false, "It is your own order." end
    copper = Int(copper, 0, MAX_PLEDGE)
    if not copper then return false, "At most 10 gold." end
    if not o.pot[me] and copper > 0 and Count(o.pot) >= MAX_BACKERS then return false, "It has 10 backers." end
    if o.pledgedAt and now - o.pledgedAt < PLEDGE_GAP then return false, "Wait a few minutes to change it." end
    o.pot[me] = copper > 0 and { c = copper, t = now } or nil
    o.pledgedAt = now
    SayPledge(o, copper)
    return true
end

--- Our own killing blow on a player (Kills.lua, GK.RecordKill): a claim on every open public order on them that is not
--- ours (rule 3.1). Within our own 3 an hour and 10 a day (rule 3.4). v: { key, ... }.
function GK.PublicKilled(v)
    local s = Store()
    if not (s and type(v) == "table" and v.key and GK.PublicActive and GK.PublicActive()) then return end
    local me, now = Me(), time()
    for _, o in pairs(s.orders) do
        if o.n == v.key and o.state == "o" and o.poster ~= me then
            local c = Tally(s.claims, me, now)
            if c.hn >= CLAIMS_PER_HOUR or c.dn >= CLAIMS_PER_DAY then return end   -- our own
            c.hn, c.dn = c.hn + 1, c.dn + 1
            Close(o, "c", now)
            o.hunter, o.claim = me, { h = me, t = now, heard = true }
            Pause(s, o.n, now)
            GK.PublicSend(Msg("K", PROTO, o.poster, o.id, MyLevel()), "K#" .. Key(o.poster, o.id))
        end
    end
end

-- ---------------------------------------------------------------------------
-- What a receiver believes
-- ---------------------------------------------------------------------------
-- In memory: a reload starts the hour again, which costs a cheat nothing.
local newPosters = { h = -math.huge, n = 0 }

--- W: a poster's own order (the design's "What a receiver does", 2).
local function OnOrder(who, f)
    if Int(f[2], PROTO, PROTO) == nil then return end
    local s = Store()
    if not s then return end
    local id, rev = Int(f[3], 1, 1e6), Int(f[4], 1, 1e9)
    local name, rf = f[5], f[7]
    local reward, expires = Int(f[10], 0, MAX_REWARD), Int(f[11], 0, 2 ^ 31)
    local state, hunter, why, side = f[12], f[13], f[14], f[15]
    if not (id and rev and LooksLikeName(name) and reward and expires and RANK[state]) then return end
    if side ~= "A" and side ~= "H" then return end
    -- one from the other side: the channel is not split by side after all (rule 8.6)
    if side ~= Side() then
        GK.PublicOtherSide(who)
        return
    end
    if why ~= nil and not WHYS[why] then return end
    if rf ~= nil and not (#rf <= 20 and rf:match("^%a+$")) then rf = nil end
    hunter = hunter and GK.KeyOf(hunter) or nil
    if state == "c" and not LooksLikeName(hunter) then return end
    local now, target = time(), GK.KeyOf(name)
    expires = math.min(expires, now + LASTS)
    local key = Key(who, id)
    local o = s.orders[key]
    if o then
        -- the poster's word, but never backwards, never an older one, and never about someone else
        if rev <= o.rev or RANK[state] < RANK[o.state] or (RANK[state] == RANK[o.state] and state ~= o.state) then return end
        if target ~= o.n then return end
        o.rev, o.reward, o.expires, o.why, o.heard = rev, reward, expires, why, now
        if state ~= o.state then
            if state == "o" then o.state = state else Close(o, state, now) end
        end
        if state == "c" and not o.claim then
            -- claimed, by a K we never heard: the row says so
            o.hunter, o.claim = hunter, { h = hunter, t = now, heard = false }
            Pause(s, o.n, now)
            Owe(o, now)
        end
        return
    end
    -- a new one: only open, and only within every cap
    if state ~= "o" or expires <= now then return end
    local no = NotForTheBoard(target, who, rf)
    if no then
        -- one of our own side on the board is no honest client's (rule 2.3): not heard again this session
        if no == "our side" and GK.PublicMute then GK.PublicMute(who) end
        return
    end
    if Paused(s, target, now) then return end
    if OpenOf(s, who) >= MAX_OPEN_PER_POSTER then return end
    if PostersOn(s, target, who) >= MAX_POSTERS_PER_TARGET then return end
    if OpenCount(s) >= MAX_OPEN then return end
    local c = Tally(s.posted, who, now)
    if c.dn >= MAX_NEW_PER_DAY then return end
    local known = false
    for _, x in pairs(s.orders) do
        if x.poster == who then
            known = true
            break
        end
    end
    if not known then
        if now - newPosters.h >= 3600 then newPosters.h, newPosters.n = now, 0 end
        if newPosters.n >= NEW_POSTERS_PER_HOUR then return end
        newPosters.n = newPosters.n + 1
    end
    c.dn = c.dn + 1
    s.orders[key] = { poster = who, id = id, rev = rev, n = target, c = GK.ValidClass(f[6]), rf = rf,
        sx = Int(f[8], 2, 3), l = GK.ValidLevel(f[9]), reward = reward, expires = expires, state = "o", why = why,
        side = side, pl = GK.ValidLevel(f[16]), heard = now, pot = {} }
end

--- G: a backer's own pledge, on an open order we hold.
local function OnPledge(who, f)
    if Int(f[2], PROTO, PROTO) == nil then return end
    local s = Store()
    local poster, id, copper = f[3] and GK.KeyOf(f[3]), Int(f[4], 1, 1e6), Int(f[5], 0, MAX_PLEDGE)
    if not (s and poster and id and copper) then return end
    local o = s.orders[Key(poster, id)]
    if not o or o.state ~= "o" then return end
    if who == o.poster then return end           -- the poster's own gold is the reward
    if copper == 0 then
        o.pot[who] = nil
        return
    end
    if not o.pot[who] and Count(o.pot) >= MAX_BACKERS then return end
    o.pot[who] = { c = copper, t = time() }
end

--- K: a hunter's own claim. The first closes the order for good; a later one finds it closed (rules 3.2, 3.5).
local function OnClaim(who, f)
    if Int(f[2], PROTO, PROTO) == nil then return end
    local s = Store()
    local poster, id = f[3] and GK.KeyOf(f[3]), Int(f[4], 1, 1e6)
    if not (s and poster and id) then return end
    local o = s.orders[Key(poster, id)]
    if not o or o.state ~= "o" then return end
    if who == o.poster then return end           -- a poster does not claim their own order
    local now = time()
    local c = Tally(s.claims, who, now)
    if c.hn >= CLAIMS_PER_HOUR or c.dn >= CLAIMS_PER_DAY then return end   -- a hunter's, as heard
    c.hn, c.dn = c.hn + 1, c.dn + 1
    Close(o, "c", now)
    o.hunter, o.claim = who, { h = who, t = now, heard = true }
    Pause(s, o.n, now)                           -- nobody posts them for a day (rule 2.7)
    Owe(o, now)
    -- ours: the order says so, for everyone who missed the K
    if o.poster == Me() then
        o.rev = o.rev + 1
        SayOrder(o)
    end
end

GK.OnPublic("W", OnOrder)
GK.OnPublic("G", OnPledge)
GK.OnPublic("K", OnClaim)

-- ---------------------------------------------------------------------------
-- Keeping it tidy
-- ---------------------------------------------------------------------------
--- Expired orders close (ours said so), old closed ones go, and over 100 closed the oldest that is not kept goes.
function GK.PublicSweep()
    local s = Store()
    if not s then return end
    local now, me = time(), Me()
    local closed = {}
    for key, o in pairs(s.orders) do
        if o.state == "o" and (o.expires or 0) <= now then
            Close(o, "e", now)
            if o.poster == me then
                o.rev = o.rev + 1
                SayOrder(o)
            end
        end
        if o.state ~= "o" then
            local age = now - (o.closedAt or now)
            if age >= (Kept(o) and KEEP_OURS or KEEP_CLOSED) then
                s.orders[key] = nil
            elseif not Kept(o) then
                closed[#closed + 1] = key
            end
        end
    end
    if #closed > MAX_CLOSED then
        table.sort(closed, function(a, b) return (s.orders[a].closedAt or 0) < (s.orders[b].closedAt or 0) end)
        for i = 1, #closed - MAX_CLOSED do s.orders[closed[i]] = nil end
    end
    for target, t in pairs(s.pause) do
        if (tonumber(t) or 0) <= now then s.pause[target] = nil end
    end
end

-- ---------------------------------------------------------------------------
-- For the pages (#21)
-- ---------------------------------------------------------------------------
--- Every order on our side's board, open first, then the newest.
function GK.PublicOrders()
    local s = Store()
    local out = {}
    if not s then return out end
    for _, o in pairs(s.orders) do out[#out + 1] = o end
    table.sort(out, function(a, b)
        if (a.state == "o") ~= (b.state == "o") then return a.state == "o" end
        return (a.heard or 0) > (b.heard or 0)
    end)
    return out
end

--- The open orders on one player.
function GK.PublicOrdersOn(key)
    local s, out = Store(), {}
    if not s then return out end
    for _, o in pairs(s.orders) do
        if o.n == key and o.state == "o" then out[#out + 1] = o end
    end
    return out
end

--- What we owe on public claims, the oldest first: { o, share, to, public = true }, for the mailbox's card (Mail.lua).
--- Not what we paid or said we won't, and not past the time our closed orders are kept.
function GK.PublicOwed()
    local s, out = Store(), {}
    if not s then return out end
    for _, o in pairs(s.orders) do
        local d = o.owed
        if d and not d.paid and not d.refused then out[#out + 1] = { o = o, share = d.share, to = d.to, public = true } end
    end
    table.sort(out, function(a, b) return (a.o.owed.t or 0) < (b.o.owed.t or 0) end)
    return out
end

--- We paid what we owe on it: by mail or in a trade (Mail.lua, GK.GaveMoney), or another way. As its poster the order
--- says so, paid (state p), for everyone who heard the claim.
function GK.PublicPaid(o)
    if not (o and o.owed) or o.owed.paid then return false end
    o.owed.paid, o.owed.refused = time(), nil
    if o.poster == Me() and o.state == "c" then
        Close(o, "p", time())
        o.rev = o.rev + 1
        SayOrder(o)
    end
    if GK.Changed then GK.Changed() end
    return true
end

--- We won't pay: not convinced by the claim. Kept here as a dispute, never sent and never a lock on anyone (rules 4.5,
--- 4.6); the debt leaves the mailbox's card.
function GK.PublicRefuse(o)
    if not (o and o.owed) or o.owed.paid then return false end
    o.owed.refused = time()
    if GK.Changed then GK.Changed() end
    return true
end

--- What a pot holds: the poster's reward and every pledge, in copper.
function GK.PublicPot(o)
    local n = o.reward or 0
    for _, p in pairs(o.pot or {}) do n = n + (p.c or 0) end
    return n
end

-- ---------------------------------------------------------------------------
-- When
-- ---------------------------------------------------------------------------
--- Every quarter of an hour, plus or minus three minutes (rule 8.5): a ticker, and each round a little late by chance,
--- so a whole side that logged in together does not say its orders in the same second.
local function Again()
    C_Timer.After(math.random(0, 2 * SAY_JITTER), function()
        GK.PublicSweep()
        SayAll()
    end)
end

-- 60 s after the channel lets us in, ours are said (rule 8.5): a newcomer's board fills in a quarter of an hour.
LIB.Listen("GK_PUBLIC_JOINED", function()
    C_Timer.After(AFTER_JOIN, function()
        GK.PublicSweep()
        SayAll()
    end)
end)

LIB.On("PLAYER_LOGIN", function()
    GK.PublicSweep()
    C_Timer.NewTicker(SAY_AGAIN - SAY_JITTER, Again)
end)
