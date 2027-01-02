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

local defaults = {
    scale = 1,
    sound = false,
    soundChoice = "raid", -- a key in SOUNDS
    -- "point" is saved too. It is nil, meaning DEFAULT_POINT, until the player drags the panel.
    warnPet = true, -- missing or dead
    warnContent = true,
    warnUnhappy = true,
    warnCheetah = true,
    warnAmmo = true,
    ammoLevel = 200,
    macrosOffered = false,
}
local LIMITS = {
    scale = { min = 0.5, max = 2 },
    ammoLevel = { min = 50, max = 2000, whole = true },
}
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
    missing = { text = "No pet summoned", color = RED, setting = "warnPet" },
    dead = { text = "Your pet is dead", color = RED, setting = "warnPet" },
    content = { text = "Feed your pet - content (yellow)", color = YELLOW, setting = "warnContent" },
    unhappy = { text = "Feed your pet - unhappy (red)", color = ORANGE, setting = "warnUnhappy" },
    cheetah = { text = "Drop Aspect of the Cheetah", color = RED, setting = "warnCheetah" },
    ammoLow = { text = "Low ammo", color = YELLOW, setting = "warnAmmo", ammoSeverity = 1 },
    ammoOut = { text = "Out of ammo", color = RED, setting = "warnAmmo", ammoSeverity = 2 },
}
local PREVIEW = { text = "Espi Hunter Tools - drag to move", color = YELLOW }

local function SetLine(line, warning)
    line:SetText(warning.text)
    line:SetTextColor(unpack(warning.color))
end

-- The sounds a player can choose, in menu order. Keys are saved, so do not rename them.
local SOUNDS = {}
for _, sound in ipairs({
    { key = "raid", label = "Raid warning", kit = "RAID_WARNING" },
    { key = "ready", label = "Ready check", kit = "READY_CHECK" },
    { key = "alarm", label = "Alarm clock", kit = "ALARM_CLOCK_WARNING_3" },
    { key = "quest", label = "Quest log", kit = "IG_QUEST_LOG_OPEN" },
}) do
    -- Leave out sounds this client lacks.
    if SOUNDKIT and SOUNDKIT[sound.kit] then
        table.insert(SOUNDS, sound)
    end
end

local function FindSound(key)
    for index, sound in ipairs(SOUNDS) do
        if sound.key == key then
            return sound, index
        end
    end
end

-- Returns the chosen sound and its index in SOUNDS, or the first available sound (normally the raid
-- warning) if this client lacks the choice. The sound is nil only when SOUNDS is empty.
local function GetChosenSound()
    local sound, index = FindSound(db.soundChoice)
    if sound then
        return sound, index
    end
    return SOUNDS[1], 1
end

local function PlayChosenSound()
    local sound = GetChosenSound()
    if sound then
        PlaySound(SOUNDKIT[sound.kit])
    end
end

local function PlayAlertSound()
    if db.sound then
        PlayChosenSound()
    end
end

local lastFirst, lastSecond -- the warnings on screen; nil whenever the panel is hidden

-- Ammo warnings hide in combat and come back after, so they alert once per shortage instead of each
-- time they appear. This is the worst ammoSeverity shown since ammo was last at or above the warning level.
local ammoAlerted = 0

-- Records an ammo warning as alerted. Returns whether the warning is new and should play the sound.
local function RecordWarning(warning)
    if not warning then
        return false
    end
    local severity = warnings[warning].ammoSeverity
    if severity then
        local isNew = severity > ammoAlerted
        ammoAlerted = math.max(ammoAlerted, severity)
        return isNew
    end
    return warning ~= lastFirst and warning ~= lastSecond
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

-- Shows at most two warnings, in the order pet, Cheetah, ammo.
local function ShowWarnings(petWarning, cheetahWarning, ammoWarning)
    local first = petWarning or cheetahWarning or ammoWarning
    if not first then
        HidePanel()
        return
    end

    local second = (petWarning and cheetahWarning) or ((petWarning or cheetahWarning) and ammoWarning)
    SetContent(warnings[first], second and warnings[second])

    -- Play the sound only when a warning is added, not when one clears. Check both, since the check
    -- also records ammo warnings as shown.
    local firstIsNew, secondIsNew = RecordWarning(first), RecordWarning(second)
    if firstIsNew or secondIsNew then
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

-- nil when the client has no ammo slot, which turns the ammo warning off.
local hasAmmoSlot, AMMO_SLOT = pcall(GetInventorySlotInfo, "AmmoSlot")
if not hasAmmoSlot then
    AMMO_SLOT = nil
