-- AutoArena: the minimap button (1.1.0). Click: a menu (the enemy frame, Preview
-- frames, the sounds and callouts); right-click: the page; drag: round the
-- minimap, the angle saved. AutoLazy's tray takes it in like any other minimap button.
local _, A = ...
local db = A.db
local RADIUS = 80 -- UNVERIFIED with a square minimap (Tweaks): there the tray holds it

local button = CreateFrame("Button", "AutoArena_Minimap", Minimap)

local function Place()
    local angle = math.rad(db.minimapAngle)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", RADIUS * math.cos(angle), RADIUS * math.sin(angle))
end

-- While dragged only: the angle from the minimap's centre to the pointer.
local function Drag()
    local x, y = GetCursorPosition()
    local scale, cx, cy = Minimap:GetEffectiveScale(), Minimap:GetCenter()
    db.minimapAngle = math.floor(math.deg(math.atan2(y / scale - cy, x / scale - cx)) + 0.5)
    Place()
end

-- The menu (API.md, Menus and dropdowns). A switch goes through the page's
-- setting, so the page and the frames follow it.
local function Is(key) return db[key] end
local function Flip(key) Settings.SetValue("AutoArena_" .. key, not db[key]) end
local function Previewing() return A.previewing end
local function Menu(_, root)
    root:CreateTitle("AutoArena")
    root:CreateCheckbox("Show enemy frame", Is, Flip, "show")
    root:CreateCheckbox("Preview frames", Previewing, function() A.Preview(not A.previewing) end)
    root:CreateCheckbox("Warning sounds", Is, Flip, "sounds")
    root:CreateCheckbox("Callouts to your team", Is, Flip, "callouts")
    root:CreateDivider()
    root:CreateButton("Settings", A.OpenPage)
end

button:SetSize(32, 32)
button:SetFrameStrata("MEDIUM")
button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
button:RegisterForDrag("LeftButton")
local icon = button:CreateTexture(nil, "BACKGROUND")
icon:SetSize(20, 20)
icon:SetPoint("CENTER", button, "CENTER", 0, 1)
icon:SetTexture("Interface\\AddOns\\AutoArena\\media\\AutoArena-Icon") -- two crossed swords in the arena's ring
local border = button:CreateTexture(nil, "OVERLAY")
border:SetSize(54, 54)
border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
-- The button by GetMouseButtonClicked: ClassicAPI's chained OnClick may call the
-- handler with no arguments (seen in play, 2026-11-23).
button:SetScript("OnClick", function()
    GameTooltip:Hide()
    if GetMouseButtonClicked() == "RightButton" then A.OpenPage() else MenuUtil.CreateContextMenu(button, Menu) end
end)
button:SetScript("OnEnter", function()
    GameTooltip:SetOwner(this, "ANCHOR_LEFT")
    GameTooltip:SetText("AutoArena")
    GameTooltip:AddLine("Click: the enemy frame, Preview, sounds. Right-click: settings. Drag: move.", 1, 1, 1)
    GameTooltip:Show()
end)
button:SetScript("OnLeave", function() GameTooltip:Hide() end)
button:SetScript("OnDragStart", function() GameTooltip:Hide(); this:SetScript("OnUpdate", Drag) end)
button:SetScript("OnDragStop", function() this:SetScript("OnUpdate", nil) end)
button:SetScript("OnHide", function() this:SetScript("OnUpdate", nil) end)
Place()

-- The page's switch.
function A.MinimapButton() button:SetShown(db.minimap) end
A.MinimapButton()
