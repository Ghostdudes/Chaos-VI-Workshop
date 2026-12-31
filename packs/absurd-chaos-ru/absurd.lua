-- 50 more effects, as silly as possible. Headings are in radians. Model names are from ViceHook's list.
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

-- 1. Corn --------------------------------------------------------------------
timed("Кукурузный вулкан", "World", "Из тебя фонтаном бьёт кукуруза.", loop(180, function(s)
    local c = chaos.coords()
    local o = s.loose(any{"prop_am_produce_crate_s_corn_01a", "prop_am_produce_crate_m_corn_01a"}, c.x, c.y, c.z + 3, 35)
    if o then chaos.push(o, rnd(-7, 7), rnd(-7, 7), rnd(8, 13)) end
end))

-- 2-13. Things on heads, roofs and behind you ----------------------------------
hats("Тыквоголовые", "Peds", "У прохожих вместо головы тыква.", {"prop_am_pumpkin_01a"}, function() return peds(50, 14) end, 0.75)
hats("Великий переезд", "Vehicles", "Все везут на крыше диваны, кровати и пианино.", {"prop_am_sofa_01a_3s", "prop_am_bed_double_02a", "prop_am_piano_01a", "prop_am_fridge_01a"}, function() return cars(90, 12) end, 1.5, 12)
hats("Унитаз судьбы", "Player", "Над тобой висит унитаз. Просто висит.", {"mint_toilet_01a"}, function() return {chaos.mover()} end, 2.6, 1)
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

