-- Bloodlines: inheritance of attributes, size, metabolism, wool, fertility; population cap (sections 6-7g)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 6. Blend inheritance: young get the parents' average plus noise
--
-- Heritable values (state.erb) are what an animal passes on. Founders get
-- their current values the first time they are needed.

local function snapshot_values(u)
    local e = {p = {}, m = {}}
    for _, a in ipairs(PHYSICAL) do e.p[a] = u.body.physical_attrs[a].value end
    local soul = soul_of(u)
    if soul then
        for _, a in ipairs(MENTAL) do e.m[a] = soul.mental_attrs[a].value end
    end
    return e
end

function heritable_values(u)
    local k = key(u.id)
    if not state.erb[k] then state.erb[k] = snapshot_values(u) end
    return state.erb[k]
end

-- An "average parent" of the species, used when a parent is unknown
function species_median_values(race, caste)
    local e = {p = {}, m = {}}
    for _, a in ipairs(PHYSICAL) do e.p[a] = att_range(race, caste, 'p', a)[3] end
    for _, a in ipairs(MENTAL) do e.m[a] = att_range(race, caste, 'm', a)[3] end
    return e
end

local function blend_value(mother_value, father_value, r)
    local base = ((mother_value or r[3]) + (father_value or r[3])) / 2
    local value
    if roll() < MUTATION_CHANCE then
        local size = MUTATION_MIN + roll() * (MUTATION_MAX - MUTATION_MIN)
        local direction = roll() < 0.5 and -1 or 1
        value = base * (1 + direction * size)
    else
        value = with_spread(base)
    end
    local lo, hi = value_bounds(r)
    return math.floor(math.max(lo, math.min(hi, value)) + 0.5)
end

function inherit_blend(child, mother_values, father_values)
    local e = {p = {}, m = {}}
    for _, a in ipairs(PHYSICAL) do
        local r = att_range(child.race, child.caste, 'p', a)
        e.p[a] = blend_value(mother_values.p[a], father_values.p[a], r)
        set_attribute(child.body.physical_attrs[a], e.p[a], r[3])
    end
    local soul = soul_of(child)
    if soul then
        for _, a in ipairs(MENTAL) do
            local r = att_range(child.race, child.caste, 'm', a)
            e.m[a] = blend_value(mother_values.m[a], father_values.m[a], r)
            set_attribute(soul.mental_attrs[a], e.m[a], r[3])
        end
    end
    state.erb[key(child.id)] = e
end

-------------------------------------------------------------------------------
-- 7. Mendel inheritance
--
-- Each attribute depends on GENE_PAIRS gene pairs. A gene is strong (STRONG
-- or PRIME) or weak (WEAK or DEFECT). value = median + effect * (strong - weak),
-- so all genes strong = species maximum. A young animal gets, for every pair,
-- one random gene from its mother and one from its father; genes never blend.
-- Two DEFECT genes in a pair cost DEFECT_PENALTY, two PRIME genes in a pair
-- give PRIME_BONUS.

local function gene_effect(r)
    return (r[6] - r[3]) / (2 * GENE_PAIRS)
end

function is_strong(g) return g == STRONG or g == PRIME end

local function value_from_genes(genes, r)
    local balance = 0
    for i = 1, #genes do
        balance = balance + (is_strong(genes:sub(i, i)) and 1 or -1)
    end
    return r[3] + gene_effect(r) * balance
end

local function shuffle(t)
    for i = #t, 2, -1 do
        local j = roll(i)
        t[i], t[j] = t[j], t[i]
    end
    return t
end

-- A genotype that produces a given value (for founders and mode switches)
local function genes_for_value(value, r)
    local n = 2 * GENE_PAIRS
    local strong = math.floor(((value - r[3]) / gene_effect(r) + n) / 2 + 0.5)
    strong = math.max(0, math.min(n, strong))
    local t = {}
    for i = 1, n do t[i] = i <= strong and STRONG or WEAK end
    for i = 1, n do
        if t[i] == WEAK and defects_on() and roll() < FOUNDER_DEFECT_CHANCE then t[i] = DEFECT end
    end
    return table.concat(shuffle(t))
end

local function random_genes()
    local t = {}
    for i = 1, 2 * GENE_PAIRS do
        t[i] = roll() < 0.5 and STRONG
            or ((defects_on() and roll() < FOUNDER_DEFECT_CHANCE) and DEFECT or WEAK)
    end
    return table.concat(t)
end

function genotype_valid(g)
    return g and g.p and type(g.p.STRENGTH) == 'string' and #g.p.STRENGTH == 2 * GENE_PAIRS
end

-- Genotype of an animal. If it has none yet (founder), it is derived from the
-- heritable values. u may be nil for an animal that is gone.
function get_genotype(u, id, race, caste)
    if not id or id == -1 then return nil end
    local k = key(id)
    if genotype_valid(state.gen[k]) then return state.gen[k] end
    local e = (u and heritable_values(u)) or state.erb[k]
    if not e then return nil end
    local g = {p = {}, m = {}}
    for _, a in ipairs(PHYSICAL) do
        local r = att_range(race, caste, 'p', a)
        g.p[a] = genes_for_value(e.p[a] or r[3], r)
    end
    for _, a in ipairs(MENTAL) do
        local r = att_range(race, caste, 'm', a)
        g.m[a] = genes_for_value(e.m[a] or r[3], r)
    end
    state.gen[k] = g
    return g
end

-- Genes of one attribute for a young animal: one gene of each pair from each
-- parent, with small chances of mutation. defects/prime: whether defect and
-- prime genes can appear (nil = the fortress settings; traits have their own).
-- rates: optional factors on the chances {flip, defect, prime} (section 7c)
function cross(mother_genes, father_genes, defects, prime, rates)
    if defects == nil then defects = defects_on() end
    if prime == nil then prime = prime_on() end
    mother_genes, father_genes = mother_genes or random_genes(), father_genes or random_genes()
    local t = {}
    for i = 1, GENE_PAIRS do
        for _, parent in ipairs({mother_genes, father_genes}) do
            local pos = 2 * i - 1 + roll(0, 1)
            local g = parent:sub(pos, pos)
            if roll() < GENE_FLIP_CHANCE * (rates and rates.flip or 1) then
                g = is_strong(g) and WEAK or STRONG   -- a defect or prime gene can be lost this way
            end
            if defects and g ~= DEFECT and roll() < DEFECT_MUTATION_CHANCE * (rates and rates.defect or 1) then g = DEFECT end
            if prime and g ~= PRIME and roll() < PRIME_MUTATION_CHANCE * (rates and rates.prime or 1) then g = PRIME end
            table.insert(t, g)
        end
    end
    return table.concat(t)
end

-- Number of expressed defects: pairs where both genes are defect genes
function expressed_defects(genes)
    local n = 0
    for i = 1, #genes - 1, 2 do
        if genes:sub(i, i) == DEFECT and genes:sub(i + 1, i + 1) == DEFECT then n = n + 1 end
    end
    return n
end

-- Prime genes: expressed pairs (both genes prime) and single carrier genes
function prime_counts(genes)
    local pairs_, single = 0, 0
    for i = 1, #genes - 1, 2 do
        local a, b = genes:sub(i, i), genes:sub(i + 1, i + 1)
        if a == PRIME and b == PRIME then pairs_ = pairs_ + 1
        elseif a == PRIME or b == PRIME then single = single + 1 end
    end
    return pairs_, single
end

-- Heritable value from the genes, including defect and prime genes.
-- Returns the value and the upper limit that applies to it.
function genetic_value(genes, r)
    local v = value_from_genes(genes, r)
    local lo, hi = value_bounds(r)
    if defects_on() then v = v * (1 - DEFECT_PENALTY) ^ expressed_defects(genes) end
    if prime_on() then
        local expressed, single = prime_counts(genes)
        v = v * (1 + PRIME_BONUS) ^ expressed * (1 + PRIME_CARRIER_BONUS) ^ single
        if expressed > 0 then hi = 5000 end
    end
    return math.max(lo, math.min(hi, v)), hi
end

function inherit_mendel(child, mother_genotype, father_genotype, rates)
    local g, e = {p = {}, m = {}}, {p = {}, m = {}}
    local function one(kind, a, obj)
        local r = att_range(child.race, child.caste, kind, a)
        local genes = cross(mother_genotype and mother_genotype[kind][a],
                            father_genotype and father_genotype[kind][a], nil, nil, rates)
        g[kind][a] = genes
        local base, hi = genetic_value(genes, r)
        e[kind][a] = math.floor(base + 0.5)
        -- small non-heritable deviation, so siblings with equal genes differ a little
        local lo = value_bounds(r)
        set_attribute(obj, math.floor(math.max(lo, math.min(hi, with_spread(base))) + 0.5), r[3])
    end
    for _, a in ipairs(PHYSICAL) do one('p', a, child.body.physical_attrs[a]) end
    local soul = soul_of(child)
    if soul then
        for _, a in ipairs(MENTAL) do one('m', a, soul.mental_attrs[a]) end
    end
    state.gen[key(child.id)] = g
    state.erb[key(child.id)] = e   -- so that switching to blend mode later still works
end

