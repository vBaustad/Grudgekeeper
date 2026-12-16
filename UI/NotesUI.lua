-- Grudgekeeper - the notes, as the ledger shows them (the data is Notes.lua). What you see of them:
--   the list pages      two tabs in the ledger, Shame and Kudos, over the right page. Marked, the guild's
--                       kill-on-sight list, went on 2026-11-22 (Notes.lua): kill orders and Track do its work
--   cards               a noted player's card, on the ledger's right page, and a line or two on the
--                       wanted poster and the record when there are notes on that player
--   the note sheet      in the game's own frame: whom, the list, a tag, a few words, Save
--   the right-click menu   Put on Shame and Give kudos on a friendly player, with their tags
--   quiet marks         a line on the tooltip, medals or a mark on the plate. They never open anything
--   warnings            only when asked: a Shame player near (off), a Shame player joining your group
--                       (on), a Kudos one (a chat line, off)
-- It also wraps a few functions of the other files (docs/guild-grudge-merge.md, H7): the poster and
-- record cards, the tooltip line and /grudge. Each wrapper calls the
-- original, and changes nothing unless its own setting or a notes command asks.
local ADDON, GK = ...
local LIB = GK.Lib or LibStub("LibForever-1.0")      -- names by themselves (Core.lua, GK.Lib)
local Secret = GK.Secret
local T = GK.L                          -- the words in the player's language (Locale.lua)

local MEDIA = "Interface\\AddOns\\Grudgekeeper\\Media\\"
local COL_RIGHT = 332                    -- Window.lua's right-hand column: the page's width less 36

local ORDER = { "watch", "kudos" }
-- the lists' names are Grudgekeeper's own and stay English in every language for now (CONTRIBUTING.md)
local WORD = { watch = "Shame", kudos = "Kudos" }
local CARD_TITLE = { watch = "SHAME", kudos = "KUDOS" }
local COLOUR = { watch = "ffcc00", kudos = "4dff66" }
local BLOCK_COLOUR = { watch = "b98ce6", kudos = "4dff66" }   -- a list's block on the card: purple, green
local CARD_SEAL = { watch = "seal_red", kudos = "rank_1" }      -- on the card as on the note sheet (SEAL, below)
local PUT_ON = { watch = T["Put on Shame %s"], kudos = T["Given kudos %s"] }      -- %s: how long ago (GK.Ago)
local NEAR_GAP = 90                      -- the same player warns you at most this often
local MAX_CARD_LINES = 9                 -- what the ledger's card has room for
local CARD_NOTES = 5                     -- note lines on a card before "and 3 more"
local MENU_NOTES = 10                    -- notes a menu lists at once to vote on or delete; more go in submenus of this many

local Plural = GK.Plural                -- "1 kill", "5 kills" (Locale.lua)

local function Who(key)
    if LIB.IsMyStoredName(key) then return T["you"] end
    return GK.Show(key)
end

--- "+3", "-2" or "0".
local function ScoreText(n) return n > 0 and ("+" .. n) or tostring(n) end

--- A name from the menu's context: a plain string the client lets us read, or nil.
local function Text(v)
    if type(v) ~= "string" or Secret(v) or v == "" then return nil end
    return v
end

