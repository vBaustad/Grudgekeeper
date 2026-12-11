-- Grudgekeeper - your kills and your deaths.
-- A kill: PARTY_KILL names the killer and the victim by GUID, for you and anyone in your group. We
-- count the ones landed by you or your pet, on a player of the other faction, in the open world. The
-- level comes from having seen them (Sightings.lua): the kill itself carries none.
-- An assist: the same event, the blow landed by someone in your group (or their pet) on an enemy player
-- you hurt in that fight. The game keeps the combat log from us, but its damage meter says who hit whom
-- once the fight is over, so the kill waits for the end of combat and the meter is asked then: any
-- damage of yours (or your pet's) on the victim makes it an assist, none and it is not one. Taken, with
-- fixes, from dakristia's vBaustad/Grudgekeeper#2.
-- An enemy player a stranger, a guard or a mob finished: no PARTY_KILL names a killer of ours, but
-- UNIT_DIED (or PLAYER_TARGET_DIED, for our target) says they died, and the meter holds our own damage on
-- them whoever landed the blow - it holds you and your group only, never the stranger (/grudge debug
-- meter, 2026-11-11). Any damage of ours makes it an assist too, its helper unknown ("jeg hjalp akkurat
-- noen å drepe en horde men synes ikke i news? det var randoms", the owner, 2026-11-15).
-- A death: the game's death recap names whoever landed the blow (the "You died" chat line carries its
-- id), and the damage meter is asked when the recap is empty. It counts as a PvP death only when that
-- name belongs to an enemy player we saw - a name alone can't tell a rogue from a murloc.
-- A pet's blow: no PARTY_KILL names it, so its death comes as a stranger's would. The game's own count of our
-- killing blows rising in the second they died, with nothing else to explain it, makes that assist a kill (#60).
local ADDON, GK = ...
local LIB = GK.Lib or LibStub("LibForever-1.0")      -- names by themselves (Core.lua, GK.Lib)
local Secret = GK.Secret

local recapId          -- the death recap the last "You died" line pointed at
local deathPending
local lastDeath = "none this session"
local lastAssist = "none this session"
local pending = {}      -- [guid] = { v, at }: a groupmate's kill waiting for the meter to be readable
local PENDING_FOR = 120 -- seconds a kill may wait for a readable meter before it is dropped
local LOOK_BACK = 3     -- fights before "Current" asked too, when another one began before the meter was read
-- A death no kill of ours named (GK.OnUnitDied): it waits DIED_WAIT for a PARTY_KILL that may still come,
-- and a death a PARTY_KILL of ours or the group's took is left alone for SETTLED_FOR - UNIT_DIED may come
-- after the assist was already settled. At most MAX_PENDING wait at once, however big the fight.
local settled = {}      -- [guid] = GetTime() of our or a groupmate's PARTY_KILL on them
local DIED_WAIT, SETTLED_FOR, MAX_PENDING = 1, 30, 40
-- When the fight we are in began, at PLAYER_REGEN_DISABLED. A guildie who fell after that fell in this
-- fight, and is avenged only in a later one (GK.Avenged): one of the group dying first made every kill
-- and assist on their killer worth a point more, for the whole group - "trenger en combat reset i mellom"
-- (the owner, 2026-11-12).
local fightStart = time()
-- Whether we are in a fight, and when the last one ended (GetTime()); and whether the death being resolved
-- came in one. A death out of a fight - lava, a fall, drowning - has no enemy to it but its blow: the death
-- recap keeps the last hits before a death however old they are, and the damage meter's latest fight is an
-- older one. The owner killed two, jumped in lava three or four minutes later for a quest and got "spree
-- ended" (2026-11-16): by elimination, the recap still held the earlier enemy's hits - not the meter, whose
-- player rows went unread until MeterSource (not seen: the recap itself). Dying ends the fight a moment before the game says we died, so a fight that
-- ended FIGHT_GRACE before still counts as the one we died in.
local inFight, fightEndedAt, diedInFight = false, nil, false
local FIGHT_GRACE = 5
-- Our pet's names, [name] = GetTime() it last went by it. The meter is read once the fight is over, and by then
-- the pet may be dead or sent away: asked only then, a hunter whose pet did all the work did none ("last assist:
-- someone outside your group got <them> but the meter shows no damage from you", a player on CurseForge after a
-- pet kill, 2026-11-28; VERIFY.md). Kept PET_FOR, about the fights the meter is asked about (LOOK_BACK).
local petNames = {}
local PET_FOR = 600

local function NotePet()
    if not UnitExists("pet") then return end
    local name = UnitName("pet")
    if Secret(name) or type(name) ~= "string" or name == "" then return end
    petNames[name] = GetTime()
end

-- A pet's killing blow (#60). PARTY_KILL never names one: after pet kills, players' /grudge debug read "last assist:
-- <them>, with someone outside your group" (2026-11-30); the meter marks no blow (deadly false, overkill 0), and the
-- combat log is shut to us (VERIFY.md, 2026-12-03 and -06). What is left is the game's own count of our killing
-- blows, Total Killing Blows (statistic 1487), kept by the server. It gives a pet's blow to its owner, and
-- CRITERIA_UPDATE comes with the rise in the same frame as the death, a line before UNIT_DIED (a hunter on live,
-- Grudgekeeper#60, 2026-12-08); a warlock's test showed the same for a demon (2026-12-09).
-- It counts mobs too - 8111 against 611 honorable kills on the owner's character (2026-12-06) - so only a rise in
-- the second of a death says anything: one that our own PARTY_KILL or an XP line came with is a kill we know of or a
-- mob, and the rest is a blow of ours the game named nowhere. It makes a kill of an assist only with no other enemy
-- player dead in that second, and with the pet on them or no mob in the fight (planned with the owner, 2026-12-07).
local KILLING_BLOWS = 1487
local KB_SPAN = 2           -- seconds either side of a death in which a rise of the count is that death's
local KB_KEEP = 30          -- seconds the rises, our blows, XP lines, deaths and pet targets are kept, at most 100 each
local kbCount               -- the count as last read
-- Each { at = GetTime() }: a rise of the count by one (and whether a death took it), a PARTY_KILL of ours on anyone, an
-- XP line, an enemy player's death no PARTY_KILL of ours or the group's took (and whose), our pet's target as it
-- changed (and whether a player).
local kbRises, ownBlows, xpLines, aloneDeaths, petTargets = {}, {}, {}, {}, {}

local function Note(list, entry)
    local now = GetTime()
    entry.at = entry.at or now
    list[#list + 1] = entry
    while list[1] and (now - list[1].at > KB_KEEP or #list > 100) do table.remove(list, 1) end
end

--- The count now. A rise since the last read is noted at this moment only when timed (CRITERIA_UPDATE, which the
--- game sends as the count changes): read at any other time, the mobs killed since would look like a blow of the
--- moment, so it only sets where the count stands. A secret or unreadable count is left as it was, and a jump of
--- more than five is no moment's.
local function ReadKillingBlows(timed)
    if not GetStatistic then return end
    local ok, s = pcall(GetStatistic, KILLING_BLOWS)
    if not ok or Secret(s) then return end
    local n = tonumber(s)
    if not n then return end
    if timed and kbCount and n > kbCount and n - kbCount <= 5 then
        for _ = 1, n - kbCount do Note(kbRises, {}) end
    end
    kbCount = n
end

--- Our pet's target as it changes: its GUID, and whether it is a player (nil when the game won't say). The same one
--- again is only seen again (seen), so a long fight on one enemy keeps one entry that is still fresh.
local function NotePetTarget()
    if not UnitExists("pettarget") then return end
    local g = UnitGUID("pettarget")
    if Secret(g) or type(g) ~= "string" then return end
    local player = UnitIsPlayer("pettarget")
    if Secret(player) then player = nil end
    local last = petTargets[#petTargets]
    if last and last.guid == g then last.seen = GetTime() return end
    Note(petTargets, { guid = g, player = player })
end

--- A moment after a death no kill of ours or the group's named: did our killing blows rise in its second, with
--- nothing else to explain the rise? { pet = whether our pet was on them } when so, taking that rise; else nil and why.
local function BlowAt(guid, died)
    local function Near(e) return math.abs(e.at - died) <= KB_SPAN end
    local rises = {}
    for _, e in ipairs(kbRises) do
        if Near(e) and not e.taken then rises[#rises + 1] = e end
    end
    if #rises == 0 then return nil, "killing blows did not go up" end
    for _, e in ipairs(xpLines) do
        if Near(e) then return nil, "killing blows went up, with an XP line: a mob" end
    end
    local own = 0
    for _, e in ipairs(ownBlows) do
        if Near(e) then own = own + 1 end
    end
    if #rises <= own then return nil, "killing blows went up, for a kill of your own" end
    for _, d in ipairs(aloneDeaths) do
        if d.guid ~= guid and Near(d) then return nil, "killing blows went up, but another enemy died then too" end
    end
    local on                                    -- what the pet was on last as they died, if seen in the last half minute
    for i = #petTargets, 1, -1 do
        local t = petTargets[i]
        if t.at <= died + 0.5 then
            if (t.seen or t.at) >= died - KB_KEEP then on = t end
            break
        end
    end
    if on and on.guid ~= guid then
        return nil, on.player == false and "killing blows went up, but your pet was on a mob"
            or "killing blows went up, but your pet was on someone else"
    end
    rises[1].taken = true
    return { pet = on ~= nil }
end

function GK.LastDeathDebug() return lastDeath end
function GK.LastAssistDebug() return lastAssist end

--- A hunter's Feign Death, which the game reports as PLAYER_DEAD: "BUG> Feign Death reported me as killed by my rival"
--- (a player on CurseForge, 2026-12-01). The death was then read like any other, and whoever the recap or the meter
--- named got it. A secret or missing answer is no feign: a real death must never go uncounted on a guess.
local function Feigning()
    local f = UnitIsFeignDeath and UnitIsFeignDeath("player")
    if Secret(f) then return false end                   -- checked before any comparison of it
    return f == true
end

--- A screenshot, a moment later. Only ever from a kill you made (an event), never on a timer of its own.
function GK.Shot(delay)
    C_Timer.After(delay or 0.3, function() pcall(Screenshot) end)
end

local function Mine(guid)
    if type(guid) ~= "string" then return false end
    if guid == UnitGUID("player") then return true end
    return UnitExists("pet") and guid == UnitGUID("pet") or false
end

--- Someone else in your group, or their pet: their name to show, or nil.
local function Groupmate(guid)
    if type(guid) ~= "string" or Mine(guid) then return nil end
    local raid = IsInRaid()
    local n = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
    for i = 1, n do
        local unit = (raid and "raid" or "party") .. i
        if UnitGUID(unit) == guid or UnitGUID(unit .. "pet") == guid then
            local name = UnitName(unit)
            return (not Secret(name) and type(name) == "string") and name or "a groupmate"
        end
    end
    return nil
end

--- Today's hits on this enemy, kills and assists alike, with older ones dropped.
local function HitsToday(f, now)
    local today = 0
    for i = #f.hits, 1, -1 do
        if now - f.hits[i] > GK.DAY then table.remove(f.hits, i) else today = today + 1 end
    end
    return today
end

--- They killed you since you last got them, by kill or assist.
local function Revenge(f)
    return (f.lastDeath or 0) > math.max(f.lastKill or 0, f.lastAssist or 0)
end

-- ---------------------------------------------------------------------------
-- Kills
-- ---------------------------------------------------------------------------
--- One kill of ours: points, the log, the guild, any order it fulfils, a letter when it earns a title.
--- v = { key, guid, c, r, l }
function GK.RecordKill(v)
    local now = time()
    local f = GK.Foe(v.key, { n = GK.Show(v.key), c = v.c, r = v.r, l = v.l })
    GK.KeepLooks(v.key, GK.Seen(v.key, v.guid) or v)     -- a grudge now: their race's face is kept
    local today = HitsToday(f, now)
    local orders = GK.OrdersOn(v.key, v.guid)
    -- Revenge: they killed you since you last got them. Avenged: they killed a guildie a moment ago, before
    -- this fight began.
    local revenge = Revenge(f)
    local ledOver = (f.d or 0) > (f.k or 0)          -- they led over you before this kill (Grudges' "owed")
    local avenged = GK.Avenged(v.key, now, v.fight or fightStart)
    local c = GK.char
    local titleBefore = GK.Title(c.points)
    local points = GK.Points(UnitLevel("player"), v.l, today, #orders > 0, revenge, avenged)
    f.hits[#f.hits + 1] = now
    f.k = f.k + 1
    f.lastKill = now
    c.kills = c.kills + 1
    c.points = c.points + points
    -- The streak and the spree are one count (2026-11-22): a grey kill or a farmed one neither adds to it nor
    -- ends it, bonus points or not. A best from before that stands.
    local counts = GK.CountsInStreak(UnitLevel("player"), v.l, today)
    if counts then
        c.spree = (c.spree or 0) + 1
        c.streak = c.spree
        c.bestStreak = math.max(c.bestStreak or 0, c.streak)
    end
    local week = GK.Week()
    week.p, week.k = week.p + points, week.k + 1
    local zone = GK.Zone()
    GK.AddLog({ k = "K", t = now, n = v.key, c = v.c, r = v.r, l = v.l, z = zone, p = points,
        o = orders[1] and orders[1].key or nil, rv = revenge or nil, av = avenged })
    for _, o in ipairs(orders) do GK.Fulfil(o, zone) end
    if GK.PublicKilled then GK.PublicKilled(v) end      -- a claim on the public board's orders on them (#20)
    GK.SendKill(v, zone, points, avenged, f.k, c.spree, revenge, f.d or 0)
    -- What the kill made of it, for whatever shows it (GK_SPREE, GK_TORMENTOR). Only after the send: the
    -- guild hears the kill first.
    -- Each is a line in the guild's news as well (GK.SpreeNews), after the kill's own.
    if counts then
        local tier, key = GK.SpreeTier(c.spree)
        if tier then
            LIB.Fire("GK_SPREE", LIB.Me(), c.spree, tier, true, key)
            GK.SpreeNews("S", LIB.Me(), v, zone, c.spree, tier)
        end
    end
    local tormented = GK.TormentorEnded(v.key)
    if tormented then
        LIB.Fire("GK_TORMENTOR", LIB.Me(), GK.Show(v.key), tormented, true)
        GK.SpreeNews("M", LIB.Me(), v, zone, tormented)
    end
    -- Revenge, told (Announce.lua): the kill that earns the revenge point, with where you stand now
    if revenge then LIB.Fire("GK_REVENGE", LIB.Me(), GK.Show(v.key), f.k, f.d or 0, true, v.key, v.c)
    -- One on your Death list: a toast of yours, no letter and nothing of it to the guild ("kanskje en toast? men
    -- ikke brev osv? kanskje revenge? bare sånn for info", the owner, 2026-11-22). A revenge is told as one, and
    -- a kill order's fulfilment as that.
    elseif #orders == 0 and GK.IsTracked and GK.IsTracked(v.key) then
        LIB.Fire("GK_GRUDGE", GK.Show(v.key), f.k, f.d or 0, v.key, v.c, true)
    -- One who still led over you, got again with no revenge in it (you got them last as well): where you stand
    -- now, or even - "en sånn notification om du dreper noen du har grudge mot? jevner ut score" (the owner,
    -- 2026-11-22). Revenge's splash already says where you stand, so never both.
    elseif ledOver then LIB.Fire("GK_GRUDGE", GK.Show(v.key), f.k, f.d or 0, v.key, v.c) end
    GK.SendBoard()
    -- A new title, told on screen as a spree is (GK_RANKUP, Announce.lua). Its letter went on 2026-11-22: "siden vi
    -- har rankup splash osv, så trenger vi vel ikke brev om rankup" (the owner). No kill has a letter now.
    if GK.Title(c.points) ~= titleBefore then LIB.Fire("GK_RANKUP", LIB.Me(), GK.Title(c.points), c.points, true) end
    if (#orders > 0 and GK.db.shotFulfil) or GK.db.shotEveryKill then GK.Shot(0.3) end
    GK.Changed()
end

--- One assist of ours: a groupmate landed the blow on an enemy we were fighting. Points a little
--- below the kill's, no order fulfilled (the killer does that), and no line in chat - the owner doesn't
--- read them; the ledger's Grudges and News have it. A letter only when it earns a new title, as a kill.
--- v = { key, guid, c, r, l, with }
function GK.RecordAssist(v)
    local now = time()
    local f = GK.Foe(v.key, { n = GK.Show(v.key), c = v.c, r = v.r, l = v.l })
    GK.KeepLooks(v.key, GK.Seen(v.key, v.guid) or v)
    local today = HitsToday(f, now)
    local revenge = Revenge(f)
    local avenged = GK.Avenged(v.key, now, v.fight or fightStart)
    local points = GK.AssistPoints(UnitLevel("player"), v.l, today, revenge, avenged)
    local c = GK.char
    local titleBefore = GK.Title(c.points)
    f.hits[#f.hits + 1] = now
    f.a = (f.a or 0) + 1
    f.lastAssist = now
    c.assists = (c.assists or 0) + 1
    c.points = c.points + points
    local week = GK.Week()
    week.p, week.a = week.p + points, (week.a or 0) + 1
    local zone = GK.Zone()
    GK.AddLog({ k = "A", t = now, n = v.key, c = v.c, r = v.r, l = v.l, z = zone, p = points, w = v.with,
        rv = revenge or nil, av = avenged })
    GK.SendAssist(v, zone, points)
    GK.SendBoard()
    -- the points of an assist can cross a title as well as a kill's: told the same, with no letter
    if GK.Title(c.points) ~= titleBefore then LIB.Fire("GK_RANKUP", LIB.Me(), GK.Title(c.points), c.points, true) end
    GK.Changed()
end

--- The enemy player a PARTY_KILL names, as we record them; nil when they aren't one we count.
local function Victim(target)
    local ok, _, classFile, race, raceFile, _, name, realm = pcall(GetPlayerInfoByGUID, target)
    if not ok or Secret(name) or type(name) ~= "string" then return nil end
    local s = GK.Seen(nil, target)
    local key = (s and s.key) or GK.PlayerKey(GK.KeyOf(name, realm))
    if not key then return nil end
    -- The other side only: we keep sightings of enemies alone, so having seen them settles it;
    -- otherwise their race decides, and a race that could be either side is not counted.
    if not s and GK.EnemyRace(not Secret(raceFile) and raceFile or nil) ~= true then return nil end
    local level = s and s.l
    if not level and UnitExists("target") and UnitGUID("target") == target then
        local l = UnitLevel("target")
        level = not Secret(l) and GK.ValidLevel(l) or nil
    end
    return { key = key, guid = target,
        c = (s and s.c) or (not Secret(classFile) and GK.ValidClass(classFile)) or nil,
        r = (s and s.r) or GK.Clean(race, 20), l = level }
end

--- The names the meter may give our own rows: "First Surname" as it writes us ("Critical Mango",
--- /grudge debug meter, 2026-11-11), and the first name alone. UnitName gives the two apart on Forever
--- (DECISIONS.md, 2026-09-26): matching on its first value alone, as the PR did, never found us. And our
--- pets' names, now and from the last PET_FOR (NotePet). nil when we can't tell who we are.
local function OurNames()
    local first, surname = UnitName("player")
    if Secret(first) or type(first) ~= "string" or first == "" then return nil end
    local names = { [first] = true }
    if not Secret(surname) and type(surname) == "string" and surname ~= "" then names[first .. " " .. surname] = true end
    NotePet()
    local pets, now = {}, GetTime()
    for name, at in pairs(petNames) do
        if now - at > PET_FOR then petNames[name] = nil else pets[name] = true end
    end
    return names, pets
end

local function Text(s) return type(s) == "string" and not Secret(s) and s or nil end

--- The rows of who hit one enemy in one fight, by the meter call given; nil when it won't say.
local function Rows(call, ...)
    local ok, src = pcall(call, ...)
    if not ok or type(src) ~= "table" or Secret(src) or type(src.combatSpells) ~= "table" then return nil end
    return src.combatSpells
end

--- What our rows add up to: ours by unitName, or our pet's. Blizzard's meter writes a pet's row with the pet in
--- creatureName ("special formatting for pets", DamageMeterEntry.lua's spell entry) and a unit in unitName;
--- not seen in the game which unit that is. Its owner's name is ours already. The pet's own name counts with
--- or without isPet (that row came to nothing for the player above), and the pet in creatureName counts
--- when the row names no unit; under another player's name it is that player's pet, however it is called.
local function Ours(rows, names, pets)
    local total = 0
    for _, sp in ipairs(rows) do
        local d = type(sp) == "table" and sp.combatSpellDetails
        local who = type(d) == "table" and Text(d.unitName) or nil
        local creature = type(sp) == "table" and Text(sp.creatureName) or nil
        local amount = type(sp) == "table" and sp.totalAmount
        if who and type(amount) == "number" and not Secret(amount)
            and (names[who] or pets[who] or (who == "" and creature and pets[creature])) then
            total = total + amount
        end
    end
    return total
end

--- How much damage we did to this enemy, by the game's damage meter: a number, or nil when the meter
--- can't be read now (secret in combat), or false when this client has no such meter. The last fight
--- first; when we did nothing there, the few fights before it, newest first - a new fight begun before
--- this one was read has become "Current" and would hide ours. Second, the fight it was found in: {} for Current,
--- { id = sessionID } for one before.
local function OurDamage(guid)
    local meter = C_DamageMeter
    local types, sessions = Enum and Enum.DamageMeterType, Enum and Enum.DamageMeterSessionType
    if type(meter) ~= "table" or not meter.GetCombatSessionSourceFromType
        or not (types and types.EnemyDamageTaken and sessions) then return false end
    local names, pets = OurNames()
    if not names then return nil end
    local rows = Rows(meter.GetCombatSessionSourceFromType, sessions.Current, types.EnemyDamageTaken, guid)
    local total = rows and Ours(rows, names, pets) or nil
    if (total or 0) > 0 or not (meter.GetAvailableCombatSessions and meter.GetCombatSessionSourceFromID) then
        return total, {}
    end
    local ok, list = pcall(meter.GetAvailableCombatSessions)
    if not ok or type(list) ~= "table" or Secret(list) then return total end
    local ids = {}
    for _, s in ipairs(list) do
        local id = type(s) == "table" and s.sessionID
        if type(id) == "number" and not Secret(id) then ids[#ids + 1] = id end
    end
    table.sort(ids, function(a, b) return a > b end)
    for i = 1, math.min(#ids, LOOK_BACK) do
        local r = Rows(meter.GetCombatSessionSourceFromID, ids[i], types.EnemyDamageTaken, guid)
        if r then
            local t = Ours(r, names, pets)
            if t > 0 then return t, { id = ids[i] } end
            total = total or 0
        end
    end
    return total
end

--- Whether the meter's fight that held our damage on them (OurDamage's second answer) had anything in it but enemy
--- players: a mob, or one whose GUID it keeps from us. True when it can't say.
local function MobsIn(where)
    local meter, types, sessions = C_DamageMeter, Enum and Enum.DamageMeterType, Enum and Enum.DamageMeterSessionType
    if type(where) ~= "table" or type(meter) ~= "table" or not (types and types.EnemyDamageTaken) then return true end
    local ok, s
    if where.id then
        if not meter.GetCombatSessionFromID then return true end
        ok, s = pcall(meter.GetCombatSessionFromID, where.id, types.EnemyDamageTaken)
    else
        if not (meter.GetCombatSessionFromType and sessions) then return true end
        ok, s = pcall(meter.GetCombatSessionFromType, sessions.Current, types.EnemyDamageTaken)
    end
    if not ok or type(s) ~= "table" or Secret(s) or type(s.combatSources) ~= "table" then return true end
    for _, src in ipairs(s.combatSources) do
        local g = type(src) == "table" and src.sourceGUID
        if Secret(g) or type(g) ~= "string" or not g:find("^Player%-") then return true end
    end
    return false
end

--- Ask the meter about every kill waiting. Out of combat only: in a fight the meter is secret, and the
--- next end of combat tries again. A kill the meter can't be read for in two minutes is dropped. A death no
--- kill named waits for its killing-blow check (BlowAt) first; one it found is a kill of ours, not an assist,
--- when our pet was on them or the fight had no mob in it.
local function Settle()
    if InCombatLockdown() then return end
    local now = GetTime()
    for guid, p in pairs(pending) do
        local v = p.v
        if not (p.died and now < p.died + KB_SPAN + 1) then
            local dmg, where = OurDamage(guid)
            if dmg == false then
                pending[guid] = nil
                lastAssist = "no damage meter on this client: no assist"
            elseif dmg == nil then
                if now - p.at > PENDING_FOR then
                    pending[guid] = nil
                    lastAssist = ("%s: the meter never said"):format(v.key)
                end
            else
                pending[guid] = nil
                local with = v.with or "someone outside your group"
                local why = p.why and (" - " .. p.why) or ""
                if dmg > 0 and p.blow and (p.blow.pet or not MobsIn(where)) then
                    lastAssist = ("%s: your pet's kill, killing blows went up as they died (%s)"):format(v.key,
                        p.blow.pet and "your pet on them" or "no mob in the fight")
                    GK.RecordKill(v)
                elseif dmg > 0 then
                    if p.blow then why = " - killing blows went up, but the fight had a mob in it" end
                    lastAssist = ("%s, with %s (%d damage from you)%s"):format(v.key, with, dmg, why)
                    GK.RecordAssist(v)
                else
                    lastAssist = ("%s got %s, but the meter shows no damage from you"):format(with, v.key)
                end
            end
        end
    end
end

--- Once a fight is over: the meter may need a moment, and a read it refused is tried again a little later.
local function SettleSoon()
    if not next(pending) then return end
    for _, delay in ipairs({ 1, 3, 6 }) do C_Timer.After(delay, Settle) end
end

--- PARTY_KILL (attacker GUID, victim GUID). A function of its own so the smoke test can call it.
--- Your blow is a kill; a groupmate's waits for the meter, and is your assist if you hurt the victim.
function GK.OnPartyKill(attacker, target)
    if Secret(attacker) or Secret(target) or type(target) ~= "string" then return end
    if Mine(attacker) then Note(ownBlows, {}) end      -- a mob's too: the rise of our killing blows it explains (BlowAt)
    if not target:find("^Player%-") or not GK.InWorld() then return end
    if Mine(attacker) then
        settled[target] = GetTime()
        -- our own blow just after their death was taken for a stranger's: a kill only. A groupmate's assist
        -- waiting on them stays - it is from an earlier death of theirs (tests/run.lua's avenge case).
        local p = pending[target]
        if p and not p.v.with then pending[target] = nil end
        local v = Victim(target)
        if v then GK.RecordKill(v) end
        return
    end
    local with = Groupmate(attacker)
    if not with then return end
    settled[target] = GetTime()
    local v = Victim(target)
    if not v then
        lastAssist = ("%s got a kill, but not of an enemy player we count"):format(with)
        return
    end
    v.with = with
    v.fight = fightStart           -- settled once the fight is over, maybe after the next began: this one counts
    pending[target] = { v = v, at = GetTime() }
    lastAssist = ("%s, with %s: waiting for the fight to end"):format(v.key, with)
    if not InCombatLockdown() then SettleSoon() end
end

-- ---------------------------------------------------------------------------
-- Deaths
-- ---------------------------------------------------------------------------
--- A recap hit's source GUID when the client lets us read it, else nil.
local function GuidOf(e)
    local g = type(e) == "table" and e.sourceGUID
    if type(g) == "string" and not Secret(g) and g ~= "" then return g end
    return nil
end

--- The enemy player we saw behind a hit: by its GUID where the recap's can be read - a Player- GUID finds
--- them when the name would not, and a pet's or a mob's GUID is no player whatever it is called (a pet named
--- as a player) - else by the name (GK.SeenByName, which answers nil, "several" for a name several share).
--- From dakristia's vBaustad/Grudgekeeper#4 (2026-11-17). Not seen in the game: that recap hits carry a
--- readable sourceGUID; without one it is the name, as before.
local function PlayerOf(name, guid)
    if guid then
        if guid:sub(1, 7) ~= "Player-" then return nil end
        local s = GK.Seen(nil, guid)
        if s then return s end
    end
    if type(name) ~= "string" then return nil end
    return GK.SeenByName(name)
end

--- Who landed the killing blow, by the game's death recap: name, spell and GUID, or nil.
local function FromRecap(id)
    if not (C_DeathRecap and C_DeathRecap.GetRecapEvents) then return nil end
    local ok, events = pcall(C_DeathRecap.GetRecapEvents, id)
    if not ok or type(events) ~= "table" or Secret(events) or #events == 0 then return nil end
    -- The blow that killed is the one that overkilled; the first event when none says so.
    local blow = events[1]
    for _, e in ipairs(events) do
        if type(e) == "table" and not Secret(e.overkill) and type(e.overkill) == "number" and e.overkill > 0 then
            blow = e
            break
        end
    end
    if type(blow) ~= "table" or Secret(blow.sourceName) or type(blow.sourceName) ~= "string" then return nil end
    local spell = blow.spellName
    return blow.sourceName, (not Secret(spell) and type(spell) == "string") and spell or nil, GuidOf(blow)
end

--- Which death recap a death is read from, as { id, hits }: its id - the game's own link to its newest recap, else
--- the "You died" line's - and its last hits as one string; nil when the recap can't be read. One death has one
--- recap, and it is read once: "an Ice Lance from an mage being logged as killing me twice in a row" (a player on
--- CurseForge, 2026-12-06). Nothing kept which recap a death had come from, so a PLAYER_DEAD with no new recap read
--- the last one again, and its enemy got a second death (vBaustad/Grudgekeeper#62). Not seen in the game: what sends
--- that second PLAYER_DEAD, what GetRecapLink gives, and whether a recap hit carries a timestamp.
local function RecapOf(id)
    if not (C_DeathRecap and C_DeathRecap.GetRecapEvents) then return nil end
    if C_DeathRecap.GetRecapLink then
        local ok, link = pcall(C_DeathRecap.GetRecapLink)
        if ok and type(link) == "string" and not Secret(link) then
            id = tonumber(link:match("|Hdeath:(%d+)|h")) or id
        end
    end
    local ok, events = pcall(C_DeathRecap.GetRecapEvents, id)
    if not ok or type(events) ~= "table" or Secret(events) or #events == 0 then return nil end
    local function V(x)
        if Secret(x) then return "?" end
        return tostring(x)
    end
    local parts = {}
    for i = 1, math.min(#events, 5) do
        local e = events[i]
        if type(e) == "table" then
            parts[#parts + 1] = table.concat({ V(e.timestamp), V(e.sourceName), V(e.spellName), V(e.amount),
                V(e.overkill) }, ",")
        end
    end
    return { id = id, hits = table.concat(parts, ";") }
end

--- Whether two recaps (RecapOf) are one death's: the same hits, and no two ids that differ. The kept one comes from
--- the saved file, so it is read as data.
local function SameRecap(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    if type(a.hits) ~= "string" or a.hits ~= b.hits then return false end
    return not (type(a.id) == "number" and type(b.id) == "number" and a.id ~= b.id)
end

--- Whose a damage meter row's damage is: the unit it names - a player, or a pet's owner, as Blizzard's meter
--- lists a pet: its name in creatureName and its unit in unitName (Blizzard_DamageMeter's SpellEntry) - else
--- the creature. Both are always strings, "" for none, so `creatureName or unitName` took the "" of a
--- player's row and read no one: in the game a player's row is "from  / Critical Mango" (VERIFY.md, the
--- meter's (a), 2026-11-11). A hunter's pet that landed the blow went to nobody (a guildie's report,
--- 2026-11-17). Not seen in the game: that a pet's row names its owner in unitName.
local function MeterSource(sp)
    local function Named(v)
        if type(v) == "string" and not Secret(v) and v ~= "" then return v end
        return nil
    end
    local d = type(sp) == "table" and sp.combatSpellDetails
    return (type(d) == "table" and Named(d.unitName)) or (type(sp) == "table" and Named(sp.creatureName)) or nil
end

--- The same from the game's damage meter: the source of the deadly hit. Readable only out of combat,
--- which being dead is.
local function FromMeter()
    local meter = C_DamageMeter
    local types, sessions = Enum and Enum.DamageMeterType, Enum and Enum.DamageMeterSessionType
    if type(meter) ~= "table" or not meter.GetCombatSessionSourceFromType or not (types and sessions) then return nil end
    if InCombatLockdown() then return nil end
    local ok, src = pcall(meter.GetCombatSessionSourceFromType, sessions.Current, types.DamageTaken, UnitGUID("player"))
    if not ok or type(src) ~= "table" or Secret(src) or type(src.combatSpells) ~= "table" then return nil end
    for _, sp in ipairs(src.combatSpells) do
        if type(sp) == "table" and not Secret(sp.isDeadly) and sp.isDeadly then
            local who = MeterSource(sp)
            if who then return who end
        end
    end
    return nil
end

--- When a mob, a guard or a fall landed the blow: the enemy player we saw who did the most of the damage in
--- these rows ({ name, amount, spell }), their sighting and the spell of their biggest hit. Some let a mob
--- finish you so the death costs durability ("hvis du blir last hittet av mob isteden ... burde vi at least
--- tracke at de gjorde det/bidro", the owner, 2026-11-15). A name several enemies share counts for none of
--- them, as for a blow (GK.SeenByName). nil when no enemy player we saw is in the rows.
local function Hurter(rows)
    local total, record, top, spellOf, best = {}, {}, {}, {}, nil
    for _, r in ipairs(rows or {}) do
        local s = PlayerOf(r[1], r[4])
        if s then
            total[s.key] = (total[s.key] or 0) + r[2]
            record[s.key] = s
            if r[2] > (top[s.key] or -1) then top[s.key], spellOf[s.key] = r[2], r[3] end
            if not best or total[s.key] > total[best] then best = s.key end
        end
    end
    if best then return record[best], spellOf[best] end
end

--- Every hit the death recap holds, as Hurter's rows; nil when it can't be read.
local function RecapRows(id)
    if not (C_DeathRecap and C_DeathRecap.GetRecapEvents) then return nil end
    local ok, events = pcall(C_DeathRecap.GetRecapEvents, id)
    if not ok or type(events) ~= "table" or Secret(events) then return nil end
    local rows = {}
    for _, e in ipairs(events) do
        local who = type(e) == "table" and e.sourceName
        if type(who) == "string" and not Secret(who) and who ~= "" then
            -- a hit with no amount the recap gives us still says they hit us
            local amount = (not Secret(e.amount) and tonumber(e.amount)) or 1
            local spell = (not Secret(e.spellName) and type(e.spellName) == "string") and e.spellName or nil
            if amount > 0 then rows[#rows + 1] = { who, amount, spell, GuidOf(e) } end
        end
    end
    return rows
end

--- Every source of the damage we took in the last fight, by the meter, as Hurter's rows: the recap holds a
--- few last hits only, and the enemy may have stood back while the mob finished us. nil when unreadable.
local function MeterRows()
    local meter = C_DamageMeter
    local types, sessions = Enum and Enum.DamageMeterType, Enum and Enum.DamageMeterSessionType
    if type(meter) ~= "table" or not meter.GetCombatSessionSourceFromType or not (types and sessions) then return nil end
    if InCombatLockdown() then return nil end
    local ok, src = pcall(meter.GetCombatSessionSourceFromType, sessions.Current, types.DamageTaken, UnitGUID("player"))
    if not ok or type(src) ~= "table" or Secret(src) or type(src.combatSpells) ~= "table" then return nil end
    local rows = {}
    for _, sp in ipairs(src.combatSpells) do
        local who = MeterSource(sp)
        local amount = type(sp) == "table" and not Secret(sp.totalAmount) and tonumber(sp.totalAmount)
        if who and amount and amount > 0 then rows[#rows + 1] = { who, amount } end
    end
    return rows
end

--- /grudge debug meter: what the game's damage meter holds of the damage enemies took in the last fight,
--- and from whom. A probe, to learn whether a kill a mob or another player finished can go to whoever did
--- the work ("hvis det er mob som dreper så må vi krediteres ... også hvis ... vi har fightet lenge mot han
--- og noen andre sniper kill", the owner, 2026-11-09). The combat log is closed to addons; this meter is
--- not, out of combat. Prints only what it can read, and "(secret)" for what it can't.
function GK.MeterProbe()
    local meter = C_DamageMeter
    local types, sessions = Enum and Enum.DamageMeterType, Enum and Enum.DamageMeterSessionType
    if type(meter) ~= "table" or not (types and sessions and types.EnemyDamageTaken and meter.GetCombatSessionFromType) then
        print(GK.TAG .. ": this client has no damage meter for the damage enemies take.")
        return
    end
    if InCombatLockdown() then
        print(GK.TAG .. ": after the fight - the meter is secret during one.")
        return
    end
    local function S(v) if Secret(v) then return "(secret)" end return tostring(v) end
    -- The first run (2026-11-11, mobs only) never asked who hit them: a mob has no sourceGUID here, so the
    -- creature ID is asked by as well, and the line says which of the two it had. Overall lumps every mob
    -- of a kind together, so only Current is taken apart, and Overall lists the players alone - the ones
    -- with a class - as the mobs drown them (the idea from vBaustad/Grudgekeeper#2).
    for _, kind in ipairs({ "Current", "Overall" }) do
        local ok, session = pcall(meter.GetCombatSessionFromType, sessions[kind], types.EnemyDamageTaken)
        if not ok or type(session) ~= "table" or Secret(session) or type(session.combatSources) ~= "table" then
            print(("%s meter, %s: nothing readable (%s)"):format(GK.TAG, kind, ok and S(session) or tostring(session)))
        else
            print(("%s meter, %s: %d enemies took %s"):format(GK.TAG, kind, #session.combatSources, S(session.totalAmount)))
            local list, mobs = {}, 0
            for _, src in ipairs(session.combatSources) do
                local class = src.classFilename
                if kind == "Current" or (not Secret(class) and type(class) == "string" and class ~= "") then
                    list[#list + 1] = src
                else
                    mobs = mobs + 1
                end
            end
            if mobs > 0 then print(("  (%d without a class - mobs - left out)"):format(mobs)) end
            for i, src in ipairs(list) do
                if i > 6 then break end
                local guid, cid = src.sourceGUID, src.sourceCreatureID
                print(("  %s, %s %s: took %s, died at %s - %s, creature %s"):format(S(src.name), S(src.factionGroup),
                    S(src.classFilename), S(src.totalAmount), S(src.deathTimeSeconds),
                    guid == nil and "no GUID" or Secret(guid) and "GUID secret" or ("GUID " .. tostring(guid):sub(1, 7)),
                    S(cid)))
                local byGuid = (guid ~= nil and not Secret(guid)) and guid or nil
                local byId = (not Secret(cid) and type(cid) == "number") and cid or nil
                if kind ~= "Current" then
                    -- the breakdown is asked for the last fight only
                elseif not (byGuid or byId) then
                    print("    who hit them: nothing to ask by")
                elseif meter.GetCombatSessionSourceFromType then
                    local ok2, d = pcall(meter.GetCombatSessionSourceFromType, sessions[kind], types.EnemyDamageTaken,
                        byGuid, byId)
                    if ok2 and type(d) == "table" and not Secret(d) and type(d.combatSpells) == "table" then
                        if #d.combatSpells == 0 then print("    who hit them: an empty list") end
                        for j, sp in ipairs(d.combatSpells) do
                            if j > 4 then break end
                            local u = type(sp.combatSpellDetails) == "table" and sp.combatSpellDetails or {}
                            print(("    spell %s: %s from %s / %s, mob %s, pet %s, deadly %s"):format(S(sp.spellID),
                                S(sp.totalAmount), S(sp.creatureName), S(u.unitName), S(u.isMob), S(u.isPet),
                                S(sp.isDeadly)))
                        end
                    else
                        print(("    who hit them: nothing readable (%s)"):format(ok2 and S(d) or tostring(d)))
                    end
                end
            end
        end
    end
    -- and what hit us in the last fight, as a death is read (MeterRows): after a death to a hunter's pet,
    -- whether the pet's row names its owner in unitName (a guildie's report, 2026-11-17)
    if types.DamageTaken and meter.GetCombatSessionSourceFromType then
        local ok, src = pcall(meter.GetCombatSessionSourceFromType, sessions.Current, types.DamageTaken,
            UnitGUID("player"))
        if not ok or type(src) ~= "table" or Secret(src) or type(src.combatSpells) ~= "table" then
            print(("%s meter, what hit you: nothing readable (%s)"):format(GK.TAG, ok and S(src) or tostring(src)))
        else
            print(("%s meter, what hit you in the last fight: %d rows"):format(GK.TAG, #src.combatSpells))
            for j, sp in ipairs(src.combatSpells) do
                if j > 6 then break end
                local u = type(sp.combatSpellDetails) == "table" and sp.combatSpellDetails or {}
                print(("  %s from %s / %s, pet %s, mob %s, deadly %s - read as %s"):format(S(sp.totalAmount),
                    S(sp.creatureName), S(u.unitName), S(u.isPet), S(u.isMob), S(sp.isDeadly), S(MeterSource(sp))))
            end
        end
    end
end

--- One death of ours to an enemy player. v = { key, guid, c, r, l, spell }
--- Returns the spree we had before it ended, which is 0 for none.
function GK.RecordDeath(v)
    local f = GK.Foe(v.key, { n = GK.Show(v.key), c = v.c, r = v.r, l = v.l })
    GK.KeepLooks(v.key, GK.Seen(v.key, v.guid) or v)     -- a grudge now: their race's face is kept
    f.d = f.d + 1
    f.lastDeath = time()
    GK.char.deaths = GK.char.deaths + 1
    GK.char.streak = 0
    local spree = GK.char.spree or 0
    GK.char.spree = 0
    GK.TormentorGrew(v.key)
    if spree >= GK.SPREE_MIN then LIB.Fire("GK_SPREE_ENDED", LIB.Me(), spree, GK.Show(v.key), true) end
    local week = GK.Week()
    week.d = week.d + 1
    local zone = GK.Zone()
    GK.AddLog({ k = "D", t = time(), n = v.key, c = v.c, r = v.r, l = v.l, z = zone, s = v.spell })
    GK.SendDeath(v, zone, f.d)
    -- the spree it ended, in the guild's news after the death's own line
    if spree >= GK.SPREE_MIN then GK.SpreeNews("E", LIB.Me(), v, zone, spree) end
    GK.SendBoard()
    -- the third of us in two hours, or the third time for you in half an hour: an order goes out
    local auto = GK.AutoOrder(v)
    -- A letter only for the death that posted that order. One death to someone you will never see again
    -- is no news ("kanskje ikke så viktig å få brev om man bare blir drept en random gang", the owner,
    -- 2026-11-06); it still counts, and the ledger's Grudges and News have it.
    if GK.db.myLetters and auto then GK.SlainLetter(v, f.d, zone, true) end
    GK.Changed()
    return spree
end

function GK.ResolveDeath()
    deathPending = false
    local id = recapId
    recapId = nil
    -- still lying there feigning: a Feign Death the start of it missed (Feigning)
    if Feigning() then
        lastDeath = "Feign Death: not counted"
        return
    end
    if not GK.InWorld() then
        lastDeath = "in an instance: not counted"
        return
    end
    -- the recap the death before was read from, read again: that death, not a second one (RecapOf). Kept in the
    -- saved file, so a /reload while dead finds it too.
    local recap = RecapOf(id)
    if SameRecap(recap, GK.char.lastRecap) then
        lastDeath = "the same death recap as the death before: not counted twice"
        return
    end
    if recap then GK.char.lastRecap = recap end
    local how = "the death recap"
    local name, spell, guid = FromRecap(id)
    if not name and id then name, spell, guid = FromRecap(nil) end
    -- the meter's latest fight is this death's only when we died in a fight
    if not name and diedInFight then
        name, how = FromMeter(), "the damage meter"
    end
    local s, why
    if name then s, why = PlayerOf(name, guid) end
    -- The blow was a mob's, a guard's or a fall's: the enemy player who did the most of the damage is who
    -- we died to. Not when the blow was a name several enemies share - then it was one of them. Not out of a
    -- fight: lava or a fall with no fight going had no enemy in it.
    if not s and why ~= "several" and diedInFight then
        local e, espell = Hurter(RecapRows(id))
        local ehow = "the death recap"
        if not e and id then e, espell = Hurter(RecapRows(nil)) end
        if not e then e, espell, ehow = Hurter(MeterRows()), nil, "the damage meter" end
        if e then
            lastDeath = ("%s, by %s - the blow was %s"):format(e.key, ehow,
                name and (GK.Clean(name, 40) or "?") .. "'s" or "nobody's we know")
            GK.RecordDeath({ key = e.key, guid = e.guid, c = e.c, r = e.r, l = e.l, spell = GK.Clean(espell, 40) })
            return
        end
    end
    if not name then
        lastDeath = diedInFight and "neither the death recap nor the damage meter named anyone"
            or "out of a fight (lava, a fall?), and the recap named no one: not counted"
        return
    end
    if not s and not diedInFight then
        lastDeath = ("%s, by %s - out of a fight, so only the blow counts, and it was no enemy player we saw")
            :format(GK.Clean(name, 40) or "?", how)
        return
    end
    if not s then
        lastDeath = ("%s, by %s - %s, so not counted"):format(GK.Clean(name, 40) or "?", how,
            why == "several" and "several enemy players we saw go by that name" or "not an enemy player we saw")
        return
    end
    lastDeath = ("%s, by %s"):format(s.key, how)
    GK.RecordDeath({ key = s.key, guid = s.guid, c = s.c, r = s.r, l = s.l, spell = GK.Clean(spell, 40) })
end

--- UNIT_DIED (a GUID) or PLAYER_TARGET_DIED (our target's): an enemy player died, perhaps to a stranger, a
--- guard or a mob. A moment later, if no PARTY_KILL of ours or the group's took it, it waits for the meter
--- as a groupmate's kill does: our damage on them makes it an assist, with nobody named beside us - or a kill,
--- when our killing blows rose as they died (BlowAt, asked once a rise just after the death would be in).
function GK.OnUnitDied(guid)
    if Secret(guid) or type(guid) ~= "string" or not guid:find("^Player%-") or Mine(guid) then return end
    if not GK.InWorld() or pending[guid] then return end
    NotePet()
    NotePetTarget()                             -- still on them, perhaps, as the game says they died
    local died = GetTime()
    -- Asked once a death. The game tells of the death of your target twice in one frame, by UNIT_DIED and
    -- PLAYER_TARGET_DIED, so two of these wait with the same moment: the second found the rise the first took and
    -- wrote "did not go up" over its kill ("same issue in latest patch", a hunter on CurseForge after 1.17.0,
    -- 2026-12-11).
    C_Timer.After(KB_SPAN + 0.5, function()
        local p = pending[guid]
        if p and p.died == died and not p.asked then
            p.asked = true
            p.blow, p.why = BlowAt(guid, died)
        end
    end)
    C_Timer.After(DIED_WAIT, function()
        local now = GetTime()
        for g, at in pairs(settled) do
            if now - at >= SETTLED_FOR then settled[g] = nil end
        end
        if settled[guid] or pending[guid] then return end
        local n = 0
        for _ in pairs(pending) do n = n + 1 end
        if n >= MAX_PENDING then return end
        local v = Victim(guid)
        if not v then return end
        v.fight = fightStart
        pending[guid] = { v = v, at = now, died = died }
        Note(aloneDeaths, { guid = guid, at = died })
        settled[guid] = now         -- once: the same death heard again later is not a second assist
        lastAssist = ("%s died, not to you or your group: waiting for the fight to end"):format(v.key)
        if not InCombatLockdown() then SettleSoon() end
    end)
end

function GK.StartKills()
    LIB.On("PARTY_KILL", function(attacker, target) GK.OnPartyKill(attacker, target) end)
    LIB.On("UNIT_DIED", function(guid) GK.OnUnitDied(guid) end)
    LIB.On("PLAYER_TARGET_DIED", function() GK.OnUnitDied(UnitGUID("target")) end)
    LIB.On("PLAYER_REGEN_ENABLED", function()
        inFight, fightEndedAt = false, GetTime()
        SettleSoon()
    end)
    LIB.On("PLAYER_REGEN_DISABLED", function()
        fightStart, inFight = time(), true
        NotePet()
        NotePetTarget()
    end)
    LIB.On("UNIT_PET", function(unit)
        if unit ~= "player" then return end
        NotePet()
        NotePetTarget()
    end)
    -- what a pet's blow is read from (BlowAt): our killing blows, what else explains their rise, and the pet's target
    ReadKillingBlows(false)
    LIB.On("PLAYER_ENTERING_WORLD", function() ReadKillingBlows(false) end)
    LIB.On("CRITERIA_UPDATE", function() ReadKillingBlows(true) end)
    LIB.On("CHAT_MSG_COMBAT_XP_GAIN", function() Note(xpLines, {}) end)
    LIB.On("UNIT_TARGET", function(unit) if unit == "pet" then NotePetTarget() end end)
    LIB.On("CHAT_MSG_SYSTEM", function(text)
        if type(text) ~= "string" or Secret(text) then return end
        local id = text:match("|Hdeath:(%d+)|h")
        if id then recapId = tonumber(id) end
    end)
    LIB.On("PLAYER_DEAD", function()
        if Feigning() then                       -- a hunter's Feign Death, no death (Feigning)
            lastDeath = "Feign Death: not counted"
            return
        end
        if deathPending then return end
        deathPending = true
        -- in a fight, or one that ended a moment ago: dying ends it (FIGHT_GRACE). Read now, not when the
        -- recap is: by then the fight has ended either way.
        diedInFight = inFight or InCombatLockdown() or UnitAffectingCombat("player")
            or (fightEndedAt ~= nil and GetTime() - fightEndedAt <= FIGHT_GRACE)
        diedInFight = diedInFight and true or false
        -- The recap, and the chat line that names it, land just after the death itself.
        C_Timer.After(1.5, GK.ResolveDeath)
    end)
end
