local ADDON_NAME = "EspiHunterTools"
local _, class = UnitClass("player")
if class ~= "HUNTER" then
    return
end
if not (C_PetInfo and C_PetInfo.GetPetHappiness and C_SpellBook and C_SpellBook.IsSpellKnown) then
    print("|cffffd166Espi Hunter Tools:|r this client is missing the pet or spellbook APIs the addon needs, so it is disabled.")
    return
end

local CALL_PET = 883
local ASPECT_OF_THE_CHEETAH = 5118
local HAPPINESS_UNHAPPY = 1 -- red
local HAPPINESS_CONTENT = 2 -- yellow
local PANEL_WIDTH, PANEL_ONE_LINE, PANEL_TWO_LINES = 380, 34, 58
local DEFAULT_POINT = { "TOP", "UIParent", "CENTER", 0, 148 }

-- Older clients may not have the secret-value API. Treat nothing as secret there.
local isSecret = issecretvalue or function() return false end

local defaults = { scale = 1, sound = false, point = nil, macrosOffered = false }
local db = {}
local unlocked = false

local panel = CreateFrame("Frame", nil, UIParent)
panel:SetSize(PANEL_WIDTH, PANEL_ONE_LINE)
panel:SetFrameStrata("HIGH")
panel:SetClampedToScreen(true)
panel:SetMovable(true)
panel:EnableMouse(false)
panel:RegisterForDrag("LeftButton")
panel:Hide()

local background = panel:CreateTexture(nil, "BACKGROUND")
background:SetAllPoints()
background:SetColorTexture(0.04, 0.045, 0.055, 0.88)

local lines = {}
for index = 1, 2 do
    local line = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    line:SetPoint("TOP", 0, -8 - (index - 1) * 24)
    lines[index] = line
end

local RED = { 1, 0.38, 0.30 }
local YELLOW = { 1, 0.83, 0.40 }
local ORANGE = { 1, 0.50, 0.32 }

local warnings = {
    missing = { text = "No pet summoned", color = RED },
    dead = { text = "Your pet is dead", color = RED },
    content = { text = "Feed your pet - content (yellow)", color = YELLOW },
    unhappy = { text = "Feed your pet - unhappy (red)", color = ORANGE },
    cheetah = { text = "Drop Aspect of the Cheetah", color = RED },
    cheetahUnknown = { text = "Check Cheetah - buff data restricted", color = YELLOW },
}
local PREVIEW = { text = "Espi Hunter Tools - drag to move", color = YELLOW }

local function SetLine(line, warning)
    line:SetText(warning.text)
    line:SetTextColor(unpack(warning.color))
end

local function PlayAlertSound()
    if db.sound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
        PlaySound(SOUNDKIT.RAID_WARNING)
    end
end

local lastKey

local function HidePanel()
    lastKey = nil
    panel:Hide()
end

local function ShowPreview()
    SetLine(lines[1], PREVIEW)
    lines[2]:Hide()
    panel:SetHeight(PANEL_ONE_LINE)
    panel:Show()
end

local function ShowWarnings(petWarning, cheetahWarning)
    local first = petWarning or cheetahWarning
    if not first then
        HidePanel()
        return
    end

    local second = petWarning and cheetahWarning
    SetLine(lines[1], warnings[first])

    if second then
        SetLine(lines[2], warnings[second])
        lines[2]:Show()
    else
        lines[2]:Hide()
    end

    panel:SetHeight(second and PANEL_TWO_LINES or PANEL_ONE_LINE)

    -- Fade in and play the sound only when the set of warnings changes.
    local key = first .. "/" .. (second or "")
    local wasShown = panel:IsShown()
    if not wasShown or key ~= lastKey then
        if not wasShown and UIFrameFadeIn then
            UIFrameFadeIn(panel, 0.15, 0, 1)
        end
        PlayAlertSound()
    end
    lastKey = key
    panel:Show()
end

local function GetPetWarning(inCombat)
    local exists = UnitExists("pet")
    if isSecret(exists) then
        return
    end
    if not exists then
        if inCombat and C_SpellBook.IsSpellKnown(CALL_PET) then
            return "missing"
        end
        return
    end

    -- A dead pet only warns in combat; out of combat you can just revive it.
    local dead = UnitIsDead("pet")
    if isSecret(dead) then
        return
    end
    if dead then
        return inCombat and "dead" or nil
    end

    local happiness = C_PetInfo.GetPetHappiness()
    if isSecret(happiness) then
        return
    end
    if happiness == HAPPINESS_UNHAPPY then
        return "unhappy"
    elseif happiness == HAPPINESS_CONTENT then
        return "content"
    end
