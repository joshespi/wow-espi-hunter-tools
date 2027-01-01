local _, ns = ...
-- EspiHunterTools.lua loads first and leaves this unset when the addon is disabled (not a Hunter,
-- or missing APIs).
if not ns.enabled then
    return
end

local GetSetting, SetSetting, LIMITS, SOUNDS = ns.GetSetting, ns.SetSetting, ns.LIMITS, ns.SOUNDS

local SWITCHES = {
    { key = "warnPet", label = "Missing or dead pet" },
    { key = "warnContent", label = "Pet content (yellow)" },
    { key = "warnUnhappy", label = "Pet unhappy (red)" },
    { key = "warnCheetah", label = "Aspect of the Cheetah in combat" },
    { key = "warnAmmo", label = "Low ammo" },
    { key = "sound", label = "Play a sound" },
}
local STEPPERS = {
    { key = "ammoLevel", label = "Warn below %d ammo", step = 50 },
    { key = "scale", label = "Alert size: %.1f", step = 0.1 },
}
local PANEL_WIDTH = 320
local LIST_TOP = 32 -- distance from the panel top to the first row
local ROW_HEIGHT = 28
local BUTTON_WIDTH, BUTTON_GAP = 90, 9

local settingsPanel

local function RefreshSettingsPanel()
    if not (settingsPanel and settingsPanel:IsShown()) then
        return
    end
    for _, box in ipairs(settingsPanel.switches) do
        box:SetChecked(GetSetting(box.key))
    end
    for _, stepper in ipairs(settingsPanel.steppers) do
        local value, limits = GetSetting(stepper.key), LIMITS[stepper.key]
        stepper.text:SetText(stepper.label:format(value))
        stepper.minus:SetEnabled(value > limits.min)
        stepper.plus:SetEnabled(value < limits.max)
    end
    local sound = ns.GetChosenSound()
    settingsPanel.soundButton:SetText(sound and sound.label or "None")
    settingsPanel.soundButton:SetEnabled(#SOUNDS > 1)
    settingsPanel.lockButton:SetText(ns.IsUnlocked() and "Lock" or "Unlock")
end

local function OnSwitchClick(box)
    SetSetting(box.key, box:GetChecked() and true or false)
end

local function OnStepClick(button)
    local limits = LIMITS[button.key]
    local value = GetSetting(button.key) + button.step
    value = math.floor(value * 100 + 0.5) / 100 -- adding 0.1 repeatedly drifts
    SetSetting(button.key, math.min(limits.max, math.max(limits.min, value)))
end

local function OnSoundClick()
    local _, index = ns.GetChosenSound()
    SetSetting("soundChoice", SOUNDS[(index or 0) % #SOUNDS + 1].key)
    ns.PlayChosenSound() -- a preview, so it plays even while alert sounds are off
end

local function CreateButton(text, width, onClick)
    local button = CreateFrame("Button", nil, settingsPanel, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

local function CreateSwitch(switch, top)
    local box = CreateFrame("CheckButton", nil, settingsPanel, "UICheckButtonTemplate")
    box:SetSize(24, 24)
    box:SetPoint("TOPLEFT", 14, top)
    box.key = switch.key
    box:SetScript("OnClick", OnSwitchClick)

    local label = settingsPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("LEFT", box, "RIGHT", 4, 0)
    label:SetText(switch.label)
    return box
end

local function CreateStepper(stepper, top)
    local text = settingsPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 18, top - 5)

    local plus = CreateButton("+", 26, OnStepClick)
    plus:SetPoint("TOPRIGHT", -16, top)
    plus.key, plus.step = stepper.key, stepper.step

    local minus = CreateButton("-", 26, OnStepClick)
    minus:SetPoint("RIGHT", plus, "LEFT", -4, 0)
    minus.key, minus.step = stepper.key, -stepper.step

    return { key = stepper.key, label = stepper.label, text = text, minus = minus, plus = plus }
end

local function BuildSettingsPanel()
    local rows = #SWITCHES + #STEPPERS + 2 -- plus two rows of buttons
    settingsPanel = ns.CreatePanel("EspiHunterToolsSettingsPanel", "Espi Hunter Tools",
        PANEL_WIDTH, LIST_TOP + 14 + rows * ROW_HEIGHT)
    -- Below the default alert position, so the window does not cover a test alert.
    settingsPanel:ClearAllPoints()
    settingsPanel:SetPoint("TOP", UIParent, "CENTER", 0, 80)
    settingsPanel.switches, settingsPanel.steppers = {}, {}

    local row = 0
    local function NextRow()
        row = row + 1
        return -LIST_TOP - (row - 1) * ROW_HEIGHT
    end

    for index, switch in ipairs(SWITCHES) do
        local top = NextRow()
        settingsPanel.switches[index] = CreateSwitch(switch, top)
        if switch.key == "sound" then -- the sound choice sits beside its switch
            settingsPanel.soundButton = CreateButton("", 120, OnSoundClick)
            settingsPanel.soundButton:SetPoint("TOPRIGHT", -16, top - 1)
        end
    end

    for index, stepper in ipairs(STEPPERS) do
        settingsPanel.steppers[index] = CreateStepper(stepper, NextRow())
    end

    local function AddButton(column, top, text, onClick)
        local button = CreateButton(text, BUTTON_WIDTH, onClick)
        button:SetPoint("TOPLEFT", 16 + (column - 1) * (BUTTON_WIDTH + BUTTON_GAP), top)
        return button
    end

    local top = NextRow() - 4
    settingsPanel.lockButton = AddButton(1, top, "Unlock", function()
        ns.SetUnlocked(not ns.IsUnlocked())
    end)
    AddButton(2, top, "Test", ns.StartTest)
    AddButton(3, top, "Reset", ns.ResetSettings)

    -- These open windows of their own in the same place, so close this one first.
    top = NextRow() - 4
    AddButton(1, top, "Macros", function()
        settingsPanel:Hide()
        ns.RunMacrosCommand("")
    end)
    AddButton(2, top, "Links", function()
        settingsPanel:Hide()
        ns.ShowSupportLinks()
    end)
end

function ns.ShowSettingsPanel()
    if not settingsPanel then
        BuildSettingsPanel()
    end
    settingsPanel:Show()
    RefreshSettingsPanel()
end

ns.RefreshSettingsPanel = RefreshSettingsPanel
