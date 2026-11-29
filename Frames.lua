-- AutoArena frames: the other team as rows, one slot for each enemy of the team
-- found or not (a "?" until he is), in the order they were found so a row never
-- moves under a click. A row is redrawn from its entry by one function.
local _, A = ...
local db = A.db
local F = {}
A.Frames = F
local R, T = A.Roster, A.Tracking
local roster = R.list

local POWER = { [0] = { 0.25, 0.45, 1 }, [1] = { 1, 0.2, 0.2 }, [3] = { 1, 0.9, 0.2 } }
local GOLD, BLUE = { 1, 0.82, 0 }, { 0.25, 0.6, 1 }
local TRINKET_ICON = { Horde = "Interface\\Icons\\INV_Jewelry_TrinketPVP_02", Alliance = "Interface\\Icons\\INV_Jewelry_TrinketPVP_01" }
-- By UnitRace's second answer and the scoreboard's race (KP-39).
local HORDE = { Orc = true, Undead = true, Scourge = true, Tauren = true, Troll = true }
local ICON = {}
local function SpellIcon(id)
    if not ICON[id] then ICON[id] = select(3, GetSpellInfo(id)) or "Interface\\Icons\\INV_Misc_QuestionMark" end
    return ICON[id]
end
-- Built once: a redraw on every health change makes no strings or tables.
local PCT, NUM, UNSEEN = {}, {}, {}
for i = 0, 100 do PCT[i], NUM[i] = i .. "%", tostring(i) end
local LAST_TEXT = {}
function F.LastText(n)
    if not LAST_TEXT[n] then LAST_TEXT[n] = "|cffb59cff~" .. n .. " yd|r" end
    return LAST_TEXT[n]
end

-- A cooldown's number fits inside its icon: "3m" above a minute, "45" below, in
-- a font sized to the icon (the player, 2026-11-23).
local Up, Down = Enum.NumericRuleFormatRounding.Up, Enum.NumericRuleFormatRounding.Down
local SHORT = C_StringUtil.CreateNumericRuleFormatter()
SHORT:SetBreakpoints({
    { threshold = 0, step = 1, rounding = Up, format = "%d" },
    { threshold = 60, step = 1, rounding = Up, format = "%dm", components = { { div = 60, step = 1, rounding = Up } } },
})
-- A stealthed enemy out of view: how long since he was last seen ("STEALTH 12s").
local AGO = C_StringUtil.CreateNumericRuleFormatter()
AGO:SetBreakpoints({
    { threshold = 0, step = 1, rounding = Down, format = "%ds" },
    { threshold = 60, step = 1, rounding = Down, format = "%dm", components = { { div = 60, step = 1, rounding = Down } } },
})
local SINCE = { { property = Enum.DurationTextBindingProperty.ElapsedDuration, formatter = AGO } }
local HIDDEN = {}
for key, text in pairs(T.LABEL) do HIDDEN[key] = text .. " {}" end

local function Icon(r)
    local f = CreateFrame("Frame", nil, r)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints(f)
    f.tex:SetMask(A.MASK)
    f.cd = CreateFrame("Cooldown", nil, f)
    f.cd:SetAllPoints(f)
    f.cd:SetSwipeTexture(A.MASK)
    f.cd:SetCountdownFormatter(SHORT)
    return f
end
local function IconSize(f, h)
    f:SetWidth(h)
    f:SetHeight(h)
    f.cd:GetCountdownFontString():SetFont("Fonts\\ARIALN.TTF", math.max(9, math.floor(h * 0.55)), "OUTLINE")
end

-- His cooldowns sit in the cast bar's lane, as many as fit (the player's
-- choice, 2026-11-30: "Cast-bar lane"); the cast covers them while it runs.
local function LaneMax() return math.max(1, math.floor(db.width * 0.75 / (db.height + 2))) end
local function PlaceLane(r, i)
    local b, h = r.lane[i], db.height
    IconSize(b, h)
    b:ClearAllPoints()
    b:SetPoint("RIGHT", r.racial, "LEFT", -3 - (i - 1) * (h + 2), 0)
