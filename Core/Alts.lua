-- Grudgekeeper - the characters of one account.
-- Each character keeps its own grudges (GK.char.foes) as it always did. On top of that every character
-- writes a small copy of them into account data (GK.db.alts[charKey].copy), so another character can show
-- "all my characters" without anyone's score being merged or moved: a bug here can hide a row, never lose
-- history. A grudge removed from another character's view is a note (GK.db.altRemoved) that character
-- applies at its next login, before anything else touches its foes (docs/alt-sync.md, D2 and D4).
-- Saved account keys (all new): alts, altFirst (kept, no longer read), altRemoved, altJoined, altNudged, altView.
local ADDON, GK = ...
local LIB = GK.Lib or LibStub("LibForever-1.0")
local Secret = GK.Secret or function() return false end

-- The fields of a grudge the copy keeps: the counts, the times, and what a row needs to draw. Not `hits`.
local COPY_FIELDS = { "n", "c", "r", "l", "k", "d", "a", "last", "lastKill", "lastAssist", "lastDeath" }
local TIME_FIELDS = { "last", "lastKill", "lastAssist", "lastDeath" }

--- This character's side, "Alliance" or "Horde", or nil when the client does not say (or says Neutral).
local function MySide()
    local side = UnitFactionGroup("player")
    if Secret(side) then return nil end
    if side == "Alliance" or side == "Horde" then return side end
    return nil
end

--- This character's name and realm. The lib may give "Name-Realm" or the name alone; realm is then nil.
--- LIB.Realm is not asked: it is only what the lib remembered from before build 71037, and it can change.
local function MyNameRealm()
    local me = LIB.Me()
    if type(me) ~= "string" or me == "" or Secret(me) then return nil end
    local name, realm = me:match("^(.-)%-([^%-]*)$")
    if not name or name == "" then name, realm = me, nil end
    if realm == "" then realm = nil end
    return name, realm
end

