-- arena only: bl_race_lab short|long MINID REPEATS  many races, every condition changes one factor only
if not dfhack.world.isArena() then qerror('arena only') end
local args = {...}
local long, min, reps = args[1] == 'long', tonumber(args[2]), tonumber(args[3]) or 4
local X0, X1, Z = 95, 141, 4
local LANES = {92}   -- one dog, alone
local HOLD = {{95, 92}}
local GOAL = df.unit_path_goal.WildernessRoamer
local f = io.open('bl_race_lab.txt', 'w')
local function p(s) f:write(s .. '\n') f:flush() end
local PH = {'STRENGTH','AGILITY','TOUGHNESS','ENDURANCE','RECUPERATION','DISEASE_RESISTANCE'}
local ME = {'WILLPOWER','SPATIAL_SENSE','KINESTHETIC_SENSE','FOCUS','ANALYTICAL_ABILITY','CREATIVITY','INTUITION','PATIENCE','MEMORY','LINGUISTIC_ABILITY','MUSICALITY','EMPATHY','SOCIAL_AWARENESS'}
local conds = {}
local function add(name, c) c.name = name c.a = c.a or {} table.insert(conds, c) end
if args[4] == 'x' then
  if long then for _, w in ipairs{100, 1000, 2000, 5000} do add('END 100 WILL ' .. w, {a = {ENDURANCE = 100, WILLPOWER = w}}) end
    add('END 500 WILL 100', {a = {ENDURANCE = 500, WILLPOWER = 100}}) add('END 500 WILL 5000', {a = {ENDURANCE = 500, WILLPOWER = 5000}})
  else add('base', {}) add('STR+AGI 100', {a = {STRENGTH = 100, AGILITY = 100}}) add('STR+AGI 2000', {a = {STRENGTH = 2000, AGILITY = 2000}}) add('STR+AGI 2000 with muscle mass', {a = {STRENGTH = 2000, AGILITY = 2000}, mass = true})
    add('STR+AGI 2700 with muscle mass', {a = {STRENGTH = 2700, AGILITY = 2700}, mass = true}) add('STR+AGI 5000', {a = {STRENGTH = 5000, AGILITY = 5000}}) end
else
add('base', {})
if not long then
  for _, a in ipairs(PH) do add(a .. ' 100', {a = {[a] = 100}}) add(a .. ' 5000', {a = {[a] = 5000}}) end
  for _, a in ipairs(ME) do add(a .. ' 100', {a = {[a] = 100}}) add(a .. ' 5000', {a = {[a] = 5000}}) end
  for _, a in ipairs{'STRENGTH', 'AGILITY'} do for _, v in ipairs{500, 1500, 2000, 3000} do add(a .. ' ' .. v, {a = {[a] = v}}) end end
  for _, v in ipairs{100, 2000, 5000} do add('STRENGTH ' .. v .. ' with muscle mass', {a = {STRENGTH = v}, mass = true}) end
  for _, v in ipairs{0.5, 0.75, 1.5, 2, 3} do add('size x' .. v, {vol = v}) end
  for _, v in ipairs{0, 5, 25, 75, 100} do add('fat ' .. v .. ' % game only', {fat = v * 10000, mass = true}) end
  add('fat 5 % with mod', {fat = 50000, mass = true, a = {AGILITY = 1060, ENDURANCE = 1040}})
  add('fat 100 % with mod', {fat = 1000000, mass = true, a = {AGILITY = 700, ENDURANCE = 800}})
else
  for _, a in ipairs{'ENDURANCE', 'WILLPOWER', 'STRENGTH', 'AGILITY', 'TOUGHNESS', 'RECUPERATION', 'SPATIAL_SENSE', 'KINESTHETIC_SENSE', 'FOCUS', 'PATIENCE'} do add(a .. ' 100', {a = {[a] = 100}}) add(a .. ' 5000', {a = {[a] = 5000}}) end
  add('ENDURANCE 2000', {a = {ENDURANCE = 2000}}) add('WILLPOWER 2000', {a = {WILLPOWER = 2000}})
  add('END+WILL 1800', {a = {ENDURANCE = 1800, WILLPOWER = 1800}}) add('END+WILL 5000', {a = {ENDURANCE = 5000, WILLPOWER = 5000}})
  add('fat 5 % game only', {fat = 50000, mass = true}) add('fat 100 % game only', {fat = 1000000, mass = true})
  add('fat 100 % with mod', {fat = 1000000, mass = true, a = {AGILITY = 700, ENDURANCE = 800}}) add('size x3', {vol = 3}) add('size x0.5', {vol = 0.5})
