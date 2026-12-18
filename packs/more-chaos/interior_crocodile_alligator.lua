
local GATORS = {
    "crr_alligator_american_m_00", "crr_alligator_american_m_01", "crr_alligator_american_m_02",
    "crr_alligator_legendary_m_00", "crr_alligator_twohead_m_00", "crr_caiman_spectacled_m_00",
    "crr_crocodile_american_m_00", "crr_crocodile_american_m_01", "crr_crocodile_american_m_02",
    "crr_crocodile_legendary_m_00", "crr_crocodile_mutated_m_00",
}
local COUNT, RADIUS = 8, 1.5

chaos.effect{
    name = "Interior Crocodile Alligator",
    category = "Animals",
    type = "instant",
    desc = "A group of hungry swamp friends for you.",
    start = function()
        local turn, made = math.random() * 2 * math.pi, 0
        for k = 1, COUNT do
            local c = chaos.coords()
            local ang = turn + k * 2 * math.pi / COUNT
            local x, y = c.x + math.cos(ang) * RADIUS, c.y + math.sin(ang) * RADIUS
            local feet = c.z - 1
            local z = chaos.groundZ(chaos.vec(x, y, c.z + 3))
            if not z or z > feet + 0.7 or z < feet - 2 then z = feet end
            local g = chaos.spawnPed(GATORS[math.random(#GATORS)], chaos.vec(x, y, z + 0.5), math.atan(-(c.x - x), c.y - y))
            if g and g:exists() then
                made = made + 1
                TASK.TASK_COMBAT_ANIMAL_CHARGE_PED(g, chaos.player(), 0, true)
            end
        end
        chaos.log("Interior Crocodile Alligator: " .. made .. " of " .. COUNT .. " gators")
    end,
}
