local addonName, ns = ...
if not ns.isMage then return end

local Options = {}
ns.Options = Options

local floor = math.floor
local format = string.format
local cos = math.cos
local sin = math.sin
local rad = math.rad
local deg = math.deg
local atan2 = math.atan2

-- Ordered tracker catalog organized by category for clean 2-level 3.3.5a dropdowns
local TRACKER_CATEGORIES = {
    {
        id = "DEBUFFS",
        label = "Target Debuffs & Stacks",
        items = {
            { key = "LIVING_BOMB",     label = "Living Bomb" },
            { key = "IGNITE",          label = "Ignite" },
            { key = "IMPROVED_SCORCH", label = "Improved Scorch (+5% Crit)" },
            { key = "WINTERS_CHILL",   label = "Winter's Chill" },
            { key = "SLOW",            label = "Slow" },
            { key = "ARCANE_BLAST",    label = "Arcane Blast Stacks" },
        },
    },
    {
        id = "BUFFS",
        label = "Self Buffs & Procs",
        items = {
            { key = "HOT_STREAK",       label = "Hot Streak Proc" },
            { key = "HEATING_UP",       label = "Heating Up (1-Crit Pre-Proc)" },
            { key = "MISSILE_BARRAGE",  label = "Missile Barrage Proc" },
            { key = "CLEARCASTING",     label = "Clearcasting Proc" },
            { key = "FINGERS_OF_FROST", label = "Fingers of Frost" },
            { key = "BRAIN_FREEZE",     label = "Brain Freeze Proc" },
            { key = "MAGE_ARMOR",       label = "Active Armor (Molten/Mage/Ice)" },
            { key = "FOCUS_MAGIC",      label = "Focus Magic" },
            { key = "PET",              label = "Water Elemental Status" },
        },
    },
    {
        id = "COOLDOWNS",
        label = "Cooldowns & Items",
        items = {
            { key = "ARCANE_POWER",     label = "Arcane Power" },
            { key = "PRESENCE_OF_MIND", label = "Presence of Mind" },
            { key = "ICY_VEINS",        label = "Icy Veins" },
            { key = "COMBUSTION",       label = "Combustion" },
            { key = "MIRROR_IMAGE",     label = "Mirror Image" },
            { key = "EVOCATION",        label = "Evocation" },
            { key = "DEEP_FREEZE",      label = "Deep Freeze" },
            { key = "COLD_SNAP",        label = "Cold Snap" },
            { key = "MANA_GEM",         label = "Mana Sapphire (Charges + CD)" },
            { key = "ENG_GLOVES",       label = "Engineering Gloves (Slot 10)" },
            { key = "POTION",           label = "Combat Potion" },
            { key = "TRINKET_1",        label = "Trinket 1 (Top)" },
            { key = "TRINKET_2",        label = "Trinket 2 (Bottom)" },
            { key = "RACIAL",           label = "Racial Cooldown" },
        },
    },
    {
        id = "UTILITY",
        label = "Utility & Defensives",
        items = {
            { key = "ICE_BLOCK",      label = "Ice Block (+ Hypothermia)" },
            { key = "INVISIBILITY",   label = "Invisibility" },
            { key = "BLINK",          label = "Blink" },
            { key = "COUNTERSPELL",   label = "Counterspell" },
            { key = "FROST_NOVA",     label = "Frost Nova" },
            { key = "CONE_OF_COLD",   label = "Cone of Cold" },
            { key = "FIRE_WARD",      label = "Fire Ward" },
            { key = "FROST_WARD",     label = "Frost Ward" },
            { key = "ICE_BARRIER",    label = "Ice Barrier" },
            { key = "DRAGONS_BREATH", label = "Dragon's Breath" },
            { key = "BLAST_WAVE",     label = "Blast Wave" },
            { key = "FIRE_BLAST",     label = "Fire Blast" },
            { key = "ARCANE_BARRAGE", label = "Arcane Barrage" },
        },
    },
}

local TRACKER_LABELS = { NONE = "(Empty / Hidden)" }
for _, cat in ipairs(TRACKER_CATEGORIES) do
    for _, item in ipairs(cat.items) do
        TRACKER_LABELS[item.key] = item.label
    end
end

local VISIBILITY_OPTIONS = {
    { key = "ALWAYS", label = "Always Show" },
    { key = "COMBAT", label = "In Combat Only" },
    { key = "TARGET", label = "Combat or Hostile Target" },
}