end
local RANGED_SLOT = 18
local WEAPON_CLASS = 2
local AMMO_WEAPONS = { [2] = true, [3] = true, [18] = true } -- bow, gun, crossbow (not thrown)
local GetItemInfoInstant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant

-- Returns whether the slot could be read, then the value (nil for an empty slot).
local function ReadInventory(reader, slot)
    local ok, value = pcall(reader, "player", slot)
    if not ok or isSecret(value) then
        return false
    end
    return true, value
end

local function UsesAmmo()
    local readable, weaponID = ReadInventory(GetInventoryItemID, RANGED_SLOT)
    if not (readable and weaponID and GetItemInfoInstant) then
        return false
    end
    local _, _, _, _, _, classID, subclassID = GetItemInfoInstant(weaponID)
    return classID == WEAPON_CLASS and AMMO_WEAPONS[subclassID] or false
end

-- Returns the equipped ammo count, or nil when it does not matter or cannot be read.
local function ReadAmmoCount()
    -- Needing a readable weapon first also means the inventory has loaded, so an empty ammo slot
    -- just after login is really empty.
    if not (AMMO_SLOT and UsesAmmo()) then
        return
    end
    local readable, ammoID = ReadInventory(GetInventoryItemID, AMMO_SLOT)
    if not readable then
        return
    end
    if not ammoID then
        return 0 -- some clients report a count of 1 for an empty slot, so trust the item ID
    end
    local _, count = ReadInventory(GetInventoryItemCount, AMMO_SLOT)
    return count
end

local function GetAmmoWarning(inCombat)
    local count = ReadAmmoCount()
    if not count then
        return
    end
    if count >= db.ammoLevel then
        ammoAlerted = 0
    elseif count == 0 then
        return "ammoOut"
    elseif not inCombat then
        return "ammoLow"
    end
end

-- Drops a warning the player has switched off.
local function IfEnabled(warning)
    if warning and db[warnings[warning].setting] then
        return warning
    end
end

local TEST_SECONDS = 5
local activeTest -- a table unique to the running test, so an older test's timer cannot end a newer one

local function EndTest()
    activeTest = nil
    HidePanel() -- also forgets the samples, so a real warning that follows still plays its sound
end

local function Refresh()
    local inCombat = InCombatLockdown()
    local cheetahActive = TrackCheetah(inCombat) -- before the early returns, so the state stays current

    if activeTest then
        if not inCombat then
            ShowWarnings("dead", "cheetah")
            return
        end
        EndTest()
    end

    if unlocked then
        ShowPreview()
        return
    end

    -- No alerts while dead, on a flight path or in a vehicle.
    if UnitIsDeadOrGhost("player") or UnitOnTaxi("player") or UnitInVehicle("player") then
        HidePanel()
        return
    end

    ShowWarnings(IfEnabled(GetPetWarning(inCombat)), IfEnabled(GetCheetahWarning(inCombat, cheetahActive)),
        IfEnabled(GetAmmoWarning(inCombat)))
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
    panel:SetScale(db.scale)
end

-- Settings.lua adds RefreshSettingsPanel. It can be missing, and nothing here depends on it.
local function RedrawSettingsPanel()
    if ns.RefreshSettingsPanel then
        ns.RefreshSettingsPanel()
    end
end

local function SetUnlocked(value)
    unlocked = value
    panel:EnableMouse(value)
    Refresh()
    RedrawSettingsPanel()
end

local function StartTest()
    if InCombatLockdown() then
        Say("can't show a test alert in combat. Try again after the fight.")
        return
    end
    HidePanel() -- so the samples count as new and play the sound
    local thisTest = {}
    activeTest = thisTest
    Refresh()
    C_Timer.After(TEST_SECONDS, function()
        if activeTest == thisTest then
            EndTest()
            QueueRefresh()
        end
    end)
    if not db.sound then
        Say("showing a test alert. Sound is off; type /espihunter sound on to hear it.")
    end
end

local function IsValidSetting(key, value)
    if type(value) ~= type(defaults[key]) then
        return false
    end
    local limits = LIMITS[key]
    if not limits then
        return true
    end
    return value >= limits.min and value <= limits.max and (not limits.whole or value % 1 == 0)
end

local ANCHORS = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true,
    LEFT = true, CENTER = true, RIGHT = true,
    BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local function IsValidPoint(point)
    return type(point) == "table" and ANCHORS[point[1]] and ANCHORS[point[3]]
        and type(point[4]) == "number" and type(point[5]) == "number"
end