end
-- Diminishing returns: small icons right of the raid mark's place, the next
-- hold's length on each (½, ¼, IMM; "~" while the server's rule is a guess).
local function PlaceDR(r, i)
    local d, h = r.drs[i], db.height
    local s = math.floor(h * 0.75)
    d:SetWidth(s)
    d:SetHeight(s)
    d.text:SetFont("Fonts\\ARIALN.TTF", math.max(9, math.floor(s * 0.5)), "OUTLINE")
    d:ClearAllPoints()
    d:SetPoint("LEFT", r, "RIGHT", 6 + h + (i - 1) * (s + 2), 0)
end
local function DRIcon(r, i)
    local d = CreateFrame("Frame", nil, r)
    d.tex = d:CreateTexture(nil, "ARTWORK")
    d.tex:SetAllPoints(d)
    d.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    d.text = A.Text(d, 10)
    d.text:SetPoint("BOTTOM", d, "BOTTOM", 0, 1)
    r.drs[i] = d
    PlaceDR(r, i)
    return d
end
local function LaneIcon(r, i)
    r.lane[i] = Icon(r)
    PlaceLane(r, i)
    return r.lane[i]
end
local GROUPS, AIM = {}, {}
-- "> YOU" in red; a teammate's name in his class colour. Made once per unit.
local function AimText(g)
    if g == UnitGUID("player") then return "|cffff3030> YOU|r" end
    if not A.Ours(g) then return "" end
    if not AIM[g] then
        local cc = RAID_CLASS_COLORS[select(2, UnitClass(g)) or ""]
        AIM[g] = (cc and string.format("|cff%02x%02x%02x", cc.r * 255, cc.g * 255, cc.b * 255) or "|cffffffff")
            .. "> " .. A.StripRealm(UnitName(g) or "?") .. "|r"
    end
    return AIM[g]
end

local main = CreateFrame("Frame", "AutoArena_Frame", UIParent)
main:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -260, -200)
main:SetHeight(18)
A.Movable(main, true) -- a click in a fight never drags it
main.title = A.Text(main, 13)
main.title:SetPoint("TOPLEFT", main, "TOPLEFT", 0, 0)
main.rows = {}
main:Hide()
F.main = main
local GAP = 9 -- between two rows, for the power bar under each

