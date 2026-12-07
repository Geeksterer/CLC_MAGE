local addonName, ns = ...
if not ns.isMage then return end

local UI = {}
ns.UI = UI

local floor = math.floor
local sin = math.sin
local format = string.format
local GetTime = GetTime
local UnitExists = UnitExists
local UnitIsDead = UnitIsDead
local UnitCanAttack = UnitCanAttack
local UnitHealth = UnitHealth
local UnitHealthMax = UnitHealthMax
local UnitPower = UnitPower
local UnitPowerMax = UnitPowerMax
local UnitCastingInfo = UnitCastingInfo
local UnitChannelInfo = UnitChannelInfo
local UnitName = UnitName
local UnitClass = UnitClass
local UnitIsPlayer = UnitIsPlayer
local UnitIsUnit = UnitIsUnit
local UnitGUID = UnitGUID

-- Frame geometry (366 x 108)
-- Left Grid (3x2 = 110x72) | Center Priority (72 + 4 + 34 = 110x72) | Right Grid (3x2 = 110x72)
local FRAME_WIDTH = 366
local FRAME_HEIGHT = 108
local PAD = 8
local ZONE_GAP = 10
local ICON_GAP = 4
local TRACKER_SIZE = 34
local PRIMARY_SIZE = 72
local SECONDARY_SIZE = 34
local BAR_HEIGHT = 18
local CASTBAR_HEIGHT = 20
local CASTBAR_WIDTH = 244
local CASTTARGET_WIDTH = FRAME_WIDTH - CASTBAR_WIDTH - 4 -- 118px

-- Flash presets: color (r,g,b) and pulse speed
local FLASH_STYLES = {
    READY  = { r = 1.00, g = 0.88, b = 0.25, speed = 7.5 },  -- Cast-queue gold pulse
    URGENT = { r = 1.00, g = 0.20, b = 0.15, speed = 13.0 }, -- Urgent red pulse (Missing Armor/Pet, Defile on YOU, Scorch)
    PROC   = { r = 1.00, g = 0.55, b = 0.10, speed = 10.0 }, -- Proc orange pulse (Hot Streak / Missile Barrage / FoF / Brain Freeze)
}

UI.priorityButtons = {}
UI.trackerButtons = {}
UI.flashTime = 0
UI.targetCast = {
    active = false,
    isChannel = false,
    startTime = 0,
    endTime = 0,
    notInterruptible = false,
    lastTargetGUID = nil,
}

-- Format remaining timer cleanly for 34x34 icons
local function FormatTime(sec)
    if not sec or sec <= 0 then return "" end
    if sec >= 60 then
        return format("%dm", floor(sec / 60 + 0.5))
    elseif sec >= 10 then
        return format("%d", floor(sec + 0.5))
    else
        return format("%.1f", sec)
    end
end

-- Format Time-To-Die cleanly (m:ss or Xs)
local function FormatTTD(sec)
    if not sec or sec < 0 then return "" end
    local s = floor(sec + 0.5)
    if s >= 60 then
        return format("%d:%02d", floor(s / 60), s % 60)
    end
    return format("%ds", s)
end

-- Create a crisp 2.5px 4-edge glowing border + subtle inner highlight for 3.3.5a
local function CreateGlowOverlay(parent)
    local glow = CreateFrame("Frame", nil, parent)
    glow:SetPoint("TOPLEFT", parent, "TOPLEFT", -2, 2)
    glow:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 2, -2)
    glow:SetFrameLevel(parent:GetFrameLevel() + 4)

    local thickness = 2.5
    local top = glow:CreateTexture(nil, "OVERLAY")
    top:SetTexture(1, 1, 1, 1)
    top:SetBlendMode("ADD")
    top:SetPoint("TOPLEFT", glow, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", glow, "TOPRIGHT", 0, 0)
    top:SetHeight(thickness)

    local bottom = glow:CreateTexture(nil, "OVERLAY")
    bottom:SetTexture(1, 1, 1, 1)
    bottom:SetBlendMode("ADD")
    bottom:SetPoint("BOTTOMLEFT", glow, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", glow, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(thickness)

    local left = glow:CreateTexture(nil, "OVERLAY")
    left:SetTexture(1, 1, 1, 1)
    left:SetBlendMode("ADD")
    left:SetPoint("TOPLEFT", glow, "TOPLEFT", 0, -thickness)
    left:SetPoint("BOTTOMLEFT", glow, "BOTTOMLEFT", 0, thickness)
    left:SetWidth(thickness)

    local right = glow:CreateTexture(nil, "OVERLAY")
    right:SetTexture(1, 1, 1, 1)
    right:SetBlendMode("ADD")
    right:SetPoint("TOPRIGHT", glow, "TOPRIGHT", 0, -thickness)
    right:SetPoint("BOTTOMRIGHT", glow, "BOTTOMRIGHT", 0, thickness)
    right:SetWidth(thickness)

    local wash = glow:CreateTexture(nil, "OVERLAY")
    wash:SetTexture(1, 1, 1, 1)
    wash:SetBlendMode("ADD")
    wash:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -1)
    wash:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -1, 1)

    glow.edges = { top, bottom, left, right }
    glow.wash = wash
    glow:Hide()

    function glow:SetGlowColor(r, g, b, alpha)
        for i = 1, 4 do
            self.edges[i]:SetVertexColor(r, g, b, alpha)
        end
        self.wash:SetVertexColor(r, g, b, alpha * 0.22)
    end

    return glow
end

