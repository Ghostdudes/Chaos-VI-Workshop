-- Instant effects: they happen once and you live with it. Headings are in radians.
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


local function once(name, category, desc, start) chaos.effect{name = name, category = category, type = "instant", desc = desc, start = start} end
local function say(t) chaos.notify(type(t) == "table" and any(t) or t) end
local function everyone(r, a, b)
    local list = cars(r, a or 40)
    for _, p in ipairs(walkers(r, b or 40)) do list[#list + 1] = p end
    return list
end

once("The Whole City Changed Its Mind", "Vehicles", "All the cars turn around at once and drive back just as fast.", function()
    for _, v in ipairs(cars(150, 60)) do
        local k = speed(v)
        ENTITY.SET_ENTITY_HEADING(v, heading(v) + math.pi)
        VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, k, false)
    end
    say("Everyone remembered the iron.")
end)

once("Climbed Something", "Player", "You're on the tallest roof around. Getting down is your problem.", function()
    local c, best = here(), nil
    for i = 1, 24 do
        local a, r = i / 24 * TAU, 15 + i % 4 * 14
        local x, y = c.x + math.cos(a) * r, c.y + math.sin(a) * r
        local z = chaos.groundZ(v3(x, y, c.z + 120))
        if z and (not best or z > best.z) then best = v3(x, y, z) end
    end
    if best and best.z > c.z + 3 then put(me(), best.x, best.y, best.z + 1.3); say({"Here, kitty kitty.", "Call the fire department.", "You can see your mistakes from here."})
    else say("No roofs nearby. Jump."); shove(0, 0, 16) end
end)

once("Car Tower", "Vehicles", "The nearest cars stack into a tower right in front of you.", function()
    local c, fx, fy = here(), facing(me())
    local x, y = c.x + fx * 16, c.y + fy * 16
    local z = floor(x, y, c.z)
    for i, v in ipairs(cars(110, 9)) do
        put(v, x, y, z + 1 + (i - 1) * 2)
        ENTITY.SET_ENTITY_HEADING(v, i % 2 * math.pi / 2)
        ENTITY.SET_ENTITY_VELOCITY(v, v3(0, 0, 0))
    end
    say("Jenga. Your move.")
end)

once("Emergency Brake", "Vehicles", "The car stops. You don't.", function()
    local v, p = chaos.vehicle(), chaos.player()
    if not v then say("Someone pulled the emergency brake. Somewhere, somebody flew out."); return end
    local k, fx, fy = math.max(10, speed(v)), facing(v)
    local c = chaos.coords(v)
    VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 0.0, false)
    TASK.CLEAR_PED_TASKS_IMMEDIATELY(p, false, false)
    put(p, c.x + fx * 3.5, c.y + fy * 3.5, c.z + 1.2)
    chaos.wait(50)
    chaos.throw(p, v3(fx * k, fy * k, 6))
end)

once("Group Photo", "Peds", "Pedestrians line up in front of you. Say cheese.", function()
    local c, fx, fy = here(), facing(me())
    local row = walkers(120, 11)
    if #row == 0 then say("Photographer: Where is everybody?") return end
    for i, p in ipairs(row) do
        local k = (i - (#row + 1) / 2) * 0.9
        local x, y = c.x + fx * 6 + fy * k, c.y + fy * 6 - fx * k
        put(p, x, y, floor(x, y, c.z) + 1)
        lookAt(p, c.x, c.y)
        ENTITY.FREEZE_ENTITY_POSITION(p, true)
    end
    say("Photographer: Three... two...")
    chaos.wait(2000)
    say("CLICK! Everyone blinked.")
    for _, p in ipairs(row) do if p:exists() then ENTITY.FREEZE_ENTITY_POSITION(p, false); chaos.push(p, 0, 0, 4) end end
end)

once("You're Blocked In", "Vehicles", "Cars parked around you, noses in. Politely.", function()
    local c, list = here(), cars(130, 8)
    for i, v in ipairs(list) do
        local a = i / #list * TAU
        local x, y = c.x + math.cos(a) * 7.5, c.y + math.sin(a) * 7.5
        put(v, x, y, floor(x, y, c.z) + 1)
        lookAt(v, c.x, c.y)
        VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 0.0, false)
    end
    say({"Just five minutes!", "My number's under the windshield. There's no windshield."})
end)

once("Drivers on Roofs", "Vehicles", "All the drivers are sitting on the roof. The cars don't know.", function()
    local n = 0
    for _, v in ipairs(cars(110, 30)) do
        local d = driver(v)
        if d then
            local c, k = chaos.coords(v), speed(v)
            TASK.CLEAR_PED_TASKS_IMMEDIATELY(d, false, false)
            put(d, c.x, c.y, c.z + 2.1)
            VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, math.max(k, 6), false)
            n = n + 1
        end
    end
    say(n > 0 and "Drivers on roofs: " .. n .. ". Better view, harder steering." or "No drivers nearby. But the roofs are free.")
end)