local POTION_OPTIONS = {
    { key = "SPEED",      label = "Potion of Speed" },
    { key = "WILD_MAGIC", label = "Potion of Wild Magic" },
}

local SPEC_TABS = {
    { id = "GENERAL",   label = "General" },
    { id = "ARCANE",    label = "Arcane" },
    { id = "FIRE",      label = "Fire (TTW)" },
    { id = "FROSTFIRE", label = "Frostfire" },
    { id = "FROST",     label = "Frost" },
}

local function GetOptionLabel(list, key)
    for _, opt in ipairs(list) do
        if opt.key == key then
            return opt.label
        end
    end
    return tostring(key or "")
end

local function ApplyLiveRefresh()
    if ns.UI then
        ns.UI:UpdateManaTick()
        ns.UI:UpdateMana()
        if ns.testMode then
            ns.UI:SetTestMode(true)
        else
            ns.UI:UpdatePhaseBadge()
            ns.UI:UpdateTTD()
            ns.UI:UpdateAlertBanner()
            ns.UI:UpdateTargetCastBar()
            ns.UI:UpdateVisibility()
        end
    end
    if not ns.testMode then
        if ns.Trackers and ns.Trackers.Update then
            ns.Trackers:Update()
        end
        if ns.Rotation and ns.Rotation.Update then
            ns.Rotation:Update()
        end
    end
end

-- === MINIMAP BUTTON (Frostfire Bolt Icon, Saved Position) ===

local MINIMAP_RADIUS = 80

function Options:UpdateMinimapPosition()
    if not self.minimapBtn then return end
    local angle = (ns.db and ns.db.minimap and ns.db.minimap.angle) or 225
    local a = rad(angle)
    local x = cos(a) * MINIMAP_RADIUS
    local y = sin(a) * MINIMAP_RADIUS
    self.minimapBtn:ClearAllPoints()
    self.minimapBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function Options:UpdateMinimapVisibility()
    if not self.minimapBtn then return end
    if ns.db and ns.db.minimap and ns.db.minimap.hide then
        self.minimapBtn:Hide()
    else
        self.minimapBtn:Show()
    end
end

