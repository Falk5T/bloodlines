-- Bloodlines: fathers, hidden colours, historical figures, pedigree, names, births, eggs (sections 8-13)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 8. Father detection
--
-- When a pregnancy starts, DF copies the father's appearance genes into the
-- mother (pregnancy_genes). The male with exactly these genes is the father.
-- If none matches, the closest male nearby is assumed.

function genes_equal(a, b)
    if not a or not b then return false end
    if #a.appearance ~= #b.appearance or #a.colors ~= #b.colors then return false end
    for i = 0, #a.appearance - 1 do
        if a.appearance[i] ~= b.appearance[i] then return false end
    end
    for i = 0, #a.colors - 1 do
        if a.colors[i] ~= b.colors[i] then return false end
    end
    return true
end

local function distance(a, b)
    if a.pos.z ~= b.pos.z then return math.huge end
    return math.max(math.abs(a.pos.x - b.pos.x), math.abs(a.pos.y - b.pos.y))
end

-- Returns the father (or nil) and the method: 'gene', 'gene_multi' (several
-- males with these genes), 'nachbar' (nearby) or 'unbekannt' (unknown). The
-- method values are saved and must not change.
local function find_father(mother)
    local gene_matches, nearby = {}, {}
    -- the game also stores the father's caste; pregnancies made by DFHack tools
    -- may carry the mother's own caste instead, then any caste is accepted
    local caste = mother.pregnancy_caste
    local any_caste = caste < 0 or caste == mother.caste
    for _, u in ipairs(df.global.world.units.active) do
        if u ~= mother and u.race == mother.race and dfhack.units.isMale(u)
            and (any_caste or u.caste == caste) and not dfhack.units.isDead(u) then
            if genes_equal(mother.pregnancy_genes, u.appearance.genes) then
                table.insert(gene_matches, u)
            elseif distance(u, mother) <= NEARBY_RANGE then
                table.insert(nearby, u)
            end
        end
    end
    local function closest(list)
        table.sort(list, function(a, b) return distance(a, mother) < distance(b, mother) end)
        return list[1]
    end
    if #gene_matches > 0 then return closest(gene_matches), #gene_matches > 1 and 'gene_multi' or 'gene' end
    if #nearby > 0 then return closest(nearby), 'nachbar' end
    return nil, 'unbekannt'
end

-------------------------------------------------------------------------------
-- 9. Hidden colour carriers
--
-- A parent is proven to carry a hidden colour once a young animal shows
-- exactly that colour while the parent itself does not.

function caste_of(u)
    return df.creature_raw.find(u.race).caste[u.caste]
end

