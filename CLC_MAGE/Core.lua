local addonName, ns = ...
CLC_MAGE = ns

local _, playerClass = UnitClass("player")
ns.isMage = (playerClass == "MAGE")
ns.addonName = addonName
ns.longName = "CLC Mage"
ns.version = GetAddOnMetadata(addonName, "Version") or ""
ns.spec = "FIRE"
ns.specSource = "INIT"
ns.inCombat = false
ns.testMode = false

-- Localized talent names used for 4-spec disambiguation (TTW Fire vs. Frostfire Bolt)
local ICY_VEINS_NAME = GetSpellInfo(12472) or "Icy Veins"
local TORMENT_WEAK_NAME = GetSpellInfo(29447) or "Torment the Weak"

-- 3.3.5a safe icon helper using GetSpellInfo (avoids GetSpellTexture spellID quirks)
function ns:GetSpellIcon(spellID)
    if not spellID then
        return "Interface\\Icons\\INV_Misc_QuestionMark"
    end
    local _, _, icon = GetSpellInfo(spellID)
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- In 3.3.5a, GetSpellInfo(spellName) returns non-nil only if the spell is in the player's spellbook
local function PlayerKnowsSpell(spellID)
    local name = GetSpellInfo(spellID)
    if not name or name == "" then
        return false
    end
    return (GetSpellInfo(name) ~= nil)
end

-- Helper: query a specific talent rank by localized name within a tab
local function GetTalentRankByName(tabIndex, talentName, activeGroup)
    if not talentName or talentName == "" then return 0 end
    local num = (GetNumTalents and GetNumTalents(tabIndex)) or 0
    for i = 1, num do
        local name, _, _, _, rank = GetTalentInfo(tabIndex, i, false, false, activeGroup)
        if name == talentName then
            return tonumber(rank) or 0
        end
    end
    return 0
end

-- Default SavedVariables schema
ns.defaults = {
    locked = false,
    scale = 1.0,
    visibility = "ALWAYS", -- "ALWAYS", "COMBAT", "TARGET"
    showTargetCastBar = true, -- Auto-hiding top target cast bar + target-of-target pill
    showTTD = true, -- Docked Time-To-Die badge below Phase badge (only shown when certain)
    showArmorAlert = true, -- Bottom-left banner when Molten/Mage/Ice Armor is missing
    position = {
        point = "CENTER",
        relPoint = "CENTER",
        x = 0,
        y = -160,
    },
    minimap = {
        hide = false,
        angle = 225,
    },

    -- Shared Rotation & Mana Settings
    manaThreshold = 35, -- % mana tick mark on Mana Bar (Arcane conserve floor / general mana marker)
    livingBombMinTTD = 12, -- Skip Living Bomb when known target TTD is below this (seconds); unknown TTD allows LB
    potionChoice = "SPEED", -- "SPEED" or "WILD_MAGIC"

    -- Scorch Mode (OFF by default: raid +5% spell crit is normally handled by a Warlock)
    scorchMode = false, -- Explicit toggle to include Scorch in Fire/FFB priority queue
    scorchRefresh = 5, -- Seconds remaining before Scorch prompt when Scorch Mode is enabled
    respectWarlockCrit = true, -- Skip Scorch prompt if Shadow Mastery / Winter's Chill already covers +5% crit

    -- AoE Mode Settings (Blizzard & Flamestrike always trigger; Arcane Explosion automatic for Arcane)
    arcaneExplosionAoEAllSpecs = false, -- Optional: also trigger AoE Mode on Arcane Explosion in Fire/FFB/Frost

    -- Arcane Settings
    arcaneConserveStacks = 4, -- AB stacks (3 or 4) before clearing with Missiles/Barrage during Conserve
    arcaneBurnTTD = 45, -- Enter final Burn phase when boss TTD <= this (seconds)
    manaGemThreshold = 75, -- % mana where Mana Sapphire tracker glows READY in combat

    -- Frost Settings
    frostTrackPetAlert = true, -- Show NO PET banner & summon priority when Water Elemental is off CD

    -- 12 configurable tracker slots per spec (Slots 1-6 Left / Slots 7-12 Right)
    trackers = {
        ARCANE = {
            "ARCANE_BLAST", "IMPROVED_SCORCH", "SLOW", "NONE", "NONE", "NONE",
            "MISSILE_BARRAGE", "ARCANE_POWER", "ICY_VEINS", "EVOCATION", "MANA_GEM", "ENG_GLOVES",
        },
        FIRE = {
            "LIVING_BOMB", "IGNITE", "IMPROVED_SCORCH", "NONE", "NONE", "NONE",
            "HOT_STREAK", "HEATING_UP", "COMBUSTION", "MIRROR_IMAGE", "ENG_GLOVES", "POTION",
        },
        FROSTFIRE = {
            "LIVING_BOMB", "IGNITE", "IMPROVED_SCORCH", "NONE", "NONE", "NONE",
            "HOT_STREAK", "HEATING_UP", "ICY_VEINS", "COMBUSTION", "ENG_GLOVES", "POTION",
        },
        FROST = {
            "WINTERS_CHILL", "DEEP_FREEZE", "NONE", "NONE", "NONE", "NONE",
            "FINGERS_OF_FROST", "BRAIN_FREEZE", "ICY_VEINS", "COLD_SNAP", "ENG_GLOVES", "POTION",
        },
    },
}