end

-- Aura data can be restricted in combat, so remember Cheetah's state from what we last could read:
-- the aura itself out of combat, and aspect casts (which stay readable) in combat. Casting another
-- aspect replaces Cheetah.
local OTHER_ASPECTS = {
    [13161] = true, -- Beast
    [13163] = true, -- Monkey
    [13159] = true, -- Pack
    [13165] = true, [14318] = true, [14319] = true, [14320] = true, -- Hawk
    [14321] = true, [14322] = true, [25296] = true, [27044] = true,
    [20043] = true, [20190] = true, [27045] = true, -- Wild
    [34074] = true, -- Viper
}
local cheetahOff = false -- true once we know Cheetah is not active

local function OnPlayerCast(spellID)
    if isSecret(spellID) then
        return false
    end
    if spellID == ASPECT_OF_THE_CHEETAH then
        cheetahOff = false
        return true
    elseif OTHER_ASPECTS[spellID] then
        cheetahOff = true
        return true
    end
    return false
end

-- Returns true/false when Cheetah's aura can be read, nil when the data is restricted.
local function ReadCheetahAura(inCombat)
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then
        return
    end
    -- A restricted lookup can fail or return an unreadable value. Treat either as unknown.
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, ASPECT_OF_THE_CHEETAH)
    if not ok or isSecret(aura) then
        return
    end
    if aura then
        return true
    end
    -- In combat a nil result may just mean the aura is hidden from us. Out of combat it means off.
    if inCombat and C_Secrets and C_Secrets.ShouldSpellAuraBeSecret
        and C_Secrets.ShouldSpellAuraBeSecret(ASPECT_OF_THE_CHEETAH) then
        return
    end
    return false
end

-- Reads the aura and remembers the result whenever it is readable, so we enter combat (and keep
-- going once data turns restricted) knowing whether Cheetah is on. Returns what ReadCheetahAura does.
local function UpdateCheetahState(inCombat)
    local active = ReadCheetahAura(inCombat)
    if active ~= nil then
        cheetahOff = not active
    end
    return active
end

local function GetCheetahWarning()
    local active = UpdateCheetahState(true)
    if active == true then
        return "cheetah"
    elseif active == nil and not cheetahOff then
        return "cheetahUnknown"
    end
end

local function Refresh()
    if unlocked then
        ShowPreview()
        return
    end

    -- No alerts while dead, on a flight path or in a vehicle.
    if UnitIsDeadOrGhost("player") or UnitOnTaxi("player") or UnitInVehicle("player") then
        HidePanel()
        return
    end

    local inCombat = InCombatLockdown()
    local cheetahWarning
    if C_SpellBook.IsSpellKnown(ASPECT_OF_THE_CHEETAH) then
        if inCombat then
            cheetahWarning = GetCheetahWarning()
        else
            UpdateCheetahState(false)
        end
    end
    ShowWarnings(GetPetWarning(inCombat), cheetahWarning)
end

-- Position, scale and lock state.
local function ApplyPosition()
    local point = db.point or DEFAULT_POINT
    panel:ClearAllPoints()
    panel:SetPoint(point[1], UIParent, point[3], point[4], point[5])
    panel:SetScale(db.scale or 1)
end

local function SetUnlocked(value)
    unlocked = value
    panel:EnableMouse(value)
    Refresh()
end

panel:SetScript("OnDragStart", function(self)
    if unlocked then
        self:StartMoving()
    end
end)
panel:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relativePoint, x, y = self:GetPoint()
    db.point = { point, "UIParent", relativePoint, x, y }
end)

local function Say(message)
    print("|cffffd166Espi Hunter Tools:|r " .. message)
end

local supportLinks = {
    { label = "Discord", value = "https://discord.gg/6QXzmaSjW" },
    { label = "Venmo", value = "https://venmo.com/u/Josh-Espinoza-18" },
    { label = "GitHub Sponsors", value = "https://github.com/sponsors/joshespi" },
    { label = "Bitcoin (BTC) address", value = "bc1q3742790fs0xe93nlcj3e4ta5m0fenykkt5euqq" },
}
local supportPanel
local SUPPORT_LIST_TOP = 58 -- distance from the panel top to the first label
local SUPPORT_ROW_HEIGHT = 48 -- label plus copy box