end
end
local dogs, keep = {}, {}
for _, u in ipairs(df.global.world.units.active) do if dfhack.units.isActive(u) and not dfhack.units.isDead(u) then
  if u.id >= min then if #dogs < #LANES then table.insert(dogs, u) end else table.insert(keep, {u = u, x = u.pos.x, y = u.pos.y, z = u.pos.z}) end end end
if #dogs < #LANES then qerror('need ' .. #LANES .. ' dogs') end
local caste = df.creature_raw.find(dogs[1].race).caste[dogs[1].caste].body_info
local FAST, NORMAL = caste.fastest_gait_index[0], caste.default_gait_index[0]
local function clear(u) while #u.actions > 0 do local a = u.actions[0] u.actions:erase(0) a:delete() end u.path.goal = -1 for _, c in ipairs{'x', 'y', 'z'} do u.path.path[c]:resize(0) end end
local function prep(u, c)
  for _, a in ipairs(PH) do local o = u.body.physical_attrs[a] o.value, o.max_value = c.a[a] or 1000, 5000 end
  local soul = u.status.current_soul
  for _, a in ipairs(ME) do local o = soul.mental_attrs[a] o.value, o.max_value = c.a[a] or 1000, 5000 end
  local fat, vol = c.fat or 500000, c.vol or 1
  u.birth_year, u.birth_time = df.global.cur_year - 6, 0
  local dim = math.floor(100 * vol ^ (1 / 3) + 0.5)
  for k = 0, 2 do u.appearance.body_modifiers[k] = dim end
  local s, base = u.body.size_info, 3000 * vol
  local ratio = (2091 + 0.784 * (c.mass and c.a.STRENGTH or 1000) + 0.000488 * (c.mass and fat or 500000)) / 3000
  s.size_base, s.size_cur = math.floor(base), math.floor(base * ratio)
  s.area_base, s.area_cur = math.floor(206 * vol ^ (2 / 3)), math.floor(206 * (vol * ratio) ^ (2 / 3))
  s.length_base, s.length_cur = math.floor(309 * vol ^ (1 / 3)), math.floor(309 * (vol * ratio) ^ (1 / 3))
  u.body.blood_max, u.body.blood_count = math.floor(base), math.floor(base)
  u.appearance.size_modifier = math.floor(vol * 100)
  u.flags3.size_modifier_computed = true
  local n, m = u.counters2, u.counters
  n.stored_fat, n.exhaustion, n.hunger_timer, n.thirst_timer, n.sleepiness_timer = fat, 0, 0, 0, 0
  m.winded, m.stunned, m.unconscious, m.pain, m.nausea, m.webbed = 0, 0, 0, 0, 0, 0
  u.flags1.on_ground = false u.job.gait_buildup = 0
end
local function gait(u, on) u.status.unit_command_flag.HAVE_COMMAND_GAIT = true u.status.command_gait_index[0] = on and FAST or NORMAL end
local function send(r) local u = r.u
  u.path.goal = GOAL u.path.dest.x, u.path.dest.y, u.path.dest.z = r.to, r.y, Z
  for _, c in ipairs{'x', 'y', 'z'} do u.path.path[c]:resize(0) end
  local st = r.to > u.pos.x and 1 or -1
  for x = u.pos.x + st, r.to, st do u.path.path.x:insert('#', x) u.path.path.y:insert('#', r.y) u.path.path.z:insert('#', Z) end end
local queue, seed = {}, 12345
local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return seed // 65536 % n + 1 end
for i, c in ipairs(conds) do for k = 1, (c.name == 'base' and reps * 4 or reps) do
  table.insert(queue, {c = i, sprint = true}) if not long then table.insert(queue, {c = i, sprint = false}) end end end