local function MergeDefaults(target, defaults)
    if type(target) ~= "table" then
        target = {}
    end
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            target[k] = MergeDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
    return target
end

-- Always output to General chat tab (ChatFrame1) with fallback to DEFAULT_CHAT_FRAME
function ns:Print(msg)
    local chat = ChatFrame1 or DEFAULT_CHAT_FRAME
    if chat and chat.AddMessage then
        chat:AddMessage("|cff69ccf0[CLC Mage]|r " .. tostring(msg))
    end
end

function ns:AnnounceLoaded()
    local specName = ns.spec or "MAGE"
    local scorchStr = (ns.db and ns.db.scorchMode) and "|cff00ff00ON|r" or "|cffaaaaaaOFF|r"
    ns:Print("v" .. ns.version .. " loaded (Spec: |cffffffff" .. specName .. "|r | Scorch Mode: " .. scorchStr .. ").")
    ns:Print("  |cffffff00Minimap Button:|r Left-click opens Config | Right-click locks/unlocks HUD | Drag to move.")
    ns:Print("  |cffffff00Commands (/clcmage or /clcm):|r |cffffffffconfig|r (GUI), |cffffffffscorch|r (toggle Scorch Mode), |cfffffffftest|r (preview), |cfffffffflock|r/|cffffffffunlock|r, |cffffffffscale|r <0.5-2.0>, |cffffffffvis|r <always|combat|target>, |cffffffffminimap|r, |cffffffffspec|r, |cffffffffreset|r.")
end

function ns:InitDB()
    CLC_MAGEDB = MergeDefaults(CLC_MAGEDB, ns.defaults)
    ns.db = CLC_MAGEDB
end

