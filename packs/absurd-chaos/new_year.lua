-- 50 New Year effects, as stoned as possible. Headings are in radians. Model names are from ViceHook's list.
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

local SANTA, SLEIGH, DEER = "prop_am_excon_santa_01a", "prop_am_excon_sleigh_01a", "prop_am_excon_reindeer_01a"
local SNOWMAN, CANE, ORANGE = "prop_am_excon_snowman_01a", "prop_am_excon_candycane_01a", "prop_am_orange_01a"
local TREES = {"veg_tree_pine_australian_sml_01", "veg_tree_pine_australian_med_01"}
local BOTTLES = {"prop_am_champagne_bleuterd_bottle_01a", "prop_am_champagne_kunzite_bottle_01a", "prop_am_vodka_pilok_bottle_01a", "prop_am_vodka_nogo_bottle_01a"}
local BOXES = {"prop_am_box_cardboard_01a", "prop_am_box_cardboard_02a", "prop_am_box_cardboard_03a"}
local PLANETS = {"prop_am_ld_ufo_planet_01", "prop_am_disco_ball_01a", "prop_am_mirrorball_01a"}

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

-- 1-12. Santa and company ---------------------------------------------------------
fall("Santa Rain", "World", "Santas fall from the sky. Beard first.", "loose", {SANTA}, 10, 450, 25, 12)
hats("You're Santa Now", "Player", "You're Santa Claus. There's no way back.", {SANTA}, function() return {chaos.player()} end, -1.0, 1)
timed("Air Delivery", "World", "A reindeer sleigh circles you and bombs you with presents.", function(s)
    local c = chaos.coords()
    s.sled = ghost(s.prop(SLEIGH, c.x, c.y, c.z + 9))
    s.front = {}
    for i = 1, 3 do s.front[i] = ghost(s.prop(DEER, c.x, c.y, c.z + 9)) end
    s.gifts = {}
    while s.on() do
        if s.sled and s.sled:exists() then
            local p = chaos.coords(s.sled)
            local o = s.prop(any(BOXES), p.x, p.y, p.z - 1.5)
            if o then
                ENTITY.SET_ENTITY_DYNAMIC(o, true); PHYSICS.ACTIVATE_PHYSICS(o)
                s.gifts[#s.gifts + 1] = o
                if #s.gifts > 25 then local old = table.remove(s.gifts, 1); if old:exists() then chaos.remove(old) end end
            end
        end
        chaos.wait(400)
    end
end, function(s)
    local c, t = chaos.coords(chaos.mover()), chaos.now() * 1.2
    local function fly(o, a)
        if o and o:exists() then
            put(o, c.x + math.cos(a) * 9, c.y + math.sin(a) * 9, c.z + 9 + math.sin(a * 3))
            ENTITY.SET_ENTITY_HEADING(o, (a + math.pi) % TAU - math.pi)
        end
    end
    fly(s.sled, t)
    for i = 1, 3 do fly(s.front and s.front[i], t + 0.12 + i * 0.22) end
end)
timed("Santa Is Watching", "World", "Wherever you turn, there's Santa.", function(s)
    local c = chaos.coords()
    s.eye = ghost(s.prop(SANTA, c.x, c.y, c.z + 5))
end, beat(0.7, function(s)
    if not (s.eye and s.eye:exists()) then return end
    local e = chaos.mover()
    local c, fx, fy = chaos.coords(e), facing(e)
    local d = 5 + ENTITY.GET_ENTITY_SPEED(e) * 0.9
    local x, y = c.x + fx * d, c.y + fy * d
    put(s.eye, x, y, floor(x, y, c.z)); lookAt(s.eye, c.x, c.y)
end))

-- 13-24. The table ----------------------------------------------------------------
timed("Herring Under a Fur Coat", "World", "It's a Russian salad. First the herring falls. Then the coat.", loop(500, function(s)
    s.n = (s.n or 0) + 1
    local x, y, z = spot(rnd(0, 6))
    if s.n % 4 == 0 then s.loose("mint_rug_fur_01a", x, y, z + 8, 24)
    else s.ped("crf_herring_threadatlantic_m_00", x, y, z + 7, 24) end
end))
timed("Surprise Present", "World", "Boxes fall. Some of them go bang.", loop(700, function(s)
    local x, y, z = spot(rnd(3, 9))
    s.loose(any(BOXES), x, y, z + 7, 25)
    chaos.wait(900)
    if s.on() and math.random() < 0.4 then boom(x, y, z) end
end))

-- 25-34. The trip --------------------------------------------------------------------
timed("High at 23:59", "Player", "Hold on to the asphalt. It's holding on to you.", nil, function(s)
    local t = chaos.now() - s.began
    MISC.SET_TIME_SCALE(0.75 + 0.35 * math.sin(t * 1.7))
    glow(chaos.coords(chaos.mover()), t * 5, 40.0)
    if chaos.now() >= (s.due or 0) then
        s.due = chaos.now() + 2
        s.n = (s.n or 0) + 1
        drunk(1.0)
        filter(FILTERS[(s.n - 1) % #FILTERS + 1])
    end
end, sober)
timed("Lying in the Canal", "Player", "Your legs are done. Carp swim by and sympathise.", loop(900, function(s)
    s.n = (s.n or 0) + 1
    local x, y, z = spot(rnd(1, 3))
    s.ped("crf_carp_koi_m_00", x, y, z + 0.8, 10)
    if s.n % 5 == 1 then
        drunk(1.0)
        if not chaos.vehicle() then chaos.throw(chaos.player(), v3(0, 0, 1.5)) end
        chaos.notify(any{"It's cozy here.", "The carp says it's all going to be fine.", "Happy New Year, canal.", "The water's warm. It isn't water.", "Five more minutes."})
    end
end), nil, sober)
ring("Greetings from the Planets", "Player", "Saturn wishes you health, Mars says hi.", PLANETS, 9, 5, 2, 0.9, function(s, _, t, c)
    glow(c, t * 2, 25.0)
    if t >= (s.due or 0) then s.due = t + 5; chaos.notify(any{"Mars: happy holidays!", "Saturn: my best to your mother.", "Pluto: not invited again.", "Moon: I saw everything."}) end
end)
pack("Seeing Squirrels", "The kind you see after too much champagne. She brought friends.", {"crm_squirrel_grayeastern_m_00"}, 16)
timed("Time Ate Too Much", "Time", "The clock goes wherever it wants. The minutes are sticky.", nil, function(s)
    local t = chaos.now() - s.began
    MISC.SET_TIME_SCALE(0.8 + 0.45 * math.sin(t * 2.3))
    if chaos.now() >= (s.due or 0) then s.due = chaos.now() + 0.4; CLOCK.ADD_TO_CLOCK_TIME(math.random(1, 3), 7, 0) end
end, sober)

-- 35-42. Animals and guests ---------------------------------------------------------------
timed("The Reindeer Quit", "Animals", "Real reindeer spiral off into the sky.", function(s)
    s.herd = {}
    for i = 1, 8 do
        local x, y, z = spot(7)
        local p = s.ped("crm_deer_whitetailed_m_00", x, y, z + 1)
        if p then ENTITY.FREEZE_ENTITY_POSITION(p, true); s.herd[#s.herd + 1] = p end
    end
end, function(s)
    local c, t = chaos.coords(chaos.mover()), chaos.now()
    for i, p in ipairs(s.herd or {}) do
        local a, h = t * 1.1 + i * 0.6, (t * 1.5 + i * 2) % 18
        if p:exists() then
            put(p, c.x + math.cos(a) * 7, c.y + math.sin(a) * 7, c.z + 1 + h)
            ENTITY.SET_ENTITY_HEADING(p, a % TAU - math.pi)
        end
    end
end)
timed("Bear with a Guitar", "Animals", "A polar bear is singing. You can't make out the words.", function(s)
    local x, y, z = spot(5)
    s.bear = s.ped("crm_bear_polar_f_00", x, y, floor(x, y, z) + 0.6)
    s.guitar = ghost(s.prop("prop_am_guitar_acoustic_01a", x, y, z + 3))
    while s.on() do
        if s.bear and s.bear:exists() then
            if not near(s.bear, 35) then local a, b, h = spot(6); put(s.bear, a, b, floor(a, b, h) + 0.6) end
            TASK.TASK_GO_TO_ENTITY(s.bear, chaos.player(), -1, 2.0, 2.0)
        end
        chaos.notify(any{"♪ Jingle grrrrr, jingle grrrrr... ♪", "♪ Grrrr! ♪", "♪ (bear solo) ♪", "♪ Silent niiiighhhrrr... ♪"})
        chaos.wait(4000)
    end
end, function(s)
    if s.bear and s.bear:exists() and s.guitar and s.guitar:exists() then
        local c = chaos.coords(s.bear)
        put(s.guitar, c.x, c.y, c.z + 1.6 + 0.2 * math.sin(chaos.now() * 8))
        ENTITY.SET_ENTITY_HEADING(s.guitar, math.sin(chaos.now() * 6))
    end
end)
timed("Office Party", "Peds", "The whole town has already celebrated.", nil, beat(1, function(s)
    s.all = s.all or {}
    for _, p in ipairs(peds(60, 30)) do
        s.all[tostring(p)] = p
        PED._SET_PED_DRUNKNESS(p, true, 1.0)
        if math.random() < 0.15 then chaos.throw(p, v3(rnd(-3, 3), rnd(-3, 3), 3)) end
    end
end), function(s) for _, p in pairs(s.all or {}) do if p:exists() then PED._SET_PED_DRUNKNESS(p, false, 0.0) end end end)
timed("Human Firecrackers", "Peds", "Pedestrians shoot up and pop in the sky.", loop(900, function(s)
    local p = any(peds(60))
    if not p then return end
    chaos.throw(p, v3(0, 0, 26))
    chaos.wait(900)
    if s.on() and p:exists() then local c = chaos.coords(p); boom(c.x, c.y, c.z + 2) end
end))
timed("Burn, Little Tree", "World", "Everyone dances around the tree. It grew right where you stood.", function(s)
    local c = chaos.coords()
    s.c = v3(c.x, c.y + 4, c.z)
    local o = s.prop(TREES[1], s.c.x, s.c.y, floor(s.c.x, s.c.y, c.z))
    if o then ENTITY.FREEZE_ENTITY_POSITION(o, true) end
end, function(s)
    if not s.c then return end
    local t = chaos.now()
    glow(v3(s.c.x, s.c.y, s.c.z + 3), t * 4, 30.0)
    if t >= (s.due or 0) then
        s.due = t + 1.5
        s.ring = s.ring or {}
        for i, p in ipairs(peds(60, 20)) do
            s.ring[tostring(p)] = p
            local a = i / 20 * TAU + t * 0.5
            TASK.TASK_GO_STRAIGHT_TO_COORD(p, s.c.x + math.cos(a) * 4, s.c.y + math.sin(a) * 4, s.c.z, 2.0, 5000, 0, 0, 0.5, 0.0, 0)
        end
    end
end, function(s) for _, p in pairs(s.ring or {}) do if p:exists() then TASK.CLEAR_PED_TASKS(p, false, false) end end end)

-- 43-50. Midnight ----------------------------------------------------------------------------
timed("Midnight Bells", "World", "BONG. BONG. BONG. The whole town jumps on every strike.", nil, beat(1.5, function(s)
    s.n = (s.n or 0) + 1
    local k = (s.n - 1) % 13 + 1
    if k <= 12 then
        chaos.notify("BONG! (" .. k .. ")")
        for _, v in ipairs(cars(80)) do if not ENTITY.IS_ENTITY_IN_AIR(v) then chaos.push(v, 0, 0, 2 + k * 0.4) end end
    else
        chaos.notify("HAPPY NEW YEAR!!!")
        local c = chaos.coords()
        for i = 1, 10 do boom(c.x + math.cos(i) * 20, c.y + math.sin(i) * 20, c.z + rnd(20, 35)) end
    end
end))
timed("New Year Every Three Seconds", "Time", "2027, 2028, 2029... You're getting old.", nil, beat(3, function(s)
    s.y = (s.y or 2026) + 1
    chaos.notify("Happy " .. s.y .. "!" .. (s.y > 2032 and " My knees hurt." or ""))
    local c = chaos.coords()
    for _ = 1, 4 do boom(c.x + rnd(-25, 25), c.y + rnd(-25, 25), c.z + rnd(22, 38)) end
end))
siege("Address from the TV", "TVs gather around you with something important to say.", "prop_am_tv_01a", 9, 14, 2.5, function()
    chaos.notify("TV: " .. any{"Dear friends. Kssshhhh.", "This year happened. Period.", "Don't change the channel. We're inside.", "The old year says you owe it money.", "Come closer."})
end)
timed("String-Light City", "Vehicles", "Cars shimmer like cheap string lights.", nil, function()
    for i, v in ipairs(cars(80, 20)) do local c = chaos.coords(v); glow(v3(c.x, c.y, c.z + 1.5), chaos.now() * 6 + i * 1.3, 40.0) end
end)
timed("Enjoy Your Bath!", "Player", "You're in a bathtub. You drive a bathtub. Possibly in the wrong city.", function(s)
    local c = chaos.coords()
    s.bath = ghost(s.prop("mint_bath_01a", c.x, c.y, c.z + 4))
    drunk(1.0)
    chaos.notify("What a disgusting bathtub you have.")
end, function(s)
    if s.bath and s.bath:exists() then
        local e = chaos.mover()
        local c = chaos.coords(e)
        put(s.bath, c.x, c.y, c.z - 0.9); ENTITY.SET_ENTITY_HEADING(s.bath, ENTITY.GET_ENTITY_HEADING(e) or 0)
    end
end, sober)
timed("Grandma's Carpet", "Player", "The carpet off grandma's wall came alive and is yanking you upwards.", function(s)
    local c = chaos.coords()
    s.rug = ghost(s.prop("prop_am_rug_ky35_01a", c.x, c.y, c.z + 4))
end, function(s)
    local e = chaos.mover()
    if s.rug and s.rug:exists() then
        local c = chaos.coords(e)
        put(s.rug, c.x, c.y, c.z - 1 + 0.1 * math.sin(chaos.now() * 7)); ENTITY.SET_ENTITY_HEADING(s.rug, ENTITY.GET_ENTITY_HEADING(e) or 0)
    end
    if chaos.now() >= (s.due or 0) then
        s.due = chaos.now() + 2.5
        local fx, fy = facing(e)
        if chaos.vehicle() then chaos.push(e, fx * 5, fy * 5, 7) else chaos.throw(e, v3(fx * 5, fy * 5, 7)) end
    end
end)
timed("January First", "Peds", "Everyone's lying down. Nobody wants anything. Time crawls.", nil, function(s)
    MISC.SET_TIME_SCALE(0.55)
    if chaos.now() >= (s.due or 0) then
        s.due = chaos.now() + 2.5
        drunk(1.0)
        for _, p in ipairs(peds(60, 30)) do chaos.throw(p, v3(0, 0, 0.5)) end
        for _, v in ipairs(cars(80)) do VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 1.0, false) end
        chaos.notify(any{"Water...", "Who turned off the year?", "Finishing the leftovers.", "Stop yelling with your eyes.", "The bucket is near. The bucket is a friend."})
    end
end, sober)
