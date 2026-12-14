local addonName, ns = ...
if not ns.isMage then return end

local Trackers = {}
ns.Trackers = Trackers

local GetTime = GetTime
local GetSpellInfo = GetSpellInfo
local GetSpellCooldown = GetSpellCooldown
local UnitBuff = UnitBuff
local UnitDebuff = UnitDebuff
local UnitExists = UnitExists
local UnitIsDead = UnitIsDead
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local UnitCanAttack = UnitCanAttack
local UnitGUID = UnitGUID
local UnitHealth = UnitHealth
local UnitHealthMax = UnitHealthMax
local UnitPower = UnitPower
local UnitPowerMax = UnitPowerMax
local UnitCastingInfo = UnitCastingInfo
local UnitChannelInfo = UnitChannelInfo
local IsMounted = IsMounted
local UnitOnTaxi = UnitOnTaxi
local UnitHasVehicleUI = UnitHasVehicleUI
local UnitInVehicle = UnitInVehicle
local GetInventoryItemCooldown = GetInventoryItemCooldown
local GetInventoryItemTexture = GetInventoryItemTexture
local GetInventoryItemLink = GetInventoryItemLink
local GetItemCount = GetItemCount
local GetItemCooldown = GetItemCooldown
local GetItemIcon = GetItemIcon
local GetNumSkillLines = GetNumSkillLines
local GetSkillLineInfo = GetSkillLineInfo
local InCombatLockdown = InCombatLockdown
local tonumber = tonumber
local strlower = string.lower
local strfind = string.find

-- Localized 3.3.5a spell names & icons cached once via GetSpellInfo
local function SpellMeta(spellID, fallbackName)
    local name, _, icon = GetSpellInfo(spellID)
    return {
        id = spellID,
        name = (name and name ~= "") and name or (fallbackName or ""),
        icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
    }
end

local S = {
    -- Core Mage Spells & Target Debuffs
    ARCANE_BLAST           = SpellMeta(30451, "Arcane Blast"),
    ARCANE_BLAST_DEBUFF    = SpellMeta(36032, "Arcane Blast"),
    ARCANE_MISSILES        = SpellMeta(5143,  "Arcane Missiles"),
    ARCANE_BARRAGE         = SpellMeta(44425, "Arcane Barrage"),
    ARCANE_INTELLECT       = SpellMeta(1459,  "Arcane Intellect"),
    SLOW                   = SpellMeta(31589, "Slow"),

    FIREBALL               = SpellMeta(133,   "Fireball"),
    FROSTFIRE_BOLT         = SpellMeta(44614, "Frostfire Bolt"),
    PYROBLAST              = SpellMeta(11366, "Pyroblast"),
    SCORCH                 = SpellMeta(2948,  "Scorch"),
    FIRE_BLAST             = SpellMeta(2136,  "Fire Blast"),
    LIVING_BOMB            = SpellMeta(44457, "Living Bomb"),
    IGNITE                 = SpellMeta(12654, "Ignite"),

    FROSTBOLT              = SpellMeta(116,   "Frostbolt"),
    ICE_LANCE              = SpellMeta(30455, "Ice Lance"),
    DEEP_FREEZE            = SpellMeta(44572, "Deep Freeze"),

    -- Raid +5% Spell Crit Debuffs (Improved Scorch / Winter's Chill / Warlock Shadow Mastery)
    IMPROVED_SCORCH        = SpellMeta(22959, "Improved Scorch"),
    WINTERS_CHILL          = SpellMeta(12579, "Winter's Chill"),
    SHADOW_MASTERY         = SpellMeta(17800, "Shadow Mastery"),

    -- Self Buffs, Procs & Armors
    HOT_STREAK             = SpellMeta(48108, "Hot Streak"),
    HEATING_UP_ICON        = SpellMeta(29074, "Heating Up"), -- Master of Elements flame icon for virtual 1-crit tracker
    MISSILE_BARRAGE        = SpellMeta(44401, "Missile Barrage"),
    CLEARCASTING           = SpellMeta(12536, "Clearcasting"),
    FINGERS_OF_FROST       = SpellMeta(44544, "Fingers of Frost"),
    BRAIN_FREEZE           = SpellMeta(57761, "Brain Freeze"),
    FOCUS_MAGIC            = SpellMeta(54646, "Focus Magic"),
    FOCUS_MAGIC_PROC       = SpellMeta(54648, "Focus Magic"),

    MOLTEN_ARMOR           = SpellMeta(30482, "Molten Armor"),
    MAGE_ARMOR             = SpellMeta(6117,  "Mage Armor"),
    ICE_ARMOR              = SpellMeta(7302,  "Ice Armor"),
    FROST_ARMOR            = SpellMeta(168,   "Frost Armor"),

    -- Cooldowns (Tracker-Only for situational CDs)
    ARCANE_POWER           = SpellMeta(12042, "Arcane Power"),
    PRESENCE_OF_MIND       = SpellMeta(12043, "Presence of Mind"),
    ICY_VEINS              = SpellMeta(12472, "Icy Veins"),
    COMBUSTION             = SpellMeta(11129, "Combustion"),
    COMBUSTION_BUFF        = SpellMeta(28682, "Combustion"),
    MIRROR_IMAGE           = SpellMeta(55342, "Mirror Image"),
    EVOCATION              = SpellMeta(12051, "Evocation"),
    COLD_SNAP              = SpellMeta(11958, "Cold Snap"),
    SUMMON_WATER_ELEMENTAL = SpellMeta(31687, "Summon Water Elemental"),
    CONJURE_MANA_GEM       = SpellMeta(42985, "Conjure Mana Gem"),

    -- Utility, Defensives & Control (Tracker-Only)
    ICE_BLOCK              = SpellMeta(45438, "Ice Block"),
    HYPOTHERMIA            = SpellMeta(41425, "Hypothermia"),
    INVISIBILITY           = SpellMeta(66,    "Invisibility"),
    INVISIBILITY_BUFF      = SpellMeta(32612, "Invisibility"),
    BLINK                  = SpellMeta(1953,  "Blink"),
    COUNTERSPELL           = SpellMeta(2139,  "Counterspell"),
    FROST_NOVA             = SpellMeta(122,   "Frost Nova"),
    CONE_OF_COLD           = SpellMeta(120,   "Cone of Cold"),
    FIRE_WARD              = SpellMeta(543,   "Fire Ward"),
    FROST_WARD             = SpellMeta(6143,  "Frost Ward"),
    ICE_BARRIER            = SpellMeta(11426, "Ice Barrier"),
    DRAGONS_BREATH         = SpellMeta(31661, "Dragon's Breath"),
    BLAST_WAVE             = SpellMeta(11113, "Blast Wave"),

    -- Raid Haste Buffs (for TTD Heroism/Bloodlust normalization)
    HEROISM                = SpellMeta(32182, "Heroism"),
    BLOODLUST              = SpellMeta(2825,  "Bloodlust"),

    -- Engineering Gloves & Potions
    HYPERSPEED             = SpellMeta(54758, "Hyperspeed Acceleration"),
    WILD_MAGIC_BUFF        = SpellMeta(53909, "Wild Magic"),
    SPEED_BUFF             = SpellMeta(53908, "Speed"),

    -- Racials (Troll / Blood Elf)
    BERSERKING             = SpellMeta(26297, "Berserking"),
    ARCANE_TORRENT         = SpellMeta(28730, "Arcane Torrent"),
}
ns.Spells = S

-- Localized Engineering profession name (4036 = Apprentice Engineering)
local ENG_SKILL_NAME = GetSpellInfo(4036) or "Engineering"
local ENG_GRAND_MASTER_NAME = GetSpellInfo(51306) or ""
local HYPERSPEED_ENCHANT_ID = 3604

-- Hidden tooltip used to verify Hyperspeed Accelerators on equipped gloves (slot 10)
local scanTooltip = CreateFrame("GameTooltip", "CLC_MAGE_ScanTooltip", nil, "GameTooltipTemplate")
scanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")

Trackers.hasEngGloves = false

-- All 5 Improved Shadow Bolt debuff IDs (Ranks 1-5) + Mage +5% Spell Crit equivalents
local SHADOW_MASTERY_IDS = {
    [17794] = true,
    [17797] = true,
    [17798] = true,
    [17799] = true,
    [17800] = true,
}

local MAGE_CRIT_IDS = {
    [22959] = { kind = "SCORCH", duration = 30, meta = S.IMPROVED_SCORCH },
    [12579] = { kind = "CHILL",  duration = 15, meta = S.WINTERS_CHILL },
}

-- Spells whose non-periodic direct hits advance or reset virtual Heating Up (3.3.5a Hot Streak rule)
local HOT_STREAK_SPELLS = {
    [S.FIREBALL.name]       = true,
    [S.FROSTFIRE_BOLT.name] = true,
    [S.SCORCH.name]         = true,
    [S.PYROBLAST.name]      = true,
    [S.FIRE_BLAST.name]     = true,
}

-- Combat-log companion trackers
-- 1) Raid-wide +5% spell crit debuffs (handles >40 debuff cap and missing expirationTime from other casters)
local combatLogCritDebuffs = {}
-- 2) Player Ignite fallback timer per target GUID (handles >40 debuff cap in 25-man raids)
local combatLogIgnite = {}