local function Row(i)
    local r = CreateFrame("Button", nil, main)
    A.UnitButton(r)
    r:RegisterForDrag("LeftButton")
    r:SetScript("OnDragStart", function() main:GetScript("OnDragStart")(main) end)
    r:SetScript("OnDragStop", function() main:StopMovingOrSizing() end)
    -- A unit button's click with no verb of its own reaches this with no arguments
    -- (ClassicAPI's chained OnClick; seen in play 2026-11-23): the frame from the
    -- closure, the button from GetMouseButtonClicked.
    -- Shift-click: his name and class to your team; the preview's samples only to you.
    r:SetScript("OnClick", function()
        local e = r.entry
        if not e then
            -- A guessed slot: a click selects him by name, should he be in view.
            if r.guess and not IsShiftKeyDown() then A.Select(r.guess.name, r.guess.guid, GetMouseButtonClicked()) end
            return
        end
        if IsShiftKeyDown() then
            local class = e.class and (string.sub(e.class, 1, 1) .. string.lower(string.sub(e.class, 2)))
            local text = A.StripRealm(e.name) .. (class and " (" .. class .. ")" or "")
            if e.sample then A.Print(text) else A.Announce(text) end
        elseif not e.guid then
            A.Select(e.name, nil, GetMouseButtonClicked())
        end
    end)
    r.edge = r:CreateTexture(nil, "BACKGROUND")
    r.edge:SetPoint("TOPLEFT", r, "TOPLEFT", -2, 2)
    r.edge:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 2, -2)
    A.Surface(r, 0.75)
    r.health = CreateFrame("StatusBar", nil, r)
    r.health:SetStatusBarTexture(A.GLOSS)
    r.health:SetAllPoints(r)
    r.health:SetMinMaxValues(0, 1)
    r.name = A.Text(r.health, 12)
    -- A hidden enemy: the spell's own icon at the left edge, the name after it.
    r.stealthIcon = r.health:CreateTexture(nil, "OVERLAY")
    r.stealthIcon:SetPoint("LEFT", r, "LEFT", 2, 0)
    r.stealthIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.stealthIcon:Hide()
    r.name:SetPoint("LEFT", r, "LEFT", 6, 0)
    -- Left: the name, then the health (or DEAD, STEALTH...). Right edge: the
    -- group's target count, then the yards (player's layout, 2026-11-23).
    r.status = A.Text(r.health, 12)
    r.status:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
    r.yards = A.Text(r.health, 12)
    r.yards:SetPoint("RIGHT", r, "RIGHT", -4, 0)
    r.count = A.Text(r.health, 12)
    r.count:SetPoint("RIGHT", r.yards, "LEFT", -6, 0)
    r.count:SetTextColor(1, 0.6, 0.1)
    -- Whom he targets, before the count.
    r.aim = A.Text(r.health, 12)
    r.aim:SetPoint("RIGHT", r.count, "LEFT", -6, 0)
    -- What holds him (crowd control, immunity) and its time, at the left edge.
    r.hold = Icon(r.health)
    r.hold:Hide()
    r.drs, r.lane = {}, {}
    r.mark = r.health:CreateTexture(nil, "OVERLAY")
    r.mark:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    r.mark:SetPoint("LEFT", r, "RIGHT", 3, 0)
    r.trinket, r.racial = Icon(r), Icon(r)
    r.cast = CreateFrame("StatusBar", nil, r)
    r.cast:SetStatusBarTexture(A.GLOSS)
    A.Surface(r.cast, 0.7)
    r.cast.text = A.Text(r.cast, 11)
    r.cast.text:SetPoint("LEFT", r.cast, "LEFT", 3, 0)
    r.cast.icon = r.cast:CreateTexture(nil, "ARTWORK")
    r.cast.icon:SetPoint("RIGHT", r.cast, "LEFT", -1, 0)
    -- The cast bar and its icon target the caster too (a heal, a polymorph).
    r.castButton = CreateFrame("Button", nil, r.cast)
    r.castButton:SetPoint("TOPLEFT", r.cast.icon, "TOPLEFT", 0, 0)
    r.castButton:SetPoint("BOTTOMRIGHT", r.cast, "BOTTOMRIGHT", 0, 0)
    A.UnitButton(r.castButton)
    r.cast.span = C_DurationUtil.CreateDuration()
    r.cast:Hide()
    r.wave = C_DurationUtil.CreateDuration()
    r.clock = C_DurationUtil.CreateDurationTextBinding()
    r.clock:SetFontString(r.status)
    r.clock:SetDuration(r.wave)
    -- Mana, rage or energy under the row.
    r.power = CreateFrame("StatusBar", nil, r)
    r.power:SetStatusBarTexture(A.GLOSS)
    r.power:SetMinMaxValues(0, 1)
    r.power:SetPoint("TOPLEFT", r, "BOTTOMLEFT", 0, -1)
    r.power:SetPoint("TOPRIGHT", r, "BOTTOMRIGHT", 0, -1)
    r.power:SetHeight(6)
    r.power:Hide()
    main.rows[i] = r
    return r
end

function F.Layout()
    local h = db.height
    main:SetWidth(db.width)
    for i, r in ipairs(main.rows) do
        r:SetWidth(db.width)
        r:SetHeight(h)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", main, "TOPLEFT", 0, -18 - (i - 1) * (h + GAP))
        for _, fs in ipairs({ r.name, r.status, r.count, r.yards }) do fs:SetFont("Fonts\\ARIALN.TTF", db.text, "OUTLINE") end
        r.cast.text:SetFont("Fonts\\ARIALN.TTF", math.max(8, db.text - 3), "OUTLINE")
        r.mark:SetWidth(h)
        r.mark:SetHeight(h)
        IconSize(r.trinket, h)
        r.stealthIcon:SetWidth(h - 4)
        r.stealthIcon:SetHeight(h - 4)
        r.stealthTex, r.lead = 0, nil -- the name is placed again at the next draw
        r.aim:SetFont("Fonts\\ARIALN.TTF", math.max(8, db.text - 2), "OUTLINE")
        IconSize(r.hold, h - 4)
        r.hold:ClearAllPoints()
        r.hold:SetPoint("LEFT", r, "LEFT", 2, 0)
        for j = 1, #r.drs do PlaceDR(r, j) end
        r.trinket:SetPoint("RIGHT", r, "LEFT", -3, 0)
        IconSize(r.racial, h)
        r.racial:SetPoint("RIGHT", r.trinket, "LEFT", -2, 0)
        r.cast:SetWidth(db.width * 0.75)
        r.cast:SetHeight(h)
        r.cast:SetPoint("RIGHT", r.racial, "LEFT", -3, 0)
        r.cast.icon:SetWidth(h)
        r.cast.icon:SetHeight(h)
        for j = 1, #r.lane do PlaceLane(r, j) end
    end