-- Replaces missing or damaged saved values with their defaults. Unknown keys are left alone.
local function LoadSettings()
    if type(EspiHunterToolsDB) ~= "table" then
        EspiHunterToolsDB = {}
    end
    db = EspiHunterToolsDB
    for key, value in pairs(defaults) do
        if not IsValidSetting(key, db[key]) then
            db[key] = value
        end
    end
    if not IsValidPoint(db.point) then
        db.point = nil
    end
    ApplyPosition()
end

local function ApplySettings()
    ApplyPosition()
    QueueRefresh()
    RedrawSettingsPanel()
end

local function GetSetting(key)
    return db[key]
end

-- Saves and applies one setting. Returns false, changing nothing, if the value is not valid.
local function SetSetting(key, value)
    if not IsValidSetting(key, value) then
        return false
    end
    db[key] = value
    ApplySettings()
    return true
end

local function ResetSettings()
    for key, value in pairs(defaults) do
        if key ~= "macrosOffered" then
            db[key] = value
        end
    end
    db.point = nil
    ApplySettings()
    Say("all settings reset.")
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

local function RunMacrosCommand(argument)
    if ns.HandleMacrosCommand then
        ns.HandleMacrosCommand(argument)
    else
        Say("the macros feature did not load. Restart the game, then try again.")
    end
end

-- Shared with Macros.lua, which loads next and adds HandleMacrosCommand and MaybeOfferMacros, and with
-- Settings.lua, which adds ShowSettingsPanel and RefreshSettingsPanel. All of these can be missing if
-- the addon was updated while the game was running.
ns.enabled = true
ns.Say, ns.isSecret, ns.CreatePanel = Say, isSecret, CreatePanel
ns.CALL_PET, ns.ASPECT_OF_THE_CHEETAH, ns.HAWK_RANKS = CALL_PET, ASPECT_OF_THE_CHEETAH, HAWK_RANKS
ns.LIMITS, ns.SOUNDS = LIMITS, SOUNDS
ns.GetSetting, ns.SetSetting, ns.ResetSettings = GetSetting, SetSetting, ResetSettings
ns.GetChosenSound, ns.PlayChosenSound = GetChosenSound, PlayChosenSound
ns.IsUnlocked, ns.SetUnlocked = function() return unlocked end, SetUnlocked
ns.StartTest, ns.ShowSupportLinks, ns.RunMacrosCommand = StartTest, ShowSupportLinks, RunMacrosCommand

-- Joined with "||", which chat prints as "|". A single "|" starts an escape code, such as "|r".
local function SoundKeys()
    local keys = {}
    for index, sound in ipairs(SOUNDS) do
        keys[index] = sound.key
    end
    return table.concat(keys, "||")
end

local function RangeText(key)
    return LIMITS[key].min .. "-" .. LIMITS[key].max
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
        if SetSetting("scale", scale) then
            Say("scale set to " .. scale .. ".")
        else
            Say("usage: /espihunter scale " .. RangeText("scale"))
        end
    elseif command == "sound" then
        local sound = FindSound(argument)
        if argument == "on" or argument == "off" then
            SetSetting("sound", argument == "on")
            Say("sound " .. argument .. ".")
        elseif sound then
            SetSetting("soundChoice", sound.key)
            SetSetting("sound", true)
            Say("sound on: " .. sound.label .. ".")
        else
            Say("usage: /espihunter sound on||off||" .. SoundKeys())
        end
    elseif command == "ammo" then
        local level = tonumber(argument)
        if SetSetting("ammoLevel", level) then
            Say("low ammo warning set to below " .. level .. ".")
        else
            Say("usage: /espihunter ammo " .. RangeText("ammoLevel"))
        end
    elseif command == "test" then
        StartTest()
    elseif command == "reset" then
        ResetSettings()
    elseif command == "links" then
        ShowSupportLinks()
    elseif command == "macros" then
        RunMacrosCommand(argument)
    elseif command == "" and ns.ShowSettingsPanel then
        ns.ShowSettingsPanel()
    else
        Say("commands: help, test, unlock, lock, scale <" .. RangeText("scale") .. ">, sound on||off||" .. SoundKeys()
            .. ", ammo <" .. RangeText("ammoLevel") .. ">, reset, links, macros."
            .. (ns.ShowSettingsPanel and " Type /eht alone for the settings window." or ""))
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
-- Ammo and equipment changes. Registering an event the client lacks is an error, so guard each one.
pcall(events.RegisterUnitEvent, events, "UNIT_INVENTORY_CHANGED", "player")
pcall(events.RegisterEvent, events, "PLAYER_EQUIPMENT_CHANGED")
pcall(events.RegisterEvent, events, "BAG_UPDATE_DELAYED")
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
    LoadSettings()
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
