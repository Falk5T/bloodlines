-- bloodlines.lua - Bloodlines: Animal Breeding & Genetics (DFHack)
-- Records the father of every pregnancy and passes attributes on through gene pairs.
--@module = true
--@enable = true
--[====[
bloodlines
==========
Bloodlines - Animal Breeding & Genetics

Records the father of every pregnancy (also for egg layers) and passes all 19
attributes on to the young through gene pairs, so animals can be bred
selectively. Runs automatically in every fortress; everything can be set in
the settings window (Ctrl+Shift+B in fortress mode).

Commands (all optional, the settings window covers everything):
  bloodlines            show status
  bloodlines settings   settings window (also Ctrl+Shift+B)
  bloodlines window     breeding details of the selected animal (also Ctrl+Shift+Z)
  bloodlines info       parents and values of the selected animal in the console
  bloodlines list       tracked pregnancies with their detected father
  bloodlines mode mendel|blend
                        mendel (default): 5 gene pairs per attribute, variety is kept;
                        blend: young get the parents' average plus small mutations
  bloodlines defects on|off
                        rare recessive defect genes, two in a pair = -35 % (default: on)
  bloodlines primegenes on|off
                        very rare recessive prime genes: carriers +2 %, two in a pair
                        +35 %, may exceed the species maximum (default: on)
  bloodlines inbreeding off|mild|strong
                        extra penalty on the fitness attributes by the pedigree
                        inbreeding coefficient (default: off)
  bloodlines nicknames all|programme|off|apply|prune|remove
                        nicknames like "G3 B4" (generation 3, litter B, 4th young)
                        for all young or only species in the breeding programme
                        (default: programme; marked in the herd book); apply =
                        name young born earlier, prune = remove the mod's
                        nicknames of species outside the programme, remove =
                        remove all nicknames the mod gave (DFHack's autobutcher
                        never butchers named animals)
  bloodlines details off|skill|always
                        breeding details window; skill (default): exact values with a
                        Proficient animal trainer or caretaker, genes from Expert on
  bloodlines mental on|off
                        mental attributes in the breeding details window (default: off)
  bloodlines relations on|off
                        show parents and young on the game's Relations tab (default: on)
  bloodlines eggs on|off
                        forbid newly laid fertile eggs, so dwarves leave them in
                        the nest box (default: on)
  bloodlines language [code]
                        language of the mod's texts (default: en); without a code,
                        lists the available translations
  bloodlines race       object testing arena only: opens the race window
  bloodlines uninstall  before removing the mod: takes the fat modifiers off the
                        attributes, gives hairless animals their hair back and
                        switches metabolism, wool and the mod off for this fortress
  enable bloodlines / disable bloodlines
                        switch the mod on or off for the current fortress
]====]

--[[
Developer notes
---------------
ARCHITECTURE.md in the repository explains the design, the saved data format
and how the pieces fit together.

Parts, in the order they run (all in internal/bloodlines/):
  core.lua       1. Tunable constants
                 2. Text and translations   (all visible text: strings_*.lua)
                 3. Saved state             (load, save, migrate old data)
                 4. Fortress settings
                 5. Attributes and species ranges
  genetics.lua   6. Blend inheritance
                 7. Mendel inheritance      (genes, crossing, defect and prime genes)
                 7b-7g. Size, fresh blood and depth, metabolism, wool,
                    fertility, population cap
  character.lua  7h. Character           (personality: nature of the species, inheritance)
  childhood.lua  7i. Childhood           (what the young learn, foster mothers)
  coat.lua       7j. Coat                (hair, feathers, scales, wool of other animals)
  brave.lua      7k. Brave sexes         (braver males or females, mothers defend their young)
  records.lua    8. Father detection
                 9. Hidden colour carriers
                10. Historical figures      (family links in the Relations tab)
                11. Pedigree                (generations, litters, names, inbreeding)
                12. Offspring and birth announcements
                13. Eggs and hatchlings
  mainloop.lua  14. Main loop, keybindings, map load
                15. Console output          (bloodlines info / list)
  overlays.lua  16. UI helpers
                17. Overlays on the unit sheet
  details.lua   18. Breeding details window (Ctrl+Shift+Z)
  herdbook.lua  18b. Herd book              (Ctrl+Shift+H), pastures
                18c. Pair planner
  pedigree.lua  18d. Pedigree window
  settings.lua  19. Settings window         (Ctrl+Shift+B)
This file:      20. Command line

Conventions:
  * Code, comments and identifiers are English.
  * Text a player reads goes through T() (game screen) or TC() (console) and
    lives in the strings files. Technical error messages for bug reports stay
    in English in the code.
  * The field names of the saved state never change (see section 3), so older
    and newer versions of the mod can read each other's data.
  * tools/check_globals.py finds misspelt names; it runs with the tests.
]]

