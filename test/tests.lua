local env = dofile_harness
local t = env.TEST
local fails = 0
local function check(name, cond) if not cond then fails = fails + 1; print('FAIL ' .. name) end end
-- litters
check('litter A', t.litter_letter(1) == 'A'); check('litter Z', t.litter_letter(26) == 'Z'); check('litter AA', t.litter_letter(27) == 'AA'); check('litter AZ', t.litter_letter(52) == 'AZ')
-- text
check('T plain', t.T('on') == 'On')
check('T format', t.T('details_inbreeding', t.decimal(25, 1)) == 'Inbreeding: 25.0%')
check('decimal', t.decimal(12.5, 1) == '12.5' and t.decimal(0.05, 1) == '0.1' and t.decimal(7, 0) == '7' and t.decimal(-1.25, 2) == '-1.25')
check('T percent', t.T('set_defects_help', 35):find('35 %%') ~= nil)
check('T missing key', t.T('nope') == '<nope>')
check('birth 1', t.birth_text('Puppy', {{a='STRENGTH', above_max=false, weight=1}}, {physical={}, mental={}, inbred=false}) == 'A remarkably strong Puppy was born!')
check('birth 2 sickly', t.birth_text('Puppy', {{a='STRENGTH', above_max=true, weight=1},{a='AGILITY', above_max=false, weight=2}}, {physical={'TOUGHNESS'}, mental={}, inbred=false}) == 'An exceptionally strong and agile but sickly Puppy was born (poor toughness)!')
check('birth 3', t.birth_text('Puppy', {{a='STRENGTH', above_max=false, weight=3},{a='AGILITY', above_max=false, weight=2},{a='FOCUS', above_max=false, weight=1}}, {physical={}, mental={}, inbred=false}) == 'A remarkably strong, agile and more Puppy was born!')
check('birth sickly only', t.birth_text('Puppy', {}, {physical={'AGILITY'}, mental={}, inbred=false}) == 'A sickly Puppy was born (poor agility).')
check('birth dull only', t.birth_text('Cub', {}, {physical={}, mental={'SPATIAL_SENSE'}, inbred=false}) == 'A dull Cub was born (poor spatial sense).')
check('birth both', t.birth_text('Cub', {}, {physical={'AGILITY'}, mental={'SPATIAL_SENSE'}, inbred=false}) == 'A sickly and dull Cub was born (poor agility, spatial sense).')
check('birth inbred', t.birth_text('Cub', {}, {physical={}, mental={}, inbred=true}) == 'A sickly Cub was born (inbred).')
check('birth more', t.birth_text('Cub', {}, {physical={'AGILITY','STRENGTH','TOUGHNESS'}, mental={}, inbred=true}) == 'A sickly Cub was born (poor agility, strength and more, inbred).')
check('birth remarkable dull', t.birth_text('Cub', {{a='STRENGTH', above_max=false, weight=1}}, {physical={}, mental={'SPATIAL_SENSE'}, inbred=false}) == 'A remarkably strong but dull Cub was born (poor spatial sense)!')
check('birth none', t.birth_text('Puppy', {}, {physical={}, mental={}, inbred=false}) == nil)
-- positional placeholders
env.TEST_FMT = nil
-- wrap
local lines = t.wrap_lines('aaa bbb ccc ddd', 7)
check('wrap', #lines == 2 and lines[1] == 'aaa bbb' and lines[2] == 'ccc ddd')
local l2 = t.wrap_lines(' = x y', 10, 4)
check('wrap lead', l2[1] == ' = x' and l2[2] == 'y')
-- genetics
env.state = t.default_state()
local r = {[0] = 400, 700, 900, 1000, 1100, 1300, 1600}
for _, v in ipairs{400, 700, 1000, 1300, 1600} do
  local g = t.genes_for_value(v, r)
  local back = t.value_from_genes(g, r)
  check('roundtrip ' .. v, math.abs(back - v) <= 61 and #g == 10)
end
check('defects count', t.expressed_defects('dd0d1d1100') == 1)
local p, s = t.prime_counts('ss1s0011ss')
check('prime counts', p == 2 and s == 1)
local v, hi = t.genetic_value('ssssssssss', r)
check('prime above max', v > 1600 and hi == 5000)
local vd = t.genetic_value('dddddddddd', r)
check('defect bounded', vd >= 400)
local child = t.cross('1111111111', '0000000000')
check('cross len', #child == 10)
-- inbreeding: full siblings 25 %, half siblings 12.5 %
env.state.children = {['10'] = {mother = 1, father = 2}, ['11'] = {mother = 1, father = 2}, ['12'] = {mother = 1, father = 3}}
check('coi siblings', math.abs(t.inbreeding_coefficient(10, 11) - 0.25) < 1e-9)
check('coi half', math.abs(t.inbreeding_coefficient(10, 12) - 0.125) < 1e-9)
env.state.children['13'] = {mother = 1, father = 10}
check('coi parent-child', math.abs(t.inbreeding_coefficient(1, 10) - 0.25) < 1e-9)
check('generation', t.generation_of(13) == 2)
-- migration of old data
local old = {children = {['5'] = {coi = 0.25}}, inzucht = 'defects', details = true}
t.migrate_state(old)
check('migrate coi', old.children['5'].coi_e4 == 2500 and old.children['5'].coi == nil)
check('migrate inzucht', old.inzucht == 'off')
check('migrate details', old.details == 'always')
check('migrate format', old.format == 2)
local again = {children = {['5'] = {coi_e4 = 2500}}, details = 'skill'}
t.migrate_state(again); check('migrate idempotent', again.children['5'].coi_e4 == 2500 and again.details == 'skill')
local fl = {a = 0.25, b = 2.0, c = {d = 1.6}}
t.round_floats(fl, 0)
check('round', fl.a == 0 and math.type(fl.b) == 'integer' and fl.c.d == 2)
-- settings defaults
env.state = t.default_state()
check('details default', t.details_mode() == 'skill')
env.state.details = 'weird'; check('details invalid', t.details_mode() == 'skill')
check('defects default', t.defects_on() == true)
check('mental default off', t.mental_shown() == false)
env.state.show_mental = true; check('mental on', t.mental_shown() == true)
check('mental order', t.MENTAL[1] == 'WILLPOWER' and #t.MENTAL == 13)
-- daughters' litters of a male: young of his daughters, grouped by litter
env.state = t.default_state()
env.state.children = {
  ['10'] = {mother = 1, father = 5, wurf = 'A'},   -- daughter 10 of male 5
  ['11'] = {mother = 1, father = 5, wurf = 'A'},   -- daughter 11 of male 5
  ['12'] = {mother = 2, father = 6, wurf = 'A'},   -- not his
  ['20'] = {mother = 10, father = 7, wurf = 'A'}, ['21'] = {mother = 10, father = 7, wurf = 'A'},
  ['22'] = {mother = 10, father = 7, wurf = 'B'},
  ['23'] = {mother = 11, father = 7, wurf = 'A'}, ['24'] = {mother = 11, father = 7, wurf = 'A'},
  ['25'] = {mother = 11, father = 7, wurf = 'A'},
  ['30'] = {mother = 12, father = 7, wurf = 'A'},
}
local dlo, dhi, dsum, dn = env.daughter_litter_stats(5)
check('daughters litters', dlo == 1 and dhi == 3 and dsum == 6 and dn == 3)
local _, _, _, none = env.daughter_litter_stats(6)
check('daughters none', none == 1)   -- 12 has one litter of one
local _, _, _, zero = env.daughter_litter_stats(99)
check('daughters zero', zero == 0)
-- nickname modes and breeding programme
env.state = t.default_state()
check('nick default programme', env.nick_mode() == 'programme')
env.state.namen = true; check('nick old on', env.nick_mode() == 'all')
env.state.namen = false; check('nick old off', env.nick_mode() == 'off')
env.state.nick_mode = 'all'; check('nick new wins', env.nick_mode() == 'all')
env.state = t.default_state()
do
  env.df.global = env.df.global or {}
  env.df.global.world = env.df.global.world or {}
  local saved_raws = env.df.global.world.raws
  env.df.global.world.raws = {creatures = {all = {[7] = {creature_id = 'DOG'}, [8] = {creature_id = 'CAT'}}}}
  check('prog off', env.in_programme(7) == false and env.nicknames_for(7) == false)
  env.set_programme(7, true)
  check('prog on', env.in_programme(7) and env.state.programme.DOG == true and not env.in_programme(8))
  check('nick for programme', env.nicknames_for(7) and not env.nicknames_for(8))
  env.state.nick_mode = 'all'; check('nick for all', env.nicknames_for(8))
  env.state.nick_mode = 'off'; check('nick for none', not env.nicknames_for(7))
  env.set_programme(7, false); check('prog removed', env.state.programme.DOG == nil)
  env.set_auto_sort(7, true); check('auto on', env.auto_sort_on(7) and not env.auto_sort_on(8))
  env.df.global.world.raws = saved_raws
end
env.state = t.default_state()

-- egg protection: in skill mode only with a Proficient keeper (no citizens here)
env.dfhack.getTickCount = env.dfhack.getTickCount or function() return 0 end
env.df.job_skill = env.df.job_skill or {ANIMALTRAIN = 0, ANIMALCARE = 1}
env.df.global = env.df.global or {}
env.df.global.world = env.df.global.world or {}
env.df.global.world.units = env.df.global.world.units or {active = {}}
env.state = t.default_state()
check('eggs skill no keeper', env.eggs_protected() == false)
env.state.details = 'always'; check('eggs always', env.eggs_protected() == true)
env.state.details = 'off'; check('eggs details off', env.eggs_protected() == true)
env.state.protect_eggs = false; check('eggs setting off', env.eggs_protected() == false)
env.state = t.default_state()

-- size genes
env.state = t.default_state()
local R = {[0] = 90, 95, 98, 100, 102, 105, 110}
local function mk_raw(id) return {creature_id = id, caste = {[0] = {body_appearance_modifiers = {
  {modifier = {type = 0, ranges = R}}, {modifier = {type = 1, ranges = R}}, {modifier = {type = 2, ranges = R}}, {modifier = {type = 9, ranges = R}}}}}} end
local raws = {[1] = mk_raw('DOG'), [2] = mk_raw('GIANT_GRIZZLY_BEAR')}
env.df.creature_raw = {find = function(r) return raws[r] end}
env.df.appearance_modifier_type = {[0] = 'HEIGHT', [1] = 'BROADNESS', [2] = 'LENGTH', [9] = 'NOSE_LENGTH'}
check('size dims', #env.size_dims(1, 0) == 3)
check('giant species', env.is_giant_species(2) and not env.is_giant_species(1))
check('size avg', env.size_value('1010101010', R, 1) == 100)
check('size natural max', env.size_value('1111111111', R, 1) == 110 and env.size_value('0000000000', R, 1) == 90)
check('size carrier clamped', env.size_value('s111111111', R, 1) == 110)
check('size 1 giant pair strong', env.size_value('ss11111111', R, 1) == 114)
check('size cap', env.size_value('ssssssssss', R, 1) == 144)
check('size giant species cap', env.size_value('ssssssssss', R, 2) == 114 and env.size_value('ss11111111', R, 2) == 112)
check('size stunting', env.size_value('dd10101010', R, 1) == 94 and env.size_value('dddddddddd', R, 1) == 69)
local vol = env.size_volume('ss11111111', 1, 0)
check('size volume', math.abs(vol - 1.14 ^ 3) < 0.01)
env.state.riesen = false
check('giants off', env.size_value('ssssssssss', R, 1) == 110 and env.size_value('dddddddddd', R, 1) == 90)
env.state.riesen = nil
env.state.riesen_arten = false
check('giant species off', env.size_value('ssssssssss', R, 2) == 110 and env.size_value('ssssssssss', R, 1) == 144)
env.state.riesen_arten = nil
local dd_found = false
for _ = 1, 2000 do
  local g = env.founder_trait_genes(0, true)
  local strong = 0
  for i = 1, 10 do if g:sub(i, i) == '1' then strong = strong + 1 end end
  if strong ~= 5 or #g ~= 10 then dd_found = true end
  for i = 1, 9, 2 do if g:sub(i, i) == 'd' and g:sub(i + 1, i + 1) == 'd' then dd_found = true end end
end
check('founder genes: 5 strong, no defect pair', not dd_found)
env.dfhack.units = {isDead = function() return false end}
local big = {id = 50, race = 1, caste = 0, appearance = {body_modifiers = {110, 110, 110, 100}}}
local g50 = env.trait_genes(big, 50, 'size')
check('founder from size', g50 and not g50:find('0') and env.state.merkmale['50'].size == g50)
local small = {id = 51, race = 1, caste = 0, appearance = {body_modifiers = {90, 90, 90, 100}}}
local g51 = env.trait_genes(small, 51, 'size')
check('founder small', g51 and not g51:find('1'))
check('trait genes saved', select(2, env.trait_genes(big, 50, 'size')) == false)
local child = {id = 52, race = 1, caste = 0, appearance = {body_modifiers = {100, 100, 100, 77}}}
env.inherit_size(child, big, 50, small, 51)
local cg = env.state.merkmale['52'].size
check('child size genes', #cg == 10)
check('child size written', child.appearance.body_modifiers[1] >= 95 and child.appearance.body_modifiers[1] <= 105 and child.appearance.body_modifiers[4] == 77)
env.state.mode = 'blend'
local child2 = {id = 53, race = 1, caste = 0, appearance = {body_modifiers = {100, 100, 100, 77}}}
env.inherit_size(child2, big, 50, small, 51)
check('blend: no size genes', env.state.merkmale['53'] == nil and child2.appearance.body_modifiers[1] == 100)
env.state.mode = nil

-- fresh blood, depth, origin
env.state = t.default_state()
env.state.herkunft['1'] = 'wild'; env.state.herkunft['3'] = 'gekauft'
local ru = {pos = {x = 0, y = 0, z = 0}}
local r1 = env.mutation_rates(ru, 1, 2, 0, nil, 'L1')
check('fresh wild', r1.prime == 3 and r1.giant == 3 and r1.defect == 1 and r1.flip == 1)
check('fresh same litter', env.mutation_rates(ru, 1, 2, 0, nil, 'L1').prime == 3 and env.state.frisch['1'].n == 1)
check('fresh bought', env.mutation_rates(ru, 3, 2, 0, nil, 'B1').prime == 1.5)
check('fresh related', env.mutation_rates(ru, 1, 2, 0.25, nil, 'L2').prime == 1 and env.state.frisch['1'].n == 1)
local fades = {}
for i = 2, 6 do fades[i] = env.mutation_rates(ru, 1, 2, 0, nil, 'L' .. (i + 10)).prime end
check('fresh fade wild', fades[2] == 3 and fades[3] == 3 and fades[4] == 2 and fades[5] == 1.5 and fades[6] == 1)
for i = 2, 5 do fades[i] = env.mutation_rates(ru, 3, 2, 0, nil, 'B' .. i).prime end
check('fresh fade bought', fades[4] == 1.25 and fades[5] == 1.125)
local r3 = env.mutation_rates(ru, 7, 2, 0, 2, 'X')
check('depth cavern 3', r3.flip == 2 and r3.defect == 2 and r3.prime == 2)
env.state.herkunft['8'] = 'wild'
check('depth and fresh', env.mutation_rates(ru, 8, 2, 0, 2, 'Y').prime == 6)
check('depth underworld', env.mutation_rates(ru, 5, 6, 0, 4).defect == 6)
check('cross rates prime', t.cross('1111111111', '1111111111', false, true, {prime = 1e6, flip = 0}) == 'ssssssssss')
check('cross rates none', t.cross('1111111111', '1111111111', false, false, {prime = 1e6, flip = 0}) == '1111111111')
local fort, tame = false, false
env.dfhack.units.isFortControlled = function() return fort end
env.dfhack.units.isTame = function() return tame end
local wu = {id = 70, civ_id = -1, flags1 = {}}
check('origin seen wild', env.watch_origin(wu) and env.state.gesehen['70'] == 'w')
check('origin nothing new', not env.watch_origin(wu))
fort, tame = true, true
check('origin tamed', env.watch_origin(wu) and env.state.herkunft['70'] == 'wild' and env.state.gesehen['70'] == nil)
fort, tame = false, true
local mu = {id = 71, civ_id = 13, flags1 = {forest = true}}
check('origin goods', env.watch_origin(mu) and env.state.gesehen['71'] == 'h')
fort = true
check('origin bought', env.watch_origin(mu) and env.state.herkunft['71'] == 'gekauft')
local born = {id = 72, civ_id = 13, flags1 = {}}
check('origin bred here', not env.watch_origin(born) and env.state.herkunft['72'] == nil)

-- metabolism
env.state = t.default_state()
local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end
local ms = env.metabolism_of('0000000000')
check('meta all slow', near(ms.m, 80) and near(ms.target, 750000) and near(ms.food, 0.8) and ms.neutral == 500000)
local mf = env.metabolism_of('1111111111')
check('meta all fast', near(mf.m, 120) and near(mf.target, 350000) and near(mf.food, 1.2))
local mp = env.metabolism_of('ss11111111')
check('meta prime pair', near(mp.m, 126) and near(mp.target, 305000) and near(mp.food, 1.008) and mp.neutral == 650000)
local md = env.metabolism_of('dd00000000')
check('meta defect pair', near(md.m, 70.4) and near(md.target, 870000) and near(md.food, 0.8448) and md.neutral == 420000)
check('meta cap', env.metabolism_of('dddd000000').target == 900000)
env.state.supergene = false
check('meta prime off', near(env.metabolism_of('ss11111111').m, 120))
env.state.supergene = nil
local fe = env.fat_effect(750000, 500000, 750000)
check('fat effect fat', fe.a == -21 and fe.e == -14 and fe.r == 0)
fe = env.fat_effect(350000, 500000, 350000)
check('fat effect lean', fe.a == 5 and fe.e == 3 and fe.r == 0 and fe.t == 0)
fe = env.fat_effect(500000, 500000, 500000)
check('fat effect neutral', fe.a == 0 and fe.e == 0)
fe = env.fat_effect(1000000, 500000, 500000)
check('fat effect max fat', fe.a == -30 and fe.e == -20)
fe = env.fat_effect(50000, 500000, 470000)
check('fat effect underfed', fe.a == 6 and fe.e == 4 and fe.r == -21 and fe.d == -21 and fe.t == -9)
fe = env.fat_effect(0, 500000, 470000)
check('fat effect starving', fe.r == -25 and fe.d == -25 and fe.t == -10)
fe = env.fat_effect(360000, 500000, 470000)
check('fat effect grace', fe.r == 0 and fe.t == 0)
local function ap(f, t, m) local a, b = env.appetite(f, t, m) return a, b end
check('appetite at target', ap(500000, 500000) == 1)
local f1, s1 = ap(50000, 500000)
check('appetite max', near(f1, 1.7) and near(s1, 1.7) and near(ap(0, 500000), 1.7))
check('appetite half', near(ap(275000, 500000), 1.35))
check('appetite prime pair', near(ap(50000, 500000, {prime = 1, prime_single = 0}), 1.49))
check('appetite prime gene', near(ap(50000, 500000, {prime = 0, prime_single = 1}), 1.63))
check('appetite 2 prime pairs', near(ap(50000, 500000, {prime = 2, prime_single = 0}), 1.343))
local f2, s2 = ap(950000, 500000)
check('appetite hold back', near(f2, 0.5) and near(s2, 1.7) and near(ap(725000, 500000), 0.75))
local f3, s3 = ap(950000, 500000, {prime = 0, prime_single = 0, defect = 1, defect_single = 0})
check('appetite defect pair', near(f3, 0.65) and near(s3, 1.19))
local f4, s4 = ap(950000, 500000, {prime = 0, prime_single = 0, defect = 2, defect_single = 1})
check('appetite 2 defect pairs + gene', near(f4, 1 - 0.5 * 0.441, 1e-6) and near(s4, 1.7 * 0.441, 1e-6))
local f5, s5 = ap(510000, 500000, {prime = 0, prime_single = 0, defect = 1, defect_single = 0})
check('appetite defect near target', f5 > 0.99 and near(s5, (1 + 0.7 * 10000 / 450000) * 0.7))
local obj = {value = 1000, max_value = 2000}
env.scale_attribute(obj, 0, 10)
check('scale up', obj.value == 1100 and obj.max_value == 2200)
env.scale_attribute(obj, 10, 0)
check('scale back', obj.value == 1000 and obj.max_value == 2000)

-- wool
env.state = t.default_state()
local wa = env.wool_of('1010101010')
check('wool average', near(wa.rate, 1) and wa.extra == 0 and not wa.hairless)
check('wool all strong / weak', near(env.wool_of('1111111111').rate, 1.25) and near(env.wool_of('0000000000').rate, 0.8))
local wp = env.wool_of('ss11111111')
check('wool prime pair', near(wp.rate, 1.5) and wp.extra == 2)
local w5 = env.wool_of('ssssssssss')
check('wool 5 prime pairs', near(w5.rate, 1.25 * 1.2 ^ 5) and w5.extra == 20 and math.floor(300 / w5.rate) == 96)
check('wool defect pair', near(env.wool_of('dd10101010').rate, 0.48))
check('wool hairless', env.wool_of('dddd101010').hairless and not env.wool_of('dd10101010').hairless)
raws[3] = {creature_id = 'SHEEP', tissue = {}, caste = {[0] = {body_appearance_modifiers = {},
  bp_appearance = {modifier_idx = {0, 0}, modifiers = {[0] = {modifier = {growth_rate = 1}}}},
  shearable_tissue_layer = {{length = 300, bp_modifiers_idx = {1, 2}}}, body_info = {body_parts = {}}}}}
raws[33] = {creature_id = 'DOG', tissue = {}, caste = {[0] = {body_appearance_modifiers = {},
  bp_appearance = {modifier_idx = {0}, modifiers = {[0] = {modifier = {growth_rate = 0}}}},
  shearable_tissue_layer = {{length = 300, bp_modifiers_idx = {1}}}, body_info = {body_parts = {}}}}}
check('wool layer only if it grows', env.wool_layer(3, 0) ~= nil and env.wool_layer(33, 0) == nil)
local sheep = {id = 80, race = 3, caste = 0, appearance = {bp_modifiers = {100, 100}}, body = {components = {layer_status = {}}}}
env.state.merkmale['80'] = {wool = '1111111111'}
for _ = 1, 4 do env.wool_day(sheep) end
check('wool day fast', sheep.appearance.bp_modifiers[1] == 101 and sheep.appearance.bp_modifiers[2] == 101)
env.state.merkmale['80'] = {wool = 'dd10101010'}
for _ = 1, 2 do env.wool_day(sheep) end
check('wool day slow', sheep.appearance.bp_modifiers[1] == 100)
env.state.merkmale['80'] = {wool = 'dddd101010'}
env.wool_day(sheep)
check('wool day hairless', sheep.appearance.bp_modifiers[1] == 0 and env.state.kahl['80'] == true)
check('wool founder', env.trait_genes(sheep, 81, 'wool') ~= nil)

-- fertility (roadmap phase 6 case tables)
env.state = t.default_state()
local function dist(f, lo, hi, rare, eggs, n)
  local c = {}
  for _ = 1, n or 20000 do local k = env.roll_offspring(f, lo, hi, rare, eggs) c[k] = (c[k] or 0) + 1 end
  for k, v in pairs(c) do c[k] = v / (n or 20000) end
  return c
end
local function F(s, prime, defect, single) return {s = s, prime = prime or 0, defect = defect or 0, prime_single = single or 0, infertile = (defect or 0) >= 2} end
local d = dist(F(0), 1, 3) check('fert all weak', d[1] == 1)
d = dist(F(5), 1, 3) check('fert average', near(d[1], 1/3, 0.02) and near(d[2], 1/3, 0.02) and near(d[3], 1/3, 0.02))
d = dist(F(10), 1, 3) check('fert all strong', d[3] == 1)
d = dist(F(10, 1), 1, 3) check('fert strong + 1 prime pair', near(d[3], 0.7, 0.02) and near(d[4], 0.3, 0.02))
d = dist(F(10, 2), 1, 3) check('fert strong + 2', d[4] == 1)
d = dist(F(10, 3), 1, 3) check('fert strong + 3', near(d[5], 0.5, 0.02) and near(d[6], 0.5, 0.02))
d = dist(F(10, 4), 1, 3) check('fert strong + 4', near(d[8], 0.2, 0.02) and near(d[9], 0.8, 0.02))
d = dist(F(10, 5), 1, 3) check('fert 5 pairs', d[16] == 1)
d = dist(F(10, 0, 0, 1), 1, 3) check('fert single prime gene', near(d[3], 0.9, 0.02) and near(d[4], 0.1, 0.02))
d = dist(F(4, 0, 1), 1, 3) check('fert 1 defect pair', near(d[1], 0.61, 0.02) and near(d[2], 0.29, 0.02) and near(d[3], 0.09, 0.02))
check('fert infertile', env.roll_offspring(F(4, 0, 2), 1, 3) == 0)
d = dist(F(5), 1, 3, true) check('fert rare average', (d[2] or 0) < 0.01 and d[1] > 0.99)
d = dist(F(10), 1, 3, true) check('fert rare all strong twins', d[2] == 1)
d = dist(F(8), 1, 3, true) check('fert rare s8', near(d[2] or 0, 0.36, 0.02))
d = dist(F(10, 1), 1, 3, true) check('fert rare prime lifts', near(d[3], 0.7, 0.02))
d = dist(F(10, 3), 4, 15, false, true) check('fert chicken', near(d[26], 0.125, 0.02) and near(d[27], 0.875, 0.02))
d = dist(F(10, 5), 4, 15, false, true) check('fert chicken cap', d[37] == 1)
check('fert expected', near(env.expected_offspring(F(5), 1, 3), 2) and near(env.expected_offspring(F(10, 1), 1, 3), 3.3))
env.dfhack.world = {ReadCurrentYear = function() return 9 end, ReadCurrentTick = function() return 1000 end}
env.state.merkmale['90'] = {fert = 'dddd101010'}
check('infertile genes', env.is_infertile(90) and not env.is_infertile(91))
local mom = {id = 91, pregnancy_timer = 5000}
check('infertile father ends pregnancy', env.check_infertile_mating(mom, 90) and mom.pregnancy_timer == 0
  and env.state.fehl['91'].n == 1 and env.state.fehl['91'].p == 90 and env.state.fehl['90'].n == 1)
local mom2 = {id = 92, pregnancy_timer = 5000}
check('fertile pair untouched', not env.check_infertile_mating(mom2, 93) and mom2.pregnancy_timer == 5000)
-- fat scale: 10 cells, natural level 50 % -> white blocks on cells 4 and 5
local function scale(fat, target)
  env.fat_now_shown = false
  local out = {}
  for _, tk in ipairs(env.fat_scale_tokens(fat, target, 10)) do
    for _ = 1, #tk.text // #tk.glyph do table.insert(out, tk.pen == 'WHITE' and 'W' or tk.pen == 'LIGHTBLUE' and 'B' or '-') end
  end
  return table.concat(out), env.fat_now_shown
end
local sc, shown = scale(520000, 500000) check('fat scale on level', sc == '----WW----' and not shown)
sc, shown = scale(430000, 500000) check('fat scale close below', sc == '----BW----' and shown)
sc = scale(570000, 500000) check('fat scale close above', sc == '----WB----')
sc = scale(120000, 500000) check('fat scale far below', sc == '-B--WW----')
sc = scale(1000000, 500000) check('fat scale full', sc == '----WW---B')
-- saved text: the big tables are encoded once and reused until marked changed
do
  local encoded = 0   -- records encoded (the tables given to json_of)
  local real = env.json_of
  env.json_of = function(v)
    if type(v) == 'table' and (v.p or v.mother) then encoded = encoded + 1 end
    return real(v)
  end
  local function count(f) encoded = 0; return f(), encoded end
  env.big_changed()
  local gen, kids = env.state.gen, env.state.children
  for i = 501, 510 do gen[tostring(i)] = {p = {STRENGTH = '1010101010'}, m = {}}; kids[tostring(i)] = {mother = 1, father = 2} end
  local a, n1 = count(env.encode_state)
  local b, n2 = count(env.encode_state)
  check('save cache reused', a == b and n1 == 20 and n2 == 0)
  env.state.fett_mod['501'] = {a = -5}
  local c, n3 = count(env.encode_state)
  check('save small change without big encode', c ~= b and c:find('"501":{"a":-5}', 1, true) and n3 == 0)
  gen['511'] = {p = {STRENGTH = '0101010101'}, m = {}}
  gen['502'] = {p = {STRENGTH = '0000000000'}, m = {}}
  local d, n4 = count(env.encode_state)
  check('save new and replaced records found', n4 == 2 and d:find('"511":{', 1, true) ~= nil and d:find('0000000000', 1, true) ~= nil)
  gen['511'] = nil
  local e1, n5 = count(env.encode_state)
  check('save removed record gone', n5 == 0 and not e1:find('"511"', 1, true))
  gen['503'] = nil gen['512'] = {p = {STRENGTH = '1111111111'}, m = {}}   -- same count as before
  local e2 = count(env.encode_state)
  check('save swap found', not e2:find('"503":{"p"', 1, true) and not e2:find('"503":{"m"', 1, true) and e2:find('"512":{', 1, true) ~= nil)
  kids['505'].mother = 77
  env.big_changed('children', '505')
  local e3, n6 = count(env.encode_state)
  check('save marked record re-encoded alone', n6 == 1 and e3:find('"mother":77', 1, true) ~= nil)
  env.big_changed('children')
  local _, n7 = count(env.encode_state)
  check('save marked table re-encoded', n7 == 10)
  env.big_changed('nothing', 'x')
  check('save is one object', d:sub(1, 1) == '{' and d:sub(-1) == '}')
  -- a fraction in the state is rounded and still written by the fast
  -- encoder; only a shape it does not know goes to DFHack's encoder
  local general = 0
  local jsonmod = env.require('json')
  local old_encode = jsonmod.encode
  jsonmod.encode = function(v) general = general + 1; return type(v) == 'table' and '{"general":1}' or tostring(v) end
  env.state.grass_hist = {['9'] = {{d = 1, a = 5, n = 2.5}}}
  local e = env.encode_state()
  check('save fraction rounded', general == 0 and e:find('"grass_hist":{"9":[{', 1, true) ~= nil
    and math.type(env.state.grass_hist['9'][1].n) == 'integer' and env.state.grass_hist['9'][1].n == 3)
  env.state.grass_hist = {[5] = 'number key'}
  e = env.encode_state()
  check('save odd shape via general encoder', general == 1 and e:find('"grass_hist":{"general":1}', 1, true) ~= nil)
  jsonmod.encode = old_encode
  env.state.grass_hist = nil
  env.json_of = real
  for i = 501, 512 do gen[tostring(i)] = nil kids[tostring(i)] = nil end
  env.state.fett_mod['501'] = nil
  env.big_changed()
end
local dev = {wolle = {['5'] = 300}}
t.migrate_state(dev) check('migrate dev wool table', dev.wolle == nil)
local keep = {wolle = false} t.migrate_state(keep) check('migrate wool setting kept', keep.wolle == false)
local newer = {format = 7} t.migrate_state(newer) check('migrate keeps newer format', newer.format == 7)
-- help texts with colours: pieces, wrapping, list indent
do
  local toks = env.rich_wrap('{g}green{/} word, {r}red{/}.|- a list item that wraps here', 14)
  local lines, cur = {}, ''
  local pens = {}
  for _, tk in ipairs(toks) do
    if tk == env.NEWLINE then table.insert(lines, cur) cur = ''
    elseif type(tk) == 'table' then cur = cur .. tk.text pens[tk.text] = tk.pen
    else cur = cur .. tk end
  end
  table.insert(lines, cur)
  check('rich colours', pens.green == 'LIGHTGREEN' and pens.red == 'LIGHTRED' and pens['word,'] == 'WHITE')
  check('rich lines', lines[1] == 'green word,' and lines[2] == 'red.' and lines[3] == '- a list item' and lines[4] == '  that wraps' and lines[5] == '  here')
  local nb = env.rich_wrap('order ({k}g{/}~switches) here', 12)
  local first = ''
  for _, tk in ipairs(nb) do if tk == env.NEWLINE then break end first = first .. (type(tk) == 'table' and tk.text or tk) end
  check('rich no-break space', first == 'order')
end
-- brooding: a mother at her natural fat level uses up three quarters over the 84 days
do
  local met = {target = 500000, m = 100}
  local d = env.brood_drain(met)
  check('brood drain per day', math.abs(d - 500000 * 0.75 / 84) < 1)
  check('brood drain lasts', math.floor(500000 / d) >= 84)
  local fast = env.brood_drain({target = 500000, m = 120})
  check('brood drain faster metabolism', fast > d)
end
-- brooding grazer: yellow when the fat runs out but she holds on, red when she starves first
do
  local saved = env.df.creature_raw
  env.df.creature_raw = {find = function() return {caste = {[0] = {flags = {GRAZER = true}}}} end}
  local met = {target = 500000, m = 100}
  local function bird(fat, hunger) return {race = 1, caste = 0, flags1 = {}, pregnancy_timer = 0, counters2 = {stored_fat = fat, hunger_timer = hunger}} end
  check('brood ok', env.brood_warning(bird(500000, 0), met, 80, 2) == nil)
  local k1 = env.brood_warning(bird(50000, 0), met, 70, 2)       -- 11 days of fat + 66 of hunger
  check('brood hungry', k1 == 'meta_brooding_chain')
  local k2 = env.brood_warning(bird(50000, 0), met, 84, 2)
  check('brood starves', k2 == 'meta_brooding_starve')
  local k3 = env.brood_warning(bird(0, 90000), met, 20, 2)       -- no fat, 8 days to death
  check('brood starving now', k3 == 'meta_brooding_starve')
  check('brood unskilled thin', env.brood_warning(bird(100000, 0), met, 84, 0) == 'meta_brooding_thin')
  check('brood unskilled ok', env.brood_warning(bird(300000, 0), met, 84, 0) == nil)
  local chained = bird(50000, 0) chained.flags1 = {chained = true}
  check('brood chained: fed, no warning', env.brood_warning(chained, met, 84, 2) == nil)
  local saved_units = env.dfhack.units
  env.dfhack.units = setmetatable({isFemale = function() return true end}, {__index = saved_units})
  env.df.creature_raw = {find = function() return {caste = {[0] = {flags = {GRAZER = true, LAYS_EGGS = true}}}} end}
  local hen = bird(50000, 0) hen.pregnancy_timer = 5000
  check('lay warning expert', env.lay_warning(hen, met, 2) == 'meta_lay_starve')
  check('lay warning proficient none', env.lay_warning(hen, met, 1) == nil)
  env.dfhack.units = saved_units
  env.df.creature_raw = saved
end
-- Re-mating of a pregnant mother (game bug): timer and father restored
do
  local saved_world, saved_unit, saved_spf = env.dfhack.world, env.df.unit, env.set_pregnancy_father
  local tick = 1000
  env.dfhack.world = setmetatable({ReadCurrentYear = function() return 1 end, ReadCurrentTick = function() return tick end}, {__index = saved_world})
  local father = {id = 7, caste = 1, hist_figure_id = 70, appearance = {genes = {appearance = {[0] = 5, n = 1}, colors = {}}}}
  env.df.unit = {find = function(id) if id == 7 then return father end end}
  local mom = {id = 1, pregnancy_timer = 120000}
  local preg = {father = 7}
  check('remate first look', env.undo_remating(mom, preg) == false and preg.timer == 120000)
  tick = 1500 mom.pregnancy_timer = 199990                    -- covered again: reset
  env.set_pregnancy_father = function(f, m) f.restored_father = m.id end
  check('remate undone', env.undo_remating(mom, preg) == true and mom.pregnancy_timer == 119500)
  check('remate father kept', mom.restored_father == 7 and preg.remated == 1)
  tick = 1600 mom.pregnancy_timer = 119400
  check('remate normal tick', env.undo_remating(mom, preg) == false)
  mom.pregnancy_timer = 119500                                 -- small delay (birth slot): kept
  check('remate small jump kept', env.undo_remating(mom, preg) == false and mom.pregnancy_timer == 119500)
  env.dfhack.world, env.df.unit, env.set_pregnancy_father = saved_world, saved_unit, saved_spf
end
-- Sorting: a young animal goes to the pasture of its species first
do
  local marked_smilo = {marked = {SMILODON = true}, races = {}, n = 0}
  local shared_dogs = {races = {[5] = 40}, n = 40}
  local with_smilo = {races = {[9] = 2, [5] = 40}, n = 42}
  local empty = {races = {}, n = 0}
  local marked_other = {marked = {DRALTHA = true}, races = {}, n = 0}
  local alone = {races = {[9] = 1}, n = 1}
  local alone_with_dogs = {races = {[9] = 1, [5] = 40}, n = 41}
  check('tier marked', env.pen_tier(marked_smilo, 9, 'SMILODON') == 1)
  check('tier present', env.pen_tier(with_smilo, 9, 'SMILODON') == 2)
  check('tier empty', env.pen_tier(empty, 9, 'SMILODON') == 3)
  check('tier others', env.pen_tier(shared_dogs, 9, 'SMILODON') == 4)
  check('tier marked other', env.pen_tier(marked_other, 9, 'SMILODON') == 5)
  check('tier self alone', env.pen_tier(alone, 9, 'SMILODON', true) == 3)
  check('tier self with dogs', env.pen_tier(alone_with_dogs, 9, 'SMILODON', true) == 4)
  check('tier self with own kind', env.pen_tier(with_smilo, 9, 'SMILODON', true) == 2)
  check('key grass first', env.sort_key_less({0, 5, 9}, {1, 1, 0}))
  check('key tier before share', env.sort_key_less({0, 1, 9}, {0, 4, 0.1}))
  check('key share', env.sort_key_less({0, 2, 0.1}, {0, 2, 0.2}) and not env.sort_key_less({0, 2, 0.2}, {0, 2, 0.2}))
end
-- Brooding mothers keep their training
do
  local saved_bm, saved_unit, saved_mtt, saved_state = env.brooding_mothers, env.df.unit, env.df.misc_trait_type, env.state
  env.state = {}
  env.df.misc_trait_type = {RevertWildTimer = 50}
  local timer = {id = 50, value = 60000}
  local hen = {id = 3, status = {misc_traits = {timer}}}
  env.df.unit = {find = function(id) if id == 3 then return hen end end}
  local brood = {[3] = 50000}
  env.brooding_mothers = function() return brood end
  env.hold_wild_while_brooding()
  check('wild hold start', env.state.wild_hold['3'] == 60000)
  timer.value = 58800
  env.hold_wild_while_brooding()
  check('wild hold kept', timer.value == 60000)
  timer.value = 90000                                    -- a trainer raised it
  env.hold_wild_while_brooding()
  check('wild hold trained', env.state.wild_hold['3'] == 90000 and timer.value == 90000)
  brood = {}
  timer.value = 89000
  env.hold_wild_while_brooding()
  check('wild hold ends', env.state.wild_hold['3'] == nil and timer.value == 89000)
  env.brooding_mothers, env.df.unit, env.df.misc_trait_type, env.state = saved_bm, saved_unit, saved_mtt, saved_state
end
-- Hunger alarm: one announcement per pasture, again when starving, pause
do
  local saved = {units = env.dfhack.units, world = env.df.global, building = env.df.building, cr = env.df.creature_raw,
    po = env.pasture_of, ps = env.pasture_stats, pn = env.pasture_name, gr = env.is_grazer, state = env.state}
  env.state = {}
  local function animal(id, hunger, zone)
    return {id = id, race = 1, name = {nickname = 'G1 A' .. id}, counters2 = {hunger_timer = hunger}, zone = zone,
      pos = {x = 5, y = 5, z = 10}}
  end
  local a, b, c = animal(1, 55000, 7), animal(2, 60000, 7), animal(3, 1000, 7)
  local g = {pause_state = false, world = {units = {active = {a, b, c}}}}
  env.df.global = g
  env.dfhack.units = {isFortControlled = function() return true end, isAnimal = function() return true end,
    isCitizen = function() return false end, isActive = function() return true end, isDead = function() return false end}
  env.df.building = {find = function(id) return {id = id, z = 10} end}
  local saved_buildings = env.dfhack.buildings
  env.dfhack.buildings = {containsTile = function(z, x, y) return x < 20 end}
  env.df.creature_raw = {find = function() return {name = {[0] = 'draltha'}} end}
  env.pasture_of = function(u) return u.zone end
  env.pasture_stats = function() return {grass = 2} end
  env.pasture_name = function() return 'Box' end
  env.is_grazer = function() return true end
  local ok_first = env.hunger_alarm_daily()
  check('hunger first warns', ok_first and env.state.hunger_warned['1'] == 1 and env.state.hunger_warned['2'] == 1 and env.state.hunger_warned['3'] == nil)
  check('hungry does not pause', g.pause_state == false)
  g.pause_state = false
  env.hunger_alarm_daily()
  check('hunger no repeat', g.pause_state == false)
  b.counters2.hunger_timer = 80000
  env.hunger_alarm_daily()
  check('hunger starving', env.state.hunger_warned['2'] == 2 and g.pause_state == true)
  a.counters2.hunger_timer = 10000
  env.hunger_alarm_daily()
  check('hunger calm resets', env.state.hunger_warned['1'] == nil)
  env.state.hunger_alarm = 'off'
  g.pause_state = false
  c.counters2.hunger_timer = 90000
  check('hunger off', env.hunger_alarm_daily() == false and g.pause_state == false)
  check('off pasture none', env.off_pasture({pos = {x = 5, y = 5, z = 10}}, {z = 10}) == nil)
  check('off pasture tree', env.off_pasture({pos = {x = 5, y = 5, z = 11}}, {z = 10}) == 1)
  check('off pasture beside', env.off_pasture({pos = {x = 25, y = 5, z = 10}}, {z = 10}) == 0)
  env.dfhack.buildings = saved_buildings
  env.dfhack.units, env.df.global, env.df.building, env.df.creature_raw = saved.units, saved.world, saved.building, saved.cr
  env.pasture_of, env.pasture_stats, env.pasture_name, env.is_grazer, env.state = saved.po, saved.ps, saved.pn, saved.gr, saved.state
end
-- Grass estimate: trend from the daily measurements, a guess before that
do
  local saved = {state = env.state, ga = env.grass_amount, gn = env.pasture_grazer_need, ps = env.pasture_stats,
    pn = env.pasture_name}
  local zone = {id = 5}
  local amount, need, n = 1000, 20, 2
  env.grass_amount = function() return amount end
  env.pasture_grazer_need = function() return need, n end
  env.pasture_stats = function() return {grass = 3} end
  env.pasture_name = function() return 'Box' end
  env.state = {}
  local days, guess = env.grass_estimate(zone)
  check('grass guess small box', guess and math.abs(days - 1000 / 26) < 0.01)
  env.pasture_stats = function() return {grass = 100} end
  days = env.grass_estimate(zone)
  check('grass guess keeps up', days == math.huge)
  env.state.grass_hist = {['5'] = {{d = 1, a = 1300, n = 20}, {d = 2, a = 1200, n = 20}, {d = 3, a = 1100, n = 21}}}
  days, guess = env.grass_estimate(zone)
  check('grass trend', not guess and math.abs(days - 10) < 0.01)
  env.state.grass_hist['5'][3].n = 40
  days, guess = env.grass_estimate(zone)
  check('grass other herd ignored', guess)
  env.state.grass_hist['5'] = {{d = 1, a = 1000, n = 20}, {d = 2, a = 1010, n = 20}, {d = 3, a = 1000, n = 20}}
  check('grass trend keeps up', env.grass_estimate(zone) == math.huge)
  n = 0
  check('grass no grazers', env.grass_estimate(zone) == nil and env.grass_line(zone) == nil)
  n = 2
  env.state.grass_hist['5'] = {{d = 1, a = 1300, n = 20}, {d = 2, a = 1200, n = 20}, {d = 3, a = 1100, n = 20}}
  check('grass line days', env.grass_line(zone, 2):find('10') ~= nil)
  local text0 = env.grass_line(zone, 0)
  local text1 = env.grass_line(zone, 1)
  check('grass line tiers', text0 ~= text1 and not text0:find('10') and not text1:find('10'))
  amount = 0
  check('grass empty', env.grass_estimate(zone) == 0)
  env.state, env.grass_amount, env.pasture_grazer_need, env.pasture_stats = saved.state, saved.ga, saved.gn, saved.ps
  env.pasture_name = saved.pn
end
-- Name lists: parsing, picking order, numbering when all are taken
do
  local saved = {rt = env.race_token, nl = env.name_lists, state = env.state, units = env.dfhack.units, g = env.df.global}
  local path = os.tmpname()
  local f = io.open(path, 'wb')
  f:write('\239\187\191# comment\nRex\n[male]\nBruno  # good boy\nThisNameIsMuchTooLongForTheGame\n\n[female]\nBella\n[any]\nRex\n')
  f:close()
  local lists, seen = {}, {}
  local added, skipped = env.read_name_file(path, 'DOG', lists, seen)
  os.remove(path)
  check('names parsed', added == 3 and skipped == 1 and lists.DOG.any[1] == 'Rex' and lists.DOG.male[1] == 'Bruno'
    and lists.DOG.female[1] == 'Bella' and #lists.DOG.any == 1)
  env.race_token = function(r) return r == 1 and 'DOG' or nil end
  env.name_lists = function() return {lists = {DOG = {male = {'Bruno'}, female = {'Bella'}, any = {}},
    ALL = {male = {'Max'}, female = {'Luna'}, any = {}}}, sources = {}} end
  env.state = {children = {}}
  local female = true
  env.dfhack.units = {isFemale = function() return female end, isMale = function() return not female end}
  local units = {}
  env.df.global = {world = {units = {all = units}}}
  local u = {race = 1, name = {nickname = ''}}
  check('names species first', env.pick_list_name(u) == 'Bella')
  table.insert(units, {race = 1, name = {nickname = 'Bella'}})
  check('names then ALL', env.pick_list_name(u) == 'Luna')
  env.state.children['9'] = {race = 1, nick = 'Luna'}
  local numbered = env.pick_list_name(u)
  check('names numbered', numbered == 'Bella II' or numbered == 'Luna II')
  env.state.children['9'] = nil
  env.state.name_fallback = 'species'
  check('names species only', env.pick_list_name(u) == 'Bella II')
  env.state.name_fallback = nil
  female = false
  check('names male', env.pick_list_name(u) == 'Bruno')
  check('names skip', env.pick_list_name(u, 'Bruno') == 'Max')
  local c = {gen = 2, wurf = 'B', nr = 4}
  env.state.name_style = 'gen'
  check('names gen style', env.auto_nickname(u, c) == 'G2 B4' and c.nick == nil)
  env.state.name_style = nil
  local n = env.auto_nickname(u, c)
  check('names list style kept', n == c.nick and env.auto_nickname(u, c) == n and c.race == 1)
  check('names capitalized', env.capitalize_df('urist') == 'Urist')
  env.race_token, env.name_lists, env.state, env.dfhack.units, env.df.global = saved.rt, saved.nl, saved.state, saved.units, saved.g
end
-- Nicknames when a species joins the breeding programme: founders and earlier
-- young of this species only, names of the player stay
do
  local saved = {rt = env.race_token, nl = env.name_lists, state = env.state, units = env.dfhack.units, g = env.df.global, unit = env.df.unit}
  local function animal(id, race, nick) return {id = id, race = race, name = {nickname = nick or ''}, birth_year = 1, birth_time = 0} end
  local all = {animal(1, 1), animal(2, 1, 'Mine'), animal(3, 1), animal(4, 2), animal(5, 2)}
  env.race_token = function(r) return r == 1 and 'DOG' or 'CAT' end
  env.name_lists = function() return {lists = {ALL = {male = {}, female = {}, any = {'Ada', 'Bo', 'Cleo', 'Dax', 'Emma'}}}, sources = {}} end
  env.dfhack.units = {isFemale = function() return true end, isMale = function() return false end, isFortControlled = function() return true end,
    isAnimal = function() return true end, isCitizen = function() return false end, isDead = function() return false end,
    setNickname = function(u, n) u.name.nickname = n end}
  env.df.unit = {find = function(id) return all[id] end}
  env.df.global = {world = {units = {all = all, active = all}}}
  env.state = {children = {['3'] = {mother = 1, father = 2, race = 1}, ['5'] = {mother = 4, race = 2}}, wuerfe = {}, nick_mode = 'programme'}
  local function named(id) return all[id].name.nickname ~= '' end
  check('nothing without the programme', env.backfill_nicknames(1) == 0 and not named(1))
  env.set_programme(1, true)
  check('programme names founder and young', env.backfill_nicknames(1) == 2 and named(1) and named(3))
  check('own nickname stays', all[2].name.nickname == 'Mine')
  check('other species untouched', not named(4) and not named(5) and env.state.children['5'].wurf == nil)
  check('names differ', all[1].name.nickname ~= all[3].name.nickname)
  local before = all[1].name.nickname
  check('second time nothing', env.backfill_nicknames(1) == 0 and all[1].name.nickname == before)
  -- arrivals: named once a day, each animal once, only ticked species
  local saved_now = env.now
  env.now = function() return 5 * env.TICKS_PER_YEAR end
  all[6], all[7], all[8] = animal(6, 1), animal(7, 1), animal(8, 2)
  all[7].birth_year = 5   -- just born, not recorded yet
  check('arrival named', env.name_arrivals() == 1 and named(6))
  check('newborn waits for its record', not named(7))
  check('arrival of another species stays without', not named(8) and not named(4))
  all[6].name.nickname = ''
  check('a removed nickname stays removed', env.name_arrivals() == 0 and not named(6))
  env.state.nick_mode = 'all'
  check('mode all: arrivals only of ticked species', env.name_arrivals() == 0 and not named(8))
  env.state.nick_mode = 'off'
  all[9] = animal(9, 1)
  check('nicknames off: no arrival named', env.name_arrivals() == 0 and not named(9))
  env.now = saved_now
  env.race_token, env.name_lists, env.state, env.dfhack.units, env.df.global, env.df.unit = saved.rt, saved.nl, saved.state, saved.units, saved.g, saved.unit
end
-- Species cap: own cap per species, else the setting
do
  local saved_state, saved_rt = env.state, env.race_token
  env.state = {obergrenze = 100}
  env.race_token = function(r) return r == 1 and 'DOG' or r == 2 and 'CAT' or nil end
  check('cap setting', env.species_cap(1) == 100 and env.species_cap() == 100)
  env.set_species_cap(1, 500)
  check('cap own', env.species_cap(1) == 500 and env.species_cap(2) == 100 and env.species_cap_own(2) == nil)
  env.set_species_cap(1, nil)
  check('cap back to default', env.species_cap(1) == 100)
  env.state = {}
  check('cap game default', env.species_cap(2) == env.DEFAULTS_POP_CAP or env.species_cap(2) == 50)
  env.state, env.race_token = saved_state, saved_rt
end
-- Clutch of a mother moved away: a day to come back, then given up
do
  local saved = {world = env.dfhack.world, glob = env.df.global, nca = env.nest_claim_away, state = env.state, cr = env.df.creature_raw,
    items = env.dfhack.items, last = env.last_claim_check}
  local tick = 10000
  env.dfhack.world = setmetatable({ReadCurrentYear = function() return 1 end, ReadCurrentTick = function() return tick end}, {__index = saved.world})
  local box = {id = 7, x1 = 1, y1 = 1, z = 1, claimed_by = 3, claim_timeout = 0}
  local egg = {id = 50, hatchling_mother_id = 3, stack_size = 5, flags = {forbid = true}}
  local mother = {id = 3, race = 1}
  local away = true
  env.df.global = {world = {buildings = {other = {NEST_BOX = {box}}}, items = {other = {EGG = {egg}}}}}
  env.dfhack.items = setmetatable({getPosition = function() return 1, 1, 1 end}, {__index = saved.items})
  env.nest_claim_away = function(b) if away and b.claimed_by == 3 then return mother, {} end end
  env.df.creature_raw = {find = function() return {name = {[0] = 'elk bird'}} end}
  env.state = {eggs = {}}
  env.last_claim_check = 0
  check('cold first seen', env.release_stale_claims() == true and env.state.nest_away['7'] ~= nil and box.claimed_by == 3)
  tick = 10600
  env.release_stale_claims()
  check('cold within a day', box.claimed_by == 3 and egg.flags.forbid == true)
  tick = 11300
  env.release_stale_claims()
  check('cold given up', box.claimed_by == -1 and egg.flags.forbid == false and env.state.nest_away['7'] == nil)
  -- back in time: the clock resets
  box.claimed_by, egg.flags.forbid = 3, true
  tick = 20000 env.release_stale_claims()
  away = false
  tick = 20200 env.release_stale_claims()
  check('cold back resets', env.state.nest_away['7'] == nil and box.claimed_by == 3)
  env.dfhack.world, env.df.global, env.nest_claim_away, env.state, env.df.creature_raw = saved.world, saved.glob, saved.nca, saved.state, saved.cr
  env.dfhack.items, env.last_claim_check = saved.items, saved.last
end
-- fast JSON encoder: round trip through a small independent decoder
do
  local function decode(s)
    local pos = 1
    local value
    local function ws() pos = s:find('%S', pos) or #s + 1 end
    local function str()
      local out = {}
      pos = pos + 1
      while true do
        local c = s:sub(pos, pos)
        if c == '"' then pos = pos + 1; return table.concat(out) end
        if c == '\\' then
          local e = s:sub(pos + 1, pos + 1)
          if e == 'u' then out[#out + 1] = string.char(tonumber(s:sub(pos + 2, pos + 5), 16)); pos = pos + 6
          else out[#out + 1] = e; pos = pos + 2 end
        else out[#out + 1] = c; pos = pos + 1 end
      end
    end
    function value()
      ws()
      local c = s:sub(pos, pos)
      if c == '"' then return str() end
      if c == '{' then
        local t = {}
        pos = pos + 1; ws()
        if s:sub(pos, pos) == '}' then pos = pos + 1; return t end
        while true do
          ws(); local k = str(); ws(); assert(s:sub(pos, pos) == ':'); pos = pos + 1
          t[k] = value(); ws()
          local d = s:sub(pos, pos); pos = pos + 1
          if d == '}' then return t end
          assert(d == ',')
        end
      end
      if c == '[' then
        local t = {}
        pos = pos + 1; ws()
        if s:sub(pos, pos) == ']' then pos = pos + 1; return t end
        while true do
          t[#t + 1] = value(); ws()
          local d = s:sub(pos, pos); pos = pos + 1
          if d == ']' then return t end
          assert(d == ',')
        end
      end
      if s:sub(pos, pos + 3) == 'true' then pos = pos + 4; return true end
      if s:sub(pos, pos + 4) == 'false' then pos = pos + 5; return false end
      local num = s:match('^-?%d+', pos)
      pos = pos + #num
      return math.tointeger(num)
    end
    local v = value()
    ws()
    assert(pos > #s, 'trailing text')
    return v
  end
  local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= 'table' then return a == b and math.type(a) == math.type(b) end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
  end
  local fj = env.fast_json
  local sample = {
    gen = {['12'] = {p = {STRENGTH = '1010s0d101', AGILITY = '0000000000'}, m = {FOCUS = '1111111111'}}},
    children = {['7'] = {mother = 3, father = -1, method = 'gene', mname = 'Urist "the \\ Dog"\n\t\1\127', fname = 'St\139gil \148', gen = 2, wurf = 'B', nr = 1, coi_e4 = 2500, penalty = 0}},
    meldungen = {{r = 1, u = 2}, {r = 3, u = 4}},
    paare = {}, enabled = true, hinweis = false, format = 1, mode = 'mendel', big = 9007199254740993, neg = -5,
    nested = {a = {b = {c = {d = {'x', 'y', {z = 1}}}}}},
  }
  local text = fj(sample)
  check('fast json encodes', type(text) == 'string')
  check('fast json round trip', text and same(decode(text), sample))
  check('fast json empty', fj({}) == '[]' and fj('') == '""' and fj(0) == '0' and fj(true) == 'true')
  check('fast json list', fj({1, 2, 3}) == '[1,2,3]' and fj({'a'}) == '["a"]')
  check('fast json escapes', fj('a"b\\c\n') == '"a\\u0022b\\u005cc\\u000a"' and decode(fj('a"b\\c\n')) == 'a"b\\c\n')
  check('fast json high bytes stay', fj('\139\255') == '"\139\255"')
  -- anything unusual is left to DFHack's encoder
  check('fast json fraction', fj(0.5) == nil and fj({a = {b = 1.5}}) == nil and fj({1, 2.5}) == nil)
  check('fast json float whole', fj(2.0) == nil)
  check('fast json gaps', fj({[1] = 'a', [3] = 'c'}) == nil)
  check('fast json mixed', fj({'a', x = 1}) == nil)
  check('fast json number keys', fj({[5] = 'a'}) == nil and fj({[0] = 'a'}) == nil)
  check('fast json other types', fj(function() end) == nil and fj({a = print}) == nil)
  check('fast json nil', fj(nil) == nil)
  -- json_of falls back to the general encoder for those
  -- text with special characters is saved as UTF-8 (stand-in conversion:
  -- byte value = code point; the game's functions map CP437)
  env.dfhack.df2utf = function(x) return (x:gsub('[\128-\255]', function(c) return utf8.char(c:byte()) end)) end
  env.dfhack.utf2df = function(x) return (x:gsub('[\194-\195][\128-\191]', function(c) return string.char(utf8.codepoint(c)) end)) end
  check('fast json utf8', fj('Nun\151r') == '"Nun\194\151r"' and fj({n = 'gro\225'}) == '{"n":"gro\195\161"}')
  check('fast json utf8 and escapes', fj('\151"\n') == '"\194\151\\u0022\\u000a"')
  local loaded = decode(fj({a = {nick = 'Nun\151r'}, l = {'gro\225', 'plain'}, n = 5}))
  env.text_from_save(loaded)
  check('text from save', loaded.a.nick == 'Nun\151r' and loaded.l[1] == 'gro\225' and loaded.l[2] == 'plain' and loaded.n == 5)
  env.dfhack.df2utf, env.dfhack.utf2df = nil, nil
  -- what the save did to CP437 text up to format 1 (cases seen in region18)
  check('damaged nunur', env.damaged_by_save('Nun\151r') == 'Nun\215\178')
  check('damaged cethutha', env.damaged_by_save('C\138thutha') == 'C\202\180hutha')
  check('damaged plain', env.damaged_by_save('Bella') == 'Bella')
  check('damaged at the end', env.damaged_by_save('gro\151') == nil and env.damaged_by_save('a\225b') == nil)
  do
    local units = {[470] = {name = {nickname = 'Nun\151r'}}, [471] = {name = {nickname = 'Other'}}, [5] = {id = 5}}
    local old_df_unit, old_units = env.df.unit, env.dfhack.units
    env.df.unit = {find = function(id) return units[id] end}
    env.dfhack.units = {getReadableName = function(u) return u.id == 5 and 'As\137n Litast, Hen' or '?' end}
    local st = {founder_nicks = {['470'] = {nick = 'Nun\215\178', race = 1}, ['471'] = {nick = 'X\215\178', race = 1}, ['472'] = {nick = 'Gone\215\178'}},
      children = {['9'] = {mother = 5, father = -1, mname = 'As\201\174 Litast, Hen', fname = 'Rex'}, ['10'] = {mother = 77, father = 5, mname = 'Lost\215\178', fname = 'Renamed\215\178'}}}
    local n = env.heal_damaged_names(st)
    check('heal count', n == 2)
    check('heal founder', st.founder_nicks['470'].nick == 'Nun\151r')
    check('heal leaves unverifiable', st.founder_nicks['471'].nick == 'X\215\178' and st.founder_nicks['472'].nick == 'Gone\215\178')
    check('heal parent name', st.children['9'].mname == 'As\137n Litast, Hen' and st.children['9'].fname == 'Rex')
    check('heal leaves gone or renamed', st.children['10'].mname == 'Lost\215\178' and st.children['10'].fname == 'Renamed\215\178')
    check('heal twice changes nothing', env.heal_damaged_names(st) == 0)
    -- a young animal's own list name (missed at first, found 2026-12-22)
    st = {children = {['470'] = {nick = 'Nun\215\178'}, ['471'] = {nick = 'X\215\178'}, ['900'] = {nick = 'Gone\215\178'}, ['901'] = {nick = 'Bella'}}}
    check('heal young name', env.heal_damaged_names(st) == 1 and st.children['470'].nick == 'Nun\151r')
    check('heal young name leaves others', st.children['471'].nick == 'X\215\178' and st.children['900'].nick == 'Gone\215\178' and st.children['901'].nick == 'Bella')
    env.df.unit, env.dfhack.units = old_df_unit, old_units
  end
  check('persist_wanted starts false', env.persist_wanted == false)
  env.request_persist()
  check('request_persist', env.persist_wanted == true)
  env.persist_wanted = false
end
-- config file: read once, changes seen by every later read
do
  local jsonmod = env.require('json')
  local old, reads = jsonmod.decode_file, 0
  jsonmod.decode_file = function() reads = reads + 1 return {language = 'en', fav_names = {['4'] = 'STR'}} end
  env.config_cache = nil
  t.read_config() t.read_config()
  check('config read once', reads == 1 and env.favourite_name(4) == 'STR' and reads == 1)
  env.rename_favourite(4, 'AGI')
  check('config change seen', env.favourite_name(4) == 'AGI' and reads == 1)
  jsonmod.decode_file, env.config_cache = old, nil
end
-- grass of a pasture, map block by map block: same sum as tile by tile
do
  local old_maps, old_b, old_ev = env.dfhack.maps, env.dfhack.buildings, env.df.block_square_event_grassst
  local function amount(seed) local a = {} for x = 0, 15 do a[x] = {} for y = 0, 15 do a[x][y] = (x * 7 + y * 13 + seed) % 101 end end return a end
  local blocks, lookups = {}, 0
  for bx = 0, 3 do for by = 0, 3 do
    blocks[bx .. ',' .. by] = {block_events = {{grass = true, amount = amount(bx + by)}, {grass = false}, {grass = true, amount = amount(bx * 5)}}}
  end end
  blocks['1,2'] = nil
  blocks['2,1'] = {block_events = {}}
  env.dfhack.maps = {getTileBlock = function(x, y) lookups = lookups + 1 return blocks[(x // 16) .. ',' .. (y // 16)] end}
  env.dfhack.buildings = {containsTile = function(z, x, y) return (x + y) % 5 ~= 0 end}
  env.df.block_square_event_grassst = {is_instance = function(_, ev) return ev.grass end}
  local zone = {x1 = 3, y1 = 9, x2 = 49, y2 = 47, z = 5}
  local want = 0
  for x = zone.x1, zone.x2 do for y = zone.y1, zone.y2 do
    local b = blocks[(x // 16) .. ',' .. (y // 16)]
    if b and (x + y) % 5 ~= 0 then for _, ev in ipairs(b.block_events) do if ev.grass then want = want + ev.amount[x % 16][y % 16] end end end
  end end
  lookups = 0
  check('grass by block', env.grass_amount(zone) == want and want > 0 and lookups == 12)
  check('grass one tile', env.grass_amount({x1 = 17, y1 = 1, x2 = 17, y2 = 1, z = 5}) == (1 * 7 + 13 + 1) % 101 + (1 * 7 + 13 + 5) % 101)
  env.dfhack.maps, env.dfhack.buildings, env.df.block_square_event_grassst = old_maps, old_b, old_ev
end
-- main loop: full scans every 100 ticks, recorded pregnancies every scan,
-- the daily update in three parts
do
  local keep, log = {}, {}
  local function stub(name, f) keep[name] = env[name]; env[name] = f end
  for _, n in ipairs{'metabolism_all', 'hold_wild_while_brooding', 'grass_daily', 'hunger_alarm_daily', 'childhood_daily', 'wool_all', 'cap_warnings', 'auto_sort_daily'} do
    stub(n, function() log[#log + 1] = n if n == 'grass_daily' then error('test') end end)
  end
  stub('prune_seen', function() return false end)
  stub('restore_old_birth_slots', function() end)
  stub('mod_matings', function() log.mate = (log.mate or 0) + 1 end)
  stub('release_stale_claims', function() end)
  stub('watch_shorn_wool', function() end)
  stub('watch_fleeces', function() end)
  stub('coat_daily', function() end)
  stub('coat_seen', function() return false end)
  stub('fertility_on', function() return false end)
  local origin = 0
  stub('watch_origin', function() origin = origin + 1 return false end)
  local tick, saves, errors = 0, 0, {}
  local d, g = env.dfhack, env.df.global
  local old = {world = d.world, units = d.units, items = d.items, persistent = d.persistent, printerr = d.printerr, gworld = g.world,
    unit = env.df.unit, other = env.df.items_other_id, state = env.state}
  d.world = {ReadCurrentYear = function() return 1 end, ReadCurrentTick = function() return tick end}
  local cf = {CAN_SPEAK = false, CAN_LEARN = false}
  local genes = {appearance = {}, colors = {}}
  local mother = {id = 11, race = 1, caste = 0, pregnancy_timer = 5000, pregnancy_genes = genes, enemy = {caste_flags = cf}}
  local other = {id = 12, race = 1, caste = 1, pregnancy_timer = 0, enemy = {caste_flags = cf}}
  local all = {[11] = mother, [12] = other}
  d.units = {isDead = function(u) return u.dead or false end, getAge = function() return 5 end}
  d.printerr = function(m) errors[#errors + 1] = m end
  d.persistent = {saveSiteDataString = function() saves = saves + 1 end}
  g.world = {units = {active = {mother, other}}, items = {other = {}}}
  mother.relationship_ids, other.relationship_ids = {Mother = -1}, {Mother = -1}
  env.df.items_other_id = {EGG = 1}
  g.world.items.other[1] = {}
  env.df.unit = {find = function(id) return all[id] end}
  env.state = t.default_state()
  env.state.enabled, env.state.hf_nachgeholt, env.state.relations = true, true, false
  env.state.pregnancies['11'] = {father = -1, method = 'unbekannt', tick = 0}
  env.last_full_scan = -1
  t.scan()
  check('scan full first', origin == 2 and #log == 0 and env.state.day_step == 1 and env.state.pregnancies['11'].timer == 5000)
  tick = 25 mother.pregnancy_timer = 4975 t.scan()
  check('scan step 1', table.concat(log, ',') == 'metabolism_all' and env.state.day_step == 2 and origin == 2 and env.state.pregnancies['11'].timer == 4975)
  tick = 50 t.scan()
  check('scan step 2 goes on after an error', table.concat(log, ',') == 'metabolism_all,hold_wild_while_brooding,grass_daily,hunger_alarm_daily,childhood_daily'
    and #errors == 1 and errors[1]:find('grass measurement failed', 1, true) ~= nil and env.state.day_step == 3)
  tick = 75 t.scan()
  check('scan step 3', #log == 8 and env.state.day_step == nil)
  local s0 = saves
  tick = 100 t.scan()
  check('scan full every 100', origin == 4 and #log == 8 and saves == s0)
  tick = 125 t.scan()
  check('scan quiet without a change', saves == s0 and origin == 4 and log.mate == 4)
  -- a birth is seen in a short scan and saved once
  tick = 150 mother.pregnancy_timer = 0 t.scan()
  check('scan birth in a short scan', env.state.pregnancies['11'] == nil and saves == s0 + 1)
  -- a mother that left the units list but still carries: only the full scan ends it
  env.state.pregnancies['11'] = {father = -1, method = 'unbekannt', tick = 0}
  mother.pregnancy_timer = 3000
  g.world.units.active = {other}
  tick = 175 t.scan()
  check('scan short keeps absent mother', env.state.pregnancies['11'] ~= nil)
  tick = 200 t.scan()
  check('scan full ends absent mother', env.state.pregnancies['11'] == nil)
  -- next day; a save loaded in the middle goes on with the open part
  log = {} tick = 1200 t.scan() tick = 1225 t.scan()
  env.state.day_step = 3 log = {}
  tick = 1250 t.scan()
  check('scan open part after loading', table.concat(log, ',') == 'wool_all,cap_warnings,auto_sort_daily' and env.state.day_step == nil)
  for k, v in pairs(keep) do env[k] = v end
  d.world, d.units, d.items, d.persistent, d.printerr, g.world = old.world, old.units, old.items, old.persistent, old.printerr, old.gworld
  env.df.unit, env.df.items_other_id, env.state = old.unit, old.other, old.state
  env.big_changed()
end
-- the arena: nothing is read or saved, the loop stays off, all details open
do
  local d, g = env.dfhack, env.df.global
  local old = {world = d.world, persistent = d.persistent, state = env.state, scan = env.scan, timeout = d.timeout,
    loaded = d.isMapLoaded, gen = env.loop_generation, blocked = env.save_blocked}
  local arena, saves, reads, scans = true, 0, 0, 0
  d.world = {isArena = function() return arena end}
  d.persistent = {saveSiteDataString = function() saves = saves + 1 end, getSiteData = function() reads = reads + 1 return {format = 2} end}
  d.isMapLoaded = function() return true end
  d.timeout = function() end
  env.scan = function() scans = scans + 1 end
  env.save_blocked = false
  env.state = {enabled = true, details = 'skill'}
  t.persist() t.start_loop()
  check('arena reads and saves nothing', t.read_saved_state() == nil and saves == 0 and reads == 0)
  check('arena loop stays off', scans == 0)
  check('arena details always', t.details_mode() == 'always')
  arena = false
  t.persist() t.start_loop()
  check('fortress saves, reads and runs', saves == 1 and t.read_saved_state() ~= nil and scans == 1 and t.details_mode() == 'skill')
  d.world, d.persistent, d.timeout, d.isMapLoaded = old.world, old.persistent, old.timeout, old.loaded
  env.scan, env.state, env.loop_generation, env.save_blocked = old.scan, old.state, old.gen, old.blocked
  env.big_changed()
end
-- the gene lab (arena): genes, values and fat of one animal
do
  local d, g = env.dfhack, env.df.global
  local old = {state = env.state, soul = env.soul_of, att = env.att_range, dims = env.size_dims, giant = env.is_giant_species, lab = env.lab_data, race = env.df.creature_raw}
  local r = {[0] = 200, 400, 700, 1000, 1300, 1600, 2000}
  local sr = {[0] = 90, 95, 98, 100, 102, 105, 110}
  env.att_range = function() return r end
  env.soul_of = function() return nil end
  env.size_dims = function() return {{i = 0, r = sr}, {i = 1, r = sr}, {i = 2, r = sr}} end
  env.is_giant_species = function() return false end
  env.lab_data = {}
  env.state = {mode = 'mendel', gen = {}, erb = {}, merkmale = {}, fett_mod = {}}
  local attrs = {}
  for _, a in ipairs(env.PHYSICAL) do attrs[a] = {value = 1000, max_value = 2000} end
  local info = {size_base = 3000, size_cur = 3100, area_base = 208, area_cur = 213, length_base = 310, length_cur = 314}
  local u = {id = 5, race = 0, caste = 0, body = {physical_attrs = attrs, size_info = info, blood_count = 1500, blood_max = 3000}, counters2 = {stored_fat = 500000},
    appearance = {body_modifiers = {[0] = 100, 100, 100}}, flags3 = {}}
  local S = {kind = 'p', a = 'STRENGTH'}
  t.lab_entry(u)
  t.lab_set_genes(u, S, '1111111111')
  check('lab all strong', attrs.STRENGTH.value == 2000 and t.lab_genes(u, S) == '1111111111')
  t.lab_set_genes(u, S, 'ss11111111')
  check('lab prime pair above the species', attrs.STRENGTH.value == 2700)
  t.lab_set_genes(u, {kind = 't', a = 'meta'}, '1010101010')
  t.lab_set_fat(u, 1000000)
  check('lab fat slows', attrs.AGILITY.value == 700 and attrs.ENDURANCE.value == 800 and attrs.STRENGTH.value == 2700)
  t.lab_set_genes(u, {kind = 'p', a = 'AGILITY'}, '1111111111')
  check('lab genes keep the effect of the fat', attrs.AGILITY.value == 1400)
  for _ = 1, 50 do t.lab_set_fat(u, 0) t.lab_set_fat(u, 730000) end
  t.lab_set_fat(u, 500000)
  check('lab fat never drifts', attrs.AGILITY.value == 2000 and attrs.ENDURANCE.value == 1000)
  -- two prime pairs move the limit: 80 % fat is not slow yet
  t.lab_set_genes(u, {kind = 't', a = 'meta'}, 'ssss101010')
  t.lab_set_fat(u, 800000)
  check('lab prime metabolism carries fat', attrs.AGILITY.value == 2000)
  t.lab_set_genes(u, {kind = 't', a = 'size'}, 'ss11111111')
  check('lab size', u.appearance.body_modifiers[0] == 114 and u.flags3.size_modifier_computed == false)
  check('lab body follows the size', info.size_base == 4445 and info.length_base == 353 and u.body.blood_max == 4445 and u.body.blood_count == 2223)
  -- templates: a copy of this animal on another one, and what the file may hold
  local copy = t.template_of(u)
  t.lab_reset(u)
  t.apply_template(u, copy)
  check('lab template brings everything back', attrs.STRENGTH.value == 2700 and attrs.AGILITY.value == 2000
    and u.appearance.body_modifiers[0] == 114 and u.counters2.stored_fat == 800000)
  check('lab default templates', #t.default_templates() == 7 and t.valid_template(t.default_templates()[5]))
  check('lab damaged template refused', not t.valid_template({name = 'x', genes = {STRENGTH = '11'}}) and not t.valid_template({genes = {}}))
  for _, tpl in ipairs(t.default_templates()) do t.apply_template(u, tpl) end
  check('lab runt', attrs.STRENGTH.value == 200 and info.size_base < 3000)
  t.lab_reset(u)
  check('lab reset', attrs.STRENGTH.value == 1000 and attrs.AGILITY.value == 1000 and attrs.AGILITY.max_value == 2000
    and info.size_base == 3000 and info.area_cur == 213 and u.body.blood_max == 3000 and u.counters2.stored_fat == 500000 and u.appearance.body_modifiers[0] == 100 and env.state.fett_mod['5'] == nil and env.lab_data['5'] == nil)
  env.state, env.soul_of, env.att_range, env.size_dims, env.is_giant_species, env.lab_data = old.state, old.soul, old.att, old.dims, old.giant, old.lab
  env.big_changed()
end
-- races (arena): the way, the lanes, times and places
do
  local walls = {}
  local function free(p) return p.x >= 0 and p.y >= 0 and p.x < 48 and p.y < 48 and p.z == 0 and not walls[p.x .. ',' .. p.y] end
  local function can(a, b) return free(a) and free(b) and math.max(math.abs(a.x - b.x), math.abs(a.y - b.y)) == 1 end
  local function P(x, y) return {x = x, y = y, z = 0} end
  local function joined(start, way) local last = start for _, p in ipairs(way) do if not can(last, p) then return false end last = p end return true end
  local w = t.race_line(P(2, 5), P(12, 5), can)
  check('race straight', #w == 10 and w[10].x == 12 and joined(P(2, 5), w))
  w = t.race_line(P(10, 10), P(3, 7), can)
  check('race slanted, backwards', #w == 7 and w[7].x == 3 and w[7].y == 7 and joined(P(10, 10), w))
  for y = 0, 20 do walls['7,' .. y] = true end
  check('race wall stops the straight', t.race_line(P(2, 5), P(12, 5), can) == nil)
  w = t.race_way(P(2, 5), P(12, 5), can)
  check('race around the wall', w and joined(P(2, 5), w) and w[#w].x == 12 and w[#w].y == 5 and #w == 32)
  for y = 21, 47 do walls['7,' .. y] = true end
  check('race closed wall', t.race_way(P(2, 5), P(12, 5), can) == nil)
  walls = {}
  check('race stops once', #t.race_stops(3, 0) == 2 and t.race_stops(3, 0)[2].point == 3)
  local s = t.race_stops(3, 2)
  check('race stops laps', #s == 6 and s[3].point == 1 and s[3].lap == 1 and s[6].point == 1 and s[6].lap == 2)
  local len, starts = nil, {}
  for lane = 1, 8 do
    local plan = t.race_plan({P(12, 14), P(32, 14), P(32, 30)}, 1, lane, can, free)
    len = len or #plan.route
    check('race lane ' .. lane .. ' as long as the others', #plan.route == len and joined(plan.start, plan.route) and not starts[plan.start.x .. ',' .. plan.start.y])
    starts[plan.start.x .. ',' .. plan.start.y] = true
  end
  walls['13,16'] = true
  local plan = t.race_plan({P(12, 14), P(32, 14)}, 0, 2, can, free)
  check('race start in a wall: lane 1', plan.start.x == 12 and plan.start.y == 14 and #plan.route == 20)
  walls = {['20,16'] = true}
  plan = t.race_plan({P(12, 14), P(32, 14)}, 0, 2, can, free)
  check('race lane with a longer way: lane 1', plan.start.y == 14 and plan.cost == 200)
  walls = {}
  local none, point = t.race_plan({P(2, 2), P(60, 2)}, 0, 1, can, free)
  check('race point out of reach', none == nil and point == 2)
  -- following the way, also after being pushed off it
  local r = t.race_plan({P(2, 5), P(12, 5), P(12, 15)}, 0, 1, can, free)
  r.at, r.next_mark, r.splits, r.walked, r.lane = 0, 1, {}, 0, 1
  t.race_follow(r, P(3, 5), can)
  check('race one step', r.at == 1 and not t.race_time(r, 4))
  t.race_follow(r, P(8, 7), can)
  check('race led back', r.at == 0 and r.walked == 1 and joined(P(8, 7), r.route) and r.route[r.marks[1].at].x == 12 and r.route[r.marks[1].at].y == 5
    and r.route[r.marks[2].at].y == 15 and #r.route == r.marks[2].at)
  local ticks, over = 0, false
  for _, p in ipairs({table.unpack(r.route)}) do ticks = ticks + 2 t.race_follow(r, p, can) over = t.race_time(r, ticks) end
  check('race through', over and #r.splits == 2 and r.splits[2] == ticks and r.splits[1] < ticks)
  -- the last tile of a laid path is never passed on the way (the game would stop there)
  local laps = t.race_plan({P(10, 10), P(20, 10), P(20, 15)}, 3, 1, can, free)
  laps.at, over = 0, true
  local steps = 0
  while laps.at < #laps.route do
    local last = t.race_chunk(laps)
    for i = laps.at, last - 1 do local p = laps.route[i] or laps.start over = over and not (p.x == laps.route[last].x and p.y == laps.route[last].y) end
    laps.at, steps = last, steps + 1
  end
  check('race path never ends on a tile it passes', over and laps.at == #laps.route and steps < 10)
  -- places
  local list = {{lane = 1, route = {1, 2, 3}, at = 1}, {lane = 2, route = {}, at = 0, time = 90}, {lane = 3, route = {}, at = 0, out = 'dead'},
    {lane = 4, route = {1, 2, 3}, at = 2}, {lane = 5, route = {}, at = 0, time = 80}, {lane = 6, route = {}, at = 0, time = 90}}
  local o = t.race_order(list)
  check('race order', o[1].lane == 5 and o[2].lane == 2 and o[3].lane == 6 and o[4].lane == 4 and o[5].lane == 1 and o[6].lane == 3)
  check('race shared place', t.race_place(o, 1) == 1 and t.race_place(o, 3) == 2 and t.race_place(o, 4) == 4)
  -- how far a sprint carries: model against the measured tiles (slow, falls down)
  local function near(got, want) return math.abs(got - want) <= 0.18 * want end
  for _, m in ipairs{{1000, 5, 149, 298, 583, 861}, {100, 5, 149, 298, 270, 405}, {1000, 5, 125, 250, 690, 1000}, {500, 5, 351, 561, 167, 279},
    {1000, 50, 293, 521, 52, 111}, {500, 50, 627, 1294, 50, 106}, {1000, 50, 219, 438, 48, 105}} do
    local slow, falls = t.race_reach(m[1], m[2], m[3], m[4])
    check(('race reach End %d gait %d'):format(m[1], m[3]), near(slow, m[5]) and near(falls, m[6]))
  end
  check('race reach without end', t.race_reach(2000, 5, 149, 298) == math.huge and t.race_reach(100, 0, 447, 900) == math.huge)
  -- a round course around an obstacle, with room for every lane
  walls = {} for x = 18, 30 do for y = 18, 30 do walls[x .. ',' .. y] = true end end
  local loop = t.race_loop(1, 1, 46, 46, 0, 8, free)
  local equal, len8 = loop and #loop == 8, nil
  for lane = 1, loop and 8 or 0 do local pl = t.race_plan(loop, 2, lane, can, free) len8 = len8 or #pl.route
    local own = t.race_lane(loop[1], lane) equal = equal and #pl.route == len8 and joined(pl.start, pl.route) and pl.start.x == own.x and pl.start.y == own.y end
  check('race round course', equal and len8 > 150)
  walls = {} for x = 0, 47 do for y = 0, 18 do walls[x .. ',' .. y] = true end end
  loop = t.race_loop(1, 1, 46, 46, 0, 2, free)
  check('race round course beside an obstacle', loop and loop[5].y > 18 and loop[1].y - loop[5].y >= 20)
  check('race no room for a round course', t.race_loop(1, 1, 8, 8, 0, 2, free) == nil)
  walls = {}
  -- a straight in the view
  for y = 0, 47 do walls['20,' .. y] = true end
  local line = t.race_straight({10, 11, 9}, 1, 46, 0, free)
  check('race straight in view', line[1].x == 21 and line[2].x == 46 and line[1].y == 10)
  check('race no straight', t.race_straight({10}, 1, 9, 0, free) == nil)
end

-- grazers keep what the game burns above its own level (measured 2026-12-23)
do
  local g = env.df.global
  local old = {state = env.state, raw = env.df.creature_raw, vol = env.volume_factor, world = g.world, units = env.dfhack.units, brood = env.brooding_mothers, now = env.now, tracked = env.is_tracked}
  local caste = {flags = {GRAZER = true}, misc = {grazer = 598}}
  env.df.creature_raw = {find = function() return {caste = {[0] = caste}} end}
  env.volume_factor = function() return 1 end
  local function animal(id, fat, hunger)
    local attrs = {} for _, a in ipairs(env.PHYSICAL) do attrs[a] = {value = 1000, max_value = 2000} end
    return {id = id, race = 0, caste = 0, flags1 = {}, body = {physical_attrs = attrs}, counters2 = {stored_fat = fat, hunger_timer = hunger}}
  end
  env.state = {mode = 'mendel', merkmale = {['1'] = {meta = '1010101010'}, ['2'] = {meta = '1010101010'}}, fett_mod = {}}
  local u = animal(1, 440000, 9000)
  t.metabolism_day(u, nil, 450000)
  check('grazer gets the burnt fat back', u.counters2.stored_fat > 451000 and u.counters2.stored_fat < 453000)
  u = animal(1, 440000, 9000)
  t.metabolism_day(u, nil, nil)
  check('grazer unknown yesterday', u.counters2.stored_fat > 441000 and u.counters2.stored_fat < 443000)
  u = animal(1, 440000, 60000)
  t.metabolism_day(u, nil, 450000)
  check('hungry grazer gets nothing back', u.counters2.stored_fat == 440000)
  u = animal(1, 560000, 9000)
  t.metabolism_day(u, nil, 600000)
  check('surplus fat still goes', u.counters2.stored_fat < 560000 and u.counters2.stored_fat > 550000)
  u = animal(1, 490000, 9000)
  t.metabolism_day(u, nil, 600000)
  check('given back only up to the natural level', u.counters2.stored_fat == 500000)
  caste.flags.GRAZER = nil
  u = animal(1, 440000, 0)
  t.metabolism_day(u, nil, 450000)
  check('others as before', u.counters2.stored_fat > 441000 and u.counters2.stored_fat < 443000)
  caste.flags.GRAZER = true
  -- over days: remembered, and forgotten when a day is missing
  local day = 10
  env.now = function() return day * 1200 + 100 end
  env.is_tracked = function() return true end
  env.brooding_mothers = function() return {}, {} end
  env.dfhack.units = {isFortControlled = function() return true end, isCitizen = function() return false end, isActive = function() return true end, isDead = function() return false end}
  u = animal(1, 500000, 9000)
  g.world = {units = {active = {u}}}
  for _ = 1, 20 do t.metabolism_all() u.counters2.stored_fat = u.counters2.stored_fat - 12000 day = day + 1 end
  t.metabolism_all()
  check('high Recuperation holds its level', u.counters2.stored_fat == 500000 and env.state.fett_gestern.tag == day and env.state.fett_gestern['1'] == 500000)
  u.counters2.stored_fat, day = 300000, day + 5
  t.metabolism_all()
  check('nothing given back after a gap', u.counters2.stored_fat < 303000)
  env.state, env.df.creature_raw, env.volume_factor, g.world, env.dfhack.units = old.state, old.raw, old.vol, old.world, old.units
  env.brooding_mothers, env.now, env.is_tracked = old.brood, old.now, old.tracked
  env.big_changed()
end
-- Random numbers: only from DFHack's generator, with the ranges of math.random
do
  local new, made, asked = env.dfhack.random.new, 0, {}
  local low, high = true, 0.999999
  env.dfhack.random.new = function() made = made + 1 return {drandom = function() return low and 0 or high end,
    random = function(_, n) asked[#asked + 1] = n return low and 0 or n - 1 end} end
  env.dice = nil   -- a local of core.lua, global in the tests
  local a, b, c = t.roll(), t.roll(6), t.roll(3, 5)
  low = false
  local d, e, f = t.roll(), t.roll(6), t.roll(3, 5)
  check('roll lowest', a == 0 and b == 1 and c == 3)
  check('roll highest', d == high and e == 6 and f == 5)
  check('roll ranges', table.concat(asked, ' ') == '6 3 6 3')
  check('one generator', made == 1)
  env.dfhack.random.new, env.dice = new, nil
  for _, part in ipairs(t.PARTS) do
    local file = assert(io.open('bloodlines/scripts_modinstalled/internal/bloodlines/' .. part .. '.lua')) local text = file:read('a') file:close()
    check('no math.random in ' .. part, not text:gsub('%-%-[^\n]*', ''):find('math%.random'))
  end
end
-- Leaving a world forgets the picture numbers: they change with the next one
do
  local saved = {env.state, env.restore_old_birth_slots, env.forget_name_lists, env.lab_forget, env.race_forget, env.set_details_key, env.set_settings_key}
  local function nothing() end
  env.state, env.restore_old_birth_slots, env.forget_name_lists, env.lab_forget, env.race_forget, env.set_details_key, env.set_settings_key =
    {}, nothing, nothing, nothing, nothing, nothing, nothing
  env.row_tiles_cache, env.species_texpos_cache = {box = {}}, {[1] = 5}
  env.dfhack.onStateChange[env.GLOBAL_KEY](env.SC_MAP_UNLOADED)
  check('row frames forgotten', env.row_tiles_cache == nil)
  check('species pictures forgotten', next(env.species_texpos_cache) == nil)
  env.state, env.restore_old_birth_slots, env.forget_name_lists, env.lab_forget, env.race_forget, env.set_details_key, env.set_settings_key = table.unpack(saved, 1, 7)
end
-- Character: nature of the species, inheritance, facets without genes
do
  local saved = {env.state, env.df.unit, env.df.creature_raw, env.dfhack.units}
  local e = env.df.personality_facet_type
  local function kind(id, flags, grazer) return {creature_id = id, caste = {[0] = {flags = flags or {}, misc = {grazer = grazer or 0}}}} end
  local raws = {[1] = kind('WOLF', {LARGE_PREDATOR = true, CARNIVORE = true}), [2] = kind('DEER', {BENIGN = true}, 100), [3] = kind('COW', {BENIGN = true}, 100),
    [4] = kind('GIANT_HIPPO', {BENIGN = true}), [5] = kind('SOMETHING_NEW'), [6] = kind('PANDA, GIGANTIC', {}, 5)}
  env.df.creature_raw = {find = function(r) return raws[r] end}
  t.forget_character()
  check('nature', t.nature_of(1) == 'hunter' and t.nature_of(2) == 'prey' and t.nature_of(3) == 'between' and t.nature_of(4) == 'hunter' and t.nature_of(5) == 'between' and t.nature_of(6) == 'between')
  check('normal form', t.normal_form('GIANT TORTOISE') == 'TORTOISE' and t.normal_form('TOAD_GIANT_CAVE') == 'TOAD_GIANT_CAVE' and t.normal_form('BIRD_KIWI_GIANT') == 'BIRD_KIWI' and t.normal_form('FISH_GROUPER_GIANT') == 'FISH_GROUPER_GIANT')
  local units, fort = {}, {}
  env.df.unit = {find = function(id) return units[id] end}
  env.dfhack.units = {isFortControlled = function(u) return fort[u.id] or false end, getAge = function(u) return u.age or 3 end}
  local function unit(id, race, value)
    local p = {} for _, f in ipairs(t.FACETS) do p[e[f]] = value or 50 end
    units[id] = {id = id, race = race, caste = 0, birth_year = 100 + id % 7, birth_time = id * 977 % 403200, relationship_ids = {Mother = -1, Father = -1},
      status = {current_soul = {personality = {traits = p}}}}
    return units[id]
  end
  env.state = t.default_state()
  check('facets', #t.FACETS == 50 and #t.REST_FACETS == 40)
  -- wild animals: a wolf braver than a deer, always the same, nothing saved
  local function mean_of(race, trait, from)
    local sum, above, sq, n = 0, 0, 0, 4000
    for i = 1, n do local u = unit(from + i, race) t.character_seen(u) local v = t.character_now(u, t.CHARACTER[trait]) sum, sq = sum + v, sq + v * v if v > 50 then above = above + 1 end units[u.id] = nil end
    return sum / n, above / n, math.sqrt(sq / n - (sum / n) ^ 2)
  end
  local w, wa, wsd = mean_of(1, 1, 0) local d, da = mean_of(2, 1, 10000) local c, ca = mean_of(3, 1, 20000) local ds = mean_of(2, 3, 30000)
  check('hunters brave', math.abs(w - 59) < 1 and wa > 0.7 and wsd > 11 and wsd < 14)
  check('prey timid', math.abs(d - 41) < 1 and da < 0.27 and da > 0.17)
  check('cattle between', math.abs(c - 50) < 1)
  check('other traits by chance', math.abs(ds - 50) < 1)
  check('wild not saved', next(env.state.merkmale) == nil)
  local a = unit(77, 2) t.give_nature(a, false) local first = t.character_now(a, t.CHARACTER[1]) t.give_nature(a, false)
  check('the same again', first == t.character_now(a, t.CHARACTER[1]))
  -- tamed: genes are saved and nothing changes
  fort[77] = true t.forget_character()
  check('fort animal saved', t.character_seen(a) == true and #env.state.merkmale['77'].nerves == 10 and first == t.character_now(a, t.CHARACTER[1]))
  check('only once', t.character_seen(a) == false)
  -- setting for wild animals off: they keep the values of the game
  env.state.wesen_wild = false local b = unit(78, 2, 73)
  check('wild off', t.character_seen(b) == false and b.status.current_soul.personality.traits[e.BRAVERY] == 73)
  fort[78] = true check('wild off, but tamed', t.character_seen(b) == true)
  env.state.wesen_wild = nil env.state.wesen = false local x = unit(79, 1, 61) fort[79] = true
  check('character off', t.character_seen(x) == false and x.status.current_soul.personality.traits[e.BRAVERY] == 61)
  env.state.wesen = nil
  -- bred before the update: gets its genes from the parents, also over two generations
  local ga, gb = unit(90, 2), unit(91, 2) local gc, gd = unit(92, 2), unit(93, 2) fort[90], fort[91], fort[92], fort[93] = true, true, true, true
  env.state.merkmale['90'] = {courage = '1111111111'} env.state.merkmale['91'] = {courage = '1111111111'}
  env.state.children['92'] = {mother = 90, father = 91} env.state.children['93'] = {mother = 92, father = 91}
  check('bred before', t.character_seen(gd) == true and #env.state.merkmale['92'].nerves == 10 and select(2, env.state.merkmale['93'].courage:gsub('1', '')) >= 8)
  -- just born: waits for the birth record
  local y = unit(80, 2, 64) y.age, y.relationship_ids.Mother, fort[80] = 0.01, 77, true
  check('newborn waits', t.character_seen(y) == false and y.status.current_soul.personality.traits[e.BRAVERY] == 64)
  -- inheritance: young of brave parents, a father who is gone, no defect genes
  local m, f = unit(81, 2) , unit(82, 2, 90) fort[81], fort[82] = true, true
  env.state.merkmale['81'] = {courage = '1111111111', nerves = '1111111111', social = '0000000000', drive = '1111100000', grit = '1010101010'}
  env.state.merkmale['82'] = {courage = '1111111111', nerves = '1111111111', social = '0000000000', drive = '1111100000', grit = '1010101010'}
  for _, facet in ipairs(t.REST_FACETS) do m.status.current_soul.personality.traits[e[facet]] = 90 end
  t.keep_character(f) units[82] = nil
  check('father kept', #env.state.wesen_rest['82'] == 40 and t.rest_of_parent(82).TRUST == 90 and not env.state.wesen_rest['82']:find('["\\]'))
  local sum, soc, trust, n, sq = 0, 0, 0, 2000, 0
  for i = 1, n do local y = unit(1000 + i, 2) t.inherit_character(y, m, 81, nil, 82)
    local v = t.character_now(y, t.CHARACTER[1]) sum, sq = sum + v, sq + v * v soc = soc + t.character_now(y, t.CHARACTER[3]) trust = trust + y.status.current_soul.personality.traits[e.TRUST]
    if env.state.merkmale[tostring(1000 + i)].courage:find('[^01]') then check('no defect genes', false) end end
  check('brave line', math.abs(sum / n - 80) < 1.5) check('loner line', math.abs(soc / n - 20) < 1.5)
  check('facets without genes', math.abs(trust / n - 72) < 1.5)
  -- share of the genes in the variety: a bit more than half
  local gv, tv = 10 * 0.25 * t.CHARACTER_STEP ^ 2, t.CHARACTER_SPREAD ^ 2
  check('about 55 %', math.abs(gv / (gv + tv) - 0.55) < 0.02)
  check('levels', t.character_level(24) == 1 and t.character_level(39) == 2 and t.character_level(40) == 3 and t.character_level(60) == 3 and t.character_level(75) == 4 and t.character_level(76) == 5)
  for _, trait in ipairs(t.CHARACTER) do for l = 1, 5 do check('word ' .. trait.id .. l, not t.T('char_' .. trait.id .. '_' .. l):find('<')) end end
  for _, facet in ipairs(t.REST_FACETS) do check('name ' .. facet, not t.T('facet_' .. facet):find('<') and #t.T('facet_' .. facet) <= 22) end
  t.forget_character()
  env.state, env.df.unit, env.df.creature_raw, env.dfhack.units = table.unpack(saved, 1, 4)
end
-- Childhood: learning from the mother, searching, foster mothers, growing up
do
  local names = {'state', 'pasture_of', 'now', 'is_tracked'}
  local saved = {} for _, n in ipairs(names) do saved[n] = env[n] end
  local old = {unit = env.df.unit, raw = env.df.creature_raw, units = env.dfhack.units, world = env.df.global.world}
  local e = env.df.personality_facet_type
  local function kind(id, eggs, tissues, flags) flags = flags or {} flags.LAYS_EGGS = eggs return {creature_id = id, tissue = tissues, caste = {[0] = {flags = {CANNOT_BREATHE_AIR = flags.CANNOT_BREATHE_AIR, NOBONES = flags.NOBONES}, misc = {child_age = 1, grazer = 0}}, {flags = flags, misc = {child_age = 1, grazer = 0}}}} end
  local hair, none = {{id = 'SKIN'}, {id = 'HAIR'}}, {{id = 'SKIN'}}
  local raws = {[1] = kind('HORSE', false, hair), [2] = kind('PYTHON', true, none), [3] = kind('ALLIGATOR', true, none), [4] = kind('SHARK_BLUE', false, none, {CANNOT_BREATHE_AIR = true}),
    [5] = kind('ORCA', false, none, {CANNOT_BREATHE_AIR = true}), [6] = kind('GIANT_CROCODILE_SALTWATER', true, none), [7] = kind('TORTOISE', true, none), [8] = kind('CRETACEOUS_TYRANNOSAURUS', true, none), [9] = kind('ANT', false, none, {NOBONES = true}), [10] = kind('BIRD_DUCK', true, {{id = 'FEATHER'}})}
  for _, r in pairs(raws) do local c = r.caste r.caste = setmetatable({[0] = c[0], c[1]}, {__len = function() return 2 end}) end
  env.df.creature_raw = {find = function(r) return raws[r] end}
  t.forget_childhood() t.forget_character()
  for i, id in ipairs{'GIANT_TOAD', 'OLM_GIANT', 'GIANT_ANACONDA', 'TOAD_GIANT_CAVE'} do raws[10 + i] = kind(id, false, none) raws[10 + i].caste = raws[1].caste check('grows up alone ' .. id, not t.raises_young(10 + i)) end
  local got = {} for i = 1, 10 do got[i] = t.raises_young(i) and 1 or 0 end
  check('who raises its young', table.concat(got) == '1010110101')
  local units, day, zone = {}, 100, {}
  local function add(id, sex, age, value)
    local p = {} for _, f in ipairs(t.FACETS) do p[e[f]] = 50 end
    p[e.BRAVERY], p[e.STRESS_VULNERABILITY], p[e.ANXIETY_PROPENSITY], p[e.TRUST] = value, 100 - value, 100 - value, value
    units[id] = {id = id, race = 1, caste = 0, sex = sex, age = age, pos = {x = 0, y = 0, z = 0}, general_refs = {}, birth_year = 1, birth_time = id,
      relationship_ids = {Mother = -1, Father = -1}, status = {current_soul = {personality = {traits = p}}}}
    return units[id]
  end
  env.df.unit = {find = function(id) return units[id] end}
  env.is_tracked = function() return true end
  env.pasture_of = function(u) return zone[u.id] end
  env.now = function() return day * t.TICKS_PER_DAY_SCAN end
  env.dfhack.units = {isFortControlled = function() return true end, isDead = function(u) return u.dead or false end, isActive = function(u) return not u.gone end,
    isAdult = function(u) return u.age >= 1 end, isFemale = function(u) return u.sex == 0 end, getAge = function(u) return u.age end, getReadableName = function(u) return 'Horse ' .. u.id end}
  local function day_on(n) for _ = 1, n or 1 do day = day + 1
    local list = {} for _, u in pairs(units) do list[#list + 1] = u u.age = u.age + 1 / 336 end table.sort(list, function(a, b) return a.id < b.id end)
    env.df.global.world = {units = {active = list}} t.childhood_daily() end end
  local function fresh() env.state = t.default_state() for k in pairs(units) do units[k] = nil end for k in pairs(zone) do zone[k] = nil end
    local a, b = add(1, 0, 5, 20), add(2, 0, 5, 90) local x, y = add(11, 1, 0, 50), add(12, 1, 0, 50) x.relationship_ids.Mother, y.relationship_ids.Mother = 1, 2 return a, b, x, y end
  -- a whole childhood with a timid mother: half of the way to her
  local a, b, x, y = fresh() zone[1], zone[11], zone[2], zone[12] = 7, 7, 8, 8
  day_on(100) local k = env.state.kindheit['11']
  check('learns every day', k.t == 100 and k.m == 1 and k.w == 0 and k.s[1] == 2000)
  day_on(240)
  check('grown up', env.state.kindheit['11'].e == 100 and t.character_now(x, t.CHARACTER[1]) == 35 + 8 and t.character_now(x, t.CHARACTER[2]) == 35 + 8)   -- + 8: a stallion
  check('brave mother', t.character_now(y, t.CHARACTER[1]) == 70 + 8 and env.state.kindheit['12'].c[1] == 20 and env.state.kindheit['12'].n == 'Horse 2')
  check('trust a quarter', x.status.current_soul.personality.traits[e.TRUST] == 43 or x.status.current_soul.personality.traits[e.TRUST] == 42)
  check('genes untouched', next(env.state.merkmale) == nil)
  day_on(3) check('only once', t.character_now(x, t.CHARACTER[1]) == 35 + 8)
  -- foals swapped: a week of missing her, then the other mare is the foster mother
  a, b, x, y = fresh() zone[1], zone[11], zone[2], zone[12] = 7, 7, 8, 8
  day_on(10) zone[11], zone[12] = 8, 7 day_on(t.SEARCH_DAYS)
  k = env.state.kindheit['11'] check('misses its mother', k.t == 10 and k.w == t.SEARCH_DAYS and k.m == 1 and x.following == nil)
  day_on(1) check('foster mother', k.m == 2 and k.w == 0 and k.t == 11 and x.following == b and env.state.kindheit['12'].m == 1)
  day_on(20) check('stays with her', k.m == 2 and k.t == 31 and k.by['2'] == 21)
  -- the foster mother dies, the own mother is there again: at once
  b.dead = true zone[11] = 7 day_on(1) check('own mother back', k.m == 1 and k.w == 0 and x.following == a)
  -- nobody who gave birth not long ago
  a, b, x, y = fresh() a.dead = true y.relationship_ids.Mother = -1 zone[11], zone[2], zone[12] = 8, 8, 8 day_on(30)
  check('no foster mother', env.state.kindheit['11'].t == 0 and env.state.kindheit['11'].w == 30)
  t.note_birth(2) day_on(1) check('after a birth', env.state.kindheit['11'].m == 2 and env.state.kindheit['12'].m == 2)
  -- without pastures: near by
  a, b, x, y = fresh() a.pos.x = 10 x.pos.x = 0 day_on(1) check('near', env.state.kindheit['11'].t == 1)
  a.pos.x, a.pos.z = 30, 2 day_on(1) check('roaming', env.state.kindheit['11'].t == 2) env.state.kindheit['11'].t = 1 a.pos.z = 0
  a.pos.x = 31 b.pos.x = 90 y.pos.x = 90 day_on(1) check('far', env.state.kindheit['11'].t == 1 and env.state.kindheit['11'].w == 1)
  -- the young with the fewest rivals: two orphans, two mares
  a, b, x, y = fresh() local c = add(3, 0, 5, 50) t.note_birth(3) a.gone, b.dead = true, true local d = add(4, 0, 5, 50) t.note_birth(4) day_on(t.SEARCH_DAYS + 1)
  check('shared out', env.state.kindheit['11'].m ~= env.state.kindheit['12'].m)
  -- rows of the page
  for _, know in ipairs{0, 1, 2} do local rows = t.childhood_rows(x, know) check('rows ' .. know, #rows == (know == 0 and 2 or 4) and not rows[2].text:find('<')) end
  y.dead = true day_on(1) check('dead young forgotten', env.state.kindheit['12'] == nil)
  env.state.wesen = false check('no rows when off', t.childhood_rows(x, 2) == nil)
  -- Brave sexes and mothers (section 7k)
  env.state = t.default_state() t.forget_bonus()
  raws[20], raws[21], raws[22], raws[23] = kind('BIRD_CHICKEN', true, {{id = 'FEATHER'}}), kind('GIANT_SNOWY_OWL', true, {{id = 'FEATHER'}}), kind('HYENA', false, hair), kind('RABBIT', false, hair)
  raws[24], raws[25], raws[26] = kind('GIANT_EAGLE', true, {{id = 'FEATHER'}}), kind('PYTHON', true, none), kind('DOG', false, hair)
  for i = 20, 26 do local c = raws[i].caste raws[i].caste = setmetatable({[0] = c[0], c[1]}, {__len = function() return 2 end}) end
  local function bonus(r) local a, b = t.sex_bonus_of(r) return a .. '/' .. b .. '/' .. t.mother_bonus_of(r) end
  check('bonus by kind', bonus(20) == '1/15/15' and bonus(21) == '1/15/8' and bonus(22) == '0/15/8' and bonus(23) == '-1/0/0' and bonus(24) == '0/8/8' and bonus(25) == '-1/0/0' and bonus(26) == '-1/0/8' and bonus(1) == '1/8/8')
  for k in pairs(units) do units[k] = nil end for k in pairs(zone) do zone[k] = nil end
  local function bird(id, sex, age, v) local u = add(id, sex, age, v) u.race = 20 return u end
  local function cn(u) return t.character_now(u, t.CHARACTER[1]) .. '/' .. t.character_now(u, t.CHARACTER[2]) end
  local hen, cock, hen2, chick = bird(1, 0, 3, 41), bird(2, 1, 3, 41), bird(3, 0, 3, 41), bird(4, 1, 0, 50)
  chick.relationship_ids.Mother = 1
  day_on(1) check('cock and mother', cn(cock) == '56/56' and cn(hen) == '56/56' and cn(hen2) == '41/41' and cn(chick) == '50/50')
  day_on(5) check('only once', cn(cock) == '56/56' and cn(hen) == '56/56')
  check('not learned', env.state.kindheit['4'].s[1] == 6 * 41 and env.state.kindheit['4'].s[2] == 6 * 41)
  check('lines', #t.bonus_lines(cock, 1) == 1 and #t.bonus_lines(hen, 1) == 2 and #t.bonus_lines(hen2, 0) == 1 and t.bonus_lines(hen, 1)[2].text:find('15') and not t.bonus_lines(hen, 0)[2].text:find('15') and #t.bonus_lines(chick, 1) == 1)
  chick.gone = true day_on(1) check('young gone', cn(hen) == '41/41' and env.state.mut['1'] == nil and env.state.mut['2'] ~= nil)
  chick.gone = false day_on(1) check('young back', cn(hen) == '56/56')
  env.state.mut_extra = false day_on(1) check('bonus off', cn(hen) == '41/41' and cn(cock) == '41/41' and next(env.state.mut) == nil and #t.bonus_lines(hen, 1) == 0)
  env.state.mut_extra = nil day_on(1) check('bonus on again', cn(hen) == '56/56' and cn(cock) == '56/56')
  day_on(345) check('chick grown up', chick.age >= 1 and cn(hen) == '41/41' and env.state.mut['4'] and env.state.kindheit['4'].e == 100)
  check('grown cock: learned, then the bonus', t.character_now(chick, t.CHARACTER[1]) == 46 + 15 or t.character_now(chick, t.CHARACTER[1]) == 45 + 15)
  -- at the limit exactly what arrived is taken back
  local wild = bird(5, 0, 3, 95) local cub = bird(6, 1, 0, 50) cub.relationship_ids.Mother = 5 day_on(1)
  check('limit', cn(wild) == '100/100' and env.state.mut['5'].m[1] == 5) cub.dead = true day_on(1) check('limit back', cn(wild) == '95/95')
  -- wild mothers
  env.dfhack.units.isFortControlled = function() return false end env.state = t.default_state() cub.dead = false wild.dead = false
  day_on(1) check('wild mother', env.state.mut['5'] and env.state.mut['5'].m and next(env.state.kindheit) == nil and env.state.mut['2'] == nil)
  env.state.wesen_wild = false day_on(1) check('wild off', env.state.mut['5'] == nil and cn(wild) == '95/95')
  -- written anew: the old note is gone, a grown-up gets the bonus of its sex again
  env.state.wesen_wild = nil env.state.mut = {['2'] = {g = {9, -9, -9}}} t.give_nature(cock, true) local g1 = cn(cock) t.give_nature(cock, true) check('written anew', cn(cock) == g1 and env.state.mut['2'].g[1] == 15)
  t.give_nature(cock, false) check('wild: not noted', cn(cock) == g1 and env.state.mut['2'] == nil)
  t.bonus_restore() t.forget_bonus()
  for _, n in ipairs(names) do env[n] = saved[n] end
  env.df.unit, env.df.creature_raw, env.dfhack.units, env.df.global.world = old.unit, old.raw, old.units, old.world
  t.forget_childhood() t.forget_character()
end
-- Coats: genes, values, inheritance, wool of other animals
do
  local saved = {env.state, env.df.unit, env.df.creature_raw, env.dfhack.units, env.dfhack.matinfo, env.df.appearance_modifier_type}
  local TYPE = {[0] = 'LENGTH', 'CURLY', 'DENSE', 'CLOSE_SET', 'THICKNESS', 'BROADNESS'}
  env.df.appearance_modifier_type = TYPE
  local function list(l, first) return setmetatable(l, {__index = {}, __len = function() return #l end}) end
  local function kind(id, mods, shear)
    local m, idx = {}, {} for i, x in ipairs(mods) do m[i] = {modifier = {noun = x[1], type = x[2]}} idx[i] = i end
    return {creature_id = id, caste = {[0] = {flags = {}, misc = {grazer = 0}, bp_appearance = {modifiers = m, modifier_idx = idx}, shearable_tissue_layer = shear and {1} or {}}}} end
  local coat = {{'coat', 1}, {'coat', 2}, {'coat', 0}}
  local raws = {[1] = kind('DOG', coat, true), [2] = kind('SHEEP', {{'wool', 1}, {'wool', 2}, {'wool', 0}}, true), [3] = kind('PYTHON', {{'scales', 3}, {'scales', 4}, {'scales', 5}, {'scales', 2}}), [4] = kind('CAT', {}), [5] = kind('GIANT_DOG', coat, true)}
  env.df.creature_raw = {find = function(r) return raws[r] end}
  env.dfhack.matinfo = {find = function(t) return {type = t:find('WOOL') and 50 or 20} end}
  local units, fort = {}, true
  env.df.unit = {find = function(id) return units[id] end}
  env.dfhack.units = {isFortControlled = function() return fort end, getAge = function(u) return u.age or 3 end, isDead = function() return false end}
  t.forget_coats() env.state = t.default_state()
  local function unit(id, race) units[id] = {id = id, race = race, caste = 0, relationship_ids = {Mother = -1, Father = -1},
    appearance = {genes = {appearance = {[0] = id % 250, #'x' * (id * 7 % 250), n = 2}, colors = {[0] = id * 13 % 9}}, bp_modifiers = {100, 100, 100, 100}}} return units[id] end
  env.df.global.world.units = env.df.global.world.units or {} local all0 = env.df.global.world.units.all env.df.global.world.units.all = {}
  check('species without values', t.coat_kind(4) == false and t.coat_genes(unit(1, 4)) == nil and t.coat_seen(units[1]) == false and #t.coat_rows(units[1]) == 0)
  local a = unit(2, 1) local g = t.coat_genes(a)
  check('genes of outsiders', #g.coat == 22 and g.scales == nil and t.coat_genes(a).coat == g.coat and next(env.state.merkmale) == nil)
  t.coat_seen(a) local v = t.coat_values(g.coat) local m = a.appearance.bp_modifiers
  check('values written', m[1] == v.CURLY and m[2] == v.DENSE and m[3] == v.LENGTH)
  -- the share of curly genes: one dog in ten carries one
  local n, sheep = 0, 0 for i = 1, 4000 do local x = unit(100 + i, 1) if t.coat_from_text(1, 'a' .. i).coat:sub(1, 2):find('1') then n = n + 1 end if t.coat_from_text(2, 'a' .. i).coat:sub(1, 2) == '11' then sheep = sheep + 1 end units[100 + i] = nil end
  check('rare curls', math.abs(n / 4000 - 0.0975) < 0.02 and math.abs(sheep / 4000 - 0.49) < 0.04)
  -- extremes
  local top, low = t.coat_values(('1'):rep(22)), t.coat_values(('0'):rep(22))
  check('coat values', top.CURLY == 192 and top.LENGTH == 285 and top.DENSE == 150 and low.CURLY == 4 and low.LENGTH == 22 and low.DENSE == 50)
  local st, sl = t.scale_values(('1'):rep(32)), t.scale_values(('0'):rep(30) .. '10')
  check('scale values', st.CLOSE_SET == 150 and st.DENSE == 50 and sl.BROADNESS == 10 and sl.DENSE == 100)
  check('woolly', t.is_woolly(('1'):rep(22)) and not t.is_woolly('01' .. ('1'):rep(20)) and not t.is_woolly(('1'):rep(6) .. '01' .. ('1'):rep(14)))
  -- inheritance: from both parents, also when the father is gone
  local mo, fa = unit(3, 1), unit(4, 1) env.state.merkmale['3'], env.state.merkmale['4'] = {coat = ('1'):rep(22)}, nil
  t.keep_coat(fa) local fg = env.state.merkmale['4'].coat check('father kept', fg == t.coat_genes(fa).coat) units[4] = nil
  local fit, odd = 0, 0 for i = 1, 500 do local y = unit(5000 + i, 1) t.inherit_coat(y, mo, 3, nil, 4) local c = env.state.merkmale[tostring(5000 + i)].coat
    for p = 1, 21, 2 do if c:sub(p, p) == '1' and fg:sub(p, p + 1):find(c:sub(p + 1, p + 1)) then fit = fit + 1 else odd = odd + 1 end end units[5000 + i] = nil end
  check('pairs from both', odd / (fit + odd) < 0.01)
  local s1, s2, s3 = unit(6, 3), unit(7, 3), unit(8, 3) t.inherit_coat(s3, s1, 6, s2, 7) check('scales inherited', #env.state.merkmale['8'].scales == 32 and env.state.merkmale['8'].coat == nil)
  -- wool of a dog: grows from the first look on, by itself up to 300
  t.write_coat(mo) check('wool begins', env.state.vlies['3'] == 285 and mo.appearance.bp_modifiers[3] == 285)
  env.state.vlies['3'] = 12 mo.appearance.bp_modifiers[3] = 100 t.write_coat(mo) check('length after loading', mo.appearance.bp_modifiers[3] == 12)
  local rows = t.coat_rows(mo) check('rows', #rows == 4 and rows[4].now == '4%' and rows[2].now == '12%' and rows[1].word == 'coiled' and #rows[3].genes == 10)
  check('rows of scales', #t.coat_rows(s3) == 4)
  check('threads', t.fleece_threads(500) == 1 and t.fleece_threads(500, true) == 1 and t.fleece_threads(3000) == 5 and t.fleece_threads(5000) == 7 and t.fleece_threads(50000) == 10 and t.fleece_threads(1) == 1)
  -- bred before the update: from the parents, once
  local old = unit(9, 1) env.state.children['9'] = {mother = 3, father = 4} check('bred before', t.coat_seen(old) == true and env.state.merkmale['9'].coat ~= nil and t.coat_seen(old) == false)
  -- just born waits, off does nothing
  local y = unit(10, 1) y.age, y.relationship_ids.Mother = 0.01, 3 check('newborn waits', t.coat_seen(y) == false and y.appearance.bp_modifiers[1] == 100)
  env.state.fell = false local z = unit(11, 1) check('coat off', t.coat_seen(z) == false and z.appearance.bp_modifiers[1] == 100 and #t.coat_rows(z) == 0)
  for _, w in ipairs{'CURLY', 'LENGTH', 'DENSE', 'CLOSE_SET', 'THICKNESS', 'BROADNESS'} do for x = 0, 300, 5 do check('word ' .. w .. x, not t.coat_word(w, x):find('<')) end end
  -- values made in memory: a dog, a sheep, a python and a bird without any
  do
    local function vec(first) local v, n = {}, 0 v = setmetatable({insert = function(_, at, x) rawset(v, n, x) n = n + 1 end, erase = function(_, i) for k = i, n - 1 do rawset(v, k, rawget(v, k + 1)) end n = n - 1 end}, {__len = function() return n end}) for _, x in ipairs(first or {}) do v:insert('#', x) end return v end
    local real = ipairs
    local function caste(layers, mods) local parts = vec() for _, l in ipairs(layers) do local ls = vec() for _, n in ipairs(l) do ls:insert('#', {layer_name = n}) end parts:insert('#', {layers = ls}) end
      return {flags = {}, misc = {grazer = 0}, body_info = {body_parts = parts}, shearable_tissue_layer = vec(), bp_appearance = {modifiers = vec(mods), modifier_idx = vec(mods and {0} or nil), part_idx = vec(mods and {0} or nil), layer_idx = vec(mods and {0} or nil)}} end
    local function raw(id, layers, mods, flags) local c = vec() c:insert('#', caste(layers, mods)) c:insert('#', caste(layers, mods)) return {creature_id = id, caste = c, flags = flags or {}} end
    raws[30], raws[31], raws[32] = raw('DOG', {{'SKIN', 'HAIR'}, {'HAIR'}, {'EYE'}}), raw('SHEEP', {{'HAIR'}}, {{modifier = {noun = 'wool', type = 0}}}), raw('CRETACEOUS_VELOCIRAPTOR', {{'FEATHER'}, {'SCALE'}})
    raws[33], raws[34] = raw('RAT', {{'HAIR'}}, nil, {VERMIN_EATER = true}), raw('DWARF', {{'HAIR'}}) raws[34].caste[0].flags.CAN_LEARN = true
    env.ipairs = function(v) local mt = getmetatable(v) if mt and mt.__len and rawget(v, 'insert') then local i = -1 return function() i = i + 1 if i < #v then return i, v[i] end end end return real(v) end
    for k in pairs(TYPE) do if type(k) == 'number' then TYPE[TYPE[k]] = k end end
    env.df.bp_appearance_modifier = {new = function() return {modifier = {ranges = {}, desc_range = {}}, body_parts = vec(), tissue_layer = vec()} end}
    env.df.shearable_tissue_layerst = {new = function() return {part_idx = vec(), layer_idx = vec(), bp_modifiers_idx = vec()} end}
    local mats = {} env.dfhack.matinfo = {find = function(s) if s:find(':HAIR') then return {type = 20} end end, decode = function(a, r) mats[r] = mats[r] or {material = {flags = {}, state_name = {}, state_adj = {}}} return mats[r] end}
    env.state = t.default_state() t.forget_coats()
    local u = {id = 70, race = 30, caste = 1, relationship_ids = {Mother = -1, Father = -1}, appearance = {genes = {appearance = vec{4, 5, 6}, colors = vec{1}}, bp_modifiers = vec()}} units[70] = u env.df.global.world.units.all = {u}
    local k = t.coat_kind(30) local b = raws[30].caste[1].bp_appearance
    check('values made', k.soft == 'coat' and k.hair == 20 and #b.modifiers == 3 and #b.modifier_idx == 6 and b.part_idx[0] == 1 and b.part_idx[1] == 0 and b.layer_idx[1] == 1 and b.modifier_idx[5] == 2 and b.modifiers[1].modifier.noun == 'coat' and b.modifiers[2].id == 2)
    check('can be shorn', #raws[30].caste[0].shearable_tissue_layer == 1 and raws[30].caste[0].shearable_tissue_layer[0].length == 300 and raws[30].caste[0].shearable_tissue_layer[0].bp_modifiers_idx[0] == 4)
    check('animals brought to length', #u.appearance.bp_modifiers == 6)
    t.forget_coats() t.coat_kind(30) check('made only once', #b.modifiers == 3)
    local s = t.coat_kind(31) check('real wool keeps its length', s.wool and #raws[31].caste[0].bp_appearance.modifiers == 3 and #raws[31].caste[0].shearable_tissue_layer == 0 and raws[31].caste[0].bp_appearance.modifiers[1].modifier.noun == 'wool')
    local r = t.coat_kind(32) check('feathers and scales', r.soft == 'feathers' and r.hard and #raws[32].caste[0].bp_appearance.modifiers == 7 and #raws[32].caste[0].shearable_tissue_layer == 0)
    check('no vermin, no people', t.coat_kind(33) == false and t.coat_kind(34) == false and #raws[33].caste[0].bp_appearance.modifiers == 0)
    -- a shorter list (an animal that came with an old one) is mended before writing
    t.coat_kind(30) t.coat_kind(30).at = {} t.coat_known[70] = nil
    u.appearance.bp_modifiers:erase(5) t.coat_made[30] = true t.coat_seen(u) check('mended', #u.appearance.bp_modifiers == 6 and u.appearance.bp_modifiers[0] ~= 100)
    -- hair is called wool only where the species has given some
    check('hair', mats[30] == nil) env.state.wollarten.DOG = true t.forget_coats() t.coat_kind(30) check('called wool', mats[30].material.flags.YARN and mats[30].material.state_name.Solid == 'wool')
    -- off: nothing made; values without a word
    t.coat_kind(30) t.coat_made[30] = true env.state.fell = false t.coat_off() check('off: no words', u.appearance.bp_modifiers[0] == 90 and u.appearance.bp_modifiers[2] == 100 and u.appearance.bp_modifiers[5] == 100)
    raws[35] = raw('CAT', {{'HAIR'}}) check('off: nothing made', t.coat_kind(35) == false and #raws[35].caste[0].bp_appearance.modifiers == 0)
    env.ipairs = nil
  end
  env.df.global.world.units.all = all0
  t.forget_coats()
  env.state, env.df.unit, env.df.creature_raw, env.dfhack.units, env.dfhack.matinfo, env.df.appearance_modifier_type = table.unpack(saved, 1, 6)
end
-- German translation: word order and fallback
check('de loads', t.set_language('de', false))
check('de order', t.T('birth_remarkable', 'stark', 'Kalb') == 'Geboren: Kalb, bemerkenswert stark!')
check('de dull', t.birth_text('Junges', {}, {physical={}, mental={'SPATIAL_SENSE'}, inbred=false}) == 'Geboren: Junges, geistig schwach (schwach: spatial sense).')
check('de both remarkable', t.birth_text('Junges', {{a='STRENGTH', above_max=false, weight=1}}, {physical={'AGILITY'}, mental={'FOCUS'}, inbred=false}) == 'Geboren: Junges, bemerkenswert ' .. t.T('adj_STRENGTH') .. ', aber kränklich und geistig schwach (schwach: agility, focus)!')
check('de fallback', t.T('attr_STRENGTH') == 'Strength')
check('de decimal', t.decimal(12.5, 1) == '12,5')
t.set_language('en', false)
check('en back', t.decimal(12.5, 1) == '12.5')
print(fails == 0 and 'ALL TESTS PASSED' or (fails .. ' FAILED'))
if fails > 0 then os.exit(1) end
