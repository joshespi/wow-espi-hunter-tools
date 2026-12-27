local ADDON_NAME, ns = ...
local _, class = UnitClass("player")
if class ~= "HUNTER" then
    return
end
local function Say(message)
    print("|cffffd166Espi Hunter Tools:|r " .. message)
end

if not (C_PetInfo and C_PetInfo.GetPetHappiness and C_SpellBook and C_SpellBook.IsSpellKnown) then
    Say("this client is missing the pet or spellbook APIs the addon needs, so it is disabled.")
    return
end

local CALL_PET = 883
local ASPECT_OF_THE_CHEETAH = 5118
local HAWK_RANKS = { 13165, 14318, 14319, 14320, 14321, 14322, 25296, 27044 }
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

-- Not UIFrameFadeIn, which shares a frame list with Blizzard's UI.
local fadeIn = panel:CreateAnimationGroup()
local fadeInAlpha = fadeIn:CreateAnimation("Alpha")
fadeInAlpha:SetFromAlpha(0)
fadeInAlpha:SetToAlpha(1)
fadeInAlpha:SetDuration(0.15)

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

local lastFirst, lastSecond -- the warnings on screen; nil whenever the panel is hidden

local function IsNewWarning(warning)
    return warning and warning ~= lastFirst and warning ~= lastSecond
end

local function HidePanel()
    lastFirst, lastSecond = nil, nil
    fadeIn:Stop()
    panel:Hide()
end

local function SetContent(first, second)
    SetLine(lines[1], first)
    if second then
        SetLine(lines[2], second)
        lines[2]:Show()
    else
        lines[2]:Hide()
    end
    panel:SetHeight(second and PANEL_TWO_LINES or PANEL_ONE_LINE)
end

local function ShowPreview()
    SetContent(PREVIEW)
    panel:Show()
end

local function ShowWarnings(petWarning, cheetahWarning)
    local first = petWarning or cheetahWarning
    if not first then
        HidePanel()
        return
    end

    local second = petWarning and cheetahWarning
    SetContent(warnings[first], second and warnings[second])

    -- Play the sound only when a warning is added, not when one clears.
    if IsNewWarning(first) or IsNewWarning(second) then
        PlayAlertSound()
    end
    lastFirst, lastSecond = first, second

    if not panel:IsShown() then
        panel:Show()
        fadeIn:Play() -- after Show, since animations do not run on a hidden frame
    end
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

-- Coalesce bursts of events (pet health, auras) into one refresh per frame.
local throttle = CreateFrame("Frame")
throttle:Hide()

local function QueueRefresh()
    throttle:Show()
end

-- Aura data can be restricted in combat, so remember Cheetah's state from what we last could read:
-- the aura itself out of combat, and aspect casts (which stay readable) in combat. Casting another
-- aspect replaces Cheetah.
local OTHER_ASPECTS = {
    [13161] = true, -- Beast
    [13163] = true, -- Monkey
    [13159] = true, -- Pack
    [20043] = true, [20190] = true, [27045] = true, -- Wild
    [34074] = true, -- Viper
}
for _, spellID in ipairs(HAWK_RANKS) do
    OTHER_ASPECTS[spellID] = true
end
local cheetahOn -- last known state: true, false, or nil when we have never been able to tell

-- While the aura is unreadable we cannot see Cheetah being cancelled, so an alert based on the last
-- known state shows for a few seconds instead of staying up for the whole fight.
local CHEETAH_ALERT_SECONDS = 5
local cheetahAlertEnds -- when that alert expires; nil until it starts

local function OnPlayerCast(spellID)
    if isSecret(spellID) then
        return false
    end
    if spellID == ASPECT_OF_THE_CHEETAH then
        cheetahOn = true
        cheetahAlertEnds = nil -- newly cast, so alert again
        return true
    elseif OTHER_ASPECTS[spellID] then
        cheetahOn = false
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

