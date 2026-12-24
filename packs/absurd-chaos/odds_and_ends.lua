-- 100 effects about nothing in particular. Headings are in radians. Model names are from ViceHook's list.
-- Every vehicle near you, yours included.
local function allVehicles()
    local list = chaos.vehiclesWide(170, 80)
    list[#list + 1] = chaos.vehicle()
    return list
end
local TAU = 2 * math.pi
local function any(t) return t[math.random(#t)] end
local function rnd(a, b) return a + math.random() * (b - a) end
local function v3(x, y, z) return chaos.vec(x, y, z) end
local function put(e, x, y, z) ENTITY.SET_ENTITY_COORDS_NO_OFFSET(e, v3(x, y, z), false, false, false, -1.0) end
local function floor(x, y, z) return chaos.groundZ(v3(x, y, z + 3)) or z - 1 end
local function facing(e) local h = ENTITY.GET_ENTITY_HEADING(e) or 0; return -math.sin(h), math.cos(h) end
local function lookAt(e, x, y) local p = chaos.coords(e); ENTITY.SET_ENTITY_HEADING(e, math.atan(-(x - p.x), y - p.y)) end
local function near(e, r)
    local a, c = chaos.coords(e), chaos.coords()
    return (a.x - c.x) ^ 2 + (a.y - c.y) ^ 2 + (a.z - c.z) ^ 2 <= r * r
end
local function cars(r, most)
    local out, mine = {}, chaos.vehicle()
    for _, v in ipairs(allVehicles()) do
        if #out >= (most or 40) then break end
        if v:exists() and v ~= mine and near(v, r) then out[#out + 1] = v end
    end
    return out
end
local function peds(r, most)
    local out, me = {}, chaos.player()
    for _, p in ipairs(chaos.pedsWide(r or 60, 60)) do
        if #out >= (most or 40) then break end
        if p:exists() and p ~= me and not PED.IS_PED_DEAD_OR_DYING(p, true) and not PED.IS_PED_IN_ANY_VEHICLE(p, false, false, false) then out[#out + 1] = p end
    end
    return out
end

-- A timed effect with its own things. go(s) runs on the side and may wait; frame(s, dt) runs every frame. s.on() says
-- whether it still lasts; what s.prop and s.ped made is taken away at the end.
local function timed(name, category, desc, go, frame, ending)
    local s = nil
    local function finish(old)
        for _, e in ipairs(old.things) do if e:exists() then chaos.remove(e) end end
        old.things = {}
    end
    local function begin()
        local me = {things = {}, live = true, began = chaos.now()}
        function me.on() return me.live end
        local function keep(e, most)
            if not e then return nil end
            if not me.live then chaos.remove(e) return nil end   -- it ended while the game was making it
            me.things[#me.things + 1] = e
            if most and #me.things > most then
                local old = table.remove(me.things, 1)
                if old:exists() then chaos.remove(old) end
            end
            return e
        end
        function me.prop(model, x, y, z, most) if me.live then return keep(chaos.spawnObject(model, v3(x, y, z)), most) end end
        function me.loose(model, x, y, z, most)   -- one that falls and rolls
            local o = me.prop(model, x, y, z, most)
            if o then ENTITY.SET_ENTITY_DYNAMIC(o, true); PHYSICS.ACTIVATE_PHYSICS(o) end
            return o
        end
        function me.ped(model, x, y, z, most) if me.live then return keep(chaos.spawnPed(model, v3(x, y, z), rnd(-math.pi, math.pi)), most) end end
        function me.car(model, x, y, z, h) if me.live then return keep(chaos.spawnVehicle(model, v3(x, y, z), h)) end end
        return me
    end
    chaos.effect{
        name = name, category = category, type = "short", desc = desc,
        start = function()
            if s then s.live = false; finish(s) end
            s = begin()
            local mine = s
            if go then chaos.run(function() go(mine) end) end
        end,
        tick = function(dt) if s and s.live and frame then frame(s, dt) end end,
        stop = function()
            if not s then return end
            local old = s
            s.live = false; s = nil
            if ending then ending(old) end
            finish(old)
        end,
    }
end
local function loop(ms, fn) return function(s) while s.on() do fn(s) if s.on() then chaos.wait(ms) end end end end
local function beat(sec, fn)   -- the same, but in the frame itself, for what needs no waiting
    return function(s, dt)
        if chaos.now() >= (s.due or 0) then s.due = chaos.now() + sec; fn(s, dt) end
    end
end
local function spot(r) local c, a = chaos.coords(), rnd(0, TAU); return c.x + math.cos(a) * r, c.y + math.sin(a) * r, c.z end

-- Something held over (or beside) other entities: each frame it's put back in its place.
local function hats(name, category, desc, models, who, up, most)
    timed(name, category, desc, function(s)
        s.hats, s.has = {}, {}
        while s.on() do
            for _, e in ipairs(who()) do
                if #s.hats >= (most or 14) or not s.on() then break end
                local k = tostring(e)
                if not s.has[k] and e:exists() then
                    s.has[k] = true
                    local c = chaos.coords(e)
                    local o = s.prop(any(models), c.x, c.y, c.z + up)
                    if o then
                        ENTITY.SET_ENTITY_COLLISION(o, false, false, false)
                        ENTITY.FREEZE_ENTITY_POSITION(o, true)
                        s.hats[#s.hats + 1] = {o = o, e = e, k = k}
                    end
                end
            end
            if s.on() then chaos.wait(400) end
        end
    end, function(s)
        for i = #(s.hats or {}), 1, -1 do
            local h = s.hats[i]
            if h.o:exists() and h.e:exists() and near(h.e, 120) then
                local c = chaos.coords(h.e)
                put(h.o, c.x, c.y, c.z + up)
                ENTITY.SET_ENTITY_HEADING(h.o, ENTITY.GET_ENTITY_HEADING(h.e) or 0)
            else
                if h.o:exists() then chaos.remove(h.o) end
                s.has[h.k] = nil
                table.remove(s.hats, i)
            end
        end
    end)
end
-- Animals that come after you.
local function pack(name, desc, models, count, pace)
    timed(name, "Animals", desc, function(s)
        s.pack = {}
        for _ = 1, count do
            if not s.on() then return end
            local x, y, z = spot(rnd(3, 8))
            local p = s.ped(any(models), x, y, floor(x, y, z) + 0.5)
            if p then s.pack[#s.pack + 1] = p end
        end
        while s.on() do
            for _, p in ipairs(s.pack) do
                if p:exists() and not PED.IS_PED_DEAD_OR_DYING(p, true) then
                    if not near(p, 40) then
                        local x, y, z = spot(rnd(4, 8))
                        put(p, x, y, floor(x, y, z) + 0.5)
                    end
                    TASK.TASK_GO_TO_ENTITY(p, chaos.player(), -1, 1.0, pace or 3.0)
                end
            end
            chaos.wait(2500)
        end
    end)
end
local function fall(name, category, desc, make, models, r, ms, most, h)
    timed(name, category, desc, loop(ms, function(s)
        local x, y, z = spot(rnd(0, r))
        local e = s[make](any(models), x, y, z + (h or 9), most)
        if e and make == "ped" then chaos.throw(e, v3(rnd(-3, 3), rnd(-3, 3), -4)) end
    end))
end

-- A chain that goes where you went
local function tail(name, desc, models, count, gap)
    timed(name, "Player", desc, function(s)
        s.tail, s.path = {}, {}
        for i = 1, count do
            local c = chaos.coords()
            local o = s.prop(models[(i - 1) % #models + 1], c.x, c.y, c.z + 4)
            if not o then return end
            ENTITY.SET_ENTITY_COLLISION(o, false, false, false)
            ENTITY.FREEZE_ENTITY_POSITION(o, true)
            s.tail[#s.tail + 1] = o
        end
    end, function(s)
        if not s.path then return end
        local c, last = chaos.coords(chaos.mover()), s.path[1]
        if not last or (c.x - last.x) ^ 2 + (c.y - last.y) ^ 2 + (c.z - last.z) ^ 2 > 0.25 then
            table.insert(s.path, 1, c)
            s.path[count * gap + gap + 2] = nil
        end
        for i, o in ipairs(s.tail) do
            local p = s.path[math.min(i * gap + 3, #s.path)]
            if o:exists() then put(o, p.x, p.y, p.z - 0.7 + math.abs(math.sin(chaos.now() * 6 + i)) * 0.3) end
        end
    end)
end

local function ghost(o)   -- hangs in the air and nothing bumps into it
    if o then ENTITY.SET_ENTITY_COLLISION(o, false, false, false); ENTITY.FREEZE_ENTITY_POSITION(o, true) end
    return o
end
local function drunk(k) PED._SET_PED_DRUNKNESS(chaos.player(), k > 0, k) end
local function boom(x, y, z) FIRE.ADD_EXPLOSION(v3(x, y, z), 0, 0.0, true, false, 0.0) end   -- hurts nobody
local function glow(c, t, k)
    local function part(o) return math.floor(128 + 127 * math.sin(t + o)) end
    GRAPHICS.DRAW_LIGHT_WITH_RANGE(c, part(0), part(2.1), part(4.2), 7.0, k)
end
-- Screen filters by name; the game skips the names it doesn't know.
local FILTERS = {"heathaze", "dying", "underwater_deep_clear", "epsilion", "damage", "ph_night_vision", "graveyard_shootout", "cinema"}
local function filter(name) GRAPHICS.SET_TRANSITION_TIMECYCLE_MODIFIER(chaos.joaat(name), 0.8); GRAPHICS.SET_TIMECYCLE_MODIFIER_STRENGTH(1.0) end
local function sober() drunk(0.0); MISC.SET_TIME_SCALE(1.0); GRAPHICS.CLEAR_TIMECYCLE_MODIFIER() end

-- Things that circle: at(s, i, n, t) gives how far, how high and how fast.
local function ring(name, category, desc, models, n, r, up, speed, also, ending)
    timed(name, category, desc, function(s)
        s.ring = {}
        for i = 1, n do
            local c = chaos.coords()
            local o = ghost(s.prop(models[(i - 1) % #models + 1], c.x, c.y, c.z + 6))
            if o then s.ring[#s.ring + 1] = o end
        end
    end, function(s, dt)
        local c, t, list = chaos.coords(chaos.mover()), chaos.now(), s.ring or {}
        for i, o in ipairs(list) do
            local a = t * speed + i / #list * TAU
            if o:exists() then
                put(o, c.x + math.cos(a) * r, c.y + math.sin(a) * r, c.z + up + math.sin(t * 4 + i) * 0.4)
                lookAt(o, c.x, c.y)
            end
        end
        if also then also(s, dt, t, c) end
    end, ending)
end
-- Closer each time you'd look away.
local function siege(name, desc, model, n, from, to, also)
    timed(name, "World", desc, function(s)
        s.men, s.r = {}, from
        for _ = 1, n do
            local x, y, z = spot(s.r)
            local o = s.prop(model, x, y, z)
            if o then ENTITY.FREEZE_ENTITY_POSITION(o, true); s.men[#s.men + 1] = o end
        end
        while s.on() do
            local c = chaos.coords()
            for i, o in ipairs(s.men) do
                if o:exists() then
                    local a = i / #s.men * TAU + s.r
                    local x, y = c.x + math.cos(a) * s.r, c.y + math.sin(a) * s.r
                    put(o, x, y, floor(x, y, c.z))
                    lookAt(o, c.x, c.y)
                end
            end
            if also then also(s) end
            s.r = math.max(to, s.r - 2)
            if s.on() then chaos.wait(2500) end
        end
    end)
end
-- Flies out of you, or at you.
local function burst(name, desc, models, ms, most, up, side)
    timed(name, "World", desc, loop(ms, function(s)
        local c = chaos.coords()
        local o = s.loose(any(models), c.x, c.y, c.z + 2.5, most)
        if o then chaos.push(o, rnd(-side, side), rnd(-side, side), rnd(up * 0.6, up)) end
    end))
end
local function volley(name, desc, models, ms, most)
    timed(name, "World", desc, loop(ms, function(s)
        local x, y, z = spot(10)
        local o = s.loose(any(models), x, y, z + 2, most)
        if o then local c = chaos.coords(); chaos.push(o, (c.x - x) * 1.7, (c.y - y) * 1.7, 3) end
    end))
end
local function trail(name, desc, models, ms, most)
    timed(name, "World", desc, loop(ms, function(s)
        local e = chaos.mover()
        if ENTITY.GET_ENTITY_SPEED(e) < 1 then return end
        local c, fx, fy = chaos.coords(e), facing(e)
        s.loose(any(models), c.x - fx * 4, c.y - fy * 4, c.z + 0.5, most)
    end))
end
local function thoughts(name, desc, sec, list)
    timed(name, "Player", desc, nil, beat(sec, function(s)
        s.k = (s.k or math.random(#list)) % #list + 1
        chaos.notify(list[s.k])
    end))
end


-- The same thing done to every car, every passer-by or to you, every sec seconds.
local function eachCar(name, desc, sec, fn, most)
    timed(name, "Vehicles", desc, nil, beat(sec, function(s) for i, v in ipairs(cars(80, most)) do fn(v, i, s) end end))
end
local function eachPed(name, desc, sec, fn, most)
    timed(name, "Peds", desc, nil, beat(sec, function(s) for i, p in ipairs(peds(60, most or 30)) do fn(p, i, s) end end))
end
local function me(name, desc, sec, fn, ending)
    timed(name, "Player", desc, nil, beat(sec, function(s)
        local e = chaos.mover()
        local fx, fy = facing(e)
        fn(s, e, fx, fy, chaos.coords(e))
    end), ending)
end
local function shove(e, x, y, z) if chaos.vehicle() then chaos.push(e, x, y, z) else chaos.throw(e, v3(x, y, z)) end end
local function toward(p, c, k) local a = chaos.coords(p); return (c.x - a.x) * k, (c.y - a.y) * k end

-- 1-14. From the sky ------------------------------------------------------------------
fall("Anvil of Fate", "World", "Just like in the cartoons. Look up.", "loose", {"prop_am_tool_anvil_01a"}, 5, 900, 15, 13)
fall("Falling Whale", "Animals", "A whale and a little philosophy.", "ped", {"crm_whale_humpback_m_00", "crm_whale_sperm_m_00", "crm_whale_orca_m_00"}, 22, 3500, 4, 25)

-- 15-28. Orbits, tails and things on heads ------------------------------------------------
ring("Donut Halo", "Player", "You're the patron saint of snacks.", {"prop_am_donut_01a", "prop_am_donut_02a"}, 10, 0.7, 1.25, 3)
ring("Ghost Ship on a Leash", "World", "The Flying Dutchman has you in tow.", {"prop_am_excon_ghost_ship_01a"}, 1, 25, 6, 0.4)
tail("Line for the Toilet", "Toilets follow you. They were here first.", {"mint_toilet_01a"}, 8, 4)

-- 29-40. Sieges, volleys, bursts, trails -------------------------------------------------------
volley("Toaster Attack", "Toasters jump at you. One has bread in it.", {"prop_am_toaster_01a", "prop_am_toaster_01b"}, 250, 40)

-- 41-54. Animals ----------------------------------------------------------------------------------
pack("Crocodile of Two Minds", "A two-headed alligator. The heads argue over who goes first.", {"crr_alligator_twohead_m_00"}, 3)
pack("Raccoon Tax Office", "Raccoons came to audit your pockets.", {"crm_raccoon_northern_m_00"}, 14)
timed("Dolphins in the Asphalt", "Animals", "Asphalt is liquid if you're a dolphin.", function(s)
    s.d = {}
    for i = 1, 6 do
        local x, y, z = spot(8)
        local p = s.ped("crm_dolphin_bottlenosecommon_m_00", x, y, z - 4)
        if p then ENTITY.FREEZE_ENTITY_POSITION(p, true); s.d[#s.d + 1] = p end
    end
end, function(s)
    local c, t = chaos.coords(chaos.mover()), chaos.now()
    for i, p in ipairs(s.d or {}) do
        local a = t * 0.7 + i
        if p:exists() then
            put(p, c.x + math.cos(a) * 9, c.y + math.sin(a) * 9, c.z - 1 + 3 * math.sin(t * 2.2 + i * 1.7))
            ENTITY.SET_ENTITY_HEADING(p, a % TAU - math.pi)
        end
    end
end)
timed("Cow Express", "Animals", "Cows whoosh past. Stops on request.", loop(800, function(s)
    local c, fx, fy = chaos.coords(), facing(chaos.mover())
    local side = rnd(-5, 5)
    local p = s.ped("crm_cattle_holstein_f_00", c.x + fx * 18 + fy * side, c.y + fy * 18 - fx * side, c.z + 1.5, 12)
    if p then chaos.throw(p, v3(-fx * 25, -fy * 25, 3)) end
end))
timed("Pig in the Sky", "Animals", "You did say: when pigs fly.", function(s)
    s.p = {}
    for _ = 1, 9 do
        local x, y, z = spot(6)
        local p = s.ped("crm_pig_yorkshireamerican_m_00", x, y, z + 6)
        if p then ENTITY.FREEZE_ENTITY_POSITION(p, true); s.p[#s.p + 1] = p end
    end
end, function(s)
    local c, t, e = chaos.coords(chaos.mover()), chaos.now(), chaos.mover()
    local fx, fy = facing(e)
    for i, p in ipairs(s.p or {}) do   -- a wedge, like geese
        local row, side = math.floor(i / 2), i % 2 == 0 and 1 or -1
        if p:exists() then
            put(p, c.x + fx * (10 - row * 2) + fy * side * row * 2, c.y + fy * (10 - row * 2) - fx * side * row * 2, c.z + 5 + math.sin(t * 5 + i) * 0.3)
            ENTITY.SET_ENTITY_HEADING(p, ENTITY.GET_ENTITY_HEADING(e) or 0)
        end
    end
end)
timed("Rooster Alarm Clock", "Animals", "Cock-a-doodle-doo. Up. Cock-a-doodle-doo. Down.", function(s)
    while s.on() do
        local x, y, z = spot(2)
        s.ped("crb_chicken_leghorn_m_00", x, y, floor(x, y, z) + 0.4, 8)
        chaos.notify("COCK-A-DOODLE-DOO!!!")
        if s.on() then CLOCK.ADD_TO_CLOCK_TIME(12, 0, 0) end
        chaos.wait(3500)
    end
end)

-- 55-74. Traffic ---------------------------------------------------------------------------------------
eachCar("Crab Traffic", "Everyone drives sideways.", 0.2, function(v, i) local fx, fy = facing(v); local k = i % 2 == 0 and 2 or -2; chaos.push(v, fy * k, -fx * k, 0) end)
eachCar("Five Seconds Ago", "All the cars go, then change their minds.", 1.2, function(v, i, s) if i == 1 then s.back = not s.back end; VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, s.back and -8.0 or 14.0, false) end)
eachCar("Heading Zero", "All the cars suddenly face north.", 0.5, function(v) ENTITY.SET_ENTITY_HEADING(v, 0.0) end)
eachCar("Broken Traffic Light", "Red. Green. Red. Green.", 2, function(v, i, s)
    if i == 1 then s.go = not s.go; chaos.notify(s.go and "GREEN!" or "RED!") end
    VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, s.go and 30.0 or 0.0, false)
end)
eachCar("Budget Tornado", "Spins everyone around, just not very high.", 0.15, function(v)
    local c, a = chaos.coords(), chaos.coords(v)
    local dx, dy = a.x - c.x, a.y - c.y
    local d = math.max(4, math.sqrt(dx * dx + dy * dy))
    if d < 45 then chaos.push(v, -dy / d * 3 - dx / d, dx / d * 3 - dy / d, 1.2) end
end)
timed("Hot Potato", "Vehicles", "One car nearby is going to pop. We won't say which.", loop(2200, function(s)
    local list = cars(60)
    if #list == 0 then return end
    local v = any(list)
    for _ = 1, 3 do if not (s.on() and v:exists()) then return end; chaos.push(v, 0, 0, 2.5); chaos.wait(400) end
    if s.on() and v:exists() then local c = chaos.coords(v); boom(c.x, c.y, c.z); chaos.push(v, 0, 0, 14) end
end))
timed("Ceiling Parking", "Vehicles", "Cars hang above the road and wait.", nil, beat(0.5, function(s)
    s.up = s.up or {}
    for _, v in ipairs(cars(60, 14)) do
        local k = tostring(v)
        if not s.up[k] then
            s.up[k] = v
            local c = chaos.coords(v)
            put(v, c.x, c.y, c.z + 6); ENTITY.FREEZE_ENTITY_POSITION(v, true)
        end
    end
end), function(s) for _, v in pairs(s.up or {}) do if v:exists() then ENTITY.FREEZE_ENTITY_POSITION(v, false); PHYSICS.ACTIVATE_PHYSICS(v) end end end)
timed("Motorcade", "Vehicles", "Cars drive with you like you're the president.", nil, beat(0.1, function()
    local e = chaos.mover()
    local c, fx, fy = chaos.coords(e), facing(e)
    local speed = ENTITY.GET_ENTITY_SPEED(e)
    for i, v in ipairs(cars(60, 6)) do
        local side, back = i % 2 == 0 and 4.5 or -4.5, math.floor((i - 1) / 2) * 8 - 8
        local a = chaos.coords(v)
        local x, y = c.x + fy * side - fx * back - a.x, c.y - fx * side - fy * back - a.y
        ENTITY.SET_ENTITY_HEADING(v, ENTITY.GET_ENTITY_HEADING(e) or 0)
        ENTITY.SET_ENTITY_VELOCITY(v, v3(fx * speed + x * 1.5, fy * speed + y * 1.5, -1))
    end
end))
timed("Taxi from Hell", "Vehicles", "Bulldozers roar past. No drivers. No reason.", loop(3000, function(s)
    s.n = (s.n or 0) + 1
    if s.n > 5 then return end
    local x, y, z = spot(25)
    local c = chaos.coords()
    local v = s.car(any{"bulldozer", "tractor2", "forklift"}, x, y, floor(x, y, z) + 1.5, math.atan(-(c.x - x), c.y - y))
    if v then VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 28, false) end
end))
timed("Jelly Steering", "Vehicles", "Your car wags like a tail.", nil, function(s, dt)
    local v = chaos.vehicle()
    if v and ENTITY.GET_ENTITY_SPEED(v) > 2 then ENTITY.SET_ENTITY_HEADING(v, (ENTITY.GET_ENTITY_HEADING(v) or 0) + math.sin((chaos.now() - s.began) * 5) * dt * 1.3) end
end)
timed("Nose to the Wind", "Vehicles", "Every four seconds your car decides where it's going.", nil, beat(4, function()
    local v = chaos.vehicle()
    if v then
        chaos.notify("Car: I need to go that way.")
        local speed = ENTITY.GET_ENTITY_SPEED(v)
        ENTITY.SET_ENTITY_HEADING(v, rnd(-math.pi, math.pi)); VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, speed, false)
    end
end))
timed("Little Train That Could", "Vehicles", "All the cars line up behind you.", nil, beat(0.1, function(s)
    s.path = s.path or {}
    local e = chaos.mover()
    local c, last = chaos.coords(e), s.path[1]
    if not last or (c.x - last.x) ^ 2 + (c.y - last.y) ^ 2 > 1 then table.insert(s.path, 1, c); s.path[90] = nil end
    for i, v in ipairs(cars(70, 10)) do
        local p = s.path[math.min(#s.path, i * 7 + 2)]
        local x, y = toward(v, p, 2)
        local d = math.sqrt(x * x + y * y)
        if d > 45 then x, y = x / d * 45, y / d * 45 end
        if d > 2 then ENTITY.SET_ENTITY_HEADING(v, math.atan(-x, y)); ENTITY.SET_ENTITY_VELOCITY(v, v3(x, y, -1)) end
    end
end))

-- 75-86. People ---------------------------------------------------------------------------------------------
eachPed("Dominoes", "Pedestrians fall one by one, nearest first.", 0.25, function(p, i, s)
    if i == 1 then s.k = (s.k or 0) % 30 + 1 end
    if i == s.k then local fx, fy = facing(p); chaos.throw(p, v3(fx * 2, fy * 2, 1)) end
end)
eachPed("Mole Holes", "Pedestrians sink waist-deep into the ground and pop back out.", 1.5, function(p, i)
    if i > 10 then return end
    local c = chaos.coords(p)
    if math.random() < 0.5 then put(p, c.x, c.y, c.z - 0.6) else chaos.push(p, 0, 0, 6) end
end)
eachPed("Switcheroo", "Pedestrians swap places and nobody's surprised.", 1.2, function(p, i, s)
    if i % 2 == 1 then s.a = p return end
    if s.a and s.a:exists() then
        local a, b = chaos.coords(s.a), chaos.coords(p)
        put(s.a, b.x, b.y, b.z); put(p, a.x, a.y, a.z)
    end
end, 12)
timed("Everybody to the Middle!", "Peds", "Disco night. Gentlemen's choice. Everyone's chosen.", nil, beat(1.2, function()
    local c = chaos.coords()
    for i, p in ipairs(peds(60, 18)) do
        if not near(p, 7) then local a = i / 18 * TAU; put(p, c.x + math.cos(a) * 5, c.y + math.sin(a) * 5, floor(c.x + math.cos(a) * 5, c.y + math.sin(a) * 5, c.z) + 1) end
        lookAt(p, c.x, c.y); chaos.push(p, 0, 0, 3)
    end
end))
timed("City Photographer", "Peds", "Freeze! Say cheese! Flash!", nil, function(s)
    if chaos.now() >= (s.due or 0) then s.due = chaos.now() + 3; s.flash = chaos.now() + 0.25; chaos.notify(any{"Cheeeese!", "One more!", "You blinked.", "Out of film."}) end
    if chaos.now() < (s.flash or 0) then
        local c = chaos.coords()
        GRAPHICS.DRAW_LIGHT_WITH_RANGE(v3(c.x, c.y, c.z + 3), 255, 255, 255, 40.0, 200.0)
    end
end)
timed("Invisible Thug", "Peds", "Someone's shoving pedestrians. No one's there.", nil, beat(0.6, function(s)
    local p = any(peds(50))
    if not p then return end
    local a = rnd(0, TAU)
    chaos.throw(p, v3(math.cos(a) * 9, math.sin(a) * 9, 3))
    s.n = (s.n or 0) + 1
    if s.n % 6 == 1 then chaos.notify(any{"Got any change?", "Hey. Stop right there.", "Got a light?"}) end
end))

-- 87-100. You, time and the world ------------------------------------------------------------------------------
me("Knight's Move", "Two forward, one sideways. You're a chess piece.", 1.6, function(s, e, fx, fy)
    s.n = (s.n or 0) + 1
    if s.n % 3 == 0 then shove(e, fy * 7, -fx * 7, 3) else shove(e, fx * 7, fy * 7, 3) end
end)
me("Laggy Internet", "Lag. But in real life.", 0.9, function(s, e, _, _, c)
    if s.p and math.random() < 0.5 then put(e, s.p.x, s.p.y, s.p.z + 0.2) end
    s.p = c
end)
me("You're a Battery", "You spark and zap. Yourself too.", 0.8, function(_, _, _, _, c)
    for _, p in ipairs(peds(8, 6)) do chaos.throw(p, v3(rnd(-5, 5), rnd(-5, 5), 5)) end
    if math.random() < 0.3 then boom(c.x + rnd(-6, 6), c.y + rnd(-6, 6), c.z + 7) end
end)
timed("Power Saving Mode", "Time", "Reality's battery is running low.", nil, function(s)
    local left = math.max(0.35, 1 - (chaos.now() - s.began) / 40)
    MISC.SET_TIME_SCALE(left)
    if chaos.now() >= (s.due or 0) then s.due = chaos.now() + 4; chaos.notify("Reality charge: " .. math.floor(left * 100) .. "%") end
end, sober)
timed("Reality Failed to Load", "World", "The picture changes every three seconds. Looking for a normal one.", nil, beat(3, function(s)
    s.n = (s.n or 0) + 1
    filter(FILTERS[(s.n - 1) % #FILTERS + 1])
    chaos.notify(any{"Loading reality... 12%", "Textures are on the way.", "Error 404: sky.", "Try turning yourself off and on again."})
end), sober)
timed("Door Maze", "World", "Doors grow up around you. None of them leads anywhere.", loop(500, function(s)
    local x, y, z = spot(rnd(4, 10))
    local o = s.prop("mint_bk04_apt_door_01a", x, y, floor(x, y, z), 24)
    if o then ENTITY.FREEZE_ENTITY_POSITION(o, true); ENTITY.SET_ENTITY_HEADING(o, rnd(-3, 3)) end
end))
timed("The Floor Is Lava", "World", "Stand still and you'll hop.", nil, beat(0.7, function(s)
    local e = chaos.mover()
    if ENTITY.GET_ENTITY_SPEED(e) < 2 then
        shove(e, 0, 0, 7)
        s.n = (s.n or 0) + 1
        if s.n % 3 == 1 then chaos.notify("HOT!") end
    end
end))
