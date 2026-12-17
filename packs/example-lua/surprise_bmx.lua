-- Spawning: chaos.spawnVehicle waits until the game has made it, then returns it (nil if it couldn't).
--    Spawned things are removed by Clean Up Chaos.
chaos.effect{
    name = "Surprise BMX",
    category = "Vehicles",
    type = "instant",
    desc = "A BMX appears in front of you.",
    startsOff = true,
    usable = function()                          -- only on foot
        return chaos.vehicle() == nil
    end,
    start = function()
        local bike = chaos.spawnVehicle("bmx")   -- a model name; 5 m in front of you by default
        if bike then
            chaos.notify("Enjoy the BMX")
        else
            chaos.notify("The BMX didn't show up")
        end
    end,
}
