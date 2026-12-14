local addonName, ns = ...
if not ns.isMage then return end

local Rotation = {}
ns.Rotation = Rotation
Rotation.engines = {}
Rotation.lastQueue = {}
Rotation.lastQueuePool = { {}, {}, {} }
Rotation.sim = {}
Rotation.lastKnownGCD = 1.35
Rotation.abDebuffDuration = 8.0

local GetTime = GetTime
local GetSpellInfo = GetSpellInfo
local UnitGUID = UnitGUID
local UnitCastingInfo = UnitCastingInfo
local UnitChannelInfo = UnitChannelInfo
local max = math.max
local min = math.min

local AOE_GRACE_SECONDS = 4.5
local TARGET_AURA_THROTTLE = 0.03 -- 33 Hz cap on target UNIT_AURA bursts in 25-man raids
local lastTargetAuraUpdate = 0

local function SpellMeta(spellID, tag, isHardCast)
    local name, _, icon = GetSpellInfo(spellID)
    return {
        id = spellID,
        name = name or "",
        icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark",
        tag = tag or "",
        isHardCast = isHardCast and true or false,
    }
end

-- Core rotational spell catalog (localized names + icons via GetSpellInfo)
-- Note: Situational CDs (Mirror Image, Combustion, Icy Veins, Arcane Power, Evocation, Mana Sapphire,
-- Engineering Gloves) are strictly tracked in Trackers.lua and excluded from the priority queue.
local RS = {
    -- Arcane
    ARCANE_BLAST           = SpellMeta(30451, "AB",   true),
    ARCANE_MISSILES        = SpellMeta(5143,  "AM",   true),
    ARCANE_BARRAGE         = SpellMeta(44425, "ABAR", false),

    -- Fire / Frostfire
    FIREBALL               = SpellMeta(133,   "FB",   true),
    FROSTFIRE_BOLT         = SpellMeta(44614, "FFB",  true),
    PYROBLAST              = SpellMeta(11366, "PYRO", false), -- Only queued on instant Hot Streak proc
    LIVING_BOMB            = SpellMeta(44457, "LB",   false),
    SCORCH                 = SpellMeta(2948,  "SCR",  true),  -- Only queued when Scorch Mode is enabled

    -- Frost
    FROSTBOLT              = SpellMeta(116,   "FRB",  true),
    ICE_LANCE              = SpellMeta(30455, "IL",   false),
    DEEP_FREEZE            = SpellMeta(44572, "DF",   false),
    SUMMON_WATER_ELEMENTAL = SpellMeta(31687, "PET",  false),

    -- Utility (used for channel awareness, never queued)
    EVOCATION              = SpellMeta(12051, "EVO",  true),

    -- AoE Mode Triggers
    BLIZZARD               = SpellMeta(10,    "AOE",  true),
    FLAMESTRIKE            = SpellMeta(2120,  "AOE",  true),
    ARCANE_EXPLOSION       = SpellMeta(1449,  "AOE",  false),
}
Rotation.Spells = RS

local SINGLE_TARGET_BREAKERS = {
    [RS.ARCANE_BLAST.name]    = true,
    [RS.ARCANE_MISSILES.name] = true,
    [RS.ARCANE_BARRAGE.name]  = true,
    [RS.FIREBALL.name]        = true,
    [RS.FROSTFIRE_BOLT.name]  = true,
    [RS.PYROBLAST.name]       = true,
    [RS.LIVING_BOMB.name]     = true,
    [RS.SCORCH.name]          = true,
    [RS.FROSTBOLT.name]       = true,
    [RS.ICE_LANCE.name]       = true,
    [RS.DEEP_FREEZE.name]     = true,
}

Rotation.hasLivingBomb = false
Rotation.hasArcaneBarrage = false
Rotation.hasDeepFreeze = false
Rotation.hasFrostfireBolt = false
Rotation.hasWaterElemental = false

