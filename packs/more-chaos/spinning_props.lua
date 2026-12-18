local RATE = 6
local spinning, woken, nextScan, fixed, check, nextLog, turned = {}, {}, 0, {}, {}, 0, 0

local function loose(o)
    return o:exists() and not ENTITY.IS_ENTITY_ATTACHED(o) and (ENTITY.IS_ENTITY_VISIBLE(o) or not ENTITY.IS_ENTITY_A_MISSION_ENTITY(o))
end

local function fix(key, o)
    local r = ENTITY.GET_ENTITY_ROTATION(o, 2)
    local degrees = math.abs(r.x) > 6.4 or math.abs(r.y) > 6.4 or math.abs(r.z) > 6.4
    fixed[key] = {o = o, base = r, angle = 0, scale = degrees and 180 / math.pi or 1}
    turned = turned + 1
end

chaos.effect{
    name = "Spinning Props",
    category = "Props",
    type = "short",
    desc = "Every object around you spins like a top.",
    start = function() spinning, woken, nextScan, fixed, check, nextLog, turned = {}, {}, 0, {}, {}, 0, 0 end,
    tick = function(dt)
        local now = chaos.now()
        if now >= nextScan then
            nextScan = now + 0.5
            for key, c in pairs(check) do
                if c.o:exists() and not fixed[key] then
                    local d = math.abs((ENTITY.GET_ENTITY_HEADING(c.o) - c.h + 180) % 360 - 180)
                    if d < 10 then fix(key, c.o) end
                end
            end
            check = {}
            spinning = chaos.objects(100, 200)
            for _, o in ipairs(spinning) do
                local key = tostring(o)
                if not woken[key] and not fixed[key] and loose(o) then
                    woken[key] = true
                    if ENTITY.IS_ENTITY_STATIC(o) then
                        fix(key, o)
                    else
                        ENTITY.FREEZE_ENTITY_POSITION(o, false)
                        ENTITY.SET_ENTITY_DYNAMIC(o, true)
                        PHYSICS.ACTIVATE_PHYSICS(o)
                        check[key] = {o = o, h = ENTITY.GET_ENTITY_HEADING(o)}
                    end
                end
            end
        end
        if now >= nextLog then
            nextLog = now + 5
            if turned > 0 then chaos.log("Spinning Props: " .. turned .. " fixed props turned by hand") end
            turned = 0
        end
        local spin = chaos.vec(0, 0, RATE)
        for _, o in ipairs(spinning) do
            if not fixed[tostring(o)] and loose(o) then ENTITY.SET_ENTITY_ANGULAR_VELOCITY(o, spin) end
        end
        for key, f in pairs(fixed) do
            if f.o:exists() then
                f.angle = (f.angle + RATE * (dt or 0)) % (2 * math.pi)
                ENTITY.SET_ENTITY_ROTATION(f.o, chaos.vec(f.base.x, f.base.y, f.base.z + f.angle * f.scale), 2, true)
            else
                fixed[key] = nil
            end
        end
    end,
    stop = function()
        for _, f in pairs(fixed) do
            if f.o:exists() then ENTITY.SET_ENTITY_ROTATION(f.o, f.base, 2, true) end
        end
        spinning, woken, fixed, check = {}, {}, {}, {}
    end,
}