local function HighlightAll(box)
    box:HighlightText()
end

local function ClearHighlight(box)
    box:HighlightText(0, 0)
end

-- Keeps the box read-only: undo any user edit and reselect for copying.
local function RestoreValue(box, userInput)
    if userInput then
        box:SetText(box.value)
        box:HighlightText()
    end
end

-- A centered dialog window with a title bar and close button; Escape closes it.
local function CreatePanel(globalName, title, width, height)
    local frame = CreateFrame("Frame", globalName, UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(width, height)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true)
    frame.TitleText:SetText(title)
    table.insert(UISpecialFrames, globalName)
    return frame
end

local function ShowSupportLinks()
    if not supportPanel then
        supportPanel = CreatePanel("EspiHunterToolsSupportPanel", "Espi Hunter Tools Support",
            360, SUPPORT_LIST_TOP + 6 + #supportLinks * SUPPORT_ROW_HEIGHT)

        local instruction = supportPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        instruction:SetPoint("TOPLEFT", 16, -34)
        instruction:SetText("Click a field and press Ctrl+C (Cmd+C on Mac) to copy.")

        for index, link in ipairs(supportLinks) do
            local label = supportPanel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
            label:SetPoint("TOPLEFT", 16, -SUPPORT_LIST_TOP - (index - 1) * SUPPORT_ROW_HEIGHT)
            label:SetText(link.label)

            local box = CreateFrame("EditBox", nil, supportPanel, "InputBoxTemplate")
            box:SetSize(320, 20)
            box:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 6, -5)
            box:SetAutoFocus(false)
            box:SetText(link.value)
            box:SetCursorPosition(0)
            box.value = link.value
            box:SetScript("OnEditFocusGained", HighlightAll)
            box:SetScript("OnEditFocusLost", ClearHighlight)
            box:SetScript("OnTextChanged", RestoreValue)
            box:SetScript("OnEnterPressed", box.ClearFocus)
            box:SetScript("OnEscapePressed", box.ClearFocus)
        end
    end
    supportPanel:Show()
end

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
          { ids = { 13165, 14318, 14319, 14320, 14321, 14322, 25296 }, name = "Aspect of the Hawk" },
          { ids = { 5118 }, name = "Aspect of the Cheetah" },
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

