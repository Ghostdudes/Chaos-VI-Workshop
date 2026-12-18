
local RADIUS, MAX = 100, 200
local V0, G = 5.0, 9.8  
local EVERY, JITTER = 1.2, 0.2
local props, nextScan, lastHop, stats, nextLog, arcs = {}, 0, {}, {}, 0, {}

local function count(k) stats[k] = (stats[k] or 0) + 1 end

local function place(o, at, dz)
    ENTITY.SET_ENTITY_COORDS_NO_OFFSET(o, chaos.vec(at.x, at.y, at.z + dz), false, false, false, -1.0)
end

local function land(a)
    if a.o:exists() then place(a.o, a.base, 0) end
end

local function hopByPosition(key, p, now)
    arcs[key] = {o = p.o, base = p.base, t0 = now}
    count("hopped by position")
end


local function hop(key, p, now)
    local o = p.o
    if not o:exists() then count("gone") return end
    if ENTITY.IS_ENTITY_ATTACHED(o) then count("attached") return end
    if not ENTITY.IS_ENTITY_VISIBLE(o) then
        if ENTITY.IS_ENTITY_A_MISSION_ENTITY(o) then count("hidden, ours") return end
        count("hidden")
    end
    if ENTITY.GET_ENTITY_SPEED(o) > 0.5 then count("moving") return end
    if p.base then
        local at = chaos.coords(o)
        local dx, dy, dz = at.x - p.base.x, at.y - p.base.y, at.z - p.base.z
        if dx * dx + dy * dy + dz * dz <= 0.09 then return hopByPosition(key, p, now) end
        p.base = nil  
        count("knocked loose")
    elseif ENTITY.IS_ENTITY_STATIC(o) then
        count("static")
        p.base = chaos.coords(o)
        return hopByPosition(key, p, now)
    end
    local at = chaos.coords(o)
    ENTITY.FREEZE_ENTITY_POSITION(o, false)
    ENTITY.SET_ENTITY_DYNAMIC(o, true)
    PHYSICS.ACTIVATE_PHYSICS(o)
    ENTITY.SET_ENTITY_ANGULAR_VELOCITY(o, chaos.vec(0, 0, 0))
    ENTITY.SET_ENTITY_VELOCITY(o, chaos.vec(0, 0, 6))
    lastHop[key] = {p = p, at = at}
end

chaos.effect{
    name = "Jumpy Props",
    category = "Props",
    type = "short",
    desc = "Nearby props jump in place.",
    start = function() props, nextScan, lastHop, stats, nextLog, arcs = {}, 0, {}, {}, 0, {} end,
    tick = function()
        local now = chaos.now()
    
        for key, a in pairs(arcs) do
            local t = now - a.t0
            if not a.o:exists() then
                arcs[key] = nil
            elseif t >= 2 * V0 / G then
                land(a)
                arcs[key] = nil
            else
                place(a.o, a.base, V0 * t - 0.5 * G * t * t)
            end
        end
        
        for _, h in pairs(lastHop) do
            if h.p.o:exists() and ENTITY.GET_ENTITY_SPEED(h.p.o) > 1 then
                count("moved")
            else
                count("still")
                if h.p.o:exists() then h.p.base = h.at end
            end
        end
        lastHop = {}
        if now >= nextLog then
            nextLog = now + 5
            local parts = {}
            for k, v in pairs(stats) do parts[#parts + 1] = k .. " " .. v end
            table.sort(parts)
            if #parts > 0 then chaos.log("Jumpy Props: " .. table.concat(parts, ", ")) end
            stats = {}
        end
       
        if now >= nextScan then
            nextScan = now + 1
            local seen = {}
            for _, o in ipairs(chaos.objects(RADIUS, MAX)) do
                local key = tostring(o)
                seen[key] = true
                if not props[key] then props[key] = {o = o, due = now + math.random() * EVERY} end
            end
            local n = 0
            for key in pairs(props) do
                if not seen[key] and not arcs[key] then props[key] = nil else n = n + 1 end
            end
            stats["tracking"] = n
        end
       
        for key, p in pairs(props) do
            if now >= p.due and not arcs[key] then
                p.due = now + EVERY + (math.random() * 2 - 1) * JITTER
                hop(key, p, now)
            end
        end
    end,
    stop = function()
        for _, a in pairs(arcs) do land(a) end
        props, arcs, lastHop = {}, {}, {}
    end,
}
