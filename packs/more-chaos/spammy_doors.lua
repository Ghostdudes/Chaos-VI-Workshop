local RADIUS, MAX = 100, 40
local cars, nextScan = {}, 0

local function track(v, now)
    if not v or not v:exists() then return end
    local key = tostring(v)
    if not cars[key] then cars[key] = {v = v, open = false, due = now + math.random() * 0.8} end
end

local function flip(c)
    for door = 0, 5 do
        if c.open then VEHICLE.SET_VEHICLE_DOOR_SHUT(c.v, door, false)
        else VEHICLE.SET_VEHICLE_DOOR_OPEN(c.v, door, false, false) end
    end
    c.open = not c.open
end

chaos.effect{
    name = "Spammy Doors",
    category = "Vehicles",
    type = "short",
    desc = "Every vehicle around keeps opening and slamming all its doors, hood and trunk.",
    start = function() cars, nextScan = {}, 0 end,
    tick = function()
        local now = chaos.now()
        if now >= nextScan then
            nextScan = now + 1
            track(chaos.vehicle(), now)
            for _, v in ipairs(chaos.vehiclesWide(RADIUS, MAX)) do track(v, now) end
        end
        for key, c in pairs(cars) do
            if not c.v:exists() then cars[key] = nil
            else
                if now >= c.due then
                    flip(c)
                    c.due = now + 0.5 + math.random() * 0.4
                end
                if c.open and ENTITY.GET_ENTITY_SPEED(c.v) > 2 then
                    VEHICLE.SET_VEHICLE_DOOR_CONTROL(c.v, 4, 1, 1.0)
                    VEHICLE.SET_VEHICLE_DOOR_CONTROL(c.v, 5, 1, 1.0)
                end
            end
        end
    end,
    stop = function()
        for _, c in pairs(cars) do
            if c.v:exists() then for door = 0, 5 do VEHICLE.SET_VEHICLE_DOOR_SHUT(c.v, door, false) end end
        end
        cars = {}
    end,
}
