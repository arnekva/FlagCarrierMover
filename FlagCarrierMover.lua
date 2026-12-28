-- Flag Carrier Mover: reposition Blizzard's battleground flag carrier frames.
--
-- The carrier frames live in ArenaEnemyFramesContainer, which Blizzard stacks
-- automatically on the right of the screen. We opt it out of that stack and
-- anchor it ourselves. The frames are protected, so that only happens out of
-- combat; anything requested during combat is applied when combat ends.

local ADDON = ...
local MIN_SCALE, MAX_SCALE = 0.5, 2.5
local EDGE = 8 -- gap between the box's right edge and the frames' container

local db, mover
local applying, pending, hooked = false, false, false

local function Print(msg)
    print("|cffffd100Flag Carrier Mover:|r " .. msg)
end

local function Apply()
    local c = ArenaEnemyFramesContainer
    if not c or not db or not db.x then return end -- never moved: leave default
    if InCombatLockdown() then
        pending = true
        return
    end
    pending = false
    applying = true
    c.ignoreFramePositionManager = true
    c:SetParent(UIParent)
    c:SetScale(db.scale)
    c:ClearAllPoints()
    c:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", db.x / db.scale - EDGE, db.y / db.scale)
    applying = false
end

-- If Blizzard's layout ever pulls the frames back, move them again.
local function HookContainer()
    local c = ArenaEnemyFramesContainer
    if hooked or not c then return end
    hooked = true
    local queued = false
    local function Reapply()
        if applying or queued or not db.x then return end
        queued = true
        C_Timer.After(0, function()
            queued = false
            Apply()
        end)
    end
    hooksecurefunc(c, "SetPoint", Reapply)
    hooksecurefunc(c, "SetParent", Reapply)
end

local function PlaceMover()
    mover:SetScale(db.scale)
    mover:ClearAllPoints()
    mover:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT",
        (db.x or -250) / db.scale, (db.y or -250) / db.scale)
end

local function SavePosition()
    -- Stored in UIParent units so it doesn't depend on our own scale.
    db.x = mover:GetRight() * db.scale - UIParent:GetRight()
    db.y = mover:GetTop() * db.scale - UIParent:GetTop()
    PlaceMover()
    Apply()
    if pending then Print("in combat, so the frames will move when combat ends.") end
end

local function SetScale(scale)
    if not db.x then SavePosition() end
    db.scale = math.max(MIN_SCALE, math.min(MAX_SCALE, scale))
    PlaceMover()
    Apply()
end

local function CreateMover()
    mover = CreateFrame("Frame", "FlagCarrierMoverBox", UIParent, "BackdropTemplate")
    mover:SetSize(150, 76)
    mover:SetFrameStrata("DIALOG")
    mover:SetClampedToScreen(true)
    mover:SetMovable(true)
    mover:EnableMouse(true)
    mover:EnableMouseWheel(true)
    mover:RegisterForDrag("LeftButton")
    mover:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    mover:SetBackdropColor(0, 0.4, 0.8, 0.45)
    mover:SetBackdropBorderColor(0.3, 0.8, 1, 1)

    local text = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER")
    text:SetText("Flag carriers\nDrag: move\nWheel: scale\nRight-click: lock")

    mover:SetScript("OnDragStart", function(self) self:StartMoving() end)
    mover:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false) -- we save the position ourselves
        SavePosition()
    end)
    mover:SetScript("OnMouseWheel", function(_, delta)
        SetScale(db.scale + delta * 0.05)
    end)
    mover:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then
            self:Hide()
            Print("locked.")
        end
    end)
    mover:Hide()
end

local function Toggle()
    if not mover then CreateMover() end
    if mover:IsShown() then
        mover:Hide()
        Print("locked.")
    else
        PlaceMover()
        mover:Show()
        Print("drag the blue box. Right-click it or type /fcm to lock.")
    end
end

SLASH_FLAGCARRIERMOVER1 = "/fcm"
SlashCmdList.FLAGCARRIERMOVER = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "" then
        if not ArenaEnemyFramesContainer then
            Print("couldn't find Blizzard's carrier frames. A game patch may have changed them.")
        end
        Toggle()
    elseif msg == "reset" then
        FlagCarrierMoverDB = nil
        ReloadUI() -- hands the frames back to Blizzard's own layout
    else
        Print("/fcm to unlock or lock, /fcm reset to restore the default position.")
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON then return end
        FlagCarrierMoverDB = FlagCarrierMoverDB or {}
        db = FlagCarrierMoverDB
        db.scale = db.scale or 1
        HookContainer()
        Apply()
    elseif event == "PLAYER_ENTERING_WORLD" then
        HookContainer()
        Apply()
    elseif pending then
        Apply()
    end
end)
