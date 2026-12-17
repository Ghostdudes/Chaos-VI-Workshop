-- Blowing you up: an explosion on top of you, and your vehicle too if you're in one.
chaos.effect{
    name = "Explosion",
    category = "Player",
    type = "instant",
    desc = "You explode.",
    startsOff = true,
    start = function()
        local car = chaos.vehicle()
        if car then
            VEHICLE.EXPLODE_VEHICLE(car, true, false, nil)
        end
        local p = chaos.coords()
        FIRE.ADD_EXPLOSION(chaos.vec(p.x, p.y, p.z), 0, 3.0, true, false, 1.0)
        FIRE.ADD_EXPLOSION(chaos.vec(p.x, p.y, p.z + 0.5), 0, 3.0, true, false, 1.0)
    end,
}