function Options:CreateMinimapButton()
    if self.minimapBtn then return end

    local btn = CreateFrame("Button", "CLC_MAGE_MinimapButton", Minimap)
    btn:SetWidth(31)
    btn:SetHeight(31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetMovable(true)
    btn:EnableMouse(true)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetWidth(20)
    bg:SetHeight(20)
    bg:SetPoint("CENTER", btn, "CENTER", 0, 0)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    local mageIcon = (ns.GetSpellIcon and ns:GetSpellIcon(44614)) or "Interface\\Icons\\Ability_Mage_FrostFireBolt"
    icon:SetTexture(mageIcon)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    icon:SetWidth(18)
    icon:SetHeight(18)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 1)
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetWidth(53)
    border:SetHeight(53)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)

    btn:SetScript("OnMouseDown", function(self)
        self.icon:SetPoint("CENTER", self, "CENTER", 1, 0)
    end)

    btn:SetScript("OnMouseUp", function(self)
        self.icon:SetPoint("CENTER", self, "CENTER", 0, 1)
    end)

    btn:SetScript("OnDragStart", function(self)
        self.isDragging = true
        self:LockHighlight()
        self:SetScript("OnUpdate", function()
            local mx, my = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            mx = mx / scale
            my = my / scale
            local cx, cy = Minimap:GetCenter()
            local angle = deg(atan2(my - cy, mx - cx))
            if angle < 0 then angle = angle + 360 end
            ns.db.minimap.angle = floor(angle + 0.5)
            Options:UpdateMinimapPosition()
        end)
    end)

    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
        self.isDragging = false
        self.icon:SetPoint("CENTER", self, "CENTER", 0, 1)
    end)

    btn:SetScript("OnClick", function(self, button)
        if self.isDragging then return end
        if button == "LeftButton" then
            Options:Toggle()
        elseif button == "RightButton" then
            ns.db.locked = not ns.db.locked
            if ns.UI then ns.UI:SetLocked(ns.db.locked) end
            Options:RefreshActiveTab()
            ns:Print(ns.db.locked and "Frame locked (click-through enabled)." or "Frame unlocked. Drag anywhere on the bar to move it.")
        end
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff69ccf0CLC Mage|r |cff888888v" .. (ns.version or "") .. "|r")
        GameTooltip:AddLine("Active Spec: |cffffffff" .. tostring(ns.spec or "MAGE") .. "|r", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Scorch Mode: " .. ((ns.db and ns.db.scorchMode) and "|cff00ff00ON|r" or "|cffaaaaaaOFF|r"), 0.85, 0.85, 0.85)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cffffff00Left-Click:|r Open / close configuration", 1, 1, 1)
        GameTooltip:AddLine("|cffffff00Right-Click:|r Lock / unlock HUD frame", 1, 1, 1)
        GameTooltip:AddLine("|cffffff00Drag:|r Move minimap button", 1, 1, 1)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    self.minimapBtn = btn
    self:UpdateMinimapPosition()
    self:UpdateMinimapVisibility()
end

-- === WIDGET HELPERS (3.3.5a Native) ===

local function CreateSectionHeader(parent, text, x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetText("|cff69ccf0" .. text .. "|r")
    return fs
end

local function CreateCheckbox(parent, name, label, tooltip, x, y, getter, setter)
    local cb = CreateFrame("CheckButton", name, parent, "InterfaceOptionsCheckButtonTemplate")
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local textObj = _G[name .. "Text"]
    if textObj then
        textObj:SetText(label)
        textObj:SetFontObject("GameFontHighlightSmall")
    end
    cb:SetScript("OnClick", function(self)
        local checked = self:GetChecked() and true or false
        setter(checked)
        ApplyLiveRefresh()
    end)
    if tooltip then
        cb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label, 1, 1, 1)
            GameTooltip:AddLine(tooltip, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    cb.Refresh = function(self)
        self:SetChecked(getter() and true or false)
    end
    return cb
end

local function CreateSlider(parent, name, label, minVal, maxVal, step, width, x, y, suffix, getter, setter)
    local slider = CreateFrame("Slider", name, parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    slider:SetWidth(width)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)

    local textObj = _G[name .. "Text"]
    local lowObj  = _G[name .. "Low"]
    local highObj = _G[name .. "High"]

    if lowObj then lowObj:SetText(tostring(minVal) .. (suffix or "")) end
    if highObj then highObj:SetText(tostring(maxVal) .. (suffix or "")) end

    local function UpdateTitle(val)
        if not textObj then return end
        if step < 1 then
            textObj:SetText(format("%s: |cffffffff%.2f%s|r", label, val, suffix or ""))
        else
            textObj:SetText(format("%s: |cffffffff%d%s|r", label, floor(val + 0.5), suffix or ""))
        end
    end

    slider:SetScript("OnValueChanged", function(self, value)
        if self.isRefreshing then return end
        local rounded
        if step < 1 then
            rounded = floor((value / step) + 0.5) * step
            rounded = floor(rounded * 100 + 0.5) / 100
        else
            rounded = floor(value + 0.5)
        end
        UpdateTitle(rounded)
        setter(rounded)
        ApplyLiveRefresh()
    end)

    slider.Refresh = function(self)
        self.isRefreshing = true
        local v = getter()
        if v < minVal then v = minVal end
        if v > maxVal then v = maxVal end
        self:SetValue(v)
        UpdateTitle(v)
        self.isRefreshing = false
    end

    return slider
end

local function CreateSimpleDropdown(parent, name, labelText, optionList, width, x, y, getter, setter)
    local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    lbl:SetText(labelText)

    local dd = CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
    dd:SetPoint("TOPLEFT", parent, "TOPLEFT", x - 16, y - 14)
    UIDropDownMenu_SetWidth(dd, width)
    UIDropDownMenu_JustifyText(dd, "LEFT")

    UIDropDownMenu_Initialize(dd, function(self, level)
        local current = getter()
        for _, opt in ipairs(optionList) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = opt.label
            info.value = opt.key
            info.checked = (opt.key == current)
            info.func = function()
                setter(opt.key)
                UIDropDownMenu_SetText(dd, opt.label)
                ApplyLiveRefresh()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)

    dd.Refresh = function(self)
        UIDropDownMenu_SetText(self, GetOptionLabel(optionList, getter()))
    end

    return dd
end

local function CreateTrackerDropdown(parent, name, slotIndex, specKey, x, y)
    local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 6)
    lbl:SetWidth(46)
    lbl:SetJustifyH("LEFT")
    lbl:SetText(format("Slot %d:", slotIndex))

    local dd = CreateFrame("Frame", name, parent, "UIDropDownMenuTemplate")
    dd:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 36, y)
    UIDropDownMenu_SetWidth(dd, 172)
    UIDropDownMenu_JustifyText(dd, "LEFT")

    UIDropDownMenu_Initialize(dd, function(self, level)
        local current = ns.db.trackers[specKey][slotIndex] or "NONE"

        if level == 1 then
            local noneInfo = UIDropDownMenu_CreateInfo()
            noneInfo.text = TRACKER_LABELS.NONE
            noneInfo.value = "NONE"
            noneInfo.checked = (current == "NONE")
            noneInfo.func = function()
                ns.db.trackers[specKey][slotIndex] = "NONE"
                UIDropDownMenu_SetText(dd, TRACKER_LABELS.NONE)
                CloseDropDownMenus()
                ApplyLiveRefresh()
            end
            UIDropDownMenu_AddButton(noneInfo, 1)

            for _, cat in ipairs(TRACKER_CATEGORIES) do
                local catInfo = UIDropDownMenu_CreateInfo()
                catInfo.text = cat.label
                catInfo.value = cat.id
                catInfo.hasArrow = true
                catInfo.notCheckable = true
                UIDropDownMenu_AddButton(catInfo, 1)
            end

        elseif level == 2 then
            local catId = UIDROPDOWNMENU_MENU_VALUE
            for _, cat in ipairs(TRACKER_CATEGORIES) do
                if cat.id == catId then
                    for _, item in ipairs(cat.items) do
                        local itemInfo = UIDropDownMenu_CreateInfo()
                        itemInfo.text = item.label
                        itemInfo.value = item.key
                        itemInfo.checked = (current == item.key)
                        itemInfo.func = function()
                            ns.db.trackers[specKey][slotIndex] = item.key
                            UIDropDownMenu_SetText(dd, item.label)
                            CloseDropDownMenus()
                            ApplyLiveRefresh()
                        end
                        UIDropDownMenu_AddButton(itemInfo, 2)
                    end
                    break
                end
            end
        end
    end)

    dd.Refresh = function(self)
        local key = ns.db.trackers[specKey][slotIndex] or "NONE"
        UIDropDownMenu_SetText(self, TRACKER_LABELS[key] or key)
    end

    return dd
