-- The languages' files (Locales/<locale>.lua) against the code: what words the code asks the table for, and whether a
-- file holds only lines of that table, keeps every %s and %d of the English, and translates nothing the code no
-- longer says. tests/run.lua runs it on every file the TOC loads. A translator runs it to start or bring up to date
-- a file of their own, from the repository's folder:
--   lua5.1 tests/locales.lua ruRU > Locales/ruRU.lua.new
-- prints the file: what is already translated, and every other line commented out with its English.
local M = {}

-- The game's languages, as GetLocale names them. English is the code itself: no file.
M.LOCALES = { deDE = true, esES = true, esMX = true, frFR = true, itIT = true, koKR = true, ptBR = true,
    ruRU = true, zhCN = true, zhTW = true }

-- ---------------------------------------------------------------------------
-- Reading Lua: strings and names, comments left out
-- ---------------------------------------------------------------------------
--- The tokens of a Lua 5.1 source: { kind = "string" | "name" | "other", text, value (a string's), line }.
function M.Lex(src)
    local out, i, line, n = {}, 1, 1, #src
    local function Skip(j)                    -- move to j, counting the lines passed
        local _, breaks = src:sub(i, j - 1):gsub("\n", "")
        line, i = line + breaks, j
    end
    while i <= n do
        local s = src:find("[^ \t\r\n]", i)
        if not s then break end
        Skip(s)
        local c = src:sub(i, i)
        local eq = src:match("^%[(=*)%[", i)
        if src:sub(i, i + 1) == "--" then
            local long = src:match("^%-%-%[(=*)%[", i)
            local e
            if long then
                local _, close = src:find("]" .. long .. "]", i, true)
                e = (close or n) + 1
            else
                e = (src:find("\n", i, true) or n) + 1
            end
            Skip(e)
        elseif c == '"' or c == "'" then
            local j = i + 1
            while j <= n do
                local d = src:sub(j, j)
                if d == "\\" then j = j + 2
                elseif d == c or d == "\n" then break
                else j = j + 1 end
            end
            local text = src:sub(i, j)
            local ok, value = pcall(function() return assert(loadstring("return " .. text))() end)
            out[#out + 1] = { kind = "string", text = text, value = ok and value or nil, line = line }
            Skip(j + 1)
        elseif eq then
            local _, close = src:find("]" .. eq .. "]", i, true)
            close = close or n
            local text = src:sub(i, close)
            out[#out + 1] = { kind = "string", text = text, value = assert(loadstring("return " .. text))(), line = line }
            Skip(close + 1)
        elseif c:match("[%a_]") then
            local word = src:match("^[%w_]+", i)
            out[#out + 1] = { kind = "name", text = word, line = line }
            Skip(i + #word)
        elseif c:match("%d") then
            Skip(i + #src:match("^[%w%.]+", i))
        else
            local op = src:match("^%.%.%.?", i) or c      -- .. and ... one token each: no dot before a field's name
            out[#out + 1] = { kind = "other", text = op, line = line }
            Skip(i + #op)
        end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- What the code asks for
-- ---------------------------------------------------------------------------
--- Is token i the name of a function being defined ("function GK.Plural(", "local function Plural(")?
local function Defined(tok, i)
    local j = i - 1
    while j >= 2 and tok[j].text == "." and tok[j - 1].kind == "name" do j = j - 2 end
    return j >= 1 and tok[j].text == "function"
end

--- The words the code asks the table for, in the order it asks: T["..."] and GK.L["..."], and every count it makes
--- (GK.Plural(n, "%d kill", "%d kills"), under any local name ending in Plural). Returns the keys in order, a map
--- [key] = { file, line, other (a count's English for more than one) }, and what could not be read. files: paths, or
--- { name, text } for code that is no file.
function M.Keys(files)
    local order, keys, bad = {}, {}, {}
    local function Add(key, file, line, other)
        local had = keys[key]
        if not had then
            had = { file = file, line = line }
            keys[key] = had
            order[#order + 1] = key
        elseif other and had.other and had.other ~= other then
            bad[#bad + 1] = ("%s:%d: %q counts two ways (%q, and %q at %s:%d)"):format(file, line, key, other,
                had.other, had.file, had.line)
        end
        -- A line is asked as a count or as a line, never both: a count's translation is a list of its forms, which a
        -- line asked plain would draw as a table.
        local at = ("%s:%d"):format(file, line)
        if other then
            if had.plain then
                bad[#bad + 1] = ("%s: %q is a count here and a plain line at %s; a count's translation is a list"):format(
                    at, key, had.plain)
            end
            had.other, had.count = had.other or other, had.count or at
        else
            if had.count then
                bad[#bad + 1] = ("%s: %q is a plain line here and a count at %s; a count's translation is a list"):format(
                    at, key, had.count)
            end
            had.plain = had.plain or at
        end
    end
    for _, file in ipairs(files) do
        local text
        if type(file) == "table" then
            file, text = file[1], file[2]
        else
            local f = assert(io.open(file, "rb"))
            text = f:read("*a")
            f:close()
        end
        local tok = M.Lex(text)
        for i, t in ipairs(tok) do
            local nxt, before = tok[i + 1], tok[i - 1]
            -- the table by its local name T, or as GK.L
            local isTable = t.kind == "name" and ((t.text == "T" and not (before and before.text == "."))
                or (t.text == "L" and before and before.text == "." and tok[i - 2] and tok[i - 2].text == "GK"))
            if isTable and nxt and nxt.text == "[" then
                local key, close = tok[i + 2], tok[i + 3]
                if key and key.kind == "string" and close and close.text == "]" then Add(key.value, file, key.line) end
            elseif t.kind == "name" and t.text:match("Plural$") and nxt and nxt.text == "(" and not Defined(tok, i) then
                -- the first argument is the count, to the first comma outside brackets; then the two forms
                local j, depth = i + 2, 0
                while tok[j] and not (depth == 0 and (tok[j].text == "," or tok[j].text == ")")) do
                    if tok[j].text == "(" or tok[j].text == "[" or tok[j].text == "{" then depth = depth + 1
                    elseif tok[j].text == ")" or tok[j].text == "]" or tok[j].text == "}" then depth = depth - 1 end
                    j = j + 1
                end
                local one, comma, other, close = tok[j + 1], tok[j + 2], tok[j + 3], tok[j + 4]
                if tok[j] and tok[j].text == "," and one and one.kind == "string" and comma and comma.text == ","
                        and other and other.kind == "string" and close and close.text == ")" then
                    Add(one.value, file, one.line, other.value)
                else
                    bad[#bad + 1] = ("%s:%d: a count whose words are not two strings: %s(...)"):format(file, t.line, t.text)
                end
            end
        end
    end
    return order, keys, bad
end

--- The TOC's files: the code (no Libs), and the languages' files by their locale.
function M.FromToc(toc)
    local f = assert(io.open(toc or "Grudgekeeper.toc", "rb"))
    local code, langs = {}, {}
    for line in f:read("*a"):gmatch("[^\r\n]+") do
        local path = line:match("^%s*([^#%s][^\r\n]-)%s*$")
        if path then
            path = path:gsub("\\", "/")
            local locale = path:match("^Locales/(%a%a%a%a)%.lua$")
            if locale then langs[#langs + 1] = { locale = locale, path = path }
            elseif path:match("%.lua$") and not path:match("^Libs/") then code[#code + 1] = path end
        end
    end
    f:close()
    return code, langs
end

-- ---------------------------------------------------------------------------
-- A language's file
-- ---------------------------------------------------------------------------
local TYPE = { d = "d", i = "d", s = "s", f = "f", g = "f", e = "f", x = "x", X = "x", c = "c", q = "s" }

--- The values a format string takes, in order: { types }, and for "%2$s" the positions they stand at.
function M.Specs(s)
    local types, places = {}, {}
    for digits, dollar, conv in s:gsub("%%%%", ""):gmatch("%%(%d*)(%$?)[%-+ #0]*%d*%.?%d*(%a)") do
        types[#types + 1] = TYPE[conv] or conv
        places[#places + 1] = dollar == "$" and tonumber(digits) or false
    end
    return types, places
end

--- What is wrong with a translation's specifiers, or nil. english: the key, or for a count the English for more.
--- mayDrop: a count's form may leave the number out, as "once" does.
local function SpecProblem(english, words, mayDrop)
    local want = M.Specs(english)
    local types, places = M.Specs(words)
    if #types == 0 and (mayDrop or #want == 0) then return nil end
    local positional = places[1]
    for k = 1, #places do
        if (places[k] and true) ~= (positional and true) then return "mixes %1$s with plain %s" end
    end
    if not positional then
        if #types ~= #want then return ("has %d values to fill, the English %d"):format(#types, #want) end
        for k = 1, #want do
            if types[k] ~= want[k] then return ("value %d is %%%s, the English %%%s"):format(k, types[k], want[k]) end
        end
        return nil
    end
    local used = {}
    for k, p in ipairs(places) do
        if not want[p] then return ("has %%%d$, the English only %d values"):format(p, #want) end
        if types[k] ~= want[p] then return ("%%%d$ is %%%s, the English %%%s"):format(p, types[k], want[p]) end
        used[p] = true
    end
    for p = 1, #want do
        if not used[p] then return ("leaves out value %d"):format(p) end
    end
    return nil
end

--- Load a language's file as the game would for a client in `as`, with nothing in reach but GetLocale and the
--- table: { [key] = words } of what it set, or nil and why. A second line for one key is an error here.
function M.Run(src, name, as)
    local chunk, why = loadstring(src, "@" .. name)
    if not chunk then return nil, "does not load: " .. tostring(why) end
    local set, twice = {}, nil
    local L = setmetatable({}, {
        __index = function(_, k) error(("reads T[%q]: a file only writes lines"):format(tostring(k)), 2) end,
        __newindex = function(_, k, v)
            if set[k] ~= nil then twice = twice or k end
            set[k] = v
        end })
    local GK = setmetatable({}, {
        __index = function(_, k)
            if k == "L" then return L end
            error("reads GK." .. tostring(k) .. ": a file only writes lines of GK.L", 2)
        end,
        __newindex = function(_, k) error("sets GK." .. tostring(k), 2) end })
    local env = setmetatable({ GetLocale = function() return as end }, {
        __index = function(_, k) error("uses " .. tostring(k) .. ": a file has only GetLocale and GK.L", 2) end,
        __newindex = function(_, k) error("sets the global " .. tostring(k), 2) end })
    setfenv(chunk, env)
    local ok, err = pcall(chunk, "Grudgekeeper", GK)
    if not ok then return nil, tostring(err) end
    if twice then return nil, ("translates %q twice"):format(twice) end
    return set
end

--- Every problem with a language's file: { "name: what" }. keys from M.Keys; forms: how many forms a count has in
--- that language (GK.PluralForms).
function M.Check(src, name, locale, keys, forms)
    local out = {}
    local function Bad(what) out[#out + 1] = name .. ": " .. what end
    if not M.LOCALES[locale] then Bad(("%q is none of the game's languages"):format(tostring(locale))) return out end
    local other, why = M.Run(src, name, locale == "deDE" and "frFR" or "deDE")
    if not other then Bad(why) return out end
    if next(other) then Bad(("sets lines in another language's game too: it must begin with " ..
        "if GetLocale() ~= %q then return end"):format(locale)) end
    local set
    set, why = M.Run(src, name, locale)
    if not set then Bad(why) return out end
    local sorted = {}
    for key in pairs(set) do sorted[#sorted + 1] = key end
    table.sort(sorted, function(a, b) return tostring(a) < tostring(b) end)
    for _, key in ipairs(sorted) do
        local words, known = set[key], type(key) == "string" and keys[key]
        if type(key) ~= "string" then
            Bad(("a line whose English is not a string: %s"):format(tostring(key)))
        elseif not known then
            Bad(("%q: the code no longer says this (or never did): take the line out"):format(key))
        elseif known.other then
            local list = type(words) == "table" and words or (forms == 1 and { words }) or nil
            if not list then
                Bad(("%q is a count: give its %d forms as a list, { ... }"):format(key, forms))
            elseif #list ~= forms then
                Bad(("%q is a count: %d forms in this language, the line has %d"):format(key, forms, #list))
            else
                for k = 1, #list do
                    local form = list[k]
                    if type(form) ~= "string" or form == "" then
                        Bad(("%q: form %d is not words"):format(key, k))
                    else
                        local p = SpecProblem(known.other, form, true)
                        if p then Bad(("%q: form %d %s"):format(key, k, p)) end
                    end
                end
            end
        elseif type(words) ~= "string" or words == "" then
            Bad(("%q: the translation is not words"):format(key))
        else
            local p = SpecProblem(key, words, false)
            if p then Bad(("%q %s"):format(key, p)) end
        end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- A translator's file, started or brought up to date
-- ---------------------------------------------------------------------------
--- A string as a Lua literal on one line: the bytes as they are, but for quotes, backslashes and control characters.
local function Quote(s)
    return '"' .. s:gsub('[%c"\\]', function(c)
        if c == '"' or c == "\\" then return "\\" .. c end
        if c == "\n" then return "\\n" end
        return ("\\%03d"):format(c:byte())
    end) .. '"'
end
M.Quote = Quote

--- The file for a language: what `have` translates (from M.Run), and every other line of the code commented out with
--- its English, grouped by the file that first asks for it. Lines the code no longer says are left out.
function M.Template(locale, order, keys, have, forms)
    have = have or {}
    local out = {
        "-- Grudgekeeper in " .. locale .. ". A line is T[\"English\"] = \"your words\"; a line that begins with -- is not",
        "-- translated yet and shows in English. Keep every %s and %d (CONTRIBUTING.md).",
        ("if GetLocale() ~= %q then return end"):format(locale),
        "local _, GK = ...",
        "local T = GK.L",
    }
    local file
    for _, key in ipairs(order) do
        local k = keys[key]
        if k.file ~= file then
            file = k.file
            out[#out + 1] = ""
            out[#out + 1] = "-- " .. file
        end
        local words, lead = have[key], ""
        if words == nil then
            lead = "--"
            if k.other then
                words = {}
                for i = 1, forms do words[i] = (i == 1 and forms > 1) and key or k.other end
            else
                words = key
            end
        end
        if type(words) == "table" then
            local parts = {}
            for i, w in ipairs(words) do parts[i] = Quote(w) end
            words = "{ " .. table.concat(parts, ", ") .. " }"
        else
            words = Quote(words)
        end
        out[#out + 1] = ("%sT[%s] = %s"):format(lead, Quote(key), words)
    end
    return table.concat(out, "\n") .. "\n"
end

-- Run by itself: print the file for the language named.
if arg and arg[0] and arg[0]:match("locales%.lua$") then
    local locale = arg[1]
    if not M.LOCALES[locale or ""] then
        io.stderr:write("lua5.1 tests/locales.lua <locale>: one of deDE esES esMX frFR itIT koKR ptBR ruRU zhCN zhTW\n")
        os.exit(1)
    end
    local code = M.FromToc()
    local order, keys = M.Keys(code)
    -- how many forms a count has, from the addon's own rules (Core/Locale.lua)
    GetLocale = function() return locale end
    local GK = {}
    assert(loadfile("Core/Locale.lua"))("Grudgekeeper", GK)
    local forms = GK.PluralForms(locale)
    local have
    local f = io.open("Locales/" .. locale .. ".lua", "rb")
    if f then
        have = M.Run(f:read("*a"), "Locales/" .. locale .. ".lua", locale)
        f:close()
    end
    io.write(M.Template(locale, order, keys, have, forms))
end

return M
