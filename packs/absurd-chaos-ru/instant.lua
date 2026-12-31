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

once("Весь город передумал", "Vehicles", "Все машины разом разворачиваются и едут обратно с той же скоростью.", function()
    for _, v in ipairs(cars(150, 60)) do
        local k = speed(v)
        ENTITY.SET_ENTITY_HEADING(v, heading(v) + math.pi)
        VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, k, false)
    end
    say("Все вспомнили про утюг.")
end)

once("Залез куда-то", "Player", "Ты на самой высокой крыше поблизости. Как слезать, думай сам(а).", function()
    local c, best = here(), nil
    for i = 1, 24 do
        local a, r = i / 24 * TAU, 15 + i % 4 * 14
        local x, y = c.x + math.cos(a) * r, c.y + math.sin(a) * r
        local z = chaos.groundZ(v3(x, y, c.z + 120))
        if z and (not best or z > best.z) then best = v3(x, y, z) end
    end
    if best and best.z > c.z + 3 then put(me(), best.x, best.y, best.z + 1.3); say({"Кис-кис-кис.", "Вызывайте пожарных.", "Отсюда видно твои ошибки."})
    else say("Крыш рядом нет. Прыгай."); shove(0, 0, 16) end
end)

once("Башня из машин", "Vehicles", "Ближайшие машины складываются в башню прямо перед тобой.", function()
    local c, fx, fy = here(), facing(me())
    local x, y = c.x + fx * 16, c.y + fy * 16
    local z = floor(x, y, c.z)
    for i, v in ipairs(cars(110, 9)) do
        put(v, x, y, z + 1 + (i - 1) * 2)
        ENTITY.SET_ENTITY_HEADING(v, i % 2 * math.pi / 2)
        ENTITY.SET_ENTITY_VELOCITY(v, v3(0, 0, 0))
    end
    say("Дженга. Твой ход.")
end)

once("Стоп-кран", "Vehicles", "Машина останавливается. Ты нет.", function()
    local v, p = chaos.vehicle(), chaos.player()
    if not v then say("Стоп-кран сорван. Кто-то где-то вылетел."); return end
    local k, fx, fy = math.max(10, speed(v)), facing(v)
    local c = chaos.coords(v)
    VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 0.0, false)
    TASK.CLEAR_PED_TASKS_IMMEDIATELY(p, false, false)
    put(p, c.x + fx * 3.5, c.y + fy * 3.5, c.z + 1.2)
    chaos.wait(50)
    chaos.throw(p, v3(fx * k, fy * k, 6))
end)