end

-- === TAB BUILDERS ===

function Options:BuildGeneralTab(pane)
    local controls = {}

    -- Left Column: Frame & Display
    CreateSectionHeader(pane, "Frame & Display", 14, -10)

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_MAGE_Opt_Lock", "Lock Frame (Click-Through)",
        "Prevent accidental dragging and make the HUD click-through.",
        12, -30,
        function() return ns.db.locked end,
        function(v)
            ns.db.locked = v
            if ns.UI then ns.UI:SetLocked(v) end
        end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_MAGE_Opt_Minimap", "Show Minimap Button",
        "Display the Frostfire minimap button (Left-click for Config, Right-click to Lock/Unlock, Drag to move).",
        12, -56,
        function() return not (ns.db.minimap and ns.db.minimap.hide) end,
        function(v)
            ns.db.minimap.hide = not v
            Options:UpdateMinimapVisibility()
        end
    )

    controls[#controls + 1] = CreateSimpleDropdown(
        pane, "CLC_MAGE_Opt_Visibility", "Visibility Rule:",
        VISIBILITY_OPTIONS, 200, 14, -88,
        function() return ns.db.visibility or "ALWAYS" end,
        function(v) ns.db.visibility = v end
    )

    controls[#controls + 1] = CreateSlider(
        pane, "CLC_MAGE_Opt_Scale", "Frame Scale",
        0.5, 2.0, 0.05, 220, 16, -152, "x",
        function() return ns.db.scale or 1.0 end,
        function(v)
            ns.db.scale = v
            if ns.UI then ns.UI:ApplyScale() end
        end
    )

    controls[#controls + 1] = CreateSimpleDropdown(
        pane, "CLC_MAGE_Opt_Potion", "Tracked Combat Potion:",
        POTION_OPTIONS, 200, 14, -196,
        function() return ns.db.potionChoice or "SPEED" end,
        function(v) ns.db.potionChoice = v end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_MAGE_Opt_TargetCastBar", "Show Target Cast Bar & Cast Target",
        "Display an auto-hiding cast bar above the HUD with the boss's current target beside it (flashes red if targeting you).",
        12, -252,
        function() return ns.db.showTargetCastBar ~= false end,
        function(v) ns.db.showTargetCastBar = v end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_MAGE_Opt_ShowTTD", "Show Time-To-Die (TTD) Badge",
        "Display a Heroism/Bloodlust-adjusted Time-To-Die readout beneath the Phase badge once the estimate is certain.",
        12, -278,
        function() return ns.db.showTTD ~= false end,
        function(v) ns.db.showTTD = v end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_MAGE_Opt_ArmorAlert", "Show Missing Armor Alert Banner",
        "Display a warning banner under the Mana Bar whenever Molten, Mage, or Ice Armor is not active.",
        12, -304,
        function() return ns.db.showArmorAlert ~= false end,
        function(v) ns.db.showArmorAlert = v end
    )

    -- Right Column: Core Rotation & AoE
    CreateSectionHeader(pane, "Core Rotation & AoE", 290, -10)

    controls[#controls + 1] = CreateSlider(
        pane, "CLC_MAGE_Opt_ManaFloor", "Mana Floor / Conserve Tick",
        5, 80, 1, 232, 292, -44, "%",
        function() return ns.db.manaThreshold or 35 end,
        function(v) ns.db.manaThreshold = v end
    )

    controls[#controls + 1] = CreateSlider(
        pane, "CLC_MAGE_Opt_LBMinTTD", "Living Bomb Min TTD (Known)",
        0, 20, 1, 232, 292, -98, "s",
        function() return ns.db.livingBombMinTTD or 12 end,
        function(v) ns.db.livingBombMinTTD = v end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_MAGE_Opt_ScorchMode", "Enable Scorch Mode (Fire / FFB)",
        "OFF by default. Turn on only if you are assigned to maintain Improved Scorch (+5% spell crit) on bosses/encounter adds. Can also be toggled with /clcmage scorch.",
        288, -134,
        function() return ns.db.scorchMode == true end,
        function(v) ns.db.scorchMode = v end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_MAGE_Opt_RespectLockCrit", "Respect Warlock Shadow Mastery",
        "When Scorch Mode is active, skip Scorch prompts if a Warlock's Shadow Mastery (or Frost Mage Winter's Chill) already covers +5% spell crit.",
        288, -160,
        function() return ns.db.respectWarlockCrit ~= false end,
        function(v) ns.db.respectWarlockCrit = v end
    )

    controls[#controls + 1] = CreateCheckbox(
        pane, "CLC_MAGE_Opt_AEAllSpecs", "Arcane Explosion AoE (All Specs)",
        "Arcane always enters AoE Mode on Arcane Explosion. Enable this to also trigger AoE Mode on Arcane Explosion in Fire, Frostfire, and Frost.",
        288, -186,
        function() return ns.db.arcaneExplosionAoEAllSpecs == true end,
        function(v) ns.db.arcaneExplosionAoEAllSpecs = v end
    )

    -- Quick Reference Card
    local noteBox = CreateFrame("Frame", nil, pane)
    noteBox:SetPoint("TOPLEFT", pane, "TOPLEFT", 290, -220)
    noteBox:SetWidth(244)
    noteBox:SetHeight(148)
    noteBox:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 10,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    noteBox:SetBackdropColor(0.05, 0.08, 0.13, 0.88)
    noteBox:SetBackdropBorderColor(0.32, 0.62, 0.85, 0.85)

    local noteText = noteBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    noteText:SetPoint("TOPLEFT", noteBox, "TOPLEFT", 10, -10)
    noteText:SetPoint("BOTTOMRIGHT", noteBox, "BOTTOMRIGHT", -10, 10)
    noteText:SetJustifyH("LEFT")
    noteText:SetJustifyV("TOP")
    noteText:SetText(
        "|cff69ccf04-Spec Detection & AoE Mode:|r\n" ..
        "Detects Arcane, TTW Fire, Frostfire (Icy Veins), and Frost. Blizzard & Flamestrike (plus Arcane Explosion in Arcane) enter AoE Mode.\n\n" ..
        "|cff69ccf0Situational CDs & Living Bomb:|r\n" ..
        "Mirror Image, Combustion, Icy Veins, Evocation, Mana Sapphire (with charges), and Eng. Gloves stay tracker-only. Unknown TTD allows Living Bomb."
    )

    pane.controls = controls
