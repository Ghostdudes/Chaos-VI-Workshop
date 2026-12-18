
local IGUANAS = { "crr_iguana_green_m_00", "crr_iguana_green_m_01", "crr_iguana_green_m_02",
                  "crr_iguana_rareblue_m_00", "crr_iguana_rarered_m_00" }

local SIZE = 5
local iguana, nextLook, nextFollow, nextCatch = nil, 0, 0, 0

local function follow(me, d)
    TASK.TASK_FOLLOW_TO_OFFSET_OF_ENTITY(iguana, me, chaos.vec(2.5, -6, 0), d > 15 and 3.0 or 2.0, -1, 2.0, true, false, false, false, false)
end

chaos.effect{
    name = "Big Ass Iguana",
    category = "Animals",
    type = "long",
    desc = "A big ass iguana shows up and follows you around.",
    start = function()
        iguana, nextLook, nextFollow, nextCatch = nil, 0, 0, 0
        local left = {table.unpack(IGUANAS)}
        while #left > 0 and not iguana do
            local model = table.remove(left, math.random(#left))
            local me = chaos.player()
            local c = chaos.coords(me)
            local h = ENTITY.GET_ENTITY_HEADING(me) or 0
            local x, y = c.x + math.cos(h) * 5, c.y + math.sin(h) * 5  -- 5 m to your side
            local feet = c.z - 1
            local z = chaos.groundZ(chaos.vec(x, y, c.z + 3))
            if not z or z > feet + 0.7 or z < feet - 2 then z = feet end
            local g = chaos.spawnPed(model, chaos.vec(x, y, z + 0.5), h)
            if g and g:exists() then iguana = g end
        end
        if not iguana then chaos.log("A Big Ass Iguana: no iguana would load") return end
        follow(chaos.player(), 0)
    end,
    tick = function()
        if not iguana or not iguana:exists() then return end
        chaos.setScale(iguana, SIZE)
        PED.SET_PED_MOVE_RATE_OVERRIDE(iguana, 1.15)
        local now = chaos.now()
        if now >= nextLook then  
            nextLook = now + 0.5
            local me = chaos.player()
            local a, b = chaos.coords(me), chaos.coords(iguana)
            local d = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
            if d > 20 and now >= nextCatch then
                nextCatch = now + 1.5
                local m = chaos.mover()
                local h = ENTITY.GET_ENTITY_HEADING(m) or 0
                local x, y = a.x + math.sin(h) * 7, a.y - math.cos(h) * 7  
                local feet = a.z - 1
                local z = chaos.groundZ(chaos.vec(x, y, a.z + 3))
                if not z or z > feet + 0.7 or z < feet - 2 then z = feet end
                ENTITY.SET_ENTITY_COORDS_NO_OFFSET(iguana, chaos.vec(x, y, z + 0.5), false, false, false, -1.0)
                ENTITY.SET_ENTITY_HEADING(iguana, h)
                follow(me, 0)
            elseif d > 8 and now >= nextFollow then
                nextFollow = now + 2
                follow(me, d)
            end
        end
    end,
    stop = function()
        if iguana and iguana:exists() then chaos.clearScale(iguana) end
        iguana = nil
    end,
}