-- Mana Gem item priority list (Mana Sapphire first, lower ranks as fallback while leveling)
local MANA_GEMS = {
    33312, -- Mana Sapphire (3 charges, Lv 77)
    22044, -- Mana Emerald  (3 charges, Lv 68)
    8008,  -- Mana Ruby     (1 charge,  Lv 58)
    8007,  -- Mana Citrine  (1 charge,  Lv 48)
    5513,  -- Mana Jade     (1 charge,  Lv 38)
    5514,  -- Mana Agate    (1 charge,  Lv 28)
}

local POTION_ITEMS = {
    SPEED      = { itemID = 40211, buff = S.SPEED_BUFF },
    WILD_MAGIC = { itemID = 40212, buff = S.WILD_MAGIC_BUFF },
}

-- Detect player's usable DPS/mana racial once
local _, playerRace = UnitRace("player")
local PLAYER_RACIAL = nil
if playerRace == "Troll" then
    PLAYER_RACIAL = S.BERSERKING
elseif playerRace == "BloodElf" then
    PLAYER_RACIAL = S.ARCANE_TORRENT
end

-- Runtime event flags
Trackers.heatingUp = false
Trackers.heatingUpTime = 0
Trackers.mirrorImageUntil = 0
Trackers.focusMagicActive = false

-- Shared combat state snapshot (read by both Trackers UI and Rotation Engines)
ns.state = {
    now = 0,
    inCombat = false,
    hasHostileTarget = false,
    targetGUID = nil,
    targetHP = 100,
    targetTTD = nil,
    lustRemaining = 0,
    hasLivingPet = false,
    needsPet = false,
    activeArmor = nil,
    needsArmor = false,
    aoeMode = false,
    aoeSpell = nil,
    needsCritDebuff = false,
    isBoss = false,
    isEncounterAdd = false,
    mana = 0,
    manaMax = 1,
    manaPct = 100,
    castingSpell = nil,
    castEnd = 0,
    castRemaining = 0,
    isChanneling = false,
    gcdRemaining = 0,
    potionLockedInCombat = false,

    -- Quick Mage proc/stack flags for UI & Rotation
    arcaneBlastStacks = 0,
    arcaneBlastRem = 0,
    arcanePowerActive = false,
    icyVeinsActive = false,
    hotStreakActive = false,
    heatingUp = false,
    missileBarrageActive = false,
    fofStacks = 0,
    brainFreezeActive = false,
    manaGemID = 33312,
    manaGemCharges = 0,

    playerBuffs = {},
    playerDebuffs = {},
    myDebuffs = {},
    anyDebuffs = {},
}

local function WipeTable(t)
    for k in pairs(t) do
        t[k] = nil
    end
end

-- Pre-allocated aura entry pools (eliminates per-tick table allocation churn in 25-man raids)
local playerBuffPool = {}
local playerDebuffPool = {}
local targetDebuffPool = {}

local function AcquireAuraEntry(pool, idx, name, icon, count, duration, expTime, rem, hasTimer, spellId, caster)
    local entry = pool[idx]
    if not entry then
        entry = {}
        pool[idx] = entry
    end
    entry.name = name
    entry.icon = icon
    entry.count = count or 0
    entry.duration = duration or 0
    entry.expirationTime = expTime or 0
    entry.remaining = rem
    entry.hasTimer = hasTimer
    entry.spellId = spellId
    entry.caster = caster
    return entry
end

-- Reusable scratch entries for GetSpellCritDebuff() direct & combat-log lookups (zero per-call allocation)
local directCritScratch = {
    SCORCH = { source = "DIRECT" },
    CHILL  = { source = "DIRECT" },
    SM     = { source = "DIRECT" },
}
local clCritScratch = {
    SCORCH = { caster = "raid", source = "COMBATLOG" },
    CHILL  = { caster = "raid", source = "COMBATLOG" },
    SM     = { caster = "raid", source = "COMBATLOG" },
}

-- In 3.3.5a, GetSpellInfo(spellName) returns non-nil only if the spell is learned in the active spellbook
function Trackers:PlayerKnowsSpell(spellID)
    local name = GetSpellInfo(spellID)
    if not name or name == "" then
        return false
    end
    return (GetSpellInfo(name) ~= nil)
end

-- Verify player has Engineering (>=400) AND equipped gloves (slot 10) have Hyperspeed Accelerators
function Trackers:CheckEngineeringGloves()
    local hasEngineering = false
    local numSkills = (GetNumSkillLines and GetNumSkillLines()) or 0

    if numSkills > 0 then
        for i = 1, numSkills do
            local skillName, isHeader, _, skillRank = GetSkillLineInfo(i)
            if not isHeader and skillName == ENG_SKILL_NAME then
                if (skillRank or 0) >= 400 then
                    hasEngineering = true
                end
                break
            end
        end
    else
        if ENG_GRAND_MASTER_NAME ~= "" and GetSpellInfo(ENG_GRAND_MASTER_NAME) ~= nil then
            hasEngineering = true
        end
    end

    if not hasEngineering then
        self.hasEngGloves = false
        return false
    end

    local link = GetInventoryItemLink("player", 10)
    if not link then
        self.hasEngGloves = false
        return false
    end

    local enchantID = tonumber(link:match("item:%d+:(%d+)"))
    if enchantID == HYPERSPEED_ENCHANT_ID then
        self.hasEngGloves = true
        return true
    end

    -- Tooltip fallback in case of custom/non-standard enchant ID representation
    scanTooltip:ClearLines()
    scanTooltip:SetInventoryItem("player", 10)
    local hyperLower = strlower(S.HYPERSPEED.name or "hyperspeed")
    local numLines = scanTooltip:NumLines() or 0
    for i = 1, numLines do
        local left = _G["CLC_MAGE_ScanTooltipTextLeft" .. i]
        local text = left and left:GetText()
        if text and text ~= "" then
            local low = strlower(text)
            if strfind(low, "hyperspeed", 1, true)
                or (hyperLower ~= "" and strfind(low, hyperLower, 1, true))
                or (strfind(low, "haste rating by 340", 1, true) and strfind(low, "use:", 1, true)) then
                self.hasEngGloves = true
                return true
            end
        end
    end

    self.hasEngGloves = false
    return false