once("Space Shrank", "World", "Everything around is now twice as close to you.", function()
    local c = here()
    for _, e in ipairs(everyone(120, 45, 30)) do
        local p = chaos.coords(e)
        local d = dist(p, c)
        if d > 10 then local x, y = (p.x + c.x) / 2, (p.y + c.y) / 2; put(e, x, y, floor(x, y, p.z) + 1.2) end
    end
    say("The world shrank in the wash.")
end)

once("Out of Phase", "World", "The whole world was moved six meters to the right. They forgot you.", function()
    local fx, fy = facing(me())
    for _, e in ipairs(everyone(130, 50, 35)) do local p = chaos.coords(e); put(e, p.x + fy * 6, p.y - fx * 6, p.z + 0.6) end
    say("Sorry, just moving the furniture.")
end)

once("It Was a Dream", "Time", "You're carried into the sky, then wake up in the same place. Or not yet?", function()
    local e = me()
    local c, h = chaos.coords(e), heading(e)
    MISC.SET_TIME_SCALE(0.5)
    shove(rnd(-4, 4), rnd(-4, 4), 24)
    chaos.wait(2200)
    MISC.SET_TIME_SCALE(1.0)
    if e:exists() then put(e, c.x, c.y, c.z + 0.1); ENTITY.SET_ENTITY_HEADING(e, h) end
    say({"It was a dream.", "Wake up, you're driving.", "What a dream. Probably."})
end)

once("MISSION FAILED", "Player", "Nobody explained what the mission was.", function()
    MISC.SET_TIME_SCALE(0.15)
    say("MISSION FAILED: " .. any{"you didn't water the cactus", "the goose was vital to the plot", "you were thinking too loudly", "the target escaped to another game"})
    chaos.wait(1200)
    MISC.SET_TIME_SCALE(1.0)
    say("Just kidding. There was no mission.")
end)

once("Police Prank", "Player", "Five stars! In four seconds they'll admit it was a joke. Usually.", function()
    local p = chaos.player()
    local had = PLAYER.GET_PLAYER_WANTED_LEVEL(p) or 0
    PLAYER.VI_RAISE_PLAYER_WANTED_LEVEL(p, 5)
    say("ALL UNITS! THAT ONE!")
    chaos.wait(4000)
    if math.random() < 0.8 then
        PLAYER.CLEAR_PLAYER_WANTED_LEVEL(chaos.player())
        if had > 0 then PLAYER.VI_RAISE_PLAYER_WANTED_LEVEL(chaos.player(), had) end
        say("Police: You should've seen your face!")
    else say("Police: We changed our minds about joking.") end
end)

once("The Chosen One", "Peds", "One pedestrian has been chosen. The sky awaits only them.", function()
    local p = any(walkers(50, 25))
    if not p then say("Sky: Nobody worthy. I'll come back later.") return end
    say({"Pedestrian: I'm being called!", "Pedestrian: I always knew it!", "Pedestrian: But what about my mortgage?"})
    local c = chaos.coords(p)
    bang(c, 12)
    chaos.throw(p, v3(0, 0, 45))
end)

