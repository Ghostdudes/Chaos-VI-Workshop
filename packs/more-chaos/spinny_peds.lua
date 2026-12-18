local RADIUS, MAX = 100, 60
local peds, nextScan = {}, 0

local function wrap(h)
    while h > math.pi do h = h - 2 * math.pi end
    while h < -math.pi do h = h + 2 * math.pi end
    return h
end

chaos.effect{
    name = "Spinny Peds",
    category = "Peds",
    type = "short",
    desc = "Everyone around you spins like a top.",
    start = function() peds, nextScan = {}, 0 end,
    tick = function(dt)
        local now = chaos.now()
        if now >= nextScan then
            nextScan = now + 0.5
            local me = chaos.player()
            for key, s in pairs(peds) do
                if not s.p:exists() or PED.IS_PED_DEAD_OR_DYING(s.p, true) then
                    peds[key] = nil
                end
            end
            for _, p in ipairs(chaos.pedsWide(RADIUS, MAX)) do
                local key = tostring(p)
                if not peds[key] and p ~= me and p:exists() and not PED.IS_PED_IN_ANY_VEHICLE(p, true, false, false) then
                    peds[key] = {p = p, h = ENTITY.GET_ENTITY_HEADING(p) or 0,
                                 rate = (4 + math.random() * 6) * (math.random(2) == 1 and 1 or -1)}
                end
            end
        end
        for key, s in pairs(peds) do
            if not s.p:exists() or PED.IS_PED_IN_ANY_VEHICLE(s.p, true, false, false) then
                peds[key] = nil
            else
                s.h = wrap(s.h + s.rate * (dt or 0.033))
                ENTITY.SET_ENTITY_HEADING(s.p, s.h)
            end
        end
    end,
    stop = function() peds = {} end,
}
