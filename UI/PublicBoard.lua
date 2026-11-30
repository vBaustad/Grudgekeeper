-- Grudgekeeper - the public board's pages (#21, part of #13): its rows on the Kill orders page (the Public view, while
-- the board is on) and a public order's card on the right page. What is on the board is PublicOrders.lua's; this file
-- only shows it, and hands the card's buttons to it. The rules are numbered in docs/public-board-rules.md.
-- Nothing here pops up (rule 1.6): a stranger's order is a row, never a letter, toast, sound or chat line, and the
-- board never shows where anyone is.
local ADDON, GK = ...
local LIB = GK.Lib or LibStub("LibForever-1.0")

local WHY = { c = "Camping", g = "Ganking", k = "Killed me" }
-- the race as a player reads it, from the client's file token the order carries
local RACE = { NightElf = "Night Elf", Scourge = "Undead", BloodElf = "Blood Elf" }
local SHOW_CLAIMED = 24 * 3600          -- a claimed order stays in the list this long, for who put gold on it

local function Me() return LIB.Me() end

local function Backers(o)
    local n = 0
    for _ in pairs(o.pot or {}) do n = n + 1 end
    return n
end

local function Left(o)
    local s = (o.expires or 0) - time()
    if s < 3600 then return ("%dm left"):format(math.max(1, math.floor(s / 60))) end
    return ("%dh left"):format(math.floor(s / 3600))
end

local function FirstName(key)
    local s = GK.Show(key)
    return s:match("^[^ ]+") or s                   -- not %S: see GK.SameName
end

--- Shown on the board: not hidden (rule 5.5), open, or claimed within the day.
local function Listed(o, now)
    if GK.PublicHidden and GK.PublicHidden(o.poster) then return false end
    if o.state == "o" then return (o.expires or 0) > now end
    return (o.state == "c" or o.state == "p") and now - (o.closedAt or now) < SHOW_CLAIMED
end

local function Find(poster, id)
    for _, o in ipairs(GK.PublicOrders and GK.PublicOrders() or {}) do
        if o.poster == poster and o.id == id then return o end
    end
    return nil
end

--- The target as the poster's sheet takes it (Post.lua): { key, c, rf, sx, l }.
local function Target(o)
    return { key = o.n, c = o.c, rf = o.rf, sx = o.sx, l = o.l }
end