gui = require('gui')
json = require('json')
overlay = require('plugins.overlay')
utils = require('utils')
widgets = require('gui.widgets')

GLOBAL_KEY = 'bloodlines'   -- key of the saved data in each fortress
VERSION = '1.5.1'

-- The parts share this script's environment: what one defines as a global,
-- all others see (a Lua file can only have 200 local variables at its top
-- level, and the mod outgrew that). DFHack runs this file again for every
-- command, so the compiled parts are kept and only read again when a file
-- changed.
PARTS = {'core', 'genetics', 'character', 'childhood', 'coat', 'brave', 'records', 'mainloop', 'overlays', 'details', 'herdbook', 'pedigree', 'settings', 'lab', 'race'}
part_code = part_code or {}   -- [name] = {path, mtime, run = the compiled part}
-- (findScript looks through every script folder, so it is asked only once)
local parts_dir = (dfhack.findScript('internal/bloodlines/core') or ''):match('^(.*[/\\])')
for _, name in ipairs(PARTS) do
    local path = (parts_dir or '') .. name .. '.lua'
    if not parts_dir or not dfhack.filesystem.isfile(path) then
        error('bloodlines: internal/bloodlines/' .. name .. '.lua is missing; please reinstall the mod')
    end
    local mtime = dfhack.filesystem.mtime(path)
    local code = part_code[name]
    if not code or code.path ~= path or code.mtime ~= mtime then
        local run, err = loadfile(path, 't', _ENV)
        if not run then error(err) end
        code = {path = path, mtime = mtime, run = run}
        part_code[name] = code
    end
    code.run()
end

-------------------------------------------------------------------------------
-- 20. Command line

if dfhack_flags.module then return end