Rotation.inFlight = {}
Rotation.inFlightTargetGUID = nil
Rotation.aoeModeUntil = 0
Rotation.aoeSpell = nil

local function KnowsSpellMeta(meta)
    return (meta and meta.name and meta.name ~= "" and GetSpellInfo(meta.name) ~= nil) and true or false
end

function Rotation:CheckTalents()
    self.hasLivingBomb = KnowsSpellMeta(RS.LIVING_BOMB)
    self.hasArcaneBarrage = KnowsSpellMeta(RS.ARCANE_BARRAGE)
    self.hasDeepFreeze = KnowsSpellMeta(RS.DEEP_FREEZE)
    self.hasFrostfireBolt = KnowsSpellMeta(RS.FROSTFIRE_BOLT)
    self.hasWaterElemental = KnowsSpellMeta(RS.SUMMON_WATER_ELEMENTAL)
end

function Rotation:GetCastTime(spell)
    if not spell or not spell.name or spell.name == "" then
        return 0
    end
    local _, _, _, _, _, _, castMS = GetSpellInfo(spell.name)
    if castMS and castMS > 0 then
        return castMS / 1000
    end
    return 0
end

function Rotation:GetManaCost(spell)
    if not spell or not spell.name or spell.name == "" then
        return 0
    end
    local _, _, _, cost = GetSpellInfo(spell.name)
    return cost or 0
end

-- Scorch is a baseline 1.5s cast unaffected by talent cast-time reductions, making it an exact haste-scaled GCD probe.
-- Under Presence of Mind, Scorch reports 0ms cast time; fall back to live GCD duration or last cached valid GCD.
function Rotation:GetGCD()
    local scorchCast = self:GetCastTime(RS.SCORCH)
    if scorchCast and scorchCast > 0 then
        if scorchCast < 1.0 then scorchCast = 1.0 end
        if scorchCast > 1.5 then scorchCast = 1.5 end
        self.lastKnownGCD = scorchCast
        return scorchCast
    end

    if ns.Trackers and ns.Spells and ns.Spells.ARCANE_INTELLECT then
        local _, _, gcdDur = ns.Trackers:GetSpellCD(ns.Spells.ARCANE_INTELLECT.name)
        if gcdDur and gcdDur >= 1.0 and gcdDur <= 1.5 then
            self.lastKnownGCD = gcdDur
            return gcdDur
        end
    end

    return self.lastKnownGCD or 1.35
end

-- Determine whether a cast spell should trigger AoE Mode
-- Blizzard & Flamestrike always trigger; Arcane Explosion triggers for Arcane (or all specs if option enabled)
function Rotation:GetAoETrigger(spellName, spec)
    if not spellName or spellName == "" then
        return nil
    end
    if spellName == RS.BLIZZARD.name then
        return RS.BLIZZARD
    elseif spellName == RS.FLAMESTRIKE.name then
        return RS.FLAMESTRIKE
    elseif spellName == RS.ARCANE_EXPLOSION.name then
        spec = spec or ns.spec
        if spec == "ARCANE" or (ns.db and ns.db.arcaneExplosionAoEAllSpecs) then
            return RS.ARCANE_EXPLOSION
        end
    end
    return nil
end

-- Living Bomb eligibility:
-- Must be talented; if TTD is unknown (nil), safe to cast; if TTD is known, require >= livingBombMinTTD (default 12s)
function Rotation:CanCastLivingBomb(sim)
    if not self.hasLivingBomb then
        return false
    end
    if sim.targetTTD == nil then
        return true
    end
    local projectedTTD = sim.targetTTD - (sim.timeOffset or 0)
    if ns.BossDetect and ns.BossDetect.IsLivingBombEligible then
        return ns.BossDetect:IsLivingBombEligible(projectedTTD)
    end
    local minTTD = (ns.db and ns.db.livingBombMinTTD) or 12
    return (projectedTTD >= minTTD)
end

