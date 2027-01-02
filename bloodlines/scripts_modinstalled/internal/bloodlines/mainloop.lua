-- Bloodlines: the main loop, map load and the console output (sections 14-15)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 14. Main loop, keybindings, map load

-- The daily update, in parts that run in separate scans, so that no single
-- frame carries all of it. Each part saves what it changed. The next part is
-- saved as well (state.day_step): a game saved and loaded in between goes on
-- with it, and none runs twice. {function, what failed (for the console)}
DAILY_STEPS = {
    {{'metabolism_all', 'metabolism'}},
    {{'hold_wild_while_brooding', 'holding training'}, {'grass_daily', 'grass measurement'}, {'hunger_alarm_daily', 'hunger alarm'},
        {'childhood_daily', 'childhood'}},
    {{'wool_all', 'wool'}, {'coat_daily', 'coats'}, {'cap_warnings', 'cap warning'}, {'auto_sort_daily', 'sorting young'},
        {'name_arrivals', 'naming new animals'}},
}
function run_daily_step()
    for _, part in ipairs(DAILY_STEPS[state.day_step] or {}) do
        local ok, err = pcall(_ENV[part[1]])
        if not ok then dfhack.printerr(('bloodlines: %s failed: %s'):format(part[2], tostring(err))) end
    end
    state.day_step = state.day_step < #DAILY_STEPS and state.day_step + 1 or nil
end

-- One look at a recorded pregnancy that is still running; true if the state
-- changed. full: also compare the genes with the recorded father's.
function watch_pregnancy(u, preg, full)
    local changed = false
    -- a birth due soon gets its litter size from the mother's genes
    if u.pregnancy_timer <= 2 * POLL_TICKS and fertility_on() then
        local ok_b, err_b = pcall(prepare_birth, u)
        if not ok_b then dfhack.printerr('bloodlines: litter size failed: ' .. tostring(err_b)) end
    end
    local ok_r, undone = pcall(undo_remating, u, preg)
    if not ok_r then dfhack.printerr('bloodlines: remating fix failed: ' .. tostring(undone))
    elseif undone then changed = true end
    if full and by_genes(preg.method) then
        -- the game overwrites the genes if the mother is covered again:
        -- if they no longer belong to the recorded father, search again
        local father = df.unit.find(preg.father)
        if father and not genes_equal(u.pregnancy_genes, father.appearance.genes) then
            on_new_pregnancy(u)
            changed = true
        end
    end
    return changed
end

-- Runs every POLL_TICKS. Most scans only look at the recorded pregnancies
-- and the eggs, where a birth or a hatching must be seen quickly. The walk
-- over all units (new pregnancies, origin of animals) is a full scan, every
-- FULL_SCAN_TICKS: a pregnancy lasts half a year, and its father is found by
-- his genes, so it does not matter that it is noticed a little later.
local function scan()
    local changed = false
    -- a newer script version loaded into a running game may need new fields
    if (tonumber(state.format) or 0) < SAVE_FORMAT then migrate_state(state) end
    fill_missing_fields(state)
    if histfigs_on() and not state.hf_nachgeholt then
        local ok, err = pcall(backfill_histfigs)
        if not ok then dfhack.printerr('bloodlines: histfig backfill failed: ' .. tostring(err)) end
        state.hf_nachgeholt = true
        changed = true
    end
    pcall(restore_old_birth_slots)
    local t_scan = now()
    local full = not (t_scan >= last_full_scan and t_scan - last_full_scan < FULL_SCAN_TICKS)
    local ended = {}   -- [mother_id] = pregnancy that ended: birth (or the mother died or left)
    if full then
        last_full_scan = t_scan
        local pregnant = {}
        for _, u in ipairs(df.global.world.units.active) do
            if is_tracked(u) and not dfhack.units.isDead(u) then
                local ok_o, seen_changed = pcall(watch_origin, u)
                if ok_o and seen_changed then changed = true end
                local ok_c, given = pcall(character_seen, u)
                if ok_c and given then changed = true end
                local ok_h, written = pcall(coat_seen, u)
                if ok_h and written then changed = true end
                if u.pregnancy_timer > 0 and u.pregnancy_genes then
                    local k = key(u.id)
                    pregnant[k] = true
                    local preg = state.pregnancies[k]
                    if preg then
                        if watch_pregnancy(u, preg, true) then changed = true end
                    else
                        on_new_pregnancy(u)
                        changed = true
                    end
                end
            end
        end
        for id, preg in pairs(state.pregnancies) do
            if not pregnant[id] then ended[id] = preg end
        end
    else
        for id, preg in pairs(state.pregnancies) do
            local u = df.unit.find(tonumber(id))
            if u and u.pregnancy_timer > 0 and u.pregnancy_genes and not dfhack.units.isDead(u) then
                if watch_pregnancy(u, preg, false) then changed = true end
            else
                ended[id] = preg
            end
        end
    end
    for id, preg in pairs(ended) do
        on_birth(tonumber(id), preg)
        state.pregnancies[id] = nil
        changed = true
    end
    local day = t_scan // TICKS_PER_DAY_SCAN
    if day ~= last_prune_day then
        last_prune_day = day
        if prune_seen() then changed = true end
    end
    -- the daily update once per game day (the day is saved, so loading a
    -- save does not run an extra day)
    if state.meta_tag ~= day then
        state.meta_tag, state.day_step = day, 1
        changed = true
    end
    if not full then   -- the walks over all units take turns
        if state.day_step then
            run_daily_step()
            changed = true
        end
        local ok_m, mated = pcall(mod_matings)
        if not ok_m then dfhack.printerr('bloodlines: mating above the cap failed: ' .. tostring(mated))
        elseif mated then changed = true end
    end
    local ok_r, claims_changed = pcall(release_stale_claims)
    if not ok_r then dfhack.printerr('bloodlines: nest box claims failed: ' .. tostring(claims_changed))
    elseif claims_changed then changed = true end
    local ok_w, shorn = pcall(watch_shorn_wool)
    if not ok_w then dfhack.printerr('bloodlines: wool watch failed: ' .. tostring(shorn)) end
    local ok_f, fleeces = pcall(watch_fleeces)
    if not ok_f then dfhack.printerr('bloodlines: fleeces failed: ' .. tostring(fleeces))
    elseif fleeces then changed = true end
    local ok, eggs_changed = pcall(scan_eggs)
    if not ok then dfhack.printerr('bloodlines: egg scan failed: ' .. tostring(eggs_changed))
    elseif eggs_changed then changed = true end
    local ok2, hatchlings_changed = pcall(scan_hatchlings)
    if not ok2 then dfhack.printerr('bloodlines: hatchling scan failed: ' .. tostring(hatchlings_changed))
    elseif hatchlings_changed then changed = true end
    pcall(flush_announcements)
    if changed or persist_wanted then persist() end