--- "a, b and 2 more" from a list of keys, the first few by name.
local function NameList(keys, shown)
    local parts = {}
    for i = 1, math.min(shown or 3, #keys) do parts[i] = Who(keys[i]) end
    local text = table.concat(parts, ", ")
    if #keys > #parts then text = T["%s and %d more"]:format(text, #keys - #parts) end
    return text
end

local function Short(text, n)
    if #text <= n then return text end
    return text:sub(1, n - 3) .. "..."
end

-- ---------------------------------------------------------------------------
-- What we know of a noted player, worked out once per change
-- ---------------------------------------------------------------------------
-- The tooltip, the nameplates and the group check all ask about the same few players again and again, so
-- the answer is kept until the data changes (GK.version), as the tooltip line is in Social.lua. Players
-- nobody wrote about are kept as false: most of the world.
local cache, cacheVersion = {}, -1

--- Every tag the authors gave in their notes for the list, newest first, and how many of them gave each.
local function Distinct(notes, authors, list)
    local tags, counts, gave = {}, {}, {}
    for _, n in ipairs(notes) do
        if n.tag and authors[n.author] and n.list == list then
            local by = gave[n.tag]
            if not by then
                by = {}
                gave[n.tag], tags[#tags + 1], counts[n.tag] = by, n.tag, 0
            end
            -- people and not notes: four from one are one who says it, and three from three are three
            if not by[n.author] then
                by[n.author] = true
                counts[n.tag] = counts[n.tag] + 1
            end
        end
    end
    return tags, counts
end

--- { key, lists = GK.ListsOf, notes = GK.NotesOf (newest first), count, score, on = the lists they are on,
--- primary = the one to show, tags = [list] = the newest tag, taglist = [list] = every tag,
--- tagcount = [list] = { [tag] = how many of them gave it } } or nil.
local function BuildSummary(key)
    if not GK.IsNoted(key) then return nil end
    local s = { key = key, lists = GK.ListsOf(key), notes = GK.NotesOf(key), on = {}, tags = {}, taglist = {}, tagcount = {}, score = 0 }
    s.count = #s.notes
    for _, n in ipairs(s.notes) do s.score = s.score + n.score end
    for _, list in ipairs(ORDER) do
        local authors = s.lists[list]
        if #authors > 0 then
            s.on[#s.on + 1] = list
            local set = {}
            for _, a in ipairs(authors) do set[a] = true end
            s.taglist[list], s.tagcount[list] = Distinct(s.notes, set, list)
            s.tags[list] = s.taglist[list][1]
        end
    end
    -- the list I put them on, else the first of the two that has them
    local mine = GK.MyMark(key)
    s.primary = (mine and #s.lists[mine] > 0) and mine or s.on[1]
    return s.primary and s or nil
end

local function Summary(key)
    if cacheVersion ~= GK.version then cache, cacheVersion = {}, GK.version end
    local s = cache[key]
    if s == nil then
        s = BuildSummary(key) or false
        cache[key] = s
    end
    return s or nil
end
GK.NoteSummary = Summary

local function OnList(s, list)
    for _, l in ipairs(s.on) do
        if l == list then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------
-- Cards
-- ---------------------------------------------------------------------------
--- Open a context menu of ours, filled by fill(root). The menu API is the game's own.
local function OpenMenu(fill)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(UIParent, function(_, root) fill(root) end)
end

--- What a note says: its "text", else its [tag]. A colon-and-space in the text would make the ledger read
--- the start of the line as a label, so the space after it is a no-break one.
local function NoteText(n)
    return n.text and ('"' .. n.text:gsub(": ", ":\194\160") .. '"') or ("[" .. (n.tag and GK.TagText(n.tag, 12) or "?") .. "]")
end

--- A note as a line: "text" - Author, 3 days ago (+2).
local function NoteLine(n)
    return ("%s - %s, %s%s"):format(NoteText(n), Who(n.author), GK.Ago(n.ts), n.score ~= 0 and (" (" .. ScoreText(n.score) .. ")") or "")
end

--- The card's lines for notes, one per tag or text with everyone who wrote it: `[Leaver] - you, Kari (+2)`.
--- I come first, then the others newest first; the votes are the sum of theirs. No dates: the owner
--- wanted who says it, not when (2026-11-22).
local function CardLines(notes)
    local out, at = {}, {}
    for _, n in ipairs(notes) do
        local text = NoteText(n)
        local g = at[text]
        if not g then
            g = { text = text, who = {}, seen = {}, score = 0 }
            at[text] = g
            out[#out + 1] = g
        end
        if not g.seen[n.author] then
            g.seen[n.author] = true
            local who = Who(n.author)
            if LIB.IsMyStoredName(n.author) then table.insert(g.who, 1, who) else g.who[#g.who + 1] = who end
        end
        g.score = g.score + n.score
    end
    for i, g in ipairs(out) do
        out[i] = ("%s - %s%s"):format(g.text, table.concat(g.who, ", "), g.score ~= 0 and (" (" .. ScoreText(g.score) .. ")") or "")
    end
    return out
end

--- A card's notes as rows of its rich form (Window.lua, the notes kind): one per tag or text with everyone who
--- wrote it, me first, as CardLines groups them; the tag's icon, else the list's seal; who and how long ago under
--- it; the votes. room: rows before the rest is counted ("and 3 more.").
local function NoteRows(notes, list, room)
    local groups, at = {}, {}
    for _, n in ipairs(notes) do
        local text = NoteText(n)
        local g = at[text]
        if not g then
            g = { n = n, who = {}, seen = {}, score = 0 }        -- n: the newest note of the group (NotesOf's order)
            at[text] = g
            groups[#groups + 1] = g
        end
        if not g.seen[n.author] then
            g.seen[n.author] = true
            local who = Who(n.author)
            if LIB.IsMyStoredName(n.author) then table.insert(g.who, 1, who) else g.who[#g.who + 1] = who end
        end
        g.score = g.score + n.score
    end
    local rows = {}
    local shown = #groups > room and room - 1 or #groups
    for i = 1, shown do
        local g = groups[i]
        local n = g.n
        local icon = n.tag and GK.TagIcon(n.tag)
        rows[i] = {
            text = n.text and ('"' .. n.text .. '"') or (n.tag and GK.TagWords(n.tag)) or "?",
            under = table.concat(g.who, ", ") .. " - " .. GK.Ago(n.ts),
            right = g.score ~= 0 and ScoreText(g.score) or nil,
            icon = icon or (list and (MEDIA .. CARD_SEAL[list])) or nil,
            trim = icon and true or nil,
        }
    end
    -- more: what the line counts, for the page to add to when it has room for fewer rows (Window.lua)
    if #groups > shown then
        rows[#rows + 1] = { plain = true, text = Plural(#groups - shown, "and %d more.", "and %d more."), more = #groups - shown }
    end
    return rows
end

--- The card as the ledger's right page and the profile window draw it (Window.lua, FillRich): the list's name over
--- the player's, three tiles - how many put them on it, the votes, the newest word - and the notes as rows, a
--- section per list. Of three mockups the owner picked "B" (2026-12-07): the notes had been written in light purple
--- and light green, colours for a dark panel, and on the parchment could hardly be read.
local function RichCard(key, p, s, shown, notes)
    local rich = { head = GK.Show(key), sub = GK.Describe(p.l, p.c, p.r), info = "", tiles = {}, sections = {} }
    if not s then
        rich.kicker = T["Notes"]
        rich.sections[1] = #notes == 0
            and { head = T["Notes"], kind = "facts", rows = { { nil, T["Nothing is written down about them."] } } }
            or { head = T["What they say"], kind = "notes", rows = NoteRows(notes, nil, CARD_NOTES) }
        return rich
    end
    local green = GK.GREEN or GK.BLOOD
    rich.kicker, rich.seal = WORD[shown], CARD_SEAL[shown]
    rich.kickerInk = shown == "kudos" and green or nil
    -- who put them on the shown list, me first; when the first of them did; the newest word there, a mark or a note
    local authors, first, latest, latestBy = {}, nil, 0, nil
    for _, a in ipairs(s.lists[shown]) do
        if LIB.IsMyStoredName(a) then table.insert(authors, 1, a) else authors[#authors + 1] = a end
        local m = p.marks and p.marks[a]
        local ts = m and type(m.ts) == "number" and m.ts or 0
        if ts > 0 then
            if not first or ts < first then first = ts end
            if ts > latest then latest, latestBy = ts, a end
        end
    end
    local score = 0
    for _, n in ipairs(notes) do
        score = score + n.score
        if n.list == shown and n.ts > latest then latest, latestBy = n.ts, n.author end
    end
    if first then rich.info = PUT_ON[shown]:format(GK.Ago(first)) end
    rich.tiles[1] = { tostring(#authors), Plural(#authors, "Player", "Players"), NameList(authors, 2) }
    rich.tiles[2] = { ScoreText(score), T["Votes"],
        #notes == 0 and T["no notes yet"] or Plural(#notes, "on %d note", "on %d notes") }
    if latestBy then
        rich.tiles[3] = { GK.AgoBare(latest), T["Latest"], T["from %s"]:format(Who(latestBy)) }
    end
    -- the shown list's notes first, then the other list's, then notes on neither; the tags last, so they give way first
    local blocks = {}
    for _, list in ipairs(s.on) do
        if list == shown then table.insert(blocks, 1, list) else blocks[#blocks + 1] = list end
    end
    local onList = {}
    for _, list in ipairs(blocks) do onList[list] = true end
    for b, list in ipairs(blocks) do
        local mine = {}
        for _, n in ipairs(notes) do
            if n.list == list then mine[#mine + 1] = n end
        end
        local rows = NoteRows(mine, list, #blocks == 1 and CARD_NOTES or 3)
        if #rows == 0 then
            rows[1] = { plain = true, text = b == 1 and T["No notes yet."]
                or (list == "kudos" and T["%s gave them kudos."] or T["%s put them on Shame."]):format(NameList(s.lists[list], 2)) }
        end
        rich.sections[#rich.sections + 1] = { head = b == 1 and T["What they say"] or T["Also has %s"]:format(WORD[list]),
            kind = "notes", rows = rows, ink = list == "kudos" and green or nil }
    end
    local rest = {}
    for _, n in ipairs(notes) do
        if not onList[n.list] then rest[#rest + 1] = n end
    end
    if #rest > 0 then
        rich.sections[#rich.sections + 1] = { head = T["Other notes"], kind = "notes", rows = NoteRows(rest, nil, 3) }
    end
    -- the tags, when they say more than the rows: two or more, or one given by more than one player
    local tags, counts = s.taglist[shown] or {}, s.tagcount[shown] or {}
    local worth = #tags > 1
    for _, tag in ipairs(tags) do worth = worth or (counts[tag] or 0) > 1 end
    if worth then
        local parts = {}
        for i, tag in ipairs(tags) do parts[i] = GK.TagText(tag, 12) .. " \195\151" .. (counts[tag] or 1) end
        rich.sections[#rich.sections + 1] = { head = T["Tags"], kind = "facts", rows = { { nil, table.concat(parts, "   ") } },
            ink = shown == "kudos" and green or nil }
    end
    return rich
end

--- The player's card: who put them on which list, the newest notes, the votes. Nil for nobody we keep a
--- record of. page is the list whose page the card was opened from, if any. key, page -> the card table
--- of Profile.lua.
function GK.NoteCard(key, page)
    local p = GK.Person(key, false)
    if not p then return nil end
    local s = Summary(key)
    -- the list the card is about: the page's list if they are on it (its block leads), else where I put
    -- them last, else the first
    local mark = GK.MyMark(key)
    local shown = s and ((page and OnList(s, page) and page) or (mark and OnList(s, mark) and mark) or s.primary)
    local t = { key = key, c = p.c, r = p.r, rf = p.rf, sx = p.sx, l = p.l }
    local d = { key = key, c = p.c, rf = p.rf, sx = p.sx, title = shown and CARD_TITLE[shown] or T["NOTES"],
        name = GK.Show(key), info = GK.Describe(p.l, p.c, p.r), lines = {}, buttons = {} }
    local lines = d.lines
    -- the notes, also on someone on no list: a note alone put them on Marked until 2026-11-22, and on none since
    local notes = s and s.notes or (GK.IsNoted(key) and GK.NotesOf(key)) or {}
    -- the lines run long for someone on both lists, so the buttons go over them
    d.buttonsTop = true
    if s then
        -- the shown list's block first, under its own name; the other's under "Also has Kudos", a rule between
        local blocks = {}
        for _, list in ipairs(s.on) do
            if list == shown then table.insert(blocks, 1, list) else blocks[#blocks + 1] = list end
        end
        local onList = {}
        for _, list in ipairs(blocks) do onList[list] = true end
        for b, list in ipairs(blocks) do
            local col = "|cff" .. BLOCK_COLOUR[list]
            if b > 1 then lines[#lines + 1] = "-" end
            lines[#lines + 1] = b == 1 and (WORD[list] .. ":") or T["Also has %s:"]:format(WORD[list])
            local mine = {}
            for _, n in ipairs(notes) do
                if n.list == list then mine[#mine + 1] = n end
            end
            local said = CardLines(mine)
            -- one block has room for CARD_NOTES lines; two share the card, three lines each
            local room = #blocks == 1 and CARD_NOTES or 3
            local shownLines = #said > room and room - 1 or #said
            for i = 1, shownLines do lines[#lines + 1] = col .. said[i] .. "|r" end
            if #said > shownLines then
                local more = #said - shownLines
                lines[#lines + 1] = col .. Plural(more, "and %d more.", "and %d more.") .. "|r"
            end
        end
        -- notes on no list (or on a list they are not on) come last, while there is room
        local rest = {}
        for _, n in ipairs(notes) do
            if not onList[n.list] then rest[#rest + 1] = n end
        end
        for _, line in ipairs(CardLines(rest)) do
            if #lines >= MAX_CARD_LINES then break end
            lines[#lines + 1] = line
        end
    else
        local said = CardLines(notes)
        for i = 1, math.min(CARD_NOTES, #said) do lines[#lines + 1] = said[i] end
        if #said > CARD_NOTES then lines[#lines + 1] = Plural(#said - CARD_NOTES, "and %d more.", "and %d more.") end
    end
    if s or #notes > 0 then
        local score = 0
        for _, n in ipairs(notes) do score = score + n.score end
        d.big, d.caption = ScoreText(score), T["votes"]
    else
        lines[1] = T["Nothing is written down about them."]
    end
    -- the lines above for a page without the rich form; the ledger and the profile window draw this
    d.rich = RichCard(key, p, s, shown, notes)
    d.buttons[1] = { T["Add a note"], function() GK.OpenNoteSheet(t, shown or GK.MyMark(key)) end }
    d.buttons[2] = { T["More..."], function() OpenMenu(function(root) GK.NoteMenu(root, key) end) end }
    return d
end

--- Is this someone from the other side: seen as one, a race of theirs, or a history with us.
local function IsEnemy(key, p)
    return (GK.Seen and GK.Seen(key) ~= nil) or (GK.EnemyRace and GK.EnemyRace(p.rf) == true)
        or (GK.char and GK.char.foes[key] ~= nil)
end

--- The "More..." menu of a player's card: put them on or take them off each of my lists, vote on a note,
--- delete one of mine, and for an enemy the wanted poster. root is the game's menu description; tests pass
--- a stand-in.
function GK.NoteMenu(root, key)
    local p = GK.Person(key, false)
    if not p then return end
    for _, list in ipairs(ORDER) do
        if GK.MyMarkHas(key, list) then
            root:CreateButton(T["Take off %s"]:format(WORD[list]), function() GK.PutOn(key, list, false) end)
        else
            root:CreateButton(list == "kudos" and T["Give kudos"] or T["Put on Shame"], function() GK.PutOn(key, list, true) end)
        end
    end
    local theirs, mine = {}, {}
    for _, n in ipairs(GK.NotesOf(key)) do
        local into = n.mine and mine or theirs
        into[#into + 1] = n
    end
    local function Label(n) return n.text and Short(n.text, 36) or ("[" .. (n.tag and GK.TagText(n.tag, 12) or "?") .. "]") end
    -- Every note can be reached: a few go straight in the menu, more are split into "Notes 1-10", "Notes 11-20"...
    local function EachNote(parent, notes, add)
        if #notes <= MENU_NOTES then
            for _, n in ipairs(notes) do add(parent, n) end
            return
        end
        for first = 1, #notes, MENU_NOTES do
            local last = math.min(first + MENU_NOTES - 1, #notes)
            local page = parent:CreateButton(T["Notes %d-%d"]:format(first, last))
            for i = first, last do add(page, notes[i]) end
        end
    end
    if #theirs > 0 then
        local vote = root:CreateButton(T["Vote on a note"])
        EachNote(vote, theirs, function(parent, n)
            local sub = parent:CreateButton(Who(n.author) .. ": " .. Label(n))
            if n.myVote ~= 1 then sub:CreateButton(T["Up"], function() GK.VoteNote(key, n.author, n.id, 1) end) end
            if n.myVote ~= -1 then sub:CreateButton(T["Down"], function() GK.VoteNote(key, n.author, n.id, -1) end) end
            if n.myVote ~= 0 then sub:CreateButton(T["Take back"], function() GK.VoteNote(key, n.author, n.id, 0) end) end
        end)
    end
    if #mine > 0 then
        local del = root:CreateButton(T["Delete my note"])
        EachNote(del, mine, function(parent, n) parent:CreateButton(Label(n), function() GK.DeleteNote(key, n.id) end) end)
    end
    if IsEnemy(key, p) then
        root:CreateButton(T["Open their poster"], function() GK.ShowPoster({ key = key, c = p.c, r = p.r, l = p.l }) end)
    end
end

-- ---------------------------------------------------------------------------
-- The three list pages
-- ---------------------------------------------------------------------------
-- Shame and Kudos are the friendly ones, one tab since 2026-11-30 (Karma, below), over the right page
-- (side = "right") - a blacklist and praise, two lists, not one ("vil ikke slå sammen shame og kudos for
-- shame er blacklist og kudos er ros til spillere vi møter", the owner, 2026-11-16).
local PAGE_WORD = { watch = "Shame", kudos = "Kudos" }
local EMPTY = {
    -- the first sentence on the empty page's first line, the rest in small type under it (Window.lua, EmptyLedger);
    -- one written string, as a translation is looked up by it (CONTRIBUTING.md)
    watch = T["Nobody is on your Shame list. It is for players to be careful with: a ninja looter, a scammer. Put someone on it with the button at the top."],
    kudos = T["Nobody has kudos yet. Give someone kudos with the button at the top, or right-click a good player."],
}

-- each list page's own action, at the top of the page: it opens the who-picker (Pick.lua)
local ADD = { watch = T["Put someone on Shame"], kudos = T["Give someone kudos"] }

--- Did I vote, one way or the other, on a note of this player's? Mine only keeps such a row (D9).
local function VotedOn(p)
    local me = LIB.Me()
    for _, group in pairs(p.votes) do
        local vote = me and group[me]
        if vote and vote.v ~= 0 then return true end
    end
    return false
end

--- The rows of one list, and the text for when there are none. list: watch or kudos.
function GK.NotesItems(list)
    local items = {}
    for _, e in ipairs(GK.PeopleOn(list)) do
        local p, s = e.person, Summary(e.key)
        local bits = {}
        if #e.tags > 0 then
            local shown = {}
            for i, tag in ipairs(e.tags) do shown[i] = GK.TagText(tag, 12) end
            bits[1] = table.concat(shown, ", ")
        end
        local newest = s and s.notes[1]
        if newest then bits[#bits + 1] = newest.text and ('"' .. newest.text .. '"') or nil end
        local key = e.key
        items[#items + 1] = { key = "p:" .. key, name = GK.Show(key), class = p.c,
            face = { key = key, c = p.c, rf = p.rf, sx = p.sx },
            sub = table.concat(bits, " - "), right = e.score ~= 0 and ScoreText(e.score) or "", ts = e.ts,
            votes = e.score, own = (e.mine or VotedOn(p)) or nil,
            select = { kind = "card", key = key, make = function() return GK.NoteCard(key, list) end } }
    end
    -- the page's own order: the newest news first
    table.sort(items, function(a, b)
        if a.ts ~= b.ts then return a.ts > b.ts end
        return a.name < b.name
    end)
    return items, EMPTY[list]
end

-- ---------------------------------------------------------------------------
-- The watched guild (Notes.lua): its card
-- ---------------------------------------------------------------------------
--- The card for the watched guild: who put it on watch and when, who of theirs we saw lately, and for an
--- officer the way to take it off. nil when it is not the watched guild (any more).
function GK.GuildCard(guild)
    local name, by, ts = GK.WatchedGuild()
    if not GK.SameGuild(name, guild) then return nil end
    guild = name                    -- as it is spelled now: a name typed in gets the game's spelling later
    local d = { title = T["TRACKED GUILD"], name = "<" .. guild .. ">", info = T["Anyone of theirs near warns you."],
        lines = {}, buttons = {}, seal = "mark" }
    d.lines[1] = T["Tracked by %s, %s."]:format(by and Who(by) or T["an officer"], GK.Ago(ts))
    -- the score against them (Guild.lua, 2026-11-22), as Grudges' view of them has it
    if GK.GuildScore then
        local us, them = GK.GuildScore(guild)
        d.lines[2] = T["Score: we killed them %d, they killed us %d."]:format(us, them)
    end
    local seenNow = GK.GuildSeen and GK.GuildSeen(guild, 5) or {}
    if #seenNow == 0 then
        d.lines[#d.lines + 1] = T["Nobody of theirs seen in the last 15 minutes."]
    else
        for _, s in ipairs(seenNow) do
            d.lines[#d.lines + 1] = s.z and T["Seen: %s, %s"]:format(GK.Show(s.key), s.z) or T["Seen: %s"]:format(GK.Show(s.key))
        end
    end
    if GK.CanWatchGuild() then
        d.buttons[1] = { T["Stop tracking"], function() GK.WatchGuild(guild, false) end }
    end
    return d
end

-- Karma, one tab for the two lists (#17, choice 7): "Kudos is good karma, Shame is bad karma" - the tab is called
-- Karma (the owner, 2026-11-29). The lists stay two, as the page's views at its top, as Kill orders has its own.
local karmaView = "watch"

GK.AddLedgerPage({
    name = "Karma", title = T["Karma"], back = T["Back to karma"], sortable = true, side = "right",
    views = { "watch", "kudos" },                    -- a card opened from outside finds its row in either
    setView = function(view) if PAGE_WORD[view] then karmaView = view end end,
    getView = function() return karmaView end,
    tag = function() return "GUILD ONLY" end,           -- who sees it (Window.lua, PageTag): both lists are the guild's
    links = function()
        return { { text = "Shame", on = karmaView == "watch", click = function() karmaView = "watch" end },
                 { text = "Kudos", on = karmaView == "kudos", click = function() karmaView = "kudos" end } }
    end,
    add = function() return { text = ADD[karmaView], kind = karmaView } end,
    max = GK.LIST_MAX,                  -- the latest 25 (Window.lua): "ikke evig pages" (the owner, 2026-11-10)
    -- its tab folded, down the frame's side (Window.lua): a seal of judgement, over both lists
    icon = "Interface\\Icons\\" .. "Spell_Holy_SealOfWisdom",
    items = function() return GK.NotesItems(karmaView) end,
    -- "Player" over the names is the word for one player, the Players tile's count's own (a count's translation is a list of
    -- its forms, so the same English asked plain would draw the list)
    headings = { { Plural(1, "Player", "Players"), 48, nil, "name", T["name, A to Z"] },
        { T["Votes"], COL_RIGHT, "RIGHT", "votes", T["votes"] } },
    -- how many are on the view's list, at the right end of the views' row (a page with views has no line under its
    -- title, Window.lua), and that the page lists the latest of them when not all
    linksTail = function()
        local all = #GK.PeopleOn(karmaView)
        if GK.LIST_MAX and all > GK.LIST_MAX then return T["the latest %d of %d"]:format(GK.LIST_MAX, all) end
        return Plural(all, "%d player", "%d players")
    end,
})

--- Open the ledger at Karma, on a list's view: "watch" or "kudos"; anything else at the first page.
function GK.OpenNotes(list)
    for i, def in ipairs(GK.LedgerPages) do
        if def.name == "Karma" and PAGE_WORD[list] then
            karmaView = list
            return GK.OpenWindow(i)
        end
    end
    GK.OpenWindow(1)
end

-- ---------------------------------------------------------------------------
-- Notes on the poster and the record
-- ---------------------------------------------------------------------------
--- Up to two rows for a card, { label, value }: how many notes and on which list, and the newest. nil for nobody
--- noted. Notes on nobody's list - an enemy noted while a note alone meant Marked, before 2026-11-22 - still show,
--- with no list: what the guild wrote about them stays on their poster and Grudge file.
local function NoteFacts(key)
    local s = key and Summary(key)
    if not s then
        local notes = key and GK.IsNoted(key) and GK.NotesOf(key) or {}
        if #notes == 0 then return nil end
        return { { T["Notes"], tostring(#notes) }, { T["Newest"], NoteLine(notes[1]) } }
    end
    local where = {}
    for _, list in ipairs(s.on) do
        where[#where + 1] = WORD[list] .. ((list == s.primary and s.tags[list]) and (" (" .. GK.TagText(s.tags[list], 12) .. ")") or "")
    end
    local rows = { { T["Notes"], T["%s, on %s"]:format(s.count == 0 and T["none"] or tostring(s.count), GK.AndList(where)) } }
    if s.count > 0 then rows[2] = { T["Newest"], NoteLine(s.notes[1]) } end
    return rows
end

--- The same as lines, "Notes: 2, on Shame", for a card without the rich form (the Inspect tab).
function GK.NoteLines(key)
    local rows = NoteFacts(key)
    if not rows then return nil end
    local lines = {}
    for i, row in ipairs(rows) do lines[i] = T["%s: %s"]:format(row[1], row[2]) end
    return lines
end

local function WrapCard(name)
    local original = GK[name]
    GK[name] = function(...)
        local d = original(...)
        local lines = d and GK.NoteLines(d.key)
        for i = 1, lines and math.min(#lines, MAX_CARD_LINES - #d.lines) or 0 do d.lines[#d.lines + 1] = lines[i] end
        -- the ledger's card: a Notes section of its own, before the news (which gives way when room runs out); its
        -- rows asked for as rows, as a label read back off a line is the English one only
        local rows = lines and d.rich and NoteFacts(d.key)
        if rows then
            local at = #d.rich.sections + 1
            for i, sec in ipairs(d.rich.sections) do
                if sec.kind == "events" then at = i break end
            end
            table.insert(d.rich.sections, at, { head = T["Notes"], kind = "facts", rows = rows })
        end
        return d
    end
end
WrapCard("PosterCard")
WrapCard("RecordCard")

-- ---------------------------------------------------------------------------
-- Writing a note
-- ---------------------------------------------------------------------------
--- What the note sheet does with "Save". t = { key, c, r, rf, sx, l }. A note needs a few words or a
--- tag; with neither, a list alone is still something to write down (it puts them on it). Returns true,
--- or nil and why not.
function GK.WriteNote(t, list, text, tag)
    local key = t and t.key
    key = GK.PlayerKey(key)                        -- a name by itself (GK.Lib); it had to carry a realm until 2026-11-20
    if type(key) ~= "string" or not key:find("%S") then return nil, T["That player has no name we can keep."] end
    text, tag = strtrim(text or ""), strtrim(tag or "")
    local info = { c = t.c, r = t.r, rf = t.rf, sx = t.sx, l = t.l }
    if text == "" and tag == "" then
        if not list then return nil, T["Write something, pick a tag or pick a list."] end
        -- the record first, so the mark goes out with what we know of them
        if GK.Person(key, true) then GK.LearnPerson(key, info) end
        if not GK.PutOn(key, list, true) then return nil, T["That didn't fit."] end
        return true
    end
    local note, why = GK.AddNote(key, text, tag, list, info)
    if not note then return nil, why end
    return true
end

local sheet                -- the frame, made on first use
local draft                -- { t, list, tag }: what the sheet is about
-- In the game's frame on parchment (Letters.lua, GK.MakeFrameSheet): the head, the list's radio buttons,
-- the tags in two columns, your own tag, the note, Save and Cancel; the parts named as the kill order's
-- are, in small capitals over a rule. What comes after the tags moves with how many rows they take, and
-- the frame's height with it, so no list leaves a hole.
local SHEET_W = 340
local LIST_Y, TAG_Y, TAGS_Y, TAG_GAP, TAG_COL = 96, 144, 162, 20, 148
local MAX_TAGS = 10                      -- two columns of five
-- Each list's seal beside its name: the red skull for Shame, and for Kudos the gold laurel the leaderboard's
-- first place wears.
local SEAL = { watch = "seal_red", kudos = "rank_1" }
local HINT = T["Up to 200 letters. A tag or a list is enough on its own."]
-- in the skin's colours (Core.lua), as the sheet is in the game's frame: parchment ink, or classic white
-- and gold - and drawn again when the skin is switched
local INK, FADED, BLOOD = GK.INK, GK.FADED, GK.BLOOD
local function Ink(fs, colour, size) GK.Ink(fs, colour, GK.TEXT_FONT, size) end

--- One of the game's radio buttons, with a picture and words in ink beside it; the words are part of
--- what you click. Set(text, on).
local function Choice(parent, size, textSize, onClick)
    local b = CreateFrame("CheckButton", nil, parent, "UIRadioButtonTemplate")
    b:SetSize(16, 16)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(size, size)
    b.icon:SetPoint("LEFT", b, "RIGHT", 4, 0)
    b.label = b:CreateFontString(nil, "ARTWORK")
    Ink(b.label, INK, textSize)
    b.label:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
    function b:Set(text, on)
        self.on = on and true or false
        self.label:SetText(text)
        self:SetChecked(self.on)
        self:SetHitRectInsets(0, -(size + 8 + math.ceil(self.label:GetStringWidth() or 40)), 0, 0)
    end
    b:SetScript("OnClick", onClick)
    return b
end

--- The lists' and tags' radio buttons for the draft, and the rest of the sheet placed under the tags.
local function LayoutSheet()
    for i, list in ipairs(ORDER) do sheet.lists[i]:Set(WORD[list], draft.list == list) end
    local tags = GK.KnownTags(draft.list)
    local shown = math.min(#tags, MAX_TAGS)
    for i, b in ipairs(sheet.tags) do
        local tag = i <= shown and tags[i] or nil
        b.tag = tag
        b:SetShown(tag ~= nil)
        if tag then
            b.icon:SetTexture(GK.TagIcon(tag))
            b:Set(GK.TagWords(tag), draft.tag == tag)        -- the tag kept is the English one (b.tag)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", sheet, "TOPLEFT", 30 + ((i - 1) % 2) * TAG_COL,
                -(TAGS_Y + math.floor((i - 1) / 2) * TAG_GAP))
        end
    end
    sheet.noTags:SetShown(shown == 0)
    local y = TAGS_Y + math.max(1, math.ceil(shown / 2)) * TAG_GAP + 4
    sheet.custom:ClearAllPoints()
    sheet.custom:SetPoint("TOPLEFT", 36, -y)
    sheet.noteLabel:Place(y + 34)
    sheet.note:ClearAllPoints()
    sheet.note:SetPoint("TOPLEFT", 36, -(y + 52))
    sheet:SetHeight(y + 150)         -- the note at y + 52, the line under it (two for a refusal), the buttons
end

--- The line under the note: what it takes, or in blood why it couldn't be written - on the sheet, where
--- the eye is, not in chat.
local function SayOnSheet(why)
    Ink(sheet.hint, why and BLOOD or FADED, 10)     -- the font first: the game refuses text before it
    sheet.hint:SetText(why or HINT)
end

local function BuildSheet()
    local f = GK.MakeFrameSheet("GrudgekeeperNoteSheet", SHEET_W, 360, T["Grudgekeeper notes"])
    sheet = f
    f.head = GK.FrameHead(f, SHEET_W)
    f.name, f.info = f.head.name, f.head.info

    GK.SheetSection(f, T["List"], LIST_Y)
    f.lists = {}
    for i, list in ipairs(ORDER) do
        local b = Choice(f, 20, 13, function()
            draft.list, draft.tag = list, nil       -- the tags belong to the list
            LayoutSheet()
        end)
        b.icon:SetTexture(MEDIA .. SEAL[list])
        b:SetPoint("TOPLEFT", 30 + (i - 1) * 98, -(LIST_Y + 20))
        f.lists[i] = b
    end

    GK.SheetSection(f, T["Tag"], TAG_Y)
    f.tags = {}
    for i = 1, MAX_TAGS do
        local b = Choice(f, 14, 12, function(self)
            draft.tag = (draft.tag ~= self.tag) and self.tag or nil     -- a second click lets it go
            f.custom:SetText("")
            LayoutSheet()
        end)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)          -- the icon's own dark border trimmed off
        f.tags[i] = b
    end
    f.noTags = f:CreateFontString(nil, "ARTWORK")
    Ink(f.noTags, FADED, 11)
    f.noTags:SetPoint("TOPLEFT", 30, -(TAGS_Y + 3))
    f.noTags:SetText(T["No ready tags for this list: write your own."])
    f.custom = GK.FrameBox(f, 200, GK.MAX_TAG, T["or write your own tag"])
    f.custom:HookScript("OnTextChanged", function(_, byHand)
        if byHand then
            draft.tag = nil
            LayoutSheet()
        end
    end)

    f.noteLabel = GK.SheetSection(f, T["Note"], 0)
    f.note = GK.FrameBox(f, SHEET_W - 68, 200, T["a few words on what happened"])
    f.hint = f:CreateFontString(nil, "ARTWORK")
    f.hint:SetPoint("TOPLEFT", f.note, "BOTTOMLEFT", -6, -8)
    f.hint:SetWidth(SHEET_W - 60)
    f.hint:SetJustifyH("LEFT")
    SayOnSheet()

    f.save = GK.FrameButton(f, T["Save"], 96, function()
        local tag = strtrim(f.custom:GetText() or "")
        local ok, why = GK.WriteNote(draft.t, draft.list, f.note:GetText(), tag ~= "" and tag or draft.tag)
        if not ok then return SayOnSheet(why or T["The note couldn't be written."]) end
        GK.Sound("IG_QUEST_LIST_OPEN")
        f:Hide()
    end)
    f.save:SetPoint("BOTTOMRIGHT", -20, 16)
    local cancel = GK.FrameButton(f, CANCEL or T["Cancel"], 96, function() f:Hide() end)
    cancel:SetPoint("RIGHT", f.save, "LEFT", -6, 0)
end

--- Open the note sheet for a player: t = { key, c, r, rf, sx, l, unit }, list = "watch" or "kudos"
--- (none chosen when it is anything else: a note alone must never put anyone on Shame by itself).
function GK.OpenNoteSheet(t, list)
    if not (t and t.key) then return end
    if not sheet then BuildSheet() end
    local known = false
    for _, l in ipairs(ORDER) do known = known or l == list end
    draft = { t = t, list = known and list or nil }
    sheet.head:Set(t)
    sheet.custom:SetText("")
    sheet.note:SetText("")
    SayOnSheet()
    LayoutSheet()
    GK.PlaceSheet(sheet)
    sheet:Show()
    sheet:Raise()
end

-- ---------------------------------------------------------------------------
-- The game's right-click menu on a player
-- ---------------------------------------------------------------------------
-- Same hooks as Profile.lua: Menu.ModifyMenu adds our lines after Blizzard's own are built. Not your own portrait's
-- menu (MENU_UNIT_SELF), as there.
local FRIENDLY = { "PLAYER", "PARTY", "RAID_PLAYER", "RAID", "FRIEND", "COMMUNITIES_GUILD_MEMBER", "GUILD" }

--- Who a unit is, if it is a player and not you: the key, or nil. Every read is cheap, and none keeps a
--- table, because the nameplates ask it for everyone in sight.
local function PlayerKey(unit)
    if not UnitExists(unit) then return nil end
    local ok, isPlayer = pcall(UnitIsPlayer, unit)
    if not ok or Secret(isPlayer) or not isPlayer then return nil end
    local key = GK.UnitKey(unit)
    if not key or LIB.IsMyStoredName(key) then return nil end
    return key
end

--- What a unit shows of its player: { key, unit, c, r, rf, sx, l }, each field only if the client lets us.
local function ReadPlayer(unit)
    local key = PlayerKey(unit)
    if not key then return nil end
    local _, class = UnitClass(unit)
    local race, raceFile = UnitRace(unit)
    local sex, level = UnitSex(unit), UnitLevel(unit)
    return {
        key = key, unit = unit,
        c = not Secret(class) and GK.ValidClass(class) or nil,
        r = not Secret(race) and GK.Clean(race, 20) or nil,
        rf = not Secret(raceFile) and raceFile or nil,
        sx = (not Secret(sex) and (sex == 2 or sex == 3)) and sex or nil,
        l = not Secret(level) and GK.ValidLevel(level) or nil,
    }
end
-- the who-picker (Pick.lua) reads the group with them
GK.UnitPlayerKey = PlayerKey
GK.ReadPlayer = ReadPlayer

local function ShowNotes(key)
    GK.ShowCard(function() return GK.NoteCard(key) end, key)       -- on their row of a list, if one has them
end

--- Who a menu is about, learned for the who-picker (Pick.lua): { key, ... }, or nil for a mob, an NPC, a pet,
--- yourself, or a name the client keeps from us.
local function MenuPlayer(ctx)
    if not (GK.db and GK.char and GK.MenuAny()) or type(ctx) ~= "table" then return nil end
    local unit = Text(ctx.unit)
    local t
    if unit then
        t = ReadPlayer(unit)                -- nil for a mob, an NPC, a pet and yourself
    else
        local key = GK.MenuKey(ctx)         -- a name in chat or the roster: always a player
        if key and not LIB.IsMyStoredName(key) then t = { key = key } end
    end
    if t then GK.LearnPerson(t.key, t) end
    return t
end

-- The two lists you keep of the players you meet, each with its tags, are a friendly player's: the words are
-- the ledger's own actions (Put someone on Shame, Give someone kudos). An enemy gets none of them: what is
-- done about an enemy is Track (yours) and a kill order (the guild's), the lines Profile.lua puts on its
-- menu ("jeg tenker bare en KoS for deg selv(tracker) og Hitlist for guilden? og friendly har shame og kudos i
-- guess?", the owner, 2026-11-20); Marked went altogether on 2026-11-22. A note in words is written in the
-- ledger: each list page's action at its top, or Add a note on their notes' card.
local MENU_LIST = { watch = T["Put on Shame"], kudos = T["Give kudos"] }

--- The race a GUID's player is of, as the game says it: true for the other side, false for ours, nil when it can't
--- say - or when the GUID's name isn't the one on the menu (a chat line can name another player than who wrote it).
local function GuidEnemy(guid, key)
    if not (guid and GetPlayerInfoByGUID) then return nil end
    local ok, _, _, _, raceFile, _, name = pcall(GetPlayerInfoByGUID, guid)
    if not ok or Secret(raceFile) or Secret(name) then return nil end
    if type(name) ~= "string" or name == "" or not GK.SameName(GK.KeyOf(name) or "", key) then return nil end
    return GK.EnemyRace(raceFile)
end

--- Is a friendly menu about an enemy after all? The game opens its friendly menu on any name in chat - an enemy who
--- yells, say (ItemRefHandlers.lua) - and an addon's unit frame may open it on any target: "ifølge en kompis så fikk han
--- opp shame og kudos" on an enemy (the owner, 2026-11-30). Their unit says it. Without one, the race the game gives
--- their GUID: the menu's own, else the chat line's sender's (a name in chat comes with its line, not its GUID). Else
--- what we know of them: a fight of ours, or the race we saw. t: { key, rf } as MenuPlayer read it.
local function MenuEnemy(ctx, t)
    local unit = Text(ctx.unit)
    if unit then return GK.Hostile ~= nil and GK.Hostile(unit) == true end
    local enemy = GuidEnemy(Text(ctx.guid), t.key)
    local line = ctx.lineID
    if enemy == nil and type(line) == "number" and not Secret(line) and C_ChatInfo and C_ChatInfo.GetChatLineSenderGUID then
        -- secret in chat lockdown: then we go by what we know
        local ok, guid = pcall(C_ChatInfo.GetChatLineSenderGUID, line)
        if ok and not Secret(guid) then enemy = GuidEnemy(Text(guid), t.key) end
    end
    if enemy ~= nil then return enemy end         -- the game's word on their race decides, either way
    if GK.char and GK.char.foes and GK.char.foes[t.key] then return true end
    local rf = t.rf or (GK.FaceOf and GK.FaceOf(t.key).rf)
    return GK.EnemyRace(rf) == true
end
GK.MenuEnemy = MenuEnemy

local function OnFriendlyNotesMenu(_, root, ctx)
    if not GK.InWorld() then return end       -- no line in an instance: it breaks the game's raid markers (Profile.lua)
    local t = MenuPlayer(ctx)
    if not t then return end
    if MenuEnemy(ctx, t) then return end      -- your own side's lists; an enemy's own menu has Profile.lua's lines
    local key = t.key
    -- each line its own (Settings, Right-click menu, 2026-11-24): Shame, Kudos and their notes
    local shown = {}
    if GK.MenuLine("menuShame") then shown[#shown + 1] = "watch" end
    if GK.MenuLine("menuKudos") then shown[#shown + 1] = "kudos" end
    local notes = GK.MenuLine("menuNotes") and GK.IsNoted(key)
    if #shown == 0 and not notes then return end
    if root.CreateDivider then root:CreateDivider() end
    for _, list in ipairs(shown) do
        local lists = root:CreateButton(MENU_LIST[list])
        for _, tag in ipairs(GK.TAGS[list]) do
            lists:CreateButton(GK.TagText(tag), function() GK.WriteNote(t, list, "", tag) end)
        end
        lists:CreateButton(T["No tag"], function() GK.WriteNote(t, list, "", "") end)
    end
    if notes then root:CreateButton(T["Their notes"], function() ShowNotes(key) end) end
end

--- An enemy's menu: learned for the who-picker, and no line of ours here (Profile.lua has them).
local function OnEnemyNotesMenu(_, _, ctx)
    MenuPlayer(ctx)
end

-- ---------------------------------------------------------------------------
-- The tooltip
-- ---------------------------------------------------------------------------
--- "Shame, 2 notes" - what an enemy's Grudge line gets added. nil for nobody noted.
local function NoteBits(key)
    local s = Summary(key)
    if not s then return nil end
    return WORD[s.primary] .. (s.count > 0 and (", " .. Plural(s.count, "%d note", "%d notes")) or "")
end

--- The line for one list: `Shame  Toxic, Ninja looter - 2 notes`, the list in its colour, every tag the
--- notes for that list gave (newest first) and how many notes were written for it. No list: the player's
--- main one.
function GK.NoteTipLine(key, list)
    local s = key and Summary(key)
    if not s then return nil end
    list = list or s.primary
    if not s.taglist[list] then return nil end
    local bits, tags, count = {}, {}, 0
    for i, tag in ipairs(s.taglist[list]) do tags[i] = GK.TagText(tag, 12) end
    for _, n in ipairs(s.notes) do
        if n.list == list then count = count + 1 end
    end
    if #tags > 0 then bits[#bits + 1] = table.concat(tags, ", ") end
    if count > 0 then bits[#bits + 1] = Plural(count, "%d note", "%d notes") end
    local head = ("|cff%s%s|r"):format(COLOUR[list], WORD[list])
    return #bits > 0 and (head .. "  " .. table.concat(bits, " - ")) or head
end

--- One tooltip line per list the player is on, Shame first. nil for nobody noted.
function GK.NoteTipLines(key)
    local s = key and Summary(key)
    if not s then return nil end
    local out = {}
    for _, list in ipairs(s.on) do out[#out + 1] = GK.NoteTipLine(key, list) end
    return out
end

local tooltipLine = GK.TooltipLine
--- An enemy's line, with the notes on them added.
GK.TooltipLine = function(key, guid)
    local line = tooltipLine(key, guid)
    local bits = key and NoteBits(key)
    if not bits then return line end
    if not line then return "|cffc8281eGrudge|r  " .. bits end
    return line .. "  -  " .. bits
end

local function OnNoteTip(tooltip)
    if tooltip ~= GameTooltip or not (GK.db and GK.db.tooltip) or not GK.InWorld() then return end
    if not tooltip.GetUnit then return end
    local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
    if not ok or type(unit) ~= "string" or Secret(unit) then return end
    if GK.Hostile and GK.Hostile(unit) then return end       -- Social.lua has theirs
    local key = PlayerKey(unit)
    local lines = key and GK.NoteTipLines(key)
    if not lines then return end
    for _, line in ipairs(lines) do tooltip:AddLine(line, 0.85, 0.75, 0.6) end
    tooltip:Show()
end

-- ---------------------------------------------------------------------------
-- Nameplates, players nearby, players joining the group
-- ---------------------------------------------------------------------------
local plates = {}                                  -- nameplate units on screen
local marks = setmetatable({}, { __mode = "k" })   -- plate -> our mark on it (made once per plate)
local marked = {}                                  -- unit -> the plate its mark is on
local nearAt = {}                                  -- [key] = GetTime() of the last warning
local lastGroup = {}                               -- the keys in our group at the last roster update
-- Whether you are in a fight. The medals wait for it to end: "det kan bli annoying med alle medaljene, spesielt om
-- de er på til enhver tid", then "ha det som nå, men ikke vises i dungeons/raids eller i combat" (the owner,
-- 2026-11-22). An instance has no marks at all already (Look: GK.InWorld). The events say it, as InCombatLockdown
-- is not true yet while PLAYER_REGEN_DISABLED is handled.
local fighting = false

local function PlateOf(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    return ok and plate or nil
end

local function Unmark(unit)
    local plate = marked[unit]
    if plate and marks[plate] then marks[plate]:Hide() end
    marked[unit] = nil
end

local MEDAL, MEDAL_GAP = 22, 1
local ROW_PLACE = { { 1 }, { 1, 2 }, { 2, 1, 3 } }   -- left to right; with three, the most given in the middle

--- One medal per tag on the list in a row over the name, and "+N" for the ones past three. f is the row's frame.
local function MedalRow(f, s, list)
    local row, more = GK.MedalRow(s.taglist[list] or {}, s.tagcount[list] or {})
    if #row == 0 then row[1] = false end            -- no tag at all: the plain medal
    f.medals = f.medals or {}
    for i = 1, 3 do
        local tex = f.medals[i]
        if not tex then
            tex = f:CreateTexture(nil, "OVERLAY")
            tex:SetSize(MEDAL, MEDAL)
            f.medals[i] = tex
        end
        local which = ROW_PLACE[#row][i]
        if which then
            tex:ClearAllPoints()
            tex:SetPoint("LEFT", f, "LEFT", (i - 1) * (MEDAL + MEDAL_GAP), 0)
            tex:SetTexture(GK.Medal(list, row[which] or nil))
            tex:Show()
        else
            tex:Hide()
        end
    end
    f:SetSize(#row * MEDAL + (#row - 1) * MEDAL_GAP, MEDAL)
    if not f.more then
        f.more = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        f.more:SetPoint("LEFT", f, "RIGHT", 2, 0)
    end
    f.more:SetText(more > 0 and ("+" .. more) or "")
    f.more:SetShown(more > 0)
end

--- The game's raid icon where the medals would sit: in name-only plates it is 10 over the name, at any other
--- it is left of the health bar (Blizzard_NamePlateUnitFrame.lua:851, build 71037). Its frame says both, shown and
--- showOnlyName, set by plain Show and Hide (Blizzard_NamePlateRaidTarget.lua). GetRaidTargetIndex can't be asked:
--- its returns are secret.
local function IconOverName(icon)
    if type(icon) ~= "table" or not icon.IsShown then return false end
    local shown, nameOnly = icon:IsShown(), icon.showOnlyName
    if Secret(shown) or Secret(nameOnly) then return false end
    return (shown and nameOnly == true) and true or false
end

--- A row of medals over the name for each list the player is on, in the kill order seal's own place: a
--- player with an open order gets no note mark, so the two never meet. Kudos sits on the name, Shame above it
--- (dakristia, #8), and over the game's raid icon where that is over the name. quiet: in a fight or under
--- Tracked's eye, Kudos' row goes and Shame's stays - it is a warning (2026-11-22).
local function Mark(unit, s, quiet)
    Unmark(unit)
    local plate = PlateOf(unit)
    if not plate then return end
    local f = marks[plate]
    if not f then
        f = CreateFrame("Frame", nil, plate)
        f:EnableMouse(false)
        f.rows = {}
        marks[plate] = f
    end
    -- the plate's frame is reused for whoever comes up next, so place it every time
    f:ClearAllPoints()
    -- Blizzard's friendly plate is tall with the name low in it, so its top floats far above the
    -- name; sit on the name when it shows. Plate addons (ElvUI, Ellesmere) hide it and keep the plate tight.
    local frame = plate.UnitFrame
    local name, icon = frame and frame.name, frame and frame.RaidTargetFrame
    local named = name and name:IsVisible()
    if not Secret(named) and named then
        f:SetPoint("BOTTOM", IconOverName(icon) and icon or name, "TOP", 0, 2)
    else
        f:SetPoint("BOTTOM", plate, "TOP", 0, 2)
    end
    f:SetSize(1, 1)
    local level = (plate:GetFrameLevel() or 1) + 20
    f:SetFrameLevel(level)
    local below                                      -- the row under this one
    for i = #ORDER, 1, -1 do
        local list = ORDER[i]
        local row = f.rows[list]
        if not row then
            row = CreateFrame("Frame", nil, f)
            row:EnableMouse(false)
            f.rows[list] = row
        end
        if OnList(s, list) and not (quiet and list == "kudos") then
            row:ClearAllPoints()
            if below then
                row:SetPoint("BOTTOM", below, "TOP", 0, 2)
            else
                row:SetPoint("BOTTOM", f, "BOTTOM", 0, 0)
            end
            MedalRow(row, s, list)
            row:SetFrameLevel(level)
            row:Show()
            below = row
        else
            row:Hide()
        end
    end
    f:Show()
    marked[unit] = plate
end

local function PruneNear(now)
    for key, at in pairs(nearAt) do
        if now - at > NEAR_GAP then nearAt[key] = nil end
    end
end

--- A noted player is in sight: Shame says one line, told its row's way (GK.WarnAs: on screen, a chat line, or
--- not at all). Never twice within NEAR_GAP, and Kudos is never announced. (Marked warned too, until it went
--- on 2026-11-22.)
local function Nearby(key, s)
    if #s.lists.watch == 0 or GK.WarnStyle("watchNearby") == "off" then return end
    local now = GetTime()
    if nearAt[key] and now - nearAt[key] < NEAR_GAP then return end
    PruneNear(now)
    nearAt[key] = now
    local tag = s.tags.watch
    GK.WarnAs("watchNearby", tag and T["%s from your Shame list is near [%s]"]:format(GK.Show(key), GK.TagText(tag))
        or T["%s from your Shame list is near"]:format(GK.Show(key)), false)
end

--- Look at a unit (a nameplate, the target, the mouse): learn a noted player's face, mark their plate,
--- warn if asked. Runs for everyone in sight, so a stranger costs a few reads and a cache hit.
local function Look(unit)
    if not (GK.char and GK.db and GK.InWorld()) then return end
    local key = PlayerKey(unit)
    local s = key and Summary(key)
    if not s then
        if plates[unit] then Unmark(unit) end
        return
    end
    GK.LearnPerson(key, ReadPlayer(unit))
    local guid = UnitGUID(unit)
    local order = GK.OrderOn(key, (not Secret(guid) and type(guid) == "string") and guid or nil)
    if plates[unit] then
        -- Kudos' medals go in a fight and under Tracked's eye; Shame's stay, a warning (2026-11-22)
        local quiet = (fighting or (GK.EyeOn and GK.EyeOn(unit))) and true or false
        if order or not GK.db.plateNotes or (quiet and not OnList(s, "watch")) then
            Unmark(unit)
        else
            Mark(unit, s, quiet)
        end
    end
    if not order then Nearby(key, s) end
end

-- The plates on screen looked at again when the notes change, a fight begins or ends, or the raid icons move:
-- a mark appears, or goes, at once.
local function RefreshPlates()
    for unit in pairs(plates) do Look(unit) end
end

--- The sound for a Shame player joining: the one picked in the settings, the horn when that one can't be
--- played (a warning must never go silent because a file went missing), nothing for None.
local function ShameSound()
    local key = GK.ShameSoundKey()
    if GK.db.warnSounds == false or key == "off" then return end
    if not GK.PlayChoice(key) then GK.PlayChoice("kit:PVP_THROUGH_QUEUE") end
end

--- Who joined the group since the last update: Shame warns, Kudos says one friendly line.
function GK.CheckNotesGroup()
    if not (GK.db and GK.char) then return end
    -- a battleground's raid is nobody's group to warn about (GK.InBattleground). lastGroup stays as it was,
    -- so the party you came in with is not new again when you are out.
    if GK.InBattleground() then return end
    local current, shamed = {}, false
    local function Add(unit)
        local key = PlayerKey(unit)
        if not key then return end
        current[key] = true
        if lastGroup[key] then return end
        local s = Summary(key)
        if not s then return end
        GK.LearnPerson(key, ReadPlayer(unit))
        local name = GK.Show(key)
        local shame, kudos = s.tags.watch, s.tags.kudos
        if #s.lists.watch > 0 and GK.WarnAs("watchGroup", shame
            and T["Shame list: %s joined your group [%s]"]:format(name, GK.TagText(shame))
            or T["Shame list: %s joined your group"]:format(name), true, true) then
            shamed = true
        end
        if #s.lists.kudos > 0 then
            GK.WarnAs("kudosGroup", "|cff4dff66Kudos:|r " .. (kudos and T["%s joined your group [%s]"]:format(name,
                GK.TagText(kudos)) or T["%s joined your group"]:format(name)), false)
        end
    end
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do Add("raid" .. i) end
    else
        for i = 1, 4 do Add("party" .. i) end
    end
    lastGroup = current
    -- one sound however many of them joined at once
    if shamed then ShameSound() end
end

-- (Guild Grudge's raid-warning alert style was left out of the merge, 2026-11-05: Grudgekeeper's warnings
-- are the letter's red glow and chime - letters, never popups.)

-- ---------------------------------------------------------------------------
-- After the import: tell the guild what is now mine
-- ---------------------------------------------------------------------------
local importGuildGrudge = GK.ImportGuildGrudge
--- The import makes records of mine that the guild has not heard (my notes from Guild Grudge), so they go out.
GK.ImportGuildGrudge = function(force)
    local counts, why = importGuildGrudge(force)
    if counts then GK.NotesBroadcast() end
    return counts, why
end

-- ---------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------
-- The notes' settings - the warnings for Shame and Kudos, and the sound a Shame player joining plays -
-- are a chapter of the settings' own pages (Options.lua, GK.SettingsChapters).

-- ---------------------------------------------------------------------------
-- Slash commands
-- ---------------------------------------------------------------------------
-- the commands and their words (shame, kudos, none) are typed as they are in every language; the rest is asked
local USAGE = {
    note = T["Usage: /grudge note [first surname] <text> - with no name, a note on your target."],
    watch = T["Usage: /grudge shame <first> <surname> [text] - or just a note, for your target."],
    kudos = T["Usage: /grudge kudos <first> <surname> [text] - or just a note, for your target."],
    move = T["Usage: /grudge move <first> <surname> shame|kudos|none - or without a name, your target."],
}
local MOVES = { watch = "watch", shame = "watch", kudos = "kudos", none = false, off = false, remove = false }

local function Words(s)
    local words = {}
    for w in s:gmatch("%S+") do words[#words + 1] = w end
    return words
end

--- The line without its first n words.
local function After(s, n)
    for _ = 1, n do s = s:gsub("^%s*%S+", "", 1) end
    return strtrim(s)
end

--- What a notes command asks for. cmd is note, watch, kudos or move; rest is the line after it;
--- target is the key of the player you have targeted (or nil); known(key) says whether we keep anything on
--- that name already. Forever names are two words, "First Surname". Returns { key, text, list, clear } or
--- nil and the usage line.
function GK.ParseNotesCommand(cmd, rest, target, known)
    if cmd == "shame" then cmd = "watch" end    -- /grudge shame is what the player sees, watch still works
    rest = strtrim(rest or "")
    local w = Words(rest)
    local function Named() return GK.KeyOf(w[1] .. " " .. w[2]) end
    if cmd == "note" then
        if #w == 0 then return nil, USAGE.note end
        -- the first two words are a name only when it is a name we know: "he stole my loot" is a note
        if #w >= 2 and known(Named()) then
            local text = After(rest, 2)
            if text == "" then return nil, USAGE.note end
            return { key = Named(), text = text }
        end
        if target then return { key = target, text = rest } end
        if #w >= 3 then return { key = Named(), text = After(rest, 2) } end
        return nil, USAGE.note
    elseif cmd == "watch" or cmd == "kudos" then
        if #w >= 2 then return { key = Named(), text = After(rest, 2), list = cmd } end
        if target then return { key = target, text = rest, list = cmd } end
        return nil, USAGE[cmd]
    elseif cmd == "move" then
        local to = #w > 0 and MOVES[w[#w]:lower()]
        if to == nil or #w == 0 then return nil, USAGE.move end
        if #w == 3 then return { key = Named(), list = to or nil, clear = to == false } end
        if #w == 1 and target then return { key = target, list = to or nil, clear = to == false } end
        return nil, USAGE.move
    end
    return nil, nil
end

local function Say(text) print(GK.TAG .. ": " .. text) end

local function KnownName(key)
    return key ~= nil and (GK.IsNoted(key) or (LIB.roster and LIB.roster[key] ~= nil))
end

--- Run one of our subcommands. true when cmd was one of ours.
function GK.RunNotesCommand(cmd, rest)
    if cmd == "shame" then cmd = "watch" end
    if cmd == "notes" then
        GK.OpenNotes("watch")               -- Shame: Marked, which it opened, went on 2026-11-22
        return true
    elseif (cmd == "watch" or cmd == "kudos") and strtrim(rest or "") == "" then
        GK.OpenNotes(cmd)                   -- with a name they keep adding (below)
        return true
    elseif cmd == "import" then
        local counts, why = GK.ImportGuildGrudge(strtrim(rest or ""):lower() == "force")
        if not counts then
            Say(why == "done" and T["Guild Grudge's notes are taken over already - /grudge import force does it again."]
                or why == "nothing to import" and T["Guild Grudge has nothing saved here - is it enabled?"]
                or T["Not ready yet - try again in a moment."])
        end
        return true
    end
    local t = ReadPlayer("target")
    local r, usage = GK.ParseNotesCommand(cmd, rest, t and t.key, KnownName)
    if not r then
        if usage then Say(usage) end
        return usage ~= nil
    end
    local info = (t and t.key == r.key) and t or { key = r.key }
    local name = GK.Show(r.key)
    if cmd == "move" then
        if GK.SetMark(r.key, r.list) then
            Say(r.list and T["%s is on your %s list."]:format(name, WORD[r.list]) or T["%s is off your lists."]:format(name))
        else
            Say(T["That didn't work."])
        end
    else
        local ok, why = GK.WriteNote(info, r.list, r.text, nil)
        Say(ok and T["Written down on %s."]:format(name) or why)
    end
    return true
end

-- Ours under /grudge; anything else is Core.lua's, whose help names /grudge notes. Our own six lines of help went on
-- 2026-12-10, with its: "trim ned hvor mye vi sender i chat om man skriver feil command?" (the owner). They came
-- after anything Core didn't list as its own, so /grudge news opened the patch notes and printed them too.
local OURS = { note = true, watch = true, shame = true, kudos = true, move = true, notes = true, import = true }

local coreSlash = SlashCmdList.GRUDGEKEEPER
SlashCmdList.GRUDGEKEEPER = function(msg)
    local cmd, rest = strtrim(msg or ""):match("^(%S+)%s*(.*)$")
    cmd = cmd and cmd:lower()
    if cmd and OURS[cmd] then
        GK.RunNotesCommand(cmd, rest)
        return
    end
    coreSlash(msg)
end

-- ---------------------------------------------------------------------------
-- Startup
-- ---------------------------------------------------------------------------
-- Core.lua loads first, so its own login handler has made GK.db and GK.char by the time this runs.
LIB.On("PLAYER_LOGIN", function()
    if not (GK.db and GK.char) then return end
    -- /gg, for Guild Grudge's players; never when Guild Grudge is there to answer to it
    if not (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("GuildGrudge")) then
        SLASH_GRUDGEKEEPERGG1 = "/gg"
        SlashCmdList.GRUDGEKEEPERGG = function(msg) SlashCmdList.GRUDGEKEEPER(msg) end
    end
    if Menu and Menu.ModifyMenu then
        -- pcall: a menu tag this client doesn't have must not stop the others
        pcall(Menu.ModifyMenu, "MENU_UNIT_ENEMY_PLAYER", OnEnemyNotesMenu)
        for _, which in ipairs(FRIENDLY) do pcall(Menu.ModifyMenu, "MENU_UNIT_" .. which, OnFriendlyNotesMenu) end
    end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnNoteTip)
    end
    LIB.On("NAME_PLATE_UNIT_ADDED", function(unit)
        if type(unit) ~= "string" then return end
        plates[unit] = true
        Look(unit)
    end)
    LIB.On("NAME_PLATE_UNIT_REMOVED", function(unit)
        if type(unit) ~= "string" then return end
        plates[unit] = nil
        Unmark(unit)
    end)
    LIB.On("PLAYER_TARGET_CHANGED", function() Look("target") end)
    LIB.On("UPDATE_MOUSEOVER_UNIT", function() Look("mouseover") end)
    LIB.On("GROUP_ROSTER_UPDATE", GK.CheckNotesGroup)
    LIB.Listen("GRUDGEKEEPER_CHANGED", RefreshPlates)
    fighting = InCombatLockdown() and true or false  -- a /reload can land in a fight
    local function Fight(on)
        fighting = on
        if GK.db.plateNotes and next(plates) then RefreshPlates() end
    end
    LIB.On("PLAYER_REGEN_DISABLED", function() Fight(true) end)
    LIB.On("PLAYER_REGEN_ENABLED", function() Fight(false) end)
    -- a frame later, as the game's own plate hears the same event and only then shows its icon
    LIB.On("RAID_TARGET_UPDATE", function()
        if next(marked) then LIB.Debounce("GrudgekeeperRaidIcon", 0, RefreshPlates) end
    end)
end)
