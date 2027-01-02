-- Grudgekeeper - its settings: a page of the ledger, two pages wide (Window.lua), with the ledger's tabs
-- under it to go back by. Dark, as the game's own options are, whatever the skin, and every control one of
-- the game's: dropdowns, checkboxes and red buttons. "det er cramped, vanskelig å forstå, spesielt lyder og
-- notifications. la oss bruke mer wow knapper og dropdowns og slikt, kanskje det ikke skal være
-- parchment/classic bakgrunn" (the owner, 2026-11-22), who picked the dark one of three drawn with the client's own art.
-- Since 2026-12-26 (#129) nine pages for what was twelve, in three groups: what you are told (Notifications), what
-- others see of you (Sharing) and what we add to the game's screens (Interface). "gjøre layouten bedre, mer
-- oversiktig, og profesjonell" (the owner, 2026-12-24), who picked A of two drawn (art/mockups/settings3): a page at a
-- time with no scrolling. Each group of settings is a box with its name over it, every control stands along the same
-- right edge, and gold is for names alone: a setting's words are light and its help grey.
-- A thing and its sound stand on one row: Sounds was a page of its own, with the same events over again.
-- Yours, a guildie's and the warnings are a page each. Nothing gives a surprise away: no Test, no page of a
-- spree's steps, no voice line to hear ahead - "test for alle sammen er ikke gøy. ødelegger surprisen. og for
-- de vanlige sprees la oss bare ha sound on/off" (the owner, at the first look in game, 2026-11-22).
-- Only a warning has a sound to pick: "synes ikke folk skal kunne velge lyder på notifications hvor vi har splash
-- og sånn. bare på typ.. når du ser noen du har på kill list osv? vi har jo allerede lagd lyder for det andre"
-- (the owner, 2026-11-22). What is a splash or a toast has a box, on or off.
-- A guildie's is a toast or nothing, so there it is a box as well, and no page has a preset: "splash bør være bare
-- for deg, og toast bør være for guildies. burde ikke kunne velge det egentlig? pointless? ... og presets.. fjerne
-- eller?" (the owner, 2026-11-22). Each of the three pages has its own Play sounds, and off it locks and greys
-- what is under it.
-- Nothing here says where a splash or a toast stands: each is moved on its own (Arrange on screen) -
-- "'by the letter icon' blir jo ikke riktig siden de kan flyttes på" (the owner, 2026-11-22).
-- Ours opens in a fight, closes itself while things are moved on screen, and needs no scrolling: a
-- chapter is a page. The game's Options -> AddOns -> Grudgekeeper keeps one button, which opens this.
-- Grudgekeeper is not one of the YippYapp addons (the user, 2026-11-03): no YippYapp page or footer.
-- Quick setup is the first page (2026-11-24): What I see sets the rows of Mine, Guildies and Warnings at once and is
-- Custom when they match none (GK.SEE, Core.lua), and What I share is what Mode was. The presets of 2026-11-20 were
-- the ledger's ink tabs over a page, and players took them for tabs to other things ("folk skjønte ikke at det var
-- presets og trudde det bare var tabs for forskjellige ting", the owner): these are the game's dropdowns, and each says
-- what its choice does, under it and under the mouse. The lines below each open the page they are about.
-- Two layers: GK.SettingsChapters() is what there is to set, as data (what the tests read); the rest
-- draws it.
local ADDON, GK = ...
local LIB = GK.Lib or LibStub("LibForever-1.0")      -- names by themselves (Core.lua, GK.Lib)

-- ---------------------------------------------------------------------------
-- What a dropdown offers: { value, the menu's words, the dropdown's own words where those are shorter }
-- ---------------------------------------------------------------------------
local STYLES = { { "splash", "Splash: big", "Splash" }, { "toast", "Toast: small", "Toast" }, { "off", "Off" } }
local WARN_WAYS = { { "screen", "On screen" }, { "chat", "Chat line" }, { "off", "Off" } }
-- What I share (Quick setup and its own page), Mode's three until 2026-11-24, by what each does. The values stay.
local MODES = { { "normal", "Everything" }, { "streamer", "Everything but my location" }, { "private", "Nothing" } }
local SHARE_SAYS = { normal = "Your score, lists and location, and targets you spot.",
    streamer = "Your score and lists, but never your location.",
    private = "Only what kill orders need. No score, lists or location." }
-- A guildie's rows by what Quick setup calls them, when one alone is on (Counted)
local GUILD_WORDS = { spreeGuild = "kill sprees", rankGuild = "new titles", orderDone = "completed kill orders",
    revengeGuild = "revenges", spreeEndedGuild = "sprees ended", spreeTormentorGuild = "tormentors put down" }
local WHEN = { { "always", "Always" }, { "noCombat", "Not in combat" },
    { "noCombatInInstance", "Not in combat in a dungeon or raid", "Not in combat in dungeons" },
    { "noInstance", "Never in a dungeon or raid", "Not in dungeons" } }
-- How long an announcement shows: the seconds a toast does, and a splash half of them (Announce.lua).
-- Beyond these it is a setting nobody needs ("legg settings så folk kan sette lengde selv", the owner,
-- 2026-11-14).
local TIMES = { { 3, "3 seconds (splash 1.5)", "3 seconds" }, { 5, "5 seconds (splash 2.5)", "5 seconds" },
    { 7, "7 seconds (splash 3.5)", "7 seconds" }, { 10, "10 seconds (splash 5)", "10 seconds" },
    { 15, "15 seconds (splash 7.5)", "15 seconds" } }
-- A guildie's sprees, from how many kills in a row (the tiers' own counts and never their names; "round": only
-- 25, 50 and 100), and a guildie's titles, from which title (the points it stands at). How it shows is a dropdown of
-- its own: one menu set both until 2026-11-22.
local SPREES_FROM = { { 3, "3 kills and up" }, { 5, "5 kills and up" }, { 7, "7 kills and up" },
    { 10, "10 kills and up" }, { 15, "15 kills and up" }, { "round", "Only 25, 50 and 100" } }
local TITLES_FROM = { { 0, "Every title" }, { 100, "Slayer and up" }, { 450, "Avenger and up" },
    { 900, "Nemesis and up" } }
local SKINS = { { "parchment", "Parchment" }, { "classic", "Classic" } }
local WINDOW_SIZES = {}                              -- 80% to 150%, as Core.lua's GK.WINDOW_SIZES
for i, pct in ipairs(GK.WINDOW_SIZES) do WINDOW_SIZES[i] = { pct, pct .. "%" } end
local PLAY_ICON = "common-dropdown-icon-play"

-- ---------------------------------------------------------------------------
-- What there is to set
-- ---------------------------------------------------------------------------
-- Every control has key, get and set, and standard where what it starts at is not GK.db's own default of that key
-- (GK.ResetSettings).
--- A setting that is on or off, kept in GK.db[key]. child: it belongs under the row above. after(on):
--- what else has to happen when it changes.
local function Check(key, label, help, child, after)
    return { kind = "check", key = key, label = label, help = help, child = child,
        get = function() return GK.db[key] and true or false end,
        set = function(on)
            GK.db[key] = on and true or false
            if after then after(on) end
            GK.Changed()
        end }
end

--- A play button at the right of a menu's row. It plays, picks nothing and leaves the menu open: the game's
--- radio row closes its menu at every pick (Blizzard_Menu, MenuTemplates.CreateRadio has no response of its own),
--- so "man ikke må åpne og lukke dropdown hver gang" (the owner, 2026-11-22) needs a button of its own.
local function AddPlay(radio, play)
    if not (radio and radio.AddInitializer and MenuTemplates and MenuTemplates.AttachBasicButton) then return end
    radio:AddInitializer(function(row)
        -- the picture is the row's and the click a clear button's over it: the row's own click never hears it
        local icon = row:AttachTexture()
        icon:SetAtlas(PLAY_ICON)
        icon:SetSize(16, 16)
        icon:SetPoint("RIGHT", -3, 0)
        icon:SetAlpha(0.75)
        local button = MenuTemplates.AttachBasicButton(row, 24, 20)
        button:SetPoint("RIGHT")
        button:SetScript("OnEnter", function() icon:SetAlpha(1) end)
        button:SetScript("OnLeave", function() icon:SetAlpha(0.75) end)
        button:SetScript("OnClick", play)
        -- the row's size is said here: measured from its parts, the button would stand on the last letters
        return math.ceil(row.leftTexture1:GetWidth() + row.fontString:GetWidth()) + 38, 20
    end)
end