end

-- Classify a spellId/spellName as SM / SCORCH / CHILL
local function ClassifySpellCritDebuff(spellId, spellName)
    if (spellId and SHADOW_MASTERY_IDS[spellId]) or (spellName and spellName == S.SHADOW_MASTERY.name) then
        return "SM", 30, S.SHADOW_MASTERY
    end
    if spellId and MAGE_CRIT_IDS[spellId] then
        local info = MAGE_CRIT_IDS[spellId]
        return info.kind, info.duration, info.meta
    end
    if spellName and spellName == S.IMPROVED_SCORCH.name then
        return "SCORCH", 30, S.IMPROVED_SCORCH
    end
    if spellName and spellName == S.WINTERS_CHILL.name then
        return "CHILL", 15, S.WINTERS_CHILL
    end
    return nil, nil, nil
end

-- Helper: pick the better of two aura entries (prefers timed entries with longer remaining time)
local function IsBetterAura(existing, candidate)
    if not existing then return true end
    if candidate.hasTimer and not existing.hasTimer then return true end
    if existing.hasTimer and not candidate.hasTimer then return false end
    return (candidate.remaining or 0) > (existing.remaining or 0)
end

-- Query spell cooldown safely in 3.3.5a using localized spell name
function Trackers:GetSpellCD(spellName)
    if not spellName or spellName == "" then
        return 0, 0, 0
    end
    local start, duration, enabled = GetSpellCooldown(spellName)
    if not start or start == 0 or not duration or duration <= 0 or enabled == 0 then
        return 0, 0, 0
    end
    local rem = (start + duration) - GetTime()
    if rem < 0 then rem = 0 end
    return rem, start, duration
end

-- Look up highest-tier Mana Gem in bags along with remaining charges (Mana Sapphire = 33312)
function Trackers:GetManaGemInfo()
    for i = 1, #MANA_GEMS do
        local itemID = MANA_GEMS[i]
        -- 3.3.5a GetItemCount(itemID, includeBank, includeCharges) returns total remaining charges
        local charges = GetItemCount(itemID, false, true) or 0
        if charges > 0 then
            local icon = (GetItemIcon and GetItemIcon(itemID)) or S.CONJURE_MANA_GEM.icon
            local start, duration, enabled = GetItemCooldown(itemID)
            local cdRem = 0
            if start and start > 0 and duration and duration > 1.5 and enabled ~= 0 then
                cdRem = (start + duration) - GetTime()
                if cdRem < 0 then cdRem = 0 end
            end
            return itemID, charges, icon, cdRem, start or 0, duration or 0
        end
    end

    -- No Mana Gem in bags: display Mana Sapphire icon with 0 charges
    local sapphireIcon = (GetItemIcon and GetItemIcon(33312)) or S.CONJURE_MANA_GEM.icon
    return 33312, 0, sapphireIcon, 0, 0, 0
end

-- Unified Fingers of Frost lookup (74396 is the 3.3.3+ 2-charge visible aura; 44544 is legacy ID)
function Trackers:GetFingersOfFrostBuff()
    local buffs = ns.state.playerBuffs
    local b = buffs[74396] or buffs[44544] or buffs[S.FINGERS_OF_FROST.name]
    if b and (not b.hasTimer or b.remaining > 0) then
        return b
    end
    return nil
end

-- Unified Arcane Blast player debuff lookup (Spell ID 36032 on player)
function Trackers:GetArcaneBlastDebuff()
    local debuffs = ns.state.playerDebuffs
    local d = debuffs[36032] or debuffs[S.ARCANE_BLAST_DEBUFF.name]
    if d and (not d.hasTimer or d.remaining > 0) then
        return d
    end
    return nil
end

-- Check for any active Mage Armor (Molten Armor / Mage Armor / Ice Armor / Frost Armor)
function Trackers:GetActiveArmorBuff()
    local buffs = ns.state.playerBuffs
    local molten = buffs[S.MOLTEN_ARMOR.name]
    if molten then return molten, "MOLTEN", S.MOLTEN_ARMOR end
    local mage = buffs[S.MAGE_ARMOR.name]
    if mage then return mage, "MAGE", S.MAGE_ARMOR end
    local ice = buffs[S.ICE_ARMOR.name]
    if ice then return ice, "ICE", S.ICE_ARMOR end
    local frost = buffs[S.FROST_ARMOR.name]
    if frost then return frost, "FROST", S.FROST_ARMOR end
    return nil, nil, nil
end

-- Active Heroism (32182) / Bloodlust (2825) remaining duration on player
function Trackers:GetLustRemaining()
    local buffs = ns.state.playerBuffs
    local b = buffs[32182] or buffs[2825] or buffs[S.HEROISM.name] or buffs[S.BLOODLUST.name]
    if b and b.hasTimer and b.remaining > 0 then
        return b.remaining
    end
    return 0
end

