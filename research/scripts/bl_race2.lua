-- arena only: bl_race2 short|long REPS  every animal runs alone in its own walled lane; fresh animal for every run
if not dfhack.world.isArena() then qerror('arena only') end
local gui = require('gui')
local args = {...}
local long, reps = args[1] == 'long', tonumber(args[2]) or 10
local X, Y = dfhack.maps.getTileSize() if X ~= 48 or Y ~= 48 then qerror('needs the flat 48x48 arena') end
local Z, X0, X1, TX, TY = 0, 2, 44, 46, 20
local LIMIT = long and 1200 or 2500
local gps, en, a = df.global.gps, df.global.enabler, df.global.game.main_interface.arena_unit
local f = io.open('bl_race2.txt', 'w') local function p(s) f:write(s .. '\n') f:flush() end
local out = io.open('bl_race2_' .. args[1] .. '.csv', 'a')
local FLOORS = {df.tiletype.GrassDarkFloor1, df.tiletype.GrassDarkFloor2, df.tiletype.GrassLightFloor1, df.tiletype.GrassLightFloor2}
for x = 1, 45 do for y = 1, 45 do local b, wall = dfhack.maps.getTileBlock(x, y, Z), y % 2 == 1 or x == 1 or x == 45
  local is = b.tiletype[x % 16][y % 16] == df.tiletype.StoneWall
  if wall and not is then b.tiletype[x % 16][y % 16] = df.tiletype.StoneWall elseif is and not wall then b.tiletype[x % 16][y % 16] = FLOORS[(x * 7 + y * 3) % 4 + 1] end end end