end
function F.Apply() F.Layout(); F.Draw() end

-- Rows ---------------------------------------------------------------------------
local function Power(r, e)
    local kind = e.sample and 0 or UnitPowerType(e.guid)
    local c = POWER[kind] or POWER[0]
    local max = e.sample and 1 or UnitPowerMax(e.guid)
    r.power:SetStatusBarColor(c[1], c[2], c[3])
    r.power:SetValue(e.sample and 0.6 or max and max > 0 and UnitPower(e.guid) / max or 0)
end
function F.Power(e)
    if e.row and e.row.entry == e then Power(e.row, e) end
end
-- A health change alone (Tracking.lua): the bar, and the percent where the row
-- shows it; out of view the percent goes with its clock, so the whole row.
function F.Health(e)
    local r = e.row
    if not r or r.entry ~= e then return end
    if e.hiddenAt and not e.visible then return F.DrawRow(e) end
    r.health:SetValue(e.dead and 0 or e.hp)
    local pct = PCT[math.floor(e.hp * 100 + 0.5)]
    if r.pct and r.pct ~= pct then r.pct = pct; r.status:SetText(pct) end
end

function F.DrawRow(e)
    local r = e.row
    if not r or r.entry ~= e then return end
    local cc = e.class and RAID_CLASS_COLORS[e.class]
    local hidden = e.stealth and not e.dead
    r.health:SetStatusBarColor(cc and cc.r or 0.5, cc and cc.g or 0.5, cc and cc.b or 0.5)
    r.health:SetValue(e.dead and 0 or e.hp)
    -- What holds him takes the left edge; else a hidden enemy's stealth spell.
    -- Not dimmed: the icon and the label say it (the player, 2026-11-23).
    local hold = not e.dead and e.hold or nil
    if hold then
        if r.holdOf ~= hold or r.holdTo ~= hold.to then
            r.holdOf, r.holdTo = hold, hold.to
            r.hold.tex:SetTexture(hold.icon or SpellIcon(hold.spell))
            if hold.to then r.hold.cd:SetCooldown(hold.from, hold.to - hold.from) else r.hold.cd:Clear() end
        end
        r.hold:Show()
    elseif r.holdOf then
        r.holdOf, r.holdTo = nil, nil
        r.hold.cd:Clear()
        r.hold:Hide()
    end
    local icon = not hold and hidden and e.stealthSpell and SpellIcon(e.stealthSpell) or nil
    if r.stealthTex ~= icon then
        r.stealthTex = icon
        r.stealthIcon:SetTexture(icon)
        r.stealthIcon:SetShown(icon and true or false)
    end
    local lead = (icon or hold) and true or false
    if r.lead ~= lead then
        r.lead = lead
        r.name:ClearAllPoints()
        r.name:SetPoint("LEFT", r, "LEFT", lead and db.height or 6, 0)
    end
    r.aim:SetText(e.sample and e.sampleAim or e.aim and not e.dead and AimText(e.aim) or "")
    local groups = e.dead and GROUPS or A.Spells.Groups(e, GROUPS)
    if e.dead then for i = #GROUPS, 1, -1 do GROUPS[i] = nil end end
    for i = 1, math.max(#groups, #r.drs) do
        local st, d = i <= 3 and groups[i], r.drs[i]
        if st then
            d = d or DRIcon(r, i)
            d.tex:SetTexture(st.icon or SpellIcon(st.spell))
            d.text:SetText(A.Spells.Label(st, st.group))
            d:Show()
        elseif d then
            d:Hide()
        end
    end
    e.short = e.short or A.StripRealm(e.name)
    r.name:SetText(db.hideRealm and e.short or e.name)
    r.pct = nil
    if hidden and e.hiddenAt and not e.visible then
        r.status:SetText(T.LABEL[e.stealth] or e.stealth)
        r.wave:SetTimeSpan(e.hiddenAt, e.hiddenAt + 3600)
        r.clock:SetTextFormat(HIDDEN[e.stealth] or e.stealth .. " {}", SINCE)
        r.clock:SetEnabled(true)
    elseif e.hiddenAt and not e.visible and not e.dead and not e.sample then
        -- Out of view: his last health and how long ago.
        local pct = math.floor(e.hp * 100 + 0.5)
        r.status:SetText(PCT[pct])
        r.wave:SetTimeSpan(e.hiddenAt, e.hiddenAt + 3600)
        UNSEEN[pct] = UNSEEN[pct] or PCT[pct] .. "  |cff9a9a9a{}|r"
        r.clock:SetTextFormat(UNSEEN[pct], SINCE)
        r.clock:SetEnabled(true)
    else
        r.clock:SetEnabled(false)
        -- Never in view yet: no health is known, so no percent is shown.
        local unseen = not (e.visible or e.hiddenAt or e.sample)
        if not (e.dead or e.feign or hidden or unseen) then r.pct = PCT[math.floor(e.hp * 100 + 0.5)] end
        r.status:SetText(e.dead and "DEAD" or e.feign and "|cffffd100FEIGN|r" or hidden and (T.LABEL[e.stealth] or e.stealth)
            or r.pct or "")
    end
    r.count:SetText(e.count and e.count > 0 and NUM[e.count] or "")
    r.yards:SetText(db.yards and not e.dead and (e.visible and A.YardText(e.yards, e.blocked)
        or not e.visible and e.lastYards and F.LastText(e.lastYards)) or "")
    if e.mark then SetRaidTargetIconTexture(r.mark, e.mark); r.mark:Show() else r.mark:Hide() end
    local edge = e.guid and (e.guid == T.target and GOLD or e.guid == T.focus and BLUE)
    if edge then r.edge:SetTexture(edge[1], edge[2], edge[3]); r.edge:Show() else r.edge:Hide() end
    if r.blank then r.blank = nil; r.trinket:Show() end
    -- The trinket of his side, which his race tells (teams of both factions
    -- meet in battlegrounds, servers/octowow.md); the other faction until known.
    local side = e.race and (HORDE[e.race] and "Horde" or "Alliance")
        or UnitFactionGroup("player") == "Horde" and "Alliance" or "Horde"
    if r.side ~= side then r.side = side; r.trinket.tex:SetTexture(TRINKET_ICON[side]) end
    -- A sweep is written when a use starts or the row shows another enemy.
    if r.trinketAt ~= e.trinketAt then
        r.trinketAt = e.trinketAt
        if e.trinketAt then r.trinket.cd:SetCooldown(e.trinketAt, 180) else r.trinket.cd:Clear() end
    end
    local racial = e.racial or (e.race and T.RACE[e.race])
    if racial and db.racials[T.RACIAL_KEY[racial]] == false then racial = nil end
    r.racial:SetShown(racial and true or false)
    if racial then r.racial.tex:SetTexture(SpellIcon(racial)) end
    -- A racial switched off has no sweep either.
    local racialAt = racial and e.racialAt or nil
    if r.racialAt ~= racialAt then
        r.racialAt = racialAt
        if racialAt then r.racial.cd:SetCooldown(racialAt, T.RACIAL[racial]) else r.racial.cd:Clear() end
    end
    if e.castTo and e.castTo > GetTime() and e.visible and not e.dead then
        r.cast.span:SetTimeSpan(e.castFrom, e.castTo)
        r.cast:SetTimerDuration(r.cast.span, Enum.StatusBarInterpolation.Immediate,
            e.channel and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime)
        if e.castLocked then r.cast:SetStatusBarColor(0.55, 0.55, 0.55)
        elseif e.channel then r.cast:SetStatusBarColor(0.3, 0.55, 1)
        else r.cast:SetStatusBarColor(1, 0.55, 0.1) end
        r.cast.text:SetText(e.castName)
        r.cast.icon:SetTexture(e.castIcon)
        r.cast:Show()
    else
        r.cast:Hide()
    end
    -- His cooldowns, newest by the trinket, while no cast covers the lane.
    local n = 0
    if e.cds and not e.dead and not r.cast:IsShown() then
        local max = LaneMax()
        for _, c in ipairs(e.cds) do
            if n >= max then break end
            n = n + 1
            local b = r.lane[n] or LaneIcon(r, n)
            if b.spell ~= c.spell or b.at ~= c.at then
                b.spell, b.at = c.spell, c.at
                b.tex:SetTexture(c.icon or SpellIcon(c.spell))
                b.cd:SetCooldown(c.at, c.secs)
            end
            b:Show()
        end
    end
    for i = n + 1, #r.lane do
        local b = r.lane[i]
        if b.at then b.spell, b.at = nil, nil; b.cd:Clear() end
        b:Hide()
    end
    -- Bound again only when the row shows another unit, not on every redraw.
    local unit = not e.sample and e.guid or nil
    if r.bound ~= unit then
        r.bound = unit
        A.Bind(r, unit)
        A.Bind(r.castButton, unit)
    end
    r.power:SetShown(unit and true or e.sample and true or false)
    if r.power:IsShown() then Power(r, e) end
end

-- A place for an enemy nobody has found yet: the frame shows the whole team from
-- the start, and the slot fills where it stands.
-- guess: one of the last team's not found yet (Roster.lua), his name greyed with a "?".
local function Blank(r, guess)
    r.entry, r.blank, r.guess = nil, true, guess
    if r.bound then r.bound = nil; A.Bind(r, nil); A.Bind(r.castButton, nil) end
    r.health:SetValue(0)
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", r, "LEFT", 6, 0)
    local cc = guess and guess.class and RAID_CLASS_COLORS[guess.class]
    r.name:SetText(not guess and "|cff8c8c8c?|r" or string.format("|cff%02x%02x%02x%s?|r",
        cc and cc.r * 140 or 140, cc and cc.g * 140 or 140, cc and cc.b * 140 or 140, A.StripRealm(guess.name)))
    r.clock:SetEnabled(false)
    r.status:SetText("")
    r.count:SetText("")
    r.yards:SetText("")
    r.stealthTex, r.lead = 0, nil
    r.stealthIcon:Hide()
    r.aim:SetText("")
    r.holdOf, r.holdTo = nil, nil
    r.hold.cd:Clear()
    r.hold:Hide()
    for _, d in ipairs(r.drs) do d:Hide() end
    for _, b in ipairs(r.lane) do b.spell, b.at = nil, nil; b.cd:Clear(); b:Hide() end
    r.edge:Hide()
    r.mark:Hide()
    r.cast:Hide()
    r.trinket:Hide()
    r.racial:Hide()
    r.power:Hide()
    r.trinketAt, r.racialAt = nil, nil
    r.trinket.cd:Clear()
    r.racial.cd:Clear()
end

-- In an arena the other team is as large as yours, found or not.
local function Total()
    return math.max(#roster, not R.preview and A.TeamSize() or 0)
end
-- "Enemies 4/5", and how many of them target you.
function F.Title()
    local dead, onMe, me = 0, 0, UnitGUID("player")
    for _, e in ipairs(roster) do
        if e.dead then dead = dead + 1
        elseif e.aim == me or e.sample and e.sampleAim then onMe = onMe + 1 end
    end
    local total = Total()
    main.title:SetText("Enemies " .. total - dead .. "/" .. total .. (onMe > 0 and "  |cffff3030" .. onMe .. " on you|r" or ""))
end

local dirty
function F.Draw()
    dirty = nil
    local total = A.zone.arena and Total() or R.preview and #roster or 0
    for i = 1, math.max(total, #main.rows) do
        local e, r = roster[i], main.rows[i]
        if i <= total and not r then r = Row(i); F.Layout() end
        if r then r.entry, r.guess = e, nil end
        if e then e.row = r; F.DrawRow(e); r:Show()
        elseif r and i <= total then Blank(r, R.Guess(i - #roster)); r:Show()
        elseif r then r:Hide() end
    end
    main:SetHeight(18 + total * (db.height + GAP))
    main:SetShown(db.show and total > 0)
    F.Title()
end
function F.Dirty()
    if not dirty then dirty = C_Timer.NewTimer(0, F.Draw) end
end

-- Key bindings (Bindings.xml, Key Bindings > AutoArena): target or focus enemy N,
-- as a left or right click on his row does; a row still a "?" does nothing.
BINDING_HEADER_AUTOARENA = "AutoArena"
for i = 1, 5 do
    _G["BINDING_NAME_AUTOARENA_TARGET" .. i] = "Target enemy " .. i
    _G["BINDING_NAME_AUTOARENA_FOCUS" .. i] = "Focus enemy " .. i
end
AutoArena = { Bind = function(i, focus)
    local r = main.rows[i]
    if r and r.entry and r:IsShown() then r:Click(focus and "RightButton" or "LeftButton") end
end }
