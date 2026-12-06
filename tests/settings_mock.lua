-- Frame visibility and scripts for the real Options.lua renderer; no game layout or template emulation.
local M = {}

function M.install(GK)
    local oldCreate = CreateFrame
    local frames, methods = {}, {}
    local function visible(f)
        return f.shown and (not f.parent or visible(f.parent))
    end
    function methods:IsShown() return self.shown end
    function methods:IsVisible() return visible(self) end
    function methods:RunScript(name, ...)
        for _, fn in ipairs(self.scripts[name] or {}) do fn(self, ...) end
    end
    function methods:SetScript(name, fn) self.scripts[name] = { fn } end
    function methods:HookScript(name, fn)
        self.scripts[name] = self.scripts[name] or {}
        table.insert(self.scripts[name], fn)
    end
    function methods:SetShown(on)
        local before = {}
        for _, f in ipairs(frames) do before[f] = visible(f) end
        self.shown = on and true or false
        for _, f in ipairs(frames) do
            if before[f] ~= visible(f) then f:RunScript(visible(f) and "OnShow" or "OnHide") end
        end
    end
    function methods:Show() self:SetShown(true) end
    function methods:Hide() self:SetShown(false) end
    function methods:SetText(text)
        local changed = self.text ~= text
        self.text = text
        if changed then self:RunScript("OnTextChanged") end
    end
    function methods:GetText() return self.text end
    function methods:GetStringWidth() return #(self.text or "") * 7 end
    methods.GetUnboundedStringWidth = methods.GetStringWidth
    function methods:GetFrameLevel() return 1 end
    function methods:GetWidth() return self.width or 570 end
    function methods:GetHeight() return self.height or 440 end
    function methods:SetWidth(w) self.width = w end
    function methods:SetHeight(h) self.height = h end
    function methods:SetSize(w, h) self.width, self.height = w, h end
    function methods:SetPoint(...) self.point = { ... } end
    function methods:SetScrollChild(child) self.scrollChild = child end
    function methods:GetVerticalScroll() return self.scroll or 0 end
    function methods:SetVerticalScroll(offset) self.scroll = offset end
    function methods:SetChecked(on) self.checked = on end
    function methods:SetupMenu(fn) self.menu = fn end
    function methods:OverrideText(text) self.text = text end
    function methods:IsMouseOver() return false end
    function methods:ClearFocus() self:RunScript("OnEditFocusLost") end
    local object = { __index = function(_, key)
        if methods[key] then return methods[key] end
        if key:match("^Set%u") or key == "EnableMouse" or key == "ClearAllPoints" then
            return function() end
        end
    end }
    local function new(parent, kind)
        local f = setmetatable({ parent = parent, kind = kind, shown = true, scripts = {} }, object)
        frames[#frames + 1] = f
        return f
    end
    function methods:CreateTexture() return new(self, "Texture") end
    function methods:CreateFontString() return new(self, "FontString") end
    _G.CreateFrame = function(kind, _, parent, template)
        local f = new(parent, kind)
        f.template = template
        return f
    end
    local ledger = new()
    ledger:Hide()
    local options = new(ledger)
    function GK.SetFont() end
    function GK.LedgerSettingsPage() return options end
    function GK.ShowLedgerSettings() options:Show() ledger:Show() end
    return {
        ledger = ledger, options = options, frames = frames,
        restore = function() _G.CreateFrame = oldCreate end,
    }
end

return M