-- Create an individual icon slot (used for both priority buttons and tracker buttons)
local function CreateIconButton(parent, name, size, isPrimary)
    local btn = CreateFrame("Frame", name, parent)
    btn:SetWidth(size)
    btn:SetHeight(size)

    -- Dark border backing
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(0, 0, 0, 0.85)
    bg:SetAllPoints(btn)
    btn.bg = bg

    -- Spell icon texture (cropped slightly to remove Blizzard's muddy outer bevel)
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    btn.icon = icon

    -- Cooldown spiral
    local cd = CreateFrame("Cooldown", name .. "_Cooldown", btn, "CooldownFrameTemplate")
    cd:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
    cd:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
    btn.cooldown = cd

    -- Text overlay frame (sits above cooldown spiral so timers stay readable)
    local textLayer = CreateFrame("Frame", nil, btn)
    textLayer:SetAllPoints(btn)
    textLayer:SetFrameLevel(cd:GetFrameLevel() + 2)

    -- Center timer text
    local timerText = textLayer:CreateFontString(nil, "OVERLAY")
    timerText:SetFont("Fonts\\FRIZQT__.TTF", isPrimary and 16 or 12, "OUTLINE")
    timerText:SetPoint("CENTER", textLayer, "CENTER", 0, 0)
    timerText:SetTextColor(1, 1, 1, 1)
    btn.timerText = timerText

    -- Bottom-right stack count / charges / spell tag
    local stackText = textLayer:CreateFontString(nil, "OVERLAY")
    stackText:SetFont("Fonts\\FRIZQT__.TTF", isPrimary and 14 or 11, "OUTLINE")
    stackText:SetPoint("BOTTOMRIGHT", textLayer, "BOTTOMRIGHT", -2, 2)
    stackText:SetTextColor(1, 0.9, 0.2, 1)
    btn.stackText = stackText

    -- Top-left mini label (used for queue index)
    local tagText = textLayer:CreateFontString(nil, "OVERLAY")
    tagText:SetFont("Fonts\\FRIZQT__.TTF", isPrimary and 10 or 9, "OUTLINE")
    tagText:SetPoint("TOPLEFT", textLayer, "TOPLEFT", 2, -2)
    tagText:SetTextColor(0.85, 0.92, 1.0, 0.9)
    btn.tagText = tagText

    -- Flash glow overlay
    btn.glow = CreateGlowOverlay(btn)
    btn.flashMode = nil

    return btn
end

function UI:Initialize()
    local f = CreateFrame("Frame", "CLC_MAGE_MainFrame", UIParent)
    f:SetWidth(FRAME_WIDTH)
    f:SetHeight(FRAME_HEIGHT)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    f:SetBackdropColor(0.05, 0.07, 0.11, 0.88)
    f:SetBackdropBorderColor(0.32, 0.62, 0.85, 0.90)

    f:SetScript("OnDragStart", function(self)
        if not ns.db.locked then
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        ns.db.position = {
            point = point,
            relPoint = relPoint,
            x = floor(x + 0.5),
            y = floor(y + 0.5),
        }
    end)

    self.frame = f

    -- TOP ROW (Auto-hiding): Target Cast Bar (Left 244px) + Cast Target Pill (Right 118px)
    local castRow = CreateFrame("Frame", "CLC_MAGE_TargetCastRow", f)
    castRow:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 2)
    castRow:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, 2)
    castRow:SetHeight(CASTBAR_HEIGHT)
    castRow:Hide()
    self.castRow = castRow

    local castBarBg = CreateFrame("Frame", nil, castRow)
    castBarBg:SetPoint("TOPLEFT", castRow, "TOPLEFT", 0, 0)
    castBarBg:SetWidth(CASTBAR_WIDTH)
    castBarBg:SetHeight(CASTBAR_HEIGHT)
    castBarBg:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    castBarBg:SetBackdropColor(0.04, 0.06, 0.10, 0.95)
    castBarBg:SetBackdropBorderColor(0.35, 0.65, 0.88, 0.95)
    self.castBarBg = castBarBg

    local castIcon = castBarBg:CreateTexture(nil, "ARTWORK")
    castIcon:SetPoint("TOPLEFT", castBarBg, "TOPLEFT", 2, -2)
    castIcon:SetWidth(CASTBAR_HEIGHT - 4)
    castIcon:SetHeight(CASTBAR_HEIGHT - 4)
    castIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    castIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    self.castIcon = castIcon

    local castBar = CreateFrame("StatusBar", "CLC_MAGE_TargetCastBar", castBarBg)
    castBar:SetPoint("TOPLEFT", castIcon, "TOPRIGHT", 2, 0)
    castBar:SetPoint("BOTTOMRIGHT", castBarBg, "BOTTOMRIGHT", -2, 2)
    castBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    castBar:SetStatusBarColor(0.95, 0.70, 0.12, 1)
    castBar:SetMinMaxValues(0, 1)
    castBar:SetValue(0)
    self.castBar = castBar

    local castTimeText = castBar:CreateFontString(nil, "OVERLAY")
    castTimeText:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    castTimeText:SetPoint("RIGHT", castBar, "RIGHT", -4, 0)
    castTimeText:SetTextColor(1, 1, 1, 1)
    castTimeText:SetText("")
    self.castTimeText = castTimeText

    local castSpellText = castBar:CreateFontString(nil, "OVERLAY")
    castSpellText:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    castSpellText:SetPoint("LEFT", castBar, "LEFT", 4, 0)
    castSpellText:SetPoint("RIGHT", castTimeText, "LEFT", -4, 0)
    castSpellText:SetJustifyH("LEFT")
    castSpellText:SetTextColor(1, 1, 1, 1)
    castSpellText:SetText("")
    self.castSpellText = castSpellText

    -- Target-of-Target Pill (sits flush to the right of the cast bar â€” catches Defile target swap!)
    local castTargetBox = CreateFrame("Frame", "CLC_MAGE_TargetCastTarget", castRow)
    castTargetBox:SetPoint("TOPRIGHT", castRow, "TOPRIGHT", 0, 0)
    castTargetBox:SetWidth(CASTTARGET_WIDTH)
    castTargetBox:SetHeight(CASTBAR_HEIGHT)
    castTargetBox:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    castTargetBox:SetBackdropColor(0.05, 0.07, 0.11, 0.95)
    castTargetBox:SetBackdropBorderColor(0.32, 0.62, 0.85, 0.90)

    local castTargetText = castTargetBox:CreateFontString(nil, "OVERLAY")
    castTargetText:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    castTargetText:SetPoint("LEFT", castTargetBox, "LEFT", 4, 0)
    castTargetText:SetPoint("RIGHT", castTargetBox, "RIGHT", -4, 0)
    castTargetText:SetJustifyH("CENTER")
    castTargetText:SetText("")
    castTargetBox.text = castTargetText
    castTargetBox.glow = CreateGlowOverlay(castTargetBox)
    castTargetBox.flashMode = nil
    self.castTargetBox = castTargetBox

    -- Drag banner (only visible while unlocked; dynamically shifts above castRow when active)
    local dragBar = CreateFrame("Frame", nil, f)
    dragBar:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 2, -1)
    dragBar:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -2, -1)
    dragBar:SetHeight(16)
    dragBar:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    dragBar:SetBackdropColor(0.08, 0.16, 0.26, 0.92)
    dragBar:SetBackdropBorderColor(0.38, 0.72, 0.95, 0.95)
    local dragText = dragBar:CreateFontString(nil, "OVERLAY")
    dragText:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    dragText:SetPoint("CENTER", dragBar, "CENTER", 0, 0)
    dragText:SetText("|cff69ccf0CLC Mage|r - Drag to move (/clcmage lock)")
    self.dragBar = dragBar

    -- Subtle vertical dividers separating Left Trackers | Priority Queue | Right Trackers
    local leftDividerX = PAD + (TRACKER_SIZE * 3 + ICON_GAP * 2) + (ZONE_GAP / 2)
    local rightDividerX = leftDividerX + (ZONE_GAP / 2) + (PRIMARY_SIZE + ICON_GAP + SECONDARY_SIZE) + (ZONE_GAP / 2)

    local divL = f:CreateTexture(nil, "ARTWORK")
    divL:SetTexture(0.38, 0.72, 0.95, 0.35)
    divL:SetWidth(1)
    divL:SetHeight(PRIMARY_SIZE)
    divL:SetPoint("TOPLEFT", f, "TOPLEFT", leftDividerX, -PAD)

    local divR = f:CreateTexture(nil, "ARTWORK")
    divR:SetTexture(0.38, 0.72, 0.95, 0.35)
    divR:SetWidth(1)
    divR:SetHeight(PRIMARY_SIZE)
    divR:SetPoint("TOPLEFT", f, "TOPLEFT", rightDividerX, -PAD)

    -- 1. LEFT TRACKER GRID (Slots 1-6: Target Debuffs / AB Stacks)
    for i = 1, 6 do
        local col = (i - 1) % 3
        local row = floor((i - 1) / 3)
        local x = PAD + col * (TRACKER_SIZE + ICON_GAP)
        local y = -(PAD + row * (TRACKER_SIZE + ICON_GAP))

        local btn = CreateIconButton(f, "CLC_MAGE_Tracker" .. i, TRACKER_SIZE, false)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        self.trackerButtons[i] = btn
    end

    -- 2. CENTER PRIORITY QUEUE (Slot 1 = Primary 72x72, Slot 2 = Weave Next 34x34, Slot 3 = Preview 34x34)
    local centerStartX = PAD + (TRACKER_SIZE * 3 + ICON_GAP * 2) + ZONE_GAP

    local p1 = CreateIconButton(f, "CLC_MAGE_Priority1", PRIMARY_SIZE, true)
    p1:SetPoint("TOPLEFT", f, "TOPLEFT", centerStartX, -PAD)
    p1.tagText:SetText("NOW")
    self.priorityButtons[1] = p1

    local p2 = CreateIconButton(f, "CLC_MAGE_Priority2", SECONDARY_SIZE, false)
    p2:SetPoint("TOPLEFT", p1, "TOPRIGHT", ICON_GAP, 0)
    p2.tagText:SetText("2")
    self.priorityButtons[2] = p2

    local p3 = CreateIconButton(f, "CLC_MAGE_Priority3", SECONDARY_SIZE, false)
    p3:SetPoint("TOPLEFT", p2, "BOTTOMLEFT", 0, -ICON_GAP)
    p3.tagText:SetText("3")
    self.priorityButtons[3] = p3

    -- 3. RIGHT TRACKER GRID (Slots 7-12: Self Buffs, Procs, Cooldowns, Mana Gem, Gloves, Potion)
    local rightStartX = centerStartX + (PRIMARY_SIZE + ICON_GAP + SECONDARY_SIZE) + ZONE_GAP
    for i = 7, 12 do
        local idx = i - 6
        local col = (idx - 1) % 3
        local row = floor((idx - 1) / 3)
        local x = rightStartX + col * (TRACKER_SIZE + ICON_GAP)
        local y = -(PAD + row * (TRACKER_SIZE + ICON_GAP))

        local btn = CreateIconButton(f, "CLC_MAGE_Tracker" .. i, TRACKER_SIZE, false)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
        self.trackerButtons[i] = btn
    end

    -- 4. BOTTOM ROW: MANA BAR (Left 240px) + PHASE / STACK BADGE (Right 104px)
    local bottomY = -(PAD + PRIMARY_SIZE + 6)
    local manaWidth = 240
    local phaseWidth = FRAME_WIDTH - (PAD * 2) - manaWidth - 6

    local manaBg = CreateFrame("Frame", nil, f)
    manaBg:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, bottomY)
    manaBg:SetWidth(manaWidth)
    manaBg:SetHeight(BAR_HEIGHT)
    manaBg:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    manaBg:SetBackdropColor(0.03, 0.05, 0.12, 0.95)
    manaBg:SetBackdropBorderColor(0.30, 0.52, 0.78, 0.85)
    self.manaBg = manaBg

    local manaBar = CreateFrame("StatusBar", "CLC_MAGE_ManaBar", manaBg)
    manaBar:SetPoint("TOPLEFT", manaBg, "TOPLEFT", 2, -2)
    manaBar:SetPoint("BOTTOMRIGHT", manaBg, "BOTTOMRIGHT", -2, 2)
    manaBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    manaBar:SetStatusBarColor(0.14, 0.48, 0.95, 1)
    manaBar:SetMinMaxValues(0, 100)
    manaBar:SetValue(100)
    self.manaBar = manaBar

    -- Mana floor / Arcane Conserve threshold tick mark on Mana Bar
    local manaTick = manaBar:CreateTexture(nil, "OVERLAY")
    manaTick:SetTexture(1, 0.85, 0.2, 0.9)
    manaTick:SetWidth(2)
    manaTick:SetHeight(BAR_HEIGHT - 4)
    self.manaTick = manaTick

    local manaText = manaBar:CreateFontString(nil, "OVERLAY")
    manaText:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    manaText:SetPoint("CENTER", manaBar, "CENTER", 0, 0)
    manaText:SetTextColor(1, 1, 1, 1)
    manaText:SetText("100%")
    self.manaText = manaText

    -- Phase / Spec / Proc Indicator Badge
    local phaseBox = CreateFrame("Frame", "CLC_MAGE_PhaseBox", f)
    phaseBox:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, bottomY)
    phaseBox:SetWidth(phaseWidth)
    phaseBox:SetHeight(BAR_HEIGHT)
    phaseBox:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    phaseBox:SetBackdropColor(0.06, 0.09, 0.14, 0.95)
    phaseBox:SetBackdropBorderColor(0.32, 0.62, 0.85, 0.85)

    local phaseText = phaseBox:CreateFontString(nil, "OVERLAY")
    phaseText:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    phaseText:SetPoint("CENTER", phaseBox, "CENTER", 0, 0)
    phaseText:SetText("FIRE")
    phaseBox.text = phaseText
    phaseBox.glow = CreateGlowOverlay(phaseBox)
    phaseBox.flashMode = nil
    self.phaseBox = phaseBox

    -- 5. SUB-ROW DOCKED BADGES (Auto-hiding below the main frame)
    -- Bottom-Right: Time-To-Die (TTD) Badge docked directly under Phase box (only visible when certain)
    local ttdBox = CreateFrame("Frame", "CLC_MAGE_TTDBox", f)
    ttdBox:SetPoint("TOPRIGHT", phaseBox, "BOTTOMRIGHT", 0, -5)
    ttdBox:SetWidth(phaseWidth)
    ttdBox:SetHeight(BAR_HEIGHT)
    ttdBox:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    ttdBox:SetBackdropColor(0.06, 0.08, 0.10, 0.95)
    ttdBox:SetBackdropBorderColor(0.35, 0.65, 0.45, 0.9)
    local ttdText = ttdBox:CreateFontString(nil, "OVERLAY")
    ttdText:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    ttdText:SetPoint("CENTER", ttdBox, "CENTER", 0, 0)
    ttdText:SetText("")
    ttdBox.text = ttdText
    ttdBox:Hide()
    self.ttdBox = ttdBox

    -- Bottom-Left: High-Priority Missing Elemental (Frost) / Missing Armor Banner docked under Mana Bar
    local alertBanner = CreateFrame("Frame", "CLC_MAGE_AlertBanner", f)
    alertBanner:SetPoint("TOPLEFT", manaBg, "BOTTOMLEFT", 0, -5)
    alertBanner:SetWidth(manaWidth)
    alertBanner:SetHeight(BAR_HEIGHT)
    alertBanner:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    alertBanner:SetBackdropColor(0.38, 0.04, 0.04, 0.95)
    alertBanner:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
    local alertText = alertBanner:CreateFontString(nil, "OVERLAY")
    alertText:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    alertText:SetPoint("CENTER", alertBanner, "CENTER", 0, 0)
    alertText:SetText("|cffffffffNO ARMOR ACTIVE|r")
    alertBanner.text = alertText
    alertBanner.glow = CreateGlowOverlay(alertBanner)
    alertBanner.flashMode = nil
    alertBanner:Hide()
    self.alertBanner = alertBanner

    -- Apply saved settings and clear icons to clean standby state
    self:ApplyScale()
    self:ResetPosition(true)
    self:SetLocked(ns.db.locked)
    self:UpdateManaTick()
    self:ClearAllSlots()
    self:UpdateMana()
    self:UpdatePhaseBadge()
    self:UpdateTTD()
    self:UpdateAlertBanner()
    self:UpdateTargetCastBar()
    self:UpdateVisibility()
