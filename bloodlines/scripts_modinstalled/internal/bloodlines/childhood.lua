-- Bloodlines: childhood of the young, foster mothers (section 7i)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 7i. Childhood
--
-- A young animal learns from the mother it grows up with. Once a day the mod
-- looks whether it is with her (same pasture, or near her without pastures).
-- When it grows up, its character moves towards hers, the further the more of
-- its childhood it spent with her. The genes stay as they are: what an animal
-- learned as a young one is not passed on.
--
-- If its mother is gone, it looks for her for some days and learns nothing;
-- then it takes a foster mother: a female of its kind in the same place that
-- gave birth not long ago. The game lets young animals follow their mother
-- (unit.following); a foster mother is followed the same way.
--
-- state.kindheit[young id] = {
--   m = id of the (foster) mother it is bonded to, w = days without her,
--   t = days it has learned, s = sums of the values it saw (see LEARNED),
--   by = {[mother id] = days},
--   and once grown up: e = percent of the childhood, by whom (m, n = her name),
--   c = changes of the first three traits}

SEARCH_DAYS = 7           -- days a young animal looks for its mother before it takes another
FOSTER_DAYS = 168         -- a foster mother gave birth at most this many days ago (half a year)
CHILD_RANGE = 10          -- without a pasture: tiles that still count as "together" ...
ROAM_RANGE = 30           -- ... and for the mother it is bonded to, when both roam free (herds spread out)
DAYS_PER_YEAR = 336

-- What is learned, and how far a whole childhood moves it (towards the mother's
-- value). The first three are traits, the others facets that do nothing the
-- player can see. Drive and grit come from genes and training only.
LEARNED = {{trait = 'courage', share = 0.5}, {trait = 'nerves', share = 0.5}, {trait = 'social', share = 0.5},
    {facet = 'TRUST', share = 0.25}, {facet = 'CURIOUS', share = 0.25}, {facet = 'BASHFUL', share = 0.25},
    {facet = 'FRIENDLINESS', share = 0.25}, {facet = 'ANGER_PROPENSITY', share = 0.25}}

local TRAIT = {}
for _, trait in ipairs(CHARACTER) do TRAIT[trait.id] = trait end

-- Animals that raise their young: mammals and birds (hair or feathers, or born
-- alive by something that breathes air and has bones), whales, crocodiles,
-- dinosaurs. Turtles, snakes, fish and insects grow up alone.
-- The raws do not say of some amphibians and reptiles that they lay eggs, and some
-- snakes bear their young alive: they grow up alone as well.
local ALONE = {}
for id in ([[TOAD TOAD_GIANT_CAVE GREEN_TREE_FROG AXOLOTL OLM FISH_LUNGFISH LIZARD GECKO_LEOPARD LEOPARD_GECKO
    RATTLESNAKE COPPERHEAD_SNAKE ANACONDA CENOZOIC_TITANOBOA CAP_HOPPER MOGHOPPER CARBONIFEROUS_OESTOCEPHALUS
    CRETACEOUS_ARCHELON CRETACEOUS_MOSASAURUS DEVONIAN_TIKTAALIK JURASSIC_ICHTHYOSAURUS PERMIAN_DIPLOCAULUS
    TRIASSIC_GERROTHORAX TRIASSIC_DREPANOSAURUS TRIASSIC_SHAROVIPTERYX TRIASSIC_PSEPHODERMA]]):gmatch('%S+') do
    ALONE[id] = true
end
raises_cache = raises_cache or {}   -- [race] = true | false; emptied on map unload
function raises_young(race)
    if raises_cache[race] ~= nil then return raises_cache[race] end
    local raw = df.creature_raw.find(race)
    local id, flags, eggs, coat = normal_form(raw.creature_id), raw.caste[0].flags, false, false
    for _, c in ipairs(raw.caste) do eggs = eggs or c.flags.LAYS_EGGS end
    for _, t in ipairs(raw.tissue) do coat = coat or t.id == 'HAIR' or t.id == 'FEATHER' end
    local r = coat or (not eggs and not flags.CANNOT_BREATHE_AIR and not flags.NOBONES)
        or id == 'ORCA' or id == 'NARWHAL' or id == 'SPERM_WHALE'
        or id:find('^CROCODILE') or id:find('^ALLIGATOR$')
        or (id:find('^CRETACEOUS_') or id:find('^JURASSIC_') or id:find('^TRIASSIC_')) and not flags.NOBONES
    raises_cache[race] = r and not ALONE[id] and true or false
    return raises_cache[race]
