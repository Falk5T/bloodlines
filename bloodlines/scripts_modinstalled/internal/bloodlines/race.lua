-- Bloodlines: races in the object testing arena (section 22)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 22. Races (arena only)
--
-- The runners really run: the mod lays the way from point to point into the
-- path of the animal and orders its fastest gait; the game does the rest, so
-- attributes, size and exhaustion decide (measured 2026-12-23, see research/).
-- While a race lasts the mod
--   * takes back every attack: animals of one species fight when they meet,
--     also in the same team,
--   * lets runners pass through each other, so nobody is held up,
--   * switches the species' tag MEANDERER off: with it horses only stroll.
-- All of it is undone when the race ends or its window closes.

local GOAL = df.unit_path_goal and df.unit_path_goal.WildernessRoamer
local CHUNK = 60            -- tiles laid into the path of a runner at once
local MAX_RUNNERS = 8
local GIVE_UP = 3000        -- ticks without a step
local SEARCH_LIMIT = 40000  -- tiles looked at before a way counts as blocked
local COUNTDOWN_MS = 3000
local MAX_LAPS = 99
local RATES = {10, 20, 50, 100, 1000}     -- ticks per second

-- until the map is unloaded: the course, who runs, the best times on it
-- (round: from the last point back to the first, laps times)
race_course = race_course or {points = {}, round = false, laps = 3, sprint = true, rate = 20}
race_picked = race_picked or {}
race_best = race_best or {}
race_now = race_now or nil

function race_forget()
    race_course.points, race_picked, race_best, race_now = {}, {}, {}, nil
end

-- How often the course is run round; 0: once from the first to the last point
function race_rounds() return race_course.round and race_course.laps or 0 end

local function same(a, b) return a.x == b.x and a.y == b.y and a.z == b.z end
local function tile(x, y, z) return {x = x, y = y, z = z} end

-------------------------------------------------------------------------------
-- The way. Tiles are {x, y, z}; can(a, b) says whether a step is possible.