end

function UI:UpdateDragBarAnchor()
    if not self.dragBar or not self.frame then return end
    self.dragBar:ClearAllPoints()
    if self.castRow and self.castRow:IsShown() then
        self.dragBar:SetPoint("BOTTOMLEFT", self.castRow, "TOPLEFT", 2, 2)
        self.dragBar:SetPoint("BOTTOMRIGHT", self.castRow, "TOPRIGHT", -2, 2)
    else
        self.dragBar:SetPoint("BOTTOMLEFT", self.frame, "TOPLEFT", 2, -1)
        self.dragBar:SetPoint("BOTTOMRIGHT", self.frame, "TOPRIGHT", -2, -1)
    end
end

function UI:ApplyScale()
    if self.frame then
        self.frame:SetScale(ns.db.scale or 1.0)
    end
end

function UI:ResetPosition(useSaved)
    if not self.frame then return end
    local pos = useSaved and ns.db.position or { point = "CENTER", relPoint = "CENTER", x = 0, y = -160 }
    self.frame:ClearAllPoints()
    self.frame:SetPoint(pos.point or "CENTER", UIParent, pos.relPoint or "CENTER", pos.x or 0, pos.y or -160)
end

function UI:SetLocked(locked)
    if not self.frame then return end
    self.frame:EnableMouse(not locked)
    if locked then
        self.dragBar:Hide()
    else
        self:UpdateDragBarAnchor()
        self.dragBar:Show()
    end