-- Single-pass aura & unit state capture
function Trackers:RefreshState()
    local st = ns.state
    local now = GetTime()
    st.now = now
    st.inCombat = InCombatLockdown() and true or false

    -- Player mana
    local mana = UnitPower("player", 0) or 0
    local manaMax = UnitPowerMax("player", 0) or 1
    if manaMax <= 0 then manaMax = 1 end
    st.mana = mana
    st.manaMax = manaMax
    st.manaPct = (mana / manaMax) * 100

    local suppressAlerts = (IsMounted and IsMounted())
        or (UnitOnTaxi and UnitOnTaxi("player"))
        or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
        or (UnitHasVehicleUI and UnitHasVehicleUI("player"))
        or (UnitInVehicle and UnitInVehicle("player"))

    -- Living Water Elemental status (Frost only, and only flagged as needed when Summon Water Elemental is off CD!)
    local hasPet = (UnitExists("pet") and not UnitIsDead("pet") and (UnitHealth("pet") or 0) > 0) and true or false
    st.hasLivingPet = hasPet
    if ns.spec == "FROST" and not hasPet and not suppressAlerts and self:PlayerKnowsSpell(31687) then
        local elemCD, _, elemDur = self:GetSpellCD(S.SUMMON_WATER_ELEMENTAL.name)
        st.needsPet = not (elemDur and elemDur > 1.6 and elemCD > 1.0)
    else
        st.needsPet = false
    end

    -- Active cast / channel projection (crucial for spell-weaving)
    local cName, _, _, _, _, cEnd = UnitCastingInfo("player")
    if cName and cEnd then
        st.castingSpell = cName
        st.castEnd = cEnd / 1000
        st.castRemaining = st.castEnd - now
        if st.castRemaining < 0 then st.castRemaining = 0 end
        st.isChanneling = false
    else
        local chName, _, _, _, _, chEnd = UnitChannelInfo("player")
        if chName and chEnd then
            st.castingSpell = chName
            st.castEnd = chEnd / 1000
            st.castRemaining = st.castEnd - now
            if st.castRemaining < 0 then st.castRemaining = 0 end
            st.isChanneling = true
        else
            st.castingSpell = nil
            st.castEnd = 0
            st.castRemaining = 0
            st.isChanneling = false
        end
    end

    -- GCD check via baseline Arcane Intellect (known by all Mages)
    local gcdRem = self:GetSpellCD(S.ARCANE_INTELLECT.name)
    st.gcdRemaining = (gcdRem <= 1.6) and gcdRem or 0

    -- Scan player buffs (unbounded up to 100 for full 25-man raid buffs)
    WipeTable(st.playerBuffs)
    for i = 1, 100 do
        local name, _, icon, count, _, duration, expTime, _, _, _, spellId = UnitBuff("player", i)
        if not name then break end
        local hasTimer = (expTime ~= nil and expTime > 0)
        local rem = hasTimer and (expTime - now) or 0
        if rem < 0 then rem = 0 end
        local entry = AcquireAuraEntry(playerBuffPool, i, name, icon, count, duration, expTime, rem, hasTimer, spellId, "player")
        st.playerBuffs[name] = entry
        if spellId then
            st.playerBuffs[spellId] = entry
        end
    end

    -- Scan player debuffs (Arcane Blast stack debuff 36032 lives here in 3.3.5a!)
    WipeTable(st.playerDebuffs)
    for i = 1, 40 do
        local name, _, icon, count, _, duration, expTime, _, _, _, spellId = UnitDebuff("player", i)
        if not name then break end
        local hasTimer = (expTime ~= nil and expTime > 0)
        local rem = hasTimer and (expTime - now) or 0
        if rem < 0 then rem = 0 end
        local entry = AcquireAuraEntry(playerDebuffPool, i, name, icon, count, duration, expTime, rem, hasTimer, spellId, nil)
        st.playerDebuffs[name] = entry
        if spellId then
            st.playerDebuffs[spellId] = entry
        end
    end

    -- Armor check (any of Molten / Mage / Ice / Frost Armor)
    local armorBuff, armorKey = self:GetActiveArmorBuff()
    st.activeArmor = armorKey
    st.needsArmor = (armorBuff == nil) and (not suppressAlerts)

    -- Quick proc / state fields
    local abDebuff = self:GetArcaneBlastDebuff()
    st.arcaneBlastStacks = abDebuff and (abDebuff.count > 0 and abDebuff.count or 1) or 0
    st.arcaneBlastRem = abDebuff and abDebuff.remaining or 0
    st.arcanePowerActive = (st.playerBuffs[12042] or st.playerBuffs[S.ARCANE_POWER.name]) ~= nil
    st.icyVeinsActive = (st.playerBuffs[12472] or st.playerBuffs[S.ICY_VEINS.name]) ~= nil

    local hsBuff = st.playerBuffs[48108] or st.playerBuffs[S.HOT_STREAK.name]
    st.hotStreakActive = (hsBuff ~= nil)
    if st.hotStreakActive then
        self.heatingUp = false
    elseif self.heatingUp and (now - self.heatingUpTime) > 15.0 then
        self.heatingUp = false
    end
    st.heatingUp = self.heatingUp and (not st.hotStreakActive)

    st.missileBarrageActive = (st.playerBuffs[44401] or st.playerBuffs[S.MISSILE_BARRAGE.name]) ~= nil

    local fofBuff = self:GetFingersOfFrostBuff()
    st.fofStacks = fofBuff and (fofBuff.count > 0 and fofBuff.count or 1) or 0
    st.brainFreezeActive = (st.playerBuffs[57761] or st.playerBuffs[S.BRAIN_FREEZE.name]) ~= nil

    local gemID, gemCharges = self:GetManaGemInfo()
    st.manaGemID = gemID
    st.manaGemCharges = gemCharges

    st.lustRemaining = self:GetLustRemaining()

    -- Sample boss1..boss4 health for TTD even while swapped onto encounter adds
    if st.inCombat and ns.BossDetect and ns.BossDetect.RecordUnitHealth then
        for i = 1, 4 do
            ns.BossDetect:RecordUnitHealth("boss" .. i, now, st.lustRemaining)
        end
    end

    -- Scan target state & debuffs (unbounded up to 100 so 25-man raid bosses never clip at 40)
    WipeTable(st.myDebuffs)
    WipeTable(st.anyDebuffs)

    local hostile = UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target")
    st.hasHostileTarget = hostile and true or false

    if hostile then
        st.targetGUID = UnitGUID("target")
        local hp = UnitHealth("target") or 0
        local hpMax = UnitHealthMax("target") or 1
        if hpMax <= 0 then hpMax = 1 end
        st.targetHP = (hp / hpMax) * 100

        st.isBoss = ns.BossDetect:IsBossUnit("target")
        st.isEncounterAdd = ns.BossDetect:IsEncounterAddUnit("target")
        st.needsCritDebuff = st.isBoss or st.isEncounterAdd

        -- Record target health & compute TTD (for any hostile target during combat)
        if st.inCombat and ns.BossDetect and ns.BossDetect.RecordUnitHealth then
            ns.BossDetect:RecordUnitHealth("target", now, st.lustRemaining)
            st.targetTTD = ns.BossDetect:GetUnitTTD("target", now, st.lustRemaining)
        else
            st.targetTTD = nil
        end

        for i = 1, 100 do
            local name, _, icon, count, _, duration, expTime, caster, _, _, spellId = UnitDebuff("target", i)
            if not name then break end
            local hasTimer = (expTime ~= nil and expTime > 0)
            local rem = hasTimer and (expTime - now) or 0
            if rem < 0 then rem = 0 end
            local entry = AcquireAuraEntry(targetDebuffPool, i, name, icon, count, duration, expTime, rem, hasTimer, spellId, caster)

            if IsBetterAura(st.anyDebuffs[name], entry) then
                st.anyDebuffs[name] = entry
            end
            if spellId and IsBetterAura(st.anyDebuffs[spellId], entry) then
                st.anyDebuffs[spellId] = entry
            end

            if caster == "player" then
                st.myDebuffs[name] = entry
                if spellId then
                    st.myDebuffs[spellId] = entry
                end
            end
        end
    else
        st.targetGUID = nil
        st.targetHP = 100
        st.targetTTD = nil
        st.isBoss = false
        st.isEncounterAdd = false
        st.needsCritDebuff = false
    end

    return st
end

local function PickBetterCrit(best, candidate)
    if not candidate then return best end
    if not best then return candidate end
    if candidate.hasTimer and not best.hasTimer then
        return candidate
    elseif candidate.hasTimer and best.hasTimer and candidate.remaining > best.remaining then
        return candidate
    end
    return best
end

local function CheckDirectCrit(best, meta, kind, now)
    if not meta or not meta.name or meta.name == "" then return best end
    local name, _, icon, count, _, duration, expTime, caster, _, _, spellId = UnitDebuff("target", meta.name)
    if not name then return best end
    local hasTimer = (expTime ~= nil and expTime > 0)
    local rem = hasTimer and (expTime - now) or 0
    if rem < 0 then rem = 0 end
    local s = directCritScratch[kind]
    s.name = name
    s.icon = icon or meta.icon
    s.count = count or 0
    s.duration = duration or 0
    s.expirationTime = expTime or 0
    s.remaining = rem
    s.hasTimer = hasTimer
    s.caster = caster
    s.spellId = spellId
    return PickBetterCrit(best, s)
end