-------------------------------------------------------------------------------
-- 7b. Trait genes: size
--
-- Traits have GENE_PAIRS gene pairs of their own, saved in state.merkmale
-- ([unit id] = {size = '1010011010'}), apart from the attribute genotype.
-- Size acts equally on every size dimension of the species (height, length,
-- broadness; snakes and worms only have length). Strong and weak genes move
-- each dimension inside the species range (usually 90..110 %). In the size
-- genes a PRIME gene is a giant gene and a DEFECT gene a stunting gene:
-- expressed giant or stunting pairs compound (SIZE_STEPS) and may leave the
-- natural range, up to SIZE_CAP or down to SIZE_FLOOR of the species median.
-- The game's own genes (unit.appearance.genes) are never changed, because
-- the father detection compares them; the mod writes only the size values
-- (unit.appearance.body_modifiers) of a young animal at its birth.
-- Globals, not locals: the main chunk is at its local limit.

SIZE_DIMS = {HEIGHT = true, LENGTH = true, BROADNESS = true}
SIZE_STEPS = {0.04, 0.07, 0.10, 0.13, 0.16}   -- 1st .. 5th expressed giant or stunting pair
SIZE_CARRIER = 0.01            -- a single giant gene +1 %, a single stunting gene -1 % (per dimension)
SIZE_CAP = 3 ^ (1 / 3)         -- at most 3 times the average volume (about 144 % per dimension)
SIZE_FLOOR = (1 / 3) ^ (1 / 3) -- at least a third of it (about 69 % per dimension)
GIANT_STEP_FACTOR = 0.5        -- giant species (GIANT_*): half steps ...
GIANT_CAP = 1.5 ^ (1 / 3)      -- ... and at most 1.5 times the volume (about 114.5 %)
SIZE_JITTER = 2                -- non-heritable deviation per dimension (percent points), rolled at birth

function size_genes_on()
    return inheritance_mode() == 'mendel' and setting('groesse', DEFAULTS.size_genes) and true or false
end

function is_giant_species(race)
    local raw = df.creature_raw.find(race)
    return raw and raw.creature_id:find('^GIANT_') ~= nil or false
end

-- Whether giant and stunting genes appear and act in this species
function giants_act(race)
    if not setting('riesen', DEFAULTS.gigantism) then return false end
    return not is_giant_species(race) or setting('riesen_arten', DEFAULTS.giant_species) and true or false
end

-- Size dimensions of a caste: {{i = modifier index, r = its 7 range values}, ...}
function size_dims(race, caste)
    local dims = {}
    local c = df.creature_raw.find(race).caste[caste]
    for i, m in ipairs(c.body_appearance_modifiers) do
        if SIZE_DIMS[df.appearance_modifier_type[m.modifier.type]] then
            table.insert(dims, {i = i, r = m.modifier.ranges})
        end
    end
    return dims
end

-- Founder genes for a strong-weak balance (-10 .. 10). Weak genes may be
-- hidden defect genes, but never two in a pair: no animal may get an
-- expressed defect (stunting, later infertility or hairlessness) from the
-- update or from being bought.
function founder_trait_genes(balance, defects)
    local n = 2 * GENE_PAIRS
    local strong = math.max(0, math.min(n, math.floor((balance + n) / 2 + 0.5)))
    local t = {}
    for i = 1, n do t[i] = i <= strong and STRONG or WEAK end
    for i = 1, n do
        if t[i] == WEAK and defects and roll() < FOUNDER_DEFECT_CHANCE then t[i] = DEFECT end
    end
    shuffle(t)
    for i = 1, n - 1, 2 do
        if t[i] == DEFECT and t[i + 1] == DEFECT then t[i + 1] = WEAK end
    end
    return table.concat(t)
end