end

function UI:UpdateManaTick()
    if not self.manaBar or not self.manaTick then return end
    local pct = (ns.db.manaThreshold or 35) / 100
    local innerWidth = 236 -- 240 - 4px inset
    self.manaTick:ClearAllPoints()
    self.manaTick:SetPoint("CENTER", self.manaBar, "LEFT", innerWidth * pct, 0)
end

function UI:UpdateMana()
    if not self.manaBar then return end
    local curr = UnitPower("player", 0) or 0
    local maxMana = UnitPowerMax("player", 0) or 1
    if maxMana <= 0 then maxMana = 1 end
    local pct = (curr / maxMana) * 100

    self.manaBar:SetMinMaxValues(0, maxMana)
    self.manaBar:SetValue(curr)
    self.manaText:SetText(format("%d%%  (%d)", floor(pct + 0.5), curr))

    if pct <= (ns.db.manaThreshold or 35) then
        self.manaBar:SetStatusBarColor(0.85, 0.25, 0.35, 1)
    else
        self.manaBar:SetStatusBarColor(0.14, 0.48, 0.95, 1)
    end
end

function UI:UpdatePhaseBadge()
    if not self.phaseBox or ns.testMode then return end

    local spec = ns.spec or "FIRE"
    local st = ns.state
    local hasHostile = UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target")

    if not hasHostile then
        local shortName = (spec == "ARCANE" and "ARCANE")
            or (spec == "FIRE" and (ns.db.scorchMode and "FIRE*" or "FIRE"))
            or (spec == "FROSTFIRE" and (ns.db.scorchMode and "FFB*" or "FFB"))
            or "FROST"
        self.phaseBox.text:SetText("|cff69ccf0" .. shortName .. "|r")
        self.phaseBox:SetBackdropColor(0.06, 0.09, 0.14, 0.95)
        self.phaseBox:SetBackdropBorderColor(0.32, 0.62, 0.85, 0.85)
        self.phaseBox.flashMode = nil
        self.phaseBox.glow:Hide()
        return
    end

    local hp = UnitHealth("target") or 0
    local hpMax = UnitHealthMax("target") or 1
    if hpMax <= 0 then hpMax = 1 end
    local pct = (hp / hpMax) * 100

    -- AoE Mode indicator keeps target HP% visible while signaling AoE suspension
    if st and st.aoeMode then
        self.phaseBox.text:SetText(format("|cff33e6ffAOE %d%%|r", floor(pct)))
        self.phaseBox:SetBackdropColor(0.04, 0.20, 0.26, 0.95)
        self.phaseBox:SetBackdropBorderColor(0.20, 0.85, 1.00, 1.0)
        self.phaseBox.flashMode = nil
        self.phaseBox.glow:Hide()
        return
    end

    if spec == "ARCANE" then
        local stacks = (st and st.arcaneBlastStacks) or 0
        local manaPct = (st and st.manaPct) or 100
        local floorCut = ns.db.manaThreshold or 35
        local burnTTD = ns.db.arcaneBurnTTD or 45
        local inBurn = st and (
            st.arcanePowerActive
            or st.icyVeinsActive
            or (st.isBoss and st.targetTTD ~= nil and st.targetTTD <= burnTTD)
        )

        if inBurn then
            self.phaseBox.text:SetText(format("|cffff66ffBURN x%d|r", stacks))
            self.phaseBox:SetBackdropColor(0.28, 0.06, 0.28, 0.95)
            self.phaseBox:SetBackdropBorderColor(0.95, 0.35, 1.00, 1.0)
            self.phaseBox.flashMode = "PROC"
        elseif manaPct <= floorCut then
            self.phaseBox.text:SetText(format("|cffffb326CONS x%d|r", stacks))
            self.phaseBox:SetBackdropColor(0.26, 0.16, 0.04, 0.95)
            self.phaseBox:SetBackdropBorderColor(0.95, 0.70, 0.20, 1.0)
            self.phaseBox.flashMode = nil
            self.phaseBox.glow:Hide()
        else
            local stackColor = (stacks >= 4 and "ffaa44") or (stacks >= 3 and "69ccf0") or "cccccc"
            self.phaseBox.text:SetText(format("|cff%sAB x%d %d%%|r", stackColor, stacks, floor(pct)))
            self.phaseBox:SetBackdropColor(0.06, 0.09, 0.14, 0.95)
            self.phaseBox:SetBackdropBorderColor(0.32, 0.62, 0.85, 0.85)
            self.phaseBox.flashMode = nil
            self.phaseBox.glow:Hide()
        end

    elseif spec == "FIRE" or spec == "FROSTFIRE" then
        local tag = (spec == "FIRE") and "FIRE" or "FFB"
        if ns.db.scorchMode then
            tag = tag .. "*"
        end
        if pct <= 35 then
            self.phaseBox.text:SetText(format("|cffff6633FURY %d%%|r", floor(pct)))
            self.phaseBox:SetBackdropColor(0.34, 0.10, 0.04, 0.95)
            self.phaseBox:SetBackdropBorderColor(1.00, 0.42, 0.15, 1.0)
            self.phaseBox.flashMode = "PROC"
        else
            local colorHex = ns.db.scorchMode and "ffdd77" or "cccccc"
            self.phaseBox.text:SetText(format("|cff%s%s %d%%|r", colorHex, tag, floor(pct)))
            self.phaseBox:SetBackdropColor(0.06, 0.09, 0.14, 0.95)
            self.phaseBox:SetBackdropBorderColor(0.32, 0.62, 0.85, 0.85)
            self.phaseBox.flashMode = nil
            self.phaseBox.glow:Hide()
        end

    else -- FROST
        local fofStacks = (st and st.fofStacks) or 0
        local hasBF = (st and st.brainFreezeActive) or false
        if fofStacks > 0 then
            self.phaseBox.text:SetText(format("|cff55ddffFoF x%d %d%%|r", fofStacks, floor(pct)))
            self.phaseBox:SetBackdropColor(0.05, 0.20, 0.34, 0.95)
            self.phaseBox:SetBackdropBorderColor(0.35, 0.85, 1.00, 1.0)
            self.phaseBox.flashMode = "PROC"
        elseif hasBF then
            self.phaseBox.text:SetText(format("|cffffb833BF %d%%|r", floor(pct)))
            self.phaseBox:SetBackdropColor(0.24, 0.14, 0.04, 0.95)
            self.phaseBox:SetBackdropBorderColor(1.00, 0.72, 0.20, 1.0)
            self.phaseBox.flashMode = "READY"
        else
            self.phaseBox.text:SetText(format("|cffccccccFROST %d%%|r", floor(pct)))
            self.phaseBox:SetBackdropColor(0.06, 0.09, 0.14, 0.95)
            self.phaseBox:SetBackdropBorderColor(0.32, 0.62, 0.85, 0.85)
            self.phaseBox.flashMode = nil
            self.phaseBox.glow:Hide()
        end
    end