end

function Options:BuildSpecTab(pane, specKey, specTitle)
    local controls = {}

    -- Top Rotation Settings Row
    CreateSectionHeader(pane, specTitle .. " Rotation Settings", 14, -10)

    if specKey == "ARCANE" then
        controls[#controls + 1] = CreateSlider(
            pane, "CLC_MAGE_Opt_ArcConserveStacks", "Conserve AB Cap",
            2, 4, 1, 155, 16, -48, " stacks",
            function() return ns.db.arcaneConserveStacks or 4 end,
            function(v) ns.db.arcaneConserveStacks = v end
        )
        controls[#controls + 1] = CreateSlider(
            pane, "CLC_MAGE_Opt_ArcBurnTTD", "Final Boss Burn TTD",
            15, 90, 5, 155, 196, -48, "s",
            function() return ns.db.arcaneBurnTTD or 45 end,
            function(v) ns.db.arcaneBurnTTD = v end
        )
        controls[#controls + 1] = CreateSlider(
            pane, "CLC_MAGE_Opt_ManaGemCut", "Mana Sapphire Glow",
            30, 95, 5, 155, 376, -48, "%",
            function() return ns.db.manaGemThreshold or 75 end,
            function(v) ns.db.manaGemThreshold = v end
        )

    elseif specKey == "FIRE" or specKey == "FROSTFIRE" then
        controls[#controls + 1] = CreateCheckbox(
            pane, "CLC_MAGE_Opt_ScorchMode_" .. specKey, "Enable Scorch Mode",
            "OFF by default. Enable to weave Scorch on bosses/encounter adds when +5% crit is missing or expiring.",
            12, -32,
            function() return ns.db.scorchMode == true end,
            function(v) ns.db.scorchMode = v end
        )
        controls[#controls + 1] = CreateCheckbox(
            pane, "CLC_MAGE_Opt_RespectLock_" .. specKey, "Respect Warlock Crit",
            "Skip Scorch prompts in Scorch Mode when Shadow Mastery or Winter's Chill already covers +5% spell crit.",
            12, -58,
            function() return ns.db.respectWarlockCrit ~= false end,
            function(v) ns.db.respectWarlockCrit = v end
        )
        controls[#controls + 1] = CreateSlider(
            pane, "CLC_MAGE_Opt_ScorchRef_" .. specKey, "Scorch Refresh",
            1, 20, 1, 120, 272, -48, "s",
            function() return ns.db.scorchRefresh or 5 end,
            function(v) ns.db.scorchRefresh = v end
        )
        controls[#controls + 1] = CreateSlider(
            pane, "CLC_MAGE_Opt_LBMin_" .. specKey, "LB Min TTD",
            0, 20, 1, 120, 412, -48, "s",
            function() return ns.db.livingBombMinTTD or 12 end,
            function(v) ns.db.livingBombMinTTD = v end
        )

    else -- FROST
        controls[#controls + 1] = CreateCheckbox(
            pane, "CLC_MAGE_Opt_FrostPet", "Alert & Suggest Summon Water Elemental (when off CD)",
            "Show the NO PET alert banner and prioritize Summon Water Elemental whenever the Elemental is missing and off cooldown.",
            12, -32,
            function() return ns.db.frostTrackPetAlert ~= false end,
            function(v) ns.db.frostTrackPetAlert = v end
        )
        local info = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        info:SetPoint("TOPLEFT", pane, "TOPLEFT", 16, -64)
        info:SetWidth(515)
        info:SetJustifyH("LEFT")
        info:SetText("|cffaaaaaaPrioritizes Deep Freeze on Fingers of Frost, Brain Freeze procs, and last-charge FoF Shatter weaves (Frostbolt -> Ice Lance / BF FFB).|r")
    end

    -- Subtle divider between Rotation Settings and 12-Slot Tracker Grid
    local sep = pane:CreateTexture(nil, "ARTWORK")
    sep:SetTexture(0.32, 0.62, 0.85, 0.45)
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", pane, "TOPLEFT", 12, -98)
    sep:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -12, -98)

    -- 12 Configurable Tracker Slots (Left 1-6 | Right 7-12)
    CreateSectionHeader(pane, "Left Grid â€” Slots 1â€“6 (Debuffs & Stacks)", 14, -106)
    CreateSectionHeader(pane, "Right Grid â€” Slots 7â€“12 (Procs & CDs)", 286, -106)

    for i = 1, 6 do
        local rowY = -126 - ((i - 1) * 34)
        controls[#controls + 1] = CreateTrackerDropdown(
            pane, "CLC_MAGE_Opt_" .. specKey .. "_Slot" .. i, i, specKey, 14, rowY
        )
    end

    for i = 7, 12 do
        local rowY = -126 - ((i - 7) * 34)
        controls[#controls + 1] = CreateTrackerDropdown(
            pane, "CLC_MAGE_Opt_" .. specKey .. "_Slot" .. i, i, specKey, 286, rowY
        )
    end

    -- Per-Spec Reset Button
    local resetBtn = CreateFrame("Button", nil, pane, "UIPanelButtonTemplate")
    resetBtn:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -12, 10)
    resetBtn:SetWidth(215)
    resetBtn:SetHeight(22)
    resetBtn:SetText("Reset " .. specTitle .. " Slots to Default")
    resetBtn:SetScript("OnClick", function()
        local def = ns.defaults.trackers[specKey]
        if def then
            for i = 1, 12 do
                ns.db.trackers[specKey][i] = def[i]
            end
        end
        Options:RefreshActiveTab()
        ApplyLiveRefresh()
        ns:Print(specTitle .. " tracker slots reset to default.")
    end)

    pane.controls = controls