local function ConsiderCLCrit(best, clMap, kind, now)
    local rec = clMap[kind]
    if not rec then return best end
    local rem = rec.expTime - now
    if rem > 0.05 then
        local s = clCritScratch[kind]
        s.name = rec.name
        s.icon = rec.icon
        s.count = rec.count or 0
        s.duration = rec.duration
        s.expirationTime = rec.expTime
        s.remaining = rem
        s.hasTimer = true
        return PickBetterCrit(best, s)
    end
    clMap[kind] = nil
    return best
end

-- Unified +5% Spell Crit debuff lookup (Improved Scorch + Winter's Chill + optional Warlock Shadow Mastery)
-- Combines unbounded UnitDebuff scan, direct UnitDebuff(name) fallback, and COMBAT_LOG_EVENT_UNFILTERED tracking.
function Trackers:GetSpellCritDebuff()
    local st = ns.state
    if not st.hasHostileTarget then
        return nil
    end

    local now = st.now
    local respectLock = (ns.db == nil) or (ns.db.respectWarlockCrit ~= false)
    local best = nil

    -- 1. Check scanned target debuffs
    best = PickBetterCrit(best, st.anyDebuffs[22959])
    best = PickBetterCrit(best, st.anyDebuffs[S.IMPROVED_SCORCH.name])
    best = PickBetterCrit(best, st.anyDebuffs[12579])
    best = PickBetterCrit(best, st.anyDebuffs[S.WINTERS_CHILL.name])

    if respectLock then
        for id in pairs(SHADOW_MASTERY_IDS) do
            best = PickBetterCrit(best, st.anyDebuffs[id])
        end
        best = PickBetterCrit(best, st.anyDebuffs[S.SHADOW_MASTERY.name])
    end

    -- 2. Direct UnitDebuff("target", spellName) fallback
    if not best or not best.hasTimer then
        best = CheckDirectCrit(best, S.IMPROVED_SCORCH, "SCORCH", now)
        best = CheckDirectCrit(best, S.WINTERS_CHILL, "CHILL", now)
        if respectLock then
            best = CheckDirectCrit(best, S.SHADOW_MASTERY, "SM", now)
        end
    end

    -- 3. Combat log companion lookup for this target GUID (covers >40 debuff raid cap)
    local guid = st.targetGUID
    local clMap = guid and combatLogCritDebuffs[guid]
    if clMap then
        best = ConsiderCLCrit(best, clMap, "SCORCH", now)
        best = ConsiderCLCrit(best, clMap, "CHILL", now)
        if respectLock then
            best = ConsiderCLCrit(best, clMap, "SM", now)
        end
    end

    return best
end

-- Helper: evaluate a single tracker key -> (icon, remaining, stacks, isActive, flashMode, cdStart, cdDur)
function Trackers:EvaluateTracker(key)
    if not key or key == "NONE" then
        return nil
    end

    local st = ns.state
    local spec = ns.spec or "FIRE"

    -- === TARGET DEBUFFS & STACK TRACKERS ===

    if key == "LIVING_BOMB" then
        local d = st.myDebuffs[S.LIVING_BOMB.name]
        if d then
            return S.LIVING_BOMB.icon, d.remaining, 0, true, nil, d.expirationTime - d.duration, d.duration
        else
            local eligible = ns.BossDetect and ns.BossDetect:IsLivingBombEligible(st.targetTTD)
            local knowsLB = self:PlayerKnowsSpell(44457)
            local flash = (st.inCombat and st.hasHostileTarget and knowsLB and eligible and not st.aoeMode) and "READY" or nil
            return S.LIVING_BOMB.icon, 0, 0, false, flash, 0, 0
        end

    elseif key == "IGNITE" then
        local d = st.myDebuffs[12654] or st.myDebuffs[S.IGNITE.name]
        if d then
            return S.IGNITE.icon, d.remaining, 0, true, nil, d.expirationTime - d.duration, d.duration
        end
        -- CLEU fallback if Ignite is hidden past the 40-debuff raid cap
        local clExp = st.targetGUID and combatLogIgnite[st.targetGUID]
        if clExp and clExp > st.now then
            local rem = clExp - st.now
            return S.IGNITE.icon, rem, 0, true, nil, clExp - 4.0, 4.0
        end
        return S.IGNITE.icon, 0, 0, false, nil, 0, 0

    elseif key == "IMPROVED_SCORCH" then
        local threshold = ns.db.scorchRefresh or 5
        local activeCrit = self:GetSpellCritDebuff()
        local shouldNag = (ns.db.scorchMode == true)
            and (spec == "FIRE" or spec == "FROSTFIRE")
            and st.needsCritDebuff
            and (not st.aoeMode or st.isBoss)

        if activeCrit then
            local flash = nil
            if shouldNag and activeCrit.hasTimer and activeCrit.remaining < threshold then
                flash = "URGENT"
            end
            local cdStart = (activeCrit.hasTimer and activeCrit.duration > 0) and (activeCrit.expirationTime - activeCrit.duration) or 0
            local cdDur = (activeCrit.hasTimer and activeCrit.duration > 0) and activeCrit.duration or 0
            local dispRem = activeCrit.hasTimer and activeCrit.remaining or 0
            return activeCrit.icon or S.IMPROVED_SCORCH.icon, dispRem, activeCrit.count, true, flash, cdStart, cdDur
        else
            local flash = shouldNag and "URGENT" or nil
            return S.IMPROVED_SCORCH.icon, 0, 0, false, flash, 0, 0
        end

    elseif key == "WINTERS_CHILL" then
        local d = st.anyDebuffs[12579] or st.anyDebuffs[S.WINTERS_CHILL.name]
        if d then
            local cdStart = (d.hasTimer and d.duration > 0) and (d.expirationTime - d.duration) or 0
            local cdDur = (d.hasTimer and d.duration > 0) and d.duration or 0
            return S.WINTERS_CHILL.icon, d.hasTimer and d.remaining or 0, d.count, true, nil, cdStart, cdDur
        end
        return S.WINTERS_CHILL.icon, 0, 0, false, nil, 0, 0

    elseif key == "SLOW" then
        local d = st.anyDebuffs[31589] or st.anyDebuffs[S.SLOW.name]
        if d then
            local cdStart = (d.hasTimer and d.duration > 0) and (d.expirationTime - d.duration) or 0
            local cdDur = (d.hasTimer and d.duration > 0) and d.duration or 0
            return S.SLOW.icon, d.hasTimer and d.remaining or 0, 0, true, nil, cdStart, cdDur
        end
        return S.SLOW.icon, 0, 0, false, nil, 0, 0

    elseif key == "ARCANE_BLAST" then
        local d = self:GetArcaneBlastDebuff()
        if d then
            local stacks = (d.count and d.count > 0) and d.count or 1
            local flash = (stacks >= 4) and "READY" or nil
            local cdStart = (d.hasTimer and d.duration > 0) and (d.expirationTime - d.duration) or 0
            local cdDur = (d.hasTimer and d.duration > 0) and d.duration or 0
            return S.ARCANE_BLAST.icon, d.remaining, stacks, true, flash, cdStart, cdDur
        end
        return S.ARCANE_BLAST.icon, 0, 0, false, nil, 0, 0

    -- === SELF BUFFS & PROCS ===

    elseif key == "HOT_STREAK" then
        local b = st.playerBuffs[48108] or st.playerBuffs[S.HOT_STREAK.name]
        if b then
            return S.HOT_STREAK.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        return S.HOT_STREAK.icon, 0, 0, false, nil, 0, 0

    elseif key == "HEATING_UP" then
        if st.heatingUp then
            return S.HEATING_UP_ICON.icon, 0, 1, true, "READY", 0, 0
        end
        return S.HEATING_UP_ICON.icon, 0, 0, false, nil, 0, 0

    elseif key == "MISSILE_BARRAGE" then
        local b = st.playerBuffs[44401] or st.playerBuffs[S.MISSILE_BARRAGE.name]
        if b then
            return S.MISSILE_BARRAGE.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        return S.MISSILE_BARRAGE.icon, 0, 0, false, nil, 0, 0

    elseif key == "CLEARCASTING" then
        local b = st.playerBuffs[12536] or st.playerBuffs[S.CLEARCASTING.name]
        if b then
            return S.CLEARCASTING.icon, b.remaining, 0, true, "READY", b.expirationTime - b.duration, b.duration
        end
        return S.CLEARCASTING.icon, 0, 0, false, nil, 0, 0

    elseif key == "FINGERS_OF_FROST" then
        local b = self:GetFingersOfFrostBuff()
        if b then
            local stacks = (b.count and b.count > 0) and b.count or 1
            return S.FINGERS_OF_FROST.icon, b.remaining, stacks, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        return S.FINGERS_OF_FROST.icon, 0, 0, false, nil, 0, 0

    elseif key == "BRAIN_FREEZE" then
        local b = st.playerBuffs[57761] or st.playerBuffs[S.BRAIN_FREEZE.name]
        if b then
            return S.BRAIN_FREEZE.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        return S.BRAIN_FREEZE.icon, 0, 0, false, nil, 0, 0

    elseif key == "MAGE_ARMOR" then
        local armorBuff, _, armorMeta = self:GetActiveArmorBuff()
        if armorBuff and armorMeta then
            return armorMeta.icon, armorBuff.remaining, 0, true, nil, 0, 0
        end
        local fallbackIcon = (spec == "ARCANE") and S.MAGE_ARMOR.icon or S.MOLTEN_ARMOR.icon
        return fallbackIcon, 0, 0, false, st.needsArmor and "URGENT" or nil, 0, 0

    elseif key == "FOCUS_MAGIC" then
        local proc = st.playerBuffs[54648] or st.playerBuffs[S.FOCUS_MAGIC_PROC.name]
        if proc and proc.hasTimer and proc.duration and proc.duration <= 15 then
            return S.FOCUS_MAGIC.icon, proc.remaining, 0, true, "PROC", proc.expirationTime - proc.duration, proc.duration
        end
        if self.focusMagicActive then
            return S.FOCUS_MAGIC.icon, 0, 0, true, nil, 0, 0
        end
        return S.FOCUS_MAGIC.icon, 0, 0, false, nil, 0, 0

    elseif key == "PET" then
        if st.hasLivingPet then
            return S.SUMMON_WATER_ELEMENTAL.icon, 0, 0, true, nil, 0, 0
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.SUMMON_WATER_ELEMENTAL.name)
        if cdDur and cdDur > 1.6 and cdRem > 0.1 then
            return S.SUMMON_WATER_ELEMENTAL.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.SUMMON_WATER_ELEMENTAL.icon, 0, 0, false, st.needsPet and "URGENT" or nil, 0, 0

    -- === COOLDOWNS & ITEMS (Tracker-Only for Situational CDs) ===

    elseif key == "ARCANE_POWER" then
        local b = st.playerBuffs[12042] or st.playerBuffs[S.ARCANE_POWER.name]
        if b then
            return S.ARCANE_POWER.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.ARCANE_POWER.name)
        if cdRem > 1.5 then
            return S.ARCANE_POWER.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.ARCANE_POWER.icon, 0, 0, true, nil, 0, 0

    elseif key == "PRESENCE_OF_MIND" then
        local b = st.playerBuffs[12043] or st.playerBuffs[S.PRESENCE_OF_MIND.name]
        if b then
            return S.PRESENCE_OF_MIND.icon, 0, 0, true, "PROC", 0, 0
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.PRESENCE_OF_MIND.name)
        if cdRem > 1.5 then
            return S.PRESENCE_OF_MIND.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.PRESENCE_OF_MIND.icon, 0, 0, true, nil, 0, 0

    elseif key == "ICY_VEINS" then
        local b = st.playerBuffs[12472] or st.playerBuffs[S.ICY_VEINS.name]
        if b then
            return S.ICY_VEINS.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.ICY_VEINS.name)
        if cdRem > 1.5 then
            return S.ICY_VEINS.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.ICY_VEINS.icon, 0, 0, true, nil, 0, 0

    elseif key == "COMBUSTION" then
        local b = st.playerBuffs[28682] or st.playerBuffs[11129] or st.playerBuffs[S.COMBUSTION.name]
        if b then
            return S.COMBUSTION.icon, 0, b.count or 0, true, "PROC", 0, 0
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.COMBUSTION.name)
        if cdRem > 1.5 then
            return S.COMBUSTION.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.COMBUSTION.icon, 0, 0, true, nil, 0, 0

    elseif key == "MIRROR_IMAGE" then
        if self.mirrorImageUntil and self.mirrorImageUntil > st.now then
            local rem = self.mirrorImageUntil - st.now
            return S.MIRROR_IMAGE.icon, rem, 0, true, "PROC", self.mirrorImageUntil - 30.0, 30.0
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.MIRROR_IMAGE.name)
        if cdRem > 1.5 then
            return S.MIRROR_IMAGE.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.MIRROR_IMAGE.icon, 0, 0, true, nil, 0, 0

    elseif key == "EVOCATION" then
        if st.isChanneling and st.castingSpell == S.EVOCATION.name then
            return S.EVOCATION.icon, st.castRemaining, 0, true, "PROC", 0, 0
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.EVOCATION.name)
        if cdRem > 1.5 then
            return S.EVOCATION.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        local flash = (st.inCombat and st.manaPct <= (ns.db.manaThreshold or 35)) and "READY" or nil
        return S.EVOCATION.icon, 0, 0, true, flash, 0, 0

    elseif key == "DEEP_FREEZE" then
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.DEEP_FREEZE.name)
        if cdRem > 1.5 then
            return S.DEEP_FREEZE.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        local canUse = (st.fofStacks > 0)
        return S.DEEP_FREEZE.icon, 0, 0, canUse, (canUse and st.inCombat and st.hasHostileTarget) and "PROC" or nil, 0, 0

    elseif key == "COLD_SNAP" then
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.COLD_SNAP.name)
        if cdRem > 1.5 then
            return S.COLD_SNAP.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.COLD_SNAP.icon, 0, 0, true, nil, 0, 0

    elseif key == "MANA_GEM" then
        local _, charges, icon, cdRem, cdStart, cdDur = self:GetManaGemInfo()
        if charges <= 0 then
            -- No Mana Sapphire in bags: dim icon with 0 charges
            return icon, 0, 0, false, nil, 0, 0
        end
        if cdRem > 1.5 then
            return icon, cdRem, charges, false, nil, cdStart, cdDur
        end
        local gemCut = ns.db.manaGemThreshold or 75
        local flash = (st.inCombat and st.manaPct <= gemCut) and "READY" or nil
        return icon, 0, charges, true, flash, 0, 0

    elseif key == "ENG_GLOVES" then
        if not self.hasEngGloves then
            return nil
        end
        local b = st.playerBuffs[S.HYPERSPEED.name]
        if b then
            return S.HYPERSPEED.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        local start, duration, enabled = GetInventoryItemCooldown("player", 10)
        local icon = S.HYPERSPEED.icon
        if enabled == 0 then
            return icon, 0, 0, false, nil, 0, 0
        end
        if start and start > 0 and duration and duration > 1.5 then
            local rem = (start + duration) - st.now
            if rem > 0 then
                return icon, rem, 0, false, nil, start, duration
            end
        end
        return icon, 0, 0, true, (st.inCombat and st.isBoss) and "READY" or nil, 0, 0

    elseif key == "POTION" then
        local choice = POTION_ITEMS[ns.db.potionChoice] or POTION_ITEMS.SPEED
        local count = GetItemCount(choice.itemID) or 0
        local b = st.playerBuffs[choice.buff.name]

        if b then
            return choice.buff.icon, b.remaining, count, true, "PROC", b.expirationTime - b.duration, b.duration
        end

        local start, duration = GetItemCooldown(choice.itemID)
        if start and start > 0 and duration and duration > 1.5 then
            local rem = (start + duration) - st.now
            if rem > 0 then
                return choice.buff.icon, rem, count, false, nil, start, duration
            end
        end

        local available = (count > 0) and (not st.potionLockedInCombat)
        return choice.buff.icon, 0, count, available, nil, 0, 0

    elseif key == "TRINKET_1" or key == "TRINKET_2" then
        local slotID = (key == "TRINKET_1") and 13 or 14
        local icon = GetInventoryItemTexture("player", slotID) or "Interface\\Icons\\INV_Misc_QuestionMark"
        local start, duration, enabled = GetInventoryItemCooldown("player", slotID)
        if enabled == 0 then
            return icon, 0, 0, false, nil, 0, 0
        end
        if start and start > 0 and duration and duration > 1.5 then
            local rem = (start + duration) - st.now
            if rem > 0 then
                return icon, rem, 0, false, nil, start, duration
            end
        end
        return icon, 0, 0, true, nil, 0, 0

    elseif key == "RACIAL" then
        if not PLAYER_RACIAL then return nil end
        local b = st.playerBuffs[PLAYER_RACIAL.name]
        if b then
            return PLAYER_RACIAL.icon, b.remaining, 0, true, "PROC", b.expirationTime - b.duration, b.duration
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(PLAYER_RACIAL.name)
        if cdRem > 1.5 then
            return PLAYER_RACIAL.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return PLAYER_RACIAL.icon, 0, 0, true, nil, 0, 0

    -- === UTILITY, DEFENSIVES & CONTROL ===

    elseif key == "ICE_BLOCK" then
        local b = st.playerBuffs[45438] or st.playerBuffs[S.ICE_BLOCK.name]
        if b then
            local cdStart = (b.hasTimer and b.duration > 0) and (b.expirationTime - b.duration) or 0
            local cdDur = (b.hasTimer and b.duration > 0) and b.duration or 0
            return S.ICE_BLOCK.icon, b.remaining, 0, true, "PROC", cdStart, cdDur
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.ICE_BLOCK.name)
        if cdRem > 1.5 then
            return S.ICE_BLOCK.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        -- If Cold Snap reset Ice Block CD while Hypothermia (41425) is still active, show lockout timer
        local hypo = st.playerDebuffs[41425] or st.playerDebuffs[S.HYPOTHERMIA.name]
        if hypo and hypo.hasTimer and hypo.remaining > 0.1 then
            local hStart = (hypo.duration > 0) and (hypo.expirationTime - hypo.duration) or 0
            return S.ICE_BLOCK.icon, hypo.remaining, 0, false, nil, hStart, hypo.duration
        end
        return S.ICE_BLOCK.icon, 0, 0, true, nil, 0, 0

    elseif key == "INVISIBILITY" then
        local b = st.playerBuffs[32612] or st.playerBuffs[66] or st.playerBuffs[S.INVISIBILITY.name]
        if b then
            local cdStart = (b.hasTimer and b.duration > 0) and (b.expirationTime - b.duration) or 0
            local cdDur = (b.hasTimer and b.duration > 0) and b.duration or 0
            return S.INVISIBILITY.icon, b.remaining, 0, true, "PROC", cdStart, cdDur
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.INVISIBILITY.name)
        if cdRem > 1.5 then
            return S.INVISIBILITY.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.INVISIBILITY.icon, 0, 0, true, nil, 0, 0

    elseif key == "BLINK" then
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.BLINK.name)
        if cdRem > 1.5 then
            return S.BLINK.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.BLINK.icon, 0, 0, true, nil, 0, 0

    elseif key == "COUNTERSPELL" then
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.COUNTERSPELL.name)
        if cdRem > 1.5 then
            return S.COUNTERSPELL.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.COUNTERSPELL.icon, 0, 0, true, nil, 0, 0

    elseif key == "FROST_NOVA" then
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.FROST_NOVA.name)
        if cdRem > 1.5 then
            return S.FROST_NOVA.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.FROST_NOVA.icon, 0, 0, true, nil, 0, 0

    elseif key == "CONE_OF_COLD" then
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.CONE_OF_COLD.name)
        if cdRem > 1.5 then
            return S.CONE_OF_COLD.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.CONE_OF_COLD.icon, 0, 0, true, nil, 0, 0

    elseif key == "FIRE_WARD" then
        local b = st.playerBuffs[S.FIRE_WARD.name]
        if b then
            local cdStart = (b.hasTimer and b.duration > 0) and (b.expirationTime - b.duration) or 0
            local cdDur = (b.hasTimer and b.duration > 0) and b.duration or 0
            return S.FIRE_WARD.icon, b.remaining, 0, true, "PROC", cdStart, cdDur
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.FIRE_WARD.name)
        if cdRem > 1.5 then
            return S.FIRE_WARD.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.FIRE_WARD.icon, 0, 0, true, nil, 0, 0

    elseif key == "FROST_WARD" then
        local b = st.playerBuffs[S.FROST_WARD.name]
        if b then
            local cdStart = (b.hasTimer and b.duration > 0) and (b.expirationTime - b.duration) or 0
            local cdDur = (b.hasTimer and b.duration > 0) and b.duration or 0
            return S.FROST_WARD.icon, b.remaining, 0, true, "PROC", cdStart, cdDur
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.FROST_WARD.name)
        if cdRem > 1.5 then
            return S.FROST_WARD.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.FROST_WARD.icon, 0, 0, true, nil, 0, 0

    elseif key == "ICE_BARRIER" then
        if not self:PlayerKnowsSpell(11426) then
            return S.ICE_BARRIER.icon, 0, 0, false, nil, 0, 0
        end
        local b = st.playerBuffs[S.ICE_BARRIER.name]
        if b then
            local cdStart = (b.hasTimer and b.duration > 0) and (b.expirationTime - b.duration) or 0
            local cdDur = (b.hasTimer and b.duration > 0) and b.duration or 0
            return S.ICE_BARRIER.icon, b.remaining, 0, true, "PROC", cdStart, cdDur
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.ICE_BARRIER.name)
        if cdRem > 1.5 then
            return S.ICE_BARRIER.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.ICE_BARRIER.icon, 0, 0, true, nil, 0, 0

    elseif key == "DRAGONS_BREATH" then
        if not self:PlayerKnowsSpell(31661) then
            return S.DRAGONS_BREATH.icon, 0, 0, false, nil, 0, 0
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.DRAGONS_BREATH.name)
        if cdRem > 1.5 then
            return S.DRAGONS_BREATH.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.DRAGONS_BREATH.icon, 0, 0, true, nil, 0, 0

    elseif key == "BLAST_WAVE" then
        if not self:PlayerKnowsSpell(11113) then
            return S.BLAST_WAVE.icon, 0, 0, false, nil, 0, 0
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.BLAST_WAVE.name)
        if cdRem > 1.5 then
            return S.BLAST_WAVE.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.BLAST_WAVE.icon, 0, 0, true, nil, 0, 0

    elseif key == "FIRE_BLAST" then
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.FIRE_BLAST.name)
        if cdRem > 1.5 then
            return S.FIRE_BLAST.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.FIRE_BLAST.icon, 0, 0, true, nil, 0, 0

    elseif key == "ARCANE_BARRAGE" then
        if not self:PlayerKnowsSpell(44425) then
            return S.ARCANE_BARRAGE.icon, 0, 0, false, nil, 0, 0
        end
        local cdRem, cdStart, cdDur = self:GetSpellCD(S.ARCANE_BARRAGE.name)
        if cdRem > 1.5 then
            return S.ARCANE_BARRAGE.icon, cdRem, 0, false, nil, cdStart, cdDur
        end
        return S.ARCANE_BARRAGE.icon, 0, 0, true, nil, 0, 0
    end

    return nil