-- Auto-detect active Mage spec (ARCANE / FIRE / FROSTFIRE / FROST) via Dual Spec talents + spellbook failsafe
function ns:DetectSpec(silent)
    local activeGroup = (GetActiveTalentGroup and GetActiveTalentGroup(false, false)) or 1
    local _, _, arcPts = GetTalentTabInfo(1, false, false, activeGroup)
    local _, _, firePts = GetTalentTabInfo(2, false, false, activeGroup)
    local _, _, frostPts = GetTalentTabInfo(3, false, false, activeGroup)

    arcPts = tonumber(arcPts) or 0
    firePts = tonumber(firePts) or 0
    frostPts = tonumber(frostPts) or 0

    local totalPts = arcPts + firePts + frostPts
    local detected = ns.spec or "FIRE"
    local source = "TALENTS"

    if totalPts > 0 then
        if arcPts >= firePts and arcPts >= frostPts then
            detected = "ARCANE"
        elseif frostPts >= arcPts and frostPts >= firePts then
            detected = "FROST"
        else
            -- Primary Fire tree: distinguish TTW Fire (18/53/0) from Frostfire Bolt (0/53/18)
            local hasIcyVeins = PlayerKnowsSpell(12472) or (GetTalentRankByName(3, ICY_VEINS_NAME, activeGroup) > 0)
            local hasTTW = (GetTalentRankByName(1, TORMENT_WEAK_NAME, activeGroup) > 0)
            if hasIcyVeins or (frostPts >= 11 and frostPts > arcPts and not hasTTW) then
                detected = "FROSTFIRE"
            else
                detected = "FIRE"
            end
        end
    else
        -- Talent cache not populated yet: fall back to mutually exclusive spec spells
        source = "SPELLBOOK"
        if PlayerKnowsSpell(12042) or PlayerKnowsSpell(44425) or PlayerKnowsSpell(31589) then
            -- Arcane Power / Arcane Barrage / Slow
            detected = "ARCANE"
        elseif PlayerKnowsSpell(44572) or PlayerKnowsSpell(11426) or PlayerKnowsSpell(31687) then
            -- Deep Freeze / Ice Barrier / Summon Water Elemental
            detected = "FROST"
        elseif PlayerKnowsSpell(44457) or PlayerKnowsSpell(11129) or PlayerKnowsSpell(31661) then
            -- Living Bomb / Combustion / Dragon's Breath
            if PlayerKnowsSpell(12472) then
                detected = "FROSTFIRE"
            else
                detected = "FIRE"
            end
        else
            source = "FALLBACK"
        end
    end

    local changed = (ns.spec ~= detected)
    ns.spec = detected
    ns.specSource = source
    ns.activeTalentGroup = activeGroup
    ns.talentPoints = { arcPts, firePts, frostPts }

    if changed and not silent then
        ns:Print("Active spec detected: |cffffffff" .. detected .. "|r (Group " .. activeGroup .. ": " .. arcPts .. "/" .. firePts .. "/" .. frostPts .. ")")
    end

    if ns.Rotation and ns.Rotation.CheckTalents then
        ns.Rotation:CheckTalents()
    end
    if ns.UI and ns.UI.OnSpecChanged then
        ns.UI:OnSpecChanged(detected)
    end
    if not ns.testMode then
        if ns.Trackers and ns.Trackers.Update then
            ns.Trackers:Update()
        end
        if ns.Rotation and ns.Rotation.Update then
            ns.Rotation:Update()
        end
        if ns.UI then
            ns.UI:UpdateAlertBanner()
            ns.UI:UpdateTTD()
        end
    end

    return detected
end

