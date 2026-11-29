-- AutoArena page: one page in ClassicAPI's Settings window (AddOn Options, or
-- /aa), the frame preview and the slash word (CLASSICAPI_MASTER_REFERENCE
-- "Settings window").
local _, A = ...
local db = A.db

-- The preview: the frame with samples, to drag; it ends when the window closes.
-- In an arena the real frame is there to drag (out of combat): no samples.
function A.Preview(on)
    if A.previewing == on then return end
    if on and A.zone.arena then
        return A.Print("In an arena drag the enemy frame itself, out of combat.")
    end
    A.previewing = on
    A.Roster.Preview(on)
end
if SettingsPanel then SettingsPanel:HookScript("OnHide", function() A.Preview(false) end) end

local category
SettingsRegistrar:AddRegistrant(function()
    local layout
    category, layout = Settings.RegisterVerticalLayoutCategory("AutoArena")
    local function Section(text) layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text)) end
    local function Setting(key, label)
        return Settings.RegisterAddOnSetting(category, "AutoArena_" .. key, key, db, type(A.DEFAULTS[key]), label, A.DEFAULTS[key])
    end
    local function Switch(key, label, tip, parent)
        local setting = Setting(key, label)
        setting:SetValueChangedCallback(A.Frames.Apply)
        local row = Settings.CreateCheckbox(category, setting, tip)
        if parent then row:SetParentInitializer(parent, function() return db[parent.key] end) end
        row.key = key
        return row
    end
    local function Slider(key, label, lo, hi, parent)
        local setting = Setting(key, label)
        setting:SetValueChangedCallback(A.Frames.Apply)
        local options = Settings.CreateSliderOptions(lo, hi, 1)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
        local row = Settings.CreateSlider(category, setting, options)
        row:SetParentInitializer(parent, function() return db.show end)
    end
    layout:AddInitializer(CreateSettingsButtonInitializer("Preview frames", "Preview", function() A.Preview(not A.previewing) end,
        "The enemy frame with samples, to drag into place. It ends when this window closes.", true))
    local minimap = Setting("minimap", "Minimap button")
    minimap:SetValueChangedCallback(function() A.MinimapButton() end)
    Settings.CreateCheckbox(category, minimap,
        "A button on the minimap: click it for the enemy frame, Preview, sounds and callouts; right-click it for this page.")

    Section("Enemy frame")
    local show = Switch("show", "Show", "Show the other team's frame in an arena.")
    Switch("hideRealm", "Hide realm names", "Thandril, not Thandril-NZ.", show)
    Switch("yards", "Distance in yards", "How far each enemy in view is: green to 30 yards, gold to 60, orange beyond; grey when a wall or hill is between you.", show)
    Slider("width", "Width", 100, 320, show)
    Slider("height", "Height", 14, 48, show)
    Slider("text", "Text size", 8, 28, show)

    Section("Racial cooldowns")
    for _, r in ipairs(A.RACIALS) do
        local setting = Settings.RegisterAddOnSetting(category, "AutoArena_racial_" .. r[1], r[1], db.racials,
            Settings.VarType.Boolean, r[2] .. " (" .. string.gsub(r[1], "(%l)(%u)", "%1 %2") .. ")", true)
        setting:SetValueChangedCallback(A.Frames.Apply)
        Settings.CreateCheckbox(category, setting, "Its icon and cooldown beside the trinket on every enemy row.")
    end

    Section("Alerts")
    Switch("sounds", "Warning sounds", "The raid-warning sound with the stealth and ambush cards, and when an enemy drinks.")
    Switch("callouts", "Callouts to your team", "Says in your group's chat when an enemy falls to 25% and when one dies.")
    -- Rogues only: no other class can Sap (the player, 2026-11-27).
    Switch("sapClick", "Sap on click", "A left click on the stealth card casts Sap on him; your target stays."
        .. " Off: the click targets him."):AddShownPredicate(function() return select(2, UnitClass("player")) == "ROGUE" end)
    Settings.GetSetting("AutoArena_sapClick"):SetValueChangedCallback(function() A.Alerts.SapClick() end)
    Settings.RegisterAddOnCategory(category)
end)

function A.OpenPage()
    if category then Settings.OpenToCategory(category:GetID()) end
end

SLASH_AUTOARENA1 = "/aa"
SlashCmdList.AUTOARENA = function(msg)
    if string.lower(msg or "") == "sap" then return A.Alerts.SapCard() end
    A.OpenPage()
end