-- Size genes that fit the animal's current size
function size_genes_from_unit(u)
    local dims = size_dims(u.race, u.caste)
    if #dims == 0 then return nil end
    local sum = 0
    for _, d in ipairs(dims) do
        local v = u.appearance.body_modifiers[d.i] or d.r[3]
        sum = sum + (v - d.r[3]) / math.max(0.001, gene_effect(d.r))
    end
    return founder_trait_genes(sum / #dims, giants_act(u.race))
end

TRAIT_FROM_UNIT = {size = size_genes_from_unit}

-- Genes of a trait. Animals without saved genes (founders, animals from
-- before the update) get genes that fit what they are now. Returns the genes
-- and true if they were just created (the caller saves them).
function trait_genes(u, id, trait)
    if not id or id == -1 then return nil end
    state.merkmale = state.merkmale or {}
    local k = key(id)
    local saved = state.merkmale[k]
    if saved and type(saved[trait]) == 'string' and #saved[trait] == 2 * GENE_PAIRS then
        return saved[trait], false
    end
    local genes = u and TRAIT_FROM_UNIT[trait](u)
    if not genes then return nil end
    state.merkmale[k] = saved or {}
    state.merkmale[k][trait] = genes
    big_changed('merkmale', k)
    return genes, true
end

-- Factor of the giant and stunting genes, the number of expressed giant and
-- stunting pairs, and the single giant and stunting genes
function size_multiplier(genes, race)
    local giant, giant_single = prime_counts(genes)
    local stunt, stunt_single = expressed_defects(genes), 0
    for i = 1, #genes - 1, 2 do
        if (genes:sub(i, i) == DEFECT) ~= (genes:sub(i + 1, i + 1) == DEFECT) then
            stunt_single = stunt_single + 1
        end
    end
    if not giants_act(race) then return 1, 0, 0, 0, 0 end
    local step = is_giant_species(race) and GIANT_STEP_FACTOR or 1
    local m = 1
    for n = 1, math.min(giant, #SIZE_STEPS) do m = m * (1 + SIZE_STEPS[n] * step) end
    for n = 1, math.min(stunt, #SIZE_STEPS) do m = m * (1 - SIZE_STEPS[n] * step) end
    m = m * (1 + SIZE_CARRIER) ^ giant_single * (1 - SIZE_CARRIER) ^ stunt_single
    return m, giant, stunt, giant_single, stunt_single
end

-- Value of one size dimension (percent) from the genes; jitter in percent points
function size_value(genes, r, race, jitter)
    local m, giant, stunt = size_multiplier(genes, race)
    local v = value_from_genes(genes, r) * m + (jitter or 0)
    local lo = stunt > 0 and r[3] * SIZE_FLOOR or r[0]
    local hi = giant > 0 and r[3] * (is_giant_species(race) and GIANT_CAP or SIZE_CAP) or r[6]
    return math.floor(math.max(lo, math.min(hi, v)) + 0.5)
end

-- Heritable volume factor (no jitter): product of all dimensions / medians
function size_volume(genes, race, caste)
    local f = 1
    for _, d in ipairs(size_dims(race, caste)) do
        f = f * size_value(genes, d.r, race) / d.r[3]
    end
    return f
end

-- Size genes and size of a young animal, at its birth
function inherit_size(child, mother, mother_id, father, father_id, rates)
    if not size_genes_on() then return end
    local dims = size_dims(child.race, child.caste)
    if #dims == 0 then return end
    local giants = giants_act(child.race)
    local mg = trait_genes(mother, mother_id, 'size') or founder_trait_genes(0, giants)
    local fg = trait_genes(father, father_id, 'size') or founder_trait_genes(0, giants)
    local genes = cross(mg, fg, giants, giants, rates and {flip = rates.flip, defect = rates.defect, prime = rates.giant})
    local k = key(child.id)
    state.merkmale[k] = state.merkmale[k] or {}
    state.merkmale[k].size = genes
    big_changed('merkmale', k)
    for _, d in ipairs(dims) do
        local jitter = (roll() + roll() - 1) * SIZE_JITTER
        child.appearance.body_modifiers[d.i] = size_value(genes, d.r, child.race, jitter)
    end
end

-------------------------------------------------------------------------------
-- 7c. Fresh blood, wildness and depth: hidden mutation bonuses
--
-- No settings, no display of the bonus itself (decided 2026-12-05/12):
-- - Fresh blood: young of a bought (x1.5) or wild-caught (x3) parent get
--   prime-like genes (prime, giant) more often, only if the parents are not
--   related (inbreeding 0), fading over the parent's first 5 litters
--   (FRESH_FADE). Purely positive: defect and flip rates unchanged.
-- - Wildness: in a savage biome giant genes appear twice as often.
-- - Depth: the deeper the mother was when she conceived, the more of every
--   kind of mutation (flips, defects, prime-like genes) her young get.
-- Origin is learnt by watching: an animal seen wild or as a caravan's goods
-- and later tame and owned by the fortress was wild-caught or bought. It is
-- set once and never changed. Globals: the main chunk is at its local limit.

ORIGIN_BONUS = {wild = 3, gekauft = 1.5}
-- the bonus fades with the parent's litters (user 2026-12-13): litters 1-3
-- full, 4th half the extra, 5th a quarter, then none (wild x3, x3, x3, x2,
-- x1.5; bought x1.5, x1.5, x1.5, x1.25, x1.125). Only litters that got the
-- bonus count (a related partner uses none up).
FRESH_FADE = {1, 1, 1, 0.5, 0.25}
SAVAGE_GIANT_BONUS = 2      -- giant genes in a savage biome
SAVAGE_FROM = 66            -- DF's savagery 0..100; from 66 the biome counts as savage
TICKS_PER_DAY_SCAN = 1200   -- the main loop forgets gone animals once a day
last_prune_day = last_prune_day
FULL_SCAN_TICKS = 100       -- how often the main loop looks at every unit (see scan)
last_full_scan = -1
last_full_save = nil        -- game day of the last full rebuild of the saved text
-- by the layer the mother was in at conception (map feature start_depth);
-- surface and anything above the first cavern layer: 1
DEPTH_FACTORS = {[0] = 1.25, [1] = 1.5, [2] = 2, [3] = 2, [4] = 6}   -- caverns 1..3, magma sea, underworld

-- Top z of each underground layer on the current map, from the map blocks
-- (once per map; tiles between two layers count as the layer above them)
layer_tops_cache = layer_tops_cache or {}
function layer_tops()
    local map = df.global.world.map
    local id = tostring(loaded_site) .. ':' .. map.z_count .. ':' .. #map.map_blocks
    if layer_tops_cache.id == id then return layer_tops_cache.tops end
    local tops = {}
    for _, b in ipairs(map.map_blocks) do
        if b.global_feature >= 0 then
            local fi = dfhack.maps.getGlobalInitFeature(b.global_feature)
            local d = fi and fi.start_depth
            if d and d >= 0 and (not tops[d] or b.map_pos.z > tops[d]) then tops[d] = b.map_pos.z end
        end
    end
    layer_tops_cache = {id = id, tops = tops}
    return tops
end

-- Underground layer at a position: -1 surface (or above the caverns),
-- 0..2 cavern layers, 3 magma sea, 4 underworld
function layer_at(pos)
    if not pos or pos.z < 0 then return -1 end
    local b = dfhack.maps.getTileBlock(pos)
    if b and b.global_feature >= 0 then
        local fi = dfhack.maps.getGlobalInitFeature(b.global_feature)
        if fi and fi.start_depth >= 0 then return fi.start_depth end
    end
    local layer = -1
    for d, top in pairs(layer_tops()) do
        if pos.z <= top and d > layer then layer = d end
    end
    return layer
end

-- Savagery (0..100) of the biome at a position
function savagery_at(pos)
    local ok, v = pcall(function()
        local x, y = dfhack.maps.getTileBiomeRgn(pos)
        return dfhack.maps.getRegionBiome(x, y).savagery
    end)
    return ok and v or 0
end

-- Watches one animal for its origin; returns true if the state changed.
-- seen: 'w' = seen wild, 'h' = seen as goods of a caravan
function watch_origin(u)
    local k = key(u.id)
    if state.herkunft[k] then return false end
    local fort = dfhack.units.isFortControlled(u)
    local seen = state.gesehen[k]
    if fort then
        if seen and dfhack.units.isTame(u) then
            state.herkunft[k] = seen == 'w' and 'wild' or 'gekauft'
            state.gesehen[k] = nil
            return true
        end
        return false
    end
    if seen then return false end
    if u.civ_id == -1 and not dfhack.units.isTame(u) then
        state.gesehen[k] = 'w'
        return true
    elseif u.flags1.forest or u.flags1.merchant then
        state.gesehen[k] = 'h'
        return true
    end
    return false
end

-- Forgets watched animals that are gone (dead, left the map); once a day
function prune_seen()
    local changed = false
    for k in pairs(state.gesehen) do
        local u = df.unit.find(tonumber(k))
        if not u or dfhack.units.isDead(u) or not dfhack.units.isActive(u) then
            state.gesehen[k] = nil
            changed = true
        end
    end
    -- fat modifiers, wool growth and hairless marks of dead animals (animals
    -- that only left the map keep theirs: they may come back)
    for _, name in ipairs{'fett_mod', 'wolle_acc', 'kahl', 'mod_pasture'} do
        for k in pairs(state[name] or {}) do
            local u = df.unit.find(tonumber(k))
            if not u or dfhack.units.isDead(u) then
                state[name][k] = nil
                changed = true
            end
        end
    end
    -- roles of pastures that were removed
    for k in pairs(state.pasture_roles or {}) do
        if not df.building.find(tonumber(k)) then
            state.pasture_roles[k] = nil
            changed = true
        end
    end
    for k in pairs(state.pasture_species or {}) do
        if not (state.pasture_roles or {})[k] then state.pasture_species[k] = nil changed = true end
    end
    return changed
end

-- Fresh blood factor of one parent for a litter. state.frisch[id] =
-- {n = litters that got the bonus, w = key of the last one}; the young of
-- one litter share the same litter key, so a litter counts once.
function fresh_factor(id, litter_key)
    local origin = id and id ~= -1 and state.herkunft[key(id)]
    local base = ORIGIN_BONUS[origin]
    if not base then return 1 end
    state.frisch = state.frisch or {}
    local rec = state.frisch[key(id)] or {n = 0}
    if not litter_key or rec.w ~= litter_key then
        rec = {n = rec.n + 1, w = litter_key}
        state.frisch[key(id)] = rec
    end
    local fade = FRESH_FADE[rec.n]
    if not fade then return 1 end
    return 1 + (base - 1) * fade
end

-- Mutation factors for one young: {flip, defect, prime, giant}.
-- coi: inbreeding of the litter; layer: where the mother conceived (nil =
-- surface); litter_key: the same for all young of one litter or clutch
function mutation_rates(u, mother_id, father_id, coi, layer, litter_key)
    local depth = DEPTH_FACTORS[layer or -1] or 1
    local fresh = 1
    if coi == 0 then
        for _, id in ipairs({mother_id, father_id}) do
            fresh = math.max(fresh, fresh_factor(id, litter_key))
        end
    end
    local savage = savagery_at(u.pos) >= SAVAGE_FROM and SAVAGE_GIANT_BONUS or 1
    return {flip = depth, defect = depth, prime = depth * fresh, giant = depth * fresh * savage}
end

-------------------------------------------------------------------------------
-- 7d. Metabolism and fat
--
-- Metabolism has GENE_PAIRS gene pairs of its own (state.merkmale[id].meta);
-- a strong gene is a fast one, a weak gene a slow one. M = 100 + 2 * (fast -
-- slow), so 80 .. 120 %; an expressed prime pair x1.05, a defect pair x0.88.
-- Once a day the mod moves each fortress animal's fat a little towards its
-- fat target, lets grazers eat more or less (food need from metabolism and
-- body size) and turns the fat into an Agility and Endurance modifier around
-- a neutral point: lean animals are quicker, fat ones slower. Vanilla has no
-- fat target, and fat changes no attribute. The game's fat maximum
-- (1,000,000) stays. (Not quite, measured 2026-12-23: the game pulls every
-- grazer down to 1,000,000 - 500 x Recuperation, faster the higher its
-- Recuperation is; see "given back" in metabolism_day.) Decided 2026-12-04 (roadmap phase 4) and 2026-12-12
-- (food need also by size). Globals: the main chunk is at its local limit.

META_STEP = 2                   -- each fast gene +2 %, each slow gene -2 %
META_PRIME, META_DEFECT = 1.05, 0.88   -- expressed prime / defect pair
FAT_MAX = 1000000               -- the game's maximum
FAT_TARGET_MID = 500000         -- fat target of M = 100
FAT_PER_SLOW, FAT_PER_FAST = 12500, 7500   -- per % below / above 100
FAT_TARGET_CAP = 900000
FAT_STEP_PER_DAY = 1500         -- normal to fat (+250,000) takes about half a year
FOOD_PRIME, FOOD_DEFECT, FOOD_CARRIER = 0.80, 1.20, 0.02   -- food need per pair / single gene
FOOD_MIN, FOOD_MAX = 0.5, 1.6   -- limits of the metabolism part of the food need
FOOD_SIZE_EXPONENT = 0.75       -- a larger body eats more: (volume factor) ^ 0.75
-- Appetite (user 2026-12-13): below its fat target an animal eats more and
-- gains faster until it is back (x1.7 at CATCH_UP_FAT or less, linear to x1
-- at the target); prime genes damp that extra (an efficient metabolism
-- craves less: per expressed pair and per single prime gene). Far above
-- the target it eats less and loses faster (x0.5 at HOLD_BACK_FAT or more);
-- defect genes damp that (it keeps eating too much and loses slowly).
CATCH_UP_MAX, CATCH_UP_FAT = 1.7, 50000
CATCH_UP_PRIME_PAIR, CATCH_UP_PRIME_GENE = 0.7, 0.9   -- the extra is multiplied by these
HOLD_BACK_MIN, HOLD_BACK_FAT = 0.5, 950000
HOLD_BACK_DEFECT_PAIR, HOLD_BACK_DEFECT_GENE = 0.7, 0.9   -- eating less and losing fat, multiplied by these
GRAZE_UNITS_MAX = 8             -- grass units per day, the game's own ceiling
HUNGER_SAFE = 20000             -- extra hunger only below this (far from starving)
NEUTRAL_PRIME, NEUTRAL_DEFECT = 150000, 80000   -- neutral point per prime / defect pair
NEUTRAL_MIN, NEUTRAL_MAX = 300000, 800000
LEAN_RANGE = 250000             -- this far below the neutral point gives the full bonus
-- lean: a slight bonus; fat: a clear malus (user 2026-12-13)
LEAN_AGILITY, LEAN_ENDURANCE = 0.06, 0.04
FAT_AGILITY, FAT_ENDURANCE = 0.30, 0.20
-- underfed: far below its own fat target an animal heals worse, gets ill
-- more easily and is a little less tough (user 2026-12-13). No penalty
-- down to STARVE_GRACE below the target, the full one at no fat at all.
STARVE_GRACE = 0.25
STARVE_RECUPERATION, STARVE_DISEASE, STARVE_TOUGHNESS = 0.25, 0.25, 0.10
-- attributes the fat changes, with their short keys in state.fett_mod
FAT_ATTRS = {a = 'AGILITY', e = 'ENDURANCE', r = 'RECUPERATION', d = 'DISEASE_RESISTANCE', t = 'TOUGHNESS'}

function metabolism_on()
    return inheritance_mode() == 'mendel' and setting('stoffwechsel', DEFAULTS.metabolism) and true or false
end

-- Counts in a trait genotype: strong genes, expressed prime and defect pairs,
-- single prime and defect genes
function gene_counts(genes)
    local strong = 0
    for i = 1, #genes do if is_strong(genes:sub(i, i)) then strong = strong + 1 end end
    local prime, prime_single = prime_counts(genes)
    local defect, defect_single = expressed_defects(genes), 0
    for i = 1, #genes - 1, 2 do
        if (genes:sub(i, i) == DEFECT) ~= (genes:sub(i + 1, i + 1) == DEFECT) then
            defect_single = defect_single + 1
        end
    end
    if not prime_on() then prime, prime_single = 0, 0 end
    if not defects_on() then defect, defect_single = 0, 0 end
    return strong, prime, defect, prime_single, defect_single
end

-- Metabolism (percent) and everything that follows from it
function metabolism_of(genes)
    local strong, prime, defect, prime_single, defect_single = gene_counts(genes)
    local m = (100 + META_STEP * (2 * strong - #genes)) * META_PRIME ^ prime * META_DEFECT ^ defect
    local target = m < 100 and FAT_TARGET_MID + (100 - m) * FAT_PER_SLOW
        or FAT_TARGET_MID - (m - 100) * FAT_PER_FAST
    target = math.max(0, math.min(FAT_TARGET_CAP, target))
    local food = m / 100 * FOOD_PRIME ^ prime * FOOD_DEFECT ^ defect
        * (1 - FOOD_CARRIER) ^ prime_single * (1 + FOOD_CARRIER) ^ defect_single
    food = math.max(FOOD_MIN, math.min(FOOD_MAX, food))
    local neutral = FAT_TARGET_MID + NEUTRAL_PRIME * prime - NEUTRAL_DEFECT * defect
    neutral = math.max(NEUTRAL_MIN, math.min(NEUTRAL_MAX, neutral))
    return {m = m, target = target, food = food, neutral = neutral, prime = prime, defect = defect,
        prime_single = prime_single, defect_single = defect_single}
end

-- Attribute modifiers (whole percent, keys as in FAT_ATTRS) of a fat value:
-- Agility and Endurance around the neutral point, and the underfed penalty
-- below the fat target
function fat_effect(fat, neutral, target)
    local function pct(x) return x >= 0 and math.floor(x * 100 + 0.5) or -math.floor(-x * 100 + 0.5) end
    local r = {a = 0, e = 0, r = 0, d = 0, t = 0}
    if fat <= neutral then
        local s = math.sqrt(math.min(1, (neutral - fat) / LEAN_RANGE))
        r.a, r.e = pct(LEAN_AGILITY * s), pct(LEAN_ENDURANCE * s)
    else
        local s = math.sqrt(math.min(1, (fat - neutral) / (FAT_MAX - neutral)))
        r.a, r.e = pct(-FAT_AGILITY * s), pct(-FAT_ENDURANCE * s)
    end
    local limit = (target or 0) * (1 - STARVE_GRACE)
    if limit > 0 and fat < limit then
        local p = (limit - fat) / limit
        r.r, r.d, r.t = pct(-STARVE_RECUPERATION * p), pct(-STARVE_DISEASE * p), pct(-STARVE_TOUGHNESS * p)
    end
    return r
end

-- Founders and animals from before the update: metabolism close to 100 %,
-- with a slight tendency towards their current fat
function meta_genes_from_unit(u)
    local fat = u.counters2.stored_fat or FAT_TARGET_MID
    local balance = math.max(-2, math.min(2, (FAT_TARGET_MID - fat) / 125000))
    return founder_trait_genes(balance, defects_on())
end
TRAIT_FROM_UNIT.meta = meta_genes_from_unit

-- Actual volume factor of an animal (product of its size dimensions / medians)
function volume_factor(u)
    local f = 1
    for _, d in ipairs(size_dims(u.race, u.caste)) do
        f = f * (u.appearance.body_modifiers[d.i] or d.r[3]) / d.r[3]
    end
    return f
end

-- Appetite from the distance to the fat target: the food factor (x1 at the
-- target) and the factor on the daily fat step. met: from metabolism_of
-- (its prime genes damp the catching up); nil = no damping.
function appetite(fat, target, met)
    if fat < target and target > CATCH_UP_FAT then
        local d = math.min(1, (target - fat) / (target - CATCH_UP_FAT))
        local extra = (CATCH_UP_MAX - 1) * d
        if met then
            extra = extra * CATCH_UP_PRIME_PAIR ^ met.prime * CATCH_UP_PRIME_GENE ^ met.prime_single
        end
        return 1 + extra, 1 + extra
    elseif fat > target then
        local d = target < HOLD_BACK_FAT and math.min(1, (fat - target) / (HOLD_BACK_FAT - target)) or 1
        local damp = met and HOLD_BACK_DEFECT_PAIR ^ met.defect * HOLD_BACK_DEFECT_GENE ^ met.defect_single or 1
        return 1 - (1 - HOLD_BACK_MIN) * d * damp, (1 + (CATCH_UP_MAX - 1) * d) * damp
    end
    return 1, 1
end

-- Food need of a grazer as a factor (1 = vanilla): metabolism, body size and
-- appetite (more below the fat target, less far above it)
function food_need(u, met)
    return met.food * volume_factor(u) ^ FOOD_SIZE_EXPONENT
        * (appetite(u.counters2.stored_fat, met.target, met))
end

-- Metabolism genes of a young animal, at its birth; mammals start with
-- about their mother's fat
function inherit_metabolism(child, mother, mother_id, father, father_id, rates)
    if not metabolism_on() then return end
    local mg = trait_genes(mother, mother_id, 'meta') or founder_trait_genes(0, defects_on())
    local fg = trait_genes(father, father_id, 'meta') or founder_trait_genes(0, defects_on())
    local k = key(child.id)
    state.merkmale[k] = state.merkmale[k] or {}
    state.merkmale[k].meta = cross(mg, fg, nil, nil, rates)
    big_changed('merkmale', k)
    local caste = df.creature_raw.find(child.race).caste[child.caste]
    if mother and not caste.flags.LAYS_EGGS then
        local f = mother.counters2.stored_fat * (1 + (roll() * 2 - 1) * 0.05)
        child.counters2.stored_fat = math.floor(math.max(0, math.min(FAT_MAX, f)))
    end
end

-- Writes an attribute change of `from` -> `to` percent, keeping training and
-- age changes (the value is scaled, not replaced)
function scale_attribute(obj, from, to)
    local f = (100 + to) / (100 + from)
    obj.value = math.max(0, math.min(5000, math.floor(obj.value * f + 0.5)))
    obj.max_value = math.max(obj.value, math.min(5000, math.floor(obj.max_value * f + 0.5)))
end

-- One day of metabolism for one fortress animal. state.fett_mod[id] =
-- {a, e} percent applied to Agility / Endurance so far.
-- Brooding: a mother sitting on her fertile clutch lives off her fat, as
-- brooding birds do (a male emu fasts through its 8 weeks of incubation).
-- Over a whole incubation she uses up BROOD_FAT_SHARE of her natural fat
-- level, faster with a fast metabolism. A grazer's hunger then grows only at
-- BROOD_HUNGER of the normal rate and stays below HUNGER_SAFE, so elk birds
-- no longer starve on the nest (the game's bug 4637); once her fat is gone it
-- grows as usual.
BROOD_TICKS = 100800        -- brooded ticks until the eggs hatch (measured)
BROOD_FAT_SHARE = 0.75
BROOD_HUNGER = 0.1
BROOD_THIN = 0.25           -- below this share of her natural fat level she looks very thin

-- fat a brooding mother uses per day
function brood_drain(met)
    return met.target * BROOD_FAT_SHARE / (BROOD_TICKS / TICKS_PER_DAY_SCAN) * (met.m or 100) / 100
end

-- The warning for a brooding grazer, as text key and pen, or nil. Once her
-- fat is gone her hunger grows by a day's worth each day; at STARVE_DEATH
-- the game burns stored fat, and with none left she dies (DF wiki, Food).
-- Yellow: her fat runs out but she lasts until the eggs hatch; red: she dies
-- first. Without a skilled keeper only a very thin mother stands out.
STARVE_DEATH = 100000
function brood_warning(u, met, left_days, knowledge)
    local caste = df.creature_raw.find(u.race).caste[u.caste]
    if not caste.flags.GRAZER then return nil end
    -- chained: she gets hungry and an animal caretaker feeds her (DF feeds
    -- chained animals from the stockpiles at about 50,000 hunger), so her fat
    -- is not used up and there is nothing to warn about
    if u.flags1.chained then return nil end
    local fat = u.counters2.stored_fat
    if knowledge < 1 then
        if fat < BROOD_THIN * met.target then return 'meta_brooding_thin', COLOR_YELLOW end
        return nil
    end
    local lasts = math.floor(fat / math.max(1, brood_drain(met)))
    if lasts >= left_days then return nil end
    -- hunger when the fat is gone: kept low until then, else what it is now
    local hunger = fat > 0 and HUNGER_SAFE or u.counters2.hunger_timer
    local holds = lasts + math.max(0, STARVE_DEATH - hunger) // TICKS_PER_DAY_SCAN
    if holds >= left_days then return 'meta_brooding_chain', COLOR_YELLOW end
    return 'meta_brooding_starve', COLOR_LIGHTRED
end

-- Before she lays: an Expert sees whether a fertilized grazer's fat would
-- last through a whole brooding, while chaining her is still safe (moved
-- while brooding, she may leave her clutch). Same two steps as above.
function lay_warning(u, met, knowledge)
    if knowledge < 2 or u.pregnancy_timer <= 0 or not dfhack.units.isFemale(u) then return nil end
    local caste = df.creature_raw.find(u.race).caste[u.caste]
    if not caste.flags.LAYS_EGGS then return nil end
    local key_, pen = brood_warning(u, met, (BROOD_TICKS + TICKS_PER_DAY_SCAN - 1) // TICKS_PER_DAY_SCAN, knowledge)
    if key_ == 'meta_brooding_chain' then return 'meta_lay_hungry', pen end
    if key_ == 'meta_brooding_starve' then return 'meta_lay_starve', pen end
    return key_, pen   -- chained: the caretaker note
end

-- mother id -> brooded ticks still to go, for every mother sitting on her
-- fertile clutch in a nest box she claimed. Second result: mother id -> true
-- for mothers sitting on their own infertile clutch (it never hatches, so
-- she sits until the eggs are taken away)
function brooding_mothers()
    local out, idle = {}, {}
    local boxes = {}
    for _, b in ipairs(df.global.world.buildings.other.NEST_BOX) do
        if b.claimed_by and b.claimed_by >= 0 then boxes[b.x1 .. ',' .. b.y1 .. ',' .. b.z] = b end
    end
    if not next(boxes) then return out, idle end
    for _, egg in ipairs(df.global.world.items.other.EGG) do
        local x, y, z = dfhack.items.getPosition(egg)
        local b = x and boxes[x .. ',' .. y .. ',' .. z]
        if b and egg.hatchling_mother_id == b.claimed_by then
            local mother = df.unit.find(b.claimed_by)
            if mother and mother.pos.x == x and mother.pos.y == y and mother.pos.z == z then
                if egg.egg_flags.fertile then
                    local left = math.max(0, BROOD_TICKS - egg.incubation_counter)
                    if not out[mother.id] or left < out[mother.id] then out[mother.id] = left end
                else
                    idle[mother.id] = true
                end
            end
        end
    end
    for id in pairs(out) do idle[id] = nil end   -- a fertile egg in the box: real brooding
    return out, idle
end

-- last: the fat it had after yesterday's step, nil if unknown
function metabolism_day(u, brood_left, last)
    local genes = trait_genes(u, u.id, 'meta')
    if not genes then return end
    local met = metabolism_of(genes)
    local caste = df.creature_raw.find(u.race).caste[u.caste]
    local grazer = caste.flags.GRAZER
    local c = u.counters2
    -- grazers eat more or less: hunger grows by a day's worth, scaled
    local fed = true
    -- a chained mother is fed by a caretaker once she gets hungry, so she
    -- eats real food instead of living off her fat
    local brooding = brood_left and brood_left > 0 and not u.flags1.chained
    if grazer and brooding and c.stored_fat > 0 then
        -- living off her fat on the nest: hunger grows only a little, and a
        -- mother already starving when she started is no longer starving
        c.hunger_timer = math.min(HUNGER_SAFE,
            math.max(0, c.hunger_timer - math.floor((1 - BROOD_HUNGER) * TICKS_PER_DAY_SCAN)))
        fed = false
    elseif grazer then
        fed = c.hunger_timer < HUNGER_SAFE
        local need = food_need(u, met)
        local per_unit = math.max(1, caste.misc.grazer or 0)
        local extra = math.floor((need - 1) * TICKS_PER_DAY_SCAN)
        extra = math.min(extra, GRAZE_UNITS_MAX * per_unit - TICKS_PER_DAY_SCAN)
        if extra > 0 then
            if c.hunger_timer + extra < HUNGER_SAFE then c.hunger_timer = c.hunger_timer + extra end
        elseif extra < 0 then
            c.hunger_timer = math.max(0, c.hunger_timer + extra)
        end
    end
    local fat = c.stored_fat
    -- given back: the game burns a grazer's fat above its own level
    -- (1,000,000 - 500 x Recuperation), several thousand a day. That is more
    -- than the daily step, so animals bred for Recuperation were thin and
    -- counted as underfed. A grazer that eats keeps what it had, up to its
    -- natural level; fat above that still goes, faster with Recuperation.
    if grazer and fed and last and fat < last then
        fat = math.max(fat, math.min(last, math.floor(met.target)))
        c.stored_fat = fat
    end
    -- fat towards the target: up only on days the animal ate
    local _, step_factor = appetite(fat, met.target, met)
    local step = FAT_STEP_PER_DAY * step_factor
    -- only grazers live off their fat on the nest: other animals never eat in
    -- the game, so they cannot starve there, and draining them only made them
    -- underfed (found 2026-12-16 on a brooding T-rex with fat 0)
    if brooding and grazer then
        c.stored_fat = math.max(0, math.floor(fat - brood_drain(met)))
    elseif fat < met.target and fed then
        c.stored_fat = math.floor(math.min(met.target, fat + step))
    elseif fat > met.target then
        c.stored_fat = math.floor(math.max(met.target, fat - step))
    end
    -- attribute modifiers: straight from today's fat, no slow ramp (user
    -- 2026-12-13: the fat itself already changes slowly)
    local want = fat_effect(c.stored_fat, met.neutral, met.target)
    state.fett_mod = state.fett_mod or {}
    local k = key(u.id)
    local had = state.fett_mod[k] or {}
    local new, any = {}, false
    for short, attr in pairs(FAT_ATTRS) do
        local old_ = had[short] or 0
        local w = want[short] or 0
        local v = w
        if v ~= old_ then scale_attribute(u.body.physical_attrs[attr], old_, v) end
        if v ~= 0 then new[short], any = v, true end
    end
    state.fett_mod[k] = any and new or nil
end

-- Setting switched off: take the Agility and Endurance modifiers back
function metabolism_restore()
    for k, had in pairs(state.fett_mod or {}) do
        local u = df.unit.find(tonumber(k))
        if u and not dfhack.units.isDead(u) then
            for short, attr in pairs(FAT_ATTRS) do
                if (had[short] or 0) ~= 0 then scale_attribute(u.body.physical_attrs[attr], had[short], 0) end
            end
        end
    end
    state.fett_mod = {}
    state.fett_gestern = nil
end

-- A trained animal that is not domestic forgets its training over time:
-- its RevertWildTimer counts down, at 0 it drops a level, and a semi-wild
-- one goes wild and leaves the map. A mother sitting on her clutch for 84
-- days cannot be trained meanwhile, so the mod holds her timer where it was
-- when she started brooding (a trainer can still raise it). Also on an
-- infertile clutch: she cannot tell her eggs apart either. Found
-- 2026-12-18: nine elk birds went wild, one of them off her eggs.
function hold_wild_while_brooding()
    local ok_b, brood, idle = pcall(brooding_mothers)
    if not ok_b then brood = {} end
    for id in pairs(ok_b and idle or {}) do brood[id] = BROOD_TICKS end
    state.wild_hold = state.wild_hold or {}
    local changed = false
    for id, left in pairs(brood) do
        local u = df.unit.find(id)
        if u and left > 0 then
            for _, m in ipairs(u.status.misc_traits) do
                if m.id == df.misc_trait_type.RevertWildTimer then
                    local k = key(id)
                    local hold = state.wild_hold[k]
                    if not hold or m.value > hold then
                        state.wild_hold[k] = m.value   -- started brooding, or trained meanwhile
                        changed = true
                    elseif m.value < hold then
                        m.value = hold
                    end
                end
            end
        end
    end
    for k in pairs(state.wild_hold) do
        if not brood[tonumber(k)] then
            state.wild_hold[k] = nil
            changed = true
        end
    end
    return changed
end

-- Once a day for all fortress animals
function metabolism_all()
    if not metabolism_on() then
        state.fett_gestern = nil
        if next(state.fett_mod or {}) then metabolism_restore() return true end
        return false
    end
    local ok_b, brood, idle = pcall(brooding_mothers)
    if not ok_b then brood = {} end
    idle = ok_b and idle or {}
    -- the grazers' fat after yesterday's step: {tag = game day, [unit id] = fat}
    local day = now() // TICKS_PER_DAY_SCAN
    local before = state.fett_gestern
    if not before or before.tag ~= day - 1 then before = {} end
    local today = {tag = day}
    state.fett_gestern = today
    for _, u in ipairs(df.global.world.units.active) do
        if dfhack.units.isFortControlled(u) and is_tracked(u) and not dfhack.units.isCitizen(u)
            and dfhack.units.isActive(u) and not dfhack.units.isDead(u) then
            -- on an infertile clutch she sits like on a fertile one and lives
            -- off her fat the same way, until the eggs are taken away
            local ok, err = pcall(metabolism_day, u, brood[u.id] or (idle[u.id] and BROOD_TICKS), before[key(u.id)])
            if not ok then dfhack.printerr('bloodlines: metabolism failed: ' .. tostring(err)) return true end
            if df.creature_raw.find(u.race).caste[u.caste].flags.GRAZER then today[key(u.id)] = u.counters2.stored_fat end
        end
    end
    return true
end

-------------------------------------------------------------------------------
-- 7e. Wool
--
-- Animals with a shearable layer (sheep, llama, alpaca, ...) have GENE_PAIRS
-- wool gene pairs (state.merkmale[id].wool). Average genes grow wool like
-- vanilla (+1 a day, shorn at 300); strong genes faster, weak ones slower.
-- An expressed prime pair: 1.2 times as fast and more wool per shearing
-- (the shorn item gets WOOL_YIELD more); a defect pair halves the growth;
-- two defect pairs make the animal hairless: its hair layers are marked as
-- gone and the length is kept at 0, so it is never shorn (tested 2026-12-11:
-- no wound, no pain, DF describes the wool as gone). Decided 2026-12-05/13.
-- The mod adds or holds back length once a day; DF itself adds 1 a day.

WOOL_FAST, WOOL_SLOW = 0.025, 0.02   -- per strong-weak step: all strong x1.25, all weak x0.8
WOOL_PRIME, WOOL_PRIME_GENE = 1.2, 1.02
WOOL_DEFECT = 0.5
WOOL_YIELD = {2, 3, 4, 5, 6}          -- more wool per shearing for the 1st .. 5th prime pair (normal: 7)

function wool_on()
    return inheritance_mode() == 'mendel' and setting('wolle', DEFAULTS.wool) and true or false
end

-- The wool layer of a caste: the first shearable one whose length grows by
-- itself, or nil. Another mod may make animals without wool shearable (its
-- length never grows in the raws); these get no wool trait.
wool_layers = {}
function wool_layer(race, caste)
    local k = race * 1000 + caste
    if wool_layers[k] == nil then
        local c = df.creature_raw.find(race).caste[caste]
        local found = false
        for _, layer in ipairs(c.shearable_tissue_layer) do
            local grows = false
            for _, idx in ipairs(layer.bp_modifiers_idx) do
                local looks = c.bp_appearance
                grows = looks.modifiers[looks.modifier_idx[idx]].modifier.growth_rate > 0
                break
            end
            if grows then found = layer break end
        end
        wool_layers[k] = found
    end
    return wool_layers[k] or nil
end

-- Growth factor (1 = vanilla), extra wool per shearing, whether hairless
function wool_of(genes)
    local strong, prime, defect, prime_single = gene_counts(genes)
    local b = 2 * strong - #genes
    local rate = b >= 0 and 1 + WOOL_FAST * b or 1 + WOOL_SLOW * b
    rate = rate * WOOL_PRIME ^ prime * WOOL_PRIME_GENE ^ prime_single
    if defect >= 1 then rate = rate * WOOL_DEFECT end
    local extra = 0
    for n = 1, math.min(prime, #WOOL_YIELD) do extra = extra + WOOL_YIELD[n] end
    return {rate = rate, extra = extra, hairless = defect >= 2, prime = prime, defect = defect}
end

-- Founders and animals from before the update: average genes, never an
-- expressed defect pair (so none becomes hairless or slow through the update)
TRAIT_FROM_UNIT.wool = function(u)
    if not wool_layer(u.race, u.caste) then return nil end
    return founder_trait_genes(0, defects_on())
end

function inherit_wool(child, mother, mother_id, father, father_id, rates)
    if not wool_on() or not wool_layer(child.race, child.caste) then return end
    local mg = trait_genes(mother, mother_id, 'wool') or founder_trait_genes(0, defects_on())
    local fg = trait_genes(father, father_id, 'wool') or founder_trait_genes(0, defects_on())
    local k = key(child.id)
    state.merkmale[k] = state.merkmale[k] or {}
    state.merkmale[k].wool = cross(mg, fg, nil, nil, rates)
    big_changed('merkmale', k)
end

-- Body layer indices of the hair tissue (the wool), for hairless animals
function hair_layers(u)
    local cr = df.creature_raw.find(u.race)
    local hair = -1
    for i, t in ipairs(cr.tissue) do if t.id == 'HAIR' then hair = i end end
    local list, li = {}, 0
    for _, part in ipairs(cr.caste[u.caste].body_info.body_parts) do
        for _, layer in ipairs(part.layers) do
            if layer.tissue_id == hair then table.insert(list, li) end
            li = li + 1
        end
    end
    return list
end

function set_hairless(u, on)
    for _, l in ipairs(hair_layers(u)) do
        local st = u.body.components.layer_status[l]
        if st then st.gone = on end
    end
end

-- One day of wool for one animal. state.wolle_acc[id] = growth carried over, in
-- thousandths of a length unit; state.kahl[id] = true while hairless
function wool_day(u)
    local layer = wool_layer(u.race, u.caste)
    if not layer then return end
    local genes = trait_genes(u, u.id, 'wool')
    if not genes then return end
    local w = wool_of(genes)
    local k = key(u.id)
    local mods = u.appearance.bp_modifiers
    if w.hairless then
        for _, idx in ipairs(layer.bp_modifiers_idx) do mods[idx] = 0 end
        set_hairless(u, true)
        state.kahl[k] = true
        return
    elseif state.kahl[k] then
        set_hairless(u, false)
        state.kahl[k] = nil
    end
    state.wolle_acc = state.wolle_acc or {}
    local acc = (state.wolle_acc[k] or 0) + math.floor((w.rate - 1) * 1000 + 0.5)
    local whole = acc >= 0 and acc // 1000 or -((-acc) // 1000)
    if whole ~= 0 then
        for _, idx in ipairs(layer.bp_modifiers_idx) do
            local v = mods[idx]
            if v then mods[idx] = math.max(0, math.min(layer.length, v + whole)) end
        end
    end
    acc = acc - whole * 1000
    state.wolle_acc[k] = acc ~= 0 and acc or nil
end

-- Once a day for all fortress animals with wool
function wool_all()
    if not wool_on() then
        if next(state.kahl or {}) then wool_restore() end
        return
    end
    state.kahl = state.kahl or {}
    for _, u in ipairs(df.global.world.units.active) do
        if dfhack.units.isFortControlled(u) and is_tracked(u) and not dfhack.units.isCitizen(u)
            and dfhack.units.isActive(u) and not dfhack.units.isDead(u) then
            local ok, err = pcall(wool_day, u)
            if not ok then dfhack.printerr('bloodlines: wool failed: ' .. tostring(err)) return end
        end
    end
end

-- Setting switched off: hairless animals get their wool layers back
function wool_restore()
    for k in pairs(state.kahl or {}) do
        local u = df.unit.find(tonumber(k))
        if u and not dfhack.units.isDead(u) then set_hairless(u, false) end
    end
    state.kahl = {}
end

-- "bloodlines uninstall": takes back what the mod keeps applied to living
-- animals, so that nothing stays behind when the mod is removed, and switches
-- metabolism, wool and the mod off. Sizes, bred attributes and the fat itself
-- are ordinary game values and stay. Returns the number of animals whose fat
-- modifiers and hair were given back.
function uninstall_effects()
    pcall(restore_old_birth_slots, true)
    local fat, hair = 0, 0
    for _ in pairs(state.fett_mod or {}) do fat = fat + 1 end
    for _ in pairs(state.kahl or {}) do hair = hair + 1 end
    metabolism_restore()
    wool_restore()
    bonus_restore()
    state.fell = false
    pcall(coat_off)
    state.stoffwechsel = false
    state.wolle = false
    state.enabled = false
    return fat, hair
end

-- Denser fleece: new shorn wool items of animals with prime pairs get more
-- wool. Watches the items made since the last scan (item ids only grow).
wool_item_next = wool_item_next
function watch_shorn_wool()
    local next_id = df.global.item_next_id
    if not wool_item_next or wool_item_next > next_id then wool_item_next = next_id return false end
    local changed = false
    for id = wool_item_next, next_id - 1 do
        local it = df.item.find(id)
        if it and it._type == df.item_corpsepiecest and it.corpse_flags.hair_wool and it.unit_id ~= -1 then
            local genes = state.merkmale[key(it.unit_id)] and state.merkmale[key(it.unit_id)].wool
            local extra = genes and wool_on() and wool_of(genes).extra or 0
            if extra > 0 then
                it.material_amount.HairWool = it.material_amount.HairWool + extra
                it.material_amount.Yarn = it.material_amount.Yarn + extra
                changed = true
            end
        end
    end
    wool_item_next = next_id
    return changed
end

-------------------------------------------------------------------------------
-- 7f. Fertility: litter and clutch size, infertility
--
-- GENE_PAIRS fertility gene pairs (state.merkmale[id].fert). Only the
-- mother's genes decide the size of her litter or clutch; fathers carry them.
-- Average genes give the vanilla range and spread; strong genes move the
-- result to the top of the range, weak ones to the bottom. Prime pairs add
-- young in compounding steps (FERT_STEPS, in units of the range's average);
-- egg layers at most CLUTCH_CAP times the vanilla maximum. Species with
-- MULTIPLE_LITTER_RARE (most livestock) have single young: strong genes make
-- twins likelier, the first prime pair lifts the limit. One defect pair:
-- smaller litters; two: infertile, male or female (roadmap phase 6, decided
-- 2026-12-04). Live births: the caste's litter size is set to the rolled
-- number just before one mother gives birth and restored right after, one
-- birth per caste at a time (DF reads it at birth; caste values are not
-- saved). Infertile: the pregnancy is ended silently right after conception
-- (egg layers then lay infertile eggs, as without a male).

FERT_STEPS = {0.15, 0.35, 0.75, 1.65, 3.60}   -- 1st .. 5th prime pair, times the average
FERT_PRIME_GENE = 0.05     -- a single prime gene
FERT_DEFECT_PAIR = 0.30    -- one defect pair: this much less (times the average)
CLUTCH_CAP = 2.5
TWIN_BASE = 1 / 500        -- vanilla twin chance of MULTIPLE_LITTER_RARE species

function fertility_on()
    return inheritance_mode() == 'mendel' and setting('fruchtbar', DEFAULTS.fertility) and true or false
end

function fertility_of(genes)
    local strong, prime, defect, prime_single = gene_counts(genes)
    return {s = strong, prime = prime, defect = defect, prime_single = prime_single,
        infertile = defect >= 2}
end

TRAIT_FROM_UNIT.fert = function(u) return founder_trait_genes(0, defects_on()) end

-- Range of a mother's litters or clutches: lo, hi, MULTIPLE_LITTER_RARE, eggs.
-- For a male the values of a female caste of his species (what his daughters
-- would have): egg layers keep the clutch size only on the female caste.
function offspring_range(race, caste)
    local castes = df.creature_raw.find(race).caste
    local c = castes[caste]
    if c.sex ~= 0 then
        for _, other in ipairs(castes) do
            if other.sex == 0 then c = other break end
        end
    end
    if c.flags.LAYS_EGGS then return c.misc.clutch_size_min, c.misc.clutch_size_max, false, true end
    return c.misc.litter_size_min, c.misc.litter_size_max, c.flags.MULTIPLE_LITTER_RARE and true or false, false
end

-- "pregnant", or "fertilized" for a female that lays eggs
function preg_word(u)
    local c = df.creature_raw.find(u.race).caste[u.caste]
    return T(c.flags.LAYS_EGGS and 'preg_eggs' or 'preg_yes')
end

-- Extra young from prime and defect genes (times the average)
function fert_extra(f)
    local x = 0
    for n = 1, math.min(f.prime, #FERT_STEPS) do x = x + FERT_STEPS[n] end
    x = x + FERT_PRIME_GENE * f.prime_single
    if f.defect == 1 then x = x - FERT_DEFECT_PAIR end
    return x
end

-- Strong-weak range: lowest and highest base roll for s strong genes
function fert_bounds(s, lo, hi)
    local l = lo + (hi - lo) * math.max(0, (s - 5) / 5)
    local h = hi - (hi - lo) * math.max(0, (5 - s) / 5)
    return l, h
end

-- A litter or clutch size for a mother (0 = infertile). rnd: random source
function roll_offspring(f, lo, hi, rare, eggs, rnd)
    rnd = rnd or roll
    if f.infertile then return 0 end
    if rare and f.prime == 0 then
        local s = f.s
        local p = s <= 5 and TWIN_BASE * s / 5 or TWIN_BASE + (1 - TWIN_BASE) * ((s - 5) / 5) ^ 2
        return rnd() < p and 2 or 1
    end
    local l, h = fert_bounds(f.s, lo, hi)
    local base = math.floor(l + rnd() * (h + 1 - l))   -- evenly in [l, h + 1)
    local extra = fert_extra(f) * (lo + hi) / 2
    local whole = math.floor(extra)
    local n = base + whole + (rnd() < extra - whole and 1 or 0)
    n = math.max(1, n)
    if eggs then n = math.min(n, math.floor(hi * CLUTCH_CAP)) end
    return n
end

-- Expected litter or clutch size (for the display), 0 if infertile
function expected_offspring(f, lo, hi, rare, eggs)
    if f.infertile then return 0 end
    if rare and f.prime == 0 then
        local s = f.s
        return 1 + (s <= 5 and TWIN_BASE * s / 5 or TWIN_BASE + (1 - TWIN_BASE) * ((s - 5) / 5) ^ 2)
    end
    local l, h = fert_bounds(f.s, lo, hi)
    local e = math.max(1, (l + h) / 2 + fert_extra(f) * (lo + hi) / 2)
    if eggs then e = math.min(e, math.floor(hi * CLUTCH_CAP)) end
    return e
end

function inherit_fertility(child, mother, mother_id, father, father_id, rates)
    if not fertility_on() then return end
    local mg = trait_genes(mother, mother_id, 'fert') or founder_trait_genes(0, defects_on())
    local fg = trait_genes(father, father_id, 'fert') or founder_trait_genes(0, defects_on())
    local k = key(child.id)
    state.merkmale[k] = state.merkmale[k] or {}
    state.merkmale[k].fert = cross(mg, fg, nil, nil, rates)
    big_changed('merkmale', k)
end

-- Whether an animal is infertile by its genes (only with saved genes: an
-- animal without them has average ones)
function is_infertile(id)
    if not fertility_on() or not id or id == -1 then return false end
    local m = state.merkmale[key(id)]
    return m and m.fert and fertility_of(m.fert).infertile or false
end

-- A conception with an infertile parent: end it silently and remember the
-- failed mating for both. Returns true if it was ended.
function check_infertile_mating(mother, father_id)
    if not is_infertile(mother.id) and not is_infertile(father_id) then return false end
    mother.pregnancy_timer = 0
    state.fehl = state.fehl or {}
    local t = now()
    for _, pair in ipairs({{mother.id, father_id}, {father_id, mother.id}}) do
        if pair[1] and pair[1] ~= -1 then
            local rec = state.fehl[key(pair[1])] or {n = 0}
            state.fehl[key(pair[1])] = {n = rec.n + 1, p = pair[2] or -1, t = t}
        end
    end
    return true
end

-- Live births: a birth due soon gets its litter size. birth_slots: caste ->
-- saved caste values while a birth of that caste is set up (one at a time)
birth_slots = birth_slots or {}

function restore_birth_slot(k)
    local slot = birth_slots[k]
    if not slot then return end
    slot.misc.litter_size_min, slot.misc.litter_size_max = slot.min, slot.max
    slot.flags.MULTIPLE_LITTER_RARE = slot.rare
    birth_slots[k] = nil
end

function prepare_birth(u)
    local c = df.creature_raw.find(u.race).caste[u.caste]
    if c.flags.LAYS_EGGS then return end
    local k = u.race .. ':' .. u.caste
    if birth_slots[k] then
        -- another mother of this caste gives birth now: wait for the next scan
        if u.pregnancy_timer < POLL_TICKS then u.pregnancy_timer = POLL_TICKS + 5 end
        return
    end
    local genes = trait_genes(u, u.id, 'fert')
    if not genes then return end
    local lo, hi, rare = offspring_range(u.race, u.caste)
    local n = roll_offspring(fertility_of(genes), lo, hi, rare, false)
    if n < 1 then return end
    birth_slots[k] = {misc = c.misc, flags = c.flags, min = c.misc.litter_size_min,
        max = c.misc.litter_size_max, rare = c.flags.MULTIPLE_LITTER_RARE, tick = now()}
    c.misc.litter_size_min, c.misc.litter_size_max = n, n
    c.flags.MULTIPLE_LITTER_RARE = false
    u.pregnancy_timer = 1   -- born on the next tick, with this litter size
    dfhack.timeout(3, 'ticks', function() restore_birth_slot(k) end)
end

-- Safety: slots older than a few ticks (timeout lost, e.g. map unloaded)
function restore_old_birth_slots(force)
    for k, slot in pairs(birth_slots) do
        if force or now() - slot.tick > 10 then restore_birth_slot(k) end
    end
end

-- Litters (or clutches) of a mother so far: smallest, largest, sum, count
function litter_stats(id)
    local sizes = {}
    for _, c in pairs(state.children) do
        if c.mother == id and c.wurf then sizes[c.wurf] = (sizes[c.wurf] or 0) + 1 end
    end
    local lo, hi, sum, n = 0, 0, 0, 0
    for _, v in pairs(sizes) do
        lo = n == 0 and v or math.min(lo, v)
        hi = math.max(hi, v)
        sum, n = sum + v, n + 1
    end
    return lo, hi, sum, n
end

-- For a male: the litters and clutches of his daughters (same returns as
-- litter_stats). A daughter is a young of his that became a mother herself.
function daughter_litter_stats(id)
    local daughters = {}
    for k, c in pairs(state.children) do
        if c.father == id then daughters[tonumber(k)] = true end
    end
    local sizes = {}
    for _, c in pairs(state.children) do
        if c.wurf and daughters[c.mother] then
            local lk = c.mother .. ':' .. c.wurf
            sizes[lk] = (sizes[lk] or 0) + 1
        end
    end
    local lo, hi, sum, n = 0, 0, 0, 0
    for _, v in pairs(sizes) do
        lo = n == 0 and v or math.min(lo, v)
        hi = math.max(hi, v)
        sum, n = sum + v, n + 1
    end
    return lo, hi, sum, n
end

-- A newly laid fertile clutch gets its size from the mother's genes
function size_clutch(egg, mother)
    if not fertility_on() or not mother then return end
    local genes = trait_genes(mother, mother.id, 'fert')
    if not genes then return end
    local lo, hi = offspring_range(mother.race, mother.caste)
    local n = roll_offspring(fertility_of(genes), lo, hi, false, true)
    if n >= 1 then egg.stack_size = n end
end

-- Fat scale for the traits page: cells from 0 to FAT_MAX, two white blocks
-- at the natural fat level, one light blue block at the fat now once it is
-- FAT_NOW_OFF or more away from it. Sets fat_now_shown for the legend.
FAT_NOW_OFF = 50000   -- 5 % of the scale: half a cell of ten
function fat_scale_tokens(fat, target, cells)
    local at = math.floor(target / FAT_MAX * cells + 0.5)   -- centre of the two blocks
    local first = math.max(0, math.min(cells - 2, at - 1))
    local pens = {}
    for i = 0, cells - 1 do pens[i] = (i == first or i == first + 1) and COLOR_WHITE or COLOR_GREY end
    if math.abs(fat - target) >= FAT_NOW_OFF then
        local c = math.max(0, math.min(cells - 1, math.floor(fat / FAT_MAX * cells)))
        pens[c] = COLOR_LIGHTBLUE
        fat_now_shown = true
    end
    local tokens = {}
    for i = 0, cells - 1 do
        local glyph = (i == first or i == first + 1 or pens[i] == COLOR_LIGHTBLUE) and GLYPH.square or GLYPH.bar
        local last = tokens[#tokens]
        if last and last.pen == pens[i] and last.glyph == glyph then
            last.text = last.text .. glyph
        else
            table.insert(tokens, {text = glyph, pen = pens[i], glyph = glyph})
        end
    end
    return tokens
end

-------------------------------------------------------------------------------
-- 7g. Population cap above the game's 50 animals (young included)
--
-- The game starts no pregnancy once a species has 50 fort animals. With
-- a higher cap (setting "Animals per species") the mod lets such a species
-- breed on: when an eligible female and male stand next to each other (the
-- game's rule too: adjacent tiles, the female not in a cage), a
-- check every MATE_CHECK_TICKS starts a pregnancy with chance MATE_CHANCE,
-- the way DFHack's catsplosion does, with the male's genes. The father
-- detection then finds him as for any other pregnancy. The game's other rule
-- stays: no pregnancy while young make up more than 75 % of the herd.
-- (Globals: the main chunk is at Lua's limit of local variables.)

-- The game's 50 counts every fort animal of the species, young included
-- (logger 2026-12-16: smilodons with 32 adults + 24 young and chickens with
-- 19 + 39 never conceived despite long contact; the wiki says adults only).
GAME_CAP = 50
MATE_CHECK_TICKS = 100
MATE_CHANCE = 0.02           -- per check while the two stand side by side (12 checks a
                             -- day): about one conception per 5,000 ticks together, as
                             -- logged for the game's own matings in region18 (2026-12-16:
                             -- 54 conceptions in 276,000 ticks, 95 % range 3,900-6,800)
MOD_GESTATION = 201600       -- 168 days, as the game's own animal pregnancies
YOUNG_LIMIT = 0.75
CAP_WARN_SHARE = 0.9         -- warn at 90 % of the cap in force
last_mate_check = -1

-- fort animals by species: adults, young, adult females and males
function count_herds()
    local herds = {}
    for _, u in ipairs(df.global.world.units.active) do
        if is_tracked(u) and not dfhack.units.isDead(u) and dfhack.units.isActive(u)
                and dfhack.units.isFortControlled(u) and not dfhack.units.isCitizen(u) then
            local h = herds[u.race]
            if not h then
                h = {adults = 0, young = 0, females = {}, males = {}}
                herds[u.race] = h
            end
            if dfhack.units.isAdult(u) then
                h.adults = h.adults + 1
                if dfhack.units.isFemale(u) then table.insert(h.females, u)
                elseif dfhack.units.isMale(u) then table.insert(h.males, u) end
            else
                h.young = h.young + 1
            end
        end
    end
    return herds
end

-- an adult that may mate: not gelded, interested, not infertile. As in the
-- game (DF wiki, Breed): a caged female does not get pregnant, a caged male
-- still mates with a female that stands next to his cage; chains do not stop
-- either of them.
function mate_eligible(u)
    if u.flags1.caged and dfhack.units.isFemale(u) then return false end
    local ok, gelded = pcall(dfhack.units.isGelded, u)
    if ok and gelded then return false end
    if animal_interested and animal_interested(u) == false then return false end
    if is_infertile(u.id) then return false end
    return true
end

-- makes male m the father of female f's pregnancy (genes, caste, spouse)
function set_pregnancy_father(f, m)
    local genes = f.pregnancy_genes
    if not genes then
        genes = df.unit_genes:new()
        f.pregnancy_genes = genes
    end
    -- copied value by value: assign() on these arrays keeps zeros (tested)
    for _, field in ipairs{'appearance', 'colors'} do
        local from, to = m.appearance.genes[field], genes[field]
        if #to ~= #from then to:resize(#from) end
        for i = 0, #from - 1 do to[i] = from[i] end
    end
    f.pregnancy_caste = m.caste
    f.pregnancy_spouse = m.hist_figure_id   -- the game keeps the father as historical figure
end

-- starts a pregnancy of female f by male m
function mod_conceive(f, m)
    set_pregnancy_father(f, m)
    f.pregnancy_timer = MOD_GESTATION
end

-- Game bug: a male that covers an already pregnant female restarts her
-- pregnancy (the timer jumps back to about 200,000 ticks) and overwrites the
-- father's genes; with the male staying near her the birth may never come
-- (seen 2026-12-16: draltha 265 reset four times in 30 days). Undone at the
-- next scan: the timer goes on where it was and the first father stays.
-- Returns true if a reset was undone.
function undo_remating(u, preg)
    local t = u.pregnancy_timer
    if preg.timer and t >= 150000 and t > preg.timer + 1000 then
        local elapsed = math.max(0, now() - (preg.seen or now()))
        u.pregnancy_timer = math.max(POLL_TICKS + 5, preg.timer - elapsed)
        local father = preg.father and preg.father ~= -1 and df.unit.find(preg.father)
        if father then set_pregnancy_father(u, father) end
        preg.remated = (preg.remated or 0) + 1
        preg.timer, preg.seen = u.pregnancy_timer, now()
        return true
    end
    preg.timer, preg.seen = t, now()
    return false
end

-- the matings above the game's cap; true if a pregnancy was started
function mod_matings()
    local any = species_cap() > GAME_CAP
    for _, v in pairs(state.cap_arten or {}) do if tonumber(v) and tonumber(v) > GAME_CAP then any = true end end
    if not any then return false end
    local t = now()
    if t >= last_mate_check and t - last_mate_check < MATE_CHECK_TICKS then return false end
    last_mate_check = t
    local started = false
    for race, h in pairs(count_herds()) do
        local cap = species_cap(race)
        if h.adults + h.young >= GAME_CAP and h.adults + h.young < cap and #h.females > 0 and #h.males > 0
                and h.young <= YOUNG_LIMIT * (h.adults + h.young) then
            local at = {}
            for _, m in ipairs(h.males) do
                if mate_eligible(m) then at[m.pos.x .. ',' .. m.pos.y .. ',' .. m.pos.z] = m end
            end
            for _, f in ipairs(h.females) do
                if f.pregnancy_timer == 0 and mate_eligible(f) then
                    local partner
                    for dx = -1, 1 do
                        for dy = -1, 1 do
                            partner = partner or at[(f.pos.x + dx) .. ',' .. (f.pos.y + dy) .. ',' .. f.pos.z]
                        end
                    end
                    if partner and roll() < MATE_CHANCE then
                        mod_conceive(f, partner)
                        started = true
                    end
                end
            end
        end
    end
    return started
end

-- Once a day: a warning when a species reaches 90 % of the cap in force,
-- once per species and cap value (state.grenze_gewarnt[race] = cap)
function cap_warnings()
    local warned = state.grenze_gewarnt or {}
    state.grenze_gewarnt = warned
    local changed = false
    for race, h in pairs(count_herds()) do
        local cap = species_cap(race)
        local k = key(race)
        if h.adults + h.young >= CAP_WARN_SHARE * cap and (warned[k] or 0) < cap then
            warned[k] = cap
            changed = true
            local cr = df.creature_raw.find(race)
            local name = cr and cr.name[1] or '?'
            name = name:sub(1, 1):upper() .. name:sub(2)
            dfhack.gui.showAnnouncement(T(cap <= GAME_CAP and 'cap_warn_game' or 'cap_warn_mod', name, h.adults + h.young, cap, cap),
                COLOR_YELLOW)
        end
    end
    return changed
end
