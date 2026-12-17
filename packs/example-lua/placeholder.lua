-- A template to copy. "short" uses the menu's Short Effect Time.
chaos.effect{
    name = "Placeholder",
    category = "Example",          -- a new category gets its own header in the menu
    type = "short",                -- "instant", "short", "long" or "meta"
    desc = "Does nothing; copy it to start a new effect.",
    startsOff = true,              -- leave this out (or false) to have it on from the start
    start = function()
        chaos.log("Placeholder started")   -- goes to ViceHook.log
    end,
    tick = function(dt)
        -- runs every frame while the effect lasts; dt is the seconds since the last frame
    end,
    stop = function()
        chaos.log("Placeholder stopped")
    end,
}