end

function childhood_days(u)
    local years = df.creature_raw.find(u.race).caste[u.caste].misc.child_age or 0
    return years > 0 and years < 1000 and years * DAYS_PER_YEAR or 0
end

-- A birth or a hatching: her young make her a possible foster mother
function note_birth(mother_id)
    if not mother_id or mother_id == -1 then return end
    state.geworfen = state.geworfen or {}
    state.geworfen[key(mother_id)] = now() // TICKS_PER_DAY_SCAN
end

local function alive_here(u)
    return u and dfhack.units.isActive(u) and not dfhack.units.isDead(u)
end

-- With each other: the same pasture; if one of them is on none, near by.
-- bonded: both roaming free may be further apart, also on other levels
function together(a, b, bonded)
    if not alive_here(a) or not alive_here(b) then return false end
    local za, zb = pasture_of(a), pasture_of(b)
    if za and zb then return za == zb end
    if bonded and not za and not zb then
        return math.max(math.abs(a.pos.x - b.pos.x), math.abs(a.pos.y - b.pos.y)) <= ROAM_RANGE and math.abs(a.pos.z - b.pos.z) <= 3
    end
    return a.pos.z == b.pos.z and math.max(math.abs(a.pos.x - b.pos.x), math.abs(a.pos.y - b.pos.y)) <= CHILD_RANGE
end

local function learned_value(u, l)
    if l.trait then return character_now(u, TRAIT[l.trait]) end
    return soul_of(u).personality.traits[df.personality_facet_type[l.facet]]
end

-- How far each learned value would move now: total = days of the whole childhood
function learned_changes(u, k, total)
    local out = {}
    for i, l in ipairs(LEARNED) do
        local share = total > 0 and k.t > 0 and math.min(1, k.t / total) * l.share or 0
        out[i] = share > 0 and share * (k.s[i] / k.t - learned_value(u, l)) or 0
    end
    return out
end

-- Moves the facets of a value, all by the same amount
local function move(u, l, by)
    local p = soul_of(u).personality.traits
    local facets = l.trait and TRAIT[l.trait].facets or {{l.facet, 1}}
    for _, f in ipairs(facets) do
        local i = df.personality_facet_type[f[1]]
        p[i] = math.max(0, math.min(100, math.floor(p[i] + f[2] * by + 0.5)))
    end
end

-- The mother it grew up with for the longest time
local function main_mother(k)
    local best, days
    for id, d in pairs(k.by or {}) do
        if not days or d > days or (d == days and id < best) then best, days = id, d end
    end
    return best and tonumber(best) or -1
end

-- Grown up: what it learned becomes its character
function end_childhood(u, k)
    local total = childhood_days(u)
    local before, changes = {}, learned_changes(u, k, total)
    for i, l in ipairs(LEARNED) do before[i] = learned_value(u, l) end
    for i, l in ipairs(LEARNED) do if changes[i] ~= 0 then move(u, l, changes[i]) end end
    local id = main_mother(k)
    local m = id ~= -1 and df.unit.find(id) or nil
    local name = m and dfhack.units.getReadableName(m) or id ~= -1 and parent_name_from_histfig(id) or nil
    local c = {}
    for i = 1, 3 do c[i] = learned_value(u, LEARNED[i]) - before[i] end
    if k.m ~= u.relationship_ids.Mother and u.following and u.following.id == k.m then u.following = nil end
    return {e = total > 0 and math.floor(math.min(1, k.t / total) * 100 + 0.5) or 0, m = id, n = name, c = c}
end