-- 14-22. Animals ----------------------------------------------------------------
pack("Белый медведь в отпуске", "Полярный медведь прилетел во Флориду и ищет тебя.", {"crm_bear_polar_f_00"}, 2, 3.0)
pack("Куриная мафия", "Пятнадцать кур пришли поговорить.", {"crb_chicken_leghorn_f_00", "crb_chicken_cubalaya_m_00"}, 15)
fall("Акулий торнадо", "Animals", "С неба падают акулы. Как в том самом кино.", "ped", {"crf_shark_hammerheadgreat_m_00", "crf_shark_tiger_m_00", "crf_shark_bull_m_00"}, 16, 900, 10, 14)
timed("НЛО забирает коров", "Animals", "Коровы медленно улетают в небо.", function(s)
    s.cows = {}
    for _ = 1, 7 do
        local x, y, z = spot(rnd(7, 16))
        local p = s.ped(any{"crm_cattle_ufoabduction_f_00", "crm_cattle_holstein_f_00"}, x, y, floor(x, y, z) + 1)
        if p then
            ENTITY.FREEZE_ENTITY_POSITION(p, true)
            s.cows[#s.cows + 1] = {p = p, x = x, y = y, z = floor(x, y, z) + 1, t = rnd(0, 6)}
        end
    end
end, function(s, dt)
    for _, w in ipairs(s.cows or {}) do
        w.t = w.t + dt
        if w.t > 14 then w.t = 0 end
        if w.p:exists() then
            put(w.p, w.x, w.y, w.z + w.t * 2)
            ENTITY.SET_ENTITY_HEADING(w.p, (w.t * 1.5) % TAU - math.pi)
        end
    end
end)
timed("Футбол броненосцами", "Animals", "В тебя пинают броненосцев.", loop(700, function(s)
    local x, y, z = spot(9)
    local p = s.ped("crm_armadillo_ninebanded_m_00", x, y, floor(x, y, z) + 1.2, 12)
    if p then
        local c = chaos.coords()
        chaos.throw(p, v3((c.x - x) * 1.8, (c.y - y) * 1.8, 4))
    end
end))

-- 23-31. Props gone wrong ---------------------------------------------------------
timed("Рояль в кустах", "World", "Каждые три секунды рядом падает рояль.", loop(3000, function(s)
    local x, y, z = spot(rnd(2, 6))
    s.loose("prop_am_piano_01a", x, y, z + 14, 8)
end))
timed("Не моргай", "World", "Тебя окружают манекены. С каждым разом они ближе.", function(s)
    s.men, s.r = {}, 16
    for i = 1, 10 do
        local x, y, z = spot(s.r)
        local o = s.prop("prop_am_mannequin_01a", x, y, z)
        if not o then break end
        ENTITY.FREEZE_ENTITY_POSITION(o, true)
        s.men[#s.men + 1] = o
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
        s.r = math.max(2.5, s.r - 2)
        chaos.wait(3000)
    end
end)
timed("Банановый выхлоп", "World", "Позади тебя остаётся след из бананов.", loop(200, function(s)
    local e = chaos.mover()
    if ENTITY.GET_ENTITY_SPEED(e) < 1 then return end
    local c, fx, fy = chaos.coords(e), facing(e)
    s.loose("prop_am_banana_01a", c.x - fx * 4, c.y - fy * 4, c.z, 60)
end))
timed("Кегельбан", "World", "Впереди вырастают кегли, сзади летит шар.", loop(4500, function(s)
    local c, fx, fy = chaos.coords(), facing(chaos.mover())
    for row = 0, 3 do
        for k = 0, row do
            local ahead, side = 12 + row * 0.8, (k - row / 2) * 0.8
            local x, y = c.x + fx * ahead + fy * side, c.y + fy * ahead - fx * side
            s.loose("prop_am_bowling_pin_01a", x, y, floor(x, y, c.z) + 0.3, 24)
        end
    end
    local b = s.loose("prop_am_bowling_ball_01a", c.x + fx * 2, c.y + fy * 2, c.z, 24)
    if b then chaos.push(b, fx * 22, fy * 22, 0) end
end))
timed("Полоса препятствий", "World", "Перед тобой постоянно вырастают диваны и конусы.", loop(1200, function(s)
    local e = chaos.mover()
    local c, fx, fy = chaos.coords(e), facing(e)
    local ahead = 15 + ENTITY.GET_ENTITY_SPEED(e)
    local x, y = c.x + fx * ahead + rnd(-3, 3), c.y + fy * ahead + rnd(-3, 3)
    s.loose(any{"prop_am_sofa_01a_2s", "prop_am_roadcone_01a", "prop_am_trafficdrum_01a", "prop_am_arcade_game_01a"}, x, y, floor(x, y, c.z) + 0.6, 20)
end))

-- 32-40. Traffic ---------------------------------------------------------------
timed("Сигнализация у всех", "Vehicles", "Орёт каждая машина в квартале.", nil, beat(2, function(s)
    s.rung = s.rung or {}
    for _, v in ipairs(cars(80)) do s.rung[tostring(v)] = v; VEHICLE.SET_VEHICLE_ALARM(v, true) end
end), function(s) for _, v in pairs(s.rung or {}) do if v:exists() then VEHICLE.SET_VEHICLE_ALARM(v, false) end end end)
timed("Море волнуется раз", "Vehicles", "Машины подпрыгивают волной, от тебя и дальше.", nil, function(s)
    local c, t = chaos.coords(), chaos.now() - s.began
    s.done = s.done or {}
    local r = (t * 25) % 90
    for _, v in ipairs(cars(90)) do
        local p, k = chaos.coords(v), tostring(v)
        local d = math.sqrt((p.x - c.x) ^ 2 + (p.y - c.y) ^ 2)
        if math.abs(d - r) < 3 and t - (s.done[k] or -9) > 2 then s.done[k] = t; chaos.push(v, 0, 0, 6) end
    end
end)
timed("Вальс машин", "Vehicles", "Машины плавно вальсируют: влево, вправо, влево.", nil, function(s, dt)
    local turn = math.cos((chaos.now() - s.began) * 2.5) * dt * 1.8
    for _, v in ipairs(cars(80)) do ENTITY.SET_ENTITY_HEADING(v, (ENTITY.GET_ENTITY_HEADING(v) or 0) + turn) end
end)
timed("Лоурайдеры", "Vehicles", "Весь трафик прыгает на гидравлике.", nil, beat(0.6, function()
    for _, v in ipairs(cars(80)) do
        if math.random() < 0.5 and not ENTITY.IS_ENTITY_IN_AIR(v) then chaos.push(v, 0, 0, 3) end
    end
end))
timed("Чехарда", "Vehicles", "Две случайные машины каждую секунду меняются местами.", nil, beat(1, function()
    local list = cars(80)
    if #list < 2 then return end
    local i = math.random(#list)
    local a, b = list[i], list[i % #list + 1]
    local p, q = chaos.coords(a), chaos.coords(b)
    local h, g = ENTITY.GET_ENTITY_HEADING(a) or 0, ENTITY.GET_ENTITY_HEADING(b) or 0
    put(a, q.x, q.y, q.z + 3); ENTITY.SET_ENTITY_HEADING(a, g)
    put(b, p.x, p.y, p.z + 0.5); ENTITY.SET_ENTITY_HEADING(b, h)
end))
timed("Аварийка-дискотека", "Vehicles", "Поворотники мигают как попало.", nil, beat(0.3, function(s)
    s.lit = s.lit or {}
    for _, v in ipairs(cars(80)) do
        s.lit[tostring(v)] = v
        VEHICLE.SET_VEHICLE_INDICATOR_LIGHTS(v, false, math.random() < 0.5)
        VEHICLE.SET_VEHICLE_INDICATOR_LIGHTS(v, true, math.random() < 0.5)
    end
end), function(s)
    for _, v in pairs(s.lit or {}) do
        if v:exists() then VEHICLE.SET_VEHICLE_INDICATOR_LIGHTS(v, false, false); VEHICLE.SET_VEHICLE_INDICATOR_LIGHTS(v, true, false) end
    end
end)
timed("Тормоза придумали трусы", "Vehicles", "Твоя машина не едет медленнее 90 км/ч.", nil, function()
    local v = chaos.vehicle()
    if v and not ENTITY.IS_ENTITY_IN_AIR(v) and ENTITY.GET_ENTITY_SPEED(v) < 25 then VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 25, false) end
end)
timed("Все паркуются боком", "Vehicles", "Машины ложатся на бок и так и едут.", nil, beat(2.5, function()
    for _, v in ipairs(cars(70, 20)) do
        local r = ENTITY.GET_ENTITY_ROTATION(v, 2)
        local degrees = math.abs(r.x) > 6.4 or math.abs(r.y) > 6.4 or math.abs(r.z) > 6.4
        ENTITY.SET_ENTITY_ROTATION(v, v3(0, degrees and 90 or math.pi / 2, r.z), 2, true)
    end
end))

-- 41-46. People ------------------------------------------------------------------
timed("Здрасьте!", "Peds", "Случайный прохожий возникает прямо перед носом.", nil, beat(1.6, function()
    local p = any(peds(80))
    if not p then return end
    local e = chaos.mover()
    local c, fx, fy = chaos.coords(e), facing(e)
    local d = 1.5 + ENTITY.GET_ENTITY_SPEED(e) * 0.8
    local x, y = c.x + fx * d, c.y + fy * d
    put(p, x, y, floor(x, y, c.z) + 1)
    lookAt(p, c.x, c.y)
end))
timed("Лёд под ногами", "Peds", "Прохожих несёт вперёд, как на катке.", nil, beat(0.3, function()
    for _, p in ipairs(peds(60)) do local fx, fy = facing(p); chaos.push(p, fx * 4, fy * 4, 0) end
end))
timed("Лифт в небо", "Peds", "Каждую секунду кто-нибудь внезапно уезжает наверх.", nil, beat(0.9, function()
    local p = any(peds(60))
    if p then chaos.throw(p, v3(0, 0, 28)) end
end))
timed("Дышащие люди", "Peds", "Прохожие надуваются и сдуваются.", nil, function(s)
    if not chaos.canScale() then return end
    s.big = s.big or {}
    for i, p in ipairs(peds(50, 25)) do
        s.big[tostring(p)] = p
        chaos.setScale(p, 1.2 + 0.6 * math.sin(chaos.now() * 4 + i))
    end
end, function(s) for _, p in pairs(s.big or {}) do if p:exists() then chaos.clearScale(p) end end end)
timed("Тише едешь", "Peds", "Замри и отомри: все застывают каждые три секунды.", nil, beat(1.5, function(s)
    s.still, s.held = not s.still, s.held or {}
    if s.still then
        for _, p in ipairs(peds(60)) do s.held[tostring(p)] = p; ENTITY.FREEZE_ENTITY_POSITION(p, true) end
    else
        for _, p in pairs(s.held) do if p:exists() then ENTITY.FREEZE_ENTITY_POSITION(p, false) end end
        s.held = {}
    end
end), function(s) for _, p in pairs(s.held or {}) do if p:exists() then ENTITY.FREEZE_ENTITY_POSITION(p, false) end end end)
timed("Автограф-сессия", "Peds", "Ты знаменитость: толпа ходит за тобой по кругу.", nil, beat(2.5, function(s)
    s.fans = s.fans or {}
    for i, p in ipairs(peds(60, 25)) do
        s.fans[tostring(p)] = p
        local a = i * 2.4 + chaos.now() * 0.4
        TASK.TASK_FOLLOW_TO_OFFSET_OF_ENTITY(p, chaos.player(), v3(math.cos(a) * 3, math.sin(a) * 3, 0), 3.0, -1, 0.5, true, false, false, false, false)
    end
end), function(s) for _, p in pairs(s.fans or {}) do if p:exists() then TASK.CLEAR_PED_TASKS(p, false, false) end end end)

-- 47-50. You ----------------------------------------------------------------------
timed("Реактивный пердёж", "Player", "Время от времени тебя резко уносит вперёд.", nil, beat(3.5, function()
    local e = chaos.mover()
    local fx, fy = facing(e)
    chaos.notify(any{"Пфффф!", "Прррр!", "Ой. Извините.", "Это не я."})
    if chaos.vehicle() then chaos.push(e, fx * 18, fy * 18, 2) else chaos.throw(e, v3(fx * 12, fy * 12, 6)) end
end))
timed("Обратный отсчёт", "Player", "10, 9, 8... Что будет на нуле, не знает никто.", nil, beat(1, function(s)
    s.left = (s.left or 11) - 1
    if s.left > 0 then chaos.notify(tostring(s.left) .. "...")
    elseif s.left == 0 then
        local c = chaos.coords()
        if math.random() < 0.5 then chaos.notify("Ничего. Расходимся.")
        else
            chaos.notify("СЮРПРИЗ!")
            for i = 1, 8 do FIRE.ADD_EXPLOSION(v3(c.x + math.cos(i / 8 * TAU) * 15, c.y + math.sin(i / 8 * TAU) * 15, c.z + 4), 0, 0.0, true, false, 0.6) end
        end
    elseif s.left < -4 then s.left = 11 end
end))