end

-- Update docked Time-To-Die badge (strictly hidden whenever uncertain or disabled)
function UI:UpdateTTD()
    if not self.ttdBox or ns.testMode then return end

    local st = ns.state
    if ns.db.showTTD == false or not st or not st.hasHostileTarget or st.targetTTD == nil then
        self.ttdBox:Hide()
        return
    end

    local ttd = st.targetTTD
    local spec = ns.spec or "FIRE"
    local label = FormatTTD(ttd)

    local greenCut, amberCut
    if spec == "ARCANE" then
        greenCut = ns.db.arcaneBurnTTD or 45
        amberCut = 15
    else
        greenCut = 30
        amberCut = ns.db.livingBombMinTTD or (ns.BossDetect and ns.BossDetect.LB_MIN_TTD) or 12
    end

    if ttd >= greenCut then
        self.ttdBox.text:SetText("|cff66ff88TTD " .. label .. "|r")
        self.ttdBox:SetBackdropColor(0.05, 0.14, 0.08, 0.95)
        self.ttdBox:SetBackdropBorderColor(0.30, 0.78, 0.45, 0.95)
    elseif ttd >= amberCut then
        self.ttdBox.text:SetText("|cffffb833TTD " .. label .. "|r")
        self.ttdBox:SetBackdropColor(0.22, 0.14, 0.04, 0.95)
        self.ttdBox:SetBackdropBorderColor(0.95, 0.68, 0.18, 0.95)
    else
        self.ttdBox.text:SetText("|cffff4444TTD " .. label .. "|r")
        self.ttdBox:SetBackdropColor(0.28, 0.05, 0.05, 0.95)
        self.ttdBox:SetBackdropBorderColor(1.00, 0.25, 0.20, 0.95)
    end

    self.ttdBox:Show()
end

-- Update bottom-left alert banner:
--   Frost: Missing Water Elemental (only when talented & off cooldown / summonable)
--   All specs: Missing Mage Armor (Molten Armor / Mage Armor / Ice Armor)
function UI:UpdateAlertBanner()
    if not self.alertBanner or ns.testMode then return end

    local st = ns.state
    if not st then
        self.alertBanner.flashMode = nil
        self.alertBanner.glow:Hide()
        self.alertBanner:Hide()
        return
    end

    local spec = ns.spec or "FIRE"

    -- Priority 1 (Frost): Summonable Water Elemental missing
    if spec == "FROST" and ns.db.frostTrackPetAlert ~= false and st.needsPet then
        self.alertBanner.text:SetText("|cffffffffNO PET â€” SUMMON ELEMENTAL|r")
        self.alertBanner:SetBackdropColor(0.38, 0.04, 0.04, 0.95)
        self.alertBanner:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
        self.alertBanner.flashMode = "URGENT"
        self.alertBanner:Show()
        return
    end

    -- Priority 2 (All specs): Missing Armor Buff (Molten / Mage / Ice Armor)
    if ns.db.showArmorAlert ~= false and st.needsArmor then
        local msg = (spec == "FIRE" or spec == "FROSTFIRE")
            and "|cffffffffNO ARMOR â€” CAST MOLTEN ARMOR|r"
            or "|cffffffffNO ARMOR â€” CAST MAGE / MOLTEN ARMOR|r"
        self.alertBanner.text:SetText(msg)
        if st.inCombat then
            self.alertBanner:SetBackdropColor(0.38, 0.04, 0.04, 0.95)
            self.alertBanner:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
            self.alertBanner.flashMode = "URGENT"
        else
            self.alertBanner:SetBackdropColor(0.26, 0.16, 0.04, 0.95)
            self.alertBanner:SetBackdropBorderColor(0.95, 0.72, 0.20, 0.95)
            self.alertBanner.flashMode = "READY"
        end
        self.alertBanner:Show()
        return
    end

    self.alertBanner.flashMode = nil
    self.alertBanner.glow:Hide()
    self.alertBanner:Hide()
end