-- The straight way without the first tile, or nil if something is in between
function race_line(a, b, can)
    if a.z ~= b.z then return nil end
    local dx, dy = b.x - a.x, b.y - a.y
    local n, way, last = math.max(math.abs(dx), math.abs(dy)), {}, a
    for i = 1, n do
        local p = tile(a.x + (2 * dx * i + n) // (2 * n), a.y + (2 * dy * i + n) // (2 * n), a.z)
        if not can(last, p) then return nil end
        way[i], last = p, p
    end
    return way
end

-- The shortest way around obstacles (A*, a diagonal step costs 1.4)
function race_search(a, b, can)
    local function id(p) return (p.z * 1024 + p.y) * 1024 + p.x end
    local function guess(p)
        local dx, dy = math.abs(p.x - b.x), math.abs(p.y - b.y)
        return 10 * math.max(dx, dy) + 4 * math.min(dx, dy)
    end
    local heap, cost, from, done, looked = {}, {[id(a)] = 0}, {}, {}, 0
    local function push(f, p)
        local i = #heap + 1
        while i > 1 and heap[i // 2][1] > f do heap[i] = heap[i // 2] i = i // 2 end
        heap[i] = {f, p}
    end
    local function pop()
        local top, last = heap[1], table.remove(heap)
        if #heap > 0 then
            local i = 1
            while 2 * i <= #heap do
                local c = 2 * i
                if c < #heap and heap[c + 1][1] < heap[c][1] then c = c + 1 end
                if heap[c][1] >= last[1] then break end
                heap[i] = heap[c]
                i = c
            end
            heap[i] = last
        end
        return top[2]
    end
    push(guess(a), a)
    while #heap > 0 and looked < SEARCH_LIMIT do
        local p = pop()
        local k = id(p)
        if same(p, b) then
            local way = {}
            while not same(p, a) do table.insert(way, 1, p) p = from[id(p)] end
            return way
        end
        if not done[k] then
            done[k], looked = true, looked + 1
            for dz = -1, 1 do for dy = -1, 1 do for dx = -1, 1 do
                local q = tile(p.x + dx, p.y + dy, p.z + dz)
                local kq = id(q)
                if (dx ~= 0 or dy ~= 0) and q.x >= 0 and q.y >= 0 and q.z >= 0 and not done[kq] and can(p, q) then
                    local c = cost[k] + (dx ~= 0 and dy ~= 0 and 14 or 10)
                    if not cost[kq] or c < cost[kq] then
                        cost[kq], from[kq] = c, p
                        push(c + guess(q), q)
                    end
                end
            end end end
        end
    end
end

function race_way(a, b, can) return race_line(a, b, can) or race_search(a, b, can) end

-- Read from the tiles: the game's own walking areas are empty as long as a new
-- arena has not run for a tick
local function shape_at(p)
    local tt = dfhack.maps.getTileType(p.x, p.y, p.z)
    return tt and df.tiletype.attrs[tt].shape
end

local function walkable(p)
    local shape = shape_at(p)
    if not shape or not df.tiletype_shape.attrs[shape].walkable then return false end
    local flags, occupancy = dfhack.maps.getTileFlags(p.x, p.y, p.z)
    if flags.flow_size > 0 and flags.liquid_type then return false end   -- magma, however shallow
    return flags.flow_size < 4 and occupancy.building <= df.tile_building_occ.Passable
end

local function can_step(a, b)
    if not walkable(b) then return false end
    if a.z == b.z then return true end
    local low, high = a, b
    if a.z > b.z then low, high = b, a end
    return shape_at(low) == df.tiletype_shape.RAMP and shape_at(tile(low.x, low.y, high.z)) == df.tiletype_shape.RAMP_TOP
end

-- Every runner has a lane: all points of the course moved by the same steps,
-- so the ways are equally long. One step right and two down keeps lanes apart
-- on straights and on diagonals. Lanes 1, 2, 3...: 0, 1, -1, 2, -2... steps
function race_lane(p, lane)
    local k = lane % 2 == 0 and lane // 2 or -(lane // 2)
    return tile(p.x + k, p.y + 2 * k, p.z)
end

-- The points in the order they are reached: {point =, lap =}
function race_stops(count, laps)
    local stops = {}
    for lap = 1, math.max(1, laps) do
        for i = 2, count do table.insert(stops, {point = i, lap = lap}) end
        if laps > 0 then table.insert(stops, {point = 1, lap = lap}) end
    end
    return stops
end

-- Way through these points: {start =, route = tiles, cost =, marks = {{at =
-- index in the route, point =, lap =}}}, or nil and the point out of reach
local function plan_way(own, laps, can)
    local route, marks, legs, at, cost = {}, {}, {}, 1, 0
    for _, stop in ipairs(race_stops(#own, laps)) do
        local k = at * 100 + stop.point
        legs[k] = legs[k] or race_way(own[at], own[stop.point], can)
        if not legs[k] then return nil, stop.point end
        for _, p in ipairs(legs[k]) do
            local last = route[#route] or own[1]
            cost = cost + (p.x ~= last.x and p.y ~= last.y and 14 or 10)
            route[#route + 1] = p
        end
        table.insert(marks, {at = #route, point = stop.point, lap = stop.lap})
        at = stop.point
    end
    return {start = own[1], route = route, marks = marks, cost = cost}
end

-- The same course for everybody. A lane that a wall blocks or makes longer is
-- not used: its runner takes lane 1, runners pass through each other anyway.
function race_plan(points, laps, lane, can, free)
    if lane > 1 then
        local own, open = {}, true
        for i, p in ipairs(points) do
            own[i] = race_lane(p, lane)
            open = open and free(own[i])
        end
        local plan = open and plan_way(own, laps, can)
        local first, point = plan_way(points, laps, can)
        if not first then return nil, point end
        return plan and plan.cost == first.cost and plan or first
    end
    return plan_way(points, laps, can)
end

-------------------------------------------------------------------------------
-- The race

-- Where the runner is on its way; leads it back if it left the way
function race_follow(r, pos, can)
    if same(pos, r.route[r.at] or r.start) then return end
    for i = r.at + 1, math.min(r.at + 8, #r.route) do
        if same(pos, r.route[i]) then r.at = i return end
    end
    for i = r.at - 1, math.max(1, r.at - 4), -1 do
        if same(pos, r.route[i]) then r.at = i return end
    end
    -- off the way: to the tile after the nearest one, so nobody gains or loses
    -- much, and past no point
    local mark, near, target = r.marks[r.next_mark], math.huge, #r.route
    for i = math.max(1, r.at - 4), math.min(r.at + 12, mark and mark.at or #r.route) do
        local p = r.route[i]
        local d = math.max(math.abs(p.x - pos.x), math.abs(p.y - pos.y), math.abs(p.z - pos.z))
        if d < near then near, target = d, i + 1 end
    end
    target = math.min(target, mark and mark.at or #r.route)
    local way = r.route[target] and race_way(tile(pos.x, pos.y, pos.z), r.route[target], can)
    if not way then return end
    local route = {}
    for _, p in ipairs(way) do route[#route + 1] = p end
    for i = target + 1, #r.route do route[#route + 1] = r.route[i] end
    for i = r.next_mark, #r.marks do r.marks[i].at = r.marks[i].at + #way - target end
    r.walked, r.start, r.route, r.at = r.walked + r.at, tile(pos.x, pos.y, pos.z), route, 0
end

-- Times for the points the runner has passed; true when it is through
function race_time(r, t)
    while r.marks[r.next_mark] and r.at >= r.marks[r.next_mark].at do
        r.splits[r.next_mark] = t
        r.next_mark = r.next_mark + 1
    end
    return r.next_mark > #r.marks
end

-- How far a sprint carries. Below 2000 exhaustion nothing happens, then the game
-- takes the next slower gait, at 4000 the animal falls down (measured
-- 2026-12-23/24 in the flat arena, 11 species, Endurance 100 to 2000; the
-- result is right to about 15 %; Willpower does not matter). An animal rests
-- while it runs, faster with Endurance. Mammals (energy 5 in the raws) spend
-- the same every tick, birds, reptiles and others (50) the same every tile.
local EXHAUSTED = 2000
local TICK_COST, TILE_COST = 4.1 / 5, 45.5 / 50   -- per unit of energy
local GAIT_TICKS = 87                             -- a gait of 87 needs a tick for a tile
local BENDS = 0.8                                 -- warn earlier: corners cost speed (a dog: 483 tiles instead of 584)

-- Tiles until it gets slow and until it falls down; math.huge: never
function race_reach(endurance, energy, speed, next_speed)
    local rest = math.max(0, 0.0024 * endurance - 0.3)
    local function tiles(gait)
        local ticks = gait / GAIT_TICKS
        local cost = energy < 20 and TICK_COST * energy or TILE_COST * energy / ticks
        return cost > rest and EXHAUSTED / (cost - rest) / ticks or math.huge
    end
    local slow = tiles(speed)
    return slow, slow + tiles(next_speed)
end

-- 'falls' or 'slow' if the way is too long for a sprint of the animal
local function too_far(u, way)
    if not race_course.sprint then return nil end
    local body = df.creature_raw.find(u.race).caste[u.caste].body_info
    local gaits, i = body.gait_info[0], body.fastest_gait_index[0]
    if i < 0 or i >= #gaits then return nil end
    local slow, falls = race_reach(u.body.physical_attrs.ENDURANCE.value, gaits[i].energy_use, gaits[i].full_speed,
        gaits[math.min(i + 1, #gaits - 1)].full_speed)
    return way > falls and 'falls' or way > BENDS * slow and 'slow' or nil
end

-- Tiles left, for the order of those still running
local function tiles_left(r) return #r.route - r.at end

-- First who is through, by time; then by the way that is left; at the end who
-- gave up or died
function race_order(runners)
    local list = {}
    for i, r in ipairs(runners) do list[i] = r end
    local function rank(r) return r.out and 3 or r.time and 1 or 2 end
    table.sort(list, function(a, b)
        if rank(a) ~= rank(b) then return rank(a) < rank(b) end
        if a.time and b.time and a.time ~= b.time then return a.time < b.time end
        if not a.time and tiles_left(a) ~= tiles_left(b) then return tiles_left(a) < tiles_left(b) end
        return a.lane < b.lane
    end)
    return list
end

-- Equal times share a place
function race_place(order, i)
    while i > 1 and order[i].time and order[i - 1].time == order[i].time do i = i - 1 end
    return i
end

local function drop_actions(u, all)
    for i = #u.actions - 1, 0, -1 do
        local action = u.actions[i]
        if all or action.type == df.unit_action_type.Attack then
            u.actions:erase(i)
            action:delete()
        end
    end
end

local function clear_path(u)
    u.path.goal = -1
    for _, c in ipairs({'x', 'y', 'z'}) do u.path.path[c]:resize(0) end
end

-- How far to lay the path. The game stops an animal that stands on the last
-- tile of its path, so that tile must not be passed before (laps).
function race_chunk(r)
    local seen, last = {}, r.at + 1
    for i = r.at, math.min(r.at + CHUNK, #r.route) do
        local p = r.route[i] or r.start
        local k = ('%d,%d,%d'):format(p.x, p.y, p.z)
        if not seen[k] and i > r.at then last = i end
        seen[k] = true
    end
    return last
end

local function lay_path(u, r)
    local path, last = u.path.path, race_chunk(r)
    clear_path(u)
    for i = r.at + 1, last do
        local p = r.route[i]
        path.x:insert('#', p.x) path.y:insert('#', p.y) path.z:insert('#', p.z)
    end
    local dest = r.route[last]
    u.path.dest.x, u.path.dest.y, u.path.dest.z = dest.x, dest.y, dest.z
    u.path.goal = GOAL
end

-- Marks the tile of a runner as free, so the others can pass
local function open_tile(pos)
    local block = dfhack.maps.getTileBlock(pos.x, pos.y, pos.z)
    if block then block.occupancy[pos.x % 16][pos.y % 16].unit = false end
end

local function put(u, p) dfhack.units.teleport(u, xyz2pos(p.x, p.y, p.z)) end

-- Every living animal that could disturb the race
local function arena_animals()
    local list = {}
    for _, u in ipairs(df.global.world.units.active) do
        if dfhack.units.isActive(u) and not dfhack.units.isDead(u) then table.insert(list, u) end
    end
    return list
end

function race_animals()
    local list = {}
    for _, u in ipairs(arena_animals()) do if is_tracked(u) then table.insert(list, u) end end
    return list
end

-- "Dog 1" as the arena names them, or a name of its own; else the species
local function runner_name(u)
    local name = dfhack.units.getVisibleName(u)
    name = name and dfhack.translation.translateName(name) or ''
    return ('%s #%d'):format(name ~= '' and name or dfhack.units.getReadableName(u), u.id)
end

local function race_message(key_, ...) return {text = T(key_, ...), bad = true} end

-- Puts the runners at the start; false and a message if that is not possible
function race_prepare(ids)
    if #race_course.points < 2 then return false, race_message('race_need_points') end
    local runners = {}
    for _, id in ipairs(ids) do
        local u = df.unit.find(id)
        if u and not dfhack.units.isDead(u) and dfhack.units.isActive(u) then
            local r, point = race_plan(race_course.points, race_rounds(), #runners + 1, can_step, walkable)
            if not r then return false, race_message('race_no_way', point) end
            r.id, r.lane, r.at, r.next_mark, r.splits, r.walked = id, #runners + 1, 0, 1, {}, 0
            r.name = runner_name(u)
            r.home = tile(u.pos.x, u.pos.y, u.pos.z)
            r.gait = {on = u.status.unit_command_flag.HAVE_COMMAND_GAIT, index = u.status.command_gait_index[0]}
            table.insert(runners, r)
        end
    end
    if #runners == 0 then return false, race_message('race_need_runners') end
    local race = {runners = runners, phase = 'count', t = -1, go_at = dfhack.getTickCount() + COUNTDOWN_MS, strollers = {},
        fps = df.global.enabler.fps, laps = race_rounds(), points = #race_course.points}
    df.global.pause_state = true
    for _, r in ipairs(runners) do
        local u = df.unit.find(r.id)
        local caste = df.creature_raw.find(u.race).caste[u.caste]
        drop_actions(u, true)
        clear_path(u)
        put(u, r.start)
        u.counters2.exhaustion, u.job.gait_buildup = 0, 0   -- everybody starts rested
        u.counters.winded, u.counters.stunned = 0, 0
        u.flags1.on_ground = false
        u.status.unit_command_flag.HAVE_COMMAND_GAIT = true
        u.status.command_gait_index[0] = race_course.sprint and caste.body_info.fastest_gait_index[0]
            or caste.body_info.default_gait_index[0]
        if caste.flags.MEANDERER then
            caste.flags.MEANDERER = false
            table.insert(race.strollers, {u.race, u.caste})
        end
    end
    race_now = race
    return true
end

local function race_tick(race)
    if race_now ~= race or race.phase ~= 'run' then return end
    local t = df.global.world.frame_counter - race.t0
    for _, u in ipairs(race.field) do
        if #u.actions > 0 then drop_actions(u) end
    end
    local open = false
    for _, r in ipairs(race.runners) do
        local u = df.unit.find(r.id)
        if not u or dfhack.units.isDead(u) or not dfhack.units.isActive(u) then
            r.out = r.out or (not r.time and 'dead' or nil)
        elseif r.time or r.out then
            drop_actions(u, true)
            clear_path(u)
            if not same(u.pos, r.stand) then put(u, r.stand) end
            open_tile(u.pos)
        else
            local before = r.at
            race_follow(r, u.pos, can_step)
            if r.at ~= before then r.moved = t end
            r.down = u.flags1.on_ground or u.counters.unconscious > 0
            if race_time(r, t) then
                r.time, r.tiles = t, r.walked + r.at
            elseif t - (r.moved or 0) > GIVE_UP then
                r.out = 'gave_up'
            else
                open = true
                if u.path.goal ~= GOAL or #u.path.path.x == 0 then lay_path(u, r) end
            end
            if r.time or r.out then r.stand = tile(u.pos.x, u.pos.y, u.pos.z) end
            open_tile(u.pos)
        end
    end
    race.t = t
    if open then dfhack.timeout(1, 'ticks', function() race_step(race) end)
    else race_end(race) end
end

-- An error must not leave the arena in the middle of a race
function race_step(race)
    local ok, err = pcall(race_tick, race)
    if ok then return end
    dfhack.printerr('bloodlines: race stopped: ' .. tostring(err))
    race_end(race)
end

function race_go(race)
    race.phase, race.t0, race.t, race.field = 'run', df.global.world.frame_counter, 0, arena_animals()
    df.global.enabler.fps = race_course.rate
    for _, r in ipairs(race.runners) do
        local u = df.unit.find(r.id)
        lay_path(u, r)
        open_tile(u.pos)
    end
    df.global.pause_state = false
    dfhack.timeout(1, 'ticks', function() race_step(race) end)
end

-- The course as text: best times only count on the same one
function race_signature()
    local parts = {race_rounds(), tostring(race_course.sprint)}
    for _, p in ipairs(race_course.points) do table.insert(parts, ('%d,%d,%d'):format(p.x, p.y, p.z)) end
    return table.concat(parts, ' ')
end

-- Everything back as it was; the animals return to where they stood. The game
-- is paused: animals of one species would fight again at once.
function race_end(race)
    if race.phase == 'done' then return end
    local finished = race.phase == 'run'
    race.phase = 'done'
    if not dfhack.isMapLoaded() or not in_arena() then race_now = nil return end
    df.global.pause_state = true
    df.global.enabler.fps = race.fps
    for _, s in ipairs(race.strollers) do df.creature_raw.find(s[1]).caste[s[2]].flags.MEANDERER = true end
    local best = race_signature()
    race_best[best] = race_best[best] or {}
    for _, r in ipairs(race.runners) do
        local u = df.unit.find(r.id)
        if not r.time and not r.out then r.out = 'stopped' end
        if u and not dfhack.units.isDead(u) and dfhack.units.isActive(u) then
            drop_actions(u, true)
            clear_path(u)
            u.status.unit_command_flag.HAVE_COMMAND_GAIT = r.gait.on
            u.status.command_gait_index[0] = r.gait.index
            put(u, r.home)
        end
        if finished and r.time then
            r.record = r.time < (race_best[best][r.id] or math.huge)
            race_best[best][r.id] = math.min(r.time, race_best[best][r.id] or math.huge)
        end
        r.best = race_best[best][r.id]
    end
    race.order = race_order(race.runners)
end

-------------------------------------------------------------------------------
-- The course

function race_add_point(pos)
    local p = tile(pos.x, pos.y, pos.z)
    local last = race_course.points[#race_course.points]
    if not walkable(p) or (last and same(p, last)) then return false end
    table.insert(race_course.points, p)
    return true
end

-- The longest free straight in the middle of the view, for a race without
-- laying a course first
function race_straight(rows, x1, x2, z, free)
    local best, from, to = 0, nil, nil
    for _, y in ipairs(rows) do
        local start = nil
        for x = x1, x2 + 1 do
            local ok = x <= x2 and free(tile(x, y, z))
            if ok and not start then start = x end
            if not ok and start then
                if x - start > best then best, from, to = x - start, tile(start, y, z), tile(x - 1, y, z) end
                start = nil
            end
        end
    end
    if best >= 10 then return {from, to} end
end

-- The largest round course in the area, an octagon: long straights and cut
-- corners. Every lane must be free, without a detour.
function race_loop(x1, y1, x2, y2, z, lanes, free)
    local known = {}
    local function open(p)
        local k = p.y * 1024 + p.x
        if known[k] == nil then known[k] = free(p) end
        return known[k]
    end
    local function can(_, b) return open(b) end
    local function fits(points)
        for lane = 1, lanes do
            local last = race_lane(points[#points], lane)
            if not open(last) then return false end
            for _, p in ipairs(points) do
                local q = race_lane(p, lane)
                if not race_line(last, q, can) then return false end
                last = q
            end
        end
        return true
    end
    -- the largest first, in steps of two tiles, the middle of the area first
    local sizes = {}
    for w = x2 - x1, 8, -2 do for h = y2 - y1, 8, -2 do table.insert(sizes, {w, h}) end end
    table.sort(sizes, function(a, b)
        if a[1] + a[2] ~= b[1] + b[2] then return a[1] + a[2] > b[1] + b[2] end
        return math.min(a[1], a[2]) > math.min(b[1], b[2])
    end)
    local function places(from, room)
        local list = {}
        for d = 0, room do if d % 2 == room % 2 then
            table.insert(list, from + (room + d) // 2)
            if d > 0 then table.insert(list, from + (room - d) // 2) end
        end end
        return list
    end
    for _, size in ipairs(sizes) do
        local w, h = size[1], size[2]
        local c = math.max(2, math.min(w, h) // 4)
        for _, t in ipairs(places(y1, y2 - y1 - h)) do for _, l in ipairs(places(x1, x2 - x1 - w)) do
            local right, b = l + w, t + h
            local points = {tile(l + c, b, z), tile(right - c, b, z), tile(right, b - c, z), tile(right, t + c, z),
                tile(right - c, t, z), tile(l + c, t, z), tile(l, t + c, z), tile(l, b - c, z)}
            if fits(points) then return points end
        end end
    end
end

-- The part of the map in view, without its edge: x1, y1, x2, y2
local function area_in_view()
    local dims, mx, my = dfhack.gui.getDwarfmodeViewDims(), dfhack.maps.getTileSize()
    return math.max(1, df.global.window_x + 1), math.max(1, df.global.window_y + 1),
        math.min(mx - 2, df.global.window_x + dims.map_x2 - dims.map_x1 - 1),
        math.min(my - 2, df.global.window_y + dims.map_y2 - dims.map_y1 - 1)
end

-- Up to 80 tiles wide and high: a round course may be larger than the view
local function loop_around_view()
    local x1, y1, x2, y2 = area_in_view()
    local mx, my = dfhack.maps.getTileSize()
    local x, y = (x1 + x2) // 2, (y1 + y2) // 2
    x1, x2, y1, y2 = math.max(1, math.min(x1, x - 40)), math.min(mx - 2, math.max(x2, x + 40)), math.max(1, math.min(y1, y - 40)), math.min(my - 2, math.max(y2, y + 40))
    local lanes = math.max(2, #race_picked)
    return race_loop(x1, y1, x2, y2, df.global.window_z, lanes, walkable)
        or race_loop(x1, y1, x2, y2, df.global.window_z, 1, walkable)
end

local function straight_in_view()
    local x1, y1, x2, y2 = area_in_view()
    local mx = dfhack.maps.getTileSize()
    local rows, middle = {}, (y1 + y2) // 2
    for d = 0, math.max(0, (y2 - y1) // 2) do
        table.insert(rows, middle + d)
        if d > 0 then table.insert(rows, middle - d) end
    end
    -- with room for every lane if there is such a place
    local function with_lanes(p)
        for lane = 1, math.max(2, #race_picked) do
            if not walkable(tile(p.x, race_lane(p, lane).y, p.z)) then return false end
        end
        return true
    end
    local side = math.max(1, #race_picked // 2)
    return race_straight(rows, math.max(x1, side), math.min(x2, mx - 1 - side), df.global.window_z, with_lanes)
        or race_straight(rows, x1, x2, df.global.window_z, walkable)
end

-- The way in the middle, for the map: {[z] = {[y] = {[x] = true}}}, its length
-- in tiles and the first point that cannot be reached
local function course_tiles()
    local on, n, lost = {}, 0, nil
    local plan, point = race_plan(race_course.points, math.min(race_rounds(), 1), 1, can_step, walkable)
    if plan then
        n = #plan.route
        for _, p in ipairs(plan.route) do
            on[p.z] = on[p.z] or {}
            on[p.z][p.y] = on[p.z][p.y] or {}
            on[p.z][p.y][p.x] = true
        end
    else
        lost = point
    end
    return on, n, lost
end

-------------------------------------------------------------------------------
-- The window

RaceWindow = defclass(RaceWindow, widgets.Window)

local NAME_W = 30
local TABLE_W = 74

function RaceWindow:init()
    self.placing = false
    -- camera: 'leader', 'chosen' (self.chosen, the id of a runner) or 'off'
    self.camera, self.chosen = 'leader', nil
    local function button(row, x, key_, label, fn, visible)
        return widgets.HotkeyLabel{frame = {b = row, l = x, w = 3 + #label + (key_ == 'SELECT' and 4 or 0), h = 1},
            key = key_, label = label, on_activate = fn, visible = visible}
    end
    local function cycle(row, x, key_, label, options, initial, fn)
        local w = 0
        for _, o in ipairs(options) do w = math.max(w, #o.label) o.pen = COLOR_YELLOW end
        return widgets.CycleHotkeyLabel{view_id = key_, frame = {b = row, l = x, w = 4 + #label + w, h = 1}, key = key_, label = label,
            options = options, initial_option = initial, on_change = fn}
    end
    local rates = {}
    for _, n in ipairs(RATES) do
        table.insert(rates, {label = n == 1000 and T('race_full_speed') or T('race_rate', n), value = n}) -- EN: "full speed" | "%d ticks per second"
    end
    local function running() return race_now and race_now.phase ~= 'done' end
    self:addviews{
        widgets.Pages{view_id = 'pages', frame = {t = 0, l = 0, r = 0, b = 0}, subviews = {
            widgets.Panel{subviews = {
                widgets.Label{frame = {t = 0, l = 0, r = 0, h = 1}, auto_height = false, text = {{pen = COLOR_YELLOW,
                    text = '    ' .. pad(T('race_col_runner'), NAME_W) .. rpad('Str', 6) .. rpad('Agi', 6) .. rpad('End', 6) -- EN: "Runner"
                        .. rpad(T('lab_size'), 8) .. rpad(T('lab_fat'), 7)}}}, -- EN: "Size" | "Fat"
                widgets.List{view_id = 'animals', frame = {t = 1, l = 0, r = 0, b = 10}, text_pen = COLOR_GREY,
                    cursor_pen = COLOR_WHITE, on_submit = function(_, choice) self:toggle(choice.id) end},
                widgets.Label{view_id = 'course', frame = {b = 7, l = 0, r = 0, h = 2}, auto_height = false, text = ''},
                button(6, 0, 'CUSTOM_P', T('race_place'), function() self:set_placing(not self.placing) end), -- EN: "Points on the map"
                button(6, 22, 'CUSTOM_K', T('race_straight'), function() self:ready_made(straight_in_view(), false, 'race_no_straight') end), -- EN: "Straight track"
                button(6, 41, 'CUSTOM_O', T('race_loop'), function() self:ready_made(loop_around_view(), true, 'race_no_loop') end), -- EN: "Round course"
                button(6, 60, 'CUSTOM_X', T('race_clear'), function() self:clear() end), -- EN: "Clear"
                cycle(5, 0, 'CUSTOM_L', T('race_opt_round') .. ' ', {{label = T('race_once'), value = false}, -- EN: "Run:" | "once to the last point"
                    {label = T('race_round'), value = true}}, race_course.round, -- EN: "round and round"
                    function(v) race_course.round = v self:refresh_course() end),
                widgets.HotkeyLabel{frame = {b = 5, l = 41, w = 6 + #T('race_opt_laps') + 2, h = 1}, key = 'CUSTOM_N', -- EN: "Laps:"
                    label = function() return ('%s %d'):format(T('race_opt_laps'), race_course.laps) end, -- EN: "Laps:"
                    on_activate = function() self:ask_laps() end, visible = function() return race_course.round end},
                widgets.HotkeyLabel{frame = {b = 5, l = 60, w = 5, h = 1}, key = 'SECONDSCROLL_UP', key_sep = '', label = '',   -- shown as "Minus"
                    on_activate = function() self:set_laps(race_course.laps - 1) end, visible = function() return race_course.round end},
                widgets.HotkeyLabel{frame = {b = 5, l = 67, w = 4, h = 1}, key = 'SECONDSCROLL_DOWN', key_sep = '', label = '',   -- "Plus"
                    on_activate = function() self:set_laps(race_course.laps + 1) end, visible = function() return race_course.round end},
                cycle(4, 0, 'CUSTOM_G', T('race_opt_gait') .. ' ', {{label = T('race_sprint'), value = true}, -- EN: "Gait:" | "sprint"
                    {label = T('race_normal'), value = false}}, race_course.sprint, function(v) race_course.sprint = v self:refresh_animals() end), -- EN: "normal"
                cycle(3, 0, 'CUSTOM_T', T('race_opt_rate') .. ' ', rates, race_course.rate, function(v) race_course.rate = v end), -- EN: "Show it at:"
                widgets.Label{view_id = 'message', frame = {b = 2, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
                button(0, 0, 'CUSTOM_R', T('race_start'), function() self:start() end), -- EN: "Start the race"
                button(0, 24, 'CUSTOM_M', T('race_small'), function() self:set_small(true) end), -- EN: "Small window (closes the others)"
            }},
            widgets.Panel{subviews = {
                widgets.Label{view_id = 'clock', frame = {t = 0, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
                widgets.Label{view_id = 'head', frame = {t = 2, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
                widgets.List{view_id = 'standings', frame = {t = 3, l = 0, r = 0, h = MAX_RUNNERS}, text_pen = COLOR_GREY,
                    cursor_pen = COLOR_WHITE, on_select = function(_, choice) self:choose(choice) end,
                    on_submit = function(_, choice) self:choose(choice) end},
                widgets.Label{view_id = 'splits', frame = {t = 4 + MAX_RUNNERS, l = 0, r = 0, b = 3}, auto_height = false, text = ''},
                button(1, 0, 'CUSTOM_M', T('race_small'), function() self:set_small(true) end), -- EN: "Small window (closes the others)"
                button(0, 0, 'CUSTOM_R', T('race_again'), function() self:start() end, function() return not running() end), -- EN: "Run again"
                button(0, 0, 'CUSTOM_X', T('race_stop'), function() if race_now then race_end(race_now) end end, running), -- EN: "Stop the race"
                button(0, 24, 'CUSTOM_B', T('race_back'), function() self:show_setup() end, function() return not running() end), -- EN: "Runners and course"
                widgets.CycleHotkeyLabel{view_id = 'camera', frame = {b = 0, l = 24, r = 0, h = 1}, key = 'CUSTOM_C', label = T('race_camera') .. ' ', -- EN: "Camera:"
                    options = {{label = T('race_camera_leader'), value = 'leader', pen = COLOR_LIGHTGREEN}, -- EN: "the leader"
                        {label = function() return self:chosen_name() end, value = 'chosen', pen = COLOR_LIGHTGREEN},
                        {label = T('race_camera_off'), value = 'off', pen = COLOR_GREY}}, -- EN: "stays"
                    on_change = function(v) self:set_camera(v) end, visible = running},
            }},
        }},
    }
    self:show_setup()
end

function RaceWindow:say(message)
    self.message = message
    self.subviews.message:setText(message and {{text = message.text, pen = message.bad and COLOR_LIGHTRED or COLOR_LIGHTGREEN}} or '')
    self:refresh_strip()
end

-- The small window shows the same things in short
function RaceWindow:refresh_strip()
    local strip = self.parent_view and self.parent_view.subviews.strip
    if strip and strip.visible then strip:refresh(self) end
end

-- Large or small. Small also closes the windows an animal was opened with, so
-- only the race is left on the map.
function RaceWindow:set_small(small)
    local screen = self.parent_view
    if not screen then return end
    screen.subviews.strip.visible, self.visible = small, not small
    if small then close_other_windows() end
    self:refresh_strip()
    screen:updateLayout()
end

function RaceWindow:show_setup()
    if self.visible == false then self:set_small(false) end   -- to choose runners
    self.subviews.pages:setSelected(1)
    self:refresh_course()
end

local function picked_at(id)
    for i, other in ipairs(race_picked) do if other == id then return i end end
end

function RaceWindow:refresh_animals()
    local choices, here = {}, {}
    local way = (self.length or 0) * math.max(1, race_rounds())
    self.far = 0   -- runners the course is too long for
    for _, u in ipairs(race_animals()) do
        here[u.id] = true
        local at, attrs, far = picked_at(u.id), u.body.physical_attrs, too_far(u, way)
        if at and far then self.far = self.far + 1 end
        table.insert(choices, {id = u.id, text = {
            {text = at and ('[%d] '):format(at) or '[ ] ', pen = at and COLOR_LIGHTGREEN or COLOR_DARKGREY},
            pad(runner_name(u), NAME_W)
                .. rpad(attrs.STRENGTH.value, 6) .. rpad(attrs.AGILITY.value, 6),
            {text = rpad(attrs.ENDURANCE.value, 6), pen = far and (far == 'falls' and COLOR_LIGHTRED or COLOR_YELLOW) or nil},
            rpad(('%d %%'):format(math.floor(volume_factor(u) * 100 + 0.5)), 8)
                .. rpad(('%d %%'):format(math.floor(u.counters2.stored_fat / FAT_MAX * 100 + 0.5)), 7)}})
    end
    for i = #race_picked, 1, -1 do if not here[race_picked[i]] then table.remove(race_picked, i) end end
    local list = self.subviews.animals
    local at = list:getSelected()
    list:setChoices(choices, at)
    if #choices == 0 then self:say(race_message('race_no_animals')) end
    self:show_course()
end

function RaceWindow:toggle(id)
    local at = picked_at(id)
    if at then table.remove(race_picked, at)
    elseif #race_picked < MAX_RUNNERS then table.insert(race_picked, id)
    else self:say(race_message('race_full', MAX_RUNNERS)) return end
    self:say()
    self:refresh_animals()
end

function RaceWindow:refresh_course()
    self.tiles, self.length, self.lost = {}, 0, nil
    if #race_course.points >= 2 then self.tiles, self.length, self.lost = course_tiles() end
    self:refresh_animals()
end

function RaceWindow:show_course()
    local n, length, lost = #race_course.points, self.length or 0, self.lost
    local line = lost and {text = T('race_no_way', lost), pen = COLOR_LIGHTRED} -- EN: "No way to point %d. Is there a wall in between?"
        or {text = n < 2 and T('race_course_open', n) -- EN: "Course: %d point(s). It needs at least two."
            or race_course.round and T('race_course_round', n, length, length * race_course.laps) -- EN: "Round course: %d points, %d tiles per lap, %d..."
            or T('race_course', n, length), pen = COLOR_WHITE} -- EN: "Course: %d points, %d tiles"
    self.subviews.course:setText({line, NEWLINE,
        self.placing and {text = T('race_hint_place'), pen = COLOR_LIGHTCYAN} -- EN: "Click the map: next point. Right click: take..."
            or self.far > 0 and {text = T('race_far'), pen = COLOR_YELLOW} -- EN: "A long way for some: red will probably fall d..."
            or {text = T('race_hint'), pen = COLOR_GREY}}) -- EN: "Choose runners with a click or Enter. The num..."
    self:refresh_strip()
end

-- The small window makes room on the map as long as points are set
function RaceWindow:set_placing(on)
    if on and not self.placing then
        self.was_large = self.visible ~= false
        self:set_small(true)
    elseif self.placing and not on and self.was_large then
        self:set_small(false)
    end
    self.placing = on
    self:say()
    self:refresh_course()
end

function RaceWindow:clear()
    race_course.points = {}
    self:say()
    self:refresh_course()
end

-- A course of the mod: a straight or a round one
function RaceWindow:ready_made(points, round, problem)
    if not points then self:say(race_message(problem)) return end
    race_course.points, race_course.round = points, round
    self.subviews.CUSTOM_L:setOption(round)
    self:set_placing(false)
end

function RaceWindow:set_laps(n)
    race_course.laps = math.max(1, math.min(MAX_LAPS, n))
    self:refresh_course()
end

function RaceWindow:ask_laps()
    limit_input(input_prompt(T('race_title'), {{text = T('race_ask_laps', MAX_LAPS), pen = COLOR_GREY}}, nil, -- EN: "Race" | "How many laps? (1 to %d)"
        tostring(race_course.laps), function(text)
            local n = math.tointeger(tonumber(text))
            if n then self:set_laps(n) end
        end, nil, 40), 2)
end

function RaceWindow:start()
    self:set_placing(false)
    local ok, message = race_prepare(race_picked)
    if not ok then
        self:show_setup()
        self:say(message)
        return
    end
    self.shown = nil
    self.subviews.splits:setText('')
    self.subviews.pages:setSelected(2)
    self:refresh_strip()
end

-- Ticks behind the winner, tiles behind the leader while running
local function standing_line(race, order, i)
    local r, first = order[i], order[1]
    local name = pad(r.name, NAME_W)
    local place = r.out and '  -' or rpad(race_place(order, i), 3)
    if race.phase == 'done' then
        if r.out then return place .. '  ' .. name .. '  ' .. T('race_out_' .. r.out) end
        return place .. '  ' .. name .. rpad(r.time, 8) .. rpad(r.time > first.time and '+' .. (r.time - first.time) or '', 8)
            .. rpad(decimal(100 * r.tiles / math.max(1, r.time), 1), 9) .. rpad(r.best or '', 8) .. (r.record and ' *' or '')
    end
    local info = r.out and T('race_out_' .. r.out) or r.time and T('race_through', r.time) -- EN: "through after %d ticks"
        or (race.laps > 0 and T('race_lap_now', r.marks[r.next_mark].lap, race.laps) -- EN: "lap %d of %d"
            or T('race_points_done', r.next_mark - 1, #r.marks)) .. (r.down and '  ' .. T('race_down') or '') -- EN: "point %d of %d" | "down!"
    return place .. '  ' .. name .. rpad(r.time and '' or tiles_left(r), 8) .. '  ' .. info
end

function RaceWindow:show_standings(race)
    local order = race.order or race_order(race.runners)
    local done = race.phase == 'done'
    self.subviews.head:setText({{pen = COLOR_YELLOW, text = pad('', 5) .. pad(T('race_col_runner'), NAME_W) -- EN: "Runner"
        .. (done and rpad(T('race_col_time'), 8) .. rpad(T('race_col_gap'), 8) .. rpad(T('race_col_speed'), 9) .. rpad(T('race_col_best'), 8)
            or rpad(T('race_col_left'), 8))}}) -- EN: "To go"
    local choices = {}
    for i in ipairs(order) do
        table.insert(choices, {runner = order[i], text = {{text = standing_line(race, order, i), pen = i == 1 and not order[i].out and COLOR_YELLOW or nil}}})
    end
    -- the cursor stays on the chosen runner when the order changes
    self.filling = true
    self.subviews.standings:setChoices(choices, self:chosen_place(order) or 1)
    self.filling = false
    self:refresh_strip()
end

local function camera_to(u)
    local dims, mx, my = dfhack.gui.getDwarfmodeViewDims(), dfhack.maps.getTileSize()
    local w, h = dims.map_x2 - dims.map_x1 + 1, dims.map_y2 - dims.map_y1 + 1
    -- a map smaller than the view stays in the middle
    local function edge(at, view, map) return map <= view and (map - view) // 2 or math.max(0, math.min(at - view // 2, map - view)) end
    df.global.window_x, df.global.window_y = edge(u.pos.x, w, mx), edge(u.pos.y, h, my)
    df.global.window_z = u.pos.z
end

function RaceWindow:move_camera()
    local race = race_now
    if not race or race.phase == 'done' or self.camera == 'off' then return end
    local u = df.unit.find(self.camera == 'chosen' and self.chosen or race_order(race.runners)[1].id)
    if u then camera_to(u) end
end

function RaceWindow:chosen_place(order)
    for i, r in ipairs(order) do if r.id == self.chosen then return i end end
end

function RaceWindow:chosen_name()
    for _, r in ipairs(race_now and race_now.runners or {}) do if r.id == self.chosen then return r.name end end
    return ''
end

-- The player picked a runner in the list: the camera follows it from now on
function RaceWindow:choose(choice)
    if self.filling or not choice then return end
    self.chosen = choice.runner.id
    if self.camera == 'leader' then
        self.camera = 'chosen'
        self.subviews.camera:setOption('chosen')
    end
    self:move_camera()
    self:show_splits(choice)
    self:refresh_strip()
end

function RaceWindow:set_camera(mode)
    self.camera = mode
    if mode == 'leader' then self.chosen = nil
    elseif mode == 'chosen' and not self.chosen and race_now then self.chosen = race_order(race_now.runners)[1].id end
    if race_now then self:show_standings(race_now) end
    self:move_camera()
end

-- When the chosen runner passed each point; with several laps the lap times
function RaceWindow:show_splits(choice)
    local race = race_now
    if not race or race.phase ~= 'done' or not choice then return end
    local r, text, last = choice.runner, {}, 0
    local by_lap = race.laps > 1
    table.insert(text, {text = by_lap and T('race_lap_times', r.name) or T('race_splits', r.name), pen = COLOR_YELLOW}) -- EN: "Laps of %s (in brackets: this lap; green: the..." | "Times of %s (in brackets: since the last point)"
    table.insert(text, NEWLINE)
    local cells, fastest = {}, math.huge
    for i, t in ipairs(r.splits) do
        local m = r.marks[i]
        if not by_lap or m.point == 1 then
            table.insert(cells, {name = by_lap and m.lap or m.point, at = t, own = t - last})
            fastest, last = math.min(fastest, t - last), t
        end
    end
    for i, c in ipairs(cells) do
        table.insert(text, {text = pad(('%d: %d (+%d)'):format(c.name, c.at, c.own), 18),
            pen = by_lap and c.own == fastest and COLOR_LIGHTGREEN or COLOR_GREY})
        if i % 4 == 0 then table.insert(text, NEWLINE) end
    end
    self.subviews.splits:setText(text)
end

-- Goes on where the window of another screen was
function RaceWindow:take_over(screen, strip)
    local old, old_strip = screen.subviews.window, screen.subviews.strip
    self.placing, self.was_large, self.chosen, self.camera = old.placing, old.was_large, old.chosen, old.camera
    self.frame, strip.frame = old.frame, old_strip.frame
    self.visible, strip.visible = old.visible, old_strip.visible
    self.subviews.camera:setOption(old.camera)
    if race_now then self.subviews.pages:setSelected(2) end
    self.fresh = true
end

-- Every frame, whichever window is shown: countdown, order, camera
function RaceWindow:drive()
    local race = race_now
    if self.fresh then self.fresh = nil self:refresh_strip() end
    if race and race.phase == 'count' then
        local left = race.go_at - dfhack.getTickCount()
        if left <= 0 then race_go(race)
        else self.subviews.clock:setText({{text = T('race_countdown', left // 1000 + 1), pen = COLOR_YELLOW}}) end -- EN: "Ready... %d"
    end
    local now_shown = race and (race.phase == 'done' and 'done' or race.t)
    if race and self.shown ~= now_shown then
        self.shown = now_shown
        self:show_standings(race)
        if race.phase == 'run' then
            self.subviews.clock:setText({{text = T('race_clock', race.t), pen = COLOR_WHITE}}) -- EN: "%d ticks"
            self:move_camera()
        elseif race.phase == 'done' then
            self.subviews.clock:setText({{text = T('race_over'), pen = COLOR_LIGHTGREEN}}) -- EN: "Over!  * = best time on this course. Speed: t..."
            self:show_splits({runner = race.order[self:chosen_place(race.order) or 1]})
        end
    end
    if race and race.phase == 'count' then self:refresh_strip() end
end

-------------------------------------------------------------------------------
-- The small window

local STRIP_W = 40   -- 36 inside: a line of strip_line

-- The other windows of the mod that are open
local function other_windows()
    local list = {}
    for _, name in ipairs({'template_screen', 'lab_screen', 'pair_screen', 'pedigree_screen', 'herdbook_screen', 'details_screen'}) do
        local screen = _ENV[name]
        if screen and not screen:isDismissed() then table.insert(list, screen) end
    end
    return list
end

local function close_sheet()
    -- with the game's own key, never by writing to the sheet
    if view_sheets.open then gui.simulateInput(dfhack.gui.getDFViewscreen(true), 'LEAVESCREEN') end
end

-- Closes the other windows of the mod and the unit sheet of the game.
-- A closed window below an open one stops the game (it no longer passes the
-- frames on), so the race window goes too and comes back when they are gone.
function close_other_windows()
    local others, screen = other_windows(), race_screen
    if #others == 0 then close_sheet() return end
    local paused = df.global.pause_state   -- a race goes on meanwhile
    screen.moving = true
    screen:dismiss()
    for _, other in ipairs(others) do other:dismiss() end
    local tries = 0
    local function reopen()
        tries = tries + 1
        if tries < 30 and dfhack.gui.getCurViewscreen(true) ~= dfhack.gui.getDFViewscreen(true) then
            dfhack.timeout(1, 'frames', reopen)
            return
        end
        if race_screen or not in_arena() then return end
        close_sheet()
        race_screen = RaceScreen{before = screen}:show()
        race_screen.saved_pause_state = screen.saved_pause_state
        df.global.pause_state = paused
    end
    dfhack.timeout(1, 'frames', reopen)
end

RaceStrip = defclass(RaceStrip, widgets.Window)
RaceStrip.ATTRS{resizable = false, visible = false, frame_inset = {t = 0, b = 0, l = 1, r = 1}}

function RaceStrip:init()
    self:addviews{
        widgets.Label{view_id = 'top', frame = {t = 0, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
        widgets.List{view_id = 'runners', frame = {t = 1, l = 0, r = 0, h = 1}, text_pen = COLOR_GREY, cursor_pen = COLOR_WHITE,
            on_select = function(_, choice) self.win:choose(choice) end, on_submit = function(_, choice) self.win:choose(choice) end},
        ClickLabel{view_id = 'keys', frame = {b = 0, l = 0, r = 0, h = 1}, auto_height = false, text = '', token_clicks = true},
    }
end

-- Place, name, then tiles to go and lap, or time and gap
local function strip_line(race, order, i)
    local r, first = order[i], order[1]
    local text = (r.out and ' -' or rpad(race_place(order, i), 2)) .. ' ' .. pad(r.name, 17)
    if r.out then return text .. ' ' .. T('race_out_' .. r.out) end
    if r.time then return text .. rpad(r.time, 7) .. rpad(r.time > first.time and '+' .. (r.time - first.time) or '', 8) end
    return text .. rpad(tiles_left(r), 7) .. rpad(race.laps > 0 and ('%d/%d'):format(r.marks[r.next_mark].lap, race.laps) or '', 7)
        .. (r.down and '!' or '')
end

function RaceStrip:refresh(win)
    self.win = win
    local race = win.subviews.pages:getSelected() == 2 and race_now or nil
    local top, keys, rows = {}, {}, 0
    local function add(key_, text, fn)
        if #keys > 0 then table.insert(keys, NEWLINE) end
        table.insert(keys, {key = key_, key_sep = ': ', text = text, on_activate = fn})
        rows = rows + 1
    end
    local list = self.subviews.runners
    if race then
        local order, choices = race.order or race_order(race.runners), {}
        for i, r in ipairs(order) do
            choices[i] = {runner = r, text = {{text = strip_line(race, order, i), pen = i == 1 and not r.out and COLOR_YELLOW or nil}}}
        end
        win.filling = true
        list:setChoices(choices, win:chosen_place(order) or 1)
        win.filling = false
        list.frame.h, list.visible = #choices, true
        if race.phase == 'count' then
            table.insert(top, {text = T('race_countdown', math.max(0, race.go_at - dfhack.getTickCount()) // 1000 + 1), pen = COLOR_YELLOW}) -- EN: "Ready... %d"
        elseif race.phase == 'run' then
            table.insert(top, {text = T('race_clock', race.t), pen = COLOR_WHITE}) -- EN: "%d ticks"
        else
            table.insert(top, {text = T('race_small_over'), pen = COLOR_LIGHTGREEN}) -- EN: "The race is over."
        end
        if race.phase == 'done' then
            add('CUSTOM_R', T('race_again'), function() win:start() end) -- EN: "Run again"
            add('CUSTOM_B', T('race_back'), function() win:show_setup() end) -- EN: "Runners and course"
        else
            add('CUSTOM_X', T('race_stop'), function() if race_now then race_end(race_now) end end) -- EN: "Stop the race"
            add('CUSTOM_C', T('race_camera') .. ' ' .. win.subviews.camera:getOptionLabel(), function() win.subviews.camera:cycle() end) -- EN: "Camera:"
        end
    else
        list.visible, list.frame.h = false, 0
        local n = #race_course.points
        local function line(text, pen)
            for _, part in ipairs(wrap_lines(text, STRIP_W - 4)) do
                if #top > 0 then table.insert(top, NEWLINE) end
                table.insert(top, {text = part, pen = pen})
            end
        end
        line(win.lost and T('race_no_way', win.lost) or n < 2 and T('race_small_points', n) -- EN: "No way to point %d. Is there a wall in between?" | "Points: %d (at least two)"
            or race_course.round and T('race_small_round', win.length, race_course.laps) or T('race_small_once', win.length), -- EN: "%d tiles per lap, %d laps" | "%d tiles"
            win.lost and COLOR_LIGHTRED or COLOR_WHITE)
        line(T('race_small_runners', #race_picked), COLOR_WHITE) -- EN: "Runners: %d"
        if (win.far or 0) > 0 then line(T('race_small_far', win.far), COLOR_YELLOW) end -- EN: "The way is too long for %d."
        if win.placing then line(T('race_hint_place'), COLOR_LIGHTCYAN) end -- EN: "Click the map: next point. Right click: take..."
        if win.message then line(win.message.text, win.message.bad and COLOR_LIGHTRED or COLOR_LIGHTGREEN) end
        add('CUSTOM_P', win.placing and T('race_place_done') or T('race_place'), function() win:set_placing(not win.placing) end) -- EN: "Course is ready" | "Points on the map"
        add('CUSTOM_X', T('race_clear'), function() win:clear() end) -- EN: "Clear"
        add('CUSTOM_R', T('race_start'), function() win.was_large = false win:start() end) -- EN: "Start the race"
    end
    add('CUSTOM_M', T('race_large'), function() win:set_placing(false) win:set_small(false) end) -- EN: "Large window"
    local top_rows = 1
    for _, token in ipairs(top) do if token == NEWLINE then top_rows = top_rows + 1 end end
    self.subviews.top.frame.h, list.frame.t, self.subviews.keys.frame.h = top_rows, top_rows, rows
    self.subviews.top:setText(top)
    -- only when they change: the line under the mouse lights up by where it was
    -- drawn last, and a race refreshes the window every tick
    local shown = {}
    for _, token in ipairs(keys) do if token ~= NEWLINE then table.insert(shown, token.key .. token.text) end end
    shown = table.concat(shown, '|')
    if self.keys_shown ~= shown then
        self.keys_shown = shown
        self.subviews.keys:setText(keys)
    end
    local h = top_rows + list.frame.h + 1 + rows + 2
    local layout = ('%d %d %d'):format(h, top_rows, rows)
    if self.layout ~= layout then
        self.frame.h, self.layout = h, layout
        if self.parent_view then self.parent_view:updateLayout() end
    end
end

RaceScreen = defclass(RaceScreen, gui.ZScreen)
RaceScreen.ATTRS{focus_path = 'bloodlines/race', defocusable = false, pass_movement_keys = true,   -- see DetailsScreen
    before = DEFAULT_NIL}   -- the screen this one replaces

function RaceScreen:init()
    self:addviews{RaceWindow{view_id = 'window', frame_title = T('race_title'), -- EN: "Race"
        resizable = true, resize_min = {w = TABLE_W + 4, h = 24}, frame = {w = TABLE_W + 4, h = 30, l = 2, t = 6}},
        RaceStrip{view_id = 'strip', frame_title = T('race_title'), frame = {w = STRIP_W, h = 12, l = 2, t = 6}}} -- EN: "Race"
    if self.before then self.subviews.window:take_over(self.before, self.subviews.strip) end
end

-- While points are set, a click on the map belongs to the course
function RaceScreen:onInput(keys)
    local win = self.subviews.window
    local on_map = not self:isMouseOver()
    if win.placing and on_map and keys._MOUSE_L then
        local pos = dfhack.gui.getMousePos()
        if pos then
            local ok = race_add_point(pos)
            win:say(not ok and race_message('race_bad_tile') or nil)
            win:refresh_course()
        end
        return true
    elseif keys._MOUSE_R and (win.placing or (race_now and race_now.phase ~= 'done')) then
        if win.placing then
            if #race_course.points == 0 then win:set_placing(false)
            else table.remove(race_course.points) win:refresh_course() end
        end
        return true
    elseif keys.LEAVESCREEN and win.placing then
        win:set_placing(false)
        return true
    end
    return RaceScreen.super.onInput(self, keys)
end

-- The course on the map: green tiles, a number at every point
function RaceScreen:onRenderFrame(dc, rect)
    RaceScreen.super.onRenderFrame(self, dc, rect)
    local win = self.subviews.window
    win:drive()
    local z = df.global.window_z
    if race_now and race_now.phase == 'run' then return end
    local on = (win.tiles or {})[z]
    if on then
        local graphic = dfhack.screen.findGraphicsTile('CURSORS', 1, 2)
        require('gui.dwarfmode').renderMapOverlay(function(pos)
            if on[pos.y] and on[pos.y][pos.x] then return COLOR_GREEN, 'x', graphic end
        end)
    end
    local gps = df.global.gps
    local graphics = dfhack.screen.inGraphicsMode()
    local size = gps.viewport_zoom_factor * 32 // 128
    for i, p in ipairs(race_course.points) do
        local x, y = p.x - df.global.window_x, p.y - df.global.window_y
        if p.z == z and x >= 0 and y >= 0 then
            if graphics then
                x = (x * size + size // 2) // gps.tile_pixel_x
                y = (y * size + size // 2) // gps.tile_pixel_y
            end
            dfhack.screen.paintString({fg = COLOR_YELLOW, bg = COLOR_BLACK, bold = true}, x, y, tostring(i))
        end
    end
end

function RaceScreen:onDismiss()
    if self.moving then race_screen = nil return end
    if race_now then race_end(race_now) end
    race_now, race_screen = nil, nil
end

-- u: an animal to start with, or nil
function open_race(u)
    if not in_arena() then return end
    if u and is_tracked(u) and not picked_at(u.id) and #race_picked < MAX_RUNNERS then table.insert(race_picked, u.id) end
    if race_screen then race_screen:dismiss() end
    race_screen = RaceScreen{}:show()
end
