-- 50 extra effects. Helpers are local, so they can't clash with other packs'.
-- Every vehicle near you, yours included.
local function allVehicles()
    local list = chaos.vehiclesWide(170, 80)
    list[#list + 1] = chaos.vehicle()
    return list
end
local function near(e, r)
    local a, c = chaos.coords(e), chaos.coords()
    return (a.x - c.x) ^ 2 + (a.y - c.y) ^ 2 + (a.z - c.z) ^ 2 <= r * r
end
local function cars(r, mineToo)
    local out, mine = {}, chaos.vehicle()
    for _, v in ipairs(allVehicles()) do
        if v:exists() and near(v, r or 150) and (mineToo or v ~= mine) then out[#out + 1] = v end
    end
    return out
end
local function peds()
    local out, me = {}, chaos.player()
    for _, p in ipairs(chaos.pedsWide(80, 60)) do
        if p:exists() and p ~= me and not PED.IS_PED_DEAD_OR_DYING(p, true) and not PED.IS_PED_IN_ANY_VEHICLE(p, false, false, false) then
            out[#out + 1] = p
        end
    end
    return out
end
local function add(name, category, desc, spec)
    spec.name, spec.category, spec.desc = name, category, desc
    spec.type = spec.type or "short"
    chaos.effect(spec)
end
-- A short effect that does something every `step` seconds.
local function every(name, category, desc, step, fn, stop)
    local nextAt = 0
    add(name, category, desc, {
        start = function() nextAt = 0 end,
        tick = function(dt)
            if chaos.now() >= nextAt then
                nextAt = chaos.now() + step
                fn(dt)
            end
        end,
        stop = stop,
    })
end
-- One that changes entities and puts every one of them back at the end.
local function marked(name, category, desc, list, set, undo)
    local seen = {}
    every(name, category, desc, 0.5, function()
        for _, e in ipairs(list()) do
            local k = tostring(e)
            if not seen[k] then seen[k] = e; set(e) end
        end
    end, function()
        for _, e in pairs(seen) do
            if e:exists() then undo(e) end
        end
        seen = {}
    end)
end
local function around(e, sideways, away, up)
    local p, c = chaos.coords(e), chaos.coords()
    local dx, dy = p.x - c.x, p.y - c.y
    local l = math.sqrt(dx * dx + dy * dy)
    if l < 1 then return end
    dx, dy = dx / l, dy / l
    chaos.push(e, dx * away - dy * sideways, dy * away + dx * sideways, up)
end
local function heading(x, y) return math.atan(-x, y) end  -- radians, as the game has them
local function facePlayer(v)
    local p, c = chaos.coords(v), chaos.coords()
    ENTITY.SET_ENTITY_HEADING(v, heading(c.x - p.x, c.y - p.y))
end

-- Vehicles ------------------------------------------------------------------
every("Задний ход", "Vehicles", "Все чужие машины несутся задом.", 0, function()
    for _, v in ipairs(cars()) do
        if not ENTITY.IS_ENTITY_IN_AIR(v) then VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, -30, false) end
    end
end)
every("Всем стоять", "Vehicles", "Все машины встают намертво, твоя тоже.", 0, function()
    for _, v in ipairs(cars(150, true)) do
        if not ENTITY.IS_ENTITY_IN_AIR(v) then VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 0, false) end
    end
end)
every("Машины-волчки", "Vehicles", "Машины крутятся на месте.", 0, function(dt)
    for _, v in ipairs(cars(80)) do ENTITY.SET_ENTITY_HEADING(v, ENTITY.GET_ENTITY_HEADING(v) + dt * 6.3) end
end)
add("Колёсами вверх", "Vehicles", "Все машины вокруг переворачиваются на крышу.", {type = "instant", start = function()
    for _, v in ipairs(cars(100)) do
        local r = ENTITY.GET_ENTITY_ROTATION(v, 2)
        local degrees = math.abs(r.x) > 6.4 or math.abs(r.y) > 6.4 or math.abs(r.z) > 6.4  -- as Flip Vehicle tells
        ENTITY.SET_ENTITY_ROTATION(v, chaos.vec(0, degrees and 180 or math.pi, r.z), 2, true)
    end
end})
marked("Машины-невидимки", "Vehicles", "Чужие машины не видно, водители едут по воздуху.", cars,
    function(v) ENTITY.SET_ENTITY_VISIBLE(v, false) end, function(v) ENTITY.SET_ENTITY_VISIBLE(v, true) end)
marked("Машины-призраки", "Vehicles", "Машины полупрозрачные.", cars,
    function(v) ENTITY.SET_ENTITY_ALPHA(v, 90, false) end, function(v) ENTITY.RESET_ENTITY_ALPHA(v) end)
every("Боковой ветер", "Vehicles", "Машины сносит вбок.", 0.3, function()
    for _, v in ipairs(cars(100)) do chaos.push(v, 4, 0, 0) end
end)
every("Свинарник на колёсах", "Vehicles", "Все машины в грязи по крышу.", 1, function()
    for _, v in ipairs(cars(150, true)) do VEHICLE.SET_VEHICLE_DIRT_LEVEL(v, 15.0) end
end)
add("Моторы при смерти", "Vehicles", "Двигатели всех чужих машин еле живы и дымят.", {type = "instant", start = function()
    for _, v in ipairs(cars(100)) do VEHICLE.SET_VEHICLE_ENGINE_HEALTH(v, 50.0) end
end})
every("Глохнут все", "Vehicles", "У всех чужих машин глохнет мотор.", 0.5, function()
    for _, v in ipairs(cars()) do VEHICLE.SET_VEHICLE_ENGINE_ON(v, false, true, true) end
end)
add("Двери настежь", "Vehicles", "У всех машин открываются все двери.", {type = "instant", start = function()
    for _, v in ipairs(cars(80, true)) do
        for door = 0, 5 do VEHICLE.SET_VEHICLE_DOOR_OPEN(v, door, false, false) end
    end
end})
every("Машинная карусель", "Vehicles", "Машины кружат вокруг тебя.", 0.25, function()
    for _, v in ipairs(cars(60)) do around(v, 3, -0.5, 0) end
end)
every("Отталкиватель машин", "Vehicles", "Машины отлетают от тебя.", 0.25, function()
    for _, v in ipairs(cars(30)) do around(v, 0, 6, 0.5) end
end)
every("Машины-пузыри", "Vehicles", "Чужие машины всплывают в воздух.", 0.2, function()
    for _, v in ipairs(cars(80)) do chaos.push(v, 0, 0, 2.5) end
end)
every("Все на тебя смотрят фарами", "Vehicles", "Машины разворачиваются носом к тебе.", 0.5, function()
    for _, v in ipairs(cars(80)) do facePlayer(v) end
end)
every("Пьяные водители", "Vehicles", "Чужие машины виляют.", 0.4, function()
    for _, v in ipairs(cars(100)) do
        if ENTITY.GET_ENTITY_SPEED(v) > 2 then ENTITY.SET_ENTITY_HEADING(v, ENTITY.GET_ENTITY_HEADING(v) + math.random(-25, 25) / 57.3) end
    end
end)
local blink = false
every("Светомузыка", "Vehicles", "Фары всех машин мигают.", 0.25, function()
    blink = not blink
    for _, v in ipairs(cars(150, true)) do VEHICLE.SET_VEHICLE_LIGHTS(v, blink and 2 or 1) end
end, function()
    for _, v in ipairs(cars(300, true)) do VEHICLE.SET_VEHICLE_LIGHTS(v, 0) end
end)
every("Тачка-кузнечик", "Vehicles", "Твоя машина всё время подпрыгивает.", 1.5, function()
    local v = chaos.vehicle()
    if v and not ENTITY.IS_ENTITY_IN_AIR(v) then chaos.push(v, 0, 0, 8) end
end)
every("Самолётный режим", "Vehicles", "Разгонись, и машина взлетает.", 0.1, function()
    local v = chaos.vehicle()
    if v and ENTITY.GET_ENTITY_SPEED(v) > 20 then chaos.push(v, 0, 0, 2.2) end
end)
add("Пинок под бампер", "Vehicles", "Твоя машина мгновенно получает +60 м/с.", {type = "instant", start = function()
    local v = chaos.vehicle()
    if v then VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, ENTITY.GET_ENTITY_SPEED(v) + 60, false) end
end})
local slowed
every("Черепаший режим", "Vehicles", "Твоя машина не едет быстрее 20 км/ч.", 0.2, function()
    local v = chaos.vehicle()
    if v then slowed = v; ENTITY.SET_ENTITY_MAX_SPEED(v, 5.5) end
end, function()
    if slowed and slowed:exists() then ENTITY.SET_ENTITY_MAX_SPEED(slowed, 1000.0) end
    slowed = nil
end)

