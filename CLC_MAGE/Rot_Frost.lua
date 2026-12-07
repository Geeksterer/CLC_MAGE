local addonName, ns = ...
if not ns.isMage then return end

local Rot = ns.Rotation
local RS = Rot.Spells

local Frost = {}
Rot.engines.FROST = Frost

function Frost:PickNext(sim)
    local bfSpell = Rot.hasFrostfireBolt and RS.FROSTFIRE_BOLT or RS.FIREBALL

    -- 1. Deep Freeze on Fingers of Frost (high-damage nuke on stun-immune raid bosses)
    if Rot.hasDeepFreeze and sim.deepFreezeCD <= 0.1 and sim.fofStacks > 0 then
        return RS.DEEP_FREEZE, "PROC", "deep_freeze"
    end

    -- 2. Rescue an expiring Brain Freeze proc before it falls off
    if sim.brainFreezeRem > 0.1 and sim.brainFreezeRem <= 3.0 then
        return bfSpell, "PROC", "bf_expiring"
    end

    -- 3. Final Fingers of Frost charge Shatter Weave (Frostbolt -> instant BF FFB or Ice Lance)
    if sim.fofStacks == 1 and sim.lastWasHardCast then
        if sim.brainFreezeRem > 0.1 then
            return bfSpell, "PROC", "shatter_bf"
        end
        return RS.ICE_LANCE, "PROC", "shatter_il"
    end

    -- 4. Spend Brain Freeze (hold 1 cast only if we can line it up with a 1-charge FoF Frostbolt Shatter weave)
    if sim.brainFreezeRem > 0.1 then
        if sim.fofStacks == 1 and not sim.lastWasHardCast and sim.brainFreezeRem > 3.5 then
            return RS.FROSTBOLT, "READY", "setup_shatter_bf"
        end
        return bfSpell, "PROC", "brain_freeze"
    end

    -- 5. Core Frostbolt filler (builds Winter's Chill, procs Fingers of Frost & Brain Freeze)
    return RS.FROSTBOLT, nil, "filler"
end