-- Pictures (portraits, creature icons) are drawn in a layer above all text,
-- so one window's picture would show through a window above it. (The unit
-- sheet's own portrait is drawn after all DFHack windows; the windows open
-- below the sheet's tabs for that, see window_frame.) A
-- picture is drawn whole from its anchor cell; the other cells it covers only
-- say where their anchor is (flag 4 + dx * 64 + dy * 4096). Each window
-- removes every picture that reaches into its area, anchor included, before
-- its own content (which may draw its own pictures) is drawn: the window stays
-- on top. The game draws them again in the next frame once nothing covers them.
function clear_anchored(rect)
    local gps = df.global.gps
    if not rect or not gps.screentexpos_anchored then return end
    local dimx, dimy = gps.dimx, gps.dimy
    -- read once: this runs for every cell of every open window, every frame
    local anchored, flag = gps.screentexpos_anchored, gps.screentexpos_flag
    local anchors
    for x = math.max(0, rect.x1), math.min(dimx - 1, rect.x2) do
        local base = x * dimy
        for y = math.max(0, rect.y1), math.min(dimy - 1, rect.y2) do
            local i = base + y
            if anchored[i] ~= 0 then
                local f = flag[i]
                if f & 4 ~= 0 then
                    local ax, ay = x - (f // 64) % 64, y - (f // 4096) % 64
                    if ax >= 0 and ay >= 0 then
                        anchors = anchors or {}
                        anchors[ax * dimy + ay] = true
                    end
                end
                anchored[i] = 0
                flag[i] = 0
            end
        end
    end
    for i in pairs(anchors or {}) do
        if i < dimx * dimy then
            anchored[i] = 0
            flag[i] = 0
        end
    end
end

for _, cls in ipairs({FavouriteWindow, DetailsWindow, HerdBookWindow, PairListWindow, PedigreeWindow,
        SettingsWindow, LanguageWindow, DetailsHelpWindow, HerdBookHelpWindow, PastureChoiceWindow,
        AskChoiceWindow, OkInputBox}) do
    function cls:onRenderFrame(dc, rect)
        cls.super.onRenderFrame(self, dc, rect)
        if dfhack.screen.inGraphicsMode() then pcall(clear_anchored, rect) end
    end
end

local args = {...}
if dfhack_flags.enable then
    args = {dfhack_flags.enable_state and 'enable' or 'disable'}
end
local cmd = args[1]

-- The language applies to all fortresses and also works without one
if cmd == 'language' then
    local code = args[2]
    local codes = table.concat(available_languages(), ', ')
    if not code then
        print(TC('language_state', active_language, codes)) -- EN: "bloodlines: language is %s. Available: %s"
    elseif set_language(code, true) then
        data_version = data_version + 1   -- overlays redraw in the new language
        print(TC('language_set', code)) -- EN: "bloodlines: language set to %s."
    else
        qerror(TC('language_unknown', code, codes)) -- EN: "No translation "%s" found. Available: %s"
    end
    return
end

if df.global.gamemode ~= df.game_mode.DWARF or not dfhack.isMapLoaded() then
    -- autostart in adventure mode or the main menu: ignore silently
    if cmd == 'enable' or cmd == 'disable' then return end
    qerror(TC('cmd_need_fort')) -- EN: "bloodlines needs a loaded fortress."
end

-- On the first command after loading, read the saved state first, so that it
-- is not overwritten by an empty one
if loaded_site ~= df.global.plotinfo.site_id then
    load_state()
end

-- Handles "bloodlines <cmd> on|off" for a true/false setting
local function on_off_command(field, current, name)
    local value = args[2]
    if value == 'on' or value == 'off' then
        state[field] = (value == 'on')
        persist()
        print(TC('genes_set', name, value)) -- EN: "bloodlines: %s %s."
        if value == 'on' and inheritance_mode() ~= 'mendel' then print(TC('genes_mendel_only')) end -- EN: "Note: this only works with "bloodlines mode m..."
    elseif value == nil then
        print(TC('genes_state', name, on_off(current))) -- EN: "bloodlines: %s are %s."
    else
        qerror(TC('genes_usage', cmd)) -- EN: "Usage: bloodlines %s [on|off]"
    end
end

if cmd == 'enable' then
    local was_enabled = state.enabled
    state.enabled = true
    persist()
    start_loop()   -- an older loop ends by itself (loop_generation)
    pcall(start_announce_watch)
    if dfhack.isMapLoaded() then set_settings_key(true) end   -- keys of a newer version
    if not was_enabled then print(TC('cmd_enabled')) end -- EN: "bloodlines enabled."
elseif cmd == 'disable' then
    state.enabled = false
    persist()
    print(TC('cmd_disabled')) -- EN: "bloodlines disabled."
elseif cmd == 'info' then
    show_info()
elseif cmd == 'list' then
    show_list()
elseif cmd == 'herdbook' then
    open_herdbook()
elseif cmd == 'settings' then
    open_settings()
elseif cmd == 'window' then
    if details_mode() == 'off' then qerror(TC('window_disabled')) end -- EN: "The breeding details window is disabled for t..."
    local u = dfhack.gui.getSelectedUnit(true)
    if not u then qerror(TC('cmd_select_animal')) end -- EN: "Please select an animal first."
    open_details(u)
elseif cmd == 'details' then
    local value = args[2]
    if value == 'on' then value = 'always' end
    if value == 'off' or value == 'skill' or value == 'always' then
        state.details = value
        persist()
        set_details_key(value ~= 'off')
        print(TC('details_set', value)) -- EN: "bloodlines: breeding details window set to %s."
    elseif value == nil then
        print(TC('details_state', details_mode(), keeper_text(true))) -- EN: "bloodlines: breeding details window is %s. %s."
    else
        qerror(TC('details_usage')) -- EN: "Usage: bloodlines details [off|skill|always]"
    end
elseif cmd == 'mode' then
    local value = args[2]
    if value == 'mendel' or value == 'blend' then
        state.mode = value
        persist()
        print(TC('mode_set', value)) -- EN: "bloodlines: inheritance mode set to %s."
    elseif value == nil then
        print(TC('mode_state', inheritance_mode())) -- EN: "bloodlines: inheritance mode is %s."
    else
        qerror(TC('mode_usage')) -- EN: "Usage: bloodlines mode [mendel|blend]"
    end
elseif cmd == 'inbreeding' then
    local value = args[2]
    if value == 'off' or value == 'mild' or value == 'strong' then
        state.inzucht = value
        persist()
        print(TC('inbreeding_set', value)) -- EN: "bloodlines: pedigree inbreeding penalty set t..."
    elseif value == nil then
        print(TC('inbreeding_state', inbreeding_mode())) -- EN: "bloodlines: pedigree inbreeding penalty is %s."
    else
        qerror(TC('inbreeding_usage')) -- EN: "Usage: bloodlines inbreeding [off|mild|strong]"
    end
elseif cmd == 'defects' then
    on_off_command('defekte', defects_on(), TC('gene_defects')) -- EN: "defect genes"
elseif cmd == 'primegenes' then
    on_off_command('supergene', prime_on(), TC('gene_prime')) -- EN: "prime genes"
elseif cmd == 'mental' then
    local value = args[2]
    if value == 'on' or value == 'off' then
        state.show_mental = (value == 'on')
        persist()
        print(TC('mental_set', value)) -- EN: "bloodlines: mental attributes in the details..."
    elseif value == nil then
        print(TC('mental_state', on_off(mental_shown()))) -- EN: "bloodlines: mental attributes in the details..."
    else
        qerror(TC('mental_usage')) -- EN: "Usage: bloodlines mental [on|off]"
    end
elseif cmd == 'relations' then
    local value = args[2]
    if value == 'on' or value == 'off' then
        state.relations = (value == 'on')
        persist()
        print(TC('relations_set', value)) -- EN: "bloodlines: Relations tab links %s."
    elseif value == nil then
        print(TC('relations_state', on_off(setting('relations', DEFAULTS.relations)))) -- EN: "bloodlines: Relations tab links are %s."
    else
        qerror(TC('relations_usage')) -- EN: "Usage: bloodlines relations [on|off]"
    end
elseif cmd == 'eggs' then
    local value = args[2]
    if value == 'on' or value == 'off' then
        state.protect_eggs = (value == 'on')
        persist()
        print(TC('eggs_set', value)) -- EN: "bloodlines: protecting fertile eggs %s."
    elseif value == nil then
        print(TC('eggs_state', on_off(setting('protect_eggs', DEFAULTS.protect_eggs)))) -- EN: "bloodlines: protecting fertile eggs is %s."
    else
        qerror(TC('eggs_usage')) -- EN: "Usage: bloodlines eggs [on|off]"
    end
elseif cmd == 'race' then
    if not in_arena() then qerror(TC('race_only_arena')) end -- EN: "Races are only possible in the object testing..."
    open_race()
elseif cmd == 'uninstall' then
    print(TC('uninstall_done', uninstall_effects())) -- EN: "bloodlines: fat modifiers taken back from %d..."
    persist()
    print(TC('uninstall_hint')) -- EN: "Save the game; then the mod can be removed. S..."
elseif cmd == 'nicknames' then
    local value = args[2]
    if value == 'on' or value == 'all' or value == 'off' or value == 'programme' then
        state.nick_mode = value == 'on' and 'all' or value
        persist()
        print(TC('nicknames_set', TC('nick_mode_' .. state.nick_mode))) -- EN: "bloodlines: automatic nicknames: %s."
    elseif value == 'apply' then
        local named, litters = backfill_nicknames()
        persist()
        print(TC('nicknames_applied', litters, named)) -- EN: "bloodlines: %d earlier litter(s) reconstructe..."
    elseif value == 'remove' then
        print(TC('nicknames_removed', remove_nicknames())) -- EN: "bloodlines: %d nickname(s) removed."
    elseif value == 'prune' then
        print(TC('nicknames_removed', remove_nicknames(true))) -- EN: "bloodlines: %d nickname(s) removed."
    elseif value == nil then
        print(TC('nicknames_state', TC('nick_mode_' .. nick_mode()))) -- EN: "bloodlines: automatic nicknames: %s."
    else
        qerror(TC('nicknames_usage')) -- EN: "Usage: bloodlines nicknames [all|programme|of..."
    end
else
    local pregnancies, children = count_records()
    print(TC('cmd_status', VERSION, -- EN: "Bloodlines %s is %s. Inheritance: %s, pedigre..."
        state.enabled and TC('cmd_status_enabled') or TC('cmd_status_disabled'), -- EN: "enabled" | "disabled"
        inheritance_mode(), inbreeding_mode(), on_off(defects_on()), on_off(prime_on())))
    print(TC('cmd_status2', TC('nick_mode_' .. nick_mode()), pregnancies, children)) -- EN: "Nicknames: %s. Tracked pregnancies: %d, recor..."
end