-- Runs on every refresh, in or out of combat and even while alerts are hidden, and remembers any
-- readable result, so we enter combat (and keep going once data turns restricted) knowing whether
-- Cheetah is on. Returns what ReadCheetahAura returned.
local function TrackCheetah(inCombat)
    local active = ReadCheetahAura(inCombat)
    if active ~= nil then
        cheetahOn = active
    end
    if not inCombat then
        cheetahAlertEnds = nil
    end
    return active
end

local function GetCheetahWarning(inCombat, active)
    if not (inCombat and cheetahOn and C_SpellBook.IsSpellKnown(ASPECT_OF_THE_CHEETAH)) then
        return
    end
    if active == nil then
        local now = GetTime()
        if not cheetahAlertEnds then
            cheetahAlertEnds = now + CHEETAH_ALERT_SECONDS
            C_Timer.After(CHEETAH_ALERT_SECONDS + 0.1, QueueRefresh)
        end
        if now >= cheetahAlertEnds then
            return
        end
    end
    return "cheetah"
end

local function Refresh()
    local inCombat = InCombatLockdown()
    local cheetahActive = TrackCheetah(inCombat) -- before the early returns, so the state stays current

    if unlocked then
        ShowPreview()
        return
    end

    -- No alerts while dead, on a flight path or in a vehicle.
    if UnitIsDeadOrGhost("player") or UnitOnTaxi("player") or UnitInVehicle("player") then
        HidePanel()
        return
    end

    ShowWarnings(GetPetWarning(inCombat), GetCheetahWarning(inCombat, cheetahActive))
end

throttle:SetScript("OnUpdate", function(self)
    self:Hide()
    Refresh()
end)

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

local supportLinks = {
    { label = "Discord", value = "https://discord.gg/6QXzmaSjW" },
    { label = "Venmo", value = "https://venmo.com/u/Josh-Espinoza-18" },
    { label = "GitHub Sponsors", value = "https://github.com/sponsors/joshespi" },
    { label = "Bitcoin (BTC) address", value = "bc1q3742790fs0xe93nlcj3e4ta5m0fenykkt5euqq" },
}
local supportPanel
local SUPPORT_LIST_TOP = 58 -- distance from the panel top to the first label
local SUPPORT_ROW_HEIGHT = 48 -- label plus copy box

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

-- A centered dialog window with a title bar and close button; Escape closes it. Starts hidden, so
-- the caller's first Show() runs OnShow.
local function CreatePanel(globalName, title, width, height)
    local frame = CreateFrame("Frame", globalName, UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(width, height)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true)
    frame.TitleText:SetText(title)
    table.insert(UISpecialFrames, globalName)
    frame:Hide()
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
            box:SetScript("OnEditFocusGained", box.HighlightText)
            box:SetScript("OnEditFocusLost", ClearHighlight)
            box:SetScript("OnTextChanged", RestoreValue)
            box:SetScript("OnEnterPressed", box.ClearFocus)
            box:SetScript("OnEscapePressed", box.ClearFocus)
        end
    end
    supportPanel:Show()
end

-- Shared with Macros.lua, which loads next and adds HandleMacrosCommand and MaybeOfferMacros. Both can
-- be missing if the addon was updated while the game was running.
ns.enabled = true
ns.Say, ns.isSecret, ns.CreatePanel = Say, isSecret, CreatePanel
ns.CALL_PET, ns.ASPECT_OF_THE_CHEETAH, ns.HAWK_RANKS = CALL_PET, ASPECT_OF_THE_CHEETAH, HAWK_RANKS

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
        if ns.HandleMacrosCommand then
            ns.HandleMacrosCommand(argument)
        else
            Say("the macros feature did not load. Restart the game, then try again.")
        end
    else
        Say("commands: unlock, lock, scale <0.5-2>, sound on|off, reset, links, macros")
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

function eventHandlers.PLAYER_DEAD()
    cheetahOn = false -- death removes aspects, and we may not be able to read that
    QueueRefresh()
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
    QueueRefresh() -- first, so a macros error cannot block the alerts
    if ns.MaybeOfferMacros then
        ns.MaybeOfferMacros(db)
    end
end

events:SetScript("OnEvent", function(_, event, ...)
    local handler = eventHandlers[event]
    if handler then
        handler(...)
    else
        QueueRefresh()
    end
end)