--- This character's key on the account: the name alone, like every other key (GK.KeyOf). A realm in the key
--- gave one character two entries when the realm changed (the owner, 2026-11-27: "GK.MyAltKey skal bare gi
--- navnet (GK.Lib.Me()), ikke legge på LIB.Realm()"). Nil when the lib does not know who we are yet.
function GK.MyAltKey()
    return (MyNameRealm())
end

--- Entries an earlier build of this branch saved as "Name-Realm" for this character are folded into the name
--- key, so the roster has one entry per character: "Rydd også bort en gammel oppføring med samme navn når kopien
--- skrives" (the owner, 2026-11-27). Removal notes and the Death Note merge mark move with them.
--- One character's account keys from k to key: the roster entry goes, its removal notes, Death Note merge mark and
--- place as the first character move. For a key folded into the name, and for a rename (GK.TakeOverRenamed).
local function MoveEntryKeys(k, key)
    local db = GK.db
    db.alts[k] = nil
    local old, new = db.altRemoved[k], db.altRemoved[key]
    if type(old) == "table" then
        if type(new) ~= "table" then new = {}; db.altRemoved[key] = new end
        for foeKey, at in pairs(old) do
            if (tonumber(at) or 0) > (tonumber(new[foeKey]) or 0) then new[foeKey] = at end
        end
    end
    db.altRemoved[k] = nil
    if db.altJoined[key] == nil then db.altJoined[key] = db.altJoined[k] end
    db.altJoined[k] = nil
    if db.altFirst == k then db.altFirst = key end
end

local function FoldOldKeys(key)
    local prefix = key .. "-"
    for k in pairs(GK.db.alts) do
        if type(k) == "string" and k ~= key and k:sub(1, #prefix) == prefix then MoveEntryKeys(k, key) end
    end
end

--- A grudge in the shape the copy keeps: only the fields it has, no hits.
local function CopyRow(f)
    local row = {}
    for _, field in ipairs(COPY_FIELDS) do
        if f[field] ~= nil then row[field] = f[field] end
    end
    return row
end

local function CopyOfFoes(foes)
    local copy = {}
    for key, f in pairs(foes or {}) do
        if type(f) == "table" then copy[key] = CopyRow(f) end
    end
    return copy
end

--- This character's GUID: the same through a rename, as WoW keeps it (not seen on Forever). Nil while secret.
local function MyGuid()
    local g = UnitGUID and UnitGUID("player")
    if type(g) ~= "string" or Secret(g) or g == "" then return nil end
    return g
end

-- The record's numbers a rename brings along: not the log or the letters, which only this character's file holds.
local SCORE_FIELDS = { "points", "kills", "deaths", "assists", "streak", "bestStreak", "done", "won" }

--- A copy of a record's score, the week with it.
local function ScoreOf(c)
    local s = {}
    for _, field in ipairs(SCORE_FIELDS) do s[field] = tonumber(c[field]) or 0 end
    local w = c.week
    if type(w) == "table" then s.week = { id = w.id, p = w.p, k = w.k, d = w.d, a = w.a } end
    return s
end

--- Rebuild this character's roster entry and its copy of the grudges. The first entry the roster ever gets
--- is remembered as the first character the account saw (altFirst: saved, but the nudge no longer reads it). Not in the test panel's mode.
function GK.WriteAltCopy()
    if GK.testMode or not (GK.db and GK.char) then return end
    local key, side = GK.MyAltKey(), MySide()
    if not (key and side) then return end
    local name, realm = MyNameRealm()
    FoldOldKeys(key)
    local alts = GK.db.alts
    local entry = alts[key]
    if not entry then
        entry = { first = time() }
        alts[key] = entry
    end
    entry.name, entry.realm, entry.side = name, realm, side
    -- who the character is, whatever it is called, and its score: what a rename needs (GK.TakeOverRenamed, #25)
    entry.guid = MyGuid() or entry.guid
    entry.score = ScoreOf(GK.char)
    entry.copy = CopyOfFoes(GK.char.foes)
    -- The Death Note list too (the owner's call, 2026-11-27), so Share on an alt can bring it in at once.
    -- Always this character's own list, never the shared one.
    local tracked = {}
    for k, e in pairs(GK.char.tracked or {}) do
        if type(e) == "table" then
            local c = {}
            for f, v in pairs(e) do c[f] = v end
            tracked[k] = c
        end
    end
    entry.tracked = tracked
    if GK.db.altFirst == nil then GK.db.altFirst = key end
end

--- A grudge and its log lines gone from this character, with no word to the guild (GK.ForgetGrudge tells it).
local function DropFoe(key)
    GK.char.foes[key] = nil
    local log = GK.char.log
    for i = #log, 1, -1 do
        if log[i].n == key then table.remove(log, i) end
    end
end

--- The newest time of a kill, an assist or a death in a grudge, 0 when it has none.
local function LatestEvent(f)
    return math.max(f.lastKill or 0, f.lastAssist or 0, f.lastDeath or 0)
end

--- Another character removed grudges from this one's view: delete them here, then clear the notes. A grudge with
--- a kill, death or assist newer than its note stays (D4's safeguard), and so does its note's end: the note goes.
function GK.ApplyAltRemovals()
    if GK.testMode or not (GK.db and GK.char) then return end
    local key = GK.MyAltKey()
    if key then FoldOldKeys(key) end
    local notes = key and GK.db.altRemoved[key]
    if type(notes) ~= "table" then
        if key then GK.db.altRemoved[key] = nil end   -- a damaged saved file: no notes to apply
        return
    end
    for foeKey, at in pairs(notes) do
        local f = GK.char.foes[foeKey]
        if f and not (LatestEvent(f) > (tonumber(at) or 0)) then DropFoe(foeKey) end
    end
    GK.db.altRemoved[key] = nil
end

-- ---------------------------------------------------------------------------
-- A rename (#25). The record is this character's own saved file, which the game keeps in a folder named after the
-- character, so a renamed character starts at zero and its old name stays in the account data as if it were
-- somebody else's ("it has my old profile listed and my new character name isnt earning anything", a player on
-- CurseForge, 2026-11-29). The GUID stays through a rename: a name with no entry, whose GUID another entry has,
-- was that one.
-- ---------------------------------------------------------------------------
--- Whether a record holds nothing yet, as a renamed character's does.
local function EmptyRecord(c)
    return (tonumber(c.points) or 0) == 0 and (tonumber(c.kills) or 0) == 0 and (tonumber(c.deaths) or 0) == 0
        and (tonumber(c.assists) or 0) == 0 and next(c.foes or {}) == nil
end

--- The old name's own row on a guild board this account keeps (GK.StoreOwnRow wrote it as that name played): its
--- score as last played, the fullest where there are several. For a rename from before entries kept a score.
local function RowScore(oldKey)
    local best
    for _, g in pairs(GK.db.guilds or {}) do
        local r = type(g) == "table" and type(g.board) == "table" and g.board[oldKey]
        if type(r) == "table" and (not best or (r.p or 0) > (best.p or 0)) then best = r end
    end
    if not best then return nil end
    return { points = best.p, kills = best.k, deaths = best.d, assists = best.a, streak = best.st,
        bestStreak = best.bs, done = best.od, won = best.ow,
        week = best.wid and { id = best.wid, p = best.wp, k = best.wk, d = best.wd, a = best.wa } or nil }
end

--- Whether this record is the old name's own saved file, copied over by hand: the way round a rename before #25's
--- fix. A grudge row with a time the same to the second as the old name's copy says so; with no grudges to go by,
--- a score at least as big as the old one. A record the new name played itself is neither, and is added to.
local function CopiedByHand(c, e, s)
    local copy = type(e.copy) == "table" and e.copy or {}
    for key, row in pairs(copy) do
        local have = type(c.foes) == "table" and c.foes[key]
        if type(have) == "table" and type(row) == "table" then
            for _, field in ipairs(TIME_FIELDS) do
                if (tonumber(row[field]) or 0) > 0 and have[field] == row[field] then return true end
            end
        end
    end
    if next(copy) ~= nil then return false end
    return s ~= nil and (tonumber(c.points) or 0) >= (tonumber(s.points) or 0)
        and (tonumber(c.kills) or 0) >= (tonumber(s.kills) or 0)
end

local ADDED_FIELDS = { "points", "kills", "deaths", "assists", "done", "won" }

--- The renamed character's record and grudges grow by the old name's. An empty record takes the old score whole; a
--- record the new name has played adds it, since one is from before the rename and the other from after: the
--- counts add up, the best streak is the better of the two, the streak running is the new name's, and this week's
--- numbers add up when both are this week's. A grudge met under both names adds its counts and keeps the later
--- times. The record keeps its own copy of the old file as it is (CopiedByHand). The Death Notes join.
local function AddRenamed(c, e, s)
    local brought = false
    if EmptyRecord(c) then
        if s then
            brought = true
            for _, field in ipairs(SCORE_FIELDS) do c[field] = tonumber(s[field]) or 0 end
            local w = s.week
            if type(w) == "table" and w.id then
                c.week = { id = w.id, p = tonumber(w.p) or 0, k = tonumber(w.k) or 0, d = tonumber(w.d) or 0,
                    a = tonumber(w.a) or 0 }
            end
            c.u = true            -- a score from before this PC's mark, as GK.ClaimPC marks an old record
        end
    elseif CopiedByHand(c, e, s) then
        return true          -- it is here already
    elseif s then
        brought = true
        for _, field in ipairs(ADDED_FIELDS) do c[field] = (tonumber(c[field]) or 0) + (tonumber(s[field]) or 0) end
        c.bestStreak = math.max(tonumber(c.bestStreak) or 0, tonumber(s.bestStreak) or 0)
        local w, cw = s.week, c.week
        if type(w) == "table" and type(cw) == "table" and w.id and w.id == cw.id then
            for _, field in ipairs({ "p", "k", "d", "a" }) do
                cw[field] = (tonumber(cw[field]) or 0) + (tonumber(w[field]) or 0)
            end
        end
        c.u = true
    end
    c.foes = type(c.foes) == "table" and c.foes or {}
    for key, row in pairs(type(e.copy) == "table" and e.copy or {}) do
        if type(row) == "table" then
            brought = true
            local have = c.foes[key]
            if type(have) ~= "table" then
                c.foes[key] = CopyRow(row)
            else
                for _, field in ipairs({ "k", "d", "a" }) do
                    have[field] = (tonumber(have[field]) or 0) + (tonumber(row[field]) or 0)
                end
                for _, field in ipairs(TIME_FIELDS) do
                    if (tonumber(row[field]) or 0) > (tonumber(have[field]) or 0) then have[field] = row[field] end
                end
            end
        end
    end
    if type(e.tracked) == "table" then
        c.tracked = type(c.tracked) == "table" and c.tracked or {}
        for key, t in pairs(e.tracked) do
            if type(t) == "table" and c.tracked[key] == nil then
                brought = true
                local copy = {}
                for f, v in pairs(t) do copy[f] = v end
                c.tracked[key] = copy
            end
        end
    end
    return brought
end

--- A name this account took over (TakeOverRenamed) for as long as a guildie's board may still hold its row: a relay
--- of it is not taken back (#35). After that the name is free again, and a new player may have it.
function GK.IsRenamedFrom(key)
    local list = GK.db and GK.db.renamedFrom
    local at = type(list) == "table" and tonumber(list[key])
    if not at then return false end
    if time() - at > 60 * GK.DAY then
        list[key] = nil
        return false
    end
    return true
end

--- This character was oldKey before a rename. Its record and grudges grow by the old name's, and its Death Note by
--- the old one's (AddRenamed); the old entry and the old name's rows on the guild boards go, so it is no longer
--- listed as somebody else. True and whether anything came over, or false and why.
--- sure: asked twice (Core.lua's /grudge renamed). With no GUID to go by - an entry from before 1.15.0 kept none - the
--- old name may be another character of this account that has not logged in since, so the first ask answers "confirm"
--- and what would come over, and only the second does it: a slip of the keys must not move one character onto another
--- (the owner's question, 2026-12-01: "kan man ikke skrive hvilken som helst karakter?").
function GK.TakeOverRenamed(oldKey, sure)
    if not (GK.db and GK.char) then return false, "Grudgekeeper hasn't loaded yet." end
    local me = GK.MyAltKey()
    if not me then return false, "the game hasn't said who you are yet." end
    if oldKey == me then return false, "that is this character's own name." end
    local e = type(oldKey) == "string" and GK.db.alts[oldKey]
    if type(e) ~= "table" then return false, "no character on this account was called that." end
    local side = MySide()
    if e.side and side and e.side ~= side then return false, "that was a character of the other side." end
    local guid = MyGuid()
    if e.guid and guid and e.guid ~= guid then return false, "that was another character, not this one." end
    local s = (type(e.score) == "table" and e.score) or RowScore(oldKey)
    if not (e.guid and guid) and not sure then return false, "confirm", s end
    local brought = AddRenamed(GK.char, e, s)
    GK.db.renamedFrom = type(GK.db.renamedFrom) == "table" and GK.db.renamedFrom or {}
    GK.db.renamedFrom[oldKey] = time()
    for _, g in pairs(GK.db.guilds or {}) do
        if type(g) == "table" and type(g.board) == "table" then g.board[oldKey] = nil end
    end
    MoveEntryKeys(oldKey, me)
    if GK.NotesFollow then GK.NotesFollow(oldKey) end      -- the notes and marks written under the old name (Notes.lua)
    GK.WriteAltCopy()
    GK.Changed()
    return true, brought
end

--- The entry this character had under another name: one whose GUID is ours. Also when our new name has an entry of
--- its own already, from playing before this version: a GUID is the character's alone, and the rename keeps it (#35).
local function RenamedFrom()
    local me, guid = GK.MyAltKey(), MyGuid()
    if not (me and guid) then return nil end
    for key, e in pairs(GK.db.alts) do
        if key ~= me and type(e) == "table" and e.guid == guid then return key end
    end
    return nil
end

local listening = false

--- Start: removals first (D4: before anything else touches the grudges), then the copy, then keep it fresh.
--- Fresh at logout: only another character reads this one's copy, from the saved file, which the game writes
--- after PLAYER_LOGOUT (a /reload too); this character reads its own grudges live (GK.AltGrudges("me")). Kept
--- fresh on every change, the copy of every grudge was built again after each burst of guild messages, up to
--- five times a second at login, about 100 KB each time in a big guild (the review, 2026-11-29).
function GK.StartAlts()
    -- renamed since the last login: the old name's record and keys first, so what follows sees one character
    local from = not GK.testMode and GK.db and GK.db.alts and RenamedFrom()
    if from then GK.TakeOverRenamed(from) end
    GK.ApplyAltRemovals()
    GK.WriteAltCopy()
    if not listening then
        listening = true
        LIB.On("PLAYER_LOGOUT", GK.WriteAltCopy)
    end
end

--- The characters of this account on my side, me included, by name: roster entries ({ name, realm, side, first,
--- copy }) each with its charKey as `key`.
function GK.AltsOnSide()
    local out, side = {}, MySide()
    if not (GK.db and GK.db.alts and side) then return out end
    for key, e in pairs(GK.db.alts) do
        if type(key) == "string" and type(e) == "table" and e.side == side then
            local name = type(e.name) == "string" and e.name or key
            out[#out + 1] = { key = key, name = GK.Clean and GK.Clean(name, 64) or name, realm = e.realm,
                side = e.side, first = e.first, copy = e.copy }
        end
    end
    table.sort(out, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    return out
end

--- A count or a time from the saved file: a whole number from 0, or nil.
local function Num(v)
    if type(v) ~= "number" or v ~= v or v < 0 or v > 2 ^ 31 then return nil end
    return math.floor(v)
end

--- A key from the saved file as data: a plain name, nothing a link or colour code could ride in, never ending in "-".
local function SafeKey(k)
    return type(k) == "string" and k ~= "" and k:sub(-1) ~= "-" and GK.Clean(k, 64) == k
end

--- One row of another character's copy as data from a saved file: numbers checked, words cleaned.
local function SafeRow(row)
    local out = {}
    for _, field in ipairs({ "k", "d", "a", "l", "last", "lastKill", "lastAssist", "lastDeath" }) do
        out[field] = Num(row[field])
    end
    for _, field in ipairs({ "n", "c", "r" }) do
        if type(row[field]) == "string" then out[field] = GK.Clean and GK.Clean(row[field], 64) or row[field] end
    end
    return out
end

--- One character's copy without the grudges removed from its view by a note.
local function VisibleCopy(charKey)
    local e = GK.db.alts[charKey]
    local out = {}
    if not (type(e) == "table" and type(e.copy) == "table") then return out end
    local removed = GK.db.altRemoved[charKey]
    for foeKey, row in pairs(e.copy) do
        if SafeKey(foeKey) and type(row) == "table" and not (type(removed) == "table" and removed[foeKey]) then
            out[foeKey] = SafeRow(row)
        end
    end
    return out
end

--- The grudges to show: which is "me" (live, this character's own), a charKey (that character's copy, minus what
--- was removed), or "all" (the same side's characters added up: kills, deaths and assists summed, the times the
--- newest, name, class, race and level from the one met last). { [foeKey] = row }, rows as the copy has them.
function GK.AltGrudges(which)
    if not (GK.db and GK.char) then return {} end
    local mine = GK.MyAltKey()
    if which == "me" or which == mine then return CopyOfFoes(GK.char.foes) end
    if which ~= "all" then return VisibleCopy(which) end
    local sources = { CopyOfFoes(GK.char.foes) }
    local side = MySide()
    for key, e in pairs(GK.db.alts) do
        if key ~= mine and type(e) == "table" and e.side == side then sources[#sources + 1] = VisibleCopy(key) end
    end
    local out, newest = {}, {}
    for _, src in ipairs(sources) do
        for foeKey, row in pairs(src) do
            local sum = out[foeKey]
            if not sum then
                sum = { k = 0, d = 0, a = 0 }
                out[foeKey] = sum
            end
            sum.k, sum.d, sum.a = sum.k + (row.k or 0), sum.d + (row.d or 0), sum.a + (row.a or 0)
            for _, field in ipairs(TIME_FIELDS) do
                if row[field] and row[field] > (sum[field] or 0) then sum[field] = row[field] end
            end
            if not newest[foeKey] or (row.last or 0) > newest[foeKey] then
                newest[foeKey] = row.last or 0
                for _, field in ipairs({ "n", "c", "r", "l" }) do sum[field] = row[field] end
            end
        end
    end
    return out
end

--- The grudges a Death Note row scores from, and the view its card counts and forgets from: every character's on
--- this side while the Death Note is shared (a name from the main read 0-0 on the alt, the user in the game,
--- 2026-11-27), else this character's own.
function GK.DeathNoteFoes()
    if not (GK.db and GK.char) then return {} end
    if GK.db.deathNoteShared then return GK.AltGrudges("all"), "all" end
    return GK.char.foes
end

--- Remove a grudge from a view (D4). "me" or my own key: as today (GK.ForgetGrudge), and my copy follows. Another
--- character: a note it applies at its next login, and its row is hidden at once. "all": mine, and a note for
--- each other character on my side that has the grudge.
function GK.RemoveAltGrudge(which, foeKey)
    if not (GK.db and GK.char) or type(foeKey) ~= "string" then return end
    local mine = GK.MyAltKey()
    local function noteFor(charKey)
        local notes = GK.db.altRemoved[charKey]
        if type(notes) ~= "table" then notes = {} end
        notes[foeKey] = time()
        GK.db.altRemoved[charKey] = notes
    end
    local function forgetMine()
        if GK.ForgetGrudge then GK.ForgetGrudge(foeKey) else DropFoe(foeKey) end
        GK.WriteAltCopy()
    end
    if which == "me" or which == mine then
        forgetMine()
    elseif which == "all" then
        -- only a grudge this character has: ForgetGrudge tells the guild, and there is nothing to tell
        if GK.char.foes[foeKey] then forgetMine() end
        local side = MySide()
        for key, e in pairs(GK.db.alts) do
            if key ~= mine and type(e) == "table" and e.side == side and type(e.copy) == "table" and e.copy[foeKey] then
                noteFor(key)
            end
        end
    elseif GK.db.alts[which] then
        noteFor(which)
    end
end

--- The nudge in the Death Note page (D1): on a character that is not the first the account saw, while the shared
--- Death Note is off and the nudge never handled. The shared note is per side, so the nudge only concerns
--- characters on the same side: it needs another character of mine on this side, or there is nobody to share with.
function GK.ShowAltNudge()
    if GK.testMode or not (GK.db and GK.char) then return false end
    if GK.db.deathNoteShared or GK.db.altNudged then return false end
    -- any character, the first one too: "It's not important which one is main and which one is alt. The main point
    -- is that you're logging in on separate characters" (the user, 2026-11-27). altFirst is still saved, not read here.
    local me = GK.MyAltKey()
    if not me then return false end
    for _, e in ipairs(GK.AltsOnSide()) do
        if e.key ~= me then return true end
    end
    return false
end

--- One Death Note entry from a saved copy as data: only the fields an entry has (GK.Track, GK.SetDeathNote), words
--- cleaned, numbers checked (t, the time it was added, and l, the level, are numbers or nothing).
local function SafeTracked(e)
    local out = {}
    for _, f in ipairs({ "c", "r", "note" }) do
        if type(e[f]) == "string" then out[f] = GK.Clean(e[f], f == "note" and GK.DEATH_NOTE_MAX or 64) end
    end
    for _, f in ipairs({ "t", "l" }) do
        local v = e[f]
        if type(v) == "number" and v == v and v > -2 ^ 31 and v < 2 ^ 31 then out[f] = v end
    end
    return out
end

--- Sharing on: every other character of mine on this side brings its copied Death Note into the shared list at
--- once (the owner decided 2026-11-27, after Share on an alt showed nothing from the main). A name already there
--- keeps its record; never past the cap. Ticking the box again merges the copies again, once per tick, as a
--- character's own list does. altJoined[charKey] = { tick, names } tells that character's own login (GK.JoinDeathNote)
--- which names are in the shared list because of this merge, so a name removed since does not come back, while a name
--- it added after its last copy, or one skipped at the cap, still joins.
function GK.JoinAltDeathNotes()
    if not (GK.db and GK.db.deathNoteShared and GK.char) or GK.testMode then return end
    local me, side = GK.MyAltKey(), MySide()
    if not side then return end
    local shared = GK.TrackedList()
    local n = 0
    for _ in pairs(shared) do n = n + 1 end
    local cap = GK.MAX_TRACKED or 100
    for key, e in pairs(GK.db.alts) do
        if key ~= me and type(key) == "string" and type(e) == "table" and e.side == side
            and type(e.tracked) == "table" then
            local names = {}
            for name, entry in pairs(e.tracked) do
                if SafeKey(name) and type(entry) == "table" then
                    if shared[name] then
                        names[name] = true
                    elseif n < cap then
                        shared[name] = SafeTracked(entry)
                        names[name] = true
                        n = n + 1
                    end
                end
            end
            GK.db.altJoined[key] = { tick = GK.db.deathNoteTick or 0, names = names }
        end
    end
    if GK.TrackedChanged then GK.TrackedChanged() end   -- the plate marks and the name index read the new list
    if GK.Changed then GK.Changed() end
end

--- The One Death Note setting turned on: this character's own list joins the shared one, and so do the copied
--- lists of my other characters (the Settings box and the nudge both do this).
function GK.DeathNoteTurnedOn()
    GK.db.deathNoteTick = (GK.db.deathNoteTick or 0) + 1
    if GK.JoinDeathNote then GK.JoinDeathNote() end
    GK.JoinAltDeathNotes()
end

--- The nudge's "Share my Death Note": the setting on, as its box does, and the nudge handled.
function GK.AltNudgeShare()
    if not GK.db then return end
    GK.db.deathNoteShared = true
    GK.DeathNoteTurnedOn()
    GK.db.altNudged = true
end

--- The nudge's "Keep separate": handled, the setting as it was.
function GK.AltNudgeKeep()
    if GK.db then GK.db.altNudged = true end
end