end

-- Called every 0.08s by Core.lua (and immediately on target swap)
function Trackers:Update()
    self:RefreshState()

    if ns.testMode or not ns.UI or not ns.UI.frame or not ns.UI.frame:IsShown() then
        return
    end

    local specSlots = ns.db.trackers and ns.db.trackers[ns.spec]
    if not specSlots then return end

    for i = 1, 12 do
        local key = specSlots[i]
        if key and key ~= "NONE" then
            local icon, rem, stacks, isActive, flash, cdStart, cdDur = self:EvaluateTracker(key)
            ns.UI:SetTrackerSlot(i, icon, rem, stacks, isActive, flash, cdStart, cdDur)
        else
            ns.UI:SetTrackerSlot(i, nil)
        end
    end
end

-- Track Engineering gloves, potion lockout, Mirror Image uptime, Heating Up crits, Ignite, and raid crit debuffs
local tFrame = CreateFrame("Frame", "CLC_MAGE_TrackerEvents")
tFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
tFrame:RegisterEvent("UNIT_INVENTORY_CHANGED")
tFrame:RegisterEvent("SKILL_LINES_CHANGED")
tFrame:RegisterEvent("SPELLS_CHANGED")
tFrame:RegisterEvent("UNIT_PET")
tFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
tFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
tFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
tFrame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")

