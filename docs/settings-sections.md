# Companion settings sections

Companion voice or theme addons can keep their configuration inside Grudgekeeper's
options. This API only hosts settings: it does not replace Grudgekeeper's voices,
sounds or visuals.

Declare `## Dependencies: Grudgekeeper` in your addon's TOC. Register at file load,
before the player first opens Grudgekeeper's options. No Grudgekeeper file edits
are needed. Feature-detect the API when supporting older versions.

```lua
local api = GrudgekeeperAPI
if api and api.RegisterSettingsSection then
    local ok, reason = api.RegisterSettingsSection({
        id = "ExampleCompanion:General",
        title = "Example companion",
        create = function(parent)
            local text = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            text:SetPoint("TOPLEFT", 10, -10)
            parent.status = text
            -- Build unprotected controls here. Keep settings in your own SavedVariables.
        end,
        refresh = function(parent)
            parent.status:SetText("Companion settings")
        end,
    })
    if not ok then
        print("Example companion settings: " .. reason)
    end
end
```

`GrudgekeeperAPI.RegisterSettingsSection(def)` returns `true`, or `nil, reason`.
IDs are case-sensitive `AddonName:SectionName`, using letters, digits, `_`, `-`
or `.` on either side of the colon. Use a stable ID, not a translated title.
Titles must be nonblank plain text of at most 60 bytes (no control characters or
WoW markup). `create` is required; `refresh` is optional. Definitions are copied
at registration. Duplicate IDs are rejected; duplicate titles remain separate
pages selected by ID.

Sections appear in registration order under **ADDONS** in the scrollable options
chapter list, not as ledger tabs. The existing search finds their titles;
custom controls are not indexed. Built-in setting searches are unchanged.
`GrudgekeeperAPI.OpenSettingsSection(id)` opens a registered page, returning
`true`, or `nil, reason` for an unknown ID.

`create(parent)` runs once, on first selection, with a hidden, full-size content
frame beneath Grudgekeeper's title. Populate that frame; no return value is used.
`refresh(parent)` runs when selected, when options are shown again, and when
Grudgekeeper settings change while that page is visible. Use `HookScript` on the
parent's `OnShow` / `OnHide` for visibility-specific work; its normal frame
visibility follows selection, closing the ledger, and leaving options.
Callbacks must not throw, change selection, or hide/reparent the supplied frame.
Options can open during combat: do not create protected controls.

The first options open freezes registration for the session. A later call
returns `nil, "settings already built; register before the first options open"`;
it never changes the menu. A load-on-demand companion must register its section
from an earlier-loading bootstrap, then load its controls inside `create`.
There is no unregister or replacement API; `/reload` starts a new registry.
