local addonName, ns = ...
if not ns.isMage then return end

local Rot = ns.Rotation
local RS = Rot.Spells

local Fire = {}
Rot.engines.FIRE = Fire

function Fire:PickNext(sim)
    return Rot:PickFireCore(sim, RS.FIREBALL)
end
