local addonName, ns = ...
if not ns.isMage then return end

local Rot = ns.Rotation
local RS = Rot.Spells

local FFB = {}
Rot.engines.FROSTFIRE = FFB

function FFB:PickNext(sim)
    local filler = Rot.hasFrostfireBolt and RS.FROSTFIRE_BOLT or RS.FIREBALL
    return Rot:PickFireCore(sim, filler)
end