-- Update the Target-of-Target pill next to the cast bar (class-colored, flashes red "Â» YOU Â«" on self-target)
function UI:UpdateTargetCastTarget(force)
    if not self.castTargetBox or ns.testMode then return end
    if not self.castRow or not self.castRow:IsShown() then return end

    local ttGUID = UnitExists("targettarget") and UnitGUID("targettarget") or nil
    if not force and ttGUID == self.targetCast.lastTargetGUID then
        return
    end
    self.targetCast.lastTargetGUID = ttGUID

    if not ttGUID then
        self.castTargetBox.text:SetText("|cff777777â€”|r")
        self.castTargetBox:SetBackdropColor(0.05, 0.07, 0.11, 0.95)
        self.castTargetBox:SetBackdropBorderColor(0.32, 0.62, 0.85, 0.90)
        self.castTargetBox.flashMode = nil
        self.castTargetBox.glow:Hide()
        return
    end

    if UnitIsUnit("targettarget", "player") then
        self.castTargetBox.text:SetText("|cffffffffÂ» YOU Â«|r")
        self.castTargetBox:SetBackdropColor(0.62, 0.05, 0.05, 0.98)
        self.castTargetBox:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
        self.castTargetBox.flashMode = "URGENT"
        return
    end

    local name = UnitName("targettarget") or ""
    local hex = "ffffff"
    if UnitIsPlayer("targettarget") then
        local _, cls = UnitClass("targettarget")
        local c = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
        if c then
            hex = format("%02x%02x%02x", floor(c.r * 255), floor(c.g * 255), floor(c.b * 255))
        end
    else
        hex = "ffd27d"
    end

    self.castTargetBox.text:SetText("|cff" .. hex .. name .. "|r")
    self.castTargetBox:SetBackdropColor(0.05, 0.07, 0.11, 0.95)
    self.castTargetBox:SetBackdropBorderColor(0.32, 0.62, 0.85, 0.90)
    self.castTargetBox.flashMode = nil
    self.castTargetBox.glow:Hide()
end

-- Inspect target cast / channel state and update the top Target Cast Bar
function UI:UpdateTargetCastBar()
    if not self.castRow or ns.testMode then return end

    if ns.db.showTargetCastBar == false or not UnitExists("target") then
        self.targetCast.active = false
        self.targetCast.lastTargetGUID = nil
        self.castTargetBox.flashMode = nil
        self.castTargetBox.glow:Hide()
        self.castRow:Hide()
        self:UpdateDragBarAnchor()
        return
    end

    -- 3.3.5a UnitCastingInfo: name, rank, text, texture, startTime, endTime, isTradeSkill, castID, notInterruptible
    local name, _, text, texture, startMS, endMS, _, _, notInterruptible = UnitCastingInfo("target")
    local isChannel = false

    if not name then
        -- 3.3.5a UnitChannelInfo: name, rank, text, texture, startTime, endTime, isTradeSkill, notInterruptible
        name, _, text, texture, startMS, endMS, _, notInterruptible = UnitChannelInfo("target")
        isChannel = (name ~= nil)
    end

    if not name or not startMS or not endMS or endMS <= startMS then
        self.targetCast.active = false
        self.targetCast.lastTargetGUID = nil
        self.castTargetBox.flashMode = nil
        self.castTargetBox.glow:Hide()
        self.castRow:Hide()
        self:UpdateDragBarAnchor()
        return
    end

    local startSec = startMS / 1000
    local endSec = endMS / 1000
    local now = GetTime()
    local rem = endSec - now
    if rem <= 0 then
        self.targetCast.active = false
        self.castRow:Hide()
        self:UpdateDragBarAnchor()
        return
    end

    self.targetCast.active = true
    self.targetCast.isChannel = isChannel
    self.targetCast.startTime = startSec
    self.targetCast.endTime = endSec
    self.targetCast.notInterruptible = notInterruptible and true or false

    self.castIcon:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
    self.castSpellText:SetText((text and text ~= "") and text or name)
    self.castTimeText:SetText(format("%.1fs", rem))

    if notInterruptible then
        self.castBar:SetStatusBarColor(0.75, 0.22, 0.25, 1)
        self.castBarBg:SetBackdropBorderColor(0.65, 0.65, 0.72, 0.95)
    elseif isChannel then
        self.castBar:SetStatusBarColor(0.18, 0.74, 0.90, 1)
        self.castBarBg:SetBackdropBorderColor(0.35, 0.80, 0.95, 0.95)
    else
        self.castBar:SetStatusBarColor(0.95, 0.70, 0.12, 1)
        self.castBarBg:SetBackdropBorderColor(1.00, 0.80, 0.25, 0.95)
    end

    local dur = endSec - startSec
    local progress = isChannel and (rem / dur) or ((now - startSec) / dur)
    if progress < 0 then progress = 0 end
    if progress > 1 then progress = 1 end
    self.castBar:SetValue(progress)

    self.castRow:Show()
    self:UpdateTargetCastTarget(true)
    self:UpdateDragBarAnchor()
end

-- Per-frame smooth progress + Defile target-swap polling for Target Cast Bar
function UI:TickTargetCastBar(elapsed)
    if ns.testMode or not self.targetCast.active or not self.castRow then
        return
    end

    if not UnitExists("target") then
        self:UpdateTargetCastBar()
        return
    end

    local now = GetTime()
    local tc = self.targetCast
    local rem = tc.endTime - now
    if rem <= 0 then
        self:UpdateTargetCastBar()
        return
    end

    local dur = tc.endTime - tc.startTime
    if dur > 0 then
        local progress = tc.isChannel and (rem / dur) or ((now - tc.startTime) / dur)
        if progress < 0 then progress = 0 end
        if progress > 1 then progress = 1 end
        self.castBar:SetValue(progress)
    end
    self.castTimeText:SetText(format("%.1fs", rem))

    -- Lightweight GUID-cached poll catches LK Defile target snaps within 1 frame
    self:UpdateTargetCastTarget(false)
end

function UI:UpdateVisibility()
    if not self.frame then return end
    if ns.testMode or not ns.db.locked then
        self.frame:Show()
        return
    end

    local vis = ns.db.visibility or "ALWAYS"
    if vis == "ALWAYS" then
        self.frame:Show()
    elseif vis == "COMBAT" then
        if ns.inCombat then self.frame:Show() else self.frame:Hide() end
    elseif vis == "TARGET" then
        if ns.inCombat or (UnitExists("target") and UnitCanAttack("player", "target")) then
            self.frame:Show()
        else
            self.frame:Hide()
        end
    end
end

-- Public API for Rotation Engines
function UI:SetPrioritySlot(slotIdx, iconTexture, flashMode, cdStart, cdDur, subTag)
    local btn = self.priorityButtons[slotIdx]
    if not btn then return end

    if not iconTexture then
        btn.icon:SetTexture(0.06, 0.08, 0.12, 0.7)
        btn.icon:SetDesaturated(false)
        btn.timerText:SetText("")
        btn.stackText:SetText("")
        btn.flashMode = nil
        btn.glow:Hide()
        CooldownFrame_SetTimer(btn.cooldown, 0, 0, 0)
        return
    end

    btn.icon:SetTexture(iconTexture)
    btn.icon:SetDesaturated(false)
    btn.icon:SetAlpha(1)
    btn.stackText:SetText(subTag or "")
    btn.flashMode = flashMode
    if not flashMode then
        btn.glow:Hide()
    end

    if cdStart and cdDur and cdDur > 0 then
        CooldownFrame_SetTimer(btn.cooldown, cdStart, cdDur, 1)
    else
        CooldownFrame_SetTimer(btn.cooldown, 0, 0, 0)
    end
