local function cameraBehind()
    chaos.wait(50)
    -- SET_GAMEPLAY_CAM_RELATIVE_HEADING
    pcall(function() CAM["_0x19A22EB794602C16"](0.0, 1.0) end)
end

local function turnAround()
    local e = chaos.mover()
    if not e:exists() then return end
    local speed = ENTITY.GET_ENTITY_SPEED(e)
    local h = ENTITY.GET_ENTITY_HEADING(e) + math.pi
    if h > math.pi then h = h - 2 * math.pi end
    ENTITY.SET_ENTITY_HEADING(e, h)
    if chaos.vehicle() then
        if speed > 0.5 then VEHICLE.SET_VEHICLE_FORWARD_SPEED(e, speed, false) end
    else
        cameraBehind()
    end
end

chaos.effect{
    name = "U-Turn",
    category = "Player",
    type = "instant",
    desc = "You turn around. Your vehicle too, still going just as fast.",
    start = function() turnAround() end,
}

-- Shows as U-Turn and turns you round, then 2-4 s later turns you back the way you were going.
chaos.effect{
    name = "Fake U-Turn",
    category = "Player",
    type = "instant",
    desc = "Shows as U-Turn and turns you around, then a few seconds later turns you back.",
    start = function()
        chaos.showAs("U-Turn")  -- before any wait
        turnAround()
        chaos.wait(2000 + math.random(2000))
        turnAround()
        chaos.reveal("Fake U-Turn")
    end,
}