end

-- === MAIN CONFIG FRAME ===

function Options:SelectTab(tabId)
    self.activeTab = tabId
    CloseDropDownMenus()

    for id, pane in pairs(self.panes) do
        if id == tabId then
            pane:Show()
        else
            pane:Hide()
        end
    end

    for id, btn in pairs(self.tabButtons) do
        if id == tabId then
            btn:SetBackdropColor(0.12, 0.28, 0.44, 1.0)
            btn:SetBackdropBorderColor(0.45, 0.82, 1.00, 1.0)
            btn.label:SetTextColor(1, 0.92, 0.45, 1)
        else
            btn:SetBackdropColor(0.06, 0.09, 0.14, 0.92)
            btn:SetBackdropBorderColor(0.28, 0.48, 0.68, 0.85)
            btn.label:SetTextColor(0.85, 0.90, 0.96, 1)
        end
    end

    self:RefreshActiveTab()
end

function Options:RefreshActiveTab()
    if not self.frame then return end

    if self.specBadge then
        local pts = ns.talentPoints or { 0, 0, 0 }
        self.specBadge:SetText(format("Active Spec: |cff69ccf0%s|r (%d/%d/%d)",
            tostring(ns.spec or "FIRE"), pts[1] or 0, pts[2] or 0, pts[3] or 0))
    end

    if self.testBtn then
        self.testBtn:SetText(ns.testMode and "Test Mode: ON" or "Test Mode: OFF")
    end

    local pane = self.panes[self.activeTab]
    if pane and pane.controls then
        for _, ctrl in ipairs(pane.controls) do
            if ctrl.Refresh then
                ctrl:Refresh()
            end
        end
    end
