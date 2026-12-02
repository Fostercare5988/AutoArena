-- AutoArena roster: who is on the other team, found from the moment you enter.
-- The client gives no arenaN units (the server sends your own team only,
-- 2026-11-04), so every way it hears of an enemy is used, best first:
--   1. WHO: the arena scoreboard (GetBattlefieldScore lists both teams; the stock
--      window colours them by the server's TW_ARENA team data, WorldStateFrame.lua:325,
--      Turtle_ArenaUI.lua:276). Everyone not of your group is an enemy there.
--   2. WHICH UNIT: his token by name, the nameplates already up, a player a combat or
--      aura event names, the owner of a totem or pet, your team's targets, then
--      UnitXP's enemy cycle. Each step is written to the match log (db.arenaLog).
-- Everything is UNVERIFIED before the gates: the log of a played match settles it.
local _, A = ...
local db = A.db
local R = {}
A.Roster = R

local roster, byName, byGUID, classes = {}, {}, {}, {}
R.list, R.byGUID = roster, byGUID
-- Arena names can carry a realm ("Duskfang-NZ", OctoArenaFrames' notes): one key, lower case, no suffix.
local function Key(name) return string.lower(A.StripRealm(name)) end
R.Key = Key

local guids, regTimer = {}, nil
local function Register()
    regTimer = nil
    for i = #guids, 1, -1 do guids[i] = nil end
    for _, e in ipairs(roster) do
        if e.guid then guids[#guids + 1] = e.guid end
    end
    A.Tracking.Follow(guids)
end
local function Reregister()
    if not regTimer then regTimer = C_Timer.NewTimer(0, Register) end
end

-- The last team's GUIDs, watched this match (below).
local expect = {}
local function Add(name)
    A.Log("named", name)
    local e = { name = name, hp = 1, class = classes[Key(name)] }
    roster[#roster + 1] = e
    byName[Key(name)] = e
    A.Frames.Dirty()
    return e
end
-- how: where he was found (a unit token, "event", "owner", "cycle"), for the match log.
local function Learn(e, guid, how)
    if e.guid then byGUID[e.guid] = nil end
    e.guid, byGUID[guid] = guid, e
    A.Log("id", e.name .. " via " .. tostring(how) .. ", attackable " .. (UnitCanAttack("player", guid) and "yes" or "no"))
    A.Tracking.Learned(e)
    Reregister()
    A.Frames.Dirty()
end

-- The match is over once the game names a winner (GetBattlefieldWinner, as the
-- score window reads it, WorldStateFrame.lua:351). The group may be gone by then,
-- and the loading screen out still reads the arena (below): nobody new is taken in.
local over

-- How many the other team is: as many as yours (A.TeamSize) until the scoreboard
-- names them, which it does for both teams the moment the gates open
-- (servers/octowow.md, 2026-11-28). A team that came in short leaves no slot to
-- search for (a sweep kept moving your target every 3 s all match).
local size
function R.Size() return size or A.TeamSize() end
local function Counted(n)
    if n == 0 or n == size then return end
    size = n
    A.Log("team", n)
    A.Frames.Dirty()
end

-- A unit seen through a token or GUID: every player not of your group is an
-- enemy in an arena, attackable or not (behind the gates the other team is not
-- hostile yet, 2026-11-24). Totems and pets lead to their owner.
local function Enemy(name)
    return name and name ~= UNKNOWNOBJECT and not A.InGroup(name) and Key(name) ~= Key(UnitName("player"))
end
local Sight
Sight = function(unit, how)
    if over or not UnitExists(unit) then return end
    if not UnitIsPlayer(unit) then return A.Pets.Sight(unit) end
    local name = UnitName(unit)
    if not Enemy(name) then return end
    local e = byName[Key(name)] or Add(name)
    e.class = e.class or select(2, UnitClass(unit))
    e.race = e.race or select(2, UnitRace(unit))
    local guid = UnitGUID(unit)
    if guid and e.guid ~= guid then Learn(e, guid, how or (string.find(unit, "^0x") and "event" or unit)) end
end
R.Sight = Sight

-- The owner of a pet or totem in view, he himself not (seen in play 2026-11-29:
-- before the gates two pet rows named Semersby and Qibby while their rows stayed
-- "?"). The game's name cache knows him by GUID out of view (### GetPlayerInfoByGUID):
-- his row has his name, class and race now and follows his GUID.
function R.Owner(guid)
    if over or byGUID[guid] then return end
    local _, class, _, race, _, name, realm = GetPlayerInfoByGUID(guid)
    -- A teammate from another realm is in your group as "Name-Realm" (A.InGroup tries both).
    if not Enemy(name and realm and realm ~= "" and name .. "-" .. realm or name) then return end
    local e = byName[Key(name)] or Add(name)
    e.class, e.race = e.class or class, e.race or race
    Learn(e, guid, "owner")
end

-- A name with no GUID yet: his token while he is in view, else the game's memory of
-- names (### C_PlayerCache.GetPlayerInfoByName: players near you or met this
-- session, "Name-Realm" too). With his GUID his row follows him the moment he comes
-- into view (### UNIT_VISIBILITY_CHANGED, by GUID), not at the next sighting (the
-- match log, 2026-11-29: named at the gates, followed 15 to 31 s later).
local function Find(e, how)
    if e.guid then return end
    local unit = A.Token(e.name)
    if unit and UnitIsPlayer(unit) then return Sight(unit, how) end
    local _, class, _, race, _, _, _, guid = C_PlayerCache.GetPlayerInfoByName(e.name)
    if guid and not byGUID[guid] and not A.Ours(guid) then
        e.class, e.race = e.class or class, e.race or race
        Learn(e, guid, "name memory")
    end
end

-- 1. The scoreboard ---------------------------------------------------------------
-- The window's tabs filter the list by faction (WorldStateFrame.lua:650): every row is asked for.
function R.AskScores()
    SetBattlefieldScoreFaction(nil)
    RequestBattlefieldScoreData()
end
local function ReadScores()
    if R.preview then return end
    over = over or GetBattlefieldWinner() ~= nil
    local me = Key(UnitName("player"))
    A.Log("scores", GetNumBattlefieldScores() .. " rows" .. (over and ", match over" or ""))
    if over then return end
    local n = 0
    for i = 1, GetNumBattlefieldScores() do
        local name, _, _, _, _, _, _, race, class = GetBattlefieldScore(i)
        if name and name ~= "" then
            -- The class is an English name (KP-39; WorldStateFrame.lua:477).
            classes[Key(name)] = class and string.upper(class) or nil
            if Key(name) ~= me and not A.InGroup(name) then
                n = n + 1
                local e = byName[Key(name)] or Add(name)
                e.class, e.race = classes[Key(name)] or e.class, e.race or race
                Find(e, "scores")
            end
        end
    end
    Counted(n)
    A.Frames.Dirty()
end
-- The server's own list: "S2C_SCOREBOARD;winner;count;name|team|x:name|team|x"
-- (Turtle_ArenaUI.lua:276; delimiters ";" ":" "|"). Your row gives your team, any
-- other team's row is an enemy. The match log (read 2026-11-28): before the gates
-- it lists your team only, and both teams the moment they open (61 s), as the
-- scoreboard does; asked every 5 s, the answer came 0.1 s after an ask.
local function Scoreboard(msg)
    local list = msg and string.match(msg, "^S2C_SCOREBOARD;[^;]*;[^;]*;(.*)$")
    if not list then return end
    A.Log("server", msg)
    local me, mine = Key(UnitName("player"), nil), nil
    for item in string.gmatch(list, "[^:]+") do
        local name, team = string.match(item, "^([^|]+)|([^|]*)")
        if name and Key(name) == me then mine = team end
    end
    if not mine then return end
    local n = 0
    for item in string.gmatch(list, "[^:]+") do
        local name, team = string.match(item, "^([^|]+)|([^|]*)")
        if name and team ~= mine then
            n = n + 1
            if not A.InGroup(name) and not byName[Key(name)] then Find(Add(name), "server") end
        end
    end
    Counted(n)
end

-- 2. Which unit ------------------------------------------------------------------
-- Every player a combat or aura event names (NamPower EVENTS.md): looked at until
-- he is taken. A dead one is looked at again alive.
local known = {}
local function Named(guid, how)
    if not guid or known[guid] or not string.find(guid, "^0x00000000") then return end
    if byGUID[guid] then known[guid] = true; return end
    if not (UnitExists(guid) and UnitIsPlayer(guid)) or UnitIsDeadOrGhost(guid) then return end
    if not A.Ours(guid) then Sight(guid, how) end
    -- Done once he has a row or is one of you. A name the client has not got yet
    -- ("Unknown": another realm's player at the start) is asked again at the next
    -- event or plate look; marked done, he was never looked at again (the old
    -- AutoBG Spy waited for the name, as here).
    if byGUID[guid] or A.Ours(guid) then known[guid] = true end
end
-- A caster that is no player: a totem pulsing its buff, a pet. Only a caster that is
-- a unit now counts: a buff a pet carried in from outside names nobody here.
local function Creature(guid)
    if not guid or known[guid] or string.find(guid, "^0x00000000") or not UnitExists(guid) then return end
    known[guid] = true
    A.Pets.Sight(guid)
end
-- The nameplates already up (### C_NamePlate.GetNamePlateGUIDs), whoever draws them.
local plates = {} -- filled at each sweep tick
local function Plates()
    for _, guid in ipairs(C_NamePlate.GetNamePlateGUIDs(plates)) do
        Named(guid, "plate")
        Creature(guid)
    end
end
-- Slots with no GUID yet: a name from the scoreboard waits until the client has
-- him (his token by name), a slot nobody has filled waits for a sighting.
function R.Missing()
    local n = 0
    for _, e in ipairs(roster) do
        if not e.guid then n = n + 1 end
    end
    return n + math.max(0, R.Size() - #roster)
end
local function Resolve()
    for _, e in ipairs(roster) do Find(e) end
    A.Pets.Resolve()
end

-- GAP: the client gets no arenaN units; a DLL should give the opponents. UnitXP's
-- enemy cycle (dllmain.cpp:170) moves your target, so it runs only while you have
-- none and a slot of the team has no GUID; after 20 s every third second.
local sweep, ticks = nil, 0
-- What moves your target while the sweep looks ("cycle", "tab"), for the match log.
local looking
-- The nameplates need no line of sight: through the gates they are the widest net
-- (### NAME_PLATE_UNIT_ADDED, ### C_NamePlate.GetNamePlateGUIDs). While the sweep
-- runs, SuperWoW's NameplateRange (10 to 80 yards, its Features.md) is at 80; it is
-- put back when the team is found or you leave, and at the next login should the
-- game close in between (db.plateRange, Core.lua). UNVERIFIED: that the other team
-- has plates behind the gates (attackable then, the match log) and that 80 yards
-- reaches across. Only plates the player has switched on are drawn.
local function Widen(on)
    if on and not db.plateRange then
        local range = GetCVar("NameplateRange")
        if not tonumber(range) or tonumber(range) >= 80 then return end
        db.plateRange = range
        SetCVar("NameplateRange", "80")
        A.Log("plates", "range " .. range .. " to 80")
    elseif not on and db.plateRange then
        SetCVar("NameplateRange", db.plateRange)
        db.plateRange = nil
    end
end
local function Sweep()
    if not A.zone.arena or over or R.Missing() == 0 then
        if sweep then sweep:Cancel(); sweep = nil end
        Widen(false)
        return
    end
    ticks = ticks + 1
    if ticks % 5 == 1 and #roster < R.Size() then
        RequestArenaScoreInfo()
        R.AskScores()
    end
    Plates()
    Resolve()
    if ticks > 20 and ticks % 3 ~= 0 then return end
    if UnitExists("target") then return end
    -- Each step is a target change for every addon: it stops when the team is
    -- found or the cycle comes round to its first enemy again.
    local first
    for _ = 1, 10 do
        looking = "cycle"
        if not UnitXP("target", "nextEnemyInCycle") then break end
        local guid = UnitGUID("target")
        if guid == first then break end
        first = first or guid
        Sight("target", "cycle")
        if R.Missing() == 0 then break end
    end
    -- Then the game's own Tab (### TargetNearestEnemy: players, pets and totems in
    -- front, then near you): a teammate tabbed to an enemy behind the gates that
    -- the cycle had not found (seen in play 2026-11-30). Its reach (cvar
    -- targetNearestDistance, 41 yards) is 80 for this look only, put back before
    -- your own Tab can use it. UNVERIFIED: that a cvar set and reset in one frame
    -- takes effect, and that the game takes 80; the match log says "via tab".
    first = nil
    local reach = R.Missing() > 0 and GetCVar("targetNearestDistance")
    if reach then
        SetCVar("targetNearestDistance", "80")
        looking = "tab"
        for _ = 1, 5 do
            TargetNearestEnemy()
            local guid = UnitGUID("target")
            if not guid or guid == first then break end
            first = first or guid
            Sight("target", "tab")
            if R.Missing() == 0 then break end
        end
        SetCVar("targetNearestDistance", reach)
    end
    looking = nil
    ClearTarget()
end
local function Search()
    if sweep or over or not A.zone.arena then return end
    sweep = C_Timer.NewTicker(1, Sweep)
    Widen(true)
end

local combat = CreateFrame("Frame")
-- AURA_CAST_ON_OTHER names the caster of every aura (a registered event is enabled,
-- NamPower 4.5+); SPELL_GO_OTHER is gated by this CVar (default 0).
local COMBAT = { "SPELL_GO_OTHER", "BUFF_ADDED_OTHER", "DEBUFF_ADDED_OTHER", "SPELL_DAMAGE_EVENT_OTHER",
    "CHAT_MSG_ADDON", "AURA_CAST_ON_OTHER" }
combat:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, _, _, a7)
    if event == "AURA_CAST_ON_OTHER" then
        Named(a2)
        Named(a3)
        Creature(a2)
        A.Tracking.Hid(a2, a1)
    elseif event == "SPELL_GO_OTHER" then
        Named(a3)
        Named(a4)
        Creature(a3)
        A.Tracking.Hid(a3, a2)
        -- A hidden enemy's spell on one of you: where he is, and a card.
        -- UNVERIFIED: that the server sends a stealthed caster's spell to its target.
        local e = byGUID[a3]
        if e and (e.stealth or not e.visible) and a4 and A.Ours(a4) then
            A.Tracking.Spotted(e, a4)
            A.Alerts.Ambush(e, a2, UnitName(a4) or "?")
        end
    elseif event == "SPELL_DAMAGE_EVENT_OTHER" then
        Named(a1)
        Named(a2)
    elseif event == "CHAT_MSG_ADDON" then
        if a1 == "TW_ARENA" then Scoreboard(a2) end
    else
        Named(a1)
        -- A stealth aura newly on him (state 0, EVENTS.md buff events).
        if event == "BUFF_ADDED_OTHER" and a7 == 0 then A.Tracking.Hid(a1, a3) end
    end
end)

-- Your team's targets and your own: a token seen is looked at.
local units = CreateFrame("Frame")
local GROUP, TARGET = {}, {}
for i = 1, 4 do GROUP[#GROUP + 1] = "party" .. i end
for i = 1, 40 do GROUP[#GROUP + 1] = "raid" .. i end
for _, u in ipairs(GROUP) do TARGET[u] = u .. "target" end
R.GROUP, R.TARGET = GROUP, TARGET
units:SetScript("OnEvent", function(_, event, a1)
    if event == "UPDATE_BATTLEFIELD_SCORE" then
        ReadScores()
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        Sight(a1)
    elseif event == "PLAYER_TARGET_CHANGED" then
        Sight("target", looking)
        A.Tracking.Selection()
    elseif event == "PLAYER_FOCUS_CHANGED" then
        Sight("focus")
        A.Tracking.Selection()
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        Sight("mouseover")
    elseif event == "UNIT_TARGET" then
        Sight(TARGET[a1] or a1)
        A.Tracking.Recount()
    elseif event == "GROUP_ROSTER_UPDATE" then
        -- A bigger team has more enemies to find: the slots, and the search again.
        A.Log("group", A.TeamSize())
        A.Frames.Dirty()
        if R.Missing() > 0 then Search() end
    elseif event == "RAID_TARGET_UPDATE" then
        A.Tracking.Marks()
    end
end)
local TOKENS = { "UPDATE_BATTLEFIELD_SCORE", "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED",
    "UPDATE_MOUSEOVER_UNIT", "RAID_TARGET_UPDATE", "GROUP_ROSTER_UPDATE" }

-- The last team you met (db.lastFoes): arena queues often pair two teams again
-- (the match logs, 2026-11-29: Believer, Brixxy and Qibby met three times; the
-- player, 2026-11-30: a teammate said "same team" while AutoArena showed
-- nothing). Their GUIDs are watched from the loading screen, so one of them
-- coming into view is found with no plate or event (### UNIT_VISIBILITY_CHANGED,
-- by GUID). Nothing of them shows until one is in view: no guessing (the player,
-- 2026-11-30: "I dont want ANY guessing to happen").
local watch = CreateFrame("Frame")
watch:SetScript("OnEvent", function(_, _, guid, visible)
    if visible and expect.list then Sight(guid, "last match") end
end)
local function Remember()
    local list = {}
    for _, e in ipairs(roster) do
        if not e.sample then list[#list + 1] = { name = e.name, class = e.class, guid = e.guid } end
    end
    if #list > 0 then db.lastFoes = list end
end
local function Expect(on)
    watch:UnregisterGUIDEvent("UNIT_VISIBILITY_CHANGED")
    expect.list = nil
    if not on or #db.lastFoes == 0 then return end
    expect.list = db.lastFoes
    local guids = {}
    for _, f in ipairs(expect.list) do
        if f.guid then guids[#guids + 1] = f.guid end
    end
    if #guids == 0 then return end
    watch:RegisterGUIDEvent("UNIT_VISIBILITY_CHANGED", unpack(guids))
    for _, g in ipairs(guids) do
        if UnitIsVisible(g) then Sight(g, "last match") end
    end
end

-- A match begins and ends at a loading screen.
local function Reset()
    for i = #roster, 1, -1 do A.Alerts.Undetect(roster[i]); A.Spells.Reset(roster[i]); roster[i] = nil end
    for _, t in ipairs({ byName, byGUID, classes, known }) do table.wipe(t) end
    size = nil
    A.Tracking.Reset()
    A.Pets.Reset()
end
-- Set up for the zone, again whenever it is read anew and changed; the roster is
-- reset at a loading screen only.
local setFor
A.OnZone(function(fresh)
    local on = A.zone.arena
    -- The samples never share the frame with a real match (seen in play
    -- 2026-11-29: Preview in an arena showed nine rows, and its end would have
    -- wiped the real ones).
    if on and A.previewing then A.Preview(false) end
    if fresh and setFor and not R.preview then Remember() end
    if fresh then Reset() elseif on == setFor then return end
    over = on and GetBattlefieldWinner() ~= nil
    -- A match already over is the one just left: the loading screen out still reads
    -- the arena's name for half a second (the match log, 2026-11-29: a "match" alone,
    -- over at 0.0 s, after each real one). Asking its scores then opened the game's
    -- score window, empty, in the open world (WorldStateFrame.lua:221, 354).
    if on and not over and (fresh or setFor ~= on) then A.MatchStart(); Expect(true)
    elseif not on then A.MatchEnd(); Expect(false) end
    setFor = on
    if sweep then sweep:Cancel(); sweep = nil end
    ticks = 0
    for _, ev in ipairs(TOKENS) do
        if on then units:RegisterEvent(ev) else units:UnregisterEvent(ev) end
    end
    for _, ev in ipairs(COMBAT) do
        if on then combat:RegisterEvent(ev) else combat:UnregisterEvent(ev) end
    end
    if on then
        units:RegisterUnitEvent("UNIT_TARGET", unpack(GROUP))
        if GetCVar("NP_EnableSpellGoEvents") ~= "1" then SetCVar("NP_EnableSpellGoEvents", "1") end
        if not over then
            R.AskScores()
            RequestArenaScoreInfo()
            Search()
        end
    else
        units:UnregisterEvent("UNIT_TARGET")
        Widen(false)
    end
    Register()
    A.Tracking.InView()
    A.Frames.Dirty()
end)

-- The preview: made-up enemies, to drag the frame into place.
local SAMPLES = { { "Brightblade", "WARRIOR", nil, "Human" }, { "Morwenna", "PRIEST", nil, "Undead" },
    { "Thandril-NZ", "ROGUE", "STEALTH", "NightElf" }, { "Ashka", "MAGE", nil, "Gnome" }, { "Durnhal", "PALADIN", nil, "Dwarf" } }
function R.Preview(on)
    R.preview = on
    Reset()
    if on then
        for i = 1, A.TeamSize() > 1 and math.min(A.TeamSize(), 5) or 3 do
            local s = SAMPLES[i]
            local e = Add(s[1])
            e.class, e.stealth, e.race, e.sample, e.hp = s[2], s[3], s[4], true, 1 - (i % 4) * 0.2
            e.stealthSpell = s[3] and 1787 or nil
            e.dead, e.count, e.visible = i == 4 or nil, i == 2 and 3 or nil, true
            e.yards = 14 + i * 13
            -- The whole row: a Polymorph and its ½ on the first, a Kick and a Blink
            -- in his lane; the second targets you.
            if i == 1 then
                local now, poly = GetTime(), "Interface\\Icons\\Spell_Nature_Polymorph"
                e.hold = { icon = poly, from = now, to = now + 8, rank = 5 }
                e.dr = { incap = { level = 1, active = 1, icon = poly } }
                e.cds = { { icon = "Interface\\Icons\\Ability_Kick", at = now, secs = 10 },
                    { icon = "Interface\\Icons\\Spell_Arcane_Blink", at = now - 5, secs = 15 } }
            elseif i == 2 then
                e.sampleAim = "|cffff3030> YOU|r"
            end
        end
    end
    A.Frames.Dirty()
end