once("Long Time No See", "Peds", "An old acquaintance appears right in front of you. You don't remember the name.", function()
    local p = any(walkers(120, 30))
    if not p then say("Acquaintance: Couldn't make it, but hugs.") return end
    local c, fx, fy = here(), facing(me())
    local d = chaos.vehicle() and 5 or 1.1
    local x, y = c.x + fx * d, c.y + fy * d
    put(p, x, y, floor(x, y, c.z) + 1); lookAt(p, c.x, c.y)
    TASK.TASK_STAND_STILL(p, 5000)
    say("Acquaintance: " .. any{"Remember me? YOU DON'T?!", "You've owed me twenty bucks since 2009!", "You've put on weight!", "Oh, you're alive! They told me..."})
end)

once("SURPRISE!", "Peds", "There are ten people behind you and they're all yelling.", function()
    local c, fx, fy = here(), facing(me())
    for i, p in ipairs(walkers(130, 10)) do
        local a = (i / 10 - 0.5) * 2.4
        local x, y = c.x - (fx * math.cos(a) - fy * math.sin(a)) * 3.5, c.y - (fy * math.cos(a) + fx * math.sin(a)) * 3.5
        put(p, x, y, floor(x, y, c.z) + 1); lookAt(p, c.x, c.y); chaos.push(p, 0, 0, 4)
    end
    for i = 1, 5 do bang(c, 9 + i * 3) end
    say("SURPRISE!!! It's not your birthday.")
end)

once("Heist of the Century", "Vehicles", "A random pedestrian is already driving your car. You aren't.", function()
    local v, p = chaos.vehicle(), closest(walkers(80, 25), here())
    if not v or not p then say("Thief: Nothing to steal. I'm ashamed of you.") return end
    local c, fx, fy = chaos.coords(v), facing(v)
    local e = chaos.player()
    TASK.CLEAR_PED_TASKS_IMMEDIATELY(e, false, false)
    put(e, c.x + fy * 2.8, c.y - fx * 2.8, c.z + 0.6)
    TASK.CLEAR_PED_TASKS_IMMEDIATELY(p, false, false)
    PED.SET_PED_INTO_VEHICLE(p, v, -1)
    TASK.TASK_VEHICLE_DRIVE_WANDER(p, v, 45.0, 786468, false)
    say({"Thief: I'll be quick!", "Thief: Thanks, I was running late!", "Thief: I'll bring it back with a full tank. No."})
end)

once("Lost Keys", "Vehicles", "You're outside, the car's locked, the keys are inside. A classic.", function()
    local v = chaos.vehicle()
    if not v then say("The keys are lost. Then again, so is the car.") return end
    TASK.TASK_LEAVE_ANY_VEHICLE(chaos.player(), 0, 0)
    chaos.wait(2500)
    if v:exists() then
        VEHICLE.SET_VEHICLE_DOORS_SHUT(v, false); VEHICLE.SET_VEHICLE_DOORS_LOCKED(v, 2)
        say("*click* The keys are in the ignition.")
        chaos.wait(15000)
        if v:exists() then VEHICLE.SET_VEHICLE_DOORS_LOCKED(v, 1); say("A pedestrian opened the car with a hairpin. Don't ask.") end
    end
end)