end

function Options:BuildWindow()
    if self.frame then return end

    local f = CreateFrame("Frame", "CLC_MAGE_OptionsFrame", UIParent)
    f:SetWidth(590)
    f:SetHeight(520)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 16, edgeSize = 24,
        insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
    f:SetBackdropColor(0.04, 0.06, 0.10, 0.96)
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetScript("OnShow", function()
        Options:RefreshActiveTab()
    end)
    f:SetScript("OnHide", function()
        CloseDropDownMenus()
    end)
    f:Hide()

    -- Allow pressing Escape to close
    tinsert(UISpecialFrames, "CLC_MAGE_OptionsFrame")
    self.frame = f

    -- Title & Version (from .toc)
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -16)
    title:SetText("|cff69ccf0CLC Mage|r |cff888888v" .. (ns.version or "") .. "|r")

    local specBadge = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    specBadge:SetPoint("TOPRIGHT", f, "TOPRIGHT", -42, -20)
    self.specBadge = specBadge

    local closeX = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeX:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)

    -- 5 Navigation Tabs (General, Arcane, Fire (TTW), Frostfire, Frost)
    self.tabButtons = {}
    self.panes = {}

    local tabWidth = 106
    local tabGap = 6
    local tabStartX = 18

    for idx, tab in ipairs(SPEC_TABS) do
        local btn = CreateFrame("Button", "CLC_MAGE_OptTab_" .. tab.id, f)
        btn:SetWidth(tabWidth)
        btn:SetHeight(24)
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", tabStartX + (idx - 1) * (tabWidth + tabGap), -44)
        btn:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 10,
            insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl:SetPoint("CENTER", btn, "CENTER", 0, 0)
        lbl:SetText(tab.label)
        btn.label = lbl
        btn:SetScript("OnClick", function()
            Options:SelectTab(tab.id)
        end)
        self.tabButtons[tab.id] = btn

        -- Corresponding content pane
        local pane = CreateFrame("Frame", "CLC_MAGE_OptPane_" .. tab.id, f)
        pane:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -72)
        pane:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 44)
        pane:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        pane:SetBackdropColor(0.03, 0.05, 0.08, 0.90)
        pane:SetBackdropBorderColor(0.28, 0.52, 0.74, 0.9)
        pane:Hide()
        self.panes[tab.id] = pane
    end

    self:BuildGeneralTab(self.panes.GENERAL)
    self:BuildSpecTab(self.panes.ARCANE,    "ARCANE",    "Arcane")
    self:BuildSpecTab(self.panes.FIRE,      "FIRE",      "Fire (TTW)")
    self:BuildSpecTab(self.panes.FROSTFIRE, "FROSTFIRE", "Frostfire")
    self:BuildSpecTab(self.panes.FROST,     "FROST",     "Frost")

    -- Footer Controls
    local testBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    testBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 14)
    testBtn:SetWidth(128)
    testBtn:SetHeight(22)
    testBtn:SetText("Test Mode: OFF")
    testBtn:SetScript("OnClick", function()
        ns.testMode = not ns.testMode
        if ns.UI then ns.UI:SetTestMode(ns.testMode) end
        Options:RefreshActiveTab()
    end)
    self.testBtn = testBtn

    local resetPosBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    resetPosBtn:SetPoint("LEFT", testBtn, "RIGHT", 8, 0)
    resetPosBtn:SetWidth(156)
    resetPosBtn:SetHeight(22)
    resetPosBtn:SetText("Reset Position & Scale")
    resetPosBtn:SetScript("OnClick", function()
        ns.db.scale = 1.0
        ns.db.position = { point = "CENTER", relPoint = "CENTER", x = 0, y = -160 }
        if ns.UI then
            ns.UI:ApplyScale()
            ns.UI:ResetPosition()
        end
        Options:RefreshActiveTab()
        ns:Print("Position and scale reset to default.")
    end)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 14)
    closeBtn:SetWidth(90)
    closeBtn:SetHeight(22)
    closeBtn:SetText("Close")
    closeBtn:SetScript("OnClick", function()
        f:Hide()
    end)

    self:SelectTab("GENERAL")