df.global.world.reindex_pathfinding = true
local lanes = {} for y = 2, 44, 2 do if not ({[16]=1,[18]=1,[22]=1,[24]=1,[28]=1,[30]=1})[y] then lanes[#lanes + 1] = y end end
local PH = {'STRENGTH','AGILITY','TOUGHNESS','ENDURANCE','RECUPERATION','DISEASE_RESISTANCE'}
local raceof = {} for i, cr in ipairs(df.global.world.raws.creatures.all) do raceof[cr.creature_id] = i end
local conds = {}
local function add(sp, name, c) c.sp, c.name, c.a = sp, name, c.a or {} conds[#conds + 1] = c end
local MAIN = {'DOG', 'HORSE', 'ELK_BIRD', 'DRALTHA'}
if long then
  for _, s in ipairs(MAIN) do add(s, 'base', {}) add(s, 'END 100', {a = {ENDURANCE = 100}}) add(s, 'END 2000', {a = {ENDURANCE = 2000}}) add(s, 'STR+AGI+END 2000', {a = {STRENGTH = 2000, AGILITY = 2000, ENDURANCE = 2000}}) end
else
  for _, s in ipairs{'DOG', 'HORSE', 'ELK_BIRD', 'DRALTHA', 'REINDEER', 'WATER_BUFFALO', 'CHEETAH', 'PIG', 'SHEEP'} do
    add(s, 'base', {}) add(s, 'STR+AGI 2000', {a = {STRENGTH = 2000, AGILITY = 2000}}) add(s, 'STR+AGI 100', {a = {STRENGTH = 100, AGILITY = 100}}) end
  for _, s in ipairs(MAIN) do add(s, 'STR+AGI 2700', {a = {STRENGTH = 2700, AGILITY = 2700}}) add(s, 'STR+AGI 2000 lean', {a = {STRENGTH = 2000, AGILITY = 2000}, fat = 0}) end
  for _, s in ipairs{'DOG', 'HORSE'} do for _, r in ipairs{0.3, 0.5, 0.7, 0.85, 1.2, 1.5, 2, 3} do add(s, 'mass x' .. r .. ' of the frame', {ratio = r}) end
    add(s, 'fat 0', {fat = 0}) add(s, 'fat 100', {fat = 1000000}) add(s, 'size x0.5', {vol = 0.5}) add(s, 'size x2', {vol = 2}) end
  add('DOG', 'size of a horse', {vol = 50000 / 3000}) add('HORSE', 'size of a dog', {vol = 3000 / 50000})
end
-- MEANDERER makes an animal stroll: off for the test, back on at the end
local meander = {} if args[4] ~= 'keep' then for _, c in ipairs(conds) do local ks = df.creature_raw.find(raceof[c.sp]).caste for i = 0, #ks - 1 do if ks[i].flags.MEANDERER then meander[#meander + 1] = ks[i] ks[i].flags.MEANDERER = false end end end end
local queue, seed = {}, os.time() % 100000
local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return seed // 65536 % n + 1 end
for i in ipairs(conds) do for _ = 1, reps do queue[#queue + 1] = {c = i, sprint = true} if not long then queue[#queue + 1] = {c = i, sprint = false} end end end
for i = #queue, 2, -1 do local j = rnd(i) queue[i], queue[j] = queue[j], queue[i] end
local GOAL = df.unit_path_goal.WildernessRoamer
local function clear(u) while #u.actions > 0 do local x = u.actions[0] u.actions:erase(0) x:delete() end u.path.goal = -1 for _, c in ipairs{'x', 'y', 'z'} do u.path.path[c]:resize(0) end end
local function prep(u, c)
  local k = df.creature_raw.find(u.race).caste[u.caste]
  for _, n in ipairs(PH) do local o = u.body.physical_attrs[n] o.value, o.max_value = c.a[n] or 1000, 5000 end
  local soul = u.status.current_soul if soul then for _, o in pairs(soul.mental_attrs) do o.value, o.max_value = 1000, 5000 end end
  local fat, vol = c.fat or 500000, c.vol or 1
  local base = k.misc.adult_size * vol
  local ratio = c.ratio or (2091 + 0.784 * (c.a.STRENGTH or 1000) + 0.000488 * fat) / 3000
  local s, r3 = u.body.size_info, base / 3000
  s.size_base, s.size_cur = math.floor(base), math.floor(base * ratio)
  s.area_base, s.area_cur = math.floor(206 * r3 ^ (2 / 3)), math.floor(206 * (r3 * ratio) ^ (2 / 3))
  s.length_base, s.length_cur = math.floor(309 * r3 ^ (1 / 3)), math.floor(309 * (r3 * ratio) ^ (1 / 3))
  u.appearance.size_modifier = math.floor(vol * 100) u.flags3.size_modifier_computed = true
  u.counters2.stored_fat, u.counters2.exhaustion = fat, 0
  u.job.gait_buildup = 0 u.flags1.on_ground = false
  local m = u.counters m.winded, m.stunned, m.unconscious, m.pain, m.nausea, m.webbed = 0, 0, 0, 0, 0, 0
  u.status.unit_command_flag.HAVE_COMMAND_GAIT = true
end
local function send(r) local u = r.u
  u.path.goal = GOAL u.path.dest.x, u.path.dest.y, u.path.dest.z = r.to, r.y, Z
  for _, c in ipairs{'x', 'y', 'z'} do u.path.path[c]:resize(0) end
  local st = r.to > u.pos.x and 1 or -1
  for x = u.pos.x + st, r.to, st do u.path.path.x:insert('#', x) u.path.path.y:insert('#', r.y) u.path.path.z:insert('#', Z) end end
local keep = {race = a.race, caste = a.caste, team = a.team, tame = a.tame}
local win = {df.global.window_x, df.global.window_y, df.global.window_z}
local function mouse(px, py) en.tracking_on, en.mouse_focus = 1, true gps.precise_mouse_x, gps.precise_mouse_y = px, py gps.mouse_x, gps.mouse_y = px // gps.tile_pixel_x, py // gps.tile_pixel_y end
local function click() gui.simulateInput(dfhack.gui.getDFViewscreen(true), '_MOUSE_L') end
local function closemenu() a.open = false for k, v in pairs(keep) do a[k] = v end
  for _ = 1, 3 do if not dfhack.gui.matchFocusString('dwarfmode/DWARF_ARENA/Default') then gui.simulateInput(dfhack.gui.getDFViewscreen(true), 'LEAVESCREEN') end end
  en.tracking_on, en.mouse_focus, gps.mouse_x, gps.mouse_y, gps.precise_mouse_x, gps.precise_mouse_y = 0, false, -1, -1, -1, -1 end
local rounds, done, bad = 0, 0, 0
local function finish(msg) for _, k in ipairs(meander) do k.flags.MEANDERER = true end df.global.pause_state = true pcall(closemenu) en.fps = 100 df.global.window_x, df.global.window_y, df.global.window_z = win[1], win[2], win[3] p((msg or 'ok') .. ' rounds ' .. rounds .. ' runs ' .. done .. ' bad ' .. bad) p('DONE') f:close() out:close() end
local function safe(fn) return function(...) local ok, e = pcall(fn, ...) if not ok then finish('ERROR ' .. tostring(e)) end end end
local start, place, race
start = safe(function()
  if #queue == 0 or dfhack.filesystem.exists('bl_fight_stop.txt') then finish() return end
  rounds = rounds + 1 en.fps = 1000
  local rs = {} for i, y in ipairs(lanes) do local q = table.remove(queue) if not q then break end rs[i] = {y = y, q = q, c = conds[q.c], to = X1, last = X0, dist = 0} end
  df.global.window_x, df.global.window_y, df.global.window_z = 20, 5, 0
  gui.simulateInput(dfhack.gui.getDFViewscreen(true), 'ARENA_CREATE_CREATURE')
  dfhack.timeout(3, 'frames', safe(function() a.race, a.caste, a.team, a.tame = raceof.DOG, 1, 1, true mouse(151 * gps.tile_pixel_x + 7, 6 * gps.tile_pixel_y + 11) click()
    dfhack.timeout(3, 'frames', safe(function() place(rs, 1, 0) end)) end)) end)
place = safe(function(rs, k, miss)
  if k > #rs then closemenu() dfhack.timeout(3, 'frames', safe(function() race(rs) end)) return end
  local r = rs[k] a.race, a.caste, a.team, a.tame = raceof[r.c.sp], 1, 1, true
  local tw, before = gps.viewport_zoom_factor * 32 // 128, df.global.unit_next_id
  mouse((TX - 20) * tw + tw // 2, (TY - 5) * tw + tw // 2) click()
  dfhack.timeout(1, 'frames', safe(function()
    if df.global.unit_next_id == before then if miss > 20 then finish('no unit') else place(rs, k, miss + 1) end return end
    r.u = df.unit.find(before) if r.u.race ~= raceof[r.c.sp] then error('wrong race') end
    dfhack.units.teleport(r.u, xyz2pos(X0, r.y, Z)) place(rs, k + 1, 0) end)) end)
race = safe(function(rs)
  for _, r in ipairs(rs) do local b = df.creature_raw.find(r.u.race).caste[r.u.caste].body_info
    clear(r.u) prep(r.u, r.c) r.u.status.command_gait_index[0] = r.q.sprint and b.fastest_gait_index[0] or b.default_gait_index[0] send(r) end
  local t0, open = df.global.world.frame_counter, #rs
  df.global.pause_state = false
  local tick tick = safe(function()
    local t = df.global.world.frame_counter - t0 if df.global.pause_state then df.global.pause_state = false end
    for _, r in ipairs(rs) do if not r.done then local u = r.u
      if u.pos.x ~= r.last then r.dist = r.dist + math.abs(u.pos.x - r.last) r.last = u.pos.x end
      if not r.down and (u.flags1.on_ground or u.counters.unconscious > 0) then r.down = t end
      if u.pos.y ~= r.y or u.pos.z ~= Z then r.off = true end
      local fin = t >= LIMIT or r.off or (not long and u.pos.x >= X1)
      if fin then r.done, open, done = true, open - 1, done + 1 if r.off then bad = bad + 1 end
        out:write(('%s;%s;%s;%d;%d;%d;%d;%s;%d\n'):format(r.c.sp, r.c.name, r.q.sprint and 'sprint' or 'walk', t, r.dist, u.counters2.exhaustion, r.down or -1, r.off and 'off' or t >= LIMIT and not long and 'slow' or 'ok', u.body.size_info.size_cur))
        u.animal.vanish_countdown = 2
      else
        if long and ((r.to == X1 and u.pos.x >= X1) or (r.to == X0 and u.pos.x <= X0)) then r.to = r.to == X1 and X0 or X1 send(r)
        elseif u.path.goal ~= GOAL or #u.path.path.x == 0 then send(r) end end end end
    if open > 0 then dfhack.timeout(1, 'ticks', tick) return end
    dfhack.timeout(5, 'ticks', safe(function() df.global.pause_state = true out:flush() p(('round %d runs %d left %d ticks %d bad %d'):format(rounds, done, #queue, t, bad)) dfhack.timeout(2, 'frames', start) end)) end)
  tick() end)
df.global.pause_state = true p('conditions ' .. #conds .. ' runs ' .. #queue) start()