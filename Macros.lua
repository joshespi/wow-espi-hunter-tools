local _, ns = ...
-- EspiHunterTools.lua loads first and leaves this unset when the addon is disabled (not a Hunter,
-- or missing APIs).
if not ns.enabled then
    return
end

local Say, isSecret, CreatePanel = ns.Say, ns.isSecret, ns.CreatePanel
local CALL_PET, ASPECT_OF_THE_CHEETAH, HAWK_RANKS = ns.CALL_PET, ns.ASPECT_OF_THE_CHEETAH, ns.HAWK_RANKS

-- Ready-made macros. The addon only touches macros named with MACRO_PREFIX; the names are a
-- public contract, since renaming one orphans players' existing copies. Each entry lists the
-- spells it needs; "{spellN}" in a body is replaced with the client's localized name for
-- spells[N].ids[1] (English name as fallback). Every listed spell must be known before the
-- macro can be created. "icon" is optional (question mark by default).
local MACRO_PREFIX = "EHT "
local MACRO_NAME_LIMIT = 16
local MACRO_BODY_LIMIT = 255
local DEFAULT_MACRO_ICON = "INV_MISC_QUESTIONMARK"
local SPELL_PLACEHOLDER = "{spell(%d*)}" -- also matches a bare "{spell}", which validation rejects
local MACROS = {
    { key = "mark", name = "EHT Mark",
      desc = "Send pet and cast Hunter's Mark",
      spells = { { ids = { 1130, 14323, 14324, 14325 }, name = "Hunter's Mark" } },
      body = "#showtooltip {spell1}\n/petattack\n/cast {spell1}" },
    { key = "aspect", name = "EHT Aspect",
      desc = "Hawk in combat, Cheetah out of combat",
      spells = {
          { ids = HAWK_RANKS, name = "Aspect of the Hawk" },
          { ids = { ASPECT_OF_THE_CHEETAH }, name = "Aspect of the Cheetah" },
      },
      body = "#showtooltip\n/cast [combat] !{spell1}\n/cast [nocombat] !{spell2}" },
    { key = "trap", name = "EHT Trap",
      desc = "Set pet passive and cast Freezing Trap",
      spells = { { ids = { 1499, 14310, 14311 }, name = "Freezing Trap" } },
      body = "#showtooltip {spell1}\n/petpassive\n/cast {spell1}" },
    { key = "pet", name = "EHT Pet",
      desc = "Pet attacks; hold Shift to call it back",
      spells = { { ids = { CALL_PET }, name = "Call Pet" } }, -- not cast, only required
      body = "/petattack [nomod:shift]\n/petfollow [mod:shift]" },
    { key = "mend", name = "EHT Mend",
      desc = "Revive Pet if dead or missing, otherwise Mend Pet",
      spells = {
          { ids = { 136, 3111, 3661, 3662, 13542, 13543, 13544 }, name = "Mend Pet" },
          { ids = { 982 }, name = "Revive Pet" },
      },
      body = "#showtooltip\n/cast [@pet,dead][nopet] {spell2}; {spell1}" },
}
local macrosPanel
local MACRO_LIST_TOP = 34 -- distance from the panel top to the first macro name
local MACRO_ROW_HEIGHT = 84 -- name, description and three lines of macro text

local HAS_MACRO_API = GetMacroIndexByName and GetMacroInfo and GetNumMacros and CreateMacro and EditMacro

local function GetMacroSpellName(spell)
    local spellID = spell.ids[1]
    local name
    if C_Spell and C_Spell.GetSpellName then
        name = C_Spell.GetSpellName(spellID)
    elseif GetSpellInfo then
        name = GetSpellInfo(spellID)
    end
    if type(name) ~= "string" or isSecret(name) or name == "" then
        return spell.name
    end
    return name
end

local function BuildMacroBody(entry)
    return (entry.body:gsub(SPELL_PLACEHOLDER, function(number)
        local spell = entry.spells[tonumber(number) or 0]
        return spell and GetMacroSpellName(spell)
    end))
end

local function IsMacroSpellKnown(spell)
    for _, spellID in ipairs(spell.ids) do
        if C_SpellBook.IsSpellKnown(spellID) then
            return true
        end
    end
    return false
end

-- Returns the first of the entry's spells the player does not know, or nil if all are known.
local function FirstUnknownSpell(entry)
    for _, spell in ipairs(entry.spells) do
        if not IsMacroSpellKnown(spell) then
            return spell
        end
    end
end