end

-- Each start of the loop gets a new generation number; an older loop that is
-- still scheduled sees the new number and ends.
loop_generation = loop_generation or 0
if loop_gen then loop_gen = loop_gen + 1 end   -- stops a loop of version 1.0.x still running

local function loop(generation)
    if generation ~= loop_generation then return end
    if not state.enabled or not dfhack.isMapLoaded() then return end
    local ok, err = pcall(scan)
    if not ok then
        dfhack.printerr('bloodlines: error while scanning, pausing: ' .. tostring(err))
        state.enabled = false
        return
    end
    dfhack.timeout(POLL_TICKS, 'ticks', function() loop(generation) end)
end

function start_loop()
    -- in the arena nothing may change animals by itself (daily fat, wool,
    -- births); the windows work without the loop
    if in_arena() then return end
    if save_blocked then
        dfhack.printerr('bloodlines: the saved data of this fortress is unreadable; not running, so that nothing is lost.')
        return
    end
    loop_generation = loop_generation + 1
    loop(loop_generation)
end

local function set_keybinding(spec, command, on)
    dfhack.run_command_silent('keybinding', 'clear', spec)
    if on then dfhack.run_command_silent('keybinding', 'add', spec, command) end
end

-- Ctrl+Shift+Z on a unit sheet: breeding details window
function set_details_key(on)
    set_keybinding('Ctrl-Shift-Z@dwarfmode/ViewSheets/UNIT', 'bloodlines window', on)
end

-- Ctrl+Shift+B anywhere in fortress mode: settings window
function set_settings_key(on)
    set_keybinding('Ctrl-Shift-B@dwarfmode', 'bloodlines settings', on)
    set_keybinding('Ctrl-Shift-H@dwarfmode', 'bloodlines herdbook', on)   -- herd book, same lifetime
end

-- Loads the saved state of the current fortress
function load_state()
    state = default_state()
    big_changed()
    local saved, problem = read_saved_state()
    save_blocked = (problem == 'unreadable')
    if saved then
        if (tonumber(saved.format) or 0) >= 2 then text_from_save(saved) end
        utils.assign(state, saved)
        if tonumber(state.format) and state.format > SAVE_FORMAT then
            dfhack.printerr(('bloodlines: this fortress was saved by a newer version of Bloodlines (data format %d, ' ..
                'this version knows %d). Unknown data is kept, but please update the mod.'):format(state.format, SAVE_FORMAT))
        end
        migrate_state(state)
    else
        state.enabled = not save_blocked   -- new fortress: the mod runs by itself
    end
    fill_missing_fields(state)
    pcall(backfill_parents)
    loaded_site = df.global.plotinfo.site_id
    data_version = data_version + 1
    set_details_key(details_mode() ~= 'off')
    set_settings_key(true)