-- Peds ----------------------------------------------------------------------
every("Руки вверх", "Peds", "Все вокруг сдаются.", 3, function()
    for _, p in ipairs(peds()) do TASK.TASK_HANDS_UP(p, 3500, chaos.player(), -1, 0) end
end)
every("Всем присесть", "Peds", "Все вокруг в ужасе приседают.", 3, function()
    for _, p in ipairs(peds()) do TASK.TASK_COWER(p, 3500, chaos.player(), 0) end
end)
every("Прыг-скок", "Peds", "Прохожие прыгают без остановки.", 1.5, function()
    for _, p in ipairs(peds()) do TASK.TASK_JUMP(p, true) end
end)
every("Паломники", "Peds", "Все идут к тебе.", 3, function()
    for _, p in ipairs(peds()) do TASK.TASK_GO_TO_ENTITY(p, chaos.player(), -1, 2.0, 2.0) end
end)
every("Что уставились", "Peds", "Все поворачиваются и смотрят на тебя.", 2, function()
    for _, p in ipairs(peds()) do TASK.TASK_TURN_PED_TO_FACE_ENTITY(p, chaos.player(), 2500, 0.0, 0.0, 0.0) end
end)
every("Скороходы", "Peds", "Прохожие двигаются втрое быстрее.", 0, function()
    for _, p in ipairs(peds()) do PED.SET_PED_MOVE_RATE_OVERRIDE(p, 3.0) end
end)
every("Сонное царство", "Peds", "Прохожие еле шевелятся.", 0, function()
    for _, p in ipairs(peds()) do PED.SET_PED_MOVE_RATE_OVERRIDE(p, 0.3) end
end)
marked("Город призраков", "Peds", "Прохожие полупрозрачные.", peds,
    function(p) ENTITY.SET_ENTITY_ALPHA(p, 90, false) end, function(p) ENTITY.RESET_ENTITY_ALPHA(p) end)
