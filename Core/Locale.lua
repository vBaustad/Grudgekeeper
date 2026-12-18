-- Grudgekeeper - the words a player reads, in the game's language when someone has written them (#39).
-- English is the key, and a line nobody translated is drawn in English: GK.L["Settings"] is "Settings" until a
-- file in Locales/ says otherwise. A language is one file there and one line in the TOC (CONTRIBUTING.md); the
-- files load after this one and before Core.lua, as many words are put in tables when a file loads.
-- Only what is drawn goes through it. A word that is kept, sent or compared stays English where it is kept, and is
-- looked up where it is drawn: a Shame tag, a title, a page's name, a setting's value.
local ADDON, GK = ...

GK.L = setmetatable({}, { __index = function(_, english) return english end })
local T = GK.L

-- ---------------------------------------------------------------------------
-- Counting: "1 kill", "5 kills"
-- ---------------------------------------------------------------------------
-- Which form a number takes, by the game's language: CLDR's rules for whole numbers. English and most of the game's
-- languages have two (1, and the rest); French and Portuguese say 0 the way they say 1; Russian has three (1 and 21,
-- 2 to 4 and 22, 5 to 20 and 25); Korean and Chinese write a count one way.
local function TwoForms(n) return n == 1 and 1 or 2 end
local function ZeroIsOne(n) return (n == 0 or n == 1) and 1 or 2 end
local function Slavic(n)
    local last, tens = n % 10, n % 100
    if last == 1 and tens ~= 11 then return 1 end
    if last >= 2 and last <= 4 and (tens < 12 or tens > 14) then return 2 end
    return 3
end
local function OneForm() return 1 end
local RULES = { frFR = ZeroIsOne, ptBR = ZeroIsOne, ruRU = Slavic, koKR = OneForm, zhCN = OneForm, zhTW = OneForm }
local FORMS = { ruRU = 3, koKR = 1, zhCN = 1, zhTW = 1 }

local Form = RULES[GetLocale()] or TwoForms

--- How many forms a counted word has in a language (tests/locales.lua asks it of each file).
function GK.PluralForms(locale) return FORMS[locale] or 2 end

--- A count in words: GK.Plural(n, "%d kill", "%d kills"). The first English form is the key; a translation gives
--- every form of its language in a list, in the order of its rule above ({ "%d убийство", "%d убийства",
--- "%d убийств" }), or one line for a language that writes a count one way. A form may leave the number out, as
--- English "once" does.
function GK.Plural(n, one, other)
    local own = rawget(T, one)
    local form
    if type(own) == "table" then
        form = own[Form(n)] or own[#own]
    elseif type(own) == "string" then
        form = own
    else
        form = n == 1 and one or other
    end
    return (form:format(n))
end

--- "1st", "2nd", "23rd", "111th". A translation writes the one pattern of its language: T["%dth"] = "%d.".
function GK.Ordinal(n)
    local own = T["%dth"]
    if own ~= "%dth" then return own:format(n) end
    local tens = n % 100
    if tens >= 11 and tens <= 13 then return n .. "th" end
    local last = n % 10
    return n .. ((last == 1 and "st") or (last == 2 and "nd") or (last == 3 and "rd") or "th")
end

--- "Kari", "Kari and Lars", "Kari, Lars and Edvard". A translation sets the comma and the last pair.
function GK.AndList(items)
    local n = #items
    if n <= 1 then return items[1] or "" end
    return T["%s and %s"]:format(table.concat(items, T[", "], 1, n - 1), items[n])
end