for i = #queue, 2, -1 do local j = rnd(i) queue[i], queue[j] = queue[j], queue[i] end
local res, bad, heat, fps, LIMIT = {}, 0, 0, df.global.enabler.fps, long and 1200 or 700
local function mean(l) local s = 0 for _, v in ipairs(l) do s = s + v end return #l > 0 and s / #l or 0 end
local function finish(msg)
  df.global.pause_state = true df.global.enabler.fps = fps for _, u in ipairs(dogs) do gait(u, false) clear(u) end
  p((msg or 'ok') .. ' heats ' .. heat .. ' repeated ' .. bad)
  for i, c in ipairs(conds) do for _, sp in ipairs(long and {true} or {true, false}) do local l = res[i .. tostring(sp)] or {}
    local t, lo, hi, e, x = {}, 1e9, 0, {}, {} for _, r in ipairs(l) do t[#t + 1] = r.t lo, hi = math.min(lo, r.t), math.max(hi, r.t) e[#e + 1] = r.e x[#x + 1] = r.down or LIMIT end
    if #l > 0 then p(('%s;%s;n=%d;%s=%.1f;min=%d;max=%d;exhaustion=%.0f%s'):format(c.name, sp and 'sprint' or 'walk', #l, long and 'tiles' or 'ticks', mean(t), lo, hi, mean(e), long and (';down_at=%.0f;at500=%.0f'):format(mean(x), mean((function() local q = {} for _, r in ipairs(l) do q[#q + 1] = r.h or 0 end return q end)())) or '')) end end end
  p('DONE') f:close() end
local start
local function run_heat(rs) local t0 = df.global.world.frame_counter
  local function tick() local t = df.global.world.frame_counter - t0
    if dfhack.units.isDead(rs[1].u) then finish('ERROR dog died') return end
    local ok, e = pcall(function() local open = false
      for _, k in ipairs(keep) do clear(k.u) if k.u.pos.x ~= k.x or k.u.pos.y ~= k.y then dfhack.units.teleport(k.u, xyz2pos(k.x, k.y, k.z)) end end
      for i, r in ipairs(rs) do local u = r.u
        if r.t then clear(u) if u.pos.x ~= HOLD[i][1] or u.pos.y ~= HOLD[i][2] then dfhack.units.teleport(u, xyz2pos(HOLD[i][1], HOLD[i][2], Z)) end
        else
          if u.pos.x ~= r.last then r.dist = r.dist + math.abs(u.pos.x - r.last) r.last = u.pos.x end
          if long then
            if not r.h and t >= 500 then r.h = r.dist end
            if not r.down and (u.flags1.on_ground or u.counters.unconscious > 0) then r.down = t end
            if t >= LIMIT then r.t, r.e = r.dist, u.counters2.exhaustion gait(u, false) elseif (r.to == X1 and u.pos.x >= X1) or (r.to == X0 and u.pos.x <= X0) then r.to = r.to == X1 and X0 or X1 send(r) end
          elseif u.pos.x >= X1 or t >= LIMIT then r.t, r.e = t, u.counters2.exhaustion gait(u, false) end
          if not r.t then open = true if u.path.goal ~= GOAL or #u.path.path.x == 0 then send(r) end end
        end end
      if open then dfhack.timeout(1, 'ticks', tick) if df.global.pause_state then df.global.pause_state = false end return end
      df.global.pause_state = true
      for _, r in ipairs(rs) do if #r.u.body.wounds > 0 then bad = bad + 1 dfhack.run_script('full-heal', '-unit', tostring(r.u.id)) table.insert(queue, r.q)
        else local k = r.q.c .. tostring(r.q.sprint) res[k] = res[k] or {} table.insert(res[k], r) end end
      heat = heat + 1 if heat % 50 == 0 then p('heat ' .. heat .. ' left ' .. #queue .. ' repeated ' .. bad) end
      dfhack.timeout(1, 'frames', start) end)
    if not ok then finish('ERROR ' .. tostring(e)) end end
  df.global.pause_state = false dfhack.timeout(1, 'ticks', tick) end
start = function() local ok, e = pcall(function()
  if #queue == 0 or bad > 200 then finish() return end
  local rs, shift = {}, rnd(#dogs)
  for i, y in ipairs(LANES) do local q = table.remove(queue) if not q then break end
    local u = dogs[(i + shift) % #dogs + 1]
    clear(u) prep(u, conds[q.c]) dfhack.units.teleport(u, xyz2pos(X0, y, Z)) gait(u, q.sprint)
    local r = {u = u, y = y, q = q, to = X1, last = X0, dist = 0} send(r) table.insert(rs, r) end
  -- dogs without a run wait far away
  for i = #rs + 1, #dogs do table.insert(rs, {u = dogs[(i + shift) % #dogs + 1], idle = true, t = 0, q = nil}) end
  for i = #rs, 1, -1 do if rs[i].idle then clear(rs[i].u) dfhack.units.teleport(rs[i].u, xyz2pos(HOLD[i][1], HOLD[i][2], Z)) table.remove(rs, i) end end
  run_heat(rs) end) if not ok then finish('ERROR ' .. tostring(e)) end end
for _, u in ipairs(dogs) do u.enemy.combat_side_id = 1 if #u.body.wounds > 0 then dfhack.run_script('full-heal', '-unit', tostring(u.id)) end end
df.global.enabler.fps = 1000 p('conditions ' .. #conds .. ' runs ' .. #queue) start()