every("Воздушные шарики", "Peds", "Прохожие улетают вверх.", 0.3, function()
    for _, p in ipairs(peds()) do chaos.push(p, 0, 0, 3) end
end)
add("Массовый обморок", "Peds", "Все вокруг валятся с ног.", {type = "instant", start = function()
    for _, p in ipairs(peds()) do chaos.throw(p, chaos.vec(0, 0, 1)) end
end})
every("Пылесос для людей", "Peds", "Прохожих затягивает к тебе.", 0.3, function()
    for _, p in ipairs(peds()) do around(p, 0, -3, 0.5) end
end)
every("Силовое поле", "Peds", "Кто подошёл близко, тот отлетел.", 0.2, function()
    for _, p in ipairs(peds()) do
        if near(p, 6) then chaos.throw(p, chaos.vec(math.random(-10, 10), math.random(-10, 10), 8)) end
    end
end)
every("Хоровод", "Peds", "Прохожих носит по кругу.", 0.25, function()
    for _, p in ipairs(peds()) do around(p, 3, 0, 0.3) end
end)
local sized = {}
every("Великаны и гномы", "Peds", "Прохожие разного роста: кто огромный, кто крошечный.", 0, function()
    if not chaos.canScale() then return end
    for _, p in ipairs(peds()) do
        local k = tostring(p)
        sized[k] = sized[k] or {p, math.random() < 0.5 and 0.4 or 2.2}
        chaos.setScale(p, sized[k][2])
    end
end, function()
    for _, s in pairs(sized) do
        if s[1]:exists() then chaos.clearScale(s[1]) end
    end
    sized = {}
end)