end

-- Lightweight Blizzard Interface Options launcher (Esc -> Interface -> AddOns -> CLC Mage)
function Options:RegisterBlizzardPanel()
    if self.blizzPanel then return end

    local panel = CreateFrame("Frame", "CLC_MAGE_BlizzOptionsPanel", UIParent)
    panel.name = "CLC Mage"

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("|cff69ccf0CLC Mage|r  |cff888888v" .. (ns.version or "") .. "|r")

    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    sub:SetWidth(540)
    sub:SetJustifyH("LEFT")
    sub:SetText("Predictive spell-weaving priority queue and 12-slot per-spec tracker for Arcane, Fire (TTW), Frostfire, and Frost Mages.\n\nUse the button below, click the Frostfire minimap button, or type /clcmage config to open the movable configuration window.")

    local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openBtn:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -18)
    openBtn:SetWidth(210)
    openBtn:SetHeight(26)
    openBtn:SetText("Open CLC Mage Config")
    openBtn:SetScript("OnClick", function()
        HideUIPanel(InterfaceOptionsFrame)
        Options:Show()
    end)

    local testBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    testBtn:SetPoint("LEFT", openBtn, "RIGHT", 12, 0)
    testBtn:SetWidth(150)
    testBtn:SetHeight(26)
    testBtn:SetText("Toggle Test Mode")
    testBtn:SetScript("OnClick", function()
        ns.testMode = not ns.testMode
        if ns.UI then ns.UI:SetTestMode(ns.testMode) end
        Options:RefreshActiveTab()
    end)

    InterfaceOptions_AddCategory(panel)
    self.blizzPanel = panel
end

function Options:Show(tabId)
    if not self.frame then
        self:BuildWindow()
    end
    if tabId and self.panes[tabId] then
        self:SelectTab(tabId)
    else
        self:RefreshActiveTab()
    end
    self.frame:Show()
end

function Options:Toggle()
    if not self.frame then
        self:BuildWindow()
    end
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self:Show()
    end
end

-- Initialize Blizzard Interface Options entry & Minimap button once SavedVariables are ready
local initFrame = CreateFrame("Frame", "CLC_MAGE_OptionsInit")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    Options:RegisterBlizzardPanel()
    Options:CreateMinimapButton()
end)