-- One day of a young animal. mothers: possible foster mothers of its species
function childhood_day(u, mothers)
    local own = u.relationship_ids.Mother
    local ku = key(u.id)
    local k = state.kindheit[ku]
    if not k then
        k = {m = own, w = 0, t = 0, s = {0, 0, 0, 0, 0, 0, 0, 0}, by = {}}
        state.kindheit[ku] = k
    end
    local m = k.m ~= -1 and df.unit.find(k.m) or nil
    if not together(u, m, true) then
        -- its own mother is always taken back at once
        local mother = own ~= -1 and own ~= k.m and df.unit.find(own) or nil
        if together(u, mother, true) then
            k.m, k.w, m = own, 0, mother
            u.following = mother
        else
            k.w = k.w + 1
            if k.w <= SEARCH_DAYS then return end
            local best
            for _, f in ipairs(mothers or {}) do
                if f.u.id ~= k.m and f.u.id ~= u.id and together(u, f.u)
                    and (not best or f.n < best.n or (f.n == best.n and f.day > best.day)) then best = f end
            end
            if not best then return end
            best.n = best.n + 1   -- the next one goes to a mother with fewer
            k.m, k.w, m = best.u.id, 0, best.u
            u.following = m
        end
    end
    k.w = 0
    if k.m ~= own and u.following ~= m then u.following = m end
    if not soul_of(m) or not soul_of(u) then return end
    k.t = k.t + 1
    -- what she is, without the bonus of her sex and the one for having young
    for i, l in ipairs(LEARNED) do
        local v = learned_value(m, l) - (l.trait and bonus_in(m, l.trait) or 0)
        k.s[i] = k.s[i] + math.max(0, math.min(100, math.floor(v + 0.5)))
    end
    k.by[key(k.m)] = (k.by[key(k.m)] or 0) + 1
end

-- Daily, for all young of the fort
function childhood_daily()
    if not bonus_on() and next(state.mut or {}) then bonus_restore() end
    if not character_on() then return end
    local bonus = bonus_on()
    local wild = bonus and setting('wesen_wild', DEFAULTS.character_wild)
    local with_young = {}   -- [unit id] = true: mothers with young by their side
    state.kindheit, state.geworfen = state.kindheit or {}, state.geworfen or {}
    local today = now() // TICKS_PER_DAY_SCAN
    local young, females, birth = {}, {}, {}
    for _, u in ipairs(df.global.world.units.active) do
        if not is_tracked(u) or dfhack.units.isDead(u) or not raises_young(u.race) then   -- nothing to learn
        elseif not dfhack.units.isFortControlled(u) then
            local own = wild and u.relationship_ids.Mother or -1
            if own ~= -1 and not with_young[own] and not dfhack.units.isAdult(u) and together(u, df.unit.find(own), true) then with_young[own] = true end
        else
            if dfhack.units.isAdult(u) then
                local k = state.kindheit[key(u.id)]
                if k and not k.e and soul_of(u) then state.kindheit[key(u.id)] = end_childhood(u, k)
                elseif dfhack.units.isFemale(u) then table.insert(females, u) end
                if bonus then sex_bonus_seen(u) end
            else
                table.insert(young, u)
                -- births before the mod kept the day
                local mother = u.relationship_ids.Mother
                if mother ~= -1 then
                    local day = today - math.floor((dfhack.units.getAge(u, true) or 0) * DAYS_PER_YEAR)
                    if not birth[mother] or day > birth[mother] then birth[mother] = day end
                end
            end
        end
    end
    local mothers = {}   -- [race] = {{u, day, n = young that took her}, ...}
    if #young > 0 then
        local fosters = {}
        for _, k in pairs(state.kindheit) do if not k.e and k.m then fosters[k.m] = (fosters[k.m] or 0) + 1 end end
        for _, u in ipairs(females) do
            local day = math.max(birth[u.id] or -1, state.geworfen[key(u.id)] or -1)
            if day >= 0 and today - day <= FOSTER_DAYS then
                mothers[u.race] = mothers[u.race] or {}
                table.insert(mothers[u.race], {u = u, day = day, n = fosters[u.id] or 0})
            end
        end
        for _, u in ipairs(young) do
            childhood_day(u, mothers[u.race])
            local k = state.kindheit[key(u.id)]
            if k and k.w == 0 and k.m ~= -1 then with_young[k.m] = true end
        end
    end
    if bonus then mother_bonus_daily(with_young) end
    for id, day in pairs(state.geworfen) do if today - day > FOSTER_DAYS then state.geworfen[id] = nil end end
    -- young that died or left before they grew up
    for id, k in pairs(state.kindheit) do
        if not k.e then
            local u = df.unit.find(tonumber(id))
            if not u or dfhack.units.isDead(u) then state.kindheit[id] = nil end
        end
    end
    big_changed('kindheit')   -- the records are changed in place