-- Slash Commands
SLASH_CLCMAGE1 = "/clcmage"
SLASH_CLCMAGE2 = "/clcm"
SlashCmdList["CLCMAGE"] = function(input)
    if not ns.isMage then
        ns:Print("This addon only activates on Mage characters.")
        return
    end

    local cmd, arg = strsplit(" ", strtrim(input or ""), 2)
    cmd = strlower(cmd or "")
    arg = arg and strtrim(arg) or nil

    if cmd == "config" or cmd == "options" or cmd == "opt" or cmd == "gui" or cmd == "menu" then
        if ns.Options and ns.Options.Show then
            local tabMap = {
                general = "GENERAL",
                arcane = "ARCANE",
                arc = "ARCANE",
                fire = "FIRE",
                ttw = "FIRE",
                ffb = "FROSTFIRE",
                frostfire = "FROSTFIRE",
                frost = "FROST",
            }
            local targetTab = arg and tabMap[strlower(arg)] or nil
            ns.Options:Show(targetTab)
        end
    elseif cmd == "scorch" then
        if arg and (strlower(arg) == "on" or strlower(arg) == "1") then
            ns.db.scorchMode = true
        elseif arg and (strlower(arg) == "off" or strlower(arg) == "0") then
            ns.db.scorchMode = false
        else
            ns.db.scorchMode = not ns.db.scorchMode
        end
        if ns.Options and ns.Options.RefreshActiveTab then
            ns.Options:RefreshActiveTab()
        end
        if not ns.testMode and ns.Rotation and ns.Rotation.Update then
            ns.Rotation:Update()
        end
        ns:Print("Scorch Mode " .. (ns.db.scorchMode and "|cff00ff00ENABLED|r (Scorch active in Fire/FFB priority queue)." or "|cffff5555DISABLED|r (Scorch excluded from priority queue)."))
    elseif cmd == "minimap" or cmd == "mm" then
        ns.db.minimap.hide = not ns.db.minimap.hide
        if ns.Options and ns.Options.UpdateMinimapVisibility then
            ns.Options:UpdateMinimapVisibility()
        end
        if ns.Options and ns.Options.RefreshActiveTab then
            ns.Options:RefreshActiveTab()
        end
        ns:Print("Minimap button " .. (ns.db.minimap.hide and "|cffff5555HIDDEN|r" or "|cff00ff00SHOWN|r") .. ".")
    elseif cmd == "lock" then
        ns.db.locked = true
        if ns.UI then ns.UI:SetLocked(true) end
        if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
        ns:Print("Frame locked (click-through enabled).")
    elseif cmd == "unlock" then
        ns.db.locked = false
        if ns.UI then ns.UI:SetLocked(false) end
        if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
        ns:Print("Frame unlocked. Drag anywhere on the bar to move it.")
    elseif cmd == "test" then
        ns.testMode = not ns.testMode
        if ns.UI then ns.UI:SetTestMode(ns.testMode) end
        if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
        ns:Print("Test mode " .. (ns.testMode and "|cff00ff00ENABLED|r" or "|cffff5555DISABLED|r") .. ".")
    elseif cmd == "scale" then
        local num = tonumber(arg)
        if num and num >= 0.5 and num <= 2.0 then
            ns.db.scale = num
            if ns.UI then ns.UI:ApplyScale() end
            if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
            ns:Print("Scale set to " .. num .. ".")
        else
            ns:Print("Usage: /clcmage scale <0.5 - 2.0> (current: " .. ns.db.scale .. ")")
        end
    elseif cmd == "vis" or cmd == "visibility" then
        local mode = arg and strupper(arg) or ""
        if mode == "ALWAYS" or mode == "COMBAT" or mode == "TARGET" then
            ns.db.visibility = mode
            if ns.UI then ns.UI:UpdateVisibility() end
            if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
            ns:Print("Visibility set to: " .. mode)
        else
            ns:Print("Usage: /clcmage vis <always|combat|target> (current: " .. ns.db.visibility .. ")")
        end
    elseif cmd == "reset" then
        ns.db.scale = 1.0
        ns.db.position = { point = "CENTER", relPoint = "CENTER", x = 0, y = -160 }
        if ns.UI then
            ns.UI:ApplyScale()
            ns.UI:ResetPosition()
        end
        if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
        ns:Print("Position and scale reset to default.")
    elseif cmd == "spec" then
        local s = ns:DetectSpec(true)
        local pts = ns.talentPoints or { 0, 0, 0 }
        local grp = ns.activeTalentGroup or 1
        ns:Print("Detected spec: |cffffffff" .. s .. "|r (Group " .. grp .. ": " .. pts[1] .. "/" .. pts[2] .. "/" .. pts[3] .. ", via " .. (ns.specSource or "?") .. ")")
    elseif cmd == "mana" then
        local num = tonumber(arg)
        if num and num >= 5 and num <= 80 then
            ns.db.manaThreshold = num
            if ns.UI then ns.UI:UpdateManaTick() end
            if ns.Options and ns.Options.RefreshActiveTab then ns.Options:RefreshActiveTab() end
            ns:Print("Mana floor threshold set to " .. num .. "%.")
        else
            ns:Print("Usage: /clcmage mana <5-80> (current: " .. (ns.db.manaThreshold or 35) .. "%)")
        end
    elseif cmd == "debug" then
        if ns.Trackers then ns.Trackers:RefreshState() end
        local st = ns.state or {}
        local ttdStr = st.targetTTD and string.format("%.1fs", st.targetTTD) or "unknown"
        ns:Print("--- Debug Snapshot ---")
        ns:Print(string.format("Spec: %s | Combat: %s | Mana: %.1f%% (floor: %d%%) | AoE: %s | ScorchMode: %s",
            tostring(ns.spec), tostring(st.inCombat), st.manaPct or 0, ns.db.manaThreshold or 35,
            tostring(st.aoeMode), tostring(ns.db.scorchMode)))
        ns:Print(string.format("Target: HP=%.1f%% | Boss=%s | TTD=%s | Lust=%.1fs | Armor=%s | EngGloves=%s",
            st.targetHP or 0, tostring(st.isBoss), ttdStr, st.lustRemaining or 0,
            tostring(st.activeArmor or "NONE"), tostring(ns.Trackers and ns.Trackers.hasEngGloves)))
        ns:Print(string.format("Procs/State: AB=%d | HeatingUp=%s | Pet=%s (needs=%s) | ManaGemCharges=%d",
            st.arcaneBlastStacks or 0, tostring(st.heatingUp), tostring(st.hasLivingPet),
            tostring(st.needsPet), st.manaGemCharges or 0))
        if ns.Rotation and ns.Rotation.lastQueue then
            for i = 1, 3 do
                local q = ns.Rotation.lastQueue[i]
                if q then
                    ns:Print(string.format("Queue[%d]: %s (%s) -> reason: %s", i, q.name, q.tag, q.reason))
                end
            end
        end
    else
        ns:Print("Commands (v" .. ns.version .. "):")
        ns:Print("  |cffffff00/clcmage config|r - Open configuration window (all 4 specs)")
        ns:Print("  |cffffff00/clcmage scorch [on|off]|r - Toggle Scorch Mode for Fire / Frostfire")
        ns:Print("  |cffffff00/clcmage test|r - Toggle test preview (icons, timers, cast bar, TTD, flashing)")
        ns:Print("  |cffffff00/clcmage lock|r / |cffffff00unlock|r - Lock or unlock HUD dragging")
        ns:Print("  |cffffff00/clcmage scale <0.5-2.0>|r - Resize the HUD frame")
        ns:Print("  |cffffff00/clcmage vis <always|combat|target>|r - Set visibility rule")
        ns:Print("  |cffffff00/clcmage minimap|r - Show or hide the minimap button")
        ns:Print("  |cffffff00/clcmage mana <5-80>|r - Tune mana floor tick / Arcane conserve threshold")
        ns:Print("  |cffffff00/clcmage spec|r / |cffffff00debug|r / |cffffff00reset|r - Diagnostics & reset")
        ns:Print("  |cffffff00Minimap Button:|r Left-click for Config | Right-click to Lock/Unlock | Drag to move.")
    end
