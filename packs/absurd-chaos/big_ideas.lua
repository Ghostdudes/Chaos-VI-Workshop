-- Effects that each do something of their own: cameras, rules, powers, small games, time. Nothing here is about things
-- falling around you. Headings are in radians.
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

-- ================================================================ The camera

idea("GTA 1997", "Player", "The view from above, like the very first game. Good luck with the corners.", {frame = function(s)
    local c = here()
    s.up = (s.up or 30) + (30 + speed(me()) * 0.7 - (s.up or 30)) * 0.03   -- higher the faster you go, as it was then
    s.film(c.x, c.y - 1.5, c.z + s.up, nil, 50.0)
end})

idea("You're Under Surveillance", "Player", "You're only seen through street cameras. They switch as you walk away.", {frame = function(s)
    local c = here()
    if not s.at or dist(s.at, c) > 38 then
        local fx, fy = facing(me())
        local side = any{-1, 1} * rnd(6, 10)
        s.at = v3(c.x + fx * 24 + fy * side, c.y + fy * 24 - fx * side, c.z + rnd(6, 10))
        s.n = (s.n or math.random(10, 80)) + 1
        chaos.notify("CAMERA " .. s.n .. " ● REC")
    end
    s.film(s.at.x, s.at.y, s.at.z, nil, 40.0 + 6 * math.sin(chaos.now() * 0.8))
end})

idea("Director on Something", "Player", "A brilliant new angle every two seconds.", {frame = function(s)
    if s.every("cut", 2.2) then
        s.shot = ((s.shot or 0) + math.random(1, 4)) % 5
        s.a = rnd(0, TAU)
        if math.random() < 0.4 then chaos.notify("Director: " .. any{"Brilliant!", "More suffering!", "Cut! No, don't cut!", "Who let asphalt in here?", "The Oscar is ours."}) end
    end
    local c, fx, fy = here(), facing(me())
    if s.shot == 0 then s.film(c.x + fy * 2.5, c.y - fx * 2.5, c.z - 0.4, nil, 80.0)                       -- by the wheels
    elseif s.shot == 1 then s.film(c.x + 1, c.y, c.z + 60, nil, 20.0)                                      -- from orbit
    elseif s.shot == 2 then s.film(c.x + fx * 6, c.y + fy * 6, c.z + 0.6, nil, 65.0)                       -- running away from you
    elseif s.shot == 3 then local a = s.a + chaos.now() * 2.5; s.film(c.x + math.cos(a) * 7, c.y + math.sin(a) * 7, c.z + 2, nil, 50.0)
    else s.film(c.x + math.cos(s.a) * 28, c.y + math.sin(s.a) * 28, c.z + 3, nil, 12.0) end                -- paparazzi
end})

idea("Through a Stranger's Eyes", "Player", "You see yourself through someone else's eyes. The eyes keep changing.", {frame = function(s)
    if s.eyes and (not alive(s.eyes) or dist(chaos.coords(s.eyes), here()) > 60) then s.eyes = nil; s.due.eyes = 0 end
    if s.every("eyes", s.eyes and 9 or 1.5) then
        s.eyes = any(walkers(45, 12))
        if s.eyes then chaos.notify("Watching: " .. any{"Uncle Bob", "someone with a bag", "your former neighbor", "a man with no face", "a tourist", "a shady character"}) end
    end
    if alive(s.eyes) then
        TASK.TASK_STAND_STILL(s.eyes, 500)
        local p = chaos.coords(s.eyes)
        s.film(p.x, p.y, p.z + 0.75, nil, 45.0)
    elseif s.cam then local c = here(); s.film(c.x, c.y - 8, c.z + 4) end
end})

idea("Vertigo", "Player", "The camera pulls away but you stay the same size. Hitchcock would be proud.", {frame = function(s, _, t)
    local c, fx, fy = here(), facing(me())
    local d = 12 + 9 * math.sin(t * 1.4)
    s.film(c.x - fx * d, c.y - fy * d, c.z + 1.5 + d * 0.12, nil, math.deg(2 * math.atan(3.2 / d)))   -- you keep your size, the world doesn't
end})

idea("Face to Face", "Player", "The camera looks at you from the front. You'll find out what's ahead on impact.", {frame = function(s)
    local c, fx, fy = here(), facing(me())
    s.film(c.x + fx * 6.5, c.y + fy * 6.5, c.z + 1.4, nil, 60.0)
end})

idea("Platformer", "Player", "Strictly side view. Now find the mushrooms and the princess.", {frame = function(s)
    local c = here()
    s.x = (s.x or c.x) + (c.x - (s.x or c.x)) * 0.15
    s.film(s.x, c.y - 20, c.z + 2.5, nil, 40.0)
    if s.every("coin", 5) then s.n = (s.n or 0) + 1; chaos.notify("World 1-" .. s.n .. ". The princess is in another castle.") end
end})

idea("Australia", "Player", "The world flipped upside down. You didn't.", {frame = function(s)
    local cam = s.camera()
    if not cam then return end
    local at, r = CAM.GET_GAMEPLAY_CAM_COORD(), CAM.GET_GAMEPLAY_CAM_ROT(2)
    if math.abs(r.x) > 6.4 or math.abs(r.y) > 6.4 or math.abs(r.z) > 6.4 then s.degrees = true end
    CAM.SET_CAM_COORD(cam, at, false)
    CAM.SET_CAM_ROT(cam, v3(r.x, r.y + (s.degrees and 180 or math.pi), r.z), 2, true)
    CAM.SET_CAM_FOV(cam, CAM.GET_GAMEPLAY_CAM_FOV())
end})

-- ================================================================ Time