end

dfhack.onStateChange[GLOBAL_KEY] = function(sc)
    if sc == SC_MAP_UNLOADED then
        pcall(restore_old_birth_slots, true)   -- never leave a changed litter size behind
        -- creature pictures get new texpos values when the next world loads
        -- (other mods, other graphics); the mod's own tiles are reserved and stay
        species_texpos_cache = {}
        row_tiles_cache = nil
        forget_name_lists()
        forget_character()
        forget_childhood()
        forget_coats()
        forget_bonus()
        wool_layers = {}
        lab_forget()   -- the next arena counts its animals from 0 again
        race_forget()
        state.enabled = false
        loaded_site = nil
        set_details_key(false)
        set_settings_key(false)
        return
    end
    if sc == SC_PAUSED then
        -- safety net: at the first pause of a game day the whole saved text is
        -- rebuilt, in case a change to the big tables was not marked (see
        -- big_changed); players pause all the time, so not at every pause
        if state.enabled and loaded_site and not save_blocked then
            local day = now() // TICKS_PER_DAY_SCAN
            if day ~= last_full_save then
                last_full_save = day
                big_changed()
            end
            persist()
        end
        return
    end
    if sc ~= SC_MAP_LOADED or df.global.gamemode ~= df.game_mode.DWARF then return end
    load_state()
    if in_arena() then return end
    start_loop()
    pcall(start_announce_watch)
    -- once per fortress: tell the player where the settings are
    if state.enabled and not state.hinweis then
        state.hinweis = true
        persist()
        dfhack.gui.showAnnouncement(T('announce_active'), COLOR_LIGHTGREEN) -- EN: "Bloodlines (animal breeding) is active. Ctrl+..."
    end
end

-------------------------------------------------------------------------------
-- 15. Console output (bloodlines info / list)

local function parent_label(id, saved_name)
    if not id or id == -1 then return TC('unknown') end -- EN: "unknown"
    local u = df.unit.find(id)
    if u then return unit_label(u) end
    return to_console(('%s (#%d)'):format(saved_name or '?', id))
end

function show_info()
    local u = dfhack.gui.getSelectedUnit(true)
    if not u then qerror(TC('cmd_select_animal')) end -- EN: "Please select an animal first."
    print(unit_label(u))
    local c = state.children[key(u.id)]
    if c then
        print(TC('info_mother', parent_label(c.mother, c.mname))) -- EN: "Mother: %s"
        print(TC('info_father', parent_label(c.father, c.fname), method_text(c.method))) -- EN: "Father: %s  [%s]"
    else
        print(TC('info_no_parents')) -- EN: "No parentage recorded (born before tracking o..."
    end
    local p = state.pregnancies[key(u.id)]
    if p then
        print(TC('info_pregnant', parent_label(p.father), method_text(p.method))) -- EN: "Pregnant by: %s  [%s]"
    end
    local e = state.erb[key(u.id)]
    local g = state.gen[key(u.id)]
    print(TC('info_mode', inheritance_mode())) -- EN: "Inheritance mode: %s"
    print(e and TC('info_header') or TC('info_no_values')) -- EN: "Attribute              Genetic  current  gene..." | "No genetic values recorded yet. Current values:"
    local function row(kind, a, obj)
        local r = att_range(u.race, u.caste, kind, a)
        local value = e and e[kind][a]
        local genes = g and g[kind] and g[kind][a]
        local genes_text = '-'
        if genes then
            local strong = 0
            for i = 1, #genes do if is_strong(genes:sub(i, i)) then strong = strong + 1 end end
            genes_text = ('%d/%d'):format(strong, #genes)
        end
        print(('  %-22s %7s  %7d  %6s  (%d/%d/%d)'):format(attr_name(a, true),
            value and tostring(value) or '-', obj.value, genes_text, r[0], r[3], r[6]))
    end
    for _, a in ipairs(PHYSICAL) do row('p', a, u.body.physical_attrs[a]) end
    local soul = soul_of(u)
    if soul then
        for _, a in ipairs(MENTAL) do row('m', a, soul.mental_attrs[a]) end
    end
end

function show_list()
    local n = 0
    for mother_id, p in pairs(state.pregnancies) do
        n = n + 1
        print(('%s  <-  %s  [%s]'):format(unit_label(df.unit.find(tonumber(mother_id))),
            parent_label(p.father), method_text(p.method)))
    end
    if n == 0 then print(TC('list_none')) end -- EN: "No tracked pregnancies."
end
