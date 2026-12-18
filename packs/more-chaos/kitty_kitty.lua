local CATS = { "crm_cat_feral_m_00", "crm_cat_shorthairamerican_m_00" }
local COUNT = 20
local GOLDEN = 2.3999632
local cats, gen = {}, 0

local function ground(c, x, y)
    local feet = c.z - 1
    local z = chaos.groundZ(chaos.vec(x, y, c.z + 3))
    if not z or z > feet + 0.7 or z < feet - 2 then z = feet end
    return z
end

local function follow(cat, me, off, d)
    TASK.TASK_FOLLOW_TO_OFFSET_OF_ENTITY(cat, me, off, d > 12 and 3.0 or 2.0, -1, 1.0, true, false, false, false, false)
end

chaos.effect{
    name = "Kitty Kitty",
    category = "Animals",
    type = "long",
    desc = "You know that crazy old lady from The Simpsons? Thats you now.",
    start = function()
        gen = gen + 1
        local mine = gen
        cats = {}
        local turn = math.random() * 2 * math.pi
        for k = 1, COUNT do
            if gen ~= mine then return end  
            local c = chaos.coords()
            local r = 1.5 + 4.5 * math.sqrt((k - 0.5) / COUNT)
            local ang = turn + k * GOLDEN
            local x, y = c.x + math.cos(ang) * r, c.y + math.sin(ang) * r
            local cat = chaos.spawnPed(CATS[math.random(#CATS)], chaos.vec(x, y, ground(c, x, y) + 0.3), (math.random() * 2 - 1) * math.pi)
            if cat and cat:exists() then
                if gen ~= mine then  
                    if chaos.remove then chaos.remove(cat) end
                    return
                end
               
                local a = math.pi + (math.random() * 2 - 1) * 2.2
                local rr = 1.2 + math.random() * 2.8
                local off = chaos.vec(math.sin(a) * rr, math.cos(a) * rr, 0)
                cats[#cats + 1] = {p = cat, off = off}
                follow(cat, chaos.player(), off, 0)
            end
        end
        chaos.log("Kitty Kitty: " .. #cats .. " of " .. COUNT .. " cats")
        chaos.run(function()
            while gen == mine do
                chaos.wait(2000)
                if gen ~= mine then return end
                local me = chaos.player()
                local at = chaos.coords(me)
                local h = ENTITY.GET_ENTITY_HEADING(chaos.mover()) or 0
                local fx, fy = -math.sin(h), math.cos(h)  
                for k, s in ipairs(cats) do
                    if k % 5 == 0 then chaos.wait(50) end  -- spread over a few frames
                    if gen ~= mine then return end
                    if s.p:exists() and not PED.IS_PED_DEAD_OR_DYING(s.p, true) then
                        local p = chaos.coords(s.p)
                        local dx, dy = p.x - at.x, p.y - at.y
                        local d = math.sqrt(dx * dx + dy * dy)
                        if d > 25 then
   
                            local x = at.x + s.off.x * fy + s.off.y * fx
                            local y = at.y - s.off.x * fx + s.off.y * fy
                            ENTITY.SET_ENTITY_COORDS_NO_OFFSET(s.p, chaos.vec(x, y, ground(at, x, y) + 0.3), false, false, false, -1.0)
                            follow(s.p, me, s.off, 0)
                        elseif d > 4 then
                            follow(s.p, me, s.off, d)
                        end
                    end
                end
            end
        end)
    end,
    stop = function()
        gen = gen + 1
        local n = 0
        for _, s in ipairs(cats) do
            if s.p:exists() then
                if chaos.remove then chaos.remove(s.p) else TASK.CLEAR_PED_TASKS(s.p, false, false) end
                n = n + 1
            end
        end
        cats = {}
        chaos.log("Kitty Kitty: " .. n .. (chaos.remove and " cats gone" or " cats let go (Chaos VI older than 0.14.9: no chaos.remove)"))
    end,
}