end

function forget_childhood() raises_cache = {} end

-- Childhood part of the Character page ------------------------------------------
local function animal_name(id, saved)
    local u = id and id ~= -1 and df.unit.find(id)
    return u and dfhack.units.getReadableName(u) or saved or id and id ~= -1 and parent_name_from_histfig(id) or T('child_unknown') -- EN: "unknown"
end

-- "timid, nervous": courage and nerves of a mother in words
local function manner(id)
    local u = id and id ~= -1 and df.unit.find(id)
    if not u or not soul_of(u) then return nil end
    local words = {}
    for _, t in ipairs{'courage', 'nerves'} do
        local level = character_level(character_now(u, TRAIT[t]) - bonus_in(u, t))   -- what she passes on
        if level ~= 3 then table.insert(words, T('char_' .. t .. '_' .. level)) end
    end
    return #words > 0 and table.concat(words, ', ') or T('child_average') -- EN: "average"
end

-- Lines {label key, text, pen}; nil when there is nothing to tell
function childhood_rows(u, knowledge)
    local rows = {}
    local function row(label, text, pen) table.insert(rows, {label = label, text = text, pen = pen or COLOR_WHITE}) end
    local k, own = (state.kindheit or {})[key(u.id)], u.relationship_ids.Mother
    if not character_on() then return nil end
    local function changes(c)
        local t = {}
        for i = 1, 3 do
            local n = math.floor(math.abs(c[i]) + 0.5) * (c[i] < 0 and -1 or 1)
            if n ~= 0 then table.insert(t, T('char_' .. LEARNED[i].trait) .. (n > 0 and ' +' or ' ') .. n) end
        end
        return #t > 0 and table.concat(t, ', ') or T('child_no_change') -- EN: "nothing"
    end
    if k and k.e then
        row('child_grew_up', T(k.m == -1 and 'child_alone' or k.m == own and 'child_by_mother' or 'child_by_foster', animal_name(k.m, k.n)))
        if knowledge >= 1 then
            row('child_learned', T('child_percent', k.e)) -- EN: "%d %% of its childhood"
            if k.e > 0 then row('child_changed', changes(k.c)) end
        end
        return rows
    end
    if dfhack.units.isAdult(u) or not dfhack.units.isFortControlled(u) then return nil end
    if not raises_young(u.race) then row('child_grows_up', T('child_species_alone'), COLOR_GREY) return rows end -- EN: "nobody, as usual for its kind"
    k = k or {m = own, w = 0, t = 0, s = {}, by = {}}
    if own ~= -1 then local w = manner(own) row('child_mother', animal_name(own) .. (w and ' (' .. w .. ')' or '')) end
    if k.w > 0 then
        row('child_grows_up', k.w <= SEARCH_DAYS and T('child_searching', day_count(SEARCH_DAYS + 1 - k.w)) or T('child_no_mother'), COLOR_YELLOW) -- EN: "misses its mother and learns nothing (%s to go)" | "nobody: no mother and no foster mother here"
    elseif k.m == own then row('child_grows_up', T('child_with_mother'), COLOR_LIGHTGREEN) -- EN: "its mother"
    else local w = manner(k.m) row('child_grows_up', T('child_with_foster', animal_name(k.m)) .. (w and ' (' .. w .. ')' or ''), COLOR_LIGHTGREEN) end -- EN: "foster mother: %s"
    if knowledge >= 1 then
        local total = childhood_days(u)
        if total > 0 then row('child_learned', T('child_percent', math.floor(math.min(1, k.t / total) * 100 + 0.5))) end -- EN: "%d %% of its childhood"
        if k.t > 0 then row('child_so_far', T('child_once_grown', changes(learned_changes(u, k, total)))) end -- EN: "%s (once grown up)"
    end
    return rows
end
