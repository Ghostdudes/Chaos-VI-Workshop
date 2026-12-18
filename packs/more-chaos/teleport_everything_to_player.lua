local RADIUS = 100
local GOLDEN = 2.3999632

local function spot(c, r, ang)
    local x, y = c.x + math.cos(ang) * r, c.y + math.sin(ang) * r
    local feet = c.z - 1
    local g = chaos.groundZ(chaos.vec(x, y, c.z + 3))
    if not g or g > feet + 0.7 or g < feet - 2 then g = feet end
    return x, y, g
end

local function wild(e)
    return e:exists() and not ENTITY.IS_ENTITY_A_MISSION_ENTITY(e)
end

chaos.effect{
    name = "Teleport Everything to Player",
    category = "Teleport",
    type = "instant",
    desc = "Every person, vehicle and prop nearby is brought to you.",
    start = function()
        for _ = 1, 4 do
            chaos.objects(RADIUS, 60)
            chaos.wait(250)
        end
        local me, mine, c = chaos.player(), chaos.vehicle(), chaos.coords()
        local props, peds, vehs = {}, {}, {}
        for _, o in ipairs(chaos.objects(RADIUS, 60)) do
            if o:exists() and not ENTITY.IS_ENTITY_ATTACHED(o)
                and (ENTITY.IS_ENTITY_VISIBLE(o) or not ENTITY.IS_ENTITY_A_MISSION_ENTITY(o)) then
                props[#props + 1] = o
            end
        end
        for _, p in ipairs(chaos.pedsWide(RADIUS, 40)) do
            if p ~= me and wild(p) and not PED.IS_PED_IN_ANY_VEHICLE(p, false, false, false) then peds[#peds + 1] = p end
        end
        for _, v in ipairs(chaos.vehiclesWide(RADIUS, 20)) do
            if v ~= mine and wild(v) then vehs[#vehs + 1] = v end
        end
        local turn = math.random() * 2 * math.pi
        for k, v in ipairs(vehs) do
            local ang = turn + (k - 1) * 2 * math.pi / math.max(1, math.ceil(#vehs / 2)) + (k % 2) * 0.3
            local x, y, g = spot(c, k % 2 == 0 and 7 or 4, ang)
            ENTITY.SET_ENTITY_COORDS_NO_OFFSET(v, chaos.vec(x, y, g + chaos.groundOffset(v) + 0.3), false, false, false, -1.0)
            ENTITY.SET_ENTITY_HEADING(v, (math.random() * 2 - 1) * math.pi)
            ENTITY.SET_ENTITY_VELOCITY(v, chaos.vec(0, 0, 0))
            PHYSICS.ACTIVATE_PHYSICS(v)
        end
        for k, p in ipairs(peds) do
            local x, y, g = spot(c, 1 + 2.5 * math.sqrt((k - 0.5) / #peds), turn + k * GOLDEN)
            ENTITY.SET_ENTITY_COORDS_NO_OFFSET(p, chaos.vec(x, y, g + 1.0), false, false, false, -1.0)
            ENTITY.SET_ENTITY_HEADING(p, (math.random() * 2 - 1) * math.pi)
        end
        for k, o in ipairs(props) do
            local x, y, g = spot(c, 0.5 + 2.5 * math.sqrt((k - 0.5) / #props), turn + (k + 0.5) * GOLDEN)
            if ENTITY.IS_ENTITY_STATIC(o) then
                ENTITY.SET_ENTITY_COORDS_NO_OFFSET(o, chaos.vec(x, y, g), false, false, false, -1.0)
            else
                ENTITY.FREEZE_ENTITY_POSITION(o, false)
                ENTITY.SET_ENTITY_DYNAMIC(o, true)
                ENTITY.SET_ENTITY_COORDS_NO_OFFSET(o, chaos.vec(x, y, g + 0.5), false, false, false, -1.0)
                ENTITY.SET_ENTITY_VELOCITY(o, chaos.vec(0, 0, 0))
                PHYSICS.ACTIVATE_PHYSICS(o)
            end
        end
        chaos.log("Teleport Everything to Player: " .. #peds .. " people, " .. #vehs .. " vehicles, " .. #props .. " props brought to you")
    end,
}