idea("Rewind", "Time", "Every nine seconds the tape jams and you're wound back.", {frame = function(s, _, t)
    s.tape = s.tape or {}
    local e = me()
    if s.rewind then
        for _ = 1, 3 do if #s.tape > 1 then table.remove(s.tape) end end
        local p = s.tape[#s.tape]
        if p.e == e then put(e, p.c.x, p.c.y, p.c.z + 0.05); ENTITY.SET_ENTITY_HEADING(e, p.h) end
        if #s.tape <= 3 then s.rewind = false; s.tape = {}; s.from = t end
    else
        s.from = s.from or t
        if #s.tape > 0 and s.tape[#s.tape].e ~= e then s.tape = {} end   -- got in or out
        if #s.tape < 1500 then s.tape[#s.tape + 1] = {e = e, c = chaos.coords(e), h = heading(e)} end
        if t - s.from > 9 and #s.tape > 60 then
            while #s.tape > 400 do table.remove(s.tape, 1) end
            s.rewind = true
            chaos.notify("◀◀")
        end
    end
end})

idea("Groundhog Day", "Time", "Every fifteen seconds everything goes back to its place: you, the cars, the people.", {frame = function(s)
    if not s.every("morning", 15) then return end
    if s.then_ then
        for _, m in ipairs(s.then_) do
            if m.e:exists() then put(m.e, m.c.x, m.c.y, m.c.z + 0.1); ENTITY.SET_ENTITY_HEADING(m.e, m.h) end
        end
        s.n = (s.n or 1) + 1
        chaos.notify("Good morning! Day " .. s.n .. ", same as before.")
        return
    end
    s.then_ = {}
    local list = cars(120, 30)
    for _, p in ipairs(walkers(70, 30)) do list[#list + 1] = p end
    list[#list + 1] = me()
    for _, e in ipairs(list) do s.then_[#s.then_ + 1] = {e = e, c = chaos.coords(e), h = heading(e)} end
    chaos.notify("Remember this moment. It'll be back.")
end})

idea("Wheel-Powered Clock", "Time", "Time only passes while you move. A hundred meters is two hours.", {frame = function(s)
    local c = here()
    if s.was then
        local d = dist(c, s.was)
        if d < 60 then s.sum = (s.sum or 0) + d * 1.2 end   -- not for a teleport
        local m = math.floor(s.sum or 0)
        if m >= 2 then CLOCK.ADD_TO_CLOCK_TIME(0, math.min(m, 59), 0); s.sum = s.sum - m end
    end
    s.was = c
    CLOCK.PAUSE_CLOCK(true, false)
end, over = function() CLOCK.PAUSE_CLOCK(false, false) end})

idea("Theory of Relativity", "Time", "The faster you drive, the slower time goes. Signed by Einstein.", {frame = function(s)
    local want = math.max(0.25, 1.35 - speed(me()) / 38)
    s.k = (s.k or 1) + (want - (s.k or 1)) * 0.06
    s.pace(s.k)
end})

idea("Overpriced Action Movie", "Time", "Every crash plays in slow motion. The budget isn't made of rubber.", {frame = function(s)
    local v = speed(me())
    local hit = (s.v or v) - v > 5   -- lost that much in one frame
    s.v = v
    if hit and chaos.now() > (s.till or 0) + 1 then
        s.till = chaos.now() + 2.2
        s.n = (s.n or 0) + 1
        s.a = rnd(0, TAU)
        chaos.notify(any{"TAKE ", "CUT! SHOT "} .. s.n)
    end
    if chaos.now() < (s.till or 0) then
        s.pace(0.2)
        local c, a = here(), s.a + chaos.now() * 0.5
        s.film(c.x + math.cos(a) * 7, c.y + math.sin(a) * 7, c.z + 1.2, nil, 45.0)
    elseif s.cam then
        s.pace(1.0)
        CAM.RENDER_SCRIPT_CAMS(false, false, 0, true, false, 0); CAM.DESTROY_CAM(s.cam, false); s.cam = nil
    end
end})

-- ================================================================ Rules and games

idea("Red Light, Green Light", "Player", "Don't move on \"freeze\". Whoever twitches goes flying.", {frame = function(s, _, t)
    s.next = s.next or 3
    if t >= s.next then
        s.red = not s.red
        s.since = t
        s.next = t + (s.red and rnd(2.5, 4) or rnd(3, 6))
        chaos.notify(s.red and "FREEZE!" or "You may run...")
        s.out = false
    end
    local c = here()
    if s.red then lamp(v3(c.x, c.y, c.z + 4), 255, 0, 0, 15.0, 60.0) else lamp(v3(c.x, c.y, c.z + 4), 0, 255, 0, 15.0, 20.0) end
    if s.red and not s.out and t - s.since > 1.3 and speed(me()) > 1.5 then
        s.out = true
        chaos.notify("I SAW THAT!")
        bang(c, 3)
        shove(rnd(-10, 10), rnd(-10, 10), 14)
    end
end})

idea("The Bus from That Movie", "Vehicles", "Go below 50 km/h and the bomb ticks. When it's done ticking, it's done.", {frame = function(s, dt, t)
    local v = chaos.vehicle()
    if not v then s.left = nil return end
    if t < 4 then if s.every("hello", 4) then chaos.notify("There's a bomb in the car. Stay above 50 km/h.") end return end
    if speed(v) * 3.6 >= 50 then s.left = nil return end
    s.left = (s.left or 6) - dt
    if s.every("tick", math.max(0.2, s.left / 5)) then chaos.notify("Tick-tock: " .. math.max(0, math.ceil(s.left))) end
    if s.left <= 0 then
        s.left = nil
        if math.random() < 0.5 then VEHICLE.EXPLODE_VEHICLE(v, true, false, nil)
        else chaos.notify("Fssss... It's a dud."); chaos.push(v, 0, 0, 12); bang(here(), 6) end
    end
end})

idea("Hot and Cold", "World", "There's treasure buried nearby. Follow the hints.", {frame = function(s, _, t)
    local c = here()
    if not s.x then
        local a, r = rnd(0, TAU), rnd(35, 60)
        s.x, s.y = c.x + math.cos(a) * r, c.y + math.sin(a) * r
        chaos.notify("There's treasure nearby. Find it!")
    end
    local d = math.sqrt((c.x - s.x) ^ 2 + (c.y - s.y) ^ 2)
    if d < 5 then
        s.x = nil
        s.found = (s.found or 0) + 1
        chaos.notify("TREASURE! Inside: health and a note, \"The next one is even closer\".")
        heal(); bang(c, 10)
    elseif s.every("hint", 2) then
        chaos.notify((s.d and (d < s.d and "Warmer. " or "Colder. ") or "") .. (d < 10 and "BURNING!" or d < 20 and "Hot!" or d < 35 and "Warm." or d < 60 and "Chilly." or "Antarctica."))
        s.d = d
    end
end})

idea("Rush Delivery", "World", "Reach the blue pillar of light in 35 seconds. The boss is on edge.", {frame = function(s)
    local c = here()
    if not s.to then
        local a, r = rnd(0, TAU), rnd(90, 150)
        local x, y = c.x + math.cos(a) * r, c.y + math.sin(a) * r
        s.to, s.by = v3(x, y, floor(x, y, c.z)), chaos.now() + 35
        chaos.notify("Order: " .. any{"soup without a bowl", "one shoe", "a live carp", "a ticking box", "your apologies"} .. ". Hurry!")
    end
    pillar(s.to, 40, 120, 255)
    local d, left = math.sqrt((c.x - s.to.x) ^ 2 + (c.y - s.to.y) ^ 2), s.by - chaos.now()
    if d < 9 then
        chaos.notify("Delivered! Tip: " .. any{"thanks", "zero stars", "half a bagel", "full health"}); heal(); s.to = nil
    elseif left <= 0 then
        chaos.notify("Too late. You're fired. Into the sky."); shove(0, 0, 18); s.to = nil
    elseif s.every("left", 5) then
        local fx, fy = facing(me())
        local x, y = (s.to.x - c.x) / d, (s.to.y - c.y) / d
        local front, right = x * fx + y * fy, x * fy - y * fx
        chaos.notify(math.floor(d) .. " m, " .. (front > 0.7 and "straight ahead" or front < -0.7 and "behind you" or right > 0 and "right" or "left") .. ", " .. math.ceil(left) .. " s")
    end
end})

idea("Commander Says", "Player", "Follow orders. If the commander didn't say it, don't.", {frame = function(s, _, t)
    if not s.order then
        if not s.every("rest", 1.5) then return end
        s.order = any{{"stand still", function() return speed(me()) < 1 end}, {"keep moving", function() return speed(me()) > 3 end},
            {"faster! even faster", function() return speed(me()) > 6 end}, {chaos.vehicle() and "get out of the car" or "get in a car", chaos.vehicle() and function() return not chaos.vehicle() end or function() return chaos.vehicle() ~= nil end}}
        s.real = math.random() < 0.7
        s.done, s.by = false, t + (s.order[1]:find("car") and 9 or 5)
        s.was = s.order[2]()
        chaos.notify((s.real and "Commander says: " or "Quick: ") .. s.order[1] .. "!")
        return
    end
    local ok = s.order[2]()
    s.done = s.done or (ok and (s.real or not s.was))
    if t >= s.by then
        if s.real and not s.done then chaos.notify("Insubordination! Twenty push-ups with your face."); shove(rnd(-6, 6), rnd(-6, 6), 8)
        elseif not s.real and s.done then chaos.notify("The commander did NOT say so!"); shove(rnd(-6, 6), rnd(-6, 6), 8)
        else chaos.notify(any{"Good work, soldier.", "At ease.", "You'll get the medal later."}) end
        s.order = nil
    end
end})

idea("No Left Turns", "Player", "Left turns are banned in this city. Completely.", {frame = function(s, dt)
    local h = heading(me())
    if s.h then
        local d = (h - s.h + math.pi) % TAU - math.pi
        if speed(me()) > 2 then s.left = math.max(0, (s.left or 0) + d) end
        if (s.left or 0) > 1.1 then   -- about 60 degrees
            s.left = 0
            chaos.notify(any{"No left turns!", "Fine. Turned out of the wrong side of bed.", "Right turns only, citizen."})
            local fx, fy = facing(me())
            shove(fy * 9, -fx * 9, 5)   -- to the right you go
        end
        s.left = math.max(0, (s.left or 0) - dt * 0.05)
    end
    s.h = h
end})

idea("Sumo", "Vehicles", "You're in the ring. The cars want you out, the ring won't let you go.", {frame = function(s, _, t)
    local c = here()
    s.o = s.o or c
    for i = 1, 10 do local a = i / 10 * TAU + t * 0.4; lamp(v3(s.o.x + math.cos(a) * 14, s.o.y + math.sin(a) * 14, s.o.z + 0.6), 255, 140, 0, 5.0, 40.0) end
    local dx, dy = c.x - s.o.x, c.y - s.o.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d > 14 and s.every("out", 1.2) then
        s.n = (s.n or 0) + 1
        chaos.notify("Out! Losses: " .. s.n)
        shove(-dx / d * math.min(20, d * 0.8), -dy / d * math.min(20, d * 0.8), 7)
    end
    if s.every("charge", 1.6) then
        local v = any(cars(70, 20))
        if v then
            lookAt(v, c.x, c.y)
            VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 17.0, false)
        end
    end
end})

idea("Tag", "Peds", "The red pedestrian is it. If they touch you, you're it.", {frame = function(s)
    local c = here()
    if s.itsMe then
        lamp(v3(c.x, c.y, c.z + 2), 255, 0, 0, 6.0, 80.0)
        local p, d = closest(walkers(40, 25), c)
        if p and d < 2.5 and chaos.now() > s.free then s.itsMe, s.it, s.free = false, p, chaos.now() + 3; chaos.notify("Tagged! Now run.") end
        for _, q in ipairs(s.every("run", 2) and walkers(30, 15) or {}) do TASK.TASK_FLEE_PED(q, chaos.player(), 0, 0) end
        return
    end
    if not alive(s.it) or PED.IS_PED_DEAD_OR_DYING(s.it, true) or dist(chaos.coords(s.it), c) > 90 then
        s.it = closest(walkers(60, 25), c)
        s.free = chaos.now() + 2
        if s.it and not s.told then s.told = true; chaos.notify("Red is it. Run!") end
    end
    if not alive(s.it) then return end
    local p = chaos.coords(s.it)
    lamp(v3(p.x, p.y, p.z + 1.5), 255, 0, 0, 6.0, 90.0)
    PED.SET_PED_MOVE_RATE_OVERRIDE(s.it, 1.6)
    if s.every("chase", 1) then TASK.TASK_GO_TO_ENTITY(s.it, chaos.player(), -1, 0.5, 3.0) end
    if chaos.now() > s.free and dist(p, c) < 2.2 then
        s.itsMe, s.free = true, chaos.now() + 2
        chaos.notify("TAGGED! You're it. Catch any pedestrian.")
    end
end})

idea("The Last Sock Casino", "Player", "The wheel spins every eight seconds. The stake is you.", {go = function(s)
    local prizes = {
        {"FULL HEALTH", heal}, {"FLIGHT", function() shove(0, 0, 17) end}, {"A STAR. FROM THE POLICE", function() PLAYER.VI_RAISE_PLAYER_WANTED_LEVEL(chaos.player(), 1) end},
        {"A CAR", function() local c, fx, fy = here(), facing(me()); chaos.spawnVehicle(any{"caddy", "bulldozer", "bmx", "ambulance"}, v3(c.x + fx * 7, c.y + fy * 7, c.z + 1), heading(me())) end},
        {"JUMPS FOR EVERYONE", function() for _, v in ipairs(cars(80)) do chaos.push(v, 0, 0, 9) end end}, {"MIDNIGHT", function() CLOCK.SET_CLOCK_TIME(0, 0, 0, false) end},
        {"NOTHING. THE CASINO THANKS YOU", function() end}, {"NEW OUTFIT", function() if chaos.canRandomOutfit() then chaos.randomOutfit() end end}, {"FIREWORK", function() for _ = 1, 6 do local c = here(); bang(v3(c.x + rnd(-15, 15), c.y + rnd(-15, 15), c.z), 25) end end}}
    while s.on() do
        for i = 1, 5 do
            if not s.on() then return end
            chaos.notify("🎰 " .. any(prizes)[1] .. "?")
            chaos.wait(250 + i * 120)
        end
        if not s.on() then return end
        local p = any(prizes)
        chaos.notify("RESULT: " .. p[1] .. "!")
        p[2]()
        chaos.wait(4500)
    end
end})

idea("Trial by Pedestrians", "Peds", "A jury off the street decides if you're guilty. Of what doesn't matter.", {go = function(s)
    while s.on() do
        local jury = walkers(60, 12)
        chaos.notify("COURT IS IN SESSION. Charge: " .. any{"blinking too loudly", "illegal possession of knees", "walking against the grain of the asphalt", "suspiciously normal", "stole a Tuesday"})
        for _, p in ipairs(jury) do if p:exists() then local c = here(); lookAt(p, c.x, c.y); TASK.TASK_STAND_STILL(p, 6000) end end
        chaos.wait(3000)
        local yes, no = 0, 0
        for _, p in ipairs(#jury > 0 and jury or {1, 2, 3}) do
            if not s.on() then return end
            if math.random() < 0.55 then yes = yes + 1 else no = no + 1 end
        end
        chaos.notify("Guilty: " .. yes .. ". Not guilty: " .. no .. ".")
        chaos.wait(1800)
        if not s.on() then return end
        if yes > no then
            chaos.notify("VERDICT: a flight of shame."); shove(rnd(-9, 9), rnd(-9, 9), 13)
            for _, p in ipairs(jury) do if p:exists() then chaos.push(p, 0, 0, 3) end end
        else chaos.notify("ACQUITTED. The court offers its apologies and some health."); heal() end
        chaos.wait(5000)
    end
end})

idea("Honest Traffic Cop", "Vehicles", "Go over 80 and get a star. Drive nicely and stars are taken off.", {frame = function(s, dt)
    if not chaos.vehicle() then return end
    local kmh = math.floor(speed(me()) * 3.6)
    if kmh > 80 then
        s.good = 0
        if s.every("fine", 7) then
            PLAYER.VI_RAISE_PLAYER_WANTED_LEVEL(chaos.player(), math.min(5, (PLAYER.GET_PLAYER_WANTED_LEVEL(chaos.player()) or 0) + 1))
            chaos.notify("Camera: " .. kmh .. " km/h. Fine: one star.")
        end
    else
        s.good = (s.good or 0) + dt
        if s.good > 8 then
            s.good = 0
            if (PLAYER.GET_PLAYER_WANTED_LEVEL(chaos.player()) or 0) > 0 then PLAYER.CLEAR_PLAYER_WANTED_LEVEL(chaos.player()); chaos.notify("Model driver. Stars forgiven.") end
        end
    end
end})

idea("Golden Chicken", "Animals", "Catch it and everything will be fine. It disagrees.", {go = function(s)
    local c, a = here(), rnd(0, TAU)
    local x, y = c.x + math.cos(a) * 9, c.y + math.sin(a) * 9
    s.hen = s.mine(chaos.spawnPed("crb_chicken_leghorn_f_00", v3(x, y, floor(x, y, c.z) + 0.5), 0))
    if s.hen then chaos.notify("GOLDEN CHICKEN! Catch it!") end
end, frame = function(s)
    if s.won or not alive(s.hen) then return end
    local c, p = here(), chaos.coords(s.hen)
    lamp(v3(p.x, p.y, p.z + 1), 255, 200, 0, 8.0, 120.0)
    local d = dist(c, p)
    if d < 1.8 then
        s.won = true
        chaos.notify("GOT IT! Full health, police forgotten, chicken in shock.")
        heal(); PLAYER.CLEAR_PLAYER_WANTED_LEVEL(chaos.player())
        for i = 1, 5 do bang(p, 10 + i * 4) end
    elseif d < 9 and s.every("dodge", 0.7) then   -- hops aside at the last moment
        local x, y = (p.x - c.x) / d, (p.y - c.y) / d
        local side = any{-1, 1}
        chaos.throw(s.hen, v3(x * 5 + y * side * 5, y * 5 - x * side * 5, 4))
        if math.random() < 0.3 then chaos.notify("Chicken: " .. any{"Cluck you.", "Paws off!", "Slow.", "Cluck."}) end
    elseif d > 45 then put(s.hen, c.x + 10, c.y, floor(c.x + 10, c.y, c.z) + 0.5) end
end})

idea("Street Race", "Vehicles", "The cars around you bolted for the finish. Beat them to the yellow pillar.", {frame = function(s)
    local c = here()
    if not s.to then
        if s.wait and chaos.now() < s.wait then return end
        local fx, fy = facing(me())
        local x, y = c.x + fx * 220 + rnd(-40, 40), c.y + fy * 220 + rnd(-40, 40)
        s.to, s.rivals = v3(x, y, floor(x, y, c.z)), {}
        for _, v in ipairs(cars(60, 30)) do
            local d = driver(v)
            if d and #s.rivals < 4 then
                s.rivals[#s.rivals + 1] = v
                TASK.TASK_VEHICLE_DRIVE_STRAIGHT_TO_POINT(d, v, s.to, 45.0, 5.0, 786468, false)
            end
        end
        chaos.notify("ON YOUR MARKS! Rivals: " .. #s.rivals .. ". GO!")
    end
    pillar(s.to, 255, 220, 0)
    local place = 1
    local function gap(e) local p = chaos.coords(e); return math.sqrt((p.x - s.to.x) ^ 2 + (p.y - s.to.y) ^ 2) end
    local mine = gap(me())
    for i, v in ipairs(s.rivals) do
        if v:exists() then
            local p = gap(v)
            lamp(v3(chaos.coords(v).x, chaos.coords(v).y, chaos.coords(v).z + 1.5), 255, 0, 200, 5.0, 60.0)
            if p < mine then place = place + 1 end
            if p < 14 and not s.lost then s.lost = true; chaos.notify("Rival " .. i .. " has finished!") end
        end
    end
    if mine < 14 then
        chaos.notify(s.lost and "Finish. Not first, but pretty." or "VICTORY! Prize: nothing. Well, health."); if not s.lost then heal() end
        s.to, s.lost, s.wait = nil, false, chaos.now() + 4
    elseif s.every("place", 5) then chaos.notify("Place: " .. place .. ", to the finish " .. math.floor(mine) .. " m") end
end})

-- ================================================================ Powers

idea("Horn Catapult", "Vehicles", "Honk and the car ahead flies off. Finally, a horn that works.", {frame = function(s)
    if s.every("told", 25) then chaos.notify("Hit the horn!") end
    if not chaos.vehicle() or not pressed("INPUT_VEH_HORN") then return end
    local v = ahead(cars(45), 45)
    if v then
        local fx, fy = facing(me())
        chaos.push(v, fx * 8 + rnd(-6, 6), fy * 8 + rnd(-6, 6), 20)
        chaos.notify(any{"BEEEEP!", "Coming through!", "Thanks for letting me pass."})
    end
end})

idea("Jedi at the Wheel", "Vehicles", "The car ahead hovers in front of you. Honk or shoot to throw it.", {frame = function(s)
    local fire = pressed("INPUT_VEH_HORN") or pressed("INPUT_ATTACK")
    if not alive(s.held) then
        if s.every("grab", 1.5) then s.held = ahead(cars(30), 30); if s.held then s.at = chaos.now(); chaos.notify("The Force is with you. Throw!") end end
        return
    end
    local e = me()
    local c, p, fx, fy = chaos.coords(e), chaos.coords(s.held), facing(e)
    if fire and chaos.now() - s.at > 0.5 then
        ENTITY.SET_ENTITY_VELOCITY(s.held, v3(fx * 55, fy * 55, 9))
        s.held = nil
        s.due.grab = chaos.now() + 2.5
        return
    end
    local v = speed(e)
    local x, y, z = c.x + fx * 11 - p.x, c.y + fy * 11 - p.y, c.z + 3.5 - p.z
    if x * x + y * y > 60 * 60 then s.held = nil return end
    ENTITY.SET_ENTITY_VELOCITY(s.held, v3(fx * v + x * 4, fy * v + y * 4, z * 4 + 0.3))
end})

idea("Tank Recoil", "Player", "Every shot throws you back. Aim down in life.", {frame = function(s)
    if s.every("told", 25) then chaos.notify("Try shooting.") end
    if PED.IS_PED_SHOOTING(chaos.player()) and s.every("kick", 0.25) then
        local fx, fy = facing(me())
        shove(-fx * 13, -fy * 13, 5)
    end
end, go = function(s) if chaos.canRandomLoadout and s.on() then chaos.giveWeapon(chaos.player(), "WEAPON_PISTOL") end end})

idea("Long-Distance Body Swap", "Player", "Shoot or swing a fist and you're standing where the one ahead was. And they're where you were.", {frame = function(s)
    if not (PED.IS_PED_SHOOTING(chaos.player()) or pressed("INPUT_ATTACK")) or not s.every("swap", 0.8) then return end
    local a = me()
    local b = ahead(chaos.vehicle() and cars(70) or walkers(70), 70)
    if not b then return end
    local p, q, h, g = chaos.coords(a), chaos.coords(b), heading(a), heading(b)
    put(b, p.x, p.y, p.z + 60)   -- out of the way first
    put(a, q.x, q.y, q.z + 0.1); ENTITY.SET_ENTITY_HEADING(a, g)
    put(b, p.x, p.y, p.z + 0.1); ENTITY.SET_ENTITY_HEADING(b, h)
    chaos.notify(any{"Swap!", "Was there, now here.", "Sorry, that's my body."})
end})

idea("The Midas Touch", "Player", "Everything you touch freezes into gold. Don't touch your sandwich.", {frame = function(s)
    s.gold = s.gold or {}
    local c, e = here(), me()
    if s.every("touch", 0.15) then
        local list = cars(8)
        for _, p in ipairs(walkers(4)) do list[#list + 1] = p end
        for _, v in ipairs(list) do
            local k = tostring(v)
            if not s.gold[k] and (ENTITY.IS_ENTITY_TOUCHING_ENTITY(e, v) or dist(chaos.coords(v), c) < 1.5) then
                s.gold[k] = v
                ENTITY.FREEZE_ENTITY_POSITION(v, true)
                s.n = (s.n or 0) + 1
                chaos.notify("Gold! Total: " .. s.n)
            end
        end
    end
    local lit = 0
    for _, v in pairs(s.gold) do
        if v:exists() and lit < 20 then local p = chaos.coords(v); lit = lit + 1; lamp(v3(p.x, p.y, p.z + 1.4), 255, 190, 20, 5.0, 130.0) end
    end
end, over = function(s) for _, v in pairs(s.gold or {}) do if v:exists() then ENTITY.FREEZE_ENTITY_POSITION(v, false) end end end})

idea("Jetpack Without the Pack", "Player", "Hold jump (handbrake in a car) to fly up. Fuel for three seconds.", {frame = function(s, dt)
    s.fuel = s.fuel or 3
    if s.every("told", 25) then chaos.notify("Hold jump or handbrake!") end
    local want = chaos.vehicle() and held("INPUT_VEH_HANDBRAKE") or not chaos.vehicle() and held("INPUT_JUMP")
    if want and s.fuel > 0 and not s.empty then
        s.fuel = s.fuel - dt
        local fx, fy = facing(me())
        if chaos.vehicle() then ENTITY.SET_ENTITY_VELOCITY(me(), v3(fx * 12, fy * 12, 9))
        else local c = here(); put(me(), c.x + fx * 9 * dt, c.y + fy * 9 * dt, c.z + 8 * dt) end   -- a walking ped ignores its velocity
        lamp(here(), 255, 120, 0, 8.0, 90.0)
        if s.fuel <= 0 then s.empty = true; chaos.notify("Out of fuel. Our condolences.") end
    elseif not want then
        s.fuel = math.min(3, s.fuel + dt * 0.8)
        if s.fuel > 1 then s.empty = false end
    end
end})

idea("Involuntary Trailer", "Vehicles", "The nearest car is tied to you with an invisible rope. The driver is outraged.", {frame = function(s)
    local e = me()
    local c = chaos.coords(e)
    if not alive(s.tow) then
        if not s.every("hook", 1) then return end
        s.tow = closest(cars(35), c)
        if s.tow then chaos.notify("Trailer: " .. any{"HEY! I'M LATE FOR WORK!", "Unhook me!", "Do we know each other?", "Oh, a free taxi."}) end
        return
    end
    local p = chaos.coords(s.tow)
    local x, y, d = c.x - p.x, c.y - p.y, dist(c, p)
    if d > 90 then s.tow = nil return end
    if d > 9 then
        local k = math.min(40, (d - 9) * 2.5 + speed(e))
        ENTITY.SET_ENTITY_VELOCITY(s.tow, v3(x / d * k, y / d * k, (c.z - p.z) * 1.5 - 0.5))
        if s.every("turn", 0.1) then lookAt(s.tow, c.x, c.y) end
    end
end})

idea("Portals", "World", "Blue and orange. Go in one, fly out of the other.", {frame = function(s, _, t)
    local c = here()
    if not s.a or dist(c, s.a) > 130 and dist(c, s.b) > 130 then
        local fx, fy = facing(me())
        local ax, ay, bx, by = c.x + fx * 18, c.y + fy * 18, c.x - fy * 45 - fx * 25, c.y + fx * 45 - fy * 25
        s.a, s.b = v3(ax, ay, floor(ax, ay, c.z) + 1), v3(bx, by, floor(bx, by, c.z) + 1)
        chaos.notify("Portals are open. Return trip not guaranteed.")
    end
    for i = 0, 3 do
        lamp(v3(s.a.x, s.a.y, s.a.z + i * 1.2), 0, 120, 255, 6.0, 90 + 40 * math.sin(t * 6 + i))
        lamp(v3(s.b.x, s.b.y, s.b.z + i * 1.2), 255, 110, 0, 6.0, 90 + 40 * math.sin(t * 6 + i))
    end
    local function go(from, to)
        local e, fx, fy = me(), facing(me())
        local v = math.max(speed(e), 8)
        put(e, to.x + fx * 6, to.y + fy * 6, to.z + 0.5)
        s.free = t + 1.5
        if chaos.vehicle() then VEHICLE.SET_VEHICLE_FORWARD_SPEED(e, v * 1.3, false) else shove(fx * v, fy * v, 4) end
    end
    if t > (s.free or 0) then if dist(c, s.a) < 3.5 then go(s.a, s.b) elseif dist(c, s.b) < 3.5 then go(s.b, s.a) end end
    for _, v in ipairs(s.every("traffic", 0.3) and cars(130, 40) or {}) do   -- the traffic falls in too
        if dist(chaos.coords(v), s.a) < 4 then put(v, s.b.x, s.b.y, s.b.z + 2) end
    end
end})

idea("Wandering Soul", "Player", "Every six seconds you're thrown to where a random pedestrian was.", {frame = function(s)
    if not s.every("jump", 6) then return end
    local p = any(walkers(110, 30))
    if not p then return end
    local e = chaos.player()
    if chaos.vehicle() then TASK.CLEAR_PED_TASKS_IMMEDIATELY(e, false, false) end
    local a, b, h = chaos.coords(e), chaos.coords(p), heading(p)
    put(p, a.x, a.y, a.z + 0.3)
    put(e, b.x, b.y, b.z + 0.1); ENTITY.SET_ENTITY_HEADING(e, h)
    chaos.notify("You're now " .. any{"Gerald from accounting", "somebody's aunt", "a person who left the iron on", "a tourist from Ohio", "an intern", "a guy in shorts"} .. ".")
end})

idea("Swapped Pedals", "Vehicles", "Gas is brake, brake is gas. Did you buy that license?", {frame = function(s, dt)
    local v = chaos.vehicle()
    if not v then return end
    if held("INPUT_VEH_ACCELERATE") then s.v = math.max(-14, (s.v or 0) - dt * 14)
    elseif held("INPUT_VEH_BRAKE") then s.v = math.min(38, (s.v or 0) + dt * 14)
    else s.v = (s.v or 0) * (1 - dt) end
    if not ENTITY.IS_ENTITY_IN_AIR(v) then VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, s.v, false) end
end})

-- ================================================================ People

idea("Office Zombie Virus", "Peds", "One pedestrian caught a case of the Mondays. It spreads by touch.", {frame = function(s)
    s.sick = s.sick or {}
    local n = 0
    for k, p in pairs(s.sick) do
        if not p:exists() or PED.IS_PED_DEAD_OR_DYING(p, true) then s.sick[k] = nil
        else n = n + 1; if n <= 15 then local c = chaos.coords(p); lamp(v3(c.x, c.y, c.z + 1), 60, 255, 60, 3.5, 50.0) end end
    end
    if not s.every("spread", 0.8) then return end
    local folk = walkers(60, 35)
    if n == 0 then
        local p = any(folk)
        if p then s.sick[tostring(p)] = p; chaos.notify("A pedestrian coughed: \"Colleagues, got a minute?\"") end
        return
    end
    for _, p in pairs(s.sick) do
        PED._SET_PED_DRUNKNESS(p, true, 1.0)
        local at, prey, d = chaos.coords(p), nil, 50
        for _, q in ipairs(folk) do
            if not s.sick[tostring(q)] then local k = dist(chaos.coords(q), at); if k < d then prey, d = q, k end end
        end
        if prey and d < 2.5 then s.sick[tostring(prey)] = prey; chaos.throw(prey, v3(0, 0, 2)); chaos.notify("Infected: " .. (n + 1)) return end
        TASK.TASK_GO_TO_ENTITY(p, prey or chaos.player(), -1, 0.5, 1.5)
    end
end, over = function(s) for _, p in pairs(s.sick or {}) do if p:exists() then PED._SET_PED_DRUNKNESS(p, false, 0.0); TASK.CLEAR_PED_TASKS(p, false, false) end end end})

idea("Flash Mob in Your Honor", "Peds", "Pedestrians copy your every move: turning, running, jumping.", {frame = function(s)
    local e = chaos.player()
    local h, v = heading(me()), speed(me())
    local jump = pressed("INPUT_JUMP") or pressed("INPUT_VEH_HORN")
    if s.every("list", 0.5) then s.folk = walkers(45, 20) end
    for _, p in ipairs(s.folk or {}) do
        if p:exists() then
            ENTITY.SET_ENTITY_HEADING(p, h)
            if jump then chaos.push(p, 0, 0, 5) end
        end
    end
    if s.every("walk", 0.6) then
        local fx, fy = facing(me())
        for _, p in ipairs(s.folk or {}) do
            if p:exists() then
                if v < 0.7 then TASK.TASK_STAND_STILL(p, 700)
                else local c = chaos.coords(p); TASK.TASK_GO_STRAIGHT_TO_COORD(p, c.x + fx * 12, c.y + fy * 12, c.z, v > 4 and 3.0 or 1.0, 1500, 0, 0, 0.5, 0.0, 0) end
            end
        end
    end
end, over = function(s) for _, p in ipairs(s.folk or {}) do if p:exists() then TASK.CLEAR_PED_TASKS(p, false, false) end end end})

idea("Don't Look Away", "Peds", "While you look at the pedestrians, they stand still. When you don't, they're closer.", {frame = function(s)
    if s.every("list", 1) then
        for _, p in ipairs(s.folk or {}) do if p:exists() then ENTITY.FREEZE_ENTITY_POSITION(p, false) end end
        s.folk = walkers(60, 18)
    end
    local c = here()
    for _, p in ipairs(s.folk or {}) do
        if p:exists() then
            local seen = ENTITY.IS_ENTITY_ON_SCREEN(p)
            ENTITY.FREEZE_ENTITY_POSITION(p, seen)
            if not seen then
                local a = chaos.coords(p)
                local d = dist(a, c)
                if d > 2 then
                    local k = math.min(0.35, d * 0.02)   -- slides at you
                    local x, y = a.x + (c.x - a.x) / d * k, a.y + (c.y - a.y) / d * k
                    put(p, x, y, floor(x, y, a.z) + 1); lookAt(p, c.x, c.y)
                elseif s.every("boo", 5) then chaos.notify("Someone's breathing behind you.") end
            end
        end
    end
end, over = function(s) for _, p in ipairs(s.folk or {}) do if p:exists() then ENTITY.FREEZE_ENTITY_POSITION(p, false) end end end})

idea("Private Army off the Bus", "Peds", "Five pedestrians decided you're their commander and armed themselves.", {go = function(s)
    s.gang = {}
    local all = walkers(60, 5)
    for i, p in ipairs(all) do
        if not s.on() then return end
        if p:exists() then
            chaos.giveWeapon(p, i % 2 == 0 and "WEAPON_PISTOL" or "WEAPON_PUMPSHOTGUN")
            if p:exists() then s.gang[#s.gang + 1] = p end
        end
    end
    if #s.gang > 0 then chaos.notify("Soldiers: " .. #s.gang .. ". \"Commander, who do we hit?\"") else chaos.notify("Nobody came. That hurts.") end
    while s.on() do
        for i, p in ipairs(s.gang) do
            if p:exists() and not PED.IS_PED_DEAD_OR_DYING(p, true) then
                local foe
                for _, q in ipairs(math.random() < 0.35 and walkers(25, 20) or {}) do   -- they pick someone who looked at you wrong
                    local ours = false
                    for _, g in ipairs(s.gang) do ours = ours or g == q end
                    if not ours then foe = q break end
                end
                if foe then TASK.TASK_COMBAT_PED(p, foe, 0, 0, 0, 0)
                else local a = i / 5 * TAU; TASK.TASK_FOLLOW_TO_OFFSET_OF_ENTITY(p, chaos.player(), v3(math.cos(a) * 2.5, math.sin(a) * 2.5, 0), 3.0, -1, 1.0, true, false, false, false, false) end
            end
        end
        if math.random() < 0.4 then chaos.notify("Soldier: " .. any{"He gave you a look, commander!", "For you, commander!", "Is there lunch?", "I only went out for bread."}) end
        chaos.wait(6000)
    end
end, over = function(s) for _, p in ipairs(s.gang or {}) do if p:exists() then TASK.CLEAR_PED_TASKS(p, false, false) end end end})

idea("Everyone Arrests Everyone", "Peds", "Every pedestrian is suddenly a cop. Everything will be arrested.", {frame = function(s)
    if not s.every("arrest", 5) then return end
    local folk = walkers(60, 24)
    for i = 1, #folk - 1, 2 do
        TASK.TASK_HANDS_UP(folk[i], 5000, folk[i + 1], -1, 0)
        TASK.TASK_ARREST_PED(folk[i + 1], folk[i])
    end
    chaos.notify(any{"\"You're under arrest!\" \"No, you are!\"", "\"Papers!\" \"YOUR papers!\"", "\"In the name of the law!\" \"Which one?\""})
end})

idea("Blue vs. Red", "Peds", "The street split into two teams and is fighting. Nobody remembers why.", {frame = function(s)
    if s.every("list", 4) then
        s.red, s.blue = {}, {}
        for i, p in ipairs(walkers(70, 24)) do local t = i % 2 == 0 and s.red or s.blue; t[#t + 1] = p end
        for i, p in ipairs(s.red) do local q = s.blue[i]; if q then TASK.TASK_COMBAT_PED(p, q, 0, 0, 0, 0); TASK.TASK_COMBAT_PED(q, p, 0, 0, 0, 0) end end
        if #s.red > 0 then chaos.notify("Red " .. #s.red .. " : " .. #s.blue .. " Blue") end
    end
    for _, p in ipairs(s.red or {}) do if p:exists() then local c = chaos.coords(p); lamp(v3(c.x, c.y, c.z + 1.3), 255, 0, 0, 3.0, 50.0) end end
    for _, p in ipairs(s.blue or {}) do if p:exists() then local c = chaos.coords(p); lamp(v3(c.x, c.y, c.z + 1.3), 0, 60, 255, 3.0, 50.0) end end
end, over = function(s) for _, t in ipairs{s.red or {}, s.blue or {}} do for _, p in ipairs(t) do if p:exists() then TASK.CLEAR_PED_TASKS(p, false, false) end end end end})

idea("All Change", "Vehicles", "Every seven seconds the drivers switch cars. Nobody has their own anymore.", {frame = function(s)
    if not s.every("swap", 7) then return end
    local list = {}
    for _, v in ipairs(cars(90, 40)) do local d = driver(v); if d and #list < 14 then list[#list + 1] = {v = v, d = d} end end
    if #list < 2 then return end
    for _, x in ipairs(list) do TASK.CLEAR_PED_TASKS_IMMEDIATELY(x.d, false, false) end
    for i, x in ipairs(list) do
        local to = list[i % #list + 1].v
        PED.SET_PED_INTO_VEHICLE(x.d, to, -1)
        TASK.TASK_VEHICLE_DRIVE_WANDER(x.d, to, 20.0, 786468, false)
    end
    chaos.notify(any{"End of the line. All change!", "\"This isn't my car!\" \"Not mine either!\"", "Car sharing has won."})
end})

idea("The Snap", "World", "Half of everything disappears. Then it turns out it was a mistake.", {go = function(s)
    chaos.notify("*snap*")
    s.gone = {}
    local list = cars(150, 60)
    for _, p in ipairs(walkers(90, 50)) do list[#list + 1] = p end
    for _, e in ipairs(list) do if math.random() < 0.5 then s.gone[#s.gone + 1] = e end end
    for a = 230, 0, -23 do
        if not s.on() then return end
        for _, e in ipairs(s.gone) do if e:exists() then ENTITY.SET_ENTITY_ALPHA(e, a, false) end end
        chaos.wait(150)
    end
    for _, e in ipairs(s.gone) do
        if s.on() and e:exists() then ENTITY.FREEZE_ENTITY_POSITION(e, true); ENTITY.SET_ENTITY_VISIBLE(e, false); ENTITY.SET_ENTITY_COLLISION(e, false, false, false) end
    end
    if s.on() then chaos.notify("Balance achieved. So is parking.") end
end, over = function(s)
    for _, e in ipairs(s.gone or {}) do
        if e:exists() then ENTITY.SET_ENTITY_COLLISION(e, true, true, false); ENTITY.SET_ENTITY_VISIBLE(e, true); ENTITY.RESET_ENTITY_ALPHA(e); ENTITY.FREEZE_ENTITY_POSITION(e, false) end
    end
    chaos.notify("Oops. Everyone's back.")
end})

idea("Hitchhiker from Nowhere", "Peds", "A pedestrian gets in your car and tells you about life.", {frame = function(s)
    local v = chaos.vehicle()
    if not v then return end
    if not alive(s.guest) then
        if not s.every("find", 2) then return end
        for seat = 0, 2 do
            if VEHICLE.IS_VEHICLE_SEAT_FREE(v, seat) then
                s.guest = closest(walkers(60, 20), here())
                if s.guest then TASK.CLEAR_PED_TASKS_IMMEDIATELY(s.guest, false, false); PED.SET_PED_INTO_VEHICLE(s.guest, v, seat); chaos.notify("Hitchhiker: Can you drop me in Canada?") end
                return
            end
        end
    elseif s.every("talk", 4) then
        chaos.notify("Hitchhiker: " .. (speed(v) > 30 and any{"Where's the fire?!", "I still want to live!", "My grandpa drove like that. Not for long."}
            or speed(v) < 3 and any{"Why aren't we moving?", "Are we there? Doesn't look like it.", "I could've walked at this speed."}
            or any{"Now, back in ninety-three...", "My brother's bald. Since birth.", "Believe in reincarnation? I was a spoon.", "Want some sunflower seeds?", "Put some music on. Not that."}))
    end
end, over = function(s) if alive(s.guest) and PED.IS_PED_IN_ANY_VEHICLE(s.guest, false, false, false) then TASK.TASK_LEAVE_ANY_VEHICLE(s.guest, 0, 0) end end})

-- ================================================================ The city

idea("The City Obeys Your Pedal", "Vehicles", "All traffic goes exactly as fast as you. You stop, everyone stops.", {frame = function(s)
    local v = speed(me())
    if s.every("list", 0.5) then s.list = cars(110, 40) end
    for _, c in ipairs(s.list or {}) do if c:exists() and not ENTITY.IS_ENTITY_IN_AIR(c) then VEHICLE.SET_VEHICLE_FORWARD_SPEED(c, v, false) end end
end})

idea("Tilted City", "World", "Someone tilted the planet. Everything slowly slides one way, then another.", {frame = function(s, dt, t)
    if s.every("tilt", 6) then
        s.a = rnd(0, TAU)
        local names = {"east", "north", "west", "south"}
        chaos.notify("Tilting " .. names[math.floor(s.a / TAU * 4 + 0.5) % 4 + 1] .. "!")
    end
    if s.every("slide", 0.2) then
        local x, y = math.cos(s.a) * 1.7, math.sin(s.a) * 1.7
        for _, v in ipairs(cars(110, 45)) do chaos.push(v, x, y, 0.25) end
        if chaos.vehicle() then chaos.push(me(), x * 0.7, y * 0.7, 0.2) end
    end
    if s.every("folk", 1.5) then for _, p in ipairs(walkers(50, 20)) do chaos.throw(p, v3(math.cos(s.a) * 5, math.sin(s.a) * 5, 1)) end end
end})

idea("Autopilot with a Clown Degree", "Vehicles", "You're not the driver anymore. The car drives itself, and on foot your legs do the walking.", {frame = function(s)
    if not s.every("drive", 4) then return end
    local p, v = chaos.player(), chaos.vehicle()
    if v then TASK.TASK_VEHICLE_DRIVE_WANDER(p, v, rnd(18, 45), 786468, false) else TASK.TASK_WANDER_STANDARD(p, 10.0, 10) end
    chaos.notify("Autopilot: " .. any{"Relax. It's my first time too.", "In 200 meters, turn. Somewhere.", "Was that a sign? Pretty.", "Recalculating route and personality."})
end, over = function() TASK.CLEAR_PED_TASKS(chaos.player(), false, false) end})

idea("Unluckiest Driver Alive", "Vehicles", "The whole city is chasing one random car. For once it isn't yours.", {frame = function(s)
    if not alive(s.v) or dist(chaos.coords(s.v), here()) > 200 then
        s.v = nil
        local best = 1e9
        for _, v in ipairs(cars(80, 40)) do
            local d = driver(v)
            local k = dist(chaos.coords(v), here())
            if d and k < best then s.v, s.d, best = v, d, k end
        end
        if s.v then chaos.notify("Driver: WHAT DID I DO?!"); TASK.TASK_VEHICLE_DRIVE_WANDER(s.d, s.v, 45.0, 786468, false) end
    end
    if not s.v then return end
    local c = chaos.coords(s.v)
    pillar(c, 255, 0, 120)
    if s.every("hunt", 3) and alive(s.d) then
        for _, v in ipairs(cars(140, 30)) do local d = driver(v); if d and v ~= s.v then TASK.TASK_VEHICLE_CHASE(d, s.d, 0) end end
    end
end})

idea("Weather Under Your Hood", "Weather", "Speed up and a storm begins. Slow down and it's sunny.", {frame = function(s)
    if not s.every("look", 1) then return end
    local v = speed(me())
    local want = v > 28 and "am_hurricane" or v > 14 and "am_thunder_storm" or "none"
    if want == s.now then return end
    s.now = want
    if want == "none" then chaos.clearWeather(); chaos.notify("Clearing up.") else chaos.setWeather(want); chaos.notify(want == "am_hurricane" and "HURRICANE! Slow down!" or "Something's brewing...") end
end, over = function() chaos.clearWeather() end})

idea("The UFO Chose You", "World", "Beam. Lift. Examination. Returned to the wrong place.", {frame = function(s, dt, t)
    local e = me()
    local c = chaos.coords(e)
    s.t = (s.t or 0) + dt
    if s.t < 5 then
        for i = 0, 6 do lamp(v3(c.x, c.y, c.z + 2 + i * 3), 120, 255, 160, 6.0, 20 + s.t * 25) end
        if s.every("hum", 2) then chaos.notify(any{"Something's humming above you.", "The beam found you.", "Don't move. Or do. They don't care."}) end
    elseif s.t < 9 then
        s.from = s.from or c
        put(e, s.from.x, s.from.y, c.z + 9 * dt)
        ENTITY.SET_ENTITY_HEADING(e, heading(e) + dt * 4)
        for i = 0, 6 do lamp(v3(c.x, c.y, c.z + 2 + i * 3), 120, 255, 160, 7.0, 170.0) end
    elseif not s.back then
        s.back = true
        chaos.notify("Alien: " .. any{"Checked. It's full of chips.", "Wrong one. Put it back.", "This one's broken, bring the next.", "We took your sock."})
        local a = rnd(0, TAU)
        local x, y = s.from.x + math.cos(a) * 70, s.from.y + math.sin(a) * 70
        put(e, x, y, floor(x, y, s.from.z) + 1.2)
    elseif s.t > 22 then s.t, s.back, s.from = 0, false, nil end
end})

idea("Forgot to Pay the Power Bill", "World", "Midnight, the streetlights are out. The only thing glowing is you.", {frame = function(s, _, t)
    if s.every("dark", 5) then CLOCK.SET_CLOCK_TIME(0, 30, 0, false); GRAPHICS._DISABLE_FAR_ARTIFICIAL_LIGHTS(true) end
    if s.every("cars", 1) then
        s.list = cars(110, 40)
        for _, v in ipairs(s.list) do VEHICLE.SET_VEHICLE_LIGHTS(v, 1); ENTITY._SET_ENTITY_LIGHTS_ENABLED(v, false) end
    end
    local c = here()
    local blink = math.sin(t * 13) * math.sin(t * 3.1) > 0.75 and 5 or 70   -- a bad bulb
    lamp(v3(c.x, c.y, c.z + 2.5), 255, 220, 160, 14.0, blink + 0.0)
    if s.every("say", 11) then chaos.notify(any{"Power company: please pay for 2011.", "Someone in the dark said \"ow\".", "The light went out for bread."}) end
end, over = function(s)
    GRAPHICS._DISABLE_FAR_ARTIFICIAL_LIGHTS(false)
    for _, v in ipairs(allVehicles()) do if v:exists() then VEHICLE.SET_VEHICLE_LIGHTS(v, 0); ENTITY._SET_ENTITY_LIGHTS_ENABLED(v, true) end end
    CLOCK.SET_CLOCK_TIME(10, 0, 0, false)
end})

idea("Black Hole Out for a Walk", "World", "A little black hole wanders nearby, sucks everyone in, then sneezes.", {frame = function(s, dt, t)
    local c = here()
    s.x, s.y, s.z = s.x or c.x + 25, s.y or c.y, s.z or c.z + 5
    local d = math.sqrt((c.x - s.x) ^ 2 + (c.y - s.y) ^ 2)
    s.x, s.y = s.x + (math.cos(t * 0.6) * 6 + (d > 30 and (c.x - s.x) / d * 12 or 0)) * dt, s.y + (math.sin(t * 0.6) * 6 + (d > 30 and (c.y - s.y) / d * 12 or 0)) * dt
    s.z = s.z + (c.z + 5 - s.z) * dt
    lamp(v3(s.x, s.y, s.z), 130, 0, 255, 14.0, 90 + 60 * math.sin(t * 8))
    if not s.every("pull", 0.12) then return end
    local sneeze = (t % 11) > 10.6
    if sneeze and s.every("say", 3) then chaos.notify("Black hole: A-A-ACHOO!") end
    for _, v in ipairs(cars(80, 35)) do
        local p = chaos.coords(v)
        local x, y, z = s.x - p.x, s.y - p.y, s.z - p.z
        local r = math.max(3, math.sqrt(x * x + y * y + z * z))
        if sneeze then if r < 22 then chaos.push(v, -x / r * 14, -y / r * 14, 6) end
        elseif r < 45 then local k = 26 / r; chaos.push(v, x / r * k - y / r * k * 0.6, y / r * k + x / r * k * 0.6, z / r * k + 0.9) end
    end
end})

idea("On a Rubber Band", "Player", "You're tied to this spot. You can leave, but not for long.", {frame = function(s)
    local c = here()
    s.o = s.o or c
    pillar(s.o, 255, 80, 180)
    local d = dist(c, s.o)
    if d > 28 and s.every("snap", 1.4) then
        local k = math.min(26, d * 0.7)
        shove((s.o.x - c.x) / d * k, (s.o.y - c.y) / d * k, 8)
        chaos.notify(any{"BOING!", "End of the leash.", "Going somewhere?"})
    end
end})

idea("Chased by Yourself", "Player", "Your shadow runs in your footsteps, four seconds behind. Don't let it catch you.", {frame = function(s, _, t)
    s.path = s.path or {}
    s.path[#s.path + 1] = {c = here(), t = t}
    while s.path[1] and t - s.path[1].t > 4 do s.gone = table.remove(s.path, 1) end
    if not s.gone then return end
    local p = s.gone.c
    lamp(v3(p.x, p.y, p.z + 0.5), 255, 0, 0, 5.0, 150.0); lamp(v3(p.x, p.y, p.z + 1.5), 60, 0, 120, 7.0, 120.0)
    local d = dist(p, here())
    if t > 6 and d < 2.5 and s.every("caught", 3) then
        chaos.notify("Shadow: " .. any{"Gotcha.", "Give me back my life.", "You should have kept moving."})
        bang(p, 0); shove(rnd(-9, 9), rnd(-9, 9), 11)
        s.path, s.gone, s.began = {}, nil, s.began
    elseif d < 8 and s.every("near", 3) then chaos.notify("Your shadow's right there. Move!") end
end})

-- ================================================================ Voices that see what you do


idea("You're in an RPG", "Player", "You get XP for everything. With every level the whole city feels your aura.", {frame = function(s, dt)
    s.xp, s.lvl = s.xp or 0, s.lvl or 1
    local v = speed(me())
    local function gain(key, sec, n, why) if s.every(key, sec) then s.xp = s.xp + n; chaos.notify("+" .. n .. " XP: " .. why) end end
    if v > 25 then gain("fast", 6, 25, "reckless driving") end
    if (s.v or v) - v > 6 then gain("crash", 2, 40, "kissed an obstacle") end
    if ENTITY.IS_ENTITY_IN_AIR(me()) then gain("air", 4, 30, "flight log") end
    if pressed("INPUT_VEH_HORN") then gain("horn", 2, 10, "loud personality") end
    if PED.IS_PED_SHOOTING(chaos.player()) then gain("shot", 2, 15, "pressed a button") end
    if v < 0.5 then gain("still", 7, 5, "meditation") end
    s.v = v
    if s.xp >= s.lvl * 60 then
        s.xp = 0; s.lvl = s.lvl + 1
        chaos.notify("★ LEVEL " .. s.lvl .. "! Skill: " .. any{"\"Elbows Out\"", "\"Aura of Awkwardness\"", "\"Loud Sneeze\"", "\"Commanding Chin\""})
        local c = here()
        for _, e in ipairs(cars(20 + s.lvl * 8)) do
            local p = chaos.coords(e)
            local d = math.max(2, dist(p, c))
            chaos.push(e, (p.x - c.x) / d * (6 + s.lvl * 3), (p.y - c.y) / d * (6 + s.lvl * 3), 4 + s.lvl)
        end
        heal(); bang(c, 15)
    end
end})

idea("Mom in the Passenger Seat", "Vehicles", "Mom can see the speedometer. Mom knows how to pull the handbrake.", {frame = function(s)
    local v = chaos.vehicle()
    if not v then if s.every("walk", 8) then chaos.notify("Mom: " .. any{"Put a hat on!", "Don't slouch!", "Did you eat?"}) end return end
    local kmh = speed(v) * 3.6
    if s.brake and chaos.now() > s.brake then VEHICLE.SET_VEHICLE_HANDBRAKE(v, false); s.brake = nil end
    if kmh > 90 and s.every("pull", 6) then
        chaos.notify("Mom: THAT'S IT, I'M BRAKING MYSELF!")
        VEHICLE.SET_VEHICLE_HANDBRAKE(v, true); VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 6.0, false)
        s.brake, s.held = chaos.now() + 1.5, v
    elseif kmh > 60 and s.every("warn", 4) then chaos.notify("Mom: " .. any{"Why so fast?!", "Oh! Oh! Oh! A pole!", "I'm getting out right now!", "Linda's boy drives at sixty."})
    elseif s.every("chat", 7) then chaos.notify("Mom: " .. any{"You should've turned right there.", "Buckle up.", "Turn the music down.", "I brought meatballs. Want one?", "Look how clean that car is. Not like yours."}) end
end, over = function(s) if alive(s.held) then VEHICLE.SET_VEHICLE_HANDBRAKE(s.held, false) end end})

idea("The GPS Hates You", "Vehicles", "It guides you. It knows what you did last summer.", {frame = function(s, _, t)
    local h = heading(me())
    if not s.want then
        if not s.every("rest", 2.5) or speed(me()) < 3 then return end
        s.want, s.from, s.by = any{1, -1}, h, t + 7
        chaos.notify("GPS: in 50 meters, turn " .. (s.want == 1 and "LEFT." or "RIGHT."))
        return
    end
    local d = (h - s.from + math.pi) % TAU - math.pi
    if d * s.want > 0.9 then
        chaos.notify(math.random() < 0.5 and "GPS: Correct. Suspicious." or "GPS: That was a test. It was the other way."); s.want = nil
    elseif d * s.want < -0.9 or t > s.by then
        chaos.notify(any{"GPS: Don't want to turn? I'll turn.", "GPS: Fine. You asked for it."})
        local e = me()
        local v = speed(e)
        ENTITY.SET_ENTITY_HEADING(e, h + s.want * math.pi / 2)
        if chaos.vehicle() then VEHICLE.SET_VEHICLE_FORWARD_SPEED(e, v, false) end
        s.want = nil
    end
end})