end

-- Event & Update Driver
local driver = CreateFrame("Frame", "CLC_MAGE_Driver")
driver:RegisterEvent("ADDON_LOADED")

local logicElapsed = 0
local LOGIC_INTERVAL = 0.08 -- ~12.5 Hz updates for trackers & rotation
local pendingSpecCheck = nil
local pendingAnnounce = nil
local hasAnnounced = false

driver:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then return end
        self:UnregisterEvent("ADDON_LOADED")

        -- Hard Mage-only guard: stay completely dormant on all other classes
        if not ns.isMage then
            return
        end

        ns:InitDB()
        if ns.UI and ns.UI.Initialize then
            ns.UI:Initialize()
        end

        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PLAYER_TALENT_UPDATE")
        self:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
        self:RegisterEvent("CHARACTER_POINTS_CHANGED")
        self:RegisterEvent("SPELLS_CHANGED")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("PLAYER_TARGET_CHANGED")
        self:RegisterEvent("UNIT_MANA")
        self:RegisterEvent("UNIT_MAXMANA")
        self:RegisterEvent("UNIT_DISPLAYPOWER")
        self:RegisterEvent("UNIT_HEALTH")
        self:RegisterEvent("UNIT_MAXHEALTH")
        self:RegisterEvent("UNIT_PET")
        self:RegisterEvent("UNIT_TARGET")
        self:RegisterEvent("UNIT_SPELLCAST_START")
        self:RegisterEvent("UNIT_SPELLCAST_STOP")
        self:RegisterEvent("UNIT_SPELLCAST_FAILED")
        self:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
        self:RegisterEvent("UNIT_SPELLCAST_DELAYED")
        self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
        self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
        self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_UPDATE")
        self:RegisterEvent("UNIT_SPELLCAST_INTERRUPTIBLE")
        self:RegisterEvent("UNIT_SPELLCAST_NOT_INTERRUPTIBLE")

        self:SetScript("OnUpdate", function(_, elapsed)
            -- Delayed post-login spec sync once server finishes sending talent data
            if pendingSpecCheck then
                pendingSpecCheck = pendingSpecCheck - elapsed
                if pendingSpecCheck <= 0 then
                    pendingSpecCheck = nil
                    ns:DetectSpec(true)
                end
            end

            -- Delayed General-tab load announcement (fires once after entering world & other addons settle)
            if pendingAnnounce then
                pendingAnnounce = pendingAnnounce - elapsed
                if pendingAnnounce <= 0 then
                    pendingAnnounce = nil
                    hasAnnounced = true
                    ns:DetectSpec(true)
                    ns:AnnounceLoaded()
                end
            end

            -- Smooth flash animations + Target Cast Bar progress every frame
            if ns.UI and ns.UI.frame and ns.UI.frame:IsShown() then
                ns.UI:TickFlash(elapsed)
                ns.UI:TickTargetCastBar(elapsed)
            end

            logicElapsed = logicElapsed + elapsed
            if logicElapsed < LOGIC_INTERVAL then return end
            logicElapsed = 0

            if ns.testMode then return end

            -- Hooks for Trackers, Rotation, and HUD state widgets
            if ns.Trackers and ns.Trackers.Update then
                ns.Trackers:Update()
            end
            if ns.Rotation and ns.Rotation.Update then
                ns.Rotation:Update()
            end
            if ns.UI then
                ns.UI:UpdatePhaseBadge()
                ns.UI:UpdateTTD()
                ns.UI:UpdateAlertBanner()
            end
        end)

    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.inCombat = InCombatLockdown() and true or false
        ns:DetectSpec(true)
        pendingSpecCheck = 1.5
        if not hasAnnounced then
            pendingAnnounce = 3.0
        end
        if ns.UI then
            ns.UI:UpdateMana()
            ns.UI:UpdatePhaseBadge()
            ns.UI:UpdateTTD()
            ns.UI:UpdateAlertBanner()
            ns.UI:UpdateTargetCastBar()
            ns.UI:UpdateVisibility()
        end

    elseif event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "CHARACTER_POINTS_CHANGED" or event == "SPELLS_CHANGED" then
        ns:DetectSpec(event == "SPELLS_CHANGED")
        if ns.UI then
            ns.UI:UpdatePhaseBadge()
            ns.UI:UpdateAlertBanner()
        end

    elseif event == "PLAYER_REGEN_DISABLED" then
        ns.inCombat = true
        if ns.UI then
            ns.UI:UpdateVisibility()
            ns.UI:UpdateAlertBanner()
        end

    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.inCombat = false
        if ns.UI then
            ns.UI:UpdatePhaseBadge()
            ns.UI:UpdateTTD()
            ns.UI:UpdateAlertBanner()
            ns.UI:UpdateVisibility()
        end

    elseif event == "PLAYER_TARGET_CHANGED" then
        if ns.UI then
            ns.UI:UpdatePhaseBadge()
            ns.UI:UpdateTTD()
            ns.UI:UpdateTargetCastBar()
            ns.UI:UpdateVisibility()
        end

    elseif event == "UNIT_MANA" or event == "UNIT_MAXMANA" or event == "UNIT_DISPLAYPOWER" then
        if arg1 == "player" and ns.UI then
            ns.UI:UpdateMana()
        end

    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        if arg1 == "target" and ns.UI then
            ns.UI:UpdatePhaseBadge()
        elseif arg1 == "pet" and ns.UI then
            ns.UI:UpdateAlertBanner()
        end

    elseif event == "UNIT_PET" then
        if arg1 == "player" and ns.UI then
            ns.UI:UpdateAlertBanner()
        end

    elseif event == "UNIT_TARGET" then
        if arg1 == "target" and ns.UI then
            ns.UI:UpdateTargetCastTarget()
        end

    elseif event == "UNIT_SPELLCAST_START"
        or event == "UNIT_SPELLCAST_STOP"
        or event == "UNIT_SPELLCAST_FAILED"
        or event == "UNIT_SPELLCAST_INTERRUPTED"
        or event == "UNIT_SPELLCAST_DELAYED"
        or event == "UNIT_SPELLCAST_CHANNEL_START"
        or event == "UNIT_SPELLCAST_CHANNEL_STOP"
        or event == "UNIT_SPELLCAST_CHANNEL_UPDATE"
        or event == "UNIT_SPELLCAST_INTERRUPTIBLE"
        or event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then
        if arg1 == "target" and ns.UI then
            ns.UI:UpdateTargetCastBar()
        end
    end
end)
