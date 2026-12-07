local addonName, ns = ...
if not ns.isMage then return end

local Rot = ns.Rotation
local RS = Rot.Spells

local Arcane = {}
Rot.engines.ARCANE = Arcane

function Arcane:PickNext(sim)
    local manaFloor = ns.db.manaThreshold or 35
    local conserveStacks = ns.db.arcaneConserveStacks or 4
    local burnTTD = ns.db.arcaneBurnTTD or 45

    local projectedTTD = (sim.targetTTD ~= nil) and (sim.targetTTD - (sim.timeOffset or 0)) or nil
    local isFinalBurn = sim.isBoss and (projectedTTD ~= nil) and (projectedTTD <= burnTTD)
    local isCooldownBurn = sim.arcanePowerActive or sim.icyVeinsActive

    -- 1. Save an expiring Missile Barrage proc before it drops
    if sim.missileBarrageRem > 0.1 and sim.missileBarrageRem <= 2.8 then
        return RS.ARCANE_MISSILES, "PROC", "mb_expiring"
    end

    -- 2. At 4 Arcane Blast stacks with Missile Barrage ready -> clear with fast Arcane Missiles (peak WotLK DPS)
    if sim.arcaneBlastStacks >= 4 and sim.missileBarrageRem > 0.1 then
        return RS.ARCANE_MISSILES, "PROC", "mb_am_4stack"
    end

    -- 3. Final Boss Burn / Active Cooldown Burn (when mana permits):
    --    Keep pressing Arcane Blast up to 4 stacks, clearing only on Missile Barrage procs.
    if (isFinalBurn or isCooldownBurn) and sim.manaPct > 15 then
        return RS.ARCANE_BLAST, (sim.arcaneBlastStacks >= 4 and "READY" or nil), "burn_ab"
    end

    -- 4. Conserve Phase (mana at or below conserve floor):
    --    Clear Arcane Blast stacks at the configured cap (3 or 4) to stabilize mana until Evocation / Mana Gem.
    if sim.manaPct <= manaFloor then
        local cap = conserveStacks
        if sim.manaPct <= 15 then
            cap = (cap > 2) and 2 or cap
        elseif sim.manaPct <= 22 and cap > 3 then
            cap = 3
        end

        if sim.arcaneBlastStacks >= cap then
            if sim.missileBarrageRem > 0.1 then
                return RS.ARCANE_MISSILES, "PROC", "conserve_mb_am"
            end
            if sim.manaPct <= 10 and Rot.hasArcaneBarrage and sim.arcaneBarrageCD <= 0.1 then
                return RS.ARCANE_BARRAGE, "READY", "oom_abarr"
            end
            return RS.ARCANE_MISSILES, "READY", "conserve_am_clear"
        end
    end

    -- 5. Sustained Rotation (above conserve floor):
    --    Build to 4 stacks of Arcane Blast; at 4 stacks with no Missile Barrage,
    --    continue casting AB until MB procs (or clear via AM if dropping near floor).
    if sim.arcaneBlastStacks >= 4 and sim.manaPct <= (manaFloor + 12) then
        return RS.ARCANE_MISSILES, "READY", "sustained_am_clear"
    end

    return RS.ARCANE_BLAST, nil, "ab_stack"
end