-- Shared Fire / Frostfire core priority engine:
-- 1. Instant Pyroblast on Hot Streak proc (highest priority so incoming crits don't overwrite proc)
-- 2. Living Bomb when talented, missing on target, and TTD is unknown or >= 12s (never clipped early)
-- 3. Scorch ONLY when Scorch Mode is explicitly enabled, on bosses/encounter adds, below refresh cutoff
-- 4. Primary nuke filler (Fireball for FIRE, Frostfire Bolt for FROSTFIRE)
function Rotation:PickFireCore(sim, fillerSpell)
    if sim.hotStreakRem > 0.1 then
        return RS.PYROBLAST, "PROC", "hot_streak"
    end

    if sim.livingBombRem <= 0.1 and self:CanCastLivingBomb(sim) then
        return RS.LIVING_BOMB, "READY", "living_bomb"
    end

    if ns.db.scorchMode and sim.needsCritDebuff then
        local scorchCut = ns.db.scorchRefresh or 5
        if sim.critDebuffRem < scorchCut then
            local flash = (sim.critDebuffRem <= 2.5) and "URGENT" or "READY"
            return RS.SCORCH, flash, "scorch_mode"
        end
    end

    return fillerSpell, nil, "filler"
end

-- Check whether AoE Mode is currently active (Blizzard / Flamestrike / Arcane Explosion)
function Rotation:IsAoEModeActive(now)
    now = now or GetTime()
    local st = ns.state
    local activeTrigger = self:GetAoETrigger(st.castingSpell, ns.spec)
    if activeTrigger then
        self.aoeSpell = activeTrigger
        self.aoeModeUntil = now + AOE_GRACE_SECONDS
        st.aoeMode = true
        st.aoeSpell = self.aoeSpell
        return true
    end
    if self.aoeModeUntil and self.aoeModeUntil > now and self.aoeSpell then
        st.aoeMode = true
        st.aoeSpell = self.aoeSpell
        return true
    end
    self.aoeModeUntil = 0
    self.aoeSpell = nil
    st.aoeMode = false
    st.aoeSpell = nil
    return false
end

-- Evaluate critical overrides while AoE Mode is active
function Rotation:PickAoENext(sim, spec)
    -- Only break AoE standby for Boss Scorch maintenance when Scorch Mode is explicitly enabled
    if ns.db.scorchMode and (spec == "FIRE" or spec == "FROSTFIRE") and sim.isBoss then
        local scorchCut = ns.db.scorchRefresh or 5
        if sim.critDebuffRem < scorchCut then
            local flash = (sim.critDebuffRem <= 2.5) and "URGENT" or "READY"
            return RS.SCORCH, flash, "aoe_boss_scorch"
        end
    end

    -- Calm AoE standby (no flash)
    return self.aoeSpell or RS.BLIZZARD, "NONE", "aoe_standby"
end

function Rotation:AdvanceSim(sim, dt)
    if not dt or dt <= 0 then return end
    sim.timeOffset = sim.timeOffset + dt

    local function dec(v)
        v = (v or 0) - dt
        return (v > 0) and v or 0
    end

    sim.livingBombRem     = dec(sim.livingBombRem)
    sim.critDebuffRem     = dec(sim.critDebuffRem)
    sim.hotStreakRem      = dec(sim.hotStreakRem)
    sim.arcaneBlastRem    = dec(sim.arcaneBlastRem)
    sim.missileBarrageRem = dec(sim.missileBarrageRem)
    sim.arcaneBarrageCD   = dec(sim.arcaneBarrageCD)
    sim.fofRem            = dec(sim.fofRem)
    sim.brainFreezeRem    = dec(sim.brainFreezeRem)
    sim.deepFreezeCD      = dec(sim.deepFreezeCD)

    if sim.arcaneBlastRem <= 0 then sim.arcaneBlastStacks = 0 end
    if sim.fofRem <= 0 then sim.fofStacks = 0 end
end

function Rotation:ApplySpellOutcome(sim, spell, spec, isFromCurrentCast)
    if not spell then return end

    local castTime = 0
    local gcd = sim.gcd

    if isFromCurrentCast then
        castTime = sim.currentCastRemaining
        self:AdvanceSim(sim, castTime)
    else
        if spell == RS.PYROBLAST and sim.hotStreakRem > 0.1 then
            castTime = 0
        elseif spell == RS.FROSTFIRE_BOLT and spec == "FROST" and sim.brainFreezeRem > 0.1 then
            castTime = 0
        elseif spell == RS.FIREBALL and spec == "FROST" and sim.brainFreezeRem > 0.1 then
            castTime = 0
        elseif spell == RS.ARCANE_MISSILES then
            -- Missile Barrage cuts Arcane Missiles channel in half (~2.5s base, scaled by haste)
            local baseChan = (sim.missileBarrageRem > 0.1) and 2.5 or 5.0
            castTime = baseChan * (gcd / 1.5)
        elseif spell == RS.ARCANE_BLAST then
            -- In WotLK 3.3.5a, Arcane Blast stacks scale damage & mana cost only (never cast time)
            castTime = self:GetCastTime(spell)
            if castTime <= 0 then castTime = 2.0 end
        else
            castTime = self:GetCastTime(spell)
        end

        local step = max(castTime, gcd)
        self:AdvanceSim(sim, step)
    end

    -- Project mana consumption (scaling Arcane Blast cost with simulated stacks)
    if spell == RS.EVOCATION then
        sim.manaPct = min(100, sim.manaPct + 60)
    else
        local cost = self:GetManaCost(spell)
        if spell == RS.ARCANE_BLAST and cost > 0 then
            local realMult = 1 + (1.75 * sim.realArcaneBlastStacks)
            local simMult = 1 + (1.75 * sim.arcaneBlastStacks)
            cost = cost * (simMult / realMult)
        end
        if sim.manaMax > 0 and cost > 0 then
            sim.manaPct = max(0, sim.manaPct - (cost / sim.manaMax) * 100)
        end
    end

    -- Track whether the spell was a hard cast (used for Frost FoF Shatter weaving)
    if (spell == RS.FROSTFIRE_BOLT or spell == RS.FIREBALL) and spec == "FROST" and sim.brainFreezeRem > 0.1 and not isFromCurrentCast then
        sim.lastWasHardCast = false
    else
        sim.lastWasHardCast = spell.isHardCast
    end

    -- Apply spell-specific buff/debuff/cooldown effects
    if spell == RS.SUMMON_WATER_ELEMENTAL then
        sim.needsPet = false
        sim.hasLivingPet = true

    elseif spell == RS.ARCANE_BLAST then
        sim.arcaneBlastStacks = min(4, sim.arcaneBlastStacks + 1)
        sim.arcaneBlastRem = self.abDebuffDuration or 8.0

    elseif spell == RS.ARCANE_MISSILES then
        sim.arcaneBlastStacks = 0
        sim.arcaneBlastRem = 0
        sim.missileBarrageRem = 0

    elseif spell == RS.ARCANE_BARRAGE then
        sim.arcaneBlastStacks = 0
        sim.arcaneBlastRem = 0
        sim.arcaneBarrageCD = 3.0

    elseif spell == RS.PYROBLAST then
        sim.hotStreakRem = 0

    elseif spell == RS.LIVING_BOMB then
        sim.livingBombRem = 12.0

    elseif spell == RS.SCORCH then
        sim.critDebuffRem = 30.0

    elseif spell == RS.DEEP_FREEZE then
        sim.deepFreezeCD = 30.0
        if sim.fofStacks > 0 then
            sim.fofStacks = sim.fofStacks - 1
            if sim.fofStacks == 0 then sim.fofRem = 0 end
        end

    elseif spell == RS.ICE_LANCE then
        if sim.fofStacks > 0 then
            sim.fofStacks = sim.fofStacks - 1
            if sim.fofStacks == 0 then sim.fofRem = 0 end
        end

    elseif spell == RS.FROSTFIRE_BOLT or spell == RS.FIREBALL then
        if spec == "FROST" and sim.brainFreezeRem > 0.1 then
            sim.brainFreezeRem = 0
            if sim.fofStacks > 0 then
                sim.fofStacks = sim.fofStacks - 1
                if sim.fofStacks == 0 then sim.fofRem = 0 end
            end
        end

    elseif spell == RS.FROSTBOLT then
        -- Decrement down to 1 charge on both in-progress and simulated Frostbolts so the final FoF charge
        -- is ready for an instant Shatter weave (Deep Freeze / Brain Freeze FFB / Ice Lance) right behind it
        if sim.fofStacks > 1 then
            sim.fofStacks = sim.fofStacks - 1
        end
    end
end

function Rotation:BuildSimState(spec)
    local st = ns.state
    local S = ns.Spells
    local now = st.now

    -- Unified +5% Spell Crit debuff check (Improved Scorch / Winter's Chill / optional Warlock SM)
    local critEntry = ns.Trackers:GetSpellCritDebuff()
    local critRem = 0
    if critEntry then
        critRem = critEntry.hasTimer and (critEntry.remaining or 0) or 30
    end

    local lbDebuff = st.myDebuffs[S.LIVING_BOMB.name]
    local hsBuff = st.playerBuffs[48108] or st.playerBuffs[S.HOT_STREAK.name]
    local mbBuff = st.playerBuffs[44401] or st.playerBuffs[S.MISSILE_BARRAGE.name]
    local bfBuff = st.playerBuffs[57761] or st.playerBuffs[S.BRAIN_FREEZE.name]
    local fofBuff = ns.Trackers:GetFingersOfFrostBuff()
    local abDebuff = ns.Trackers:GetArcaneBlastDebuff()

    local abStacks = abDebuff and (abDebuff.count > 0 and abDebuff.count or 1) or 0
    local abRem = abDebuff and abDebuff.remaining or 0
    if abDebuff and abDebuff.duration and abDebuff.duration > 0 then
        self.abDebuffDuration = abDebuff.duration
    end
    local fofStacks = fofBuff and (fofBuff.count > 0 and fofBuff.count or 1) or 0
    local fofRem = fofBuff and fofBuff.remaining or 0

    local abarrCD, _, abarrDur = ns.Trackers:GetSpellCD(S.ARCANE_BARRAGE.name)
    local dfCD, _, dfDur = ns.Trackers:GetSpellCD(S.DEEP_FREEZE.name)

    local sim = self.sim
    sim.timeOffset = 0
    sim.gcd = self:GetGCD()
    sim.inCombat = st.inCombat
    sim.targetHP = st.targetHP
    sim.targetTTD = st.targetTTD
    sim.isBoss = st.isBoss
    sim.isEncounterAdd = st.isEncounterAdd
    sim.needsCritDebuff = st.needsCritDebuff
    sim.hasLivingPet = st.hasLivingPet
    sim.needsPet = st.needsPet
    sim.manaPct = st.manaPct
    sim.manaMax = st.manaMax
    sim.isChanneling = st.isChanneling
    sim.currentCastRemaining = st.castRemaining
    sim.lastWasHardCast = false

    -- Arcane state
    sim.arcaneBlastStacks = abStacks
    sim.realArcaneBlastStacks = abStacks
    sim.arcaneBlastRem = abRem
    sim.missileBarrageRem = mbBuff and mbBuff.remaining or 0
    sim.arcaneBarrageCD = (abarrDur and abarrDur > 1.6) and abarrCD or 0
    sim.arcanePowerActive = st.arcanePowerActive
    sim.icyVeinsActive = st.icyVeinsActive

    -- Fire / Frostfire state
    sim.livingBombRem = lbDebuff and lbDebuff.remaining or 0
    sim.critDebuffRem = critRem
    sim.hotStreakRem = hsBuff and hsBuff.remaining or 0
    sim.heatingUp = st.heatingUp

    -- Frost state
    sim.fofStacks = fofStacks
    sim.fofRem = fofRem
    sim.brainFreezeRem = bfBuff and bfBuff.remaining or 0
    sim.deepFreezeCD = (dfDur and dfDur > 1.6) and dfCD or 0

    -- Apply projectile in-flight / server aura-sync guards for the active target
    local targetGUID = UnitGUID("target")
    if targetGUID and targetGUID == self.inFlightTargetGUID then
        if self.inFlight.LIVING_BOMB and self.inFlight.LIVING_BOMB > now and sim.livingBombRem <= 0.1 then
            sim.livingBombRem = 12.0
        end
        if self.inFlight.SCORCH and self.inFlight.SCORCH > now and sim.critDebuffRem < 25 then
            sim.critDebuffRem = 30.0
        end
        if self.inFlight.PYROBLAST and self.inFlight.PYROBLAST > now then
            sim.hotStreakRem = 0
        end
        if self.inFlight.ARCANE_BARRAGE and self.inFlight.ARCANE_BARRAGE > now then
            sim.arcaneBlastStacks = 0
            sim.arcaneBlastRem = 0
        end
        if self.inFlight.FROSTBOLT and self.inFlight.FROSTBOLT > now and sim.fofStacks > 0 then
            sim.lastWasHardCast = true
        end
        if self.inFlight.DEEP_FREEZE and self.inFlight.DEEP_FREEZE > now then
            if sim.deepFreezeCD < 1.0 then sim.deepFreezeCD = 30.0 end
        end
        if self.inFlight.ICE_LANCE and self.inFlight.ICE_LANCE > now and sim.fofStacks > 0 then
            sim.fofStacks = sim.fofStacks - 1
            if sim.fofStacks == 0 then sim.fofRem = 0 end
        end
    end

    -- Project current cast or channel completion forward before filling Queue Slots 1..3
    if st.castingSpell and not st.isChanneling and st.castRemaining > 0.05 then
        local activeSpell = nil
        for _, sp in pairs(RS) do
            if sp.name == st.castingSpell then
                activeSpell = sp
                break
            end
        end
        if activeSpell then
            self:ApplySpellOutcome(sim, activeSpell, spec, true)
        else
            self:AdvanceSim(sim, st.castRemaining)
            sim.lastWasHardCast = true
        end
    elseif st.castingSpell and st.isChanneling and st.castRemaining > 0.05 then
        if st.castingSpell == RS.ARCANE_MISSILES.name then
            self:ApplySpellOutcome(sim, RS.ARCANE_MISSILES, spec, true)
        elseif st.castingSpell == RS.EVOCATION.name then
            self:ApplySpellOutcome(sim, RS.EVOCATION, spec, true)
        end
    elseif not st.isChanneling and st.gcdRemaining > 0.05 then
        self:AdvanceSim(sim, st.gcdRemaining)
    end

    return sim
end

function Rotation:ResolvePrimaryFlash(suggestedFlash, spell)
    local st = ns.state
    if suggestedFlash == "NONE" then
        return nil
    end
    if not st.inCombat and not st.hasHostileTarget then
        return nil
    end

    -- Never flash aggressively to clip an active Arcane Missiles or Evocation channel
    if st.isChanneling then
        if st.castingSpell == RS.ARCANE_MISSILES.name or st.castingSpell == RS.EVOCATION.name then
            if st.castRemaining > 0.45 then
                return nil
            end
        end
    end

    if suggestedFlash == "URGENT" or suggestedFlash == "PROC" then
        return suggestedFlash
    end

    if st.castingSpell and not st.isChanneling and st.castRemaining > 0.50 then
        return nil
    end

    if st.inCombat then
        return suggestedFlash or "READY"
    end

    return suggestedFlash
end

function Rotation:Update()
    if ns.testMode or not ns.UI or not ns.UI.frame or not ns.UI.frame:IsShown() then
        return
    end

    local st = ns.state
    local spec = ns.spec or "FIRE"
    local aoeActive = self:IsAoEModeActive(st.now)
    local showFrostPet = (spec == "FROST") and (ns.db.frostTrackPetAlert ~= false) and st.needsPet

    -- Out of combat with no hostile target: keep priority queue clean
    -- (In combat as Frost with summonable Water Elemental missing, still surface summon!)
    if not st.hasHostileTarget and not (st.inCombat and showFrostPet) then
        for i = 1, 3 do
            ns.UI:SetPrioritySlot(i, nil)
            self.lastQueue[i] = nil
        end
        return
    end

    local engine = self.engines[spec]
    if not engine or not engine.PickNext then
        return
    end

    local sim = self:BuildSimState(spec)
    local aoeStandbyShown = false

    for slot = 1, 3 do
        if aoeStandbyShown then
            ns.UI:SetPrioritySlot(slot, nil)
            self.lastQueue[slot] = nil
        else
            local spell, flashHint, reason

            -- Top-priority override (Frost only): Summon Water Elemental when off CD & missing
            if spec == "FROST" and ns.db.frostTrackPetAlert ~= false and sim.needsPet then
                spell, flashHint, reason = RS.SUMMON_WATER_ELEMENTAL, "URGENT", "missing_pet"
            elseif not st.hasHostileTarget then
                spell = nil
            elseif aoeActive then
                spell, flashHint, reason = self:PickAoENext(sim, spec)
                if reason == "aoe_standby" then
                    aoeStandbyShown = true
                end
            else
                spell, flashHint, reason = engine:PickNext(sim, slot)
            end

            if spell then
                local _, cdStart, cdDur = ns.Trackers:GetSpellCD(spell.name)
                local flashMode = nil
                if slot == 1 then
                    flashMode = self:ResolvePrimaryFlash(flashHint, spell)
                elseif slot == 2 and (flashHint == "URGENT" or flashHint == "PROC") then
                    flashMode = flashHint
                end
                ns.UI:SetPrioritySlot(slot, spell.icon, flashMode, cdStart, cdDur, spell.tag)
                local q = self.lastQueuePool[slot]
                q.tag = spell.tag
                q.name = spell.name
                q.reason = reason or "rotation"
                self.lastQueue[slot] = q
                if not aoeStandbyShown then
                    self:ApplySpellOutcome(sim, spell, spec, false)
                end
            else
                ns.UI:SetPrioritySlot(slot, nil)
                self.lastQueue[slot] = nil
            end
        end
    end
end

function Rotation:HandlePlayerCastSignal(spellName)
    if not spellName or spellName == "" then return end
    local now = GetTime()

    local aoeMeta = self:GetAoETrigger(spellName, ns.spec)
    if aoeMeta then
        self.aoeSpell = aoeMeta
        self.aoeModeUntil = now + AOE_GRACE_SECONDS
        return
    end

    if self.aoeModeUntil and self.aoeModeUntil > now and SINGLE_TARGET_BREAKERS[spellName] then
        -- Keep AoE Mode active when weaving Scorch to refresh boss +5% crit in Scorch Mode
        if spellName == RS.SCORCH.name and ns.db.scorchMode and ns.state.isBoss then
            local scorchCut = (ns.db and ns.db.scorchRefresh) or 5
            local critEntry = ns.Trackers and ns.Trackers:GetSpellCritDebuff()
            local critRem = 0
            if critEntry then
                critRem = critEntry.hasTimer and (critEntry.remaining or 0) or 30
            end
            if critRem < scorchCut then
                self.aoeModeUntil = now + AOE_GRACE_SECONDS
                return
            end
        end
        -- Any other single-target spell breaks out of AoE Mode immediately
        self.aoeModeUntil = 0
        self.aoeSpell = nil
    end
end

local function WipeInFlight()
    for k in pairs(Rotation.inFlight) do
        Rotation.inFlight[k] = nil
    end
end

local rFrame = CreateFrame("Frame", "CLC_MAGE_RotationEvents")
rFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
rFrame:RegisterEvent("PLAYER_TALENT_UPDATE")
rFrame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
rFrame:RegisterEvent("SPELLS_CHANGED")
rFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
rFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
rFrame:RegisterEvent("UNIT_AURA")
rFrame:RegisterEvent("UNIT_SPELLCAST_START")
rFrame:RegisterEvent("UNIT_SPELLCAST_STOP")
rFrame:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
rFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
rFrame:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
rFrame:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")

rFrame:SetScript("OnEvent", function(_, event, unit, spellName)
    if event == "PLAYER_ENTERING_WORLD"
        or event == "PLAYER_TALENT_UPDATE"
        or event == "ACTIVE_TALENT_GROUP_CHANGED"
        or event == "SPELLS_CHANGED" then
        Rotation:CheckTalents()

    elseif event == "PLAYER_REGEN_ENABLED" then
        Rotation.aoeModeUntil = 0
        Rotation.aoeSpell = nil
        ns.state.aoeMode = false
        ns.state.aoeSpell = nil
        WipeInFlight()

    elseif event == "PLAYER_TARGET_CHANGED" then
        WipeInFlight()
        lastTargetAuraUpdate = 0
        Rotation.inFlightTargetGUID = UnitGUID("target")
        if not ns.testMode and ns.Trackers then
            ns.Trackers:Update()
            Rotation:Update()
        end

    elseif event == "UNIT_AURA" then
        if ns.testMode or not ns.Trackers then return end
        if unit == "player" then
            ns.Trackers:Update()
            Rotation:Update()
        elseif unit == "target" then
            local now = GetTime()
            if (now - lastTargetAuraUpdate) >= TARGET_AURA_THROTTLE then
                lastTargetAuraUpdate = now
                ns.Trackers:Update()
                Rotation:Update()
            end
        end

    elseif unit == "player" then

        if event == "UNIT_SPELLCAST_START" then
            local activeName = (spellName and spellName ~= "") and spellName or UnitCastingInfo("player")
            Rotation:HandlePlayerCastSignal(activeName)

        elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
            local activeName = (spellName and spellName ~= "") and spellName or UnitChannelInfo("player")
            Rotation:HandlePlayerCastSignal(activeName)

        elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
            -- Refresh grace window as Blizzard channel finishes
            if Rotation.aoeSpell and Rotation.aoeModeUntil > 0 then
                Rotation.aoeModeUntil = GetTime() + AOE_GRACE_SECONDS
            end

        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            local now = GetTime()
            Rotation:HandlePlayerCastSignal(spellName)
            Rotation.inFlightTargetGUID = UnitGUID("target")

            if spellName == RS.LIVING_BOMB.name then
                Rotation.inFlight.LIVING_BOMB = now + 0.65
            elseif spellName == RS.SCORCH.name then
                Rotation.inFlight.SCORCH = now + 0.85
            elseif spellName == RS.PYROBLAST.name then
                Rotation.inFlight.PYROBLAST = now + 0.55
            elseif spellName == RS.FIREBALL.name then
                Rotation.inFlight.FIREBALL = now + 1.35
            elseif spellName == RS.FROSTFIRE_BOLT.name then
                Rotation.inFlight.FROSTFIRE_BOLT = now + 1.35
            elseif spellName == RS.FROSTBOLT.name then
                Rotation.inFlight.FROSTBOLT = now + 1.25
            elseif spellName == RS.ICE_LANCE.name then
                Rotation.inFlight.ICE_LANCE = now + 0.50
            elseif spellName == RS.DEEP_FREEZE.name then
                Rotation.inFlight.DEEP_FREEZE = now + 0.60
            elseif spellName == RS.ARCANE_BARRAGE.name then
                Rotation.inFlight.ARCANE_BARRAGE = now + 0.55
            end
        end

        if not ns.testMode and ns.Trackers then
            ns.Trackers:RefreshState()
            Rotation:Update()
        end
    end
end)