-- Player --------------------------------------------------------------------
add("Бездонный магазин", "Player", "Патроны не кончаются.", {
    start = function() WEAPON.SET_PED_INFINITE_AMMO_CLIP(chaos.player(), true) end,
    tick = function() WEAPON.SET_PED_INFINITE_AMMO_CLIP(chaos.player(), true) end,
    stop = function() WEAPON.SET_PED_INFINITE_AMMO_CLIP(chaos.player(), false) end,
})
every("Икота", "Player", "Тебя всё время подбрасывает на месте.", 2, function()
    chaos.push(chaos.mover(), 0, 0, 3)
end)
every("Банановая кожура", "Player", "Ты постоянно падаешь.", 6, function()
    if not chaos.vehicle() then chaos.knockOut() end
end)
add("Ты призрак", "Player", "Ты полупрозрачный.", {
    start = function() ENTITY.SET_ENTITY_ALPHA(chaos.player(), 80, false) end,
    tick = function() end,
    stop = function() ENTITY.RESET_ENTITY_ALPHA(chaos.player()) end,
})
every("Пружины вместо ног", "Player", "Тебя регулярно запускает в небо, приземление мягкое.", 5, function()
    if not chaos.vehicle() then chaos.throw(chaos.player(), chaos.vec(0, 0, 14)) end
end)
every("Вертушка", "Player", "Тебя крутит на месте.", 0, function(dt)
    local e = chaos.mover()
    ENTITY.SET_ENTITY_HEADING(e, ENTITY.GET_ENTITY_HEADING(e) + dt * 4.2)
end)

-- World ---------------------------------------------------------------------
every("Сухая гроза", "World", "Молнии сверкают без остановки.", 0.7, function() MISC.FORCE_LIGHTNING_FLASH() end)
local day = false
add("Огненное кольцо", "World", "Вокруг тебя вспыхивает круг огня.", {type = "instant", start = function()
    local c = chaos.coords()
    for i = 0, 15 do
        local a = i / 16 * 2 * math.pi
        FIRE.START_SCRIPT_FIRE(chaos.vec(c.x + math.cos(a) * 8, c.y + math.sin(a) * 8, c.z - 1), 1, false, 0.0, 0)
    end
end})
every("Салют", "World", "Взрывы высоко над головой.", 0.6, function()
    local c = chaos.coords()
    FIRE.ADD_EXPLOSION(chaos.vec(c.x + math.random(-30, 30), c.y + math.random(-30, 30), c.z + math.random(25, 45)), 0, 0.0, true, false, 0.0)
end)
every("Взрывной хвост", "World", "Пока движешься, позади тебя взрывается.", 0.8, function()
    local e = chaos.mover()
    if ENTITY.GET_ENTITY_SPEED(e) > 3 then
        FIRE.ADD_EXPLOSION(ENTITY.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(e, chaos.vec(0, -12, 0)), 0, 1.0, true, false, 0.5)
    end
end)
local frozen = {}
every("Стоп-кадр", "World", "Люди и чужие машины замирают на месте.", 0.5, function()
    for _, list in ipairs({cars(100), peds()}) do
        for _, e in ipairs(list) do
            frozen[tostring(e)] = e
            ENTITY.FREEZE_ENTITY_POSITION(e, true)
        end
    end
end, function()
    for _, e in pairs(frozen) do
        if e:exists() then ENTITY.FREEZE_ENTITY_POSITION(e, false) end
    end
    frozen = {}
end)
add("Встряска", "World", "Всё вокруг разом подпрыгивает.", {type = "instant", start = function()
    for _, v in ipairs(cars(80, true)) do chaos.push(v, 0, 0, 12) end
    for _, p in ipairs(peds()) do chaos.throw(p, chaos.vec(0, 0, 10)) end
end})
add("Велосипедный фонтан", "World", "Вокруг появляются восемь великов и разлетаются.", {type = "instant", start = function()
    local c = chaos.coords()
    for i = 1, 8 do
        local v = chaos.spawnVehicle("bmx", chaos.vec(c.x + math.random(-4, 4), c.y + math.random(-4, 4), c.z + 3 + i), math.random() * 6.28)
        if v then chaos.push(v, math.random(-8, 8), math.random(-8, 8), 10) end
    end
end})