--- One value from a few: what a dropdown is. options is the list, or a function that makes it.
local function Cell(key, options, get, set)
    local cell = { key = key, get = get or function() return GK.db[key] end }
    cell.set = set or function(value)
        GK.db[key] = value
        GK.Changed()
    end
    function cell.choices()
        if type(options) == "function" then return options() end
        return options
    end
    function cell.text()
        local value = cell.get()
        for _, o in ipairs(cell.choices()) do
            if o[1] == value then return o[3] or o[2] end
        end
        return cell.missing or (value == nil and "" or tostring(value))
    end
    function cell.fill(root, done)
        local list = cell.choices()
        if cell.scroll and root.SetScrollMode then root:SetScrollMode(420) end
        local into, group = root, nil
        for _, o in ipairs(list) do
            local value = o[1]
            -- a sound's menu: a title over each kind, and the other addons' in a menu of their own at the end
            if o.group and o.group ~= group then
                group, into = o.group, root
                if o.sub and root.CreateButton then
                    into = root:CreateButton(group)
                    if into.SetScrollMode then into:SetScrollMode(420) end
                elseif root.CreateTitle then
                    root:CreateTitle(group)
                end
            end
            local radio = into:CreateRadio(o[2], function() return cell.get() == value end, function()
                cell.set(value)
                if cell.picked then cell.picked(value) end
                if done then done() end
            end)
            if cell.preview and value ~= "off" then AddPlay(radio, function() cell.preview(value) end) end
            -- what a choice does, under the mouse (What I see's): the game's menu has one line a row
            if o.tip and radio and radio.SetTooltip then
                radio:SetTooltip(function(tooltip)
                    tooltip:SetText(o[2])
                    tooltip:AddLine(o.tip, 1, 1, 1, true)
                end)
            end
        end
    end
    return cell
end

--- A warning's sound to pick, kept in GK.db[setting]. Each has a play button in the menu; picking one keeps it and
--- plays it as well.
local function SoundCell(key, setting, get)
    local cell = Cell(key, function() return GK.SoundChoices() end, get or function() return GK.db[setting] end,
        function(value)
            GK.db[setting] = value
            GK.Changed()
        end)
    cell.standard = function() return GK.Default(setting) end
    cell.scroll = true
    cell.missing = "Missing sound"       -- one picked that is gone (a pack taken away): the default plays
    function cell.picked(value) GK.PreviewSound(value) end
    function cell.preview(value) GK.PreviewSound(value) end
    function cell.enabled() return GK.db.warnSounds ~= false end
    cell.lockedWords = "None"            -- Play sounds off: grey and None, the pick kept for when it is on again
    return cell
end

-- ---------------------------------------------------------------------------
-- Where things stand on a page, in points: PAGE_W across, and every control ends at EDGE
-- ---------------------------------------------------------------------------
local PAGE_W, EDGE = 566, 555
local TICK_W = 26                         -- a checkbox as these pages draw it
-- What stands on a row after its label: a dropdown w wide, or a box, ending at right (EDGE when not given).
local function Drop(w, cell, right) return { kind = "drop", x = (right or EDGE) - w, w = w, cell = cell } end
local function Tick(check, right) return { kind = "tick", x = (right or EDGE) - TICK_W, w = TICK_W, check = check } end
-- The columns of the three pages with more than one control on a row: where each ends.
local MINE_HOW = 499                      -- Mine: Show as, left of its sound's box
local GUILD_TOAST, GUILD_FROM = 499, 443  -- Guildies: the toast's box, left of its sound's, and Only from left of both
local WARN_SOUND_W, WARN_WAY = 154, 393   -- Warnings: a sound's menu at the edge, and Show as left of it
local WARN_WAY_W = 102

--- A box's name, over it, and the words over its columns: { text, the x it begins at } or { text, right = where it ends }.
local function Section(label, ...) return { kind = "head", label = label, cols = { ... } } end
--- A label and what it is set to, and a click opens the page it is set on. value() gives the words, and true after
--- them for a no (grey). With no page it only says how things stand.
local function Link(label, value, open) return { kind = "link", label = label, value = value, open = open } end
--- Words of the page's own under the boxes, in grey: one line, or two.
local function Note(text, lines) return { kind = "note", text = text, lines = lines or 1 } end
--- Two settings on or off side by side, each saying what it is under the mouse: the right-click menu's, an enemy's and
--- a friend's.
local function Pair(left, right) return { kind = "pair", left = left, right = right } end
--- The words over a Pair's two columns.
local function Heads(left, right) return { kind = "heads", left = left, right = right } end
local function Line(label, part, help) return { kind = "line", label = label, help = help, parts = { part } } end

--- A moment's sound box: locked, unticked and grey while its page's Play sounds is off, or while it doesn't show.
local function SoundBox(label, key, master, shownBy)
    local check = Check(key, "")         -- the column says Sound: the box needs no words beside it
    check.name = label .. ": sound"
    function check.enabled() return GK.db[master] ~= false and GK.db[shownBy] ~= "off" end
    function check.why()
        if GK.db[master] == false then return "Locked while Play sounds is off." end
        return "No sound while this is set to Off."
    end
    return check
end

--- A row of Mine: splash, toast or off, and its sound.
local function MineMoment(label, setting, sound)
    return { kind = "line", label = label, parts = { Drop(108, Cell(setting, STYLES), MINE_HOW),
        Tick(SoundBox(label, sound, "mineSounds", setting)) } }
end

--- What I share (Core.lua, GK.Mode), Mode until 2026-11-24: on Quick setup and on its own page, one setting. It decides
--- what goes out and nothing else: what you see is the rows' (SeeRow).
local function ShareRow()
    local cell = Cell("mode", MODES, function() return GK.Mode() end, function(value)
        local was = GK.Mode()
        GK.db.mode = value
        if was == "private" and value ~= "private" then GK.SendBoard() end     -- sharing again: the guild hears it
        GK.NotesSettle()                                  -- and Shame and Kudos: taken off the guild's, or sent again
        if GK.PublicChanged then GK.PublicChanged() end   -- Nothing keeps us off the public board too (rule 1.3)
        GK.Changed()
    end)
    local row = Line("Share with others", Drop(206, cell), function() return SHARE_SAYS[GK.Mode()] end)
    row.find = "what i share"             -- a search for the box's name finds it
    return row
end

--- What I see (Core.lua, GK.SEE): the rows of Mine, Guildies and Warnings at once, Custom when they match none.
--- Each choice says what it does under the mouse.
local function SeeRow()
    local list = {}
    for i, c in ipairs(GK.SEE) do list[i] = { c.id, c.name, tip = c.says } end
    local cell = Cell("see", list, function() return GK.SeeChoice() end, function(id)
        GK.SetSee(id)
        GK.Changed()
    end)
    cell.missing, cell.standard = "Custom", "standard"
    local row = Line("Show on screen", Drop(160, cell), function()
        local id = GK.SeeChoice()
        for _, c in ipairs(GK.SEE) do
            if c.id == id then return c.says end
        end
        return "You've changed some settings yourself."
    end)
    row.find = "what i see"
    return row
end

--- How many of a page's rows show: all, none, "Only" the one, or "n of N". True after the words for none.
local function Counted(keys, on, all, none, words)
    local shown, last = 0, nil
    for _, key in ipairs(keys) do
        if on(key) then shown, last = shown + 1, key end
    end
    if shown == 0 then return none, true end
    if shown == #keys then return all end
    if shown == 1 and words and words[last] then return "Only " .. words[last] end
    return ("%d of %d"):format(shown, #keys)
end

local function Shown(key) return GK.db[key] ~= "off" end
local function Warned(key) return GK.WarnStyle(key) ~= "off" end
local function Yes(on) return on and "Yes" or "No", not on end

--- The public board as it stands (Public.lua, GK.PublicStatus), grey while it is not on.
local function BoardSays()
    if GK.db.publicBoard ~= true or not GK.PublicStatus then return "Off", true end
    if GK.Mode() == "private" then return "Off while What I share is set to Nothing", true end
    local st = GK.PublicStatus()
    if st.off then return "Paused: the other faction is on the channel", true end
    if st.gaveUp then return "Paused: the chat channel is locked", true end
    return st.joined and "On" or "Connecting", false
end

--- The players Hide put off the public board (rule 5.5; the design's "Hidden players: the list Hide this player
--- fills, with Unhide"): how many, and a button to the window that lists them, where one is added or shown again
--- (PublicBoard.lua). Shown with the board off too: they stay hidden, and Unhide is how they come back.
-- The list stood on this page, five a page, until the beta's warning needed the room: "gjør listen til et nytt vindu.
-- en knapp som er "manage hidden players" elns som åpner et lite vindu med liste som man kan legge til og fjerne folk
-- fra listen" (the owner, 2026-12-03).
local function HiddenRow()
    return { kind = "hidden", label = "Hidden players", button = "Manage",
        -- in plain words, and no "None": "hva betyr hidden players none?" (the owner, 2026-12-01)
        help = "You don't see their public orders or their score.",
        empty = "Nobody hidden. Hide a player here, or from their card.",
        list = function() return GK.PublicHiddenList and GK.PublicHiddenList() or {} end,
        open = function() if GK.OpenHiddenPlayers then GK.OpenHiddenPlayers() end end }
end

--- The public board's rules (PublicBoard.lua, GK.OpenPublicRules): what you can post, add gold to and claim, so a
--- refused post has its why ("info så de kan vite hvorfor de ikke kan legge ut en order", the owner, 2026-12-05). Drawn as
--- the hidden players' row is, with no count.
local function RulesRow()
    return { kind = "button", label = "Rules", button = "Read the rules",
        help = "Who you can post on, the limits, and how paying works.",
        open = function() if GK.OpenPublicRules then GK.OpenPublicRules() end end }
end

--- The Public board page's warning, at its top: it is a beta, and what that can cost ("vi må være tydelige på at det er
--- beta og at det kommer til å være problemer osv.", the owner, 2026-12-03; mockup A, the box, picked the same day).
local function BetaBox()
    return { kind = "beta", tag = "BETA", label = "Expect problems",
        text = "Only a few players have tried it so far. Orders, claims and scores can go missing, the rules will "
            .. "change, and the board may be reset. Tell us what goes wrong on CurseForge." }
end

--- A setting that sharing Nothing turns off: unticked, grey and kept for when it is on again.
local function Shared(check)
    function check.enabled() return GK.Mode() ~= "private" end
    function check.why() return "Locked while What I share is set to Nothing." end
    return check
end

--- A kind of letter, under the switch for them all: locked with it.
local function Letter(check)
    function check.enabled() return GK.db.anyLetters ~= false end
    function check.why() return "Turn on Letters first." end
    return check
end

--- A row of Guildies: a toast or nothing, its sound, and for sprees and titles from how many.
local function GuildMoment(label, setting, sound, from)
    local toast = { kind = "check", key = setting, label = "",
        standard = function() return GK.Default(setting) ~= "off" end,
        get = function() return GK.db[setting] ~= "off" end,
        set = function(on)
            GK.db[setting] = on and "toast" or "off"
            GK.Changed()
        end }
    local parts = { Tick(toast, GUILD_TOAST), Tick(SoundBox(label, sound, "guildSounds", setting)) }
    if from then table.insert(parts, 1, Drop(170, from, GUILD_FROM)) end
    return { kind = "line", label = label, parts = parts }
end

--- A page's own Play sounds: off, it locks the sounds under it.
local function PlaySounds(key, tip)
    local check = Check(key, "Play sounds")
    check.tip = tip
    return check
end

--- A row of Warnings: how it is told, and its sound where it has one to pick.
local function WarnRow(setting, label, sound, help, tag)
    local cell = Cell(setting, WARN_WAYS, function() return GK.WarnStyle(setting) end)
    cell.standard = function() return GK.Default(setting) or "off" end
    local parts = { Drop(WARN_WAY_W, cell, WARN_WAY) }
    if sound then parts[2] = Drop(WARN_SOUND_W, sound) end
    return { kind = "line", label = label, help = help, tag = tag, parts = parts }
end

--- A warning about the public board: locked, grey and Off while the board is off. Its target near (rule 7.5, with the
--- guild row's sound) stood on the board's own page until every warning was on one (#129). Its target seen (rule 7.6) is
--- on your own public order, or on one you added gold to, seen by a player on your side: a line on screen and no sound,
--- as they are not near you.
local function PublicWarnRow(setting, label, help)
    local row = WarnRow(setting, label, nil, help)
    local cell = row.parts[1].cell
    function cell.enabled() return GK.db.publicBoard == true end
    cell.lockedWords = "Off"
    row.enabled = cell.enabled
    function row.why() return "Turn on Public board first." end
    return row
end

--- Report targets I see (rule 7.6): on with the board, with a box to turn it off ("På sammen med boardet, med egen
--- avkrysning", the owner's pick, 2026-12-14). Nil is on, as it starts. Locked while the board is off, and while What
--- I share is Nothing, which turns the board off too.
local function PublicReportRow()
    local check = { kind = "check", key = "publicReport", label = "Report targets I see", standard = true,
        help = "Shows your faction where you saw a public kill order target.",
        get = function() return GK.db.publicReport ~= false end,
        set = function(on)
            if on then GK.db.publicReport = nil else GK.db.publicReport = false end
            GK.Changed()
        end }
    function check.enabled() return GK.db.publicBoard == true and GK.SharesPlace() end
    function check.why()
        if GK.Mode() == "private" then return "Locked while What I share is set to Nothing." end
        if not GK.SharesPlace() then return "Locked while What I share is set to Everything but my location." end
        return "Turn on Public board first."
    end
    return check
end

--- One of the right-click menu's lines, saying what it does under the mouse: two to a row leave no room for help.
local function MenuLine(key, label, tip)
    local check = Check(key, label)
    check.tip = tip
    return check
end

-- How tall each kind of row is, on a page that holds PAGE_ROOM under its heading. A head begins a box, which holds the
-- rows under it until the next head, a note or a beta warning (Boxed), with BOX_GAP under it.
local PAGE_ROOM = 436
local ROW_HEIGHT = { head = 24, link = 30, heads = 23, pair = 29, beta = 62 }
local HELP_HEIGHT, PLAIN_HEIGHT, NOTE_LINE, BOX_GAP = 42, 33, 15, 8
GK.SETTINGS_ROOM = PAGE_ROOM
function GK.SettingsRowHeight(r)
    if r.height then return r.height end
    if r.kind == "note" then return NOTE_LINE * r.lines end
    return ROW_HEIGHT[r.kind] or (r.help and HELP_HEIGHT or PLAIN_HEIGHT)
end

local UNBOXED = { head = true, note = true, beta = true }
--- Where a page's rows stand: { [row index] = y }, the boxes round them { y, height }, and how tall it all is. What
--- draws the page and what the tests measure (tests/run.lua: no chapter runs past the frame).
function GK.SettingsLayout(rows)
    local at, boxes, y, box = {}, {}, 0, nil
    for i, r in ipairs(rows) do
        if box and UNBOXED[r.kind] then
            box.height = y + 1 - box.y
            y, box = y + 1 + BOX_GAP, nil
        end
        if not box and not UNBOXED[r.kind] then
            box = { y = y }
            boxes[#boxes + 1] = box
            y = y + 1                         -- under the box's own line
        end
        at[i] = y
        y = y + GK.SettingsRowHeight(r)
        if r.kind == "beta" then y = y + BOX_GAP elseif r.kind == "note" then y = y + 6 end
    end
    if box then
        box.height = y + 1 - box.y
        y = y + 1
    end
    return at, boxes, y
end

--- The chapters, in the order of the menu: { group, name, title, intro, rows }. Made anew at each call, so a
--- test reads it without a window.
function GK.SettingsChapters()
    local spreesFrom = Cell("spreeGuildFrom", SPREES_FROM)
    spreesFrom.enabled = function() return GK.db.spreeGuild ~= "off" end
    local titlesFrom = Cell("rankGuildFrom", TITLES_FROM)
    titlesFrom.enabled = function() return GK.db.rankGuild ~= "off" end
    local look = Cell("look", SKINS, function() return GK.db.look or "parchment" end, function(value) GK.SetLook(value) end)
    look.standard = "parchment"
    -- every window of ours as a whole, its words with it (GK.SetWindowScale; #106): a dropdown, not a slider, as this
    -- page is in the ledger and would grow under the mouse while it was dragged
    local size = Cell("windowScale", WINDOW_SIZES, function() return math.floor(GK.WindowScale() * 100 + 0.5) end,
        function(value) GK.SetWindowScale(value) end)
    size.standard = 100

    return {
        { name = "Quick setup", title = "Quick setup", intro = "Start here, then fine-tune on the other pages.",
          rows = {
            Section("What I see"),
            SeeRow(),
            Link("My notifications", function() return Counted(GK.SEE_MINE, Shown, "On", "Off") end, "Mine"),
            Link("Guildie notifications", function()
                return Counted(GK.SEE_GUILD, Shown, "All", "None", GUILD_WORDS)
            end, "Guildies"),
            Link("Warnings", function() return Counted(GK.SEE_WARN, Warned, "All", "Off") end, "Warnings"),
            Link("Letters", function()
                if GK.db.anyLetters == false then return "Off", true end
                return "On"
            end, "Letters"),
            Section("What I share"),
            ShareRow(),
            Link("Score on the leaderboard", function() return Yes(GK.SharesScore()) end, "What I share"),
            Link("Shame and Kudos", function() return Yes(GK.SharesNotes()) end, "What I share"),
            Link("Where I am", function() return Yes(GK.SharesPlace()) end, "What I share"),
            Link("Profile outside the guild", function() return Yes(GK.SharesOutside()) end, "What I share"),
            Link("Public board", BoardSays, "Public board"),          -- one line here, the rest on its page (rule 1.2)
          } },
        { group = "NOTIFICATIONS", name = "Mine", title = "My notifications",
          intro = "Splashes and sounds for your own kill sprees, titles and more.",
          rows = {
            Section("Your moments", { "Show as", MINE_HOW - 108 + 4 }, { "Sound", right = EDGE }),
            PlaySounds("mineSounds", "Turn the sounds of your splashes and toasts on or off."),
            MineMoment("Kill spree", "spreeMine", "spreeSound"),
            MineMoment("New title", "rankMine", "rankSound"),
            MineMoment("Kill order completed", "orderMine", "orderSound"),
            MineMoment("Revenge", "revengeMine", "revengeSound"),
            -- yours alone: a guildie's score with an enemy is theirs (Announce.lua, GK_GRUDGE)
            MineMoment("Grudge or Death Note kill", "grudgeMine", "grudgeSound"),
            MineMoment("Spree ended", "spreeEnded", "endedSound"),
            MineMoment("Tormentor put down", "spreeTormentor", "tormentorSound"),
            Section("When they show"),
            -- each says what it sets: "Show them" read "Show the...", and said nothing whole either ("samme på flere
            -- sider, gir ikke så mye mening", the owner, 2026-11-22)
            Line("Show my notifications", Drop(220, Cell("announceWhenMine", WHEN,
                function() return GK.db.announceWhenMine or "always" end))),
            Line("How long they stay", Drop(220, Cell("announceTime", TIMES,
                function() return GK.db.announceTime or 7 end))),
          } },
        { group = "NOTIFICATIONS", name = "Guildies", title = "Guildie notifications",
          intro = "Toasts and sounds when a guildmate gets a kill spree, a title and more.",
          rows = {
            Section("Their moments", { "Only from", GUILD_FROM - 170 + 4 }, { "Toast", right = GUILD_TOAST },
                { "Sound", right = EDGE }),
            PlaySounds("guildSounds", "Turn the sounds of guildmates' toasts on or off."),
            GuildMoment("Kill spree", "spreeGuild", "spreeSoundGuild", spreesFrom),
            GuildMoment("New title", "rankGuild", "rankSoundGuild", titlesFrom),
            GuildMoment("Kill order completed", "orderDone", "orderSoundGuild"),
            GuildMoment("Revenge", "revengeGuild", "revengeSoundGuild"),
            GuildMoment("Spree ended", "spreeEndedGuild", "endedSoundGuild"),
            GuildMoment("Tormentor put down", "spreeTormentorGuild", "tormentorSoundGuild"),
            Section("When they show"),
            Line("Show guildie notifications", Drop(220, Cell("announceWhenGuild", WHEN,
                function() return GK.db.announceWhenGuild or "noCombat" end))),
            Check("guildZoneOnly", "Only when they are in my zone"),
          } },
        { group = "NOTIFICATIONS", name = "Warnings", title = "Warnings",
          intro = "Get warned about enemies nearby and players who join your group.",
          rows = {
            Section("Enemies", { "Show as", WARN_WAY - WARN_WAY_W + 4 }, { "Sound", EDGE - WARN_SOUND_W + 4 }),
            PlaySounds("warnSounds", "Turn the sounds of the warnings on this page on or off."),
            WarnRow("alertNear", "Kill order target is near", SoundCell("near", "nearSound"),
                "Also plays for Death Note and tracked guilds."),
            -- 2026-11-24: "skal vi prøve å legge til warning om fiender targeter oss?" (the owner); off to begin with.
            -- In beta (2026-11-29, #22): "A Death Note enemy targets me burde merkes at er 'i beta'" (the owner), as it
            -- rests on an enemy's nameplate, which nobody has seen work in game yet.
            WarnRow("targetedBy", "Death Note enemy targets me", SoundCell("target", "targetSound"),
                "Out of combat. Needs enemy nameplates.", "BETA"),
            PublicWarnRow("alertPublicNear", "Public kill order target is near"),
            PublicWarnRow("alertPublicSeen", "My public target is seen", "For orders you posted or added gold to."),
            Section("Shame and Kudos"),
            WarnRow("watchNearby", "Shame player is near"),
            WarnRow("watchGroup", "Shame player joins my group",
                SoundCell("shame", "shameSound", function() return GK.ShameSoundKey() end)),
            WarnRow("kudosGroup", "Kudos player joins my group"),
          } },
        { group = "NOTIFICATIONS", name = "Letters", title = "Letters",
          intro = "News from Grudgekeeper arrives as sealed letters.",
          rows = {
            Section("Letters"),
            Check("anyLetters", "Letters", "Get news as small sealed letters.", false,
                function() if GK.NoticeUpdate then GK.NoticeUpdate(false) end end),     -- the icon at once
            Letter(Check("letters", "Kill orders", "When a kill order has gold, comes from a friend or is about you.", true)),
            Letter(Check("myLetters", "My own deaths", "When one of your deaths posts a kill order.", true)),
            Letter(Check("keepLetters", "Wait until read",
                "Keep letters until you read them. When off, they disappear after two minutes.", true,
                function(on) if not on and GK.FadeLetters then GK.FadeLetters() end end)),   -- what waited fades
          } },
        { group = "SHARING", name = "What I share", title = "What I share", intro = "What other players can see about you.",
          rows = {
            Section("Everything at once"),
            ShareRow(),
            Section("With my guild"),
            Shared(Check("share", "Share my score", "Your kills, deaths and points on the guild leaderboard.",
                false, function(on) if on then GK.SendBoard() end end)),
            -- "det må være noe i settings for dette også" (the owner, 2026-12-26, #130)
            Shared(Check("shareNotes", "Share my Shame and Kudos",
                "Your entries follow you to a new guild. When off, only you see them.", false, function() GK.NotesSettle() end)),
            -- each player's own: it is the victim's client that posts (Guild.lua, GK.AutoOrder). "dette er en
            -- settings for deg selv personlig er det ikke. skrevet som om du bestemmer settingen for hele guilden"
            -- (the owner, 2026-11-22)
            Shared(Check("autoOrders", "My deaths can post kill orders",
                "When someone kills you 3 times in 30 minutes, or 3 guildmates in 2 hours.")),
            -- a player on your side outside the guild who opens your profile or inspects you (2026-11-20)
            Section("Outside my guild"),
            Shared(Check("shareOutside", "Share my profile",
                "Players on your faction can look up your title, points, kills and deaths.")),
            -- a page of its own from 2026-11-24, for its one setting, until #129
            Section("Between my characters"),
            Check("deathNoteShared", "One Death Note for all my characters",
                "Your characters on the same faction share one list and its warnings.", false,
                function(on)
                    if on then GK.DeathNoteTurnedOn() end
                end),
          } },
        -- Everything about the public board on a page of its own: "er vel greit med en 'public' tab elns i options" (the
        -- owner, 2026-11-30). One switch, off, for the whole board (rule 1.1, docs/public-board-rules.md), and who you
        -- hid (rule 5.5); its warnings are with the others since #129.
        -- BETA by its name in the menu and by the page's title, and the warning over the switch (2026-12-03)
        { group = "SHARING", name = "Public board", title = "Public board", tag = "BETA",
          intro = "Share kill orders and a weekly leaderboard with your whole faction.",
          rows = {
            BetaBox(),
            Section("Public board"),
            Shared({ kind = "check", key = "publicBoard", label = "Public board", standard = false,
              help = "Share your kill orders and this week's score with your faction.",
              get = function() return GK.db.publicBoard == true end,
              set = function(on)
                  if GK.SetPublicBoard then GK.SetPublicBoard(on) else GK.db.publicBoard = on or nil end
                  GK.Changed()
              end }),
            Link("Status", BoardSays),
            PublicReportRow(),
            Section("Players and rules"),
            HiddenRow(),
            RulesRow(),
            -- "mye tekst som ikke gir mening? ... dårlig skrevet" (the owner, 2026-12-01): what goes out, then how. What
            -- goes out has to be all of it: the claims you won't pay (rule 4.6) and weren't paid for (rule 4.7), the level
            -- every message carries (rule 5.3), the class on the leaderboard's row, and your location with Report targets
            -- I see (rule 7.6).
            Note("Others see your name, level and class with your public orders, the gold you add, "
                .. "your claims, payments you refuse or never got, and this week's score.", 2),
            Note("Never your notes, and your location only with Report targets I see. It uses a hidden chat "
                .. "channel, joined only while this is on. What I share: Nothing turns it off too.", 2),
          } },
        { group = "INTERFACE", name = "Nameplates & menus", title = "Nameplates & menus",
          intro = "What Grudgekeeper adds to other players and the map.",
          rows = {
            Section("In the world"),
            Check("tooltip", "Line on enemy tooltips", "Only for enemies you have a history with."),
            Check("plateMarks", "Seal over kill order targets", "Also an eye over your Death Note and tracked guilds. Needs enemy nameplates."),
            Check("plateNotes", "Medals over Shame and Kudos players", "Shows a medal for each tag. Kudos medals show only out of combat."),
            Check("mapPins", "Last seen on the map", "Where a kill order target was spotted, for 15 minutes."),
            Section("Right-click menu"),
            Heads("On an enemy", "On a friendly player"),
            Pair(MenuLine("menuFile", "Grudge file", "What your guild knows about them."),
                MenuLine("menuProfile", "Grudgekeeper profile", "Their title and score.")),
            Pair(MenuLine("menuOrder", "Kill order", "Post a kill order or add gold to one."),
                MenuLine("menuShame", "Shame", "Add them to Shame with a tag.")),
            Pair(MenuLine("menuDeathNote", "Death Note", "Add or remove them."),
                MenuLine("menuKudos", "Kudos", "Give them Kudos with a tag.")),
            Pair(MenuLine("menuGuild", "Track their guild", "Get a warning when one of them is near."),
                MenuLine("menuNotes", "Their notes", "When someone wrote about them.")),
            Note("Nothing is added to the menu in dungeons, raids and battlegrounds, so raid markers keep working.", 2),
          } },
        { group = "INTERFACE", name = "Windows & buttons", title = "Windows & buttons",
          intro = "Theme, window size, buttons, sounds and screenshots.",
          rows = {
            Section("Look"),
            -- the skin dresses the ledger and the notes (GK.SetLook), never these pages; the letters and the
            -- kill order's poster are the Grudgekeeper's paper in both
            -- Theme, not Ledger skin ("ledger skin er teit, finn bedre ord for hele appen", the owner, 2026-12-08; #80)
            Line("Theme", Drop(150, look)),
            Line("Window size", Drop(150, size)),
            -- the faces go with neither skin ("classic portraits no matter what ... en egen settings
            -- uavhengig av classic/parchment settings", the owner, 2026-11-11)
            Check("oldPortraits", "Old race portraits", "Use portraits from the old character screen."),
            Section("Buttons and tabs"),
            { kind = "check", key = "minimap", label = "Minimap button", standard = true,
              help = "Left-click opens Grudgekeeper, right-click opens the settings.",
              get = function() return not (GK.db.minimap and GK.db.minimap.hide) end,
              set = function(on) GK.SetMinimapShown(on) end },
            { kind = "check", key = "guildButton", label = "Tab on the guild window",
              help = "Your week, kill orders, the leaderboard and guild chat.",
              get = function() return GK.db.guildButton ~= false end,
              set = function(on)
                  GK.db.guildButton = on and true or false
                  GK.RefreshGuildTab()
              end },
            Check("inspectTab", "Tab on the Inspect window", "Shows a guildmate's record when you inspect them."),
            Section("Sounds and screenshots"),
            Check("sound", "Window and letter sounds"),
            Check("shotFulfil", "Screenshot when I complete a kill order"),
            Check("shotEveryKill", "Screenshot at every kill"),
          } },
    }
end

--- Everything a row sets, one by one: its own box, the two of a pair, or what stands on its line.
local function Controls(r)
    local out = {}
    if r.kind == "check" then out[1] = r end
    if r.kind == "pair" then out[1], out[2] = r.left, r.right end
    for _, part in ipairs(r.parts or {}) do out[#out + 1] = part.cell or part.check end
    return out
end

--- Defaults: every setting on a chapter back to what it is installed at. One that stands there already is left alone, as
--- setting it can tell the guild something.
function GK.ResetSettings(ch)
    for _, r in ipairs(ch.rows) do
        for _, c in ipairs(Controls(r)) do
            local was = c.standard
            if type(was) == "function" then was = was() end
            if was == nil then was = GK.Default(c.key) end
            if c.kind == "check" then was = was and true or false end
            if c.get() ~= was then c.set(was) end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Search: every row a player can find by its words
-- ---------------------------------------------------------------------------
-- What a search's list shows at most: it drops from the box over the menu, and no taller than the page (tests/run.lua).
GK.SEARCH_SHOWN, GK.SEARCH_ROW = 12, 32

--- A row's words: what it is called, and what else it says (its help, its tip, a dropdown's choices). A sound's
--- menu is left out: it holds every sound pack's names, and a search for "horn" is not a search for a setting.
local function RowWords(r, into)
    local function add(s) if type(s) == "string" and s ~= "" then into[#into + 1] = s:lower() end end
    add(r.help)
    add(r.tip)
    add(r.name)
    add(r.find)
    for _, part in ipairs(r.parts or {}) do
        if part.check then add(part.check.name) add(part.check.tip) end
        local cell = part.cell
        if cell and not cell.scroll then
            for _, o in ipairs(cell.choices()) do add(o[2]) add(o.tip) end
        end
    end
    return into
end

--- The rows that hold every word of text, best first: { chapter, row, label, where }. chapter and row are
--- indexes into chapters (GK.SettingsChapters() when not given); a chapter's own name finds it with no row. A line
--- that only opens another page is no hit of its own: the setting on that page is.
function GK.SearchSettings(text, chapters)
    local terms = {}
    for word in tostring(text or ""):lower():gmatch("%S+") do terms[#terms + 1] = word end
    if #terms == 0 then return {} end
    chapters = chapters or GK.SettingsChapters()
    local function has(words)
        for _, term in ipairs(terms) do
            local found = false
            for _, w in ipairs(words) do
                if w:find(term, 1, true) then found = true break end
            end
            if not found then return false end
        end
        return true
    end
    -- where a hit lives, as the menu shows it: "Notifications > Mine", and Quick setup with no group over it
    local function Group(ch) return ch.group and (ch.group:sub(1, 1) .. ch.group:sub(2):lower()) end
    local function Path(ch) return Group(ch) and (Group(ch) .. " > " .. ch.name) or ch.name end
    local hits = {}
    local function hit(ci, ri, label, rest)
        local named = has({ label:lower(), rest.find })
        if named or has(RowWords(rest, { label:lower() })) then
            hits[#hits + 1] = { chapter = ci, row = ri, label = label, path = Path(chapters[ci]),
                best = named and 1 or 2, n = #hits }
        end
    end
    local FOUND = { check = true, line = true, hidden = true, button = true }
    for ci, ch in ipairs(chapters) do
        if has({ ch.name:lower(), ch.title:lower(), (ch.intro or ""):lower() }) then
            hits[#hits + 1] = { chapter = ci, label = ch.name, page = true, path = Group(ch) or "",
                best = has({ ch.name:lower() }) and 0 or 3, n = #hits }
        end
        for ri, r in ipairs(ch.rows) do
            if r.kind == "pair" then
                hit(ci, ri, r.left.label, r.left)
                hit(ci, ri, r.right.label, r.right)
            elseif FOUND[r.kind] then
                hit(ci, ri, r.label, r)
            end
        end
    end
    table.sort(hits, function(a, b)
        if a.best ~= b.best then return a.best < b.best end
        return a.n < b.n
    end)
    return hits
end

-- ---------------------------------------------------------------------------
-- The window
-- ---------------------------------------------------------------------------
-- The ledger open is 792 by 546; these are the mockup's own numbers (art/mockups/settings3), in points.
local MENU_X, MENU_W, MENU_TOP, MENU_STEP = 16, 176, 76, 28
local SPLIT_X = 198
local PAGE_X, PAGE_Y = 210, 90
local TEXT_X, CHILD_X = 12, 28            -- where a row's words begin, and those of a row under another
-- these pages' own colours, whatever the skin: gold for names, a setting's words light, and quiet greys
local GOLD, WHITE, LABEL = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.945, 0.914, 0.847 }
local HELP, QUIET, OFF = { 0.69, 0.65, 0.565 }, { 0.624, 0.576, 0.494 }, { 0.55, 0.55, 0.55 }
local TAG_INK = { 0.88, 0.64, 0.29 }      -- a row's tag (BETA): amber
local OFF_WORDS = "|cff8d8d8d%s|r"
local CHECKBOX, DROPDOWN = "MinimalCheckboxTemplate", "WowStyle1DropdownTemplate"
local OPENS_ICON = "common-dropdown-icon-next"

local win, chapters
local current = 1
local buttons, pages = {}, {}
local pageTitle, pageTag, pageIntro, host
local search, results                    -- the search box over the menu, and the list of what it found
local reset                              -- the sheet Defaults asks on
local reopen = false                     -- closed to move things on screen: open again when that is done
local RefreshPage

--- Words on these pages. Not GK.Ink: they keep their colours when the skin is switched.
local function Words(parent, size, colour)
    local fs = parent:CreateFontString(nil, "ARTWORK")
    GK.SetFont(fs, GK.TEXT_FONT, size)        -- the font first: the game refuses text before it
    fs:SetTextColor(colour[1], colour[2], colour[3])
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(1, -1)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

--- A word in a thin box right after a line of words, as the design's mockup E draws it (BETA, #22): on a row, by a
--- chapter's name in the menu and by its page's title (2026-12-03). tag:Follow(fs) stands it after fs's words as they
--- are now; fs given here, it follows at once.
local function Tag(parent, word, fs)
    local tag = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    tag:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    tag:SetBackdropBorderColor(TAG_INK[1], TAG_INK[2], TAG_INK[3], 0.7)
    tag.text = Words(tag, 10, TAG_INK)
    tag.text:SetPoint("CENTER", 0, 0)
    tag.text:SetText(word)
    tag:SetSize((tag.text:GetStringWidth() or 0) + 8, 14)
    function tag:Follow(words)
        local wide = (words.GetUnboundedStringWidth and words:GetUnboundedStringWidth()) or words:GetStringWidth() or 0
        self:SetSize((self.text:GetStringWidth() or 0) + 8, 14)
        self:ClearAllPoints()
        self:SetPoint("LEFT", words, "LEFT", wide + 8, 0)
    end
    if fs then tag:Follow(fs) end
    return tag
end

local function Tip(owner, first, second)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(first, 1, 1, 1, true)
    if second then GameTooltip:AddLine(second, nil, nil, nil, true) end
    GameTooltip:Show()
end

--- A row's frame, as tall as its kind is and the whole page wide.
local function RowFrame(kind, parent, y, r)
    local f = CreateFrame(kind, nil, parent)
    f:SetSize(PAGE_W, GK.SettingsRowHeight(r))
    f:SetPoint("TOPLEFT", 0, -y)
    return f
end

--- A row's words at its left: its label with its tag, and under it its help in grey, kept clear of what stands at its
--- right (room: where that begins).
local function Say(f, r, room)
    local x, wide = r.child and CHILD_X or TEXT_X, room - 4
    f.label = Words(f, 13, LABEL)
    if r.help then f.label:SetPoint("TOPLEFT", x, -6) else f.label:SetPoint("LEFT", x, 0) end
    f.label:SetWidth(wide - x)
    f.label:SetText(r.label)
    if r.tag then f.tag = Tag(f, r.tag, f.label) end
    if r.help then
        f.help = Words(f, 11, HELP)
        f.help:SetPoint("TOPLEFT", x, -23)
        f.help:SetWidth(wide - x)
        f.help:SetText(type(r.help) == "function" and r.help() or r.help)
    end
end

--- A locked row's words dim with its box or dropdown.
local function Dim(f, live)
    local a = live and 1 or 0.45
    if f.label then f.label:SetAlpha(a) end
    if f.help then f.help:SetAlpha(a) end
    if f.tag then f.tag:SetAlpha(a) end
end

--- One of the game's checkboxes, on a button that is the whole of its row or just the box. The button is the click, and
--- the box only shows it. right: how far in from the button's right edge the box ends.
local function Ticks(b, r, right)
    b.wash = b:CreateTexture(nil, "BACKGROUND")
    b.wash:SetAllPoints()
    b.wash:SetColorTexture(1, 1, 1, 0.045)
    b.wash:Hide()
    b.box = CreateFrame("CheckButton", nil, b, CHECKBOX)       -- the game's is 30 by 29
    b.box:SetScale(TICK_W / 30)
    b.box:SetPoint("CENTER", b, "RIGHT", -(right + TICK_W / 2) * 30 / TICK_W, 0)
    b.box:EnableMouse(false)
    b:SetScript("OnEnter", function(self)
        local live = self.live ~= false
        self.wash:SetShown(live)
        if not live and r.why then Tip(self, r.name or r.label, r.why())
        elseif r.tip then Tip(self, r.name or r.label, r.tip) end
    end)
    b:SetScript("OnLeave", function(self)
        self.wash:Hide()
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function(self)
        if self.live == false then return end            -- locked: it keeps what it was
        local on = not r.get()
        r.set(on)
        GK.Sound(on and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF")
        RefreshPage()
    end)
    -- locked, it is unticked, grey and deaf to a click, and still says why under the mouse
    function b:Refresh()
        local live = not r.enabled or r.enabled()
        self.live = live and true or false
        self.box:SetChecked(self.live and r.get() and true or false)
        self.box:SetEnabled(self.live)
        self.box:SetAlpha(self.live and 1 or 0.45)
        Dim(self, self.live)
    end
    return b
end

--- One of the game's dropdowns. Its words are set here rather than read from its menu: the menu is longer
--- ("Splash: big" for Splash), and a sound's holds every sound pack's.
local function DropBox(parent, part)
    local cell = part.cell
    local d = CreateFrame("DropdownButton", nil, parent, DROPDOWN)
    d:SetWidth(part.w)
    d.cell = cell
    d:SetupMenu(function(_, root) cell.fill(root, RefreshPage) end)
    function d:Refresh()
        local live = not cell.enabled or cell.enabled()
        local words = not live and cell.lockedWords or cell.text()
        if not live or words == "Off" or words == "None" then words = OFF_WORDS:format(words) end
        self:OverrideText(words)
        if cell.enabled then self:SetEnabled(live and true or false) end
    end
    return d
end

--- A setting on or off: its words, its box at the right edge, and all of it the click.
local function CheckRow(parent, y, r)
    local b = RowFrame("Button", parent, y, r)
    Say(b, r, EDGE - TICK_W)
    return Ticks(b, r, PAGE_W - EDGE)
end

--- A label and what stands after it.
local function LineRow(parent, y, r)
    local f = RowFrame("Frame", parent, y, r)
    Say(f, r, r.parts[1] and r.parts[1].x or EDGE)
    f.parts = {}
    for i, part in ipairs(r.parts) do
        local c
        if part.kind == "drop" then
            c = DropBox(f, part)
        else
            c = CreateFrame("Button", nil, f)
            c:SetSize(part.w, 29)
            Ticks(c, part.check, 0)
        end
        c:SetPoint("LEFT", part.x, 0)
        f.parts[i] = c
    end
    if r.why then
        f:EnableMouse(true)
        f:SetScript("OnEnter", function(self) if self.live == false then Tip(self, r.label, r.why()) end end)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    function f:Refresh()
        for _, c in ipairs(self.parts) do c:Refresh() end
        if type(r.help) == "function" then self.help:SetText(r.help() or "") end   -- What I share's, as it is set
        if r.enabled then
            self.live = r.enabled() and true or false
            Dim(self, self.live)
        end
    end
    return f
end

--- What something is set to at the right edge, white, or grey for a no. One that opens the page it is set on is a
--- button with an arrow, lit under the mouse.
local function LinkRow(parent, y, r)
    local f = RowFrame(r.open and "Button" or "Frame", parent, y, r)
    f.label = Words(f, 13, LABEL)
    f.label:SetPoint("LEFT", TEXT_X, 0)
    f.label:SetText(r.label)
    f.value = Words(f, 13, WHITE)
    f.value:SetPoint("RIGHT", f, "LEFT", EDGE - (r.open and 20 or 0), 0)
    if r.open then
        f.arrow = f:CreateTexture(nil, "ARTWORK")
        f.arrow:SetAtlas(OPENS_ICON)
        f.arrow:SetSize(14, 14)
        f.arrow:SetPoint("RIGHT", f, "LEFT", EDGE, 0)
        local lit = f:CreateTexture(nil, "HIGHLIGHT")
        lit:SetAllPoints()
        lit:SetColorTexture(1, 1, 1, 0.045)
        f:SetScript("OnClick", function()
            GK.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
            GK.OpenOptions(r.open)
        end)
    end
    function f:Refresh()
        local text, off = r.value()
        self.value:SetText(text or "")
        local c = off and OFF or WHITE
        self.value:SetTextColor(c[1], c[2], c[3])
    end
    return f
end

--- The page's own words, in grey.
local function NoteRow(parent, y, r)
    local f = RowFrame("Frame", parent, y, r)
    f.text = Words(f, 11, HELP)
    f.text:SetPoint("TOPLEFT", 4, 0)
    f.text:SetWidth(PAGE_W - 8)
    f.text:SetWordWrap(true)
    f.text:SetSpacing(2)
    f.text:SetText(r.text)
    function f:Refresh() end
    return f
end

--- Two boxes side by side, each with its words: an enemy's line of the menu on the left, a friend's on the right.
local HALF = PAGE_W / 2
local function Between(f)
    local t = f:CreateTexture(nil, "BORDER")
    t:SetColorTexture(1, 1, 1, 0.055)
    t:SetWidth(1)
    t:SetPoint("TOPLEFT", HALF, 0)
    t:SetPoint("BOTTOMLEFT", HALF, 0)
end

local function PairRow(parent, y, r)
    local f = RowFrame("Frame", parent, y, r)
    local function Half(check, x)
        local b = CreateFrame("Button", nil, f)
        b:SetSize(HALF, f:GetHeight())
        b:SetPoint("TOPLEFT", x, 0)
        Say(b, check, HALF - (PAGE_W - EDGE) - TICK_W)
        return Ticks(b, check, PAGE_W - EDGE)
    end
    f.left, f.right = Half(r.left, 0), Half(r.right, HALF)
    Between(f)
    function f:Refresh()
        self.left:Refresh()
        self.right:Refresh()
    end
    return f
end

--- The small words over those two columns.
local function HeadsRow(parent, y, r)
    local f = RowFrame("Frame", parent, y, r)
    for i, words in ipairs({ r.left, r.right }) do
        local fs = Words(f, 11, QUIET)
        fs:SetPoint("LEFT", (i - 1) * HALF + TEXT_X, 0)
        fs:SetText(words)
    end
    Between(f)
    function f:Refresh() end
    return f
end

--- A box's name in gold, and the small words over its columns.
local function SectionRow(parent, y, r)
    local f = RowFrame("Frame", parent, y, r)
    f.label = Words(f, 13, GOLD)
    f.label:SetPoint("LEFT", 4, 0)
    f.label:SetText(r.label)
    for _, col in ipairs(r.cols) do
        local fs = Words(f, 11, QUIET)
        if col.right then fs:SetPoint("RIGHT", f, "LEFT", col.right, 0) else fs:SetPoint("LEFT", col[2], 0) end
        fs:SetText(col[1])
    end
    function f:Refresh() end
    return f
end

--- The hidden players: its label and under it what hiding does (or with nobody hidden how one hides someone), and at the
--- right how many and the button to the window that lists them (PublicBoard.lua). A row with no list (the rules, kind
--- "button") is the same with no count, and its help always.
local BUTTON_W = 130
local function ButtonRow(parent, y, r)
    local f = RowFrame("Frame", parent, y, r)
    Say(f, r, EDGE - BUTTON_W - 40)
    f.manage = CreateFrame("Button", nil, f, GK.BUTTON)
    f.manage:SetSize(BUTTON_W, 26)
    f.manage:SetPoint("RIGHT", f, "LEFT", EDGE, 0)
    f.manage:SetText(r.button)
    f.manage:SetScript("OnClick", function() r.open() end)
    f.count = Words(f, 13, WHITE)
    f.count:SetPoint("RIGHT", f.manage, "LEFT", -12, 0)
    function f:Refresh()
        local n = r.list and #r.list() or 0
        self.count:SetText(n > 0 and tostring(n) or "")
        self.help:SetText((n > 0 or not r.list) and r.help or r.empty)
    end
    return f
end

--- The beta's warning: a thin amber frame, its BETA and its heading in the tag's amber, and what can go wrong in two
--- lines under them.
local function BetaRow(parent, y, r)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetSize(PAGE_W, GK.SettingsRowHeight(r))
    f:SetPoint("TOPLEFT", 0, -y)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(TAG_INK[1], TAG_INK[2], TAG_INK[3], 0.08)
    f:SetBackdropBorderColor(TAG_INK[1], TAG_INK[2], TAG_INK[3], 0.7)
    f.tag = Tag(f, r.tag)
    f.tag:SetPoint("TOPLEFT", TEXT_X, -7)
    f.label = Words(f, 13, TAG_INK)
    f.label:SetPoint("LEFT", f.tag, "RIGHT", 6, 0)
    f.label:SetText(r.label)
    f.text = Words(f, 11, { 0.85, 0.80, 0.71 })
    f.text:SetPoint("TOPLEFT", TEXT_X, -26)
    f.text:SetWidth(PAGE_W - 2 * TEXT_X)
    f.text:SetWordWrap(true)
    f.text:SetSpacing(2)
    f.text:SetText(r.text)
    function f:Refresh() end
    return f
end

local ROW = { check = CheckRow, line = LineRow, link = LinkRow, head = SectionRow, heads = HeadsRow, note = NoteRow,
    pair = PairRow, hidden = ButtonRow, button = ButtonRow, beta = BetaRow }

--- A box on the page: a thin bronze line round a faint fill, the rows of one name in it.
local function DrawBox(page, box)
    local fill = page:CreateTexture(nil, "BACKGROUND")
    fill:SetColorTexture(1, 1, 1, 0.028)
    fill:SetPoint("TOPLEFT", 0, -box.y)
    fill:SetSize(PAGE_W, box.height)
    local function Edge(x, y, w, h)
        local t = page:CreateTexture(nil, "BORDER")
        t:SetColorTexture(0.745, 0.588, 0.333, 0.2)
        t:SetPoint("TOPLEFT", x, -y)
        t:SetSize(w, h)
    end
    Edge(0, box.y, PAGE_W, 1)
    Edge(0, box.y + box.height - 1, PAGE_W, 1)
    Edge(0, box.y + 1, 1, box.height - 2)
    Edge(PAGE_W - 1, box.y + 1, 1, box.height - 2)
end

--- A chapter's page, made the first time it is turned to: its boxes, and in them its rows under one another with a
--- faint line between.
local function BuildPage(i)
    local page = CreateFrame("Frame", nil, host)
    page:SetAllPoints(host)
    page.rows = {}
    local at, boxes = GK.SettingsLayout(chapters[i].rows)
    for _, box in ipairs(boxes) do DrawBox(page, box) end
    local last
    for n, r in ipairs(chapters[i].rows) do
        local row = ROW[r.kind](page, at[n], r)
        row.setting = r
        page.rows[n] = row
        if not UNBOXED[r.kind] and last and not UNBOXED[last] then
            local rule = row:CreateTexture(nil, "BORDER")
            rule:SetColorTexture(1, 1, 1, 0.055)
            rule:SetPoint("TOPLEFT", 1, 0)
            rule:SetSize(PAGE_W - 2, 1)
        end
        last = r.kind
    end
    pages[i] = page
    return page
end

RefreshPage = function()
    local page = pages[current]
    if not page then return end
    for _, row in ipairs(page.rows) do row:Refresh() end
end

--- The search done with: its list gone, and the box empty for the next one.
local function EndSearch()
    if not results then return end
    results:Hide()
    if search:GetText() ~= "" then search:SetText("") end
    search:ClearFocus()
end

--- Turn to a chapter: its name in the menu lit, its settings beside it.
local function Select(i)
    EndSearch()
    if reset then reset:Hide() end               -- it asked about the page just left
    current = chapters[i] and i or 1
    for n, b in ipairs(buttons) do
        local chosen = n == current
        b.lit:SetShown(chosen)
        b.glow:Hide()
        local c = chosen and WHITE or GOLD
        b.name:SetTextColor(c[1], c[2], c[3])
    end
    local ch = chapters[current]
    pageTitle:SetText(ch.title)
    pageTag.text:SetText(ch.tag or "")
    pageTag:SetShown(ch.tag ~= nil)
    if ch.tag then pageTag:Follow(pageTitle) end
    pageIntro:SetText(ch.intro)
    for n, page in pairs(pages) do page:SetShown(n == current) end
    if not pages[current] then BuildPage(current) end
    pages[current]:Show()
    RefreshPage()
end

--- A search's hit: turn to its chapter, and light its row a moment so the eye finds it.
local function GoTo(hit)
    Select(hit.chapter)
    local row = hit.row and pages[current].rows[hit.row]
    if not row then return end
    if not row.found then
        row.found = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.found:SetAllPoints()
        row.found:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.18)
    end
    row.found:Show()
    row.foundAt = GetTime()
    local at = row.foundAt
    C_Timer.After(1.6, function() if row.foundAt == at then row.found:Hide() end end)
end

--- One line of the list lit, for the arrow keys and Enter.
local function Mark(i)
    results.sel = i
    for n, line in ipairs(results.lines) do line.wash:SetShown(n == i) end
end

--- What the search box holds, found: a list that drops down from the box over the menu, as the game's own
--- menus do, each line the setting and under it where it lives. The page beside it stays as it was.
local function ShowResults(text)
    if text:match("^%s*$") then
        results:Hide()
        return
    end
    local hits = GK.SearchSettings(text, chapters)
    results.hits = hits
    local shown = math.min(#hits, GK.SEARCH_SHOWN)
    for i = 1, GK.SEARCH_SHOWN do
        local line, h = results.lines[i], hits[i]
        line:SetShown(i <= shown)
        if i <= shown then
            line.label:SetText(h.page and ("|cffe6b35aPage:|r " .. h.label) or h.label)
            line.where:SetText(h.path)
            line.hit = h
        end
    end
    local more = #hits - shown
    local foot = #hits == 0 and "No matches." or more > 0 and ("And %d more. Keep typing to narrow it down."):format(more)
    results.more:SetText(foot or "")
    results.more:SetShown(foot ~= nil)
    results:SetHeight(shown * GK.SEARCH_ROW + (foot and 24 or 0) + 12)
    Mark(shown > 0 and 1 or nil)
    results:Show()
end

local function BuildSearch()
    search = CreateFrame("EditBox", nil, win, "SearchBoxTemplate")
    search:SetSize(162, 20)
    search:SetPoint("TOPLEFT", 26, -43)                         -- over the menu; its art begins 6 before it
    search:SetAutoFocus(false)
    search:SetMaxLetters(40)

    results = CreateFrame("Frame", nil, win, "BackdropTemplate")
    results:SetWidth(310)
    results:SetPoint("TOPLEFT", search, "BOTTOMLEFT", -6, -2)
    results:SetFrameLevel(search:GetFrameLevel() + 10)          -- over the menu and the page's dropdowns and boxes
    results:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    results:SetBackdropColor(0.04, 0.035, 0.03, 0.97)
    results:SetBackdropBorderColor(0.55, 0.5, 0.42)
    results:EnableMouse(true)                                   -- a click on the list never reaches the page under it
    results:Hide()
    results.lines = {}
    for i = 1, GK.SEARCH_SHOWN do
        local b = CreateFrame("Button", nil, results)
        b:SetHeight(GK.SEARCH_ROW)
        b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * GK.SEARCH_ROW)
        b:SetPoint("RIGHT", -6, 0)
        b.wash = b:CreateTexture(nil, "BACKGROUND")
        b.wash:SetAllPoints()
        b.wash:SetColorTexture(1, 1, 1, 0.08)
        b.wash:Hide()
        b.label = Words(b, 13, WHITE)
        b.label:SetPoint("TOPLEFT", 6, -3)
        b.label:SetPoint("RIGHT", -6, 0)
        b.where = Words(b, 11, HELP)
        b.where:SetPoint("TOPLEFT", 6, -18)
        b.where:SetPoint("RIGHT", -6, 0)
        b:SetScript("OnEnter", function() Mark(i) end)
        b:SetScript("OnClick", function(self)
            GK.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
            GoTo(self.hit)
        end)
        results.lines[i] = b
    end
    results.more = Words(results, 11, HELP)
    results.more:SetPoint("BOTTOMLEFT", 12, 10)

    -- the template's own scripts keep its "Search" words and its clear button: ours go on after them
    search:HookScript("OnTextChanged", function(self) ShowResults(self:GetText() or "") end)
    search:HookScript("OnEnterPressed", function()
        local h = results:IsShown() and results.sel and results.hits[results.sel]
        if h then GoTo(h) end
    end)
    search:HookScript("OnArrowPressed", function(_, key)
        if not results:IsShown() or not results.sel then return end
        local last = math.min(#results.hits, GK.SEARCH_SHOWN)
        if key == "DOWN" then Mark(results.sel % last + 1)
        elseif key == "UP" then Mark((results.sel - 2) % last + 1) end
    end)
    -- the list goes when the box loses the cursor (Escape, a click elsewhere), but not to a click on the list itself
    search:HookScript("OnEditFocusLost", function() if not results:IsMouseOver() then results:Hide() end end)
    search:HookScript("OnEditFocusGained", function(self) ShowResults(self:GetText() or "") end)
end

--- Arrange on screen (Move.lua): these pages close, and open again at Done. The button was "Move things
--- on screen"; "Edit mode" was the owner's first word for it, and is the game's own for its HUD ("kall
--- knappen 'edit mode' eller noe annet (ikke forvirr med vanlig edit mode)", 2026-11-13) - so the word
--- Headstart's button and our own /grudge arrange already use.
local function MoveThings()
    if InCombatLockdown() then
        GK.OpenMover()                               -- it says why not
        return
    end
    reopen = true
    GK.CloseWindow()                                 -- the ledger these pages are a page of
    GK.OpenMoverAfterSettings()                      -- at once, or when the game's own settings close under us
end

--- The mover closed (Move.lua): back to the pages it was opened from, but not into a fight that ended it.
function GK.MoverClosed()
    if not reopen then return end
    reopen = false
    if not InCombatLockdown() then GK.OpenOptions() end
end

--- Defaults (#129): the page open now back to what it is installed at. It asks first, on a small sheet over the page,
--- as it undoes picks nobody has written down.
local function AskReset()
    if not reset then
        reset = GK.MakeFrameSheet("GrudgekeeperResetSettings", 300, 132, "Defaults")
        reset.text = reset:CreateFontString(nil, "ARTWORK")
        GK.Ink(reset.text, GK.INK, GK.TEXT_FONT, 12)
        reset.text:SetPoint("TOPLEFT", 24, -42)
        reset.text:SetWidth(252)
        reset.text:SetJustifyH("LEFT")
        reset.text:SetSpacing(3)
        reset.yes = GK.FrameButton(reset, "Reset", 96, function()
            reset:Hide()
            GK.ResetSettings(chapters[current])
            RefreshPage()
        end)
        reset.yes:SetPoint("BOTTOMLEFT", 24, 18)
        reset.no = GK.FrameButton(reset, "Cancel", 96, function() reset:Hide() end)
        reset.no:SetPoint("LEFT", reset.yes, "RIGHT", 8, 0)
    end
    reset.text:SetText(("Reset every setting on the %s page?"):format(chapters[current].title))
    GK.PlaceSheet(reset)
    reset:Show()
end

--- The menu down the left: the groups over their chapters' names, in the game's options' own lit and
--- hover strips. Names and nothing else: with seals and lines it read as a list of things ("fjern ikoner og
--- gjør det mer som ordentlig settings", the owner, 2026-11-13).
local function BuildMenu()
    local y, group = MENU_TOP, nil
    for i, ch in ipairs(chapters) do
        if ch.group ~= group then
            group = ch.group
            y = y + 14
            local head = Words(win, 11, QUIET)
            head:SetPoint("TOPLEFT", MENU_X + 6, -y)
            head:SetText(group)
            y = y + 18
        end
        local b = CreateFrame("Button", nil, win)
        b:SetSize(MENU_W, 25)
        b:SetPoint("TOPLEFT", MENU_X, -y)
        b.lit = b:CreateTexture(nil, "BACKGROUND")
        b.lit:SetAtlas("Options_List_Active")
        b.lit:SetAllPoints()
        b.lit:Hide()
        b.glow = b:CreateTexture(nil, "BORDER")
        b.glow:SetAtlas("Options_List_Hover")
        b.glow:SetAllPoints()
        b.glow:Hide()
        b.name = Words(b, 14, GOLD)
        b.name:SetPoint("LEFT", 18, 0)
        b.name:SetText(ch.name)
        if ch.tag then b.tag = Tag(b, ch.tag, b.name) end          -- Public board's BETA (2026-12-03)
        b:SetScript("OnClick", function()
            GK.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
            Select(i)
        end)
        b:SetScript("OnEnter", function(self) self.glow:SetShown(i ~= current) end)
        b:SetScript("OnLeave", function(self) self.glow:Hide() end)
        buttons[i] = b
        y = y + MENU_STEP
    end
end

local function Build()
    chapters = GK.SettingsChapters()
    win = GK.LedgerSettingsPage()            -- the ledger's frame, X and tabs round these pages
    BuildMenu()

    local split = win:CreateTexture(nil, "ARTWORK")
    split:SetColorTexture(0.67, 0.53, 0.31, 0.45)
    split:SetSize(1, 492)
    split:SetPoint("TOPLEFT", SPLIT_X, -34)

    -- The foot of the menu: the version, and Arrange on screen. Back to the ledger stood under it ("men det
    -- er ikke noe 'back'?", the owner, 2026-11-13) until the ledger's tabs stayed under these pages: any of
    -- them is the way back, and the Settings button pressed in on the title bar.
    local version = Words(win, 11, QUIET)
    version:SetPoint("BOTTOMLEFT", 28, 62)
    version:SetText("v" .. GK.addonVersion)
    local move = CreateFrame("Button", nil, win, GK.BUTTON)
    move:SetSize(158, 26)
    move:SetPoint("BOTTOMLEFT", 26, 28)
    move:SetText("Arrange on screen")
    move:SetScript("OnClick", MoveThings)
    move:HookScript("OnEnter", function(self)
        Tip(self, "Closes settings and shows the splash, toasts and letter icon so you can move them.",
            "Drag each one where you want it, then press Done to return to settings.")
    end)
    move:HookScript("OnLeave", function() GameTooltip:Hide() end)
    win.move = move

    -- the chapter chosen, right of the line: its name, what it is about, and its settings
    pageTitle = Words(win, 20, GOLD)
    pageTitle:SetPoint("TOPLEFT", PAGE_X + 4, -38)
    pageTag = Tag(win, "BETA")                -- by the title of a chapter with a tag (Select)
    pageTag:Hide()
    pageIntro = Words(win, 12, HELP)
    pageIntro:SetPoint("TOPLEFT", PAGE_X + 4, -65)
    local defaults = CreateFrame("Button", nil, win, GK.BUTTON)
    defaults:SetSize(96, 26)
    defaults:SetPoint("TOPRIGHT", win, "TOPLEFT", PAGE_X + PAGE_W - 2, -42)
    defaults:SetText("Defaults")
    defaults:SetScript("OnClick", AskReset)
    defaults:HookScript("OnEnter", function(self) Tip(self, "Reset the settings on this page.") end)
    defaults:HookScript("OnLeave", function() GameTooltip:Hide() end)
    win.defaults = defaults
    host = CreateFrame("Frame", nil, win)
    host:SetSize(PAGE_W, PAGE_ROOM)
    host:SetPoint("TOPLEFT", PAGE_X, -PAGE_Y)
    BuildSearch()

    win.chapters, win.pages, win.title, win.titleTag, win.intro = buttons, pages, pageTitle, pageTag, pageIntro
    -- a setting changed from somewhere else (the minimap button's own menu): drawn again
    LIB.Listen("GRUDGEKEEPER_CHANGED", function() if win:IsShown() then RefreshPage() end end)
end

--- Open the settings, in a fight too: plain frames, nothing of the game's own. chapter: its name, to turn
--- to it. key: a setting on that page, its row lit a moment as a search's hit is (a map pin's right-click,
--- MapPins.lua). The ledger opens on them, or turns to them where it is open.
function GK.OpenOptions(chapter, key)
    if not win then Build() end
    local turnTo = current
    for i, ch in ipairs(chapters) do
        if ch.name == chapter then turnTo = i end
    end
    Select(turnTo)
    if key then
        for ri, row in ipairs(pages[current].rows) do
            if row.setting and row.setting.key == key then GoTo({ chapter = turnTo, row = ri }) break end
        end
    end
    GK.ShowLedgerSettings()
    return true
end

-- ---------------------------------------------------------------------------
-- The game's own Options -> AddOns -> Grudgekeeper: one button, which opens ours
-- ---------------------------------------------------------------------------
local category

function GK.RegisterOptions()
    if category then return end
    local panel = CreateFrame("Frame")
    panel:SetSize(572, 200)
    local built = false
    panel:SetScript("OnShow", function(self)
        if built then return end
        built = true
        local name = self:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        name:SetPoint("TOPLEFT", 18, -16)
        name:SetText("Grudgekeeper")
        local version = self:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        version:SetPoint("BOTTOMLEFT", name, "BOTTOMRIGHT", 8, 1)
        version:SetText("v" .. GK.addonVersion)
        local note = self:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        note:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -8)
        note:SetWidth(520)
        note:SetJustifyH("LEFT")
        note:SetText("Grudgekeeper's settings are in its own window. You can also open them with the Settings button in Grudgekeeper's window, "
            .. "by right-clicking the minimap button, or with /grudge options.")
        local open = CreateFrame("Button", nil, self, "UIPanelButtonTemplate")
        open:SetSize(220, 24)
        open:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -14)
        open:SetText("Open Grudgekeeper's settings")
        open:SetScript("OnClick", function() GK.OpenOptions() end)
        self.open = open
    end)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "Grudgekeeper")
        Settings.RegisterAddOnCategory(category)
    end
end
