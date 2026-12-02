-- AutoArena tracking: what each enemy is doing, by GUID. The engine drops every
-- other unit's events before Lua runs (### frame:RegisterGUIDEvent), so nothing
-- here is polled except the distance look (gap 1, Core.lua). Numbers are
-- octowow.st/db's (servers/octowow.md).
local _, A = ...
local db = A.db
local T = {}
A.Tracking = T
local R = A.Roster
local roster, byGUID = R.list, R.byGUID

-- Stealth by aura spell ID (octowow.st/db, 2026-10-21): Stealth ranks, Vanish's
-- auras 11327/11329, Prowl ranks, Shadowmeld, the potions and the cloak.
local STEALTH = { [1784] = "STEALTH", [1785] = "STEALTH", [1786] = "STEALTH", [1787] = "STEALTH",
    [11327] = "VANISH", [11329] = "VANISH", [5215] = "PROWL", [6783] = "PROWL", [9913] = "PROWL",
    [20580] = "MELD", [3680] = "INVIS POT", [11392] = "INVIS POT", [4079] = "CLOAK" }
local TIMED = { [3680] = 15, [11392] = 18, [4079] = 10 }
-- The casts that hide an enemy: the stealth spells are their own auras; Vanish is
-- cast as 1856/1857 (servers/octowow.md). The cast reaches us while he is still
-- in view; his aura often does not, as he leaves view the same moment.
local HIDES = { [1856] = "VANISH", [1857] = "VANISH" }
for id, label in pairs(STEALTH) do HIDES[id] = label end
-- Any other spell whose aura is stealth or invisibility hides him too, read from
-- the client's spell data (### C_Spell.GetSpellEffectInfo, auraName), so every
-- rank and the server's own spells count (OctoWoW's Spiritwalk racial: 12 s
-- invisible; the player, 2026-11-30: "when I find stealthers or invis or prowl
-- targets, nothing happens"). A passive is no hiding (### C_Spell.IsSpellPassive).
-- UNVERIFIED: aura codes 16 (stealth) and 18 (invisibility), the standard
-- numbering that ClassicAPI's own example follows (29: a stat).
local hidesBy = {}
local function Hides(spell)
    if not spell then return nil end
    if HIDES[spell] then return HIDES[spell] end
    if hidesBy[spell] == nil then
        hidesBy[spell] = false
        if not C_Spell.IsSpellPassive(spell) then
            for _, fx in ipairs(C_Spell.GetSpellEffectInfo(spell) or {}) do
                if fx.auraName == 16 then hidesBy[spell] = "STEALTH" elseif fx.auraName == 18 then hidesBy[spell] = "INVIS" end
            end
        end
    end
    return hidesBy[spell] or nil
end
-- How long a hiding lasts when its end is not seen: the table's, else an
-- invisibility's own time (NamPower GetSpellDuration, base).
local function Timed(spell, label)
    if TIMED[spell] then return TIMED[spell] end
    if label == "INVIS" then
        local ms = GetSpellDuration(spell, 1)
        return ms and ms > 0 and ms / 1000 or nil
    end
end
-- The PvP trinket (52317 Insignia, all crowd control) and the Immune effects: 3 min (confirmed in play).
local TRINKET = { [52317] = true, [5579] = true, [23273] = true, [23274] = true, [23276] = true, [23277] = true }
-- Racials and their cooldowns (octowow.st/db ?spells=-4, 2026-11-14), by race.
T.RACIAL = { [20600] = 180, [20594] = 180, [20580] = 60, [20589] = 90, [20572] = 120, [7744] = 150,
    [20549] = 150, [20554] = 180, [26296] = 180, [26297] = 180 }
T.RACE = { Human = 20600, Dwarf = 20594, ["Night Elf"] = 20580, NightElf = 20580, Gnome = 20589, Orc = 20572,
    Undead = 7744, Scourge = 7744, Tauren = 20549, Troll = 20554 }
-- The racials page, one switch each (AutoArenaDB.racials[key], false hides it).
A.RACIALS = { { "Human", "Perception", 20600 }, { "Dwarf", "Stoneform", 20594 }, { "NightElf", "Shadowmeld", 20580 },
    { "Gnome", "Escape Artist", 20589 }, { "Orc", "Blood Fury", 20572 }, { "Undead", "Will of the Forsaken", 7744 },
    { "Tauren", "War Stomp", 20549 }, { "Troll", "Berserking", 20554 } }
