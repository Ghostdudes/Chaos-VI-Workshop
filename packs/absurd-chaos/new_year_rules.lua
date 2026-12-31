-- New Year as events, rules and bad behaviour: no festive models needed. Headings are in radians.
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
local function heading(e) return ENTITY.GET_ENTITY_HEADING(e) or 0 end
local function speed(e) return ENTITY.GET_ENTITY_SPEED(e) or 0 end
local function facing(e) local h = heading(e); return -math.sin(h), math.cos(h) end
local function lookAt(e, x, y) local p = chaos.coords(e); ENTITY.SET_ENTITY_HEADING(e, math.atan(-(x - p.x), y - p.y)) end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end
local function me() return chaos.mover() end
local function here() return chaos.coords(chaos.mover()) end
local function alive(e) return e and e:exists() end
local function shove(x, y, z) if chaos.vehicle() then chaos.push(me(), x, y, z) else chaos.throw(chaos.player(), v3(x, y, z)) end end
local function bang(c, up) FIRE.ADD_EXPLOSION(v3(c.x, c.y, c.z + (up or 0)), 0, 0.0, true, false, 0.3) end   -- noise only
local function lamp(c, r, g, b, range, k) GRAPHICS.DRAW_LIGHT_WITH_RANGE(c, r, g, b, range, k) end
local function pillar(c, r, g, b) for i = 0, 5 do lamp(v3(c.x, c.y, c.z + 1 + i * 3), r, g, b, 7.0, 60.0) end end
local function pressed(name) return PAD.IS_CONTROL_JUST_PRESSED(0, name) end
local function held(name) return PAD.IS_CONTROL_PRESSED(0, name) end
local function heal() local p = chaos.player(); ENTITY.SET_ENTITY_HEALTH(p, ENTITY.GET_ENTITY_MAX_HEALTH(p, false), nil, false, false) end
local function cars(r, most)
    local out, mine, c = {}, chaos.vehicle(), here()
    for _, v in ipairs(allVehicles()) do
        if #out >= (most or 40) then break end
        if v:exists() and v ~= mine and dist(chaos.coords(v), c) <= r then out[#out + 1] = v end
    end
    return out
end
local function walkers(r, most)
    local out, self = {}, chaos.player()
    for _, p in ipairs(chaos.pedsWide(r, 60)) do
        if #out >= (most or 40) then break end
        if p:exists() and p ~= self and not PED.IS_PED_DEAD_OR_DYING(p, true) and not PED.IS_PED_IN_ANY_VEHICLE(p, false, false, false) then out[#out + 1] = p end
    end
    return out
end
local function closest(list, c)
    local best, d = nil, 1e9
    for _, e in ipairs(list) do local k = dist(chaos.coords(e), c); if k < d then best, d = e, k end end
    return best, d
end
local function ahead(list, reach)   -- the nearest one in front of you
    local c, fx, fy = here(), facing(me())
    local best, d = nil, reach
    for _, e in ipairs(list) do
        local p = chaos.coords(e)
        local x, y = p.x - c.x, p.y - c.y
        local k = math.sqrt(x * x + y * y)
        if k > 0.5 and k < d and (x * fx + y * fy) / k > 0.85 then best, d = e, k end
    end
    return best
end
local function driver(v) local d = VEHICLE.GET_PED_IN_VEHICLE_SEAT(v, -1); return alive(d) and not PED.IS_PED_A_PLAYER(d) and d or nil end

-- What every effect needs and nothing more: its own state, and tidying up when it's over.
--   go(s) once on the side (may wait), frame(s, dt, t) every frame, over(s) at the end
--   s.every(key, sec) is true once per sec; s.mine(e) is removed at the end; s.cam is put away; s.clock/s.view restored
local function idea(name, category, desc, f)
    local s
    local function tidy(o)
        if o.cam then CAM.RENDER_SCRIPT_CAMS(false, false, 0, true, false, 0); CAM.DESTROY_CAM(o.cam, false); o.cam = nil end
        if o.slowed then MISC.SET_TIME_SCALE(1.0) end
        for _, e in ipairs(o.things) do if e:exists() then chaos.remove(e) end end
        o.things = {}
    end
    local function finish()
        if not s then return end
        local o = s
        s, o.live = nil, false
        if f.over then f.over(o) end
        tidy(o)
    end
    chaos.effect{
        name = name, category = category, type = f.type or "short", desc = desc,
        start = function()
            finish()
            local o = {live = true, things = {}, due = {}, began = chaos.now()}
            function o.on() return o.live end
            function o.every(key, sec)
                if chaos.now() < (o.due[key] or 0) then return false end
                o.due[key] = chaos.now() + sec
                return true
            end
            function o.mine(e)
                if not e then return nil end
                if not o.live then chaos.remove(e) return nil end
                o.things[#o.things + 1] = e
                return e
            end
            function o.pace(k) o.slowed = true; MISC.SET_TIME_SCALE(k) end
            function o.camera()   -- a camera of its own; nil when the game gives none
                if not o.cam and not o.nocam then
                    local c = CAM.CREATE_CAMERA("DEFAULT_SCRIPTED_CAMERA", true)
                    if c and c ~= 0 and c ~= -1 then
                        o.cam = c
                        CAM.SET_CAM_ACTIVE(c, true)
                        CAM.RENDER_SCRIPT_CAMS(true, false, 0, true, false, 0)
                    else o.nocam = true; chaos.log(name .. ": the game gave no camera") end
                end
                return o.cam
            end
            function o.film(x, y, z, at, fov)
                local c = o.camera()
                if not c then return end
                CAM.SET_CAM_COORD(c, v3(x, y, z), false)
                CAM.POINT_CAM_AT_ENTITY(c, at or me(), v3(0, 0, 0.3), true)
                CAM.SET_CAM_FOV(c, fov or 55.0)
            end
            s = o
            if f.go then chaos.run(function() f.go(o) end) end
        end,
        tick = function(dt) if s and f.frame then f.frame(s, dt, chaos.now() - s.began) end end,
        stop = finish,
    }
end


idea("December 31st Forever", "Time", "One minute to midnight. It will never end.", {go = function(s)
    while s.on() do
        CLOCK.SET_CLOCK_TIME(23, 59, 0, false)
        for n = 5, 1, -1 do if not s.on() then return end; chaos.notify(n .. "..."); chaos.wait(900) end
        if not s.on() then return end
        s.n = (s.n or 0) + 1
        chaos.notify(any{"Cancelled. One more time.", "Somebody sneezed. Start over!", "The president forgot his lines. Take " .. s.n .. ".", "The year froze. Rebooting."})
        s.pace(0.15); chaos.wait(600); if s.on() then s.pace(1.0) end   -- the world trips over midnight
        chaos.wait(1500)
    end
end, over = function()
    CLOCK.SET_CLOCK_TIME(0, 0, 0, false)
    chaos.notify("Fine. HAPPY NEW YEAR.")
    local c = here()
    for i = 1, 8 do bang(v3(c.x + math.cos(i) * 18, c.y + math.sin(i) * 18, c.z), 20 + i * 2) end
end})

idea("Make a Wish", "Player", "Stand still for health. Drive for speed. Honk for the sky. Wishes are taken literally.", {frame = function(s, _, t)
    if not s.ask then
        if not s.every("rest", 4) then return end
        s.ask, s.moved, s.stood = t, 0, 0
        chaos.notify("Make a wish! Still = health, moving = speed, horn or jump = sky.")
        return
    end
    if speed(me()) > 4 then s.moved = s.moved + 1 else s.stood = s.stood + 1 end
    local sky = pressed("INPUT_VEH_HORN") or pressed("INPUT_JUMP")
    if sky then chaos.notify("Wish: sky. Granted, lovely view."); shove(0, 0, 22); s.ask = nil
    elseif t - s.ask > 5 then
        if s.stood > s.moved then heal(); chaos.notify("Wish: health. Here. Stay well."); chaos.push(me(), 0, 0, 1)
        else local fx, fy = facing(me()); chaos.notify("Wish: speed. No further questions."); shove(fx * 40, fy * 40, 2) end
        s.ask = nil
    end
end})

idea("My New Year's Resolution", "Player", "You made a promise. Break it and your conscience hits first.", {frame = function(s, _, t)
    if not s.vow or t > s.till then
        if s.vow and not s.broken then chaos.notify("Promise kept! For ten whole seconds. A record."); heal() end
        s.vow = any{{"won't speed", function() return speed(me()) > 17 end}, {"won't honk or jump", function() return pressed("INPUT_VEH_HORN") or pressed("INPUT_JUMP") end},
            {"won't stand still", function() return speed(me()) < 0.5 end}, {"won't punch or shoot", function() return PED.IS_PED_SHOOTING(chaos.player()) or pressed("INPUT_ATTACK") end}}
        s.from, s.till, s.broken = t + 2.5, t + 12.5, false
        chaos.notify("This year I " .. s.vow[1] .. "!")
        return
    end
    if t > s.from and not s.broken and s.vow[2]() then
        s.broken, s.till = true, t + 3
        chaos.notify(any{"Broke it! Starting tomorrow, for real.", "Conscience: SHAME!", "Not even two seconds."})
        local a = rnd(0, TAU); shove(math.cos(a) * 11, math.sin(a) * 11, 6)
    end
end})

idea("Secret Santa Gave Away Your Car", "Vehicles", "A pedestrian got the keys. You're a passenger now.", {frame = function(s)
    local v = chaos.vehicle()
    if s.lucky and alive(s.lucky) and v == s.v then
        if s.every("say", 5) then
            TASK.TASK_VEHICLE_DRIVE_WANDER(s.lucky, v, 38.0, 786468, false)
            chaos.notify("New owner: " .. any{"Which one's the brake?", "No license, but I have a dream!", "This gift is the bomb! Hopefully not.", "Buckle up, it's my first time."})
        end
        return
    end
    if not v or not s.every("gift", 3) or not VEHICLE.IS_VEHICLE_SEAT_FREE(v, 0) then return end
    local p = closest(walkers(70, 25), here())
    if not p then return end
    PED.SET_PED_INTO_VEHICLE(chaos.player(), v, 0)
    TASK.CLEAR_PED_TASKS_IMMEDIATELY(p, false, false)
    PED.SET_PED_INTO_VEHICLE(p, v, -1)
    TASK.TASK_VEHICLE_DRIVE_WANDER(p, v, 38.0, 786468, false)
    s.lucky, s.v = p, v
    chaos.notify("Secret Santa: I gave your car away. You're welcome.")
end, over = function(s)
    if alive(s.lucky) and alive(s.v) and chaos.vehicle() == s.v then
        TASK.CLEAR_PED_TASKS_IMMEDIATELY(s.lucky, false, false)
        if VEHICLE.IS_VEHICLE_SEAT_FREE(s.v, -1) then PED.SET_PED_INTO_VEHICLE(chaos.player(), s.v, -1) end
        chaos.notify("Gift returned with receipt.")
    end
end})

idea("Short-Circuited Lights", "Vehicles", "A spark jumps from car to car. Sooner or later it'll get to you.", {frame = function(s)
    if s.at then lamp(v3(s.at.x, s.at.y, s.at.z + 1.5), 120, 200, 255, 9.0, 220.0) end
    if not s.every("jump", 0.45) then return end
    s.hit = s.hit or {}
    local c = here()
    local from = s.at or c
    if s.at and dist(s.at, c) < 9 and (s.n or 0) > 4 then
        chaos.notify("BZZZT! You're the fuse."); shove(rnd(-5, 5), rnd(-5, 5), 8)
        s.at, s.hit, s.n = nil, {}, 0
        return
    end
    local nextOne, best
    for _, v in ipairs(cars(80, 40)) do
        if not s.hit[tostring(v)] then local d = dist(chaos.coords(v), from); if not best or d < best then nextOne, best = v, d end end
    end
    if not nextOne then s.hit, s.at, s.n = {}, nil, 0 return end
    s.hit[tostring(nextOne)] = true
    s.n = (s.n or 0) + 1
    s.at = chaos.coords(nextOne)
    chaos.push(nextOne, 0, 0, 5)
    VEHICLE.SET_VEHICLE_ALARM(nextOne, true)
end})

idea("Living Christmas Tree", "Peds", "Nobody bought a tree, so the pedestrians became one. It spins and blinks.", {go = function(s)
    local c, fx, fy = here(), facing(me())
    s.c = v3(c.x + fx * 9, c.y + fy * 9, 0)
    s.c.z = floor(s.c.x, s.c.y, c.z)
    s.tree = {}
    for _, p in ipairs(walkers(120, 22)) do ENTITY.FREEZE_ENTITY_POSITION(p, true); s.tree[#s.tree + 1] = p end
    chaos.notify(#s.tree > 5 and "The pedestrians formed a tree. Don't breathe." or "The tree came out bald. Not enough people.")
end, frame = function(s, _, t)
    if not s.tree then return end
    local rows, i = {8, 6, 4, 3, 1}, 0
    for row, n in ipairs(rows) do
        for k = 1, n do
            i = i + 1
            local p = s.tree[i]
            if alive(p) then
                local a, r = k / n * TAU + t * (row % 2 == 0 and 0.8 or -0.8), (#rows - row) * 0.75
                local x, y, z = s.c.x + math.cos(a) * r, s.c.y + math.sin(a) * r, s.c.z + 1 + (row - 1) * 1.7
                put(p, x, y, z); ENTITY.SET_ENTITY_HEADING(p, a - math.pi / 2)
            end
        end
        local on = math.floor(t * 3 + row) % 3
        lamp(v3(s.c.x, s.c.y, s.c.z + row * 1.7), on == 0 and 255 or 0, on == 1 and 255 or 0, on == 2 and 255 or 40, 6.0, 90.0)
    end
end, over = function(s)
    for _, p in ipairs(s.tree or {}) do if p:exists() then ENTITY.FREEZE_ENTITY_POSITION(p, false); chaos.throw(p, v3(rnd(-3, 3), rnd(-3, 3), 1)) end end
    if s.tree and #s.tree > 0 then chaos.notify("The tree shed its needles.") end
end})

idea("Black Ice, No Salt Trucks", "Vehicles", "No snow, but there's ice. Cars go where they were going, not where they steer.", {frame = function(s, dt)
    if s.every("list", 0.5) then s.list = cars(60, 16) end
    s.was, s.vel = s.was or {}, s.vel or {}
    local list = {table.unpack(s.list or {})}
    list[#list + 1] = chaos.vehicle()
    for _, v in ipairs(list) do
        if v:exists() and dt > 0 then
            local k, c = tostring(v), chaos.coords(v)
            local w = s.was[k]
            if w then
                local x, y = (c.x - w.x) / dt, (c.y - w.y) / dt
                if x * x + y * y < 6400 then
                    local o = s.vel[k] or {x, y}
                    local fx, fy = facing(v)
                    local go = speed(v)
                    o[1], o[2] = o[1] * 0.985 + fx * go * 0.015, o[2] * 0.985 + fy * go * 0.015   -- the wheel hardly matters
                    s.vel[k] = o
                    if not ENTITY.IS_ENTITY_IN_AIR(v) and go > 4 then ENTITY.SET_ENTITY_VELOCITY(v, v3(o[1], o[2], (c.z - w.z) / dt)) end
                else s.vel[k] = nil end
            end
            s.was[k] = c
        end
    end
end})

idea("Which One of You Is Santa?", "Peds", "He's among the pedestrians, without the beard. You'll hear a \"ho-ho\" near him. The rest get offended.", {frame = function(s)
    local c = here()
    s.no = s.no or {}
    if not alive(s.santa) or dist(chaos.coords(s.santa), c) > 80 then
        if not s.every("pick", 2) then return end
        s.santa, s.no = any(walkers(50, 25)), {}
        if s.santa then chaos.notify("One of the pedestrians is Santa. Walk right up and check.") end
        return
    end
    local d = dist(chaos.coords(s.santa), c)
    if d < 14 and s.every("ho", 2.5) then chaos.notify(d < 6 and "HO-HO-HO!" or "...ho-ho...") end
    local p, near = closest(walkers(5, 10), c)
    if not p or near > 1.8 or s.no[tostring(p)] then return end
    s.no[tostring(p)] = true
    if p == s.santa then
        chaos.notify("Santa: Shh! I'm on vacation. Have some health, and you never saw me.")
        heal(); bang(c, 14); s.santa = nil
    else
        chaos.notify("Pedestrian: " .. any{"I'm not Santa, I'm Gary!", "YOU'RE Santa!", "Where do you see a beard?!"})
        local x, y = facing(p); shove(x * 5, y * 5, 3)
    end
end})

idea("Invisible Snowball Fight", "Peds", "Pedestrians throw glowing snowballs at you. Dodge. Punch or honk to throw one back.", {frame = function(s, dt)
    s.balls = s.balls or {}
    local c = here()
    if s.every("throw", 0.9) then
        local p = any(walkers(30, 20))
        local a = p and chaos.coords(p) or v3(c.x + rnd(-20, 20), c.y + rnd(-20, 20), c.z)
        if p then lookAt(p, c.x, c.y) end
        s.balls[#s.balls + 1] = {a = a, b = c, t = 0}
    end
    if (pressed("INPUT_ATTACK") or pressed("INPUT_VEH_HORN")) and s.every("mine", 0.5) then
        local p = ahead(walkers(35, 20), 35)
        if p then s.balls[#s.balls + 1] = {a = c, b = chaos.coords(p), t = 0, at = p} end
    end
    for i = #s.balls, 1, -1 do
        local b = s.balls[i]
        b.t = b.t + dt / 0.9
        local x, y, z = b.a.x + (b.b.x - b.a.x) * b.t, b.a.y + (b.b.y - b.a.y) * b.t, b.a.z + (b.b.z - b.a.z) * b.t + math.sin(math.min(1, b.t) * math.pi) * 4 + 0.6
        lamp(v3(x, y, z), 230, 240, 255, 3.0, 160.0)
        if b.t >= 1 then
            table.remove(s.balls, i)
            if b.at then if alive(b.at) then chaos.throw(b.at, v3((b.b.x - b.a.x) * 0.3, (b.b.y - b.a.y) * 0.3, 4)); s.me = (s.me or 0) + 1; chaos.notify("Hit! Score " .. s.me .. " : " .. (s.they or 0)) end
            elseif dist(b.b, c) < 2.2 then
                s.they = (s.they or 0) + 1
                chaos.notify("Snowball to the forehead! Score " .. (s.me or 0) .. " : " .. s.they)
                shove((b.b.x - b.a.x) * 0.25, (b.b.y - b.a.y) * 0.25, 3)
            end
        end
    end
end})

idea("Advent Calendar", "World", "Every window is stronger than the last. Better not live to see the twenty-fifth.", {go = function(s)
    local doors = {
        {"cars jumped", function(n) for _, v in ipairs(cars(90, n)) do chaos.push(v, 0, 0, 7 + n * 0.3) end end},
        {"firecrackers", function(n) local c = here(); for _ = 1, n do bang(v3(c.x + rnd(-20, 20), c.y + rnd(-20, 20), c.z), rnd(12, 25)) end end},
        {"pedestrians greeted in person", function(n) for _, p in ipairs(walkers(60, n)) do chaos.throw(p, v3(rnd(-2, 2), rnd(-2, 2), 4 + n * 0.4)) end end},
        {"kicks for you", function(n) local a = rnd(0, TAU); shove(math.cos(a) * n, math.sin(a) * n, 3 + n * 0.4) end},
        {"hours flew by", function(n) CLOCK.ADD_TO_CLOCK_TIME(math.min(n, 23), 0, 0) end}}
    local n = 0
    while s.on() do
        n = n + 1
        local d = doors[(n - 1) % #doors + 1]
        chaos.notify("Window " .. n .. ": " .. d[1] .. " ×" .. n)
        d[2](n)
        chaos.wait(math.max(1200, 4000 - n * 180))
    end
end})

idea("A Year in a Minute", "Time", "Twelve months in a row, each with its own quirks.", {go = function(s)
    local function folk(r, n, f) for _, p in ipairs(walkers(r, n)) do f(p) end end
    local year = {
        {"JANUARY. Everyone's lying down.", function() folk(60, 25, function(p) chaos.throw(p, v3(0, 0, 0.5)) end) end},
        {"FEBRUARY. Everyone's stuck in traffic.", function() for _, v in ipairs(cars(90)) do VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 0.0, false) end end},
        {"MARCH. Mating season. Pedestrians yell and jump.", function() folk(60, 25, function(p) chaos.push(p, 0, 0, 6) end) end},
        {"APRIL. Fooled you! You're facing the wrong way.", function() ENTITY.SET_ENTITY_HEADING(me(), heading(me()) + math.pi) end},
        {"MAY. Barbecue. Something's burning.", function() local c, a = here(), rnd(0, TAU); bang(v3(c.x + math.cos(a) * 12, c.y + math.sin(a) * 12, c.z)) end},
        {"JUNE. Vacation! You're swept away.", function() shove(0, 0, 13) end},
        {"JULY. Thunderstorm.", function() chaos.setWeather("am_thunder_storm") end},
        {"AUGUST. Heat wave, everyone crawls.", function() chaos.clearWeather(); s.pace(0.5) end},
        {"SEPTEMBER. Back to school! Everyone runs to you.", function() s.pace(1.0); folk(60, 20, function(p) TASK.TASK_GO_TO_ENTITY(p, chaos.player(), 4000, 1.0, 3.0) end) end},
        {"OCTOBER. Dark by lunchtime.", function() CLOCK.SET_CLOCK_TIME(20, 30, 0, false) end},
        {"NOVEMBER. Nothing. Just November.", function() end},
        {"DECEMBER. We made it!", function() CLOCK.SET_CLOCK_TIME(0, 0, 0, false); local c = here(); for i = 1, 9 do bang(v3(c.x + math.cos(i) * 20, c.y + math.sin(i) * 20, c.z), 22) end end}}
    for i = 1, 24 do
        if not s.on() then return end
        local m = year[(i - 1) % 12 + 1]
        chaos.notify(m[1]); m[2]()
        chaos.wait(3500)
    end
end, over = function() chaos.clearWeather() end})

idea("One More Spoonful", "Player", "You overate. You can't go fast, but your burps knock people over.", {frame = function(s)
    local v = chaos.vehicle()
    PED.SET_PED_MOVE_RATE_OVERRIDE(chaos.player(), 0.6)
    if v and speed(v) > 11 and not ENTITY.IS_ENTITY_IN_AIR(v) then VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 11.0, false) end
    if s.every("burp", 5) then
        chaos.notify(any{"BUUUURP. Pardon me.", "Grandma: More potato salad?", "Belt undone. Breathing easier.", "The meat jelly wants back out."})
        CAM.SHAKE_GAMEPLAY_CAM(chaos.joaat("JOLT_SHAKE"), 0.6)
        local c, fx, fy = here(), facing(me())
        local list = cars(18)
        for _, e in ipairs(list) do local p = chaos.coords(e); if (p.x - c.x) * fx + (p.y - c.y) * fy > 0 then chaos.push(e, fx * 10, fy * 10, 3) end end
        for _, e in ipairs(walkers(14)) do local p = chaos.coords(e); if (p.x - c.x) * fx + (p.y - c.y) * fy > 0 then chaos.throw(e, v3(fx * 9, fy * 9, 4)) end end
    end
end, over = function() PED.SET_PED_MOVE_RATE_OVERRIDE(chaos.player(), 1.0) end})

idea("Mass Mailing", "Player", "All your contacts are greeting you at once. Your phone's heating up.", {frame = function(s)
    s.gap = s.gap or 3
    if not s.every("sms", s.gap) then return end
    s.n = (s.n or 0) + 1
    if s.gap < 0.35 then
        chaos.notify("YOUR PHONE OVERHEATED!")
        bang(here(), 1); shove(rnd(-6, 6), rnd(-6, 6), 10)
        s.gap, s.n = 3, 0
        return
    end
    s.gap = s.gap * 0.86
    chaos.notify(any{"Aunt Linda", "Dentist", "Bank", "Old job", "Unknown number", "Neighbors' group chat", "Oleg (don't answer)", "Delivery service"} .. ": " ..
        any{"May the Year of the Goose bring you a goose!", "Happy holidays! You owe 0.03.", "I wish me the same as you.", "Joy, health, call me back.", "[card failed to load]", "This isn't for you, but same to you."})
end})

idea("Wrong Car, Happy New Year", "Vehicles", "All the cars are identical. Every eight seconds you're sitting in the wrong one.", {frame = function(s)
    local v = chaos.vehicle()
    if not v or not s.every("wrong", 8) then return end
    if not s.first then s.first = true return end
    local other, best
    for _, c in ipairs(cars(120, 50)) do local d = driver(c); if d then local k = dist(chaos.coords(c), here()); if not best or k < best then other, best = c, k end end end
    if not other then return end
    local d, p = driver(other), chaos.player()
    TASK.CLEAR_PED_TASKS_IMMEDIATELY(d, false, false)
    TASK.CLEAR_PED_TASKS_IMMEDIATELY(p, false, false)
    PED.SET_PED_INTO_VEHICLE(p, other, -1)
    PED.SET_PED_INTO_VEHICLE(d, v, -1)
    TASK.TASK_VEHICLE_DRIVE_WANDER(d, v, 18.0, 786468, false)
    chaos.notify(any{"This isn't your car!", "The key fits. Strange.", "\"Who are you?\" \"I live here!\"", "Same car, same wheel, different life."})
end})

idea("Holiday Gridlock", "Vehicles", "December 31st, six p.m. Everyone's stuck, out of their cars and arguing.", {frame = function(s)
    if s.every("list", 0.6) then s.list = cars(90, 40) end
    for _, v in ipairs(s.list or {}) do if v:exists() and not ENTITY.IS_ENTITY_IN_AIR(v) then VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 0.0, false) end end
    if s.every("out", 3) then
        for i, v in ipairs(s.list or {}) do
            local d = v:exists() and driver(v)
            if d and i % 3 == 0 then TASK.TASK_LEAVE_ANY_VEHICLE(d, 0, 0) elseif v:exists() and i % 3 == 1 then VEHICLE.SET_VEHICLE_ALARM(v, true) end
        end
        chaos.notify("Driver: " .. any{"MY CAKE IS MELTING!", "Who blocked the road?!", "Let's celebrate here. Anyone got champagne?", "I've been here since the twenty-ninth."})
    end
end, over = function(s)
    for _, v in ipairs(s.list or {}) do if v:exists() then VEHICLE.SET_VEHICLE_ALARM(v, false) end end
end})

idea("Christmas Loan", "Vehicles", "Debt collectors take your car piece by piece.", {frame = function(s)
    local v = chaos.vehicle()
    if not v then if s.every("foot", 9) then chaos.notify("Debt collector: On foot? We'll take the shoes.") end return end
    if v ~= s.v then s.v, s.n = v, 0 end
    if not s.every("take", 4) then return end
    s.n = s.n + 1
    if s.n <= 4 then VEHICLE.SET_VEHICLE_DOOR_BROKEN(v, s.n - 1, false); chaos.notify("Payment " .. s.n .. ": a door. Feeling a draft?")
    elseif s.n <= 8 then VEHICLE.REMOVE_VEHICLE_WINDOW(v, s.n - 5); chaos.notify("Payment " .. s.n .. ": a window. Fresh air.")
    elseif s.n <= 10 then VEHICLE.SET_VEHICLE_DOOR_BROKEN(v, s.n - 5, false); chaos.notify("Payment " .. s.n .. ": " .. (s.n == 9 and "the hood." or "the trunk. Presents included."))
    elseif s.n <= 12 then VEHICLE.SET_VEHICLE_TYRE_BURST(v, s.n - 11, true, 1000.0); chaos.notify("Payment " .. s.n .. ": a wheel.")
    else chaos.notify("Debt collector: Only the interest is left. Keep it.") end
end})

idea("A Toast!", "Player", "You can't refuse. Every toast makes the world softer.", {frame = function(s, dt, t)
    if s.every("toast", 7) then
        s.n = math.min(6, (s.n or 0) + 1)
        PED._SET_PED_DRUNKNESS(chaos.player(), true, s.n / 6)
        chaos.notify("Toast " .. s.n .. ": " .. any{"To our moms!", "To those behind the wheel! ...wait.", "To it not going like last time!", "To asphalt!", "One more before the next one!", "Do you even respect me?"})
        CAM.SHAKE_GAMEPLAY_CAM(chaos.joaat("DRUNK_SHAKE"), s.n * 0.5)
        if s.n == 6 and not chaos.vehicle() then chaos.knockOut(); chaos.notify("Lying down. Just for a minute.") end
    end
    local v = chaos.vehicle()
    if v and speed(v) > 3 then ENTITY.SET_ENTITY_HEADING(v, heading(v) + math.sin(t * 1.7) * dt * 0.12 * (s.n or 0)) end
    if (s.n or 0) >= 4 then s.pace(1 - 0.12 * (s.n - 3) + 0.1 * math.sin(t * 2)) end
end, over = function() PED._SET_PED_DRUNKNESS(chaos.player(), false, 0.0); CAM.STOP_GAMEPLAY_CAM_SHAKING(true) end})

idea("You're the Firework", "Player", "The fuse burns for five seconds. Everyone can see the show, especially you.", {frame = function(s, dt)
    s.t = (s.t or 0) + dt
    local e = me()
    local c = chaos.coords(e)
    if s.t < 5 then
        lamp(v3(c.x, c.y, c.z + 0.3), 255, 160, 0, 3.0, 60 + 120 * math.random())
        if s.every("fuse", 1) then chaos.notify("Fssss... " .. math.ceil(5 - s.t)) end
    elseif not s.up then
        s.up, s.from = true, c.z
        chaos.notify("WHEEEEEEE!"); shove(0, 0, 26)
    elseif not s.burst and s.t > 6.6 then
        s.burst = s.t
        s.pace(0.25)
        for i = 1, 12 do bang(v3(c.x + math.cos(i / 12 * TAU) * 9, c.y + math.sin(i / 12 * TAU) * 9, c.z), rnd(-2, 4)) end
        for _, p in ipairs(walkers(80, 25)) do lookAt(p, c.x, c.y); chaos.push(p, 0, 0, 4) end
        chaos.notify("KA-BOOM! Crowd: OOOOOH!")
    elseif s.burst then
        for i = 1, 8 do
            local a, r = i / 8 * TAU, (s.t - s.burst) * 14
            lamp(v3(c.x + math.cos(a) * r, c.y + math.sin(a) * r, c.z), i % 3 == 0 and 255 or 60, i % 3 == 1 and 255 or 60, i % 3 == 2 and 255 or 60, 9.0, 150.0)
        end
        if s.t > s.burst + 0.6 then s.pace(1.0) end
        if s.t > s.burst + 14 then s.t, s.up, s.burst = 0, false, nil end
    end
end})

idea("Falling Star", "World", "A star falls nearby. Get under it and you're lucky. If you don't, the asphalt is.", {frame = function(s, dt)
    local c = here()
    if not s.x then
        if not s.every("rest", 2) then return end
        local a, r = rnd(0, TAU), rnd(8, 20) + speed(me()) * 2
        s.x, s.y, s.h = c.x + math.cos(a) * r, c.y + math.sin(a) * r, 60
        s.z = floor(s.x, s.y, c.z)
        chaos.notify("A star is falling! Run under it!")
    end
    s.h = s.h - dt * 11
    lamp(v3(s.x, s.y, s.z + math.max(0.5, s.h)), 200, 220, 255, 12.0, 250.0)
    lamp(v3(s.x, s.y, s.z + 0.7), 255, 255, 120, 5.0, 70.0)   -- where it lands
    if s.h > 0 then return end
    local d = math.sqrt((c.x - s.x) ^ 2 + (c.y - s.y) ^ 2)
    if d < 5 then
        s.n = (s.n or 0) + 1
        chaos.notify("CAUGHT! Stars: " .. s.n .. ". Wish granted: you're healthy."); heal(); PLAYER.CLEAR_PLAYER_WANTED_LEVEL(chaos.player())
    else
        chaos.notify("Missed. The star made a wish on you.")
        bang(v3(s.x, s.y, s.z), 1)
        for _, v in ipairs(cars(60)) do if dist(chaos.coords(v), v3(s.x, s.y, s.z)) < 14 then chaos.push(v, rnd(-4, 4), rnd(-4, 4), 10) end end
    end
    s.x = nil
end})

idea("Forty Below", "Player", "You're freezing. Warm up with people, cars or movement, or you'll turn into an icicle.", {frame = function(s, dt)
    s.warm = s.warm or 100
    local c, e = here(), me()
    if s.ice then
        lamp(v3(c.x, c.y, c.z + 1), 60, 160, 255, 6.0, 170.0)
        if chaos.now() > s.ice then ENTITY.FREEZE_ENTITY_POSITION(s.who, false); s.ice, s.warm = nil, 60; chaos.notify("Thawed out. For now.") end
        return
    end
    if s.every("near", 0.5) then s.heat = #walkers(4, 5) * 14 + (chaos.vehicle() and 0 or #cars(5, 3) * 10) end
    s.warm = math.min(100, s.warm + dt * ((s.heat or 0) + math.min(12, speed(e) * 0.8) - 11))
    if s.every("shiver", 4) then chaos.notify("Warmth: " .. math.max(0, math.floor(s.warm)) .. "%. " .. (s.warm < 35 and "Hug somebody!" or s.warm < 70 and "Teeth chattering." or "Bearable.")) end
    if s.warm <= 0 then
        s.ice, s.who = chaos.now() + 3, e
        ENTITY.FREEZE_ENTITY_POSITION(e, true)
        chaos.notify("You're an icicle.")
    end
end, over = function(s) if s.ice and alive(s.who) then ENTITY.FREEZE_ENTITY_POSITION(s.who, false) end end})

idea("Naughty or Nice", "Player", "For twenty seconds everything you do is written down. Then it's read out.", {frame = function(s, _, t)
    s.from, s.sins = s.from or t, s.sins or {}
    local function sin(key, name) if s.every(key, 3) then s.sins[name] = (s.sins[name] or 0) + 1; s.total = (s.total or 0) + 1; chaos.notify("*pen scratching*") end end
    local v = speed(me())
    if (s.v or v) - v > 6 then sin("crash", "ramming") end
    if v > 28 then sin("fast", "speeding") end
    if PED.IS_PED_SHOOTING(chaos.player()) then sin("shot", "shooting") end
    if pressed("INPUT_VEH_HORN") then sin("horn", "honking at people") end
    if (PLAYER.GET_PLAYER_WANTED_LEVEL(chaos.player()) or 0) > 0 then sin("star", "police interest") end
    s.v = v
    if t - s.from < 20 then return end
    local said = {}
    for name, n in pairs(s.sins) do said[#said + 1] = name .. " ×" .. n end
    if (s.total or 0) <= 1 then chaos.notify("NICE LIST! Present: health. Nobody believes it."); heal()
    else
        chaos.notify("NAUGHTY LIST: " .. table.concat(said, ", ") .. ". Coal issued.")
        shove(rnd(-4, 4), rnd(-4, 4), math.min(24, 4 + s.total * 3)); bang(here(), 2)
    end
    s.from, s.sins, s.total = t, {}, 0
end})

idea("Karaoke in the Cold", "Player", "Hit the horn or jump right on the flash. Hit it and the crowd cheers. Miss and the crowd remembers.", {frame = function(s, _, t)
    local beat = 1.1
    local k = t / beat
    local off = math.abs(k - math.floor(k + 0.5)) * beat   -- seconds to the nearest beat
    local c = here()
    lamp(v3(c.x, c.y, c.z + 3), 255, 60, 200, 12.0, off < 0.16 and 220.0 or 8.0)
    if s.every("told", 20) then chaos.notify("Horn or jump on the flash!") end
    if not (pressed("INPUT_VEH_HORN") or pressed("INPUT_JUMP")) then return end
    if off < 0.22 then
        s.combo = (s.combo or 0) + 1
        chaos.notify("ON KEY! Combo " .. s.combo)
        for _, p in ipairs(walkers(40, 20)) do chaos.push(p, 0, 0, 2 + math.min(6, s.combo)) end
        for _, v in ipairs(cars(50, 20)) do chaos.push(v, 0, 0, 1 + math.min(8, s.combo)) end
        if s.combo % 5 == 0 then bang(c, 16); heal(); chaos.notify("HIT OF THE YEAR!") end
    else
        if (s.combo or 0) > 0 then chaos.notify("Missed. A dog howled.") end
        s.combo = 0
    end
end})

idea("Holiday Fortune-Telling", "World", "Predictions come true in five seconds. Every last one.", {go = function(s)
    local fate = {
        {"you will meet something. Made of metal.", function() local v = closest(cars(70), here()); if v then local c = here(); lookAt(v, c.x, c.y); VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 26.0, false) end end},
        {"you will grow taller. By about ten meters.", function() shove(0, 0, 15) end},
        {"people will be drawn to you.", function() for _, p in ipairs(walkers(60, 20)) do TASK.TASK_GO_TO_ENTITY(p, chaos.player(), 6000, 0.5, 3.0) end end},
        {"someone with a badge will take an interest.", function() PLAYER.VI_RAISE_PLAYER_WANTED_LEVEL(chaos.player(), 1) end},
        {"night will come early.", function() CLOCK.SET_CLOCK_TIME(1, 0, 0, false) end},
        {"someone will leave your life. Upwards.", function() local v = closest(cars(60), here()); if v then chaos.push(v, 0, 0, 30) end end},
        {"there's a road ahead. Backwards.", function() local e = me(); local v = speed(e); ENTITY.SET_ENTITY_HEADING(e, heading(e) + math.pi); if chaos.vehicle() then VEHICLE.SET_VEHICLE_FORWARD_SPEED(e, v, false) end end},
        {"your health will improve.", heal}}
    while s.on() do
        local f = table.remove(fate, math.random(#fate))
        table.insert(fate, 1, f)
        chaos.notify("Fortune-teller: " .. f[1])
        chaos.wait(5000)
        if not s.on() then return end
        f[2]()
        chaos.notify("It came true.")
        chaos.wait(2500)
    end
end})

idea("Kids in the Back Seat", "Vehicles", "They're going to grandma's and pressing everything that can be pressed.", {frame = function(s)
    local v = chaos.vehicle()
    if not v or not s.every("press", 2.4) then return end
    s.v = v
    local what = math.random(6)
    if what == 1 then VEHICLE.SET_VEHICLE_DOOR_OPEN(v, math.random(2, 3), false, false); chaos.notify("Kids: WHAT HAPPENS IF YOU OPEN IT?")
    elseif what == 2 then VEHICLE.ROLL_DOWN_WINDOWS(v); chaos.notify("Kids: BREEZE!")
    elseif what == 3 then AUDIO.SKIP_RADIO_FORWARD(); chaos.notify("Kids: ANOTHER ONE! ANOTHER ONE! NOT THAT ONE!")
    elseif what == 4 then VEHICLE.SET_VEHICLE_DOOR_OPEN(v, 5, false, false); chaos.notify("Kids: Are the presents in the trunk? Oh, there they are, on the road.")
    elseif what == 5 then s.lights = not s.lights; VEHICLE.SET_VEHICLE_LIGHTS(v, s.lights and 1 or 2); chaos.notify("Kids: DISCO!")
    else chaos.notify("Kids: " .. any{"ARE WE THERE YET?", "He's TOUCHING me!", "I need to pee.", "Do geese sleep standing up?", "Are we there yet? How about now?"}) end
end, over = function(s) if alive(s.v) then VEHICLE.SET_VEHICLE_LIGHTS(s.v, 0); VEHICLE.SET_VEHICLE_DOORS_SHUT(s.v, false) end end})
