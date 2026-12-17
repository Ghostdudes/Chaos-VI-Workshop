-- A timed effect that notices crashes: whenever a vehicle touches something and its motion jolts (it slows, or is
-- knocked sideways, as in a side swipe), it's thrown away from the hit, hard, with a hop. Every vehicle near you,
-- yours too.
local bounce = {}
chaos.effect{
    name = "Bouncy Vehicles",
    category = "Vehicles",
    type = "short",
    desc = "Every vehicle near you, yours too, bounces hard off whatever it touches.",
    startsOff = true,
    start = function()
        bounce.list, bounce.refresh, bounce.state = {}, 0, {}
    end,
    tick = function(dt)
        if dt <= 0 then return end
        local now = chaos.now()
        if now >= bounce.refresh then                 -- the list of vehicles, once a second
            bounce.refresh = now + 1
            bounce.list = chaos.nearbyVehicles(80, 25)
            local mine = chaos.vehicle()
            if mine then table.insert(bounce.list, mine) end
        end
        for _, v in ipairs(bounce.list) do
            local id = tostring(v)
            if v:exists() then
                local p = chaos.coords(v)
                local st = bounce.state[id]
                if st then
                    local vx, vy, vz = (p.x - st.x) / dt, (p.y - st.y) / dt, (p.z - st.z) / dt
                    -- the jolt this frame: how its sideways and forward motion changed
                    local jx, jy = vx - st.vx, vy - st.vy
                    local jolt = math.sqrt(jx * jx + jy * jy)
                    if ENTITY.HAS_ENTITY_COLLIDED_WITH_ANYTHING(v) and jolt > 1.5 and now > (st.cool or 0) then
                        -- away from the hit (the way the jolt pushed it), at least 14 m/s, plus a hop
                        local was = math.sqrt(st.vx * st.vx + st.vy * st.vy)
                        local power = math.max(14, was * 1.2)
                        local nx, ny = jx / jolt, jy / jolt
                        vx, vy, vz = vx + nx * power, vy + ny * power, math.max(vz, 0) + 8
                        ENTITY.SET_ENTITY_VELOCITY(v, chaos.vec(vx, vy, vz))
                        st.cool = now + 0.4
                    end
                    st.vx, st.vy = vx, vy
                else
                    st = {vx = 0, vy = 0}
                end
                st.x, st.y, st.z = p.x, p.y, p.z
                bounce.state[id] = st
            end
        end
    end,
}
