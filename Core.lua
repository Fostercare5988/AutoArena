-- AutoArena: the other team in an arena, found before the gates open and followed
-- by GUID. Core: the saved table, the zone, shared helpers, unit buttons, the
-- warning card, the distance look (gap 1) and the match log.
-- Doc headings are ClassicAPI's docs/API.md; "FrameXML" is the client's own code.
if not CLASSIC_API_VERSION then error("AutoArena needs ClassicAPI.", 0) end
if not GetNampowerVersion then error("AutoArena needs NamPower.", 0) end

local _, A = ...
AutoArenaDB = AutoArenaDB or {} -- restored first: LoadSavedVariablesFirst
local db = AutoArenaDB
A.db = db

A.DEFAULTS = { show = true, hideRealm = false, yards = true, width = 200, height = 32, text = 21,
    callouts = false, sounds = true, sapClick = false,
    minimap = true, minimapAngle = 270 } -- 1.1.0: the minimap button and the angle it was dragged to
-- dr: what the play taught about each diminishing-returns group (Spells.lua);
-- lastFoes: the last team you met (Roster.lua).
local TABLES = { racials = true, arenaLog = true, dr = true, lastFoes = true }

-- A nameplate range a match left raised, the game closed before it ended (Roster.lua's Widen).
if db.plateRange then SetCVar("NameplateRange", db.plateRange); db.plateRange = nil end
-- One sweep clears every key nothing owns (KNOWN_PATTERNS KP-64); the page is
-- registered after the features start, so the defaults are filled now.
for key in pairs(db) do
    if A.DEFAULTS[key] == nil and not TABLES[key] then db[key] = nil end
end
for key, value in pairs(A.DEFAULTS) do
    if type(db[key]) ~= type(value) then db[key] = value end
end
for key in pairs(TABLES) do
    if type(db[key]) ~= "table" then db[key] = {} end
end

function A.Print(text) DEFAULT_CHAT_FRAME:AddMessage("|cffff9e38AutoArena|r " .. text) end
function A.StripRealm(name) return (string.gsub(name, "%-.*$", "")) end
-- A line to your team: the battleground chat in an arena (the player, 2026-11-30:
-- "announce the name and class to BG chat"), else your raid or party, else to you.
function A.Announce(text)
    local channel = A.zone.arena and "BATTLEGROUND" or GetNumRaidMembers() > 0 and "RAID"
        or GetNumPartyMembers() > 0 and "PARTY"
    if channel then SendChatMessage(text, channel) else A.Print(text) end
end

-- Events the modules share. One listener's error does not stop the others.
local hub, lists = CreateFrame("Frame"), {}
function A.On(event, fn)
    if not lists[event] then lists[event] = {}; hub:RegisterEvent(event) end
    local list = lists[event]
    list[#list + 1] = fn
end
hub:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
    local list = lists[event]
    for i = 1, #list do
        local ok, err = pcall(list[i], a1, a2, a3, a4)
        if not ok then geterrorhandler()(err) end
    end
end)

-- The zone: an arena is one of three zone names (confirmed by the player 2026-11-03),
-- or the client's own answer inside an instance. Sunstrider Court answered "no
-- instance, no active arena" on 2026-11-24, so the name alone is enough. The zone
-- text can lag the loading screen (OctoArenaFrames' notes: Orgrimmar for half a
-- second), so it is read again a few times; a listener runs on each read and
-- sets itself up only when the state changed (`fresh` is true at the loading screen).
local ARENAS = { ["lordaeron arena"] = true, ["sunstrider court"] = true, ["blood ring"] = true }
A.zone = { arena = false, name = "" }
local zoneFns = {}
function A.OnZone(fn) zoneFns[#zoneFns + 1] = fn end
local function ReadZone(fresh)
    local z = A.zone
    z.name = GetRealZoneText() or ""
    z.arena = (IsInInstance() and IsActiveBattlefieldArena() or ARENAS[string.lower(z.name)]) and true or false
    for i = 1, #zoneFns do
        local ok, err = pcall(zoneFns[i], fresh)
        if not ok then geterrorhandler()(err) end
    end
end
A.On("PLAYER_ENTERING_WORLD", function()
    most = 0
    ReadZone(true)
    for _, at in ipairs({ 0.6, 2.1, 3.6 }) do C_Timer.After(at, function() ReadZone(false) end) end
end)
A.On("ZONE_CHANGED_NEW_AREA", function() ReadZone(false) end)

-- Unit functions take a group member's name (### Unit tokens (names)).
function A.InGroup(name)
    return UnitInRaid(name) or UnitInParty(name) or (string.find(name, "-", 1, true)
        and (UnitInRaid(A.StripRealm(name)) or UnitInParty(A.StripRealm(name)))) or false
end
function A.Token(name)
    return UnitTokenFromName(name, true)
        or (string.find(name, "-", 1, true) and UnitTokenFromName(A.StripRealm(name), true)) or nil
end
-- How many stand on your side: the other team is as large. The most seen since
-- the loading screen: the group fills after it (seen in play 2026-11-30: "Enemies
-- 1/1" in a 5v5, and the search stopped at the first enemy), and a teammate who
-- leaves still had an opposite number.
local most = 0
function A.TeamSize()
    local raid = GetNumRaidMembers()
    local n = raid > 0 and raid or GetNumPartyMembers() + 1
    if n > most then most = n end
    return most
end
-- One of your group, by GUID or token.
function A.Ours(guid)
    if guid == UnitGUID("player") then return true end
    local name = UnitExists(guid) and UnitName(guid)
    return name and A.InGroup(name) and true or false
end

-- What the finding really did: the last 8 matches, each source's answer and when
-- (seconds after the loading screen), kept in the saved file so a played match
-- settles the UNVERIFIED notes. Bounded: 80 lines a match.
local match
function A.MatchStart()
    match = { start = GetTime(), zone = A.zone.name, group = A.TeamSize(), log = {} }
    table.insert(db.arenaLog, 1, match)
    for i = #db.arenaLog, 9, -1 do db.arenaLog[i] = nil end
end
function A.Log(kind, text)
    if not match or #match.log >= 80 then return end
    match.log[#match.log + 1] = string.format("%.1f %s %s", GetTime() - match.start, kind, tostring(text))
end
function A.MatchEnd() match = nil end

-- Unit buttons (### frame:SetAttribute ... unit-frame mouseover): left targets
-- (or casts the cursor's spell), right focuses, hover is the mouseover. Ctrl and
-- Shift carry a verb the window does not know, so they reach OnClick.
function A.UnitButton(b)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetAttribute("ctrl-type1", "own")
    b:SetAttribute("shift-type1", "own")
end
function A.Bind(b, guid)
    b:SetAttribute("unit", guid)
    b:SetAttribute("type1", guid and "target" or nil)
    b:SetAttribute("type2", guid and "focus" or nil)
end
-- A name with no GUID yet: one off-screen unit button selects it.
local selector
function A.Select(name, guid, button)
    local unit = guid and UnitExists(guid) and guid or (name and A.Token(name))
    if not unit then return false end
    if not selector then
        selector = CreateFrame("Button", "AutoArena_Selector", UIParent)
        selector:SetWidth(1)
        selector:SetHeight(1)
        selector:SetPoint("BOTTOMRIGHT", UIParent, "TOPLEFT", -10, 10)
        A.UnitButton(selector)
        selector:SetAttribute("type1", "target")
        selector:SetAttribute("type2", "focus")
    end
    selector:SetAttribute("unit", unit)
    selector:Click(button == "RightButton" and "RightButton" or "LeftButton")
    selector:SetAttribute("unit", nil)
    return true
end

-- A movable frame of ours, named so the client keeps its place (KP-66: nothing
-- reads its position at login). Dragged with the left button; with `still`, only
-- out of combat, asked the moment the drag starts (a lock kept by events stayed
-- shut after a match left in combat, 2026-11-29: "I couldnt move the enemyframes").
function A.Movable(f, still)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if still and UnitAffectingCombat("player") then return end
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
end
A.GLOSS = "Interface\\AddOns\\AutoArena\\Textures\\Gloss"
A.MASK = "Interface\\AddOns\\AutoArena\\Textures\\RoundedMask"
function A.Surface(f, alpha)
    local back = f:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(f)
    back:SetTexture(0, 0, 0, alpha or 0.6)
    return back
end
function A.Text(parent, size, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont("Fonts\\ARIALN.TTF", size, "OUTLINE")
    return fs
end

-- A warning card: icon, title and text; hides after 4.5 s. A click selects the
-- enemy, Ctrl-click announces.
function A.Card(name, y)
    local c = CreateFrame("Button", name, UIParent)
    c:SetWidth(240)
    c:SetHeight(44)
    c:SetPoint("TOP", UIParent, "TOP", 0, y)
    c:SetFrameStrata("HIGH")
    A.Movable(c)
    A.UnitButton(c)
    A.Surface(c, 0.75)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetWidth(36)
    c.icon:SetHeight(36)
    c.icon:SetPoint("LEFT", c, "LEFT", 4, 0)
    c.title = A.Text(c, 15)
    c.title:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 6, -2)
    c.line = A.Text(c, 12)
    c.line:SetPoint("BOTTOMLEFT", c.icon, "BOTTOMRIGHT", 6, 2)
    -- A unit button's click with no verb of its own reaches this with no arguments
    -- (ClassicAPI's chained OnClick; seen in play 2026-11-23): the frame from the
    -- closure, the button from GetMouseButtonClicked.
    c:SetScript("OnClick", function()
        if IsControlKeyDown() then
            if c.say then SendChatMessage(c.say, GetNumRaidMembers() > 0 and "RAID" or "PARTY") end
        else
            A.Select(c.who, c.guid, GetMouseButtonClicked())
        end
    end)
    c:Hide()
    -- hold: the card stands until it is hidden (the stealth card); c.after runs
    -- when a timed card goes, so a held one can come back.
    function c:Warn(title, text, icon, who, guid, say, hold)
        self.title:SetText(title)
        self.line:SetText(text)
        self.icon:SetTexture(icon)
        self.who, self.guid, self.say = who, guid, say
        A.Bind(self, guid)
        self:Show()
        if self.timer then self.timer:Cancel(); self.timer = nil end
        if not hold then
            self.timer = C_Timer.NewTimer(4.5, function()
                self.timer = nil
                self:Hide()
                if self.after then self.after() end
            end)
        end
    end
    return c
end

-- GAP: no event when a unit's distance changes (UNIT_DISTANCE_CHECK_UPDATE is
-- for your group, at 250 yards); a DLL should give a distance threshold event
-- for a unit or GUID. One look ten times a second, so the yards move smoothly
-- (the player, 2026-11-23: "clunky" at twice a second), and only while someone
-- is in view (### UnitDistanceSquared(unit)). A.lookTick counts the looks; the
-- line of sight, a ray through the world, is read every fifth.
local looks, ticker = nil, nil
A.lookTick = 0
function A.WatchDistance(fn)
    looks = fn
    if fn and not ticker then
        ticker = C_Timer.NewTicker(0.1, function() A.lookTick = A.lookTick + 1; looks() end)
    elseif not fn and ticker then
        ticker:Cancel()
        ticker = nil
    end
end
-- A group unit with no known distance also gives (0, true), so a 0 counts only for
-- a unit in view: you, or one at your feet (### UnitDistanceSquared(unit)).
function A.Yards(unit)
    local d, known = UnitDistanceSquared(unit)
    if known and (d > 0 or UnitIsVisible(unit)) then return math.sqrt(d) end
end
-- "24 yd" in green to 30, gold to 60, orange beyond; each text made once. Grey when
-- a wall or hill is between you (line of sight, as the Nampower Spy colours it).
local YARD_TEXT, YARD_BLOCKED = {}, {}
function A.YardText(yards, blocked)
    if not yards then return "" end
    local n = math.floor(yards + 0.5)
    local cache = blocked and YARD_BLOCKED or YARD_TEXT
    local text = cache[n]
    if not text then
        text = (blocked and "|cff808080" or n <= 30 and "|cff59ff72" or n <= 60 and "|cffffd100" or "|cffff7733") .. n .. " yd|r"
        if n <= 300 then cache[n] = text end
    end
    return text
end
-- UnitXP's line of sight (dllmain.cpp "inSight": true, false, or nil when it
-- cannot tell). UNVERIFIED: that UnitXP takes a GUID for the unit; nil leaves the yards in their colour.
function A.Blocked(unit)
    return UnitXP and UnitXP("inSight", "player", unit) == false or false
end