-- Runs once at load. GetMacroStatus checks length, since localized spell names may not be ready yet.
local function GetMacroProblem(entry)
    if entry.name:sub(1, #MACRO_PREFIX) ~= MACRO_PREFIX or #entry.name > MACRO_NAME_LIMIT then
        return "macro '" .. entry.name .. "' needs a name starting with '" .. MACRO_PREFIX .. "' of "
            .. MACRO_NAME_LIMIT .. " characters or fewer."
    end
    if BuildMacroBody(entry):find(SPELL_PLACEHOLDER) then
        return "macro '" .. entry.name .. "' uses a {spellN} with no matching spell."
    end
end

for _, entry in ipairs(MACROS) do
    entry.icon = entry.icon or DEFAULT_MACRO_ICON
    entry.problem = GetMacroProblem(entry)
    if entry.problem then
        Say(entry.problem)
    end
end

-- Returns status, detail, body, index. Status is one of:
--   "unavailable" (detail: what is wrong with the entry), "unlearned" (detail: what to learn),
--   "missing", "changed" or "installed" (index: the player's macro, if any).
-- body is always our macro text.
local function GetMacroStatus(entry)
    local body = BuildMacroBody(entry)
    if entry.problem then
        return "unavailable", entry.problem, body
    end
    if #body > MACRO_BODY_LIMIT then
        return "unavailable", "macro '" .. entry.name .. "' is longer than " .. MACRO_BODY_LIMIT .. " characters.", body
    end
    local unknown = FirstUnknownSpell(entry)
    if unknown then
        return "unlearned", "learn " .. GetMacroSpellName(unknown) .. " first.", body
    end
    local index = GetMacroIndexByName(entry.name)
    if not index or index == 0 then
        return "missing", nil, body
    end
    local _, _, current = GetMacroInfo(index)
    -- Compare without trailing whitespace in case the client stores a final newline.
    if strtrim(current or "") ~= strtrim(body) then
        return "changed", nil, body, index
    end
    return "installed", nil, body, index
end

local function FindMacro(key)
    for _, entry in ipairs(MACROS) do
        if entry.key == key then
            return entry
        end
    end
end

local BUTTON_STATES = {
    unavailable = { text = "Create", enabled = false },
    unlearned = { text = "Create", enabled = false },
    missing = { text = "Create", enabled = true },
    changed = { text = "Update", enabled = true },
    installed = { text = "Installed", enabled = false },
}

local function RefreshMacrosPanel()
    if not (macrosPanel and macrosPanel:IsShown()) then
        return
    end
    for _, row in ipairs(macrosPanel.rows) do
        local entry = row.entry
        local button = row.button
        local status, detail, body = GetMacroStatus(entry)
        row.body:SetText(body)
        if detail then
            row.name:SetTextColor(0.5, 0.5, 0.5)
            -- Chat messages start lowercase; the panel capitalizes them.
            row.desc:SetText(status == "unavailable" and "Unavailable: " .. detail or (detail:gsub("^%l", strupper)))
            row.desc:SetTextColor(0.5, 0.5, 0.5)
        else
            row.name:SetTextColor(1, 0.82, 0)
            row.desc:SetText(entry.desc)
            row.desc:SetTextColor(1, 1, 1)
        end
        local state = BUTTON_STATES[status]
        button:SetText(state.text)
        if state.enabled then
            button:Enable()
        else
            button:Disable()
        end
    end
end

local function InstallMacro(entry, confirmed)
    if InCombatLockdown() then
        Say("macros can't be created or changed in combat. Try again after the fight.")
        return
    end
    local status, detail, body, index = GetMacroStatus(entry)
    if detail then
        Say(detail)
        return
    end

    if status == "installed" then
        Say("macro '" .. entry.name .. "' is already installed.")
    elseif status == "changed" then
        if not confirmed then
            StaticPopup_Show("ESPIHUNTERTOOLS_UPDATE_MACRO", entry.name, nil, entry)
            return
        end
        -- Replace only the text; nil leaves the name and the player's icon as they are.
        local ok = pcall(EditMacro, index, nil, nil, body)
        if ok then
            Say("updated macro '" .. entry.name .. "'.")
        else
            Say("could not update macro '" .. entry.name .. "'.")
        end
    else
        local _, numCharacter = GetNumMacros()
        local maxCharacter = MAX_CHARACTER_MACROS or 18
        if (numCharacter or 0) >= maxCharacter then
            Say("your character-specific macro tab is full (" .. maxCharacter .. "/" .. maxCharacter
                .. "). Delete one in /macro, then try again.")
            return
        end
        local ok, newIndex = pcall(CreateMacro, entry.name, entry.icon, body, true)
        if ok and newIndex and newIndex ~= 0 then
            Say("created macro '" .. entry.name .. "'. Drag it from the macro window (/macro) to your action bar.")
            if PickupMacro then
                PickupMacro(newIndex)
            end
        else
            Say("could not create macro '" .. entry.name .. "'.")
        end
    end
    RefreshMacrosPanel()
end

-- Registers a Yes/No dialog with the settings every addon popup shares. onAccept gets the
-- dialog's (self, data) arguments.
local function DefineYesNoPopup(name, text, onAccept)
    StaticPopupDialogs[name] = {
        text = text,
        button1 = YES or "Yes",
        button2 = NO or "No",
        OnAccept = onAccept,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

DefineYesNoPopup("ESPIHUNTERTOOLS_UPDATE_MACRO",
    "Replace the text of your '%s' macro with the Espi Hunter Tools version? Your edits to it will be lost.",
    function(_, entry)
        InstallMacro(entry, true)
    end)

local function ListMacros()
    for _, entry in ipairs(MACROS) do
        local status, detail = GetMacroStatus(entry)
        local text = status == "unavailable" and "unavailable"
            or detail
            or status == "installed" and "installed"
            or status == "changed" and "differs from ours, create to update"
            or "not created"
        Say(entry.key .. " - " .. entry.name .. ": " .. entry.desc .. " (" .. text .. ")")
    end
end

local function OnMacroButtonClick(button)
    InstallMacro(button.entry)
end

local function ShowMacrosPanel()
    if not macrosPanel then
        macrosPanel = CreatePanel("EspiHunterToolsMacrosPanel", "Espi Hunter Tools Macros",
            400, MACRO_LIST_TOP + 6 + #MACROS * MACRO_ROW_HEIGHT)
        macrosPanel.rows = {}

        for index, entry in ipairs(MACROS) do
            local top = -MACRO_LIST_TOP - (index - 1) * MACRO_ROW_HEIGHT
            local row = { entry = entry }

            row.name = macrosPanel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
            row.name:SetPoint("TOPLEFT", 16, top)
            row.name:SetText(entry.name)

            row.desc = macrosPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            row.desc:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
            row.desc:SetWidth(270)
            row.desc:SetJustifyH("LEFT")

            row.body = macrosPanel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
            row.body:SetPoint("TOPLEFT", row.desc, "BOTTOMLEFT", 6, -4)
            row.body:SetWidth(264)
            row.body:SetJustifyH("LEFT")

            row.button = CreateFrame("Button", nil, macrosPanel, "UIPanelButtonTemplate")
            row.button:SetSize(90, 22)
            row.button:SetPoint("TOPRIGHT", -16, top + 2)
            row.button.entry = entry
            row.button:SetScript("OnClick", OnMacroButtonClick)

            macrosPanel.rows[index] = row
        end

        -- Refresh on macro edits and on newly learned spells, but only while the panel is open.
        macrosPanel:SetScript("OnShow", function(self)
            self:RegisterEvent("UPDATE_MACROS")
            self:RegisterEvent("SPELLS_CHANGED")
        end)
        macrosPanel:SetScript("OnHide", function(self)
            self:UnregisterEvent("UPDATE_MACROS")
            self:UnregisterEvent("SPELLS_CHANGED")
        end)
        macrosPanel:SetScript("OnEvent", RefreshMacrosPanel)
    end
    macrosPanel:Show()
    RefreshMacrosPanel()
end

function ns.HandleMacrosCommand(argument)
    if not HAS_MACRO_API then
        Say("this client is missing the macro APIs this feature needs, so /espihunter macros is disabled.")
        return
    end
    local subcommand, key = strsplit(" ", argument or "", 2)
    key = key and strtrim(key)
    if not subcommand or subcommand == "" then
        ShowMacrosPanel()
    elseif subcommand == "list" then
        ListMacros()
    elseif subcommand == "create" and key and key ~= "" then
        local entry = FindMacro(key)
        if entry then
            InstallMacro(entry)
        else
            Say("no macro named '" .. key .. "'. Type /espihunter macros list.")
        end
    else
        Say("usage: /espihunter macros [list | create <key>]")
    end
end

DefineYesNoPopup("ESPIHUNTERTOOLS_OFFER_MACROS",
    "Espi Hunter Tools can create ready-made macros for you. Open the macros window now?\n\n"
        .. "You can open it any time with /eht macros.",
    function()
        ShowMacrosPanel()
    end)

-- Offer the macros panel once per account, the first time a catalog macro can be created.
-- Waits (without marking the offer as made) while in combat or until a macro's spell is learned.
function ns.MaybeOfferMacros(db)
    if db.macrosOffered or not HAS_MACRO_API or InCombatLockdown() then
        return
    end
    for _, entry in ipairs(MACROS) do
        if GetMacroStatus(entry) == "missing" then
            if StaticPopup_Show("ESPIHUNTERTOOLS_OFFER_MACROS") then
                db.macrosOffered = true
            end
            return
        end
    end
end