once("Групповое фото", "Peds", "Прохожие выстроились перед тобой в ряд. Скажи «сыр».", function()
    local c, fx, fy = here(), facing(me())
    local row = walkers(120, 11)
    if #row == 0 then say("Фотограф: А где все?") return end
    for i, p in ipairs(row) do
        local k = (i - (#row + 1) / 2) * 0.9
        local x, y = c.x + fx * 6 + fy * k, c.y + fy * 6 - fx * k
        put(p, x, y, floor(x, y, c.z) + 1)
        lookAt(p, c.x, c.y)
        ENTITY.FREEZE_ENTITY_POSITION(p, true)
    end
    say("Фотограф: Три... два...")
    chaos.wait(2000)
    say("ЩЁЛК! Все моргнули.")
    for _, p in ipairs(row) do if p:exists() then ENTITY.FREEZE_ENTITY_POSITION(p, false); chaos.push(p, 0, 0, 4) end end
end)

once("Тебя заблокировали", "Vehicles", "Машины припарковались вокруг тебя носом внутрь. Вежливо.", function()
    local c, list = here(), cars(130, 8)
    for i, v in ipairs(list) do
        local a = i / #list * TAU
        local x, y = c.x + math.cos(a) * 7.5, c.y + math.sin(a) * 7.5
        put(v, x, y, floor(x, y, c.z) + 1)
        lookAt(v, c.x, c.y)
        VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 0.0, false)
    end
    say({"Я на пять минуточек!", "Телефон под стеклом. Стекла нет."})
end)

once("Водители на крышах", "Vehicles", "Все водители сидят на крышах. Машины об этом не знают.", function()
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
    say(n > 0 and "Водителей на крышах: " .. n .. ". Вид лучше, рулить сложнее." or "Водителей рядом нет. Зато крыши свободны.")
end)

once("Пространство съёжилось", "World", "Всё вокруг стало вдвое ближе к тебе.", function()
    local c = here()
    for _, e in ipairs(everyone(120, 45, 30)) do
        local p = chaos.coords(e)
        local d = dist(p, c)
        if d > 10 then local x, y = (p.x + c.x) / 2, (p.y + c.y) / 2; put(e, x, y, floor(x, y, p.z) + 1.2) end
    end
    say("Мир сел после стирки.")
end)

once("Сдвиг по фазе", "World", "Весь мир подвинули на шесть метров вправо. Тебя забыли.", function()
    local fx, fy = facing(me())
    for _, e in ipairs(everyone(130, 50, 35)) do local p = chaos.coords(e); put(e, p.x + fy * 6, p.y - fx * 6, p.z + 0.6) end
    say("Извините, двигали мебель.")
end)

once("Это был сон", "Time", "Тебя уносит в небо, ты просыпаешься там же. Или ещё нет?", function()
    local e = me()
    local c, h = chaos.coords(e), heading(e)
    MISC.SET_TIME_SCALE(0.5)
    shove(rnd(-4, 4), rnd(-4, 4), 24)
    chaos.wait(2200)
    MISC.SET_TIME_SCALE(1.0)
    if e:exists() then put(e, c.x, c.y, c.z + 0.1); ENTITY.SET_ENTITY_HEADING(e, h) end
    say({"Это был сон.", "Проснись, ты за рулём.", "Приснится же. Наверное."})
end)

once("МИССИЯ ПРОВАЛЕНА", "Player", "Что за миссия, никто не объяснил.", function()
    MISC.SET_TIME_SCALE(0.15)
    say("МИССИЯ ПРОВАЛЕНА: " .. any{"вы не полили кактус", "гусь был важен для сюжета", "вы слишком громко думали", "цель сбежала в другую игру"})
    chaos.wait(1200)
    MISC.SET_TIME_SCALE(1.0)
    say("Шучу. Миссии не было.")
end)

once("Розыгрыш от полиции", "Player", "Пять звёзд! Через четыре секунды признаются, что пошутили. Обычно.", function()
    local p = chaos.player()
    local had = PLAYER.GET_PLAYER_WANTED_LEVEL(p) or 0
    PLAYER.VI_RAISE_PLAYER_WANTED_LEVEL(p, 5)
    say("ВСЕМ ПОСТАМ! ВОТ ЭТОТ!")
    chaos.wait(4000)
    if math.random() < 0.8 then
        PLAYER.CLEAR_PLAYER_WANTED_LEVEL(chaos.player())
        if had > 0 then PLAYER.VI_RAISE_PLAYER_WANTED_LEVEL(chaos.player(), had) end
        say("Полиция: Видел бы ты своё лицо!")
    else say("Полиция: Мы передумали шутить.") end
end)

once("Избранный", "Peds", "Один прохожий избран. Небо ждёт именно его.", function()
    local p = any(walkers(50, 25))
    if not p then say("Небо: Никого достойного. Зайду позже.") return end
    say({"Прохожий: Меня зовут!", "Прохожий: Я всегда знал!", "Прохожий: А как же ипотека?"})
    local c = chaos.coords(p)
    bang(c, 12)
    chaos.throw(p, v3(0, 0, 45))
end)

once("Сколько лет, сколько зим", "Peds", "Старый знакомый возник вплотную. Имени ты не помнишь.", function()
    local p = any(walkers(120, 30))
    if not p then say("Знакомый: Не смог приехать, но обнимаю.") return end
    local c, fx, fy = here(), facing(me())
    local d = chaos.vehicle() and 5 or 1.1
    local x, y = c.x + fx * d, c.y + fy * d
    put(p, x, y, floor(x, y, c.z) + 1); lookAt(p, c.x, c.y)
    TASK.TASK_STAND_STILL(p, 5000)
    say("Знакомый: " .. any{"Узнаёшь? НЕ УЗНАЁШЬ?!", "Ты мне с 2009-го сотку должен(на)!", "А ты поправился(ась)!", "О, живой! А мне говорили..."})
end)

once("СЮРПРИЗ!", "Peds", "За твоей спиной десять человек, и все кричат.", function()
    local c, fx, fy = here(), facing(me())
    for i, p in ipairs(walkers(130, 10)) do
        local a = (i / 10 - 0.5) * 2.4
        local x, y = c.x - (fx * math.cos(a) - fy * math.sin(a)) * 3.5, c.y - (fy * math.cos(a) + fx * math.sin(a)) * 3.5
        put(p, x, y, floor(x, y, c.z) + 1); lookAt(p, c.x, c.y); chaos.push(p, 0, 0, 4)
    end
    for i = 1, 5 do bang(c, 9 + i * 3) end
    say("СЮРПРИЗ!!! Это не твой день рождения.")
end)

once("Угон века", "Vehicles", "Случайный прохожий уже за рулём твоей машины. Ты уже нет.", function()
    local v, p = chaos.vehicle(), closest(walkers(80, 25), here())
    if not v or not p then say("Угонщик: Угонять нечего. Стыдно за тебя.") return end
    local c, fx, fy = chaos.coords(v), facing(v)
    local e = chaos.player()
    TASK.CLEAR_PED_TASKS_IMMEDIATELY(e, false, false)
    put(e, c.x + fy * 2.8, c.y - fx * 2.8, c.z + 0.6)
    TASK.CLEAR_PED_TASKS_IMMEDIATELY(p, false, false)
    PED.SET_PED_INTO_VEHICLE(p, v, -1)
    TASK.TASK_VEHICLE_DRIVE_WANDER(p, v, 45.0, 786468, false)
    say({"Угонщик: Я быстро!", "Угонщик: Спасибо, как раз опаздывал!", "Угонщик: Верну с полным баком. Нет."})
end)

once("Потеряны ключи", "Vehicles", "Ты снаружи, машина закрыта, ключи внутри. Классика.", function()
    local v = chaos.vehicle()
    if not v then say("Ключи потеряны. Машины, правда, тоже нет.") return end
    TASK.TASK_LEAVE_ANY_VEHICLE(chaos.player(), 0, 0)
    chaos.wait(2500)
    if v:exists() then
        VEHICLE.SET_VEHICLE_DOORS_SHUT(v, false); VEHICLE.SET_VEHICLE_DOORS_LOCKED(v, 2)
        say("*щёлк* Ключи в замке зажигания.")
        chaos.wait(15000)
        if v:exists() then VEHICLE.SET_VEHICLE_DOORS_LOCKED(v, 1); say("Прохожий открыл машину шпилькой. Не спрашивай.") end
    end
end)

once("Орёл или решка", "Player", "Монетка решит, здоров(а) ты или почти нет.", function()
    say("Монетка летит...")
    chaos.wait(1500)
    if math.random() < 0.5 then heal(); say("ОРЁЛ! Полное здоровье.")
    else ENTITY.SET_ENTITY_HEALTH(chaos.player(), math.max(5, ENTITY.GET_ENTITY_MAX_HEALTH(chaos.player(), false) // 8), nil, false, false); say("РЕШКА. Не чихай.") end
end)

once("Техосмотр", "Vehicles", "Инспектор посмотрел на машину. Либо как новая, либо как была у него.", function()
    local v = chaos.vehicle()
    if not v then say("Инспектор: Колени скрипят. Не прошёл(а).") return end
    if math.random() < 0.5 then VEHICLE.SET_VEHICLE_FIXED(v); VEHICLE.SET_VEHICLE_DIRT_LEVEL(v, 0.0); say("Инспектор: Идеально. Даже помыл.")
    else
        VEHICLE.SET_VEHICLE_DOOR_BROKEN(v, 4, false); VEHICLE.SET_VEHICLE_DOOR_BROKEN(v, 0, false)
        VEHICLE.SET_VEHICLE_TYRE_BURST(v, 1, true, 1000.0); VEHICLE.SET_VEHICLE_DIRT_LEVEL(v, 15.0)
        say("Инспектор: Это отвалилось, это само. С вас три тысячи.")
    end
end)

once("Проветривание", "Vehicles", "У всех машин разом вылетели стёкла. Свежо.", function()
    local list = cars(100, 35)
    list[#list + 1] = chaos.vehicle()
    for _, v in ipairs(list) do for i = 0, 3 do VEHICLE.REMOVE_VEHICLE_WINDOW(v, i) end end
    bang(here(), 25)
    say("Кто-то взял слишком высокую ноту.")
end)

once("Молния знает твой адрес", "Weather", "Один разряд. Лично в руки.", function()
    local c = here()
    say("Небо прицеливается...")
    chaos.wait(1300)
    c = here()
    MISC._FORCE_LIGHTNING_FLASH_AT_COORDS(c)
    bang(c, 2)
    for _, v in ipairs(cars(16)) do local p = chaos.coords(v); local d = math.max(2, dist(p, c)); chaos.push(v, (p.x - c.x) / d * 9, (p.y - c.y) / d * 9, 6) end
    shove(rnd(-5, 5), rnd(-5, 5), 9)
end)

once("Круги на асфальте", "World", "В асфальт уронили что-то большое. Волна пошла от тебя наружу.", function()
    local c = here()
    local list = everyone(90, 50, 35)
    for r = 6, 84, 6 do
        for _, e in ipairs(list) do
            if e:exists() then local d = dist(chaos.coords(e), c); if d >= r - 6 and d < r then chaos.push(e, 0, 0, 8 - r / 16) end end
        end
        chaos.wait(90)
    end
end)

once("Рояль. Один. Лично тебе", "World", "Две секунды тени, потом музыка.", function()
    local c = here()
    say("Становится темнее...")
    chaos.wait(900)
    local k, fx, fy = speed(me()), facing(me())
    c = here()
    local o = chaos.spawnObject("prop_am_piano_01a", v3(c.x + fx * k * 1.6, c.y + fy * k * 1.6, c.z + 22))
    if o then ENTITY.SET_ENTITY_DYNAMIC(o, true); PHYSICS.ACTIVATE_PHYSICS(o); chaos.push(o, 0, 0, -8) end
    chaos.wait(1600)
    say("♪ Плям. ♪")
end)

once("Корова на капоте", "Animals", "Она просто решила прилечь. Объезжай.", function()
    local c, fx, fy = here(), facing(me())
    local cow = chaos.spawnPed("crm_cattle_holstein_f_00", v3(c.x + fx * 1.8, c.y + fy * 1.8, c.z + 2.4), heading(me()) + math.pi / 2)
    say(cow and {"Му.", "Корова: Я короткой дорогой.", "Корова: Не гони, меня укачивает."} or "Корова застряла в пробке.")
end)

once("Автобус подан", "Vehicles", "Приехал. Сверху. Проезд оплачен.", function()
    local c, fx, fy = here(), facing(me())
    local d = 14 + speed(me()) * 1.8
    say("Автобус номер 13 прибывает.")
    local v = chaos.spawnVehicle("bus2", v3(c.x + fx * d, c.y + fy * d, c.z + 18), heading(me()) + math.pi / 2)
    if v then chaos.push(v, 0, 0, -6) end
end)

once("Человек-ядро, но машина", "Vehicles", "Ближайшая машина выстреливает за горизонт.", function()
    local v = ahead(cars(60), 60) or closest(cars(60), here())
    if not v then say("Пушка не заряжена.") return end
    local c, fx, fy = chaos.coords(v), facing(me())
    bang(c, 1)
    put(v, c.x, c.y, c.z + 1.5)
    ENTITY.SET_ENTITY_VELOCITY(v, v3(fx * 75, fy * 75, 32))
    say({"ПЛИ!", "Водитель: Зато без пробок!", "Следующая остановка: другой округ."})
end)

once("Трамплин, которого нет", "Vehicles", "Ты нашёл(а) его колёсами.", function()
    local k, fx, fy = math.max(14, speed(me())), facing(me())
    shove(fx * k * 0.6, fy * k * 0.6, 13)
    say({"Йухууу!", "Судьи: 6,0. 5,9. Ой.", "Рессоры уволились."})
end)

once("Не в ту сторону", "Vehicles", "Твоя машина мгновенно едет назад с той же скоростью.", function()
    local v = chaos.vehicle()
    if not v then ENTITY.SET_ENTITY_HEADING(me(), heading(me()) + math.pi); say("Ты забыл(а), куда шёл(шла).") return end
    VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, -math.max(15, speed(v)), false)
    say("Коробка передач: Р значит «Ракета».")
end)

once("Часовой пояс сломался", "Time", "Который час? Правильный ответ: да.", function()
    local h = math.random(0, 23)
    CLOCK.SET_CLOCK_TIME(h, math.random(0, 59), 0, false)
    say("Сейчас " .. h .. " часов по " .. any{"гусиному", "внутреннему", "бабушкиному", "лунному", "чужому"} .. " времени.")
end)

once("Ложись!", "Peds", "Кто-то крикнул «ложись», и все поверили.", function()
    say("ЛОЖИИИИСЬ!")
    for _, p in ipairs(walkers(80, 40)) do chaos.throw(p, v3(0, 0, 0.6)) end
    chaos.wait(3500)
    say("Отбой. Это был чайник.")
end)

once("Экстренное торможение планеты", "World", "Земля остановилась на секунду. Все, кто не пристёгнут, поехали дальше.", function()
    local a = rnd(0, TAU)
    local x, y = math.cos(a), math.sin(a)
    for _, v in ipairs(cars(120, 50)) do chaos.push(v, x * 13, y * 13, 2.5) end
    for _, p in ipairs(walkers(70, 35)) do chaos.throw(p, v3(x * 10, y * 10, 3)) end
    shove(x * 10, y * 10, 3)
    CAM.SHAKE_GAMEPLAY_CAM(chaos.joaat("JOLT_SHAKE"), 1.0)
    say("Просим прощения за остановку. Белка перебегала орбиту.")
end)

once("Идеальная парковка", "Vehicles", "Машины вокруг мгновенно припарковались ровным рядом. Перфекционисты плачут от счастья.", function()
    local c, fx, fy = here(), facing(me())
    local list = cars(130, 12)
    for i, v in ipairs(list) do
        local k = (i - (#list + 1) / 2) * 3
        local x, y = c.x + fx * 18 + fy * k, c.y + fy * 18 - fx * k
        put(v, x, y, floor(x, y, c.z) + 1)
        ENTITY.SET_ENTITY_HEADING(v, heading(me()))
        VEHICLE.SET_VEHICLE_FORWARD_SPEED(v, 0.0, false)
    end
    say("Ровненько. Не трогай.")
end)

once("Тебя подменили", "Player", "Ты и ближайший водитель поменялись жизнями. Его жизнь сейчас едет.", function()
    local best, d, r = nil, nil, 1e9
    for _, v in ipairs(cars(120, 40)) do local x = driver(v); local k = dist(chaos.coords(v), here()); if x and k < r then best, d, r = v, x, k end end
    if not best then say("Меняться не с кем. Оставайся собой.") return end
    local e, mine, c = chaos.player(), chaos.vehicle(), here()
    TASK.CLEAR_PED_TASKS_IMMEDIATELY(d, false, false)
    if mine then TASK.CLEAR_PED_TASKS_IMMEDIATELY(e, false, false) end
    PED.SET_PED_INTO_VEHICLE(e, best, -1)
    VEHICLE.SET_VEHICLE_FORWARD_SPEED(best, 18.0, false)
    if mine then PED.SET_PED_INTO_VEHICLE(d, mine, -1); TASK.TASK_VEHICLE_DRIVE_WANDER(d, mine, 20.0, 786468, false) else put(d, c.x, c.y, c.z + 0.2) end
    say("В бардачке чужие фотографии. Теперь твои.")
end)

once("Дружеский хлопок по спине", "Player", "От кого-то очень сильного. Он соскучился.", function()
    local k, fx, fy = speed(me()), facing(me())
    say("ЗДАРОВА!!!")
    shove(fx * (k + 22), fy * (k + 22), 4)
end)
