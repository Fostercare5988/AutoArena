-- AutoArena alerts: the stealth card, the ambush card, the drinking alert, the
-- callouts to your team, and the enemy pets (with the owners their totems and
-- pets lead to).
local _, A = ...
local db = A.db
local R = A.Roster
local AL, P = {}, {}
A.Alerts, A.Pets = AL, P

-- The warning card: icon, title, the enemy and how far; a click targets him. The
-- stealth card stands while you see a hidden enemy and goes when you no longer do
-- (the player, 2026-11-27: "often I play with no sound or my attention is
-- elsewhere... make the popup go away if we cant see the enemy, and make it
-- appear WHENEVER we see them"). Seeing is the game showing him to you: any
-- distance, any wall; AutoBG's card follows the same rule. With several, the
-- newest seen is on the card and the next takes his place when he goes. The
-- ambush card shows for 4.5 s over it, with a 3 s gap per enemy so a Sap is never
-- held back, then the stealth card comes back if you still see one.
local card = A.Card("AutoArena_AlertCard", -180)
local warnedAt = {}
local function Quiet(key)
    local now = GetTime()
    if warnedAt[key] and now - warnedAt[key] < 3 then return true end
    warnedAt[key] = now
end
-- The card shows the hiding spell's own icon; these when it is not known.
local STEALTH_ICON = { STEALTH = "Ability_Stealth", VANISH = "Ability_Vanish", PROWL = "Ability_Ambush",
    MELD = "Ability_Ambush", ["INVIS POT"] = "INV_Potion_25", CLOAK = "INV_Misc_Cape_18", INVIS = "INV_Potion_25" }
local function Colored(name, class)
    local cc = class and RAID_CLASS_COLORS[class]
    return (cc and string.format("|cff%02x%02x%02x", cc.r * 255, cc.g * 255, cc.b * 255) or "") .. A.StripRealm(name) .. "|r"
end
local seen, onCard = {}, nil
local function Line(e)
    local yards = e.guid and A.Yards(e.guid)
    return Colored(e.name, e.class) .. " is stealthed " .. (yards and math.floor(yards + 0.5) .. " yd away" or "nearby")
end
local function Hold(e)
    onCard = e
    if not e then return card:Hide() end
    e.onCardAs = e.stealth
    local icon = e.stealthSpell and select(3, GetSpellInfo(e.stealthSpell))
    card:Warn("|cffff4040" .. e.stealth .. "|r", Line(e), icon or "Interface\\Icons\\" .. (STEALTH_ICON[e.stealth] or "Ability_Stealth"),
        e.name, e.guid, A.StripRealm(e.name) .. " is stealthed near me", true)
    -- Sap on click, a Rogue's choice (the player, 2026-11-27: off by default, as
    -- other classes cannot Sap): cast on his GUID, your target kept
    -- (### frame:SetAttribute, verb "spell", C_Spell.CastAtUnit).
    if e.guid and db.sapClick and select(2, UnitClass("player")) == "ROGUE" then
        card:SetAttribute("type1", "spell")
        card:SetAttribute("spell1", "Sap")
    end
end
-- The switch changed: the card on screen follows it.
function AL.SapClick() if onCard then Hold(onCard) end end
-- /aa sap: Sap on the enemy on the stealth card, your target kept (the player,
-- 2026-11-27: "that very thing on a Keybind"). With "/abg sap" one macro serves
-- arenas, battlegrounds and the open world; quiet with no card, as the other line may have one.
function AL.SapCard()
    if onCard and onCard.guid then C_Spell.CastAtUnit("Sap", onCard.guid) end
end
card.after = function() if not onCard then Hold(seen[#seen]) end end
-- Called on every change of an enemy's stealth, view or death (Tracking.lua's Draw).
function AL.Detect(e)
    local on = not e.sample and e.stealth and e.visible and not e.dead and true or nil
    if on == e.detected then
        if on and onCard == e and e.onCardAs ~= e.stealth then Hold(e) end -- Stealth became Vanish
        return
    end
    e.detected = on
    if on then
        A.Log("card", e.name .. " " .. e.stealth)
        seen[#seen + 1] = e
        -- An ambush card on screen keeps its 4.5 s; this one follows it (card.after).
        if not card.timer then Hold(e) end
        if db.sounds then PlaySound("RaidWarning") end
    else
        -- Shifted by hand: table.remove stops shrinking a table grown by
        -- t[#t + 1] on Lua 5.0 (wowlua.py, seen in play).
        for i = #seen, 1, -1 do
            if seen[i] == e then
                for j = i, #seen do seen[j] = seen[j + 1] end
            end
        end
        if onCard == e then Hold(seen[#seen]) end
    end
end
-- His yards on the card, written when the whole yard changes (the distance look).
function AL.DetectYards(e)
    if onCard == e then card.line:SetText(Line(e)) end
end
-- An enemy who leaves the roster leaves the card.
function AL.Undetect(e)
    e.stealth = nil
    AL.Detect(e)
end
-- A hidden enemy's spell on you or your group (a Sap, an opener).
function AL.Ambush(e, spell, target)
    if Quiet((e.guid or e.name) .. "!") then return end
    local spellName, _, icon = GetSpellInfo(spell)
    spellName = spellName or "Ambush"
    onCard = nil
    card:Warn("|cffff4040" .. spellName .. "|r", Colored(e.name, e.class) .. " on " .. A.StripRealm(target),
        icon, e.name, e.guid, A.StripRealm(e.name) .. ": " .. spellName .. " on " .. A.StripRealm(target))
    if db.sounds then PlaySound("RaidWarning") end
end

-- A drink in sight, once per enemy each 10 s. Everyone drinks behind the gates:
-- the alert waits until he can be attacked. UNVERIFIED: that the other team is
-- not attackable before the start.
function AL.Aura(e, aura)
    if not (aura.name and string.find(aura.name, "Drink", 1, true)) then return end
    if not UnitCanAttack("player", e.guid) then return end
    if e.drankAt and GetTime() - e.drankAt < 10 then return end
    e.drankAt = GetTime()
    UIErrorsFrame:AddMessage(A.StripRealm(e.name) .. " is drinking", 0.4, 0.75, 1)
    if db.sounds then PlaySound("RaidWarning") end
end
-- Callouts: 25% once until back over 50%, death once.
function AL.Health(e)
    if not db.callouts then return end
    local channel = GetNumRaidMembers() > 0 and "RAID" or GetNumPartyMembers() > 0 and "PARTY"
    if not channel then return end
    if e.dead then
        if not e.saidDead then e.saidDead = true; SendChatMessage(A.StripRealm(e.name) .. " is dead", channel) end
    elseif e.hp <= 0.25 and not e.saidLow then
        e.saidLow = true
        SendChatMessage(A.StripRealm(e.name) .. " is at 25%", channel)
    elseif e.hp > 0.5 then
        e.saidLow = nil
    end
end
A.OnZone(function(fresh) if fresh then table.wipe(warnedAt) end end)

-- Enemy pets: one per owner, followed by GUID; dim out of view; click to target.
local pets, order, pending = {}, {}, {}
local list = CreateFrame("Frame", "AutoArena_Pets", UIParent)
list:SetPoint("TOPLEFT", AutoArena_Frame, "BOTTOMLEFT", 0, -10)
list:SetWidth(150)
list:SetHeight(1)
list:Hide()
local watch = CreateFrame("Frame")
local rows, guids, rowOf = {}, {}, {}
local PET_EVENTS = { "UNIT_HEALTH", "UNIT_VISIBILITY_CHANGED", "UNIT_NAME_UPDATE" }
-- One pet's health: its health event, many a second in a fight, writes the bar
-- only. Its view comes with its own event; the names are written when the list
-- or a name changes.
local function Fill(r, p)
    local max = UnitHealthMax(p.guid)
    r.health:SetValue(max and max > 0 and UnitHealth(p.guid) / max or 1)
end
local function Seen(r, visible) r:SetAlpha(visible and 1 or 0.45) end
local function Name(r, p)
    r.text:SetText((UnitName(p.guid) or p.name) .. "  |cffaaaaaa" .. A.StripRealm(UnitName(p.owner) or "?") .. "|r")
end
-- The list when a pet comes or goes.
local function Draw()
    for i = #order, 1, -1 do order[i] = nil end
    for i = #guids, 1, -1 do guids[i] = nil end
    table.wipe(rowOf)
    for _, p in pairs(pets) do order[#order + 1] = p; guids[#guids + 1] = p.guid end
    for i = 1, math.max(#order, #rows) do
        local p, r = order[i], rows[i]
        if p and not r then
            r = CreateFrame("Button", nil, list)
            A.UnitButton(r)
            r:SetWidth(150)
            r:SetHeight(16)
            r:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(i - 1) * 18)
            r.health = CreateFrame("StatusBar", nil, r)
            r.health:SetStatusBarTexture(A.GLOSS)
            r.health:SetAllPoints(r)
            r.health:SetMinMaxValues(0, 1)
            r.health:SetStatusBarColor(0.55, 0.4, 0.25)
            r.text = A.Text(r.health, 11)
            r.text:SetPoint("LEFT", r, "LEFT", 4, 0)
            rows[i] = r
        end
        if p then
            r.pet, rowOf[p.guid] = p, r
            Fill(r, p)
            Seen(r, UnitIsVisible(p.guid))
            Name(r, p)
            if r.bound ~= p.guid then r.bound = p.guid; A.Bind(r, p.guid) end
            r:Show()
        elseif r then
            r.pet = nil
            if r.bound then r.bound = nil; A.Bind(r, nil) end
            r:Hide()
        end
    end
    list:SetHeight(math.max(1, #order * 18))
    list:SetShown(#order > 0)
    for _, ev in ipairs(PET_EVENTS) do
        if #guids > 0 then watch:RegisterGUIDEvent(ev, unpack(guids)) else watch:UnregisterGUIDEvent(ev) end
    end
end
watch:SetScript("OnEvent", function(_, event, guid, visible)
    local r = rowOf[guid]
    if not r then return end
    Fill(r, r.pet)
    if event == "UNIT_HEALTH" then return end
    if event == "UNIT_VISIBILITY_CHANGED" then Seen(r, visible) end
    Name(r, r.pet)
end)
-- An owner the client does not have as a unit yet (his totem or pet is in view,
-- he is not): his row comes from the name cache now (R.Owner), and the sweep
-- looks again until he is in view (his race, on a cache miss his name).
local function Owner(owner)
    if UnitExists(owner) then R.Sight(owner, "owner") else pending[owner] = true end
    R.Owner(owner)
end
-- A pet or totem seen (plate, target, mouseover, an aura it cast): a totem names its
-- shaman (### UnitOwnerGUID: "pet/guardian/totem"), a pet gets a row; either way
-- its owner joins the roster.
function P.Sight(unit)
    if not UnitIsMinion(unit) then return end
    local owner, guid = UnitOwnerGUID(unit), UnitGUID(unit)
    if not owner or A.Ours(owner) then return end
    if UnitCreatureType(unit) == "Totem" then return Owner(owner) end
    if not guid or (pets[owner] and pets[owner].guid == guid) then return end
    pets[owner] = { guid = guid, owner = owner, name = UnitName(unit) }
    Owner(owner)
    Draw()
end
-- An owner now in view: his name goes on his pet's row.
function P.Resolve()
    local found
    for owner in pairs(pending) do
        if UnitExists(owner) then pending[owner], found = nil, true; R.Sight(owner, "owner")
        else R.Owner(owner) end
    end
    if found then Draw() end
end
function P.Reset()
    table.wipe(pets)
    table.wipe(pending)
    Draw()
end