-- Catches mistakes in the MACROS table itself, so it runs once at load and the result is kept.
local function GetMacroProblem(entry)
    if entry.name:sub(1, #MACRO_PREFIX) ~= MACRO_PREFIX or #entry.name > MACRO_NAME_LIMIT then
        return "macro '" .. entry.name .. "' needs a name starting with '" .. MACRO_PREFIX .. "' of "
            .. MACRO_NAME_LIMIT .. " characters or fewer."
    end
    local body = BuildMacroBody(entry)
    if body:find(SPELL_PLACEHOLDER) then
        return "macro '" .. entry.name .. "' uses a {spellN} with no matching spell."
    end
    if #body > MACRO_BODY_LIMIT then
        return "macro '" .. entry.name .. "' is longer than " .. MACRO_BODY_LIMIT .. " characters."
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
--   "missing", "changed" or "installed" (body: our macro text; index: the player's macro, if any).
local function GetMacroStatus(entry)
    if entry.problem then
        return "unavailable", entry.problem
    end
    local unknown = FirstUnknownSpell(entry)
    if unknown then
        return "unlearned", "learn " .. GetMacroSpellName(unknown) .. " first."
    end
    local body = BuildMacroBody(entry)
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

local function RefreshMacrosPanel()
    if not (macrosPanel and macrosPanel:IsShown()) then
        return
    end
    for _, row in ipairs(macrosPanel.rows) do
        local entry = row.entry
        local button = row.button
        local status, detail, body = GetMacroStatus(entry)
        row.body:SetText(body or BuildMacroBody(entry))
        if detail then
            row.name:SetTextColor(0.5, 0.5, 0.5)
            -- Chat messages start lowercase; the panel capitalizes them.
            row.desc:SetText(status == "unavailable" and "Unavailable: " .. detail or (detail:gsub("^%l", strupper)))
            row.desc:SetTextColor(0.5, 0.5, 0.5)
            button:SetText("Create")
            button:Disable()
        else
            row.name:SetTextColor(1, 0.82, 0)
            row.desc:SetText(entry.desc)
            row.desc:SetTextColor(1, 1, 1)
            if status == "installed" then
                button:SetText("Installed")
                button:Disable()
            else
                button:SetText(status == "changed" and "Update" or "Create")
                button:Enable()
            end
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
        -- Keep the player's icon; replace only the text.
        local _, icon = GetMacroInfo(index)
        local ok = pcall(EditMacro, index, entry.name, icon or entry.icon, body)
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

local function HandleMacrosCommand(argument)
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
local function MaybeOfferMacros()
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

SLASH_ESPIHUNTER1 = "/espihunter"
SLASH_ESPIHUNTER2 = "/eht"
SlashCmdList.ESPIHUNTER = function(input)
    local command, argument = strsplit(" ", strtrim((input or ""):lower()), 2)
    argument = argument and strtrim(argument)

    if command == "unlock" then
        SetUnlocked(true)
        Say("unlocked. Drag the alert, then type /espihunter lock.")
    elseif command == "lock" then
        SetUnlocked(false)
        Say("locked.")
    elseif command == "scale" then
        local scale = tonumber(argument)
        if scale and scale >= 0.5 and scale <= 2 then
            db.scale = scale
            panel:SetScale(scale)
            Say("scale set to " .. scale .. ".")
        else
            Say("usage: /espihunter scale 0.5-2")
        end
    elseif command == "sound" then
        if argument == "on" or argument == "off" then
            db.sound = argument == "on"
            Say("sound " .. argument .. ".")
        else
            Say("usage: /espihunter sound on|off")
        end
    elseif command == "reset" then
        db.point, db.scale, db.sound = defaults.point, defaults.scale, defaults.sound
        ApplyPosition()
        Say("position, scale and sound reset.")
    elseif command == "links" then
        ShowSupportLinks()
    elseif command == "macros" then
        HandleMacrosCommand(argument)
    else
        Say("commands: unlock, lock, scale <0.5-2>, sound on|off, reset, links, macros")
    end
end

-- Coalesce bursts of events (pet health, auras) into one refresh per frame.
local dirty = false
local throttle = CreateFrame("Frame")
throttle:Hide()
throttle:SetScript("OnUpdate", function(self)
    self:Hide()
    dirty = false
    Refresh()
end)

local function QueueRefresh()
    if not dirty then
        dirty = true
        throttle:Show()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_DEAD")
events:RegisterEvent("PLAYER_ALIVE")
events:RegisterEvent("PLAYER_UNGHOST")
events:RegisterEvent("PLAYER_CONTROL_LOST")
events:RegisterEvent("PLAYER_CONTROL_GAINED")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterUnitEvent("UNIT_PET", "player")
events:RegisterUnitEvent("UNIT_HEALTH", "pet")
events:RegisterUnitEvent("UNIT_HAPPINESS", "pet")
events:RegisterUnitEvent("UNIT_AURA", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterUnitEvent("UNIT_ENTERED_VEHICLE", "player")
events:RegisterUnitEvent("UNIT_EXITED_VEHICLE", "player")
-- Events with their own handling. Every other registered event just queues a refresh.
local eventHandlers = {}

function eventHandlers.UNIT_SPELLCAST_SUCCEEDED(_, _, spellID)
    if OnPlayerCast(spellID) then
        QueueRefresh()
    end
end

function eventHandlers.ADDON_LOADED(addonName)
    if addonName ~= ADDON_NAME then
        return
    end
    EspiHunterToolsDB = EspiHunterToolsDB or {}
    db = EspiHunterToolsDB
    for key, value in pairs(defaults) do
        if db[key] == nil then
            db[key] = value
        end
    end
    ApplyPosition()
    events:UnregisterEvent("ADDON_LOADED")
end

function eventHandlers.PLAYER_ENTERING_WORLD()
    MaybeOfferMacros()
    QueueRefresh()
end

events:SetScript("OnEvent", function(_, event, ...)
    local handler = eventHandlers[event]
    if handler then
        handler(...)
    else
        QueueRefresh()
    end
end)