T.RACIAL_KEY = { [26296] = "Troll", [26297] = "Troll" }
for _, r in ipairs(A.RACIALS) do T.RACIAL_KEY[r[3]] = r[1] end
T.LABEL = { STEALTH = "|cffc7b5ffSTEALTH|r", PROWL = "|cffd2c2ffPROWL|r", VANISH = "|cffd2c2ffVANISH|r",
    MELD = "|cffc7b5ffMELD|r", ["INVIS POT"] = "|cff00ffffINVIS POT|r", CLOAK = "|cff00ffffCLOAK|r",
    INVIS = "|cff00ffffINVIS|r" }

-- Every change of his stealth, view or death is drawn: the stealth card's look.
local function Draw(e) A.Alerts.Detect(e); A.Frames.DrawRow(e) end

-- Whom he targets (### Unit tokens (GUID literals): "0x...target"), read when he
-- comes into view and on each UNIT_TARGET by his GUID. UNVERIFIED: that the
-- engine sends UNIT_TARGET to a GUID registration of a unit with no token.
local function Aim(e)
    local g = e.visible and e.guid and UnitGUID(e.guid .. "target") or nil
    if g == e.aim then return end
    e.aim = g
    A.Frames.DrawRow(e)
    A.Frames.Title()
end

-- Where an enemy who can hide was last in view (### UnitPosition(unit), the
-- C_PlayerInfo one: SuperWoW's global has another shape). Kept a minute. Only
-- an enemy in view is read, and only the distance to it is used, so which axis
-- comes first does not matter.
local POS, LAST_FOR = C_PlayerInfo.UnitPosition, 60
local function Spot(e, unit)
    local x, y = POS(unit)
    if x then e.lastX, e.lastY = x, y end
end
local InView
-- The yards, a text written only when the whole yard changes; the yards to a
-- hidden enemy's last spot.
local function Range()
    local show = db.yards
    local now, px, py = GetTime(), nil, nil
    local aged = false
    for _, e in ipairs(roster) do
        if e.sample then
        elseif e.visible then
            if e.guid then Spot(e, e.guid) end
        elseif e.lastX and e.hiddenAt then
            local n
            if now - e.hiddenAt < LAST_FOR then
                if not px then px, py = POS("player") end
                if px then
                    local dx, dy = px - e.lastX, py - e.lastY
                    n = math.floor(math.sqrt(dx * dx + dy * dy) + 0.5)
                end
            else
                e.lastX, aged = nil, true
            end
            if n ~= e.lastYards then
                e.lastYards = n
                if show and e.row then e.row.yards:SetText(n and A.Frames.LastText(n) or "") end
            end
        end
        local yards = e.visible and e.guid and A.Yards(e.guid)
        if e.sample then yards = e.yards end -- the preview's made-up distance stays
        local n = yards and math.floor(yards + 0.5) or nil
        local blocked = e.blocked or false
        if not n or e.sample then blocked = false
        elseif A.lookTick % 5 == 0 or e.blocked == nil then blocked = A.Blocked(e.guid) end
        if n ~= e.yards or blocked ~= e.blocked then
            e.yards, e.blocked = n, blocked
            if show and e.row and not e.dead and e.visible then e.row.yards:SetText(A.YardText(n, blocked)) end
            if e.detected then A.Alerts.DetectYards(e) end
        end
    end
    if aged then InView() end
end
-- The look runs only while somebody is in view or a hidden one's spot is fresh.
InView = function()
    local now = GetTime()
    for _, e in ipairs(roster) do
        if e.visible or e.lastX and e.hiddenAt and now - e.hiddenAt < LAST_FOR then
            return A.WatchDistance(Range)
        end
    end
    A.WatchDistance(nil)
end
T.InView = InView

-- quick: a health event, the busiest of a fight. It writes the bar and the
-- percent, and the whole row only when he died, rose or feigns.
local function Health(e, quick)
    local g = e.guid
    local max = UnitHealthMax(g)
    if max and max > 0 then e.hp = UnitHealth(g) / max end
    -- A hunter feigning death is alive (### UnitIsFeignDeath(unit); UNVERIFIED on
    -- OctoWoW): FEIGN on his row, still counted.
    local feign = UnitIsFeignDeath(g) and true or nil
    local dead = not feign and UnitIsDeadOrGhost(g) and true or nil
    local same = feign == e.feign and dead == e.dead
    e.feign = feign
    if dead and not e.dead then
        e.dead, e.castTo, e.stealth, e.hiddenAt, e.lastX, e.lastYards = true, nil, nil, nil, nil, nil
    elseif not dead and e.dead then
        e.dead = nil
    end
    A.Alerts.Health(e)
    if quick and same then A.Frames.Health(e) else Draw(e) end
    if dead ~= e.wasDead then e.wasDead = dead; A.Frames.Title() end
end

-- Stealth ----------------------------------------------------------------------
local function Stealth(e, label, id, seconds, spell)
    if e.stealth ~= label then A.Log("stealth", e.name .. " " .. label .. " " .. tostring(spell) .. (e.visible and ", in view" or "")) end
    e.stealth, e.stealthID, e.stealthSpell, e.stealthSeen = label, id, spell or e.stealthSpell, GetTime()
    if e.stealthTimer then e.stealthTimer:Cancel(); e.stealthTimer = nil end
    if seconds then
        e.stealthTimer = C_Timer.NewTimer(seconds, function() e.stealthTimer = nil; e.stealth = nil; Draw(e) end)
    end
    if e.visible and e.guid then Spot(e, e.guid) end
    Draw(e)
end
-- The combat events' word that a known enemy hid (Roster.lua), in view or not.
function T.Hid(guid, spell)
    local e = byGUID[guid]
    local label = e and not e.dead and Hides(spell)
    if not label then return end
    -- Already so: the cast, the aura and the event are one stealth.
    if e.stealth == label and e.stealthSeen and GetTime() - e.stealthSeen < 2 then return end
    Stealth(e, label, e.stealthID, Timed(spell, label), spell)
end
-- A hidden enemy who acts on one of you (Roster.lua): he is there now.
function T.Spotted(e, unit)
    Spot(e, unit)
    if not e.visible then e.hiddenAt = GetTime() end
    Draw(e)
    InView()
end
local function Unstealth(e)
    if e.stealthTimer then e.stealthTimer:Cancel(); e.stealthTimer = nil end
    e.stealth, e.stealthID, e.stealthSpell = nil, nil, nil
    Draw(e)
end

local function Trinket(e)
    local now = GetTime()
    if e.trinketAt and now - e.trinketAt < 5 then return end -- the aura and the cast report one use
    e.trinketAt = now
    Draw(e)
end
-- Coming into view: the auras read once, the stealth and what holds him.
local slots, buf = {}, {} -- buf: one aura table, filled at each read
local FILTERS = { "HELPFUL", "HARMFUL" }
local function AllAuras(e)
    local found, instance
    A.Spells.Clear(e)
    for _, filter in ipairs(FILTERS) do
        C_UnitAuras.GetAuraSlots(e.guid, filter, nil, nil, slots)
        for i = 1, slots.n or #slots do
            local a = C_UnitAuras.GetAuraDataBySlot(e.guid, slots[i], buf)
            if a then
                if Hides(a.spellId) then found, instance = a.spellId, a.auraInstanceID end
                A.Spells.Aura(e, a, true)
            end
        end
    end
    if found then
        local label = Hides(found)
        Stealth(e, label, instance, Timed(found, label), found)
    elseif e.stealth then
        -- In view with no hiding aura listed: the log tells whether the game lists
        -- a seen stealther's aura at all.
        if e.visible then A.Log("stealth", e.name .. " in view, no stealth aura listed") end
        Unstealth(e)
    end
end
local function Auras(e, info)
    if info.isFullUpdate then return AllAuras(e) end
    local added, removed = info.addedAuraInstanceIDs, info.removedAuraInstanceIDs
    for i = 1, added and #added or 0 do
        local a = C_UnitAuras.GetAuraDataByAuraInstanceID(e.guid, added[i], buf)
        if a then
            local label = Hides(a.spellId)
            if label then Stealth(e, label, added[i], Timed(a.spellId, label), a.spellId) end
            if TRINKET[a.spellId] then Trinket(e) end
            A.Alerts.Aura(e, a)
            A.Spells.Aura(e, a)
        end
    end
    for i = 1, removed and #removed or 0 do
        if removed[i] == e.stealthID then Unstealth(e) end
        A.Spells.Removed(e, removed[i])
    end
    -- Hidden by a cast whose aura never reached us: an aura going is the time to look.
    if removed and e.stealth and not e.stealthID then AllAuras(e) end
end

-- Casts ------------------------------------------------------------------------
local function CastEnd(e)
    e.castTimer = nil
    Draw(e)
end
local function Cast(e, channel)
    local name, icon, start, finish, locked, _
    if channel then
        name, _, icon, start, finish, _, locked = C_Spell.UnitChannelInfo(e.guid)
    else
        name, _, icon, start, finish, _, _, locked = C_Spell.UnitCastingInfo(e.guid)
    end
    if not name then return end
    e.castName, e.castIcon, e.castFrom, e.castTo, e.channel, e.castLocked = name, icon, start / 1000, finish / 1000, channel, locked
    -- A cast with no stop leaves at its end.
    if e.castTimer then e.castTimer:Cancel() end
    e.castDone = e.castDone or function() CastEnd(e) end
    e.castTimer = C_Timer.NewTimer(math.max(0, e.castTo - GetTime()) + 0.1, e.castDone)
    Draw(e)
end
local function StopCast(e)
    e.castTo = nil
    Draw(e)
end

local HANDLE = {
    UNIT_HEALTH = function(e) Health(e, true) end,
    UNIT_AURA_DELTA = Auras,
    UNIT_VISIBILITY_CHANGED = function(e, visible)
        e.visible = visible and true or nil
        if visible then
            e.hiddenAt, e.lastYards = nil, nil
            Health(e)
            AllAuras(e)
            Aim(e)
        else
            e.castTo, e.yards, e.aim = nil, nil, nil
            A.Frames.Title()
            if e.guid then Spot(e, e.guid) end
            if not e.dead then e.hiddenAt = GetTime() end
            Draw(e)
        end
        InView()
    end,
    UNIT_SPELLCAST_START = function(e) Cast(e, false) end,
    UNIT_SPELLCAST_CHANNEL_START = function(e) Cast(e, true) end,
    UNIT_SPELLCAST_STOP = StopCast,
    UNIT_SPELLCAST_INTERRUPTED = StopCast,
    UNIT_SPELLCAST_CHANNEL_STOP = StopCast,
    UNIT_SPELLCAST_SUCCEEDED = function(e, _, spell)
        local label = Hides(spell)
        if label then Stealth(e, label, e.stealthID, Timed(spell, label), spell) end
        if TRINKET[spell] then Trinket(e) end
        if T.RACIAL[spell] then e.racial, e.racialAt = spell, GetTime(); Draw(e) end
        if not (TRINKET[spell] or T.RACIAL[spell]) then A.Spells.Cast(e, spell) end
    end,
    UNIT_TARGET = Aim,
    UNIT_POWER_UPDATE = function(e) A.Frames.Power(e) end,
}
local watch = CreateFrame("Frame")
watch:SetScript("OnEvent", function(_, event, guid, a2, a3)
    local e = byGUID[guid]
    if e then HANDLE[event](e, a2, a3) end
end)
-- Re-registered once per frame when the roster's GUIDs change (each call replaces the list).
function T.Follow(guids)
    for event in pairs(HANDLE) do
        if #guids > 0 then watch:RegisterGUIDEvent(event, unpack(guids)) else watch:UnregisterGUIDEvent(event) end
    end
end
-- A GUID just learned: what he is doing now.
function T.Learned(e)
    local g = e.guid
    e.visible = UnitIsVisible(g) and true or nil
    if e.visible then Health(e); AllAuras(e); Aim(e) end
    e.mark = GetRaidTargetIndex(g)
    InView()
    Draw(e)
end

-- Who your group targets: one count per frame ---------------------------------------
local counts, countTimer = {}, nil
local function Count()
    countTimer = nil
    table.wipe(counts)
    local raid = GetNumRaidMembers() > 0
    for i = raid and 5 or 1, raid and #R.GROUP or 4 do
        local g = UnitGUID(R.TARGET[R.GROUP[i]])
        if g then counts[g] = (counts[g] or 0) + 1 end
    end
    local mine = UnitGUID("target")
    if mine and not raid then counts[mine] = (counts[mine] or 0) + 1 end
    for _, e in ipairs(roster) do
        local n = e.guid and counts[e.guid] or 0
        if n ~= (e.count or 0) then e.count = n; Draw(e) end
    end
end
function T.Recount()
    if not countTimer then countTimer = C_Timer.NewTimer(0, Count) end
end
-- Your target or focus changed: only the borders that change are drawn (a sweep
-- look moves your target up to 15 times).
local function Edge(g)
    local e = g and byGUID[g]
    if e then A.Frames.Edge(e) end
end
function T.Selection()
    local target, focus = T.target, T.focus
    T.target, T.focus = UnitGUID("target"), UnitGUID("focus")
    if target ~= T.target then Edge(target); Edge(T.target) end
    if focus ~= T.focus then Edge(focus); Edge(T.focus) end
    T.Recount()
end
function T.Marks()
    for _, e in ipairs(roster) do
        if e.guid then e.mark = GetRaidTargetIndex(e.guid); Draw(e) end
    end
end
function T.Reset()
    table.wipe(counts)
    T.target, T.focus = nil, nil
    InView()
end