local function record_hidden_colors(child, parents)
    local child_caste = caste_of(child)
    for _, p in ipairs(parents) do
        local parent_caste = caste_of(p)
        local genes = p.appearance.genes.colors
        for i, child_mod in ipairs(child_caste.color_modifiers) do
            local mod = parent_caste.color_modifiers[i]
            if mod and mod.part == child_mod.part
                and mod.genetic_model == df.genetic_model_type.DOMINANT_LESS
                and mod.genetic_index + 1 < #genes then
                local a, b = genes[mod.genetic_index], genes[mod.genetic_index + 1]
                local shown = p.appearance.colors[i]
                local hidden = (a == shown) and b or a
                local child_pattern = child_mod.pattern_index[child.appearance.colors[i]]
                local hidden_pattern = mod.pattern_index[hidden]
                if a ~= b and hidden ~= shown and child_pattern and child_pattern == hidden_pattern then
                    local k = key(p.id)
                    state.traeger = state.traeger or {}
                    state.traeger[k] = state.traeger[k] or {}
                    state.traeger[k][tostring(i)] = hidden_pattern
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- 10. Historical figures
--
-- The game only shows relations for historical figures. Fortress-bred animals
-- and their parents get one (built like DF's own animal figures), linked as
-- mother/father/child.

local link_family
do
    -- Whereabouts to copy: those of a citizen who is a historical figure
    local function whereabouts_template()
        for _, u in ipairs(dfhack.units.getCitizens(true)) do
            local hf = df.historical_figure.find(u.hist_figure_id)
            if hf and hf.info and hf.info.whereabouts then return hf.info.whereabouts end
        end
    end

    -- Fallback only (see create_histfig_native).
    -- Save-file chunk for the nemesis record (as in DFHack's modtools/create-unit)
    local function assign_unit_chunk(nem)
        local w = df.global.world.worldgen
        if w.next_unit_chunk_offset >= 100 then
            w.next_unit_chunk_id = df.global.unit_chunk_next_id
            df.global.unit_chunk_next_id = df.global.unit_chunk_next_id + 1
            w.next_unit_chunk_offset = 0
        end
        nem.save_file_id = w.next_unit_chunk_id
        nem.member_idx = w.next_unit_chunk_offset
        w.next_unit_chunk_offset = w.next_unit_chunk_offset + 1
    end

    -- Creates a historical figure and nemesis record for an animal
    local function create_histfig(u)
        local hf = df.historical_figure:new()
        hf.unit_id = u.id
        hf.race = u.race
        hf.caste = u.caste
        hf.profession = u.profession
        hf.sex = u.sex
        hf.name:assign(u.name)
        hf.appeared_year = df.global.cur_year
        hf.born_year = u.birth_year
        hf.born_seconds = u.birth_time
        hf.curse_year = u.curse_year
        hf.curse_seconds = u.curse_time
        hf.birth_year_bias = u.birth_year_bias
        hf.birth_time_bias = u.birth_time_bias
        hf.old_year = u.old_year
        hf.old_seconds = u.old_time
        hf.died_year = -1
        hf.died_seconds = -1
        hf.civ_id = u.civ_id
        hf.population_id = u.population_id
        hf.breed_id = -1
        hf.cultural_identity = u.cultural_identity
        hf.info = {new = true}
        hf.info.whereabouts = {new = true}
        hf.info.kills = {new = true}
        local template = whereabouts_template()
        if template then hf.info.whereabouts:assign(template) end
        hf.info.whereabouts.year = df.global.cur_year
        hf.info.whereabouts.year_tick = df.global.cur_year_tick

        local nem = df.nemesis_record:new()
        nem.unit_id = u.id
        nem.unit = u
        nem.figure = hf
        nem.group_leader_id = -1
        nem.activeplotindex = -1
        nem.travel_link_nemid = -1
        nem.ideal_item_container_id = -1
        nem.next_plot_year = -1
        nem.next_plot_season_count = -1

        -- assign ids and insert only now that everything is built
        hf.id = df.global.hist_figure_next_id
        df.global.hist_figure_next_id = hf.id + 1
        hf.family_head_id = hf.id
        nem.id = df.global.nemesis_next_id
        df.global.nemesis_next_id = nem.id + 1
        -- pool_id stays -1 (set by :new()): it marks an object the game did not
        -- allocate from its own pools. Never copy or change it.
        assign_unit_chunk(nem)
        hf.nemesis_id = nem.id
        df.global.world.history.figures:insert('#', hf)
        df.global.world.nemesis.all:insert('#', nem)
        u.general_refs:insert('#', {new = df.general_ref_is_nemesisst, nemesis_id = nem.id})
        u.flags1.important_historical_figure = true
        u.flags2.important_historical_figure = true
        u.hist_figure_id = hf.id
        u.hist_figure_id2 = hf.id
        return hf
    end

    -- DF's own way (unit::create_nemesis: important, inplay, just_born), as
    -- rome of oxtrot (DFHack team) advised on 2026-12-15. Returns nil if
    -- this DFHack has no such method; the own Lua code is the fallback then.
    local function create_histfig_native(u)
        local ok_m, method = pcall(function() return u.create_nemesis end)
        if not ok_m or not method then return nil end
        local nem = u:create_nemesis(0, 1, false)
        if nem and nem.figure then return nem.figure end
        if u.hist_figure_id ~= -1 then return df.historical_figure.find(u.hist_figure_id) end
    end

    local function ensure_histfig(u)
        if u.hist_figure_id ~= -1 then
            return df.historical_figure.find(u.hist_figure_id)
        end
        local ok_n, native = pcall(create_histfig_native, u)
        if ok_n and native then return native end
        if not ok_n then
            dfhack.printerr('bloodlines: create_nemesis failed, using own code: ' .. tostring(native))
        end
        -- a failed call may still have made the figure
        if u.hist_figure_id ~= -1 then return df.historical_figure.find(u.hist_figure_id) end
        local ok, hf = pcall(create_histfig, u)
        if not ok then
            dfhack.printerr('bloodlines: could not create historical figure: ' .. tostring(hf))
            return nil
        end
        return hf
    end

    local function add_hf_link(hf, link_class, target_id)
        for _, l in ipairs(hf.histfig_links) do
            if link_class:is_instance(l) and l.target_hf == target_id then return end
        end
        local l = link_class:new()
        l.target_hf = target_id
        l.link_strength = 100
        hf.histfig_links:insert('#', l)
    end

    function link_family(child, mother, father)
        if not histfigs_on() then return end
        local child_hf = ensure_histfig(child)
        if not child_hf then return end
        for _, parent in ipairs({{mother, df.histfig_hf_link_motherst}, {father, df.histfig_hf_link_fatherst}}) do
            local p, link_class = parent[1], parent[2]
            if p then
                local parent_hf = ensure_histfig(p)
                if parent_hf then
                    add_hf_link(child_hf, link_class, parent_hf.id)
                    add_hf_link(parent_hf, df.histfig_hf_link_childst, child_hf.id)
                end
            end
        end
    end
end

-- Only animals of the own fortress get historical figures
local function is_fort_animal(u)
    return u and dfhack.units.isFortControlled(u)
end

-- Links young recorded before this feature existed (once per fortress)
function backfill_histfigs()
    if not histfigs_on() or state.hf_nachgeholt then return end
    for child_id, c in pairs(state.children) do
        local child = df.unit.find(tonumber(child_id))
        local mother = df.unit.find(c.mother)
        if child and is_fort_animal(mother) and not dfhack.units.isDead(child) then
            link_family(child, mother, c.father ~= -1 and df.unit.find(c.father) or nil)
        end
    end
    state.hf_nachgeholt = true
end

function on_new_pregnancy(mother)
    local father, method = find_father(mother)
    heritable_values(mother)
    if father then heritable_values(father) end   -- keep his values in case he dies or leaves
    pcall(keep_character, mother)
    pcall(keep_coat, mother)
    if father then pcall(keep_character, father) pcall(keep_coat, father) end
    local ok, layer = pcall(layer_at, mother.pos)
    state.pregnancies[key(mother.id)] = {
        father = father and father.id or -1,
        method = method,
        tick = now(),
        tiefe = ok and layer >= 0 and layer or nil,   -- underground layer at conception
    }
    if method ~= 'gene' then
        dfhack.printerr(('bloodlines: father of %s determined only by %s: %s'):format(
            unit_label(mother), method, father and unit_label(father) or 'none found'))
    end
    -- an infertile parent: the mod ends the conception at once (section 7f)
    local ok_f, ended = pcall(check_infertile_mating, mother, father and father.id or -1)
    if ok_f and ended then state.pregnancies[key(mother.id)] = nil end
end

-------------------------------------------------------------------------------
-- 11. Pedigree: generations, litters, nicknames, inbreeding

-- 1 -> A, 26 -> Z, 27 -> AA, ...
local function litter_letter(n)
    local t = ''
    while n > 0 do
        local r = (n - 1) % 26
        t = string.char(65 + r) .. t
        n = (n - 1 - r) // 26
    end
    return t
end

-- Starts the next litter of a species in this fortress, returns its letter
local function next_litter(race)
    state.wuerfe = state.wuerfe or {}
    local k = key(race)
    state.wuerfe[k] = (state.wuerfe[k] or 0) + 1
    return litter_letter(state.wuerfe[k])
end

function nickname(generation, letter, number)
    return ('G%d %s%d'):format(generation, letter, number)
end

-- The nickname the mod gives a young: a name from the lists (kept in its
-- record, so a removed name comes back the same) or its generation code
function auto_nickname(u, c)
    c.race = c.race or u.race
    if name_style(u.race) == 'list' then
        if c.nick then return c.nick end
        local ok, name = pcall(pick_list_name, u)
        if ok and name then
            c.nick = name
            return name
        end
    end
    return nickname(c.gen or 1, c.wurf or '?', c.nr or 0)
end

-- Founders = 0, young = higher parent generation + 1
function generation_of(id, depth)
    depth = depth or 0
    if not id or id == -1 or depth > 60 then return 0 end
    local c = state.children[key(id)]
    if not c then return 0 end
    if not c.gen then
        c.gen = 1 + math.max(generation_of(c.mother, depth + 1), generation_of(c.father, depth + 1))
        big_changed('children', key(id))
    end
    return c.gen
end

-------------------------------------------------------------------------------
-- Name lists: real names for nicknames instead of "G3 B4"
--
-- Text files named by the creature ID from the raws (DOG.txt, SHEEP.txt,
-- BIRD_CHICKEN.txt ...) or ALL for every species; anything after a dot is a
-- name for the list (HORSE.racehorses.txt, ALL.dwarven.txt). Inside: sections
-- [male], [female] and [any] (lines before the first section count as
-- [any]), one name per line, # starts a comment. Found in:
--   1. dfhack-config/bloodlines/names/ (the player's own, survives updates)
--   2. every installed or active mod with a folder bloodlines_names/
--      (name packs on the Workshop; Bloodlines brings its own lists there)
-- Besides, the legends of the world: names of the gods, rulers and beasts the
-- fortress's civilisation knows. Every file can be switched off in the
-- settings; the rest is merged. A species uses its own names first, then the
-- ones for every species; when every name is taken, a used name gets a
-- number: "Bella II".
NAMES_SUBDIR = 'bloodlines_names'
PLAYER_NAMES_DIR = 'dfhack-config/bloodlines/names'
NAME_MAX_LEN = 20
NAME_SECTIONS = {male = true, female = true, any = true}

NAME_CACHE = nil   -- the merged lists, built on first use (see name_lists)

-- one file into lists[ID] = {male = {...}, female = {...}, any = {...}};
-- seen[ID][section][name] avoids duplicates; returns names added, skipped
function read_name_file(path, species, lists, seen)
    local f = io.open(path, 'rb')
    if not f then return 0, 0 end
    local text = f:read('*a') or ''
    f:close()
    text = text:gsub('^\239\187\191', '')   -- UTF-8 byte order mark
    local added, skipped, section = 0, 0, 'any'
    lists[species] = lists[species] or {male = {}, female = {}, any = {}}
    seen[species] = seen[species] or {male = {}, female = {}, any = {}}
    for line in (text .. '\n'):gmatch('([^\n]*)\n') do
        line = line:gsub('#.*$', ''):match('^%s*(.-)%s*$')
        local head = line:match('^%[(%a+)%]$')
        if head then
            section = NAME_SECTIONS[head:lower()] and head:lower() or 'any'
        elseif line ~= '' then
            -- the game's character set: names with letters it lacks are left out
            local ok, name = pcall(dfhack.utf2df, line)
            if ok and name and #name <= NAME_MAX_LEN and not (name:find('?', 1, true) and not line:find('?', 1, true)) then
                if not seen[species][section][name] then
                    seen[species][section][name] = true
                    table.insert(lists[species][section], name)
                    added = added + 1
                end
            else
                skipped = skipped + 1
            end
        end
    end
    return added, skipped
end

-- all .txt files of one folder: a source entry for the settings tab with
-- one entry per file {id, key, lists = {male, female, any}, names, skipped}
function read_name_dir(dir, label)
    local source = {label = label, path = dir, files = {}, names = 0, skipped = 0}
    local files = dfhack.filesystem.listdir(dir) or {}
    table.sort(files)
    for _, file in ipairs(files) do
        local stem = file:match('^(.+)%.[tT][xX][tT]$')
        if stem then
            local id, tag = stem:match('^([^%.]+)%.(.+)$')
            id = (id or stem):upper()
            local lists, seen = {}, {}
            local added, skipped = read_name_file(dir .. '/' .. file, id, lists, seen)
            table.insert(source.files, {id = id, tag = tag, key = label .. ':' .. stem:upper(),
                lists = lists[id], names = added, skipped = skipped})
            source.names = source.names + added
            source.skipped = source.skipped + skipped
        end
    end
    return source
end

-- first letter upper case, in the game's character set
function capitalize_df(name)
    local ok, first = pcall(dfhack.upperCp437, name:sub(1, 1))
    return (ok and first or name:sub(1, 1):upper()) .. name:sub(2)
end

-- The legends of this world as a name source: first names of the figures
-- the fortress's civilisation knows of -
--   gods: the gods of the civilisation
--   rulers: everyone who held an office in it or in the fortress (monarchs too)
--   generals: who led the winning side of a battle the civilisation fought
--   heroes: who killed many (LEGEND_NOTABLE notable kills or LEGEND_KILLS in all)
--   beasts: megabeasts, titans, forgotten beasts and demons
-- Read once per loaded world (the cache is dropped on unload); only the
-- figures and the battles are walked, not the whole history.
LEGEND_NOTABLE = 3
LEGEND_KILLS = 10
function read_world_names()
    local source = {label = 'world', files = {}, names = 0, skipped = 0, kinds = {}}
    local list = {male = {}, female = {}, any = {}}
    local seen, taken, count = {}, {}, 0
    local function add(hf, kind)
        if not hf or taken[hf.id] then return end
        local name = hf.name.first_name or ''
        if name == '' or #name > NAME_MAX_LEN then return end
        taken[hf.id] = true
        name = capitalize_df(name)
        local section = hf.sex == 1 and 'male' or hf.sex == 0 and 'female' or 'any'
        if seen[section .. ':' .. name] then return end
        seen[section .. ':' .. name] = true
        table.insert(list[section], name)
        source.kinds[kind] = (source.kinds[kind] or 0) + 1
        count = count + 1
    end
    local ok = pcall(function()
        local civ, group = df.global.plotinfo.civ_id, df.global.plotinfo.group_id
        local ent = df.historical_entity.find(civ)
        if ent then
            for _, id in ipairs(ent.relations.deities) do add(df.historical_figure.find(id), 'gods') end
        end
        local POS, FORMER = df.histfig_entity_link_type.POSITION, df.histfig_entity_link_type.FORMER_POSITION
        local beast_flags = {'HAS_ANY_MEGABEAST', 'HAS_ANY_TITAN', 'HAS_ANY_FEATURE_BEAST', 'HAS_ANY_DEMON'}
        local beast_race = {}
        local function is_beast(race)
            if race < 0 then return false end
            if beast_race[race] == nil then
                local cr = df.creature_raw.find(race)
                local beast = false
                for _, f in ipairs(beast_flags) do
                    local ok2, v = pcall(function() return cr.flags[f] end)
                    if ok2 and v then beast = true break end
                end
                beast_race[race] = beast
            end
            return beast_race[race]
        end
        local function kills(hf)
            local k = hf.info and hf.info.kills
            if not k then return 0, 0 end
            local total = #k.events
            for _, n in ipairs(k.killed_count) do total = total + n end
            return #k.events, total
        end
        for _, hf in ipairs(df.global.world.history.figures) do
            local ruler = false
            for _, link in ipairs(hf.entity_links) do
                if link.entity_id == civ or (group ~= -1 and link.entity_id == group) then
                    local t = link:getType()
                    if t == POS or t == FORMER then ruler = true break end
                end
            end
            if ruler then
                add(hf, 'rulers')
            elseif is_beast(hf.race) then
                add(hf, 'beasts')
            else
                local notable, total = kills(hf)
                if notable >= LEGEND_NOTABLE or total >= LEGEND_KILLS then add(hf, 'heroes') end
            end
        end
        -- generals who won a battle of the civilisation: the side that lost
        -- the smaller share of its fighters won
        local BATTLE = df.history_event_collection_type.BATTLE
        local WAR_EVENTS = {[df.history_event_type.WAR_ATTACKED_SITE] = true,
            [df.history_event_type.WAR_FIELD_BATTLE] = true}
        local function losses(counts, deaths)
            local c, d = 0, 0
            for i = 0, #counts - 1 do c, d = c + counts[i], d + (deaths[i] or 0) end
            return c > 0 and d / c or 1
        end
        for _, col in ipairs(df.global.world.history.event_collections.all) do
            if col:getType() == BATTLE then
                for _, ev_id in ipairs(col.events) do
                    local ev = df.history_event.find(ev_id)
                    if ev and WAR_EVENTS[ev:getType()] and (ev.attacker_civ == civ or ev.defender_civ == civ) then
                        local att = losses(col.attacker_squad_counts, col.attacker_squad_deaths)
                        local def = losses(col.defender_squad_counts, col.defender_squad_deaths)
                        local winner = att < def and ev.attacker_general_hf or def < att and ev.defender_general_hf or -1
                        if winner ~= -1 then add(df.historical_figure.find(winner), 'generals') end
                        break
                    end
                end
            end
        end
    end)
    if ok or count > 0 then
        table.insert(source.files, {id = 'ALL', tag = 'legends', key = 'world:ALL.LEGENDS',
            lists = list, names = count, skipped = 0})
        source.names = count
    end
    return source
end

-- Is a list file switched off in the Names tab? (per fortress)
function name_file_off(file_key)
    return (state.names_off or {})[file_key] == true
end

function set_name_file_off(file_key, off)
    state.names_off = state.names_off or {}
    state.names_off[file_key] = off or nil
end

-- The merged name lists of every file that is switched on:
-- {lists = {[ID] = {male, female, any}}, sources = {...}}. The files are read
-- once (reload: read them again); merging again is cheap.
function name_lists(reload)
    if not NAME_CACHE or reload then
        local sources = {}
        if not dfhack.filesystem.isdir(PLAYER_NAMES_DIR) then
            pcall(dfhack.filesystem.mkdir_recursive, PLAYER_NAMES_DIR)
        end
        table.insert(sources, read_name_dir(PLAYER_NAMES_DIR, 'player'))
        local ok, mod_paths = pcall(function()
            return require('script-manager').get_mod_paths(NAMES_SUBDIR)
        end)
        for _, mp in ipairs(ok and mod_paths or {}) do
            table.insert(sources, read_name_dir(mp.path, mp.id))
        end
        local ok2, world = pcall(read_world_names)
        if ok2 and world then table.insert(sources, world) end
        NAME_CACHE = {sources = sources}
    end
    local lists, seen = {}, {}
    for _, src in ipairs(NAME_CACHE.sources) do
        for _, file in ipairs(src.files) do
            if not name_file_off(file.key) and file.lists then
                local into = lists[file.id] or {male = {}, female = {}, any = {}}
                local have = seen[file.id] or {male = {}, female = {}, any = {}}
                lists[file.id], seen[file.id] = into, have
                for section in pairs(NAME_SECTIONS) do
                    for _, name in ipairs(file.lists[section] or {}) do
                        if not have[section][name] then
                            have[section][name] = true
                            table.insert(into[section], name)
                        end
                    end
                end
            end
        end
    end
    NAME_CACHE.lists = lists
    return NAME_CACHE
end

function forget_name_lists() NAME_CACHE = nil end

-- 'list' (names from the lists) or 'gen' (generation codes) for a species:
-- its own choice in the settings, else the fortress-wide one
function name_style(race)
    local t = race and race_token(race)
    local own = t and (state.name_style_sp or {})[t]
    if own == 'list' or own == 'gen' then return own end
    local v = state.name_style
    if v == 'list' or v == 'gen' then return v end
    return DEFAULTS.name_style
end

function set_species_name_style(race, style)
    local t = race_token(race)
    if not t then return end
    state.name_style_sp = state.name_style_sp or {}
    state.name_style_sp[t] = style
end

-- when a species' own names are used up: 'all' (the list for all species,
-- then numbers) or 'species' (only its own names, numbered)
function name_fallback()
    local v = state.name_fallback
    if v == 'all' or v == 'species' then return v end
    return DEFAULTS.name_fallback
end

ROMAN = {'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI', 'XII', 'XIII', 'XIV', 'XV', 'XVI', 'XVII', 'XVIII', 'XIX', 'XX'}

-- Nicknames taken in a species: of every animal of it on the map, alive or
-- dead, and the names the mod gave to its recorded young
function names_in_use(race)
    local used = {}
    for _, u in ipairs(df.global.world.units.all) do
        if u.race == race and (u.name.nickname or '') ~= '' then used[u.name.nickname] = true end
    end
    for _, c in pairs(state.children) do
        if c.nick and c.race == race then used[c.nick] = true end
    end
    for _, rec in pairs(state.founder_nicks or {}) do
        if rec.nick and rec.race == race then used[rec.nick] = true end
    end
    return used
end

-- the free names of one list section set: own sex first, then [any]
function free_names(entry, sex, used, out)
    if not entry then return out end
    for _, section in ipairs({sex, 'any'}) do
        for _, name in ipairs(section and entry[section] or {}) do
            if not used[name] and not out.seen[name] then
                out.seen[name] = true
                table.insert(out, name)
            end
        end
    end
    return out
end

-- A random free name for a unit, or nil when no list has any name for it.
-- skip: a name not to give again (the dialog's "another name")
function pick_list_name(u, skip, used)
    local token = race_token(u.race)
    local lists = name_lists().lists
    local sex = dfhack.units.isFemale(u) and 'female' or dfhack.units.isMale(u) and 'male' or nil
    used = used or names_in_use(u.race)
    if skip then used[skip] = true end
    local own = token and lists[token]
    local own_names = free_names(own, sex, {}, {seen = {}})
    -- 'species': a species with its own list only uses that one and numbers
    -- its names when they run out; 'all': the list for all species first
    local species_only = name_fallback() == 'species' and #own_names > 0
    local pool = free_names(own, sex, used, {seen = {}})
    if #pool == 0 and not species_only then pool = free_names(lists.ALL, sex, used, {seen = {}}) end
    if #pool > 0 then return pool[roll(#pool)] end
    -- every name is taken: a used one with a number, "Bella II"
    local all = own_names
    if not species_only then free_names(lists.ALL, sex, {}, all) end
    if #all == 0 then return nil end
    for _ = 1, 20 do
        local base = all[roll(#all)]
        for _, numeral in ipairs(ROMAN) do
            local name = base .. ' ' .. numeral
            if #name <= NAME_MAX_LEN + 6 and not used[name] then return name end
        end
    end
    return nil
end

-- For young recorded without a litter (born before nicknames existed or while
-- they were off): rebuild litters (same mother, born close together), give
-- them the next free letters in birth order and set nicknames. Young that
-- already have a litter but no nickname (e.g. after remove_nicknames) get
-- their nickname back. Returns the number of young named and of litters found.
-- Founders and animals brought in have no litter, so no generation code; with
-- name lists they get a name too. state.founder_nicks[id] = {nick, race}
-- remembers it, so that removing and giving again brings the same name.
-- race: only this species. arrivals: the daily look at the species of the
-- breeding programme, see name_arrivals
function name_founders(race, arrivals)
    state.founder_nicks = state.founder_nicks or {}
    local named = 0
    local ticked = {}   -- [race] = in the programme (one look-up per species)
    local function wanted(u)
        if not arrivals then return true end
        if ticked[u.race] == nil then ticked[u.race] = in_programme(u.race) and true or false end
        -- the newborn wait: a birth is recorded a moment after it happened
        return ticked[u.race] and not state.founder_nicks[key(u.id)]
            and now() - (u.birth_year * TICKS_PER_YEAR + u.birth_time) > 2 * TICKS_PER_DAY_SCAN
    end
    for _, u in ipairs(df.global.world.units.active) do
        if (not race or u.race == race) and wanted(u) and dfhack.units.isFortControlled(u) and dfhack.units.isAnimal(u) and not dfhack.units.isCitizen(u)
            and not dfhack.units.isDead(u) and not state.children[key(u.id)]
            and (u.name.nickname or '') == '' and nicknames_for(u.race) and name_style(u.race) == 'list' then
            local rec = state.founder_nicks[key(u.id)]
            local name = rec and rec.nick
            if not name then
                local ok, picked = pcall(pick_list_name, u)
                name = ok and picked or nil
            end
            if name then
                state.founder_nicks[key(u.id)] = {nick = name, race = u.race}
                dfhack.units.setNickname(u, name)
                named = named + 1
            end
        end
    end
    return named
end

-- Once a day: animals bought, tamed or brought by migrants since get a name,
-- if their species is in the breeding programme. Every animal only once: one
-- whose nickname the player removed (for the autobutcher) stays without.
function name_arrivals()
    if nick_mode() == 'off' or not next(state.programme or {}) then return 0 end
    return name_founders(nil, true)
end

-- race: only this species
function backfill_nicknames(race)
    big_changed('children')   -- litters and generations are written below
    local candidates = {}
    for child_id, c in pairs(state.children) do
        local u = df.unit.find(tonumber(child_id))
        if u and (not race or u.race == race) and not c.wurf and dfhack.units.isFortControlled(u) then
            table.insert(candidates, {u = u, c = c, mother = c.mother or -1,
                t = u.birth_year * TICKS_PER_YEAR + u.birth_time})
        end
    end
    table.sort(candidates, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return a.u.id < b.u.id
    end)
    local open_litter = {}   -- [mother] = the litter she started last
    local named, litters = 0, 0
    for _, cand in ipairs(candidates) do
        local u, c = cand.u, cand.c
        local litter = cand.mother ~= -1 and open_litter[cand.mother]
        if not litter or litter.race ~= u.race or cand.t - litter.t > LITTER_WINDOW then
            litter = {letter = next_litter(u.race), n = 0, t = cand.t, race = u.race}
            if cand.mother ~= -1 then open_litter[cand.mother] = litter end
            litters = litters + 1
        end
        litter.n = litter.n + 1
        c.gen = c.gen or generation_of(tonumber(u.id))
        c.wurf, c.nr = litter.letter, litter.n
        if not dfhack.units.isDead(u) and (u.name.nickname or '') == '' and nicknames_for(u.race) then
            dfhack.units.setNickname(u, auto_nickname(u, c))
            named = named + 1
        end
    end
    for child_id, c in pairs(state.children) do
        local u = df.unit.find(tonumber(child_id))
        if u and (not race or u.race == race) and c.wurf and c.nr and dfhack.units.isFortControlled(u) and not dfhack.units.isDead(u)
            and (u.name.nickname or '') == '' and nicknames_for(u.race) then
            c.gen = c.gen or generation_of(tonumber(child_id))
            dfhack.units.setNickname(u, auto_nickname(u, c))
            named = named + 1
        end
    end
    named = named + name_founders(race)
    return named, litters
end

-- Removes the nicknames the mod gave (pattern "G3 B4") from recorded young, so
-- that DFHack's autobutcher, which skips named animals, can take them again.
-- Nicknames the player gave stay. Returns the number of young changed.
-- outside_only: only animals whose species is not in the breeding programme
function remove_nicknames(outside_only)
    local removed = 0
    for child_id, c in pairs(state.children) do
        local u = df.unit.find(tonumber(child_id))
        local nick = u and u.name.nickname or ''
        if nick ~= '' and not dfhack.units.isDead(u) and not (outside_only and in_programme(u.race))
            and ((c.gen and c.wurf and c.nr and nick == nickname(c.gen, c.wurf, c.nr))
                 or (c.nick and nick == c.nick) or nick:match('^G%d+ %u+%d+$')) then
            dfhack.units.setNickname(u, '')
            removed = removed + 1
        end
    end
    for id, rec in pairs(state.founder_nicks or {}) do
        local u = df.unit.find(tonumber(id))
        if not u or dfhack.units.isDead(u) then
            state.founder_nicks[id] = nil
        elseif rec.nick and u.name.nickname == rec.nick and not (outside_only and in_programme(u.race)) then
            dfhack.units.setNickname(u, '')
            removed = removed + 1
        end
    end
    return removed
end

-- New names for one species from the lists as they are now (e.g. after
-- switching lists in the Names tab): the names the mod gave - list names and
-- generation codes - are dropped and picked again; names the player gave
-- stay, and so do the names of dead animals (pedigrees keep them). Returns
-- the number of animals named.
function rename_species(race)
    big_changed('children')
    state.founder_nicks = state.founder_nicks or {}
    local young = {}
    for child_id, c in pairs(state.children) do
        local u = df.unit.find(tonumber(child_id))
        if u and u.race == race and not dfhack.units.isDead(u) and dfhack.units.isFortControlled(u) then
            local nick = u.name.nickname or ''
            if nick == '' or (c.nick and nick == c.nick) or nick:match('^G%d+ %u+%d+$')
                or (c.gen and c.wurf and c.nr and nick == nickname(c.gen, c.wurf, c.nr)) then
                c.nick = nil
                dfhack.units.setNickname(u, '')
                table.insert(young, {u = u, c = c})
            end
        end
    end
    for id, rec in pairs(state.founder_nicks) do
        local u = df.unit.find(tonumber(id))
        if u and u.race == race and not dfhack.units.isDead(u) then
            if rec.nick and u.name.nickname == rec.nick then dfhack.units.setNickname(u, '') end
            state.founder_nicks[id] = nil
        end
    end
    if not nicknames_for(race) then return 0 end
    local named = 0
    for _, y in ipairs(young) do
        dfhack.units.setNickname(y.u, auto_nickname(y.u, y.c))
        named = named + 1
    end
    return named + name_founders(race)
end

-- Inbreeding coefficient after Wright, from the recorded pedigree. Unknown
-- parents (founders, animals brought in) count as unrelated. A higher unit
-- id means a younger animal.

function parents_of(id)
    local c = state.children[key(id)]
    if c then return c.mother or -1, c.father or -1 end
    -- not recorded by the mod (e.g. born before it ran): the game's own
    -- parent links, often only the mother
    local ok, u = pcall(function() return df.unit.find(id) end)
    if ok and u then
        local rel = u.relationship_ids
        return rel.Mother or -1, rel.Father or -1
    end
    return -1, -1
end

local kinship_cache
local function kinship(a, b, depth)
    if not a or not b or a == -1 or b == -1 or depth > 16 then return 0 end
    local k = a < b and (a .. ':' .. b) or (b .. ':' .. a)
    if kinship_cache[k] then return kinship_cache[k] end
    local r
    if a == b then
        local m, f = parents_of(a)
        r = 0.5 * (1 + kinship(m, f, depth + 1))
    else
        local younger, older = a, b
        if younger < older then younger, older = older, younger end
        local m, f = parents_of(younger)
        r = 0.5 * (kinship(m, older, depth + 1) + kinship(f, older, depth + 1))
    end
    kinship_cache[k] = r
    return r
end

function inbreeding_coefficient(mother_id, father_id)
    kinship_cache = {}
    return kinship(mother_id, father_id, 0)
end

-- Inbreeding coefficient of a young animal (saved as 1/10000)
function coi_of(c)
    if not c then return nil end
    if c.coi_e4 then return c.coi_e4 / 10000 end
    return tonumber(c.coi)
end

-------------------------------------------------------------------------------
-- 12. Offspring and birth announcements

-- Announcements collected during one scan; identical ones are combined
pending_announcements = {}

-- Text for an outstanding or weak young animal, or nil.
-- remarkable: list of {a = attribute, above_max = bool, weight = n}
-- poor: {physical = {attributes}, mental = {attributes}, inbred = bool};
-- physical defects and inbreeding make the young "sickly", mental defects "dull"
local function birth_text(name, remarkable, poor)
    local sickly = #poor.physical > 0 or poor.inbred
    local dull = #poor.mental > 0
    local condition, reasons
    if sickly or dull then
        condition = (sickly and dull) and T('cond_both') -- EN: "sickly and dull"
            or sickly and T('cond_sickly') or T('cond_dull') -- EN: "sickly" | "dull"
        local names = {}
        for _, a in ipairs(poor.physical) do table.insert(names, T('attr_' .. a):lower()) end
        for _, a in ipairs(poor.mental) do table.insert(names, T('attr_' .. a):lower()) end
        local list
        if #names == 1 then list = names[1]
        elseif #names == 2 then list = names[1] .. ', ' .. names[2]
        elseif #names > 2 then list = T('reasons_more', names[1] .. ', ' .. names[2]) end -- EN: "%s and more"
        local parts = {}
        if list then table.insert(parts, T('reason_poor', list)) end -- EN: "poor %s"
        if poor.inbred then table.insert(parts, T('reason_inbred')) end -- EN: "inbred"
        reasons = table.concat(parts, ', ')
    end
    if #remarkable == 0 then
        return condition and T('birth_poor', condition, name, reasons) or nil -- EN: "A %s %s was born (%s)."
    end
    -- most important first: above the species limit, then by height of the value
    table.sort(remarkable, function(x, y)
        if x.above_max ~= y.above_max then return x.above_max end
        return x.weight > y.weight
    end)
    local function adjective(i)
        local a = remarkable[i].a
        return ENGLISH['adj_' .. a] and T('adj_' .. a) or a:lower()
    end
    local traits
    if #remarkable == 1 then traits = adjective(1)
    elseif #remarkable == 2 then traits = T('traits_two', adjective(1), adjective(2)) -- EN: "%s and %s"
    else traits = T('traits_more', adjective(1), adjective(2)) end -- EN: "%s, %s and more"
    local k = remarkable[1].above_max and 'birth_exceptional' or 'birth_remarkable'
    if condition then return T(k .. '_poor', traits, condition, name, reasons) end
    return T(k, traits, name)
end

-- Everything that happens to a new young animal (birth or hatching).
-- litter = {letter, n} for fortress animals, nil otherwise.
-- layer: underground layer the mother conceived in (section 7c), nil = surface
-- litter_key: the same for all young of one litter or clutch (section 7c)
-- Name of a parent no longer on the map, from its historical figure, or nil
function parent_name_from_histfig(unit_id)
    if not unit_id or unit_id == -1 then return nil end
    for _, hf in ipairs(df.global.world.history.figures) do
        if hf.unit_id == unit_id then
            local ok, name = pcall(dfhack.translation.translateName, hf.name, false)
            local cr = df.creature_raw.find(hf.race)
            local species = cr and cr.name[0] or ''
            if ok and name and name ~= '' then return name .. ', ' .. species end
            return species ~= '' and species or nil
        end
    end
end

-- Recorded young without a father whose father the game knows: the father
-- is filled in (once per load; the genes stay as they were inherited)
function backfill_parents()
    local n = 0
    for k, rec in pairs(state.children or {}) do
        if rec.father == -1 then
            local u = df.unit.find(tonumber(k))
            local f = u and u.relationship_ids.Father or -1
            if f ~= -1 then
                rec.father = f
                local fu = df.unit.find(f)
                rec.fname = fu and dfhack.units.getReadableName(fu) or parent_name_from_histfig(f)
                n = n + 1
            end
        end
    end
    if n > 0 then big_changed('children') end
    return n
end

local function process_offspring(u, mother_id, father_id, method, litter, layer, litter_key)
    -- the game keeps the parents too, also a father who has left the map
    -- since (found 2026-12-18: elk bird hatchlings of a father gone wild)
    if father_id == -1 then father_id = u.relationship_ids.Father end
    if mother_id == -1 then mother_id = u.relationship_ids.Mother end
    local mother = mother_id ~= -1 and df.unit.find(mother_id) or nil
    local father = father_id ~= -1 and df.unit.find(father_id) or nil
    local record = {mother = mother_id, father = father_id, method = method, race = u.race,
        mname = mother and dfhack.units.getReadableName(mother) or parent_name_from_histfig(mother_id),
        fname = father and dfhack.units.getReadableName(father) or parent_name_from_histfig(father_id)}
    state.children[key(u.id)] = record   -- filled in below, before the next save

    -- hidden colours, family links, the game's own parent fields
    local parents = {}
    if mother then table.insert(parents, mother) end
    if father then table.insert(parents, father) end
    pcall(record_hidden_colors, u, parents)
    if is_fort_animal(mother) or dfhack.units.isFortControlled(u) then
        local ok, err = pcall(link_family, u, mother, father)
        if not ok then dfhack.printerr('bloodlines: histfig link failed: ' .. tostring(err)) end
    end
    if mother_id ~= -1 and u.relationship_ids.Mother == -1 then
        u.relationship_ids.Mother = mother_id
    end
    if father_id ~= -1 and u.relationship_ids.Father == -1 then
        u.relationship_ids.Father = father_id
    end

    -- attributes
    if inheritance_mode() == 'mendel' then
        local ok_r, rates = pcall(mutation_rates, u, mother_id, father_id,
            inbreeding_coefficient(mother_id, father_id), layer, litter_key)
        if not ok_r then rates = nil end
        local mother_genotype = get_genotype(mother, mother_id, (mother or u).race, (mother or u).caste)
        local father_genotype = get_genotype(father, father_id, (father or u).race, (father or u).caste)
        inherit_mendel(u, mother_genotype, father_genotype, rates)
        local ok, err = pcall(inherit_size, u, mother, mother_id, father, father_id, rates)
        if not ok then dfhack.printerr('bloodlines: size inheritance failed: ' .. tostring(err)) end
        ok, err = pcall(inherit_metabolism, u, mother, mother_id, father, father_id, rates)
        if not ok then dfhack.printerr('bloodlines: metabolism inheritance failed: ' .. tostring(err)) end
        ok, err = pcall(inherit_wool, u, mother, mother_id, father, father_id, rates)
        if not ok then dfhack.printerr('bloodlines: wool inheritance failed: ' .. tostring(err)) end
        ok, err = pcall(inherit_fertility, u, mother, mother_id, father, father_id, rates)
        if not ok then dfhack.printerr('bloodlines: fertility inheritance failed: ' .. tostring(err)) end
        ok, err = pcall(inherit_character, u, mother, mother_id, father, father_id, rates)
        if not ok then dfhack.printerr('bloodlines: character inheritance failed: ' .. tostring(err)) end
        ok, err = pcall(inherit_coat, u, mother, mother_id, father, father_id, rates)
        if not ok then dfhack.printerr('bloodlines: coat inheritance failed: ' .. tostring(err)) end
    else
        local median = species_median_values(u.race, u.caste)
        local mother_values = (mother and heritable_values(mother)) or state.erb[key(mother_id)] or median
        local father_values = (father and heritable_values(father)) or state.erb[key(father_id)] or median
        inherit_blend(u, mother_values, father_values)
    end

    note_birth(mother_id)   -- she can be a foster mother now

    -- generation, litter and nickname
    record.gen = 1 + math.max(generation_of(mother_id), generation_of(father_id))
    if litter then
        record.wurf, record.nr = litter.letter, litter.n
        if nicknames_for(u.race) and (u.name.nickname or '') == '' then
            dfhack.units.setNickname(u, auto_nickname(u, record))
        end
    end

    -- inbreeding
    local coi = inbreeding_coefficient(mother_id, father_id)
    record.coi_e4 = math.floor(coi * 10000 + 0.5)
    local factor = INBREEDING_FACTOR[inbreeding_mode()]
    local poor = {physical = {}, mental = {}, inbred = false}
    record.penalty = 0   -- percent taken off the fitness attributes at birth
    if factor and coi > 0 then
        record.penalty = math.floor(coi * factor * 100 + 0.5)
        local keep = 1 - coi * factor
        for _, a in ipairs(FITNESS) do
            local obj = u.body.physical_attrs[a]
            obj.value = math.floor(obj.value * keep + 0.5)
            obj.max_value = math.floor(obj.max_value * keep + 0.5)
        end
        poor.inbred = coi >= SICKLY_COI
    end

    -- Remarkable traits for the announcement. Only traits that were not
    -- already expressed in both parents count: established lines stay quiet.
    local remarkable = {}
    if inheritance_mode() == 'mendel' then
        local g = state.gen[key(u.id)]
        local mother_g, father_g = state.gen[key(mother_id)], state.gen[key(father_id)]
        local function in_both_parents(kind, a, count)
            local x = mother_g and mother_g[kind] and mother_g[kind][a]
            local y = father_g and father_g[kind] and father_g[kind][a]
            return x and y and count(x) > 0 and count(y) > 0
        end
        local function check(kind, list, attrs)
            for _, a in ipairs(list) do
                local genes = g and g[kind] and g[kind][a]
                if genes then
                    if defects_on() and expressed_defects(genes) > 0
                        and not in_both_parents(kind, a, expressed_defects) then
                        table.insert(kind == 'p' and poor.physical or poor.mental, a)
                    end
                    if prime_on() and prime_counts(genes) > 0
                        and not in_both_parents(kind, a, prime_counts) then
                        local r = att_range(u.race, u.caste, kind, a)
                        table.insert(remarkable, {a = a, above_max = attrs[a].value > r[6],
                            weight = (attrs[a].value - r[3]) / math.max(1, r[6] - r[3])})
                    end
                end
            end
        end
        check('p', PHYSICAL, u.body.physical_attrs)
        -- mental traits only while the details window shows them, so that an
        -- announcement never names a trait the player cannot look up
        local soul = soul_of(u)
        if soul and mental_shown() then check('m', MENTAL, soul.mental_attrs) end
    end
    big_changed('children', key(u.id))   -- the record is complete now
    if dfhack.units.isFortControlled(u) then
        local text = birth_text(dfhack.units.getReadableName(u), remarkable, poor)
        if text then table.insert(pending_announcements, {text = text, unit = u.id}) end
        pcall(link_game_birth, u)
    end
end

-- Birth announcements linked to their animal. DF's own zoom goes to a fixed
-- position, which an animal has long left by the time the player clicks. The
-- mod keeps moving the position of its announcements to where the animal is
-- now, so a click on one jumps to the animal. The links are saved, so this
-- works after loading too. (The mod does not open the unit sheet itself:
-- setting the sheet's fields from outside crashed the game once.)
announce_watch_generation = announce_watch_generation or 0   -- global: see loop_generation
flush_announcements = nil
do
    local MAX_LINKED = 40        -- newest announcements kept up to date
    local WATCH_FRAMES = 10      -- how often the positions are updated: an animal moves a
                                 -- tile or two in that time, the click still lands on it

    local function linked()
        state.meldungen = state.meldungen or {}
        return state.meldungen
    end

    local function watch(generation)
        if generation ~= announce_watch_generation or not dfhack.isMapLoaded() then return end
        local links = linked()
        -- nothing moves while the game is paused
        for i = df.global.pause_state and 0 or #links, 1, -1 do
            local r = df.report.find(links[i].r)
            local u = df.unit.find(links[i].u)
            if not r or not u or dfhack.units.isDead(u) or not dfhack.units.isActive(u) then
                table.remove(links, i)
            else
                local pos = u.pos
                local x = pos.x
                if x >= 0 then
                    local rpos = r.pos
                    rpos.x, rpos.y, rpos.z = x, pos.y, pos.z
                end
            end
        end
        if #links == 0 or not state.enabled or not setting('announce_follow', DEFAULTS.announce_follow) then return end
        dfhack.timeout(WATCH_FRAMES, 'frames', function() watch(generation) end)
    end

    -- (Re)starts the watch; an older one, also of an earlier run, ends.
    -- Global like announce_watch_generation (the local limit of the main chunk).
    function start_announce_watch()
        announce_watch_generation = announce_watch_generation + 1
        watch(announce_watch_generation)
    end

    -- The game's own birth announcement ("... has given birth to ...",
    -- "... have hatched") points at the place of birth. It is linked to the
    -- first young found there, so a click on it jumps to the young too (no
    -- extra announcement). Matched by type, time (last two days) and place.
    function link_game_birth(u)
        if not setting('announce_follow', DEFAULTS.announce_follow) or u.pos.x < 0 then return end
        local links = linked()
        local taken = {}
        for _, l in ipairs(links) do taken[l.r] = true end
        local rs = df.global.world.status.reports
        local year, tick = df.global.cur_year, df.global.cur_year_tick
        for i = #rs - 1, math.max(0, #rs - 60), -1 do
            local r = rs[i]
            if r.type == df.announcement_type.BIRTH_ANIMAL and not taken[r.id]
                and r.year == year and r.time <= tick and tick - r.time <= 2400
                and r.pos.z == u.pos.z and math.abs(r.pos.x - u.pos.x) <= 3 and math.abs(r.pos.y - u.pos.y) <= 3 then
                table.insert(links, {r = r.id, u = u.id})
                if #links > MAX_LINKED then table.remove(links, 1) end
                request_persist()
                start_announce_watch()
                return true
            end
        end
    end

    -- Shows an announcement about an animal; linked to it if the setting is on
    local function announce(text, unit_id)
        local u = unit_id and df.unit.find(unit_id)
        if u and u.pos.x >= 0 and setting('announce_follow', DEFAULTS.announce_follow) then
            local flags = df.announcement_flags:new()
            flags.D_DISPLAY = true
            flags.ALERT = true
            local ok, index = pcall(dfhack.gui.makeAnnouncement, df.announcement_type.REACHED_PEAK,
                flags, u.pos, text, COLOR_YELLOW, true)
            flags:delete()
            if ok and index and index >= 0 then
                local r = df.global.world.status.reports[index]
                r.zoom_type = df.report_zoom_type.Generic
                local links = linked()
                table.insert(links, {r = r.id, u = unit_id})
                if #links > MAX_LINKED then table.remove(links, 1) end
                request_persist()
                start_announce_watch()
                return
            end
        end
        dfhack.gui.showAnnouncement(text, COLOR_YELLOW)
    end

    -- Shows the collected announcements; identical ones become "... (x3)"
    function flush_announcements()
        if #pending_announcements == 0 then return end
        local count, order, unit = {}, {}, {}
        for _, a in ipairs(pending_announcements) do
            if not count[a.text] then
                table.insert(order, a.text)
                unit[a.text] = a.unit
            end
            count[a.text] = (count[a.text] or 0) + 1
        end
        for _, t in ipairs(order) do
            announce(count[t] > 1 and T('announce_repeat', t, count[t]) or t, unit[t]) -- EN: "%s (x%d)"
        end
        pending_announcements = {}
    end
end

-- Grazers going hungry (the game only says it once they starve, in the
-- DFHack panel). A grazer on a pasture with too little grass, like a pair
-- in a two-tile breeding box, starves within a few weeks while nobody
-- watches (2026-12: the user's draltha pair). Once a day: one announcement
-- per pasture when an animal gets hungry, another when it starves; with
-- 'pause' the game pauses at the second one.
HUNGER_WARN, HUNGER_STARVE, HUNGER_CALM = 50000, 75000, 40000

-- "G1 A1 (draltha)", or the species alone without a nickname
function short_animal_name(u)
    local cr = df.creature_raw.find(u.race)
    local species = cr and cr.name[0] or '?'
    local nick = u.name.nickname
    return nick ~= '' and nick .. ' (' .. species .. ')' or species
end

-- Is an animal away from its pasture? Returns the level difference
-- (0 = beside it on the same level), nil when it stands on the pasture.
function off_pasture(u, zone)
    if not zone or u.pos.x < 0 then return nil end
    if u.pos.z == zone.z and dfhack.buildings.containsTile(zone, u.pos.x, u.pos.y) then return nil end
    return u.pos.z - zone.z
end
function hunger_alarm_daily()
    local mode = setting('hunger_alarm', DEFAULTS.hunger_alarm)
    if mode == 'off' then return false end
    state.hunger_warned = state.hunger_warned or {}
    local warned, changed = state.hunger_warned, false
    local groups, order = {}, {}
    local seen = {}
    for _, u in ipairs(df.global.world.units.active) do
        if dfhack.units.isFortControlled(u) and dfhack.units.isAnimal(u) and not dfhack.units.isCitizen(u)
            and dfhack.units.isActive(u) and not dfhack.units.isDead(u) and is_grazer(u) then
            local k = key(u.id)
            seen[k] = true
            local hunger = u.counters2.hunger_timer
            local level = hunger >= HUNGER_STARVE and 2 or hunger >= HUNGER_WARN and 1 or 0
            if level == 0 and warned[k] and hunger < HUNGER_CALM then
                warned[k] = nil
                changed = true
            elseif level > (warned[k] or 0) then
                warned[k] = level
                changed = true
                local zone = pasture_of(u)
                local away = zone and off_pasture(u, df.building.find(zone))
                local g = away and ('away' .. u.id) or zone or -1   -- a stuck animal gets its own line
                if not groups[g] then groups[g] = {zone = zone, units = {}, level = 0, away = away} table.insert(order, g) end
                table.insert(groups[g].units, u)
                groups[g].level = math.max(groups[g].level, level)
            end
        end
    end
    for k in pairs(warned) do
        if not seen[k] then warned[k] = nil changed = true end
    end
    for _, g in ipairs(order) do
        local grp = groups[g]
        local names = {}
        for i, u in ipairs(grp.units) do
            if i > 3 then break end
            table.insert(names, short_animal_name(u))
        end
        local who = table.concat(names, ', ')
        if #grp.units > 3 then who = T('reasons_more', who) end -- EN: "%s and more"
        local zone = grp.zone and df.building.find(grp.zone)
        local text
        if grp.away then
            -- grass enough, but it cannot get there (up a tree, walled in ...)
            local dz = grp.away
            local how = dz > 0 and T('hunger_levels_up', dz) or dz < 0 and T('hunger_levels_down', -dz) -- EN: "%d level(s) above it" | "%d level(s) below it"
                or T('hunger_beside') -- EN: "beside it"
            text = T(grp.level == 2 and 'hunger_stuck_starving' or 'hunger_stuck_hungry', who, pasture_name(zone), how)
        else
            local where = zone and T('hunger_on', pasture_name(zone), pasture_stats(zone).grass) -- EN: "on %s (%d grass tiles)"
                or T('hunger_no_pasture') -- EN: "without a pasture"
            text = T(grp.level == 2 and 'hunger_starving' or 'hunger_hungry', who, where)
        end
        table.insert(pending_announcements, {text = text, unit = grp.units[1].id})
    end
    if #order > 0 then
        pcall(flush_announcements)   -- now, before the game pauses
        -- pause only for starving animals: the last chance, about three weeks
        -- before they die (hungry ones only get the announcement)
        local starving = false
        for _, g in ipairs(order) do if groups[g].level == 2 then starving = true end end
        if starving and mode == 'pause' then df.global.pause_state = true end
    end
    return changed
end

-- A pregnancy ended: process all newborn young of this mother
function on_birth(mother_id, preg)
    local litter
    for _, u in ipairs(df.global.world.units.active) do
        if u.relationship_ids.Mother == mother_id and not state.children[key(u.id)]
            and dfhack.units.getAge(u, true) < 0.1 then
            local position
            if dfhack.units.isFortControlled(u) then
                litter = litter or {letter = next_litter(u.race), n = 0}
                litter.n = litter.n + 1
                position = {letter = litter.letter, n = litter.n}
            end
            process_offspring(u, mother_id, preg.father, preg.method, position, preg.tiefe,
                'b' .. mother_id .. ':' .. tostring(preg.tick))
        end
    end
end

-------------------------------------------------------------------------------
-- 13. Eggs and hatchlings
--
-- A fertile egg stores the genes of both parents. When it hatches the egg
-- vanishes; a hatchling is matched to the egg that disappeared next to it.

scan_eggs, scan_hatchlings = nil
do
    -- Does the species lay eggs? (the flag is only set on the female caste)
    local lays_eggs_cache = {}
    local function lays_eggs(u)
        local r = lays_eggs_cache[u.race]
        if r == nil then
            r = false
            for _, c in ipairs(df.creature_raw.find(u.race).caste) do
                if c.flags.LAYS_EGGS then r = true break end
            end
            lays_eggs_cache[u.race] = r
        end
        return r
    end

    -- Living unit of this species and sex with exactly these genes
    local function find_by_genes(race, genes, male)
        if not genes then return nil end
        for _, u in ipairs(df.global.world.units.active) do
            if u.race == race and not dfhack.units.isDead(u)
                and (male and dfhack.units.isMale(u) or (not male and dfhack.units.isFemale(u)))
                and genes_equal(genes, u.appearance.genes) then
                return u
            end
        end
    end

    local function unit_of_histfig(hf_id)
        if hf_id == -1 then return nil end
        local hf = df.historical_figure.find(hf_id)
        return hf and df.unit.find(hf.unit_id) or nil
    end

    -- True if the mother of a clutch is dead or no longer on the map
    function clutch_orphaned(egg, rec)
        local id = egg.hatchling_mother_id
        if id == -1 then id = rec.mother or -1 end
        if id == -1 then return false end   -- unknown mother: cannot tell
        local u = df.unit.find(id)
        return not u or dfhack.units.isDead(u) or not dfhack.units.isActive(u)
    end

    -- Records new fertile eggs, follows them when moved and notices hatching.
    -- Returns true if the state changed.
    function scan_eggs()
        local changed = false
        local seen = {}
        for _, egg in ipairs(df.global.world.items.other[df.items_other_id.EGG]) do
            if egg.egg_flags.fertile then
                local k = key(egg.id)
                seen[k] = true
                local rec = state.eggs[k]
                local x, y, z = dfhack.items.getPosition(egg)
                if not rec then
                    local mother = find_by_genes(egg.race, egg.mothers_genes, false) or unit_of_histfig(egg.mother_hf)
                    local father = find_by_genes(egg.race, egg.fathers_genes, true) or unit_of_histfig(egg.father_hf)
                    if not mother or is_tracked(mother) then
                        if mother then heritable_values(mother) end
                        if father then heritable_values(father) end
                        if mother then pcall(keep_character, mother) pcall(keep_coat, mother) end
                        if father then pcall(keep_character, father) pcall(keep_coat, father) end
                        local preg = mother and state.pregnancies[key(mother.id)]
                        pcall(size_clutch, egg, mother)   -- clutch size from the mother's genes
                        state.eggs[k] = {mother = mother and mother.id or -1, father = father and father.id or -1,
                            method = (mother or father) and 'gene' or 'unbekannt', race = egg.race,
                            x = x, y = y, z = z, n = egg.stack_size,
                            tiefe = preg and preg.tiefe}   -- layer at fertilization
                        -- only once, when the clutch is first seen: a player who
                        -- allows it again decides for himself
                        if eggs_protected() then egg.flags.forbid = true end
                        changed = true
                    end
                elseif x then
                    -- a clutch whose mother is gone (dead, gone wild and left
                    -- the map ...) is never brooded again: the protection
                    -- ends, so the eggs can go to the kitchen
                    if egg.flags.forbid and not rec.freed and clutch_orphaned(egg, rec) then
                        rec.freed = true
                        egg.flags.forbid = false
                        local cr = df.creature_raw.find(egg.race)
                        table.insert(pending_announcements, {text = T('announce_clutch_freed', -- EN: "A clutch of %d %s eggs has lost its mother. T..."
                            egg.stack_size, cr and cr.name[0] or '?')})
                        changed = true
                    end
                    if rec.x ~= x or rec.y ~= y or rec.z ~= z then
                        rec.x, rec.y, rec.z = x, y, z
                        changed = true
                    end
                    if egg.stack_size > rec.n then
                        -- the clutch got larger after it was first seen
                        rec.n = egg.stack_size
                        changed = true
                    elseif egg.stack_size < rec.n then
                        -- part of the clutch hatched (or was taken)
                        rec.offen = (rec.offen or 0) + (rec.n - egg.stack_size)
                        rec.offen_tick = now()
                        rec.n = egg.stack_size
                        changed = true
                    end
                end
            end
        end
        -- vanished eggs: keep them for a while so hatchlings can still be matched
        for k, rec in pairs(state.eggs) do
            if not seen[k] and not rec.gone then
                rec.gone = now()
                rec.offen = (rec.offen or 0) + rec.n
                rec.n = 0
                changed = true
            end
            local since = rec.gone or rec.offen_tick
            if since and now() - since > EGG_GRACE_TICKS then
                if rec.gone then state.eggs[k] = nil else rec.offen, rec.offen_tick = nil, nil end
                changed = true
            end
        end
        return changed
    end

    -- Matches new hatchlings to the closest egg of their species that just hatched
    function scan_hatchlings()
        local changed = false
        -- a hatchling is only ever matched to a recorded clutch with eggs
        -- that hatched and are not matched yet; without one, the walk over
        -- all units (a millisecond per scan in a large fortress) finds nothing
        local open = false
        for _, rec in pairs(state.eggs) do
            if (rec.offen or 0) > 0 then open = true break end
        end
        if not open then return false end
        for _, u in ipairs(df.global.world.units.active) do
            if not state.children[key(u.id)] and dfhack.units.getAge(u, true) < 0.05
                and lays_eggs(u) and is_tracked(u) and not dfhack.units.isDead(u) then
                local best, best_distance
                for k, rec in pairs(state.eggs) do
                    if rec.race == u.race and (rec.offen or 0) > 0 and rec.z == u.pos.z then
                        local d = math.max(math.abs(rec.x - u.pos.x), math.abs(rec.y - u.pos.y))
                        if d <= EGG_RANGE and (not best_distance or d < best_distance) then
                            best, best_distance = k, d
                        end
                    end
                end
                if best then
                    local rec = state.eggs[best]
                    rec.offen = rec.offen - 1
                    local position
                    if dfhack.units.isFortControlled(u) then
                        rec.wurf_b = rec.wurf_b or next_litter(u.race)   -- one clutch = one litter
                        rec.wurf_n = (rec.wurf_n or 0) + 1
                        position = {letter = rec.wurf_b, n = rec.wurf_n}
                    end
                    process_offspring(u, rec.mother, rec.father, rec.method, position, rec.tiefe, 'e' .. best)
                    if rec.gone and rec.offen <= 0 then state.eggs[best] = nil end
                    changed = true
                end
            end
        end
        return changed
    end
end