end

-- Public API for Tracker Engine
function UI:SetTrackerSlot(slotIdx, iconTexture, remaining, stacks, isActive, flashMode, cdStart, cdDur)
    local btn = self.trackerButtons[slotIdx]
    if not btn then return end

    if not iconTexture then
        btn.icon:SetTexture(0.06, 0.08, 0.12, 0.5)
        btn.icon:SetDesaturated(false)
        btn.icon:SetAlpha(0.45)
        btn.timerText:SetText("")
        btn.stackText:SetText("")
        btn.flashMode = nil
        btn.glow:Hide()
        CooldownFrame_SetTimer(btn.cooldown, 0, 0, 0)
        return
    end

    btn.icon:SetTexture(iconTexture)
    btn.icon:SetDesaturated(not isActive)
    btn.icon:SetAlpha(isActive and 1.0 or 0.45)

    local tStr = FormatTime(remaining)
    btn.timerText:SetText(tStr)
    if remaining and remaining > 0 and remaining <= 4 then
        btn.timerText:SetTextColor(1, 0.3, 0.25, 1)
    else
        btn.timerText:SetTextColor(1, 1, 1, 1)
    end

    btn.stackText:SetText((stacks and stacks > 0) and tostring(stacks) or "")
    btn.flashMode = flashMode
    if not flashMode then
        btn.glow:Hide()
    end

    if cdStart and cdDur and cdDur > 0 then
        CooldownFrame_SetTimer(btn.cooldown, cdStart, cdDur, 1)
    else
        CooldownFrame_SetTimer(btn.cooldown, 0, 0, 0)
    end
end

function UI:ClearAllSlots()
    for i = 1, 3 do
        self:SetPrioritySlot(i, nil)
    end
    for i = 1, 12 do
        self:SetTrackerSlot(i, nil)
    end
end

-- Smooth pulse driver for all flashing buttons + Phase box + Alert banner + Defile target pill
function UI:TickFlash(elapsed)
    self.flashTime = self.flashTime + elapsed

    local function updateGlow(frameObj)
        if not frameObj or not frameObj.glow then return end
        local mode = frameObj.flashMode
        if mode and FLASH_STYLES[mode] then
            local style = FLASH_STYLES[mode]
            local alpha = 0.45 + 0.55 * (0.5 + 0.5 * sin(self.flashTime * style.speed))
            frameObj.glow:SetGlowColor(style.r, style.g, style.b, alpha)
            frameObj.glow:Show()
        elseif frameObj.glow:IsShown() then
            frameObj.glow:Hide()
        end
    end

    for i = 1, 3 do
        updateGlow(self.priorityButtons[i])
    end
    for i = 1, 12 do
        updateGlow(self.trackerButtons[i])
    end
    updateGlow(self.phaseBox)
    updateGlow(self.alertBanner)
    updateGlow(self.castTargetBox)
end

function UI:OnSpecChanged()
    if ns.testMode then
        self:SetTestMode(true)
    else
        self:UpdatePhaseBadge()
        self:UpdateAlertBanner()
    end
end