local playerGUID = nil

tFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_ENTERING_WORLD" or event == "SKILL_LINES_CHANGED" or event == "SPELLS_CHANGED" then
        playerGUID = UnitGUID("player")
        Trackers:CheckEngineeringGloves()

    elseif event == "UNIT_INVENTORY_CHANGED" then
        local unit = ...
        if unit == "player" then
            Trackers:CheckEngineeringGloves()
        end

    elseif event == "UNIT_PET" then
        local unit = ...
        if unit == "player" and not ns.testMode then
            Trackers:Update()
            if ns.Rotation and ns.Rotation.Update then
                ns.Rotation:Update()
            end
        end

    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, spellName = ...
        if unit == "player" then
            if spellName == S.MIRROR_IMAGE.name then
                Trackers.mirrorImageUntil = GetTime() + 30.0
            elseif spellName == S.FOCUS_MAGIC.name then
                Trackers.focusMagicActive = true
            elseif InCombatLockdown() then
                if spellName == S.WILD_MAGIC_BUFF.name or spellName == S.SPEED_BUFF.name then
                    ns.state.potionLockedInCombat = true
                end
            end
        end

    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.state.potionLockedInCombat = false
        Trackers.heatingUp = false
        Trackers.heatingUpTime = 0
        WipeTable(combatLogCritDebuffs)
        WipeTable(combatLogIgnite)

    elseif event == "PLAYER_TARGET_CHANGED" then
        if not ns.testMode then
            Trackers:Update()
        end

    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        -- 3.3.5a CLEU arg order:
        -- 1:timestamp, 2:subEvent, 3:srcGUID, 4:srcName, 5:srcFlags,
        -- 6:dstGUID, 7:dstName, 8:dstFlags, 9:spellId, 10:spellName, 11:spellSchool
        -- SPELL_DAMAGE suffix: 12:amount, 13:overkill, 14:school, 15:resisted, 16:blocked, 17:absorbed, 18:critical
        -- SPELL_AURA_* suffix: 12:auraType, 13:amount
        local _, subEvent, srcGUID, _, _, dstGUID, _, _, spellId, spellName = ...
        if not dstGUID then return end

        if subEvent == "UNIT_DIED" then
            combatLogCritDebuffs[dstGUID] = nil
            combatLogIgnite[dstGUID] = nil
            return
        end

        playerGUID = playerGUID or UnitGUID("player")

        -- Virtual "Heating Up" tracker (1st crit of 2 consecutive crits for Hot Streak)
        if subEvent == "SPELL_DAMAGE" and srcGUID == playerGUID and spellName and HOT_STREAK_SPELLS[spellName] then
            local critical = select(18, ...)
            if critical then
                Trackers.heatingUp = true
                Trackers.heatingUpTime = GetTime()
            else
                Trackers.heatingUp = false
                Trackers.heatingUpTime = 0
            end
            return
        end

        -- Player self aura events (Hot Streak clears virtual Heating Up)
        if dstGUID == playerGUID and (subEvent == "SPELL_AURA_APPLIED" or subEvent == "SPELL_AURA_REFRESH") then
            if spellId == 48108 or spellName == S.HOT_STREAK.name then
                Trackers.heatingUp = false
                Trackers.heatingUpTime = 0
            end
        end

        -- Track player's Ignite debuff timer across the 40-debuff raid cap
        if srcGUID == playerGUID and (spellId == 12654 or spellName == S.IGNITE.name) then
            if subEvent == "SPELL_AURA_APPLIED" or subEvent == "SPELL_AURA_REFRESH" then
                combatLogIgnite[dstGUID] = GetTime() + 4.0
            elseif subEvent == "SPELL_AURA_REMOVED" then
                combatLogIgnite[dstGUID] = nil
            end
        end

        -- Track Focus Magic removal when cast by player
        if srcGUID == playerGUID and subEvent == "SPELL_AURA_REMOVED" and spellId == 54646 then
            Trackers.focusMagicActive = false
        end

        -- Raid-wide +5% Spell Crit debuffs (Improved Scorch / Winter's Chill / Shadow Mastery)
        if subEvent == "SPELL_AURA_APPLIED" or subEvent == "SPELL_AURA_REFRESH" or subEvent == "SPELL_AURA_APPLIED_DOSE" then
            local kind, dur, meta = ClassifySpellCritDebuff(spellId, spellName)
            if kind then
                local entry = combatLogCritDebuffs[dstGUID]
                if not entry then
                    entry = {}
                    combatLogCritDebuffs[dstGUID] = entry
                end
                local amount = select(13, ...)
                entry[kind] = {
                    expTime = GetTime() + dur,
                    duration = dur,
                    icon = meta.icon,
                    name = spellName or meta.name,
                    count = (subEvent == "SPELL_AURA_APPLIED_DOSE" and amount) or 0,
                }
            end
        elseif subEvent == "SPELL_AURA_REMOVED" then
            local kind = ClassifySpellCritDebuff(spellId, spellName)
            if kind and combatLogCritDebuffs[dstGUID] then
                combatLogCritDebuffs[dstGUID][kind] = nil
            end
        end
    end
end)