-- ---------------------------------------------------------------------------
-- The rows
-- ---------------------------------------------------------------------------
--- The Public view of Kill orders: the open orders on our side's board, the biggest pot first, then those claimed in
--- the last day. Each says who posted it, how many put gold on it and how long it runs; the pot on the right.
function GK.PublicItems()
    if not (GK.PublicActive and GK.PublicActive()) then
        return {}, "The public board is off. Turn it on in Settings, Public board."
    end
    local now, me = time(), Me()
    local open, claimed = {}, {}
    for _, o in ipairs(GK.PublicOrders()) do
        if Listed(o, now) then
            local list = o.state == "o" and open or claimed
            list[#list + 1] = o
        end
    end
    table.sort(open, function(a, b)
        local pa, pb = GK.PublicPot(a), GK.PublicPot(b)
        if pa ~= pb then return pa > pb end
        return (a.heard or 0) > (b.heard or 0)
    end)
    table.sort(claimed, function(a, b) return (a.closedAt or 0) > (b.closedAt or 0) end)
    local items = {}
    local function Row(o)
        local pot, n = GK.PublicPot(o), Backers(o)
        local by = o.poster == me and "yours" or ("by " .. GK.Show(o.poster))
        local sub
        if o.state ~= "o" then
            sub = ("%s - claimed by %s"):format(by, o.hunter == me and "you" or GK.Show(o.hunter or "?"))
        else
            sub = ("%s - %s - %s"):format(by, n == 1 and "1 backer" or (n .. " backers"), Left(o))
        end
        local poster, id = o.poster, o.id
        items[#items + 1] = { key = "pb:" .. poster .. "#" .. id, name = GK.Show(o.n), class = o.c,
            face = { key = o.n, c = o.c, rf = o.rf, sx = o.sx }, sub = sub,
            right = pot > 0 and GK.MoneyText(pot) or "", ts = o.heard,
            own = (o.poster == me or (o.pot and o.pot[me] ~= nil) or o.hunter == me) or nil,
            select = { kind = "card", key = o.n, make = function() return GK.PublicCard(poster, id) end } }
    end
    for _, o in ipairs(open) do Row(o) end
    for i, o in ipairs(claimed) do
        Row(o)
        if i == 1 and #open > 0 then items[#items].rule = true end
    end
    return items, "No public kill orders yet. Post one with Post a kill order, and pick Public."
end

-- ---------------------------------------------------------------------------
-- The card
-- ---------------------------------------------------------------------------
--- A public order's card: whose it is, why, the pot and who is in it, how long it runs, and a claim. Buttons: on yours,
--- Withdraw before a claim; on someone else's, your pledge and Hide. nil when the order is gone.
function GK.PublicCard(poster, id)
    local o = Find(poster, id)
    if not o then return nil end
    local me = Me()
    local mine = o.poster == me
    local d = { key = o.n, c = o.c, rf = o.rf, sx = o.sx, seal = "mark", lines = {}, buttons = {},
        title = mine and "YOUR ORDER - PUBLIC" or "WANTED - PUBLIC",
        name = GK.Show(o.n), info = GK.Describe(o.l, o.c, o.rf and (RACE[o.rf] or o.rf) or nil) }
    local lines = d.lines
    if mine then
        lines[#lines + 1] = "Posted by: you"
    else
        lines[#lines + 1] = ("Posted by: %s%s"):format(GK.Show(o.poster),
            LIB.KnownGuildie(o.poster) and "" or ", not in your guild")
    end
    if o.why and WHY[o.why] then lines[#lines + 1] = "Why: " .. WHY[o.why] end
    local pot, n = GK.PublicPot(o), Backers(o)
    local givers = n + ((o.reward or 0) > 0 and 1 or 0)
    lines[#lines + 1] = ("Bounty: %s%s"):format(pot > 0 and GK.MoneyText(pot) or "none",
        n > 0 and (" from %d %s"):format(givers, givers == 1 and "player" or "players") or "")
    for who, p in pairs(o.pot or {}) do
        if who ~= me then lines[#lines + 1] = ("Pledge: %s, %s"):format(GK.Show(who), GK.MoneyText(p.c or 0)) end
    end
    local yours = o.pot and o.pot[me]
    if yours then lines[#lines + 1] = "Your pledge: " .. GK.MoneyText(yours.c or 0) end
    if o.state == "o" then
        lines[#lines + 1] = "Runs out: " .. Left(o)
    elseif o.state == "c" or o.state == "p" then
        -- a claim is someone's word (rule 3.2); whether it is worth gold each payer decides (rule 4.1)
        local who = o.hunter == me and "You" or GK.Show(o.hunter or "?")
        lines[#lines + 1] = ("Claim: %s %s, %s"):format(who, o.hunter == me and "got them" or "says they got them",
            GK.Ago(o.claim and o.claim.t or o.closedAt))
        if o.claim and o.claim.heard == false then
            lines[#lines + 1] = "Their claim was not heard here: the poster's order names them."
        end
    end
    -- what we owe on the claim, and our answer to it (rules 4.1-4.5)
    local d0 = o.owed
    if d0 then
        if d0.paid then
            lines[#lines + 1] = ("You paid: %s to %s"):format(GK.MoneyText(d0.share), GK.Show(d0.to))
        elseif d0.refused then
            lines[#lines + 1] = "You said you won't pay: kept here as a dispute, never sent."
        else
            lines[#lines + 1] = ("You owe: %s to %s, if you believe them. Mail or trade it and it is marked paid.")
                :format(GK.MoneyText(d0.share), GK.Show(d0.to))
        end
    end
    if o.state == "x" then
        lines[#lines + 1] = "Withdrawn"
    elseif o.state == "e" then
        lines[#lines + 1] = "Ran out"
    end
    if d0 and not d0.paid and not d0.refused then
        d.buttons[1] = { "Mark as paid", function() GK.PublicPaid(o) end }
        d.buttons[2] = { "I won't pay", function() GK.PublicRefuse(o) end }
    elseif o.state == "o" then
        if mine then
            d.buttons[1] = { "Withdraw", function() GK.PublicWithdraw(o.id) end }
        else
            d.buttons[1] = { yours and "Change your pledge" or "Put gold on it", function()
                if GK.OpenPublicPost then GK.OpenPublicPost(Target(o)) end
            end }
            d.buttons[2] = { "Hide " .. FirstName(o.poster), function() GK.PublicHide(o.poster) end }
        end
    end
    return d
end

--- Open the ledger on a public order's card (a claim's letter): on its row where the page has it, else pinned over it.
function GK.OpenPublicOrder(poster, id)
    if not Find(poster, id) then return end
    GK.ShowInLedger({ kind = "card", key = Find(poster, id).n, make = function() return GK.PublicCard(poster, id) end })
end

--- The open public order on a target that is someone else's: what the poster's sheet adds to (Post.lua).
function GK.PublicPotOn(key)
    local me = Me()
    for _, o in ipairs(GK.PublicOrdersOn and GK.PublicOrdersOn(key) or {}) do
        if o.poster ~= me then return o end
    end
    return nil
end

--- Our own open public order on a target, or nil.
function GK.PublicMineOn(key)
    local me = Me()
    for _, o in ipairs(GK.PublicOrdersOn and GK.PublicOrdersOn(key) or {}) do
        if o.poster == me then return o end
    end
    return nil
end