once("Heads or Tails", "Player", "A coin decides whether you're healthy or barely.", function()
    say("The coin is in the air...")
    chaos.wait(1500)
    if math.random() < 0.5 then heal(); say("HEADS! Full health.")
    else ENTITY.SET_ENTITY_HEALTH(chaos.player(), math.max(5, ENTITY.GET_ENTITY_MAX_HEALTH(chaos.player(), false) // 8), nil, false, false); say("TAILS. Don't sneeze.") end
end)

once("Vehicle Inspection", "Vehicles", "The inspector looked at your car. It's either good as new or as good as his.", function()
    local v = chaos.vehicle()
    if not v then say("Inspector: Your knees creak. Failed.") return end
    if math.random() < 0.5 then VEHICLE.SET_VEHICLE_FIXED(v); VEHICLE.SET_VEHICLE_DIRT_LEVEL(v, 0.0); say("Inspector: Perfect. I even washed it.")
    else
        VEHICLE.SET_VEHICLE_DOOR_BROKEN(v, 4, false); VEHICLE.SET_VEHICLE_DOOR_BROKEN(v, 0, false)
        VEHICLE.SET_VEHICLE_TYRE_BURST(v, 1, true, 1000.0); VEHICLE.SET_VEHICLE_DIRT_LEVEL(v, 15.0)
        say("Inspector: That fell off, that did it by itself. Three thousand, please.")
    end
end)

once("Airing Out", "Vehicles", "Every car's windows popped out at once. Refreshing.", function()
    local list = cars(100, 35)
    list[#list + 1] = chaos.vehicle()
    for _, v in ipairs(list) do for i = 0, 3 do VEHICLE.REMOVE_VEHICLE_WINDOW(v, i) end end
    bang(here(), 25)
    say("Somebody hit too high a note.")
end)

once("Lightning Knows Your Address", "Weather", "One bolt. Delivered in person.", function()
    local c = here()
    say("The sky is taking aim...")
    chaos.wait(1300)
    c = here()
    MISC._FORCE_LIGHTNING_FLASH_AT_COORDS(c)
    bang(c, 2)
    for _, v in ipairs(cars(16)) do local p = chaos.coords(v); local d = math.max(2, dist(p, c)); chaos.push(v, (p.x - c.x) / d * 9, (p.y - c.y) / d * 9, 6) end
    shove(rnd(-5, 5), rnd(-5, 5), 9)
end)

once("Ripples in the Asphalt", "World", "Something big was dropped into the asphalt. The wave rolled out from you.", function()
    local c = here()
    local list = everyone(90, 50, 35)
    for r = 6, 84, 6 do
        for _, e in ipairs(list) do
            if e:exists() then local d = dist(chaos.coords(e), c); if d >= r - 6 and d < r then chaos.push(e, 0, 0, 8 - r / 16) end end
        end
        chaos.wait(90)
    end
end)

once("One Piano. Just for You", "World", "Two seconds of shadow, then music.", function()
    local c = here()
    say("It's getting darker...")
    chaos.wait(900)
    local k, fx, fy = speed(me()), facing(me())
    c = here()
    local o = chaos.spawnObject("prop_am_piano_01a", v3(c.x + fx * k * 1.6, c.y + fy * k * 1.6, c.z + 22))
    if o then ENTITY.SET_ENTITY_DYNAMIC(o, true); PHYSICS.ACTIVATE_PHYSICS(o); chaos.push(o, 0, 0, -8) end
    chaos.wait(1600)
    say("♪ Plonk. ♪")
end)

once("Cow on the Hood", "Animals", "She just decided to lie down. Drive around.", function()
    local c, fx, fy = here(), facing(me())
    local cow = chaos.spawnPed("crm_cattle_holstein_f_00", v3(c.x + fx * 1.8, c.y + fy * 1.8, c.z + 2.4), heading(me()) + math.pi / 2)
    say(cow and {"Moo.", "Cow: I'm taking the shortcut.", "Cow: Slow down, I get carsick."} or "The cow is stuck in traffic.")
end)

once("Your Bus Is Here", "Vehicles", "It arrived. From above. Fare paid.", function()
    local c, fx, fy = here(), facing(me())
    local d = 14 + speed(me()) * 1.8
    say("Bus number 13 now arriving.")
    local v = chaos.spawnVehicle("bus2", v3(c.x + fx * d, c.y + fy * d, c.z + 18), heading(me()) + math.pi / 2)
    if v then chaos.push(v, 0, 0, -6) end
end)

once("Human Cannonball, but a Car", "Vehicles", "The nearest car is fired over the horizon.", function()
    local v = ahead(cars(60), 60) or closest(cars(60), here())
    if not v then say("The cannon isn't loaded.") return end
    local c, fx, fy = chaos.coords(v), facing(me())
    bang(c, 1)
    put(v, c.x, c.y, c.z + 1.5)
    ENTITY.SET_ENTITY_VELOCITY(v, v3(fx * 75, fy * 75, 32))
    say({"FIRE!", "Driver: At least there's no traffic!", "Next stop: another county."})
end)

once("The Ramp That Isn't There", "Vehicles", "Your wheels found it.", function()
    local k, fx, fy = math.max(14, speed(me())), facing(me())
    shove(fx * k * 0.6, fy * k * 0.6, 13)
    say({"Woohooo!", "Judges: 6.0. 5.9. Ouch.", "Your suspension quit."})
end)

once("Wrong Way", "Vehicles", "Your car instantly goes backwards just as fast.", function()
    local v = chaos.vehicle()
    if not v then ENTITY.SET_ENTITY_HEADING(me(), heading(me()) + math.pi); say("You forgot where you were going.") return end
    VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, -math.max(15, speed(v)), false)
    say("Gearbox: R is for Rocket.")
end)

once("Broken Time Zone", "Time", "What time is it? Correct answer: yes.", function()
    local h = math.random(0, 23)
    CLOCK.SET_CLOCK_TIME(h, math.random(0, 59), 0, false)
    say("It's now " .. h .. " o'clock, " .. any{"goose", "inner", "grandma's", "lunar", "somebody else's"} .. " time.")
end)

once("Get Down!", "Peds", "Somebody yelled \"get down\" and everyone believed it.", function()
    say("GET DOOOOWN!")
    for _, p in ipairs(walkers(80, 40)) do chaos.throw(p, v3(0, 0, 0.6)) end
    chaos.wait(3500)
    say("As you were. It was a kettle.")
end)

once("Emergency Stop of the Planet", "World", "Earth stopped for a second. Everyone without a seat belt kept going.", function()
    local a = rnd(0, TAU)
    local x, y = math.cos(a), math.sin(a)
    for _, v in ipairs(cars(120, 50)) do chaos.push(v, x * 13, y * 13, 2.5) end
    for _, p in ipairs(walkers(70, 35)) do chaos.throw(p, v3(x * 10, y * 10, 3)) end
    shove(x * 10, y * 10, 3)
    CAM.SHAKE_GAMEPLAY_CAM(chaos.joaat("JOLT_SHAKE"), 1.0)
    say("Sorry for the stop. A squirrel was crossing the orbit.")
end)

once("Perfect Parking", "Vehicles", "The cars around you instantly parked in a neat row. Perfectionists weep with joy.", function()
    local c, fx, fy = here(), facing(me())
    local list = cars(130, 12)
    for i, v in ipairs(list) do
        local k = (i - (#list + 1) / 2) * 3
        local x, y = c.x + fx * 18 + fy * k, c.y + fy * 18 - fx * k
        put(v, x, y, floor(x, y, c.z) + 1)
        ENTITY.SET_ENTITY_HEADING(v, heading(me()))
        VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 0.0, false)
    end
    say("Nice and straight. Don't touch.")
end)

once("You've Been Replaced", "Player", "You and the nearest driver swapped lives. Theirs is moving right now.", function()
    local best, d, r = nil, nil, 1e9
    for _, v in ipairs(cars(120, 40)) do local x = driver(v); local k = dist(chaos.coords(v), here()); if x and k < r then best, d, r = v, x, k end end
    if not best then say("Nobody to swap with. Stay yourself.") return end
    local e, mine, c = chaos.player(), chaos.vehicle(), here()
    TASK.CLEAR_PED_TASKS_IMMEDIATELY(d, false, false)
    if mine then TASK.CLEAR_PED_TASKS_IMMEDIATELY(e, false, false) end
    PED.SET_PED_INTO_VEHICLE(e, best, -1)
    VEHICLE.SET_VEHICLE_FORWARD_SPEED(best, 18.0, false)
    if mine then PED.SET_PED_INTO_VEHICLE(d, mine, -1); TASK.TASK_VEHICLE_DRIVE_WANDER(d, mine, 20.0, 786468, false) else put(d, c.x, c.y, c.z + 0.2) end
    say("There are someone else's photos in the glovebox. They're yours now.")
end)

once("Friendly Slap on the Back", "Player", "From someone very strong. They missed you.", function()
    local k, fx, fy = speed(me()), facing(me())
    say("HEEEY, BUDDY!!!")
    shove(fx * (k + 22), fy * (k + 22), 4)
end)
