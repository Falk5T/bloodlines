-- arena only: bl_fight REPS [pilot] [cells]  many fights dog against dog in walled cells; both dogs differ in one factor only
if not dfhack.world.isArena() then qerror('arena only') end
local gui = require('gui')
local args = {...}
local reps, pilot = tonumber(args[1]) or 100, args[2] == 'pilot'
local X, Y, NZ = dfhack.maps.getTileSize() if X ~= 48 or Y ~= 48 then qerror('needs the flat 48x48 arena') end
local Z, LIMIT = 0, 1200
local gps, en, a = df.global.gps, df.global.enabler, df.global.game.main_interface.arena_unit
local f = io.open('bl_fight.txt', 'w') local function p(s) f:write(s .. '\n') f:flush() end
local out = io.open('bl_fight.csv', 'a')
-- cells: 11 x 11 with 3 x 3 tiles inside
local cells = {}
for cy = 0, 10 do for cx = 0, 10 do cells[#cells + 1] = {x = 3 + cx * 4, y = 3 + cy * 4} end end
BL_ORIG = BL_ORIG or {}
for x = 1, 45 do for y = 1, 45 do if (x - 1) % 4 == 0 or (y - 1) % 4 == 0 then
  local b = dfhack.maps.getTileBlock(x, y, Z) local k = x .. ',' .. y
  if b.tiletype[x % 16][y % 16] ~= df.tiletype.StoneWall then BL_ORIG[k] = b.tiletype[x % 16][y % 16] b.tiletype[x % 16][y % 16] = df.tiletype.StoneWall end end end end
df.global.world.reindex_pathfinding = true
if args[3] then while #cells > tonumber(args[3]) do table.remove(cells) end end
-- conditions
local PH = {'STRENGTH','AGILITY','TOUGHNESS','ENDURANCE','RECUPERATION','DISEASE_RESISTANCE'}
local ME = {'WILLPOWER','SPATIAL_SENSE','KINESTHETIC_SENSE','FOCUS','ANALYTICAL_ABILITY','CREATIVITY','INTUITION','PATIENCE','MEMORY','LINGUISTIC_ABILITY','MUSICALITY','EMPATHY','SOCIAL_AWARENESS'}
local NINE = {'STRENGTH','AGILITY','TOUGHNESS','ENDURANCE','RECUPERATION','DISEASE_RESISTANCE','WILLPOWER','SPATIAL_SENSE','KINESTHETIC_SENSE'}
local conds = {}
local function add(name, x, y) conds[#conds + 1] = {name = name, x = x, y = y} end
local function all(v) local t = {} for _, k in ipairs(NINE) do t[k] = v end return t end
add('equal', {}, {})
for _, k in ipairs(NINE) do for _, v in ipairs{{2000, 1000}, {2700, 2000}, {5000, 2000}} do add(k .. ' ' .. v[1] .. ' v ' .. v[2], {a = {[k] = v[1]}}, {a = {[k] = v[2]}}) end end
for _, v in ipairs{{2000, 1000}, {2700, 2000}, {5000, 2000}} do add('STRENGTH no muscle mass ' .. v[1] .. ' v ' .. v[2], {a = {STRENGTH = v[1]}, nomass = true}, {a = {STRENGTH = v[2]}, nomass = true}) add('ALL NINE ' .. v[1] .. ' v ' .. v[2], {a = all(v[1])}, {a = all(v[2])}) end
add('size 1.6 v 1', {vol = 1.6}, {}) add('size 1.2 v 1', {vol = 1.2}, {}) add('size 0.59 v 1', {vol = 0.59}, {})
add('fat 100 v 50 game only', {fat = 1000000}, {}) add('fat 5 v 50 game only', {fat = 50000}, {}) add('fat 100 v 50 with mod', {fat = 1000000, a = {AGILITY = 700, ENDURANCE = 800}}, {})
local rest = {} for i = 4, #ME do rest[ME[i]] = 5000 end add('other ten mental 5000 v 1000', {a = rest}, {})
if pilot then conds = {} add('equal', {}, {}) add('ALL NINE 2000 v 1000', {a = all(2000)}, {a = all(1000)}) end
if args[2] == 'war' then conds = {} end
local queue, seed = {}, os.time() % 100000
local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return seed // 65536 % n + 1 end
for i, c in ipairs(conds) do for _ = 1, reps do queue[#queue + 1] = {n = c.name, x = c.x, y = c.y} queue[#queue + 1] = {n = c.name, x = c.x, y = c.y, war = true} end end
for _ = 1, reps do queue[#queue + 1] = {n = 'war dog v dog', x = {war = true}, y = {}} end
for i = #queue, 2, -1 do local j = rnd(i) queue[i], queue[j] = queue[j], queue[i] end
-- one dog
local race for i, cr in ipairs(df.global.world.raws.creatures.all) do if cr.creature_id == 'DOG' then race = i end end
local function prep(u, c, war)
  local at = c.a or {}
  for _, k in ipairs(PH) do local o = u.body.physical_attrs[k] o.value, o.max_value = at[k] or 1000, 5000 end
  for _, k in ipairs(ME) do local o = u.status.current_soul.mental_attrs[k] o.value, o.max_value = at[k] or 1000, 5000 end
  local fat, vol = c.fat or 500000, c.vol or 1
  u.birth_year, u.birth_time = df.global.cur_year - 6, 0
  for k = 0, 2 do u.appearance.body_modifiers[k] = math.floor(100 * vol ^ (1 / 3) + 0.5) end
  local s, base = u.body.size_info, 3000 * vol
  local ratio = (2091 + 0.784 * (c.nomass and 1000 or at.STRENGTH or 1000) + 0.000488 * fat) / 3000
  s.size_base, s.size_cur = math.floor(base), math.floor(base * ratio)
  s.area_base, s.area_cur = math.floor(206 * vol ^ (2 / 3)), math.floor(206 * (vol * ratio) ^ (2 / 3))
  s.length_base, s.length_cur = math.floor(309 * vol ^ (1 / 3)), math.floor(309 * (vol * ratio) ^ (1 / 3))
  u.body.blood_max, u.body.blood_count = math.floor(base), math.floor(base)
  u.appearance.size_modifier = math.floor(vol * 100) u.flags3.size_modifier_computed = true
  u.counters2.stored_fat = fat
  if war or c.war then u.profession, u.profession2 = df.profession.TRAINED_WAR, df.profession.TRAINED_WAR end
end
local keep = {race = a.race, caste = a.caste, team = a.team, tame = a.tame}
local win = {df.global.window_x, df.global.window_y, df.global.window_z, en.fps}
local function mouse(px, py) en.tracking_on, en.mouse_focus = 1, true gps.precise_mouse_x, gps.precise_mouse_y = px, py gps.mouse_x, gps.mouse_y = px // gps.tile_pixel_x, py // gps.tile_pixel_y end
local function click() gui.simulateInput(dfhack.gui.getDFViewscreen(true), '_MOUSE_L') end
local function closemenu() a.open = false for k, v in pairs(keep) do a[k] = v end
  for _ = 1, 3 do if not dfhack.gui.matchFocusString('dwarfmode/DWARF_ARENA/Default') then gui.simulateInput(dfhack.gui.getDFViewscreen(true), 'LEAVESCREEN') end end
  en.tracking_on, en.mouse_focus, gps.mouse_x, gps.mouse_y, gps.precise_mouse_x, gps.precise_mouse_y = 0, false, -1, -1, -1, -1 end
local rounds, done, esc = 0, 0, 0 local r_t, r_p = 0, 0
BL_FIGHT_STOP = false
local function finish(msg) df.global.pause_state = true pcall(closemenu) en.fps = win[4] df.global.window_x, df.global.window_y, df.global.window_z = win[1], win[2], win[3] p((msg or 'ok') .. ' rounds ' .. rounds .. ' fights ' .. done .. ' escapes ' .. esc) p('DONE') f:close() out:close() end
local function safe(fn) return function(...) local ok, e = pcall(fn, ...) if not ok then finish('ERROR ' .. tostring(e)) end end end
local place, fight, start
local TX, TY = 46, 20
start = safe(function()
  if #queue == 0 or BL_FIGHT_STOP or dfhack.filesystem.exists('bl_fight_stop.txt') then finish() return end
  rounds = rounds + 1
  local fs = {} for i, c in ipairs(cells) do local q = table.remove(queue) if not q then break end fs[i] = {c = c, q = q, swap = rnd(2) == 1, u = {}} end
  en.fps = 1000 r_t = os.clock()
  df.global.window_x, df.global.window_y, df.global.window_z = 20, 5, 0
  gui.simulateInput(dfhack.gui.getDFViewscreen(true), 'ARENA_CREATE_CREATURE')
  dfhack.timeout(3, 'frames', safe(function() a.race, a.caste, a.team, a.tame = race, 1, 1, true mouse(151 * gps.tile_pixel_x + 7, 6 * gps.tile_pixel_y + 11) click()
    dfhack.timeout(3, 'frames', safe(function() place(fs, 0, 0) end)) end)) end)
place = safe(function(fs, k, miss)
  if k >= #fs * 2 then closemenu() dfhack.timeout(3, 'frames', safe(function() fight(fs) end)) return end
  local r, side = fs[k // 2 + 1], k % 2 + 1
  a.race, a.caste, a.team, a.tame = race, 1, side, true
  local tw = gps.viewport_zoom_factor * 32 // 128
  local before = df.global.unit_next_id
  mouse((TX - 20) * tw + tw // 2, (TY - 5) * tw + tw // 2) click()
  dfhack.timeout(1, 'frames', safe(function()
    if df.global.unit_next_id == before then if miss > 20 then finish('no unit, focus ' .. table.concat(dfhack.gui.getCurFocus(true), ',')) else place(fs, k, miss + 1) end return end
    local u = df.unit.find(before)
    dfhack.units.teleport(u, xyz2pos(r.c.x + (side == 1 and -1 or 1), r.c.y, Z)) r.u[side] = u
    place(fs, k + 1, 0) end)) end)
fight = safe(function(fs)
  for _, r in ipairs(fs) do prep(r.u[1], r.swap and r.q.y or r.q.x, r.q.war) prep(r.u[2], r.swap and r.q.x or r.q.y, r.q.war) end
  local t0, open = df.global.world.frame_counter, #fs r_p = os.clock()
  en.fps = 1000 df.global.pause_state = false
  local tick tick = safe(function()
    local t = df.global.world.frame_counter - t0 if df.global.pause_state then df.global.pause_state = false end
    for _, r in ipairs(fs) do if not r.done then
      local d1, d2 = dfhack.units.isDead(r.u[1]), dfhack.units.isDead(r.u[2])
      for s = 1, 2 do local u = r.u[s] if not (s == 1 and d1 or s == 2 and d2) and (math.abs(u.pos.x - r.c.x) > 1 or math.abs(u.pos.y - r.c.y) > 1 or u.pos.z ~= Z) then esc = esc + 1 dfhack.units.teleport(u, xyz2pos(r.c.x + (s == 1 and -1 or 1), r.c.y, Z)) end end
      if d1 or d2 or t >= LIMIT or (t >= 700 and open <= 6) then r.done, open, done = true, open - 1, done + 1
        local ix, iy = r.swap and 2 or 1, r.swap and 1 or 2
        local dx, dy = dfhack.units.isDead(r.u[ix]), dfhack.units.isDead(r.u[iy])
        local w = dx and dy and 'both' or dx and 'y' or dy and 'x' or 'none'
        out:write(('%s;%s;%s;%d;%d;%d;%d;%d\n'):format(r.q.n, r.q.war and 'war' or 'normal', w, t, #r.u[ix].body.wounds, #r.u[iy].body.wounds, r.u[ix].body.blood_count * 100 // r.u[ix].body.blood_max, r.u[iy].body.blood_count * 100 // r.u[iy].body.blood_max))
        for s = 1, 2 do if not dfhack.units.isDead(r.u[s]) then r.u[s].animal.vanish_countdown = 2 end end end end end
    if open > 0 then dfhack.timeout(2, 'ticks', tick) return end
    dfhack.timeout(5, 'ticks', safe(function() df.global.pause_state = true out:flush() en.fps = win[4]
      for _, it in ipairs(df.global.world.items.all) do it.flags.garbage_collect = true end
      p(('round %d fights %d left %d ticks %d units active %d items %d escapes %d, placing %.1f s, fighting %.1f s'):format(rounds, done, #queue, t, #df.global.world.units.active, #df.global.world.items.all, esc, r_p - r_t, os.clock() - r_p))
      dfhack.timeout(2, 'frames', start) end)) end)
  tick() end)
df.global.pause_state = true
p('conditions ' .. #conds .. ' fights ' .. #queue .. ' cells ' .. #cells) start()