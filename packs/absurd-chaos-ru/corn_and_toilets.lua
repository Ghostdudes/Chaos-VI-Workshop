-- Effects with real objects. The names are from ViceHook's list of the game's models (menu/spawnlist.h), but for the
-- single corn cob: that one is guessed after prop_am_produce_single_onion_01a and _potato_01a.
local made = {}   -- effect name -> its objects, oldest first
local runs = {}   -- effect name -> number of the run that may go on
local function clear(name)
    for _, o in ipairs(made[name] or {}) do
        if o:exists() then chaos.remove(o) end
    end
    made[name] = {}
end
local function drop(name, model, pos, most, vx, vy, vz)
    local o = chaos.spawnObject(model, pos)
    if not o then return nil end
    ENTITY.SET_ENTITY_DYNAMIC(o, true)
    PHYSICS.ACTIVATE_PHYSICS(o)
    if vx then chaos.push(o, vx, vy, vz) end
    local list = made[name]
    list[#list + 1] = o
    if #list > most then
        local old = table.remove(list, 1)
        if old:exists() then chaos.remove(old) end
    end
    return o
end
-- Runs step() again and again on the side while the effect lasts; what it made goes at the end.
local function timed(name, desc, step, wait)
    made[name], runs[name] = {}, 0
    chaos.effect{
        name = name, category = "World", type = "short", desc = desc,
        start = function()
            runs[name] = runs[name] + 1
            local mine = runs[name]
            local function on() return mine == runs[name] end
            chaos.run(function()
                while on() do
                    step(on)
                    chaos.wait(wait)
                end
                if runs[name] == mine + 1 and runs[name .. "/ended"] == runs[name] then clear(name) end
            end)
        end,
        tick = function() end,
        stop = function()
            runs[name] = runs[name] + 1
            runs[name .. "/ended"] = runs[name]
            clear(name)
        end,
    }
end
local function any(t) return t[math.random(#t)] end
local function above(r, h)
    local c = chaos.coords()
    return chaos.vec(c.x + math.random(-r * 10, r * 10) / 10, c.y + math.random(-r * 10, r * 10) / 10, c.z + h + math.random(0, 30) / 10)
end
local function rain(name, desc, models, r, wait, most)
    timed(name, desc, function() drop(name, any(models), above(r, 7), most or 30, 0, 0, -2) end, wait)
end

-- Corn ----------------------------------------------------------------------
local cob = "prop_am_produce_single_corn_01a"
local cobState = nil  -- nil: not tried, "trying", true, false. A wrong name takes the game 8 s, so crates fall meanwhile
local crates = {"prop_am_produce_crate_s_corn_01a", "prop_am_produce_crate_m_corn_01a"}
timed("Кукурузное безумие", "Вокруг тебя сыплется кукуруза.", function(on)
    local name = "Кукурузное безумие"
    if cobState == nil then
        cobState = "trying"
        chaos.run(function()
            local o = chaos.spawnObject(cob, above(3, 5))
            cobState = o ~= nil
            chaos.log("Corn: single cob " .. (o and "found" or "not in the game, crates only"))
            if o then chaos.remove(o) end
        end)
    end
    if cobState == true then
        for _ = 1, 3 do
            if on() then drop(name, cob, above(6, 3), 60, 0, 0, -1) end
        end
    else
        drop(name, any(crates), above(7, 5), 30, 0, 0, -1)
    end
end, 200)

local stalks = {"veg_crop_cornstalks_lrg_01", "veg_crop_cornstalks_med_01", "veg_crop_cornstalks_small_01"}
timed("Кукурузное поле", "Вокруг тебя вырастает кукуруза.", function()
    local name = "Кукурузное поле"
    local c, a, d = chaos.coords(), math.random() * 2 * math.pi, math.random(30, 160) / 10
    local pos = chaos.vec(c.x + math.cos(a) * d, c.y + math.sin(a) * d, c.z + 1)
    pos.z = chaos.groundZ(pos) or c.z - 1
    local o = chaos.spawnObject(any(stalks), pos)
    if not o then return end
    local list = made[name]
    list[#list + 1] = o
    if #list > 60 then
        local old = table.remove(list, 1)
        if old:exists() then chaos.remove(old) end
    end
end, 100)

-- Rains ---------------------------------------------------------------------
rain("Туалетный дождь", "С неба падают унитазы.", {"mint_toilet_01a", "mint_toilet_01b", "mint_public_toilet_01a"}, 12, 350)