-- Preview Mode (/clcmage test) using real 3.3.5a Mage spell icons across all 4 specs
function UI:SetTestMode(enabled)
    if not enabled then
        self:ClearAllSlots()
        self.targetCast.active = false
        self.targetCast.lastTargetGUID = nil
        self:UpdatePhaseBadge()
        self:UpdateTTD()
        self:UpdateAlertBanner()
        self:UpdateTargetCastBar()
        self:UpdateVisibility()
        return
    end

    self.frame:Show()
    local spec = ns.spec or "FIRE"

    if spec == "ARCANE" then
        self:SetPrioritySlot(1, ns:GetSpellIcon(5143), "PROC", 0, 0, "AM")
        self:SetPrioritySlot(2, ns:GetSpellIcon(30451), nil, 0, 0, "AB")
        self:SetPrioritySlot(3, ns:GetSpellIcon(30451), nil, 0, 0, "AB")

        self:SetTrackerSlot(1, ns:GetSpellIcon(36032), 4.2, 4, true, "READY")
        self:SetTrackerSlot(2, ns:GetSpellIcon(22959), 21.0, 0, true, nil)
        self:SetTrackerSlot(3, ns:GetSpellIcon(31589), 11.5, 0, true, nil)
        self:SetTrackerSlot(4, nil)
        self:SetTrackerSlot(5, nil)
        self:SetTrackerSlot(6, nil)

        self:SetTrackerSlot(7, ns:GetSpellIcon(44401), 12.8, 0, true, "PROC")
        self:SetTrackerSlot(8, ns:GetSpellIcon(12042), 9.4, 0, true, "PROC")
        self:SetTrackerSlot(9, ns:GetSpellIcon(12472), 0, 0, true, nil)
        self:SetTrackerSlot(10, ns:GetSpellIcon(12051), 0, 0, true, nil)
        self:SetTrackerSlot(11, ns:GetSpellIcon(42985), 0, 3, true, "READY")
        self:SetTrackerSlot(12, ns:GetSpellIcon(54758), 18.0, 0, false, nil)

        self.phaseBox.text:SetText("|cffff66ffBURN x4|r")
        self.phaseBox:SetBackdropColor(0.28, 0.06, 0.28, 0.95)
        self.phaseBox:SetBackdropBorderColor(0.95, 0.35, 1.00, 1.0)
        self.phaseBox.flashMode = "PROC"

        self.alertBanner.text:SetText("|cffffffffNO ARMOR â€” CAST MAGE / MOLTEN ARMOR|r")
        self.alertBanner:SetBackdropColor(0.26, 0.16, 0.04, 0.95)
        self.alertBanner:SetBackdropBorderColor(0.95, 0.72, 0.20, 0.95)
        self.alertBanner.flashMode = "READY"
        self.alertBanner:Show()

    elseif spec == "FIRE" then
        self:SetPrioritySlot(1, ns:GetSpellIcon(11366), "PROC", 0, 0, "PYRO")
        self:SetPrioritySlot(2, ns:GetSpellIcon(44457), "READY", 0, 0, "LB")
        self:SetPrioritySlot(3, ns:GetSpellIcon(133), nil, 0, 0, "FB")

        self:SetTrackerSlot(1, ns:GetSpellIcon(44457), 8.6, 0, true, nil)
        self:SetTrackerSlot(2, ns:GetSpellIcon(12654), 3.4, 0, true, nil)
        self:SetTrackerSlot(3, ns:GetSpellIcon(22959), 18.0, 0, true, nil)
        self:SetTrackerSlot(4, nil)
        self:SetTrackerSlot(5, nil)
        self:SetTrackerSlot(6, nil)

        self:SetTrackerSlot(7, ns:GetSpellIcon(48108), 8.2, 0, true, "PROC")
        self:SetTrackerSlot(8, ns:GetSpellIcon(29074), 0, 1, true, "READY")
        self:SetTrackerSlot(9, ns:GetSpellIcon(11129), 0, 0, true, nil)
        self:SetTrackerSlot(10, ns:GetSpellIcon(55342), 0, 0, true, nil)
        self:SetTrackerSlot(11, ns:GetSpellIcon(54758), 22.0, 0, false, nil)
        self:SetTrackerSlot(12, ns:GetSpellIcon(53908), 0, 4, true, nil)

        self.phaseBox.text:SetText("|cffff6633FURY 29%|r")
        self.phaseBox:SetBackdropColor(0.34, 0.10, 0.04, 0.95)
        self.phaseBox:SetBackdropBorderColor(1.00, 0.42, 0.15, 1.0)
        self.phaseBox.flashMode = "PROC"

        self.alertBanner.text:SetText("|cffffffffNO ARMOR â€” CAST MOLTEN ARMOR|r")
        self.alertBanner:SetBackdropColor(0.38, 0.04, 0.04, 0.95)
        self.alertBanner:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
        self.alertBanner.flashMode = "URGENT"
        self.alertBanner:Show()

    elseif spec == "FROSTFIRE" then
        self:SetPrioritySlot(1, ns:GetSpellIcon(11366), "PROC", 0, 0, "PYRO")
        self:SetPrioritySlot(2, ns:GetSpellIcon(44457), "READY", 0, 0, "LB")
        self:SetPrioritySlot(3, ns:GetSpellIcon(44614), nil, 0, 0, "FFB")

        self:SetTrackerSlot(1, ns:GetSpellIcon(44457), 9.4, 0, true, nil)
        self:SetTrackerSlot(2, ns:GetSpellIcon(12654), 3.1, 0, true, nil)
        self:SetTrackerSlot(3, ns:GetSpellIcon(22959), 15.0, 0, true, nil)
        self:SetTrackerSlot(4, nil)
        self:SetTrackerSlot(5, nil)
        self:SetTrackerSlot(6, nil)

        self:SetTrackerSlot(7, ns:GetSpellIcon(48108), 7.5, 0, true, "PROC")
        self:SetTrackerSlot(8, ns:GetSpellIcon(29074), 0, 1, true, "READY")
        self:SetTrackerSlot(9, ns:GetSpellIcon(12472), 14.0, 0, true, "PROC")
        self:SetTrackerSlot(10, ns:GetSpellIcon(11129), 0, 0, true, nil)
        self:SetTrackerSlot(11, ns:GetSpellIcon(54758), 0, 0, true, nil)
        self:SetTrackerSlot(12, ns:GetSpellIcon(53908), 0, 3, true, nil)

        self.phaseBox.text:SetText("|cffff6633FURY 31%|r")
        self.phaseBox:SetBackdropColor(0.34, 0.10, 0.04, 0.95)
        self.phaseBox:SetBackdropBorderColor(1.00, 0.42, 0.15, 1.0)
        self.phaseBox.flashMode = "PROC"

        self.alertBanner.text:SetText("|cffffffffNO ARMOR â€” CAST MOLTEN ARMOR|r")
        self.alertBanner:SetBackdropColor(0.38, 0.04, 0.04, 0.95)
        self.alertBanner:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
        self.alertBanner.flashMode = "URGENT"
        self.alertBanner:Show()

    else -- FROST
        self:SetPrioritySlot(1, ns:GetSpellIcon(44572), "PROC", 0, 0, "DF")
        self:SetPrioritySlot(2, ns:GetSpellIcon(30455), "READY", 0, 0, "IL")
        self:SetPrioritySlot(3, ns:GetSpellIcon(116), nil, 0, 0, "FRB")

        self:SetTrackerSlot(1, ns:GetSpellIcon(12579), 12.4, 5, true, nil)
        self:SetTrackerSlot(2, ns:GetSpellIcon(44572), 0, 0, true, "READY")
        self:SetTrackerSlot(3, nil)
        self:SetTrackerSlot(4, nil)
        self:SetTrackerSlot(5, nil)
        self:SetTrackerSlot(6, nil)

        self:SetTrackerSlot(7, ns:GetSpellIcon(44544), 11.0, 2, true, "PROC")
        self:SetTrackerSlot(8, ns:GetSpellIcon(57761), 9.6, 0, true, "PROC")
        self:SetTrackerSlot(9, ns:GetSpellIcon(12472), 0, 0, true, nil)
        self:SetTrackerSlot(10, ns:GetSpellIcon(11958), 0, 0, true, nil)
        self:SetTrackerSlot(11, ns:GetSpellIcon(54758), 0, 0, true, nil)
        self:SetTrackerSlot(12, ns:GetSpellIcon(53908), 0, 4, true, nil)

        self.phaseBox.text:SetText("|cff55ddffFoF x2 48%|r")
        self.phaseBox:SetBackdropColor(0.05, 0.20, 0.34, 0.95)
        self.phaseBox:SetBackdropBorderColor(0.35, 0.85, 1.00, 1.0)
        self.phaseBox.flashMode = "PROC"

        self.alertBanner.text:SetText("|cffffffffNO PET â€” SUMMON ELEMENTAL|r")
        self.alertBanner:SetBackdropColor(0.38, 0.04, 0.04, 0.95)
        self.alertBanner:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
        self.alertBanner.flashMode = "URGENT"
        self.alertBanner:Show()
    end

    -- Preview TTD badge
    if ns.db.showTTD ~= false then
        self.ttdBox.text:SetText("|cff66ff88TTD 2:14|r")
        self.ttdBox:SetBackdropColor(0.05, 0.14, 0.08, 0.95)
        self.ttdBox:SetBackdropBorderColor(0.30, 0.78, 0.45, 0.95)
        self.ttdBox:Show()
    else
        self.ttdBox:Hide()
    end

    -- Preview Top Target Cast Bar + Defile target-of-target alert
    if ns.db.showTargetCastBar ~= false then
        self.castIcon:SetTexture(ns:GetSpellIcon(72762))
        self.castSpellText:SetText("Defile")
        self.castTimeText:SetText("1.4s")
        self.castBar:SetStatusBarColor(0.75, 0.22, 0.25, 1)
        self.castBarBg:SetBackdropBorderColor(0.65, 0.65, 0.72, 0.95)
        self.castBar:SetValue(0.32)
        self.castTargetBox.text:SetText("|cffffffffÂ» YOU Â«|r")
        self.castTargetBox:SetBackdropColor(0.62, 0.05, 0.05, 0.98)
        self.castTargetBox:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
        self.castTargetBox.flashMode = "URGENT"
        self.castRow:Show()
    else
        self.castTargetBox.flashMode = nil
        self.castTargetBox.glow:Hide()
        self.castRow:Hide()
    end
    self:UpdateDragBarAnchor()
end
