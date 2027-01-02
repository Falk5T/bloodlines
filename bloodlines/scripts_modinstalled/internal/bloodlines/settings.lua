-- Bloodlines: settings window (section 19)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 19. Settings window (Ctrl+Shift+B)

local function set_setting(field, value)
    state[field] = value
    if field == 'details' then set_details_key(value ~= 'off') end
    if field == 'enabled' and value then start_loop() end
    if (field == 'enabled' or field == 'announce_follow') and value then pcall(start_announce_watch) end
    if field == 'wesen' or field == 'wesen_wild' or field == 'mut_extra' or field == 'mode' then character_known = {} end
    if field == 'fell' or field == 'mode' then
        if coat_on() then coat_kinds, coat_known = {}, {} else pcall(coat_off) end   -- look at all animals again
    end
    persist()
end

local HELP_WIDTH = 72

SettingsWindow = defclass(SettingsWindow, widgets.Window)
SettingsWindow.ATTRS{
    resizable = true,
}

function SettingsWindow:init()
    local on_off_options = {{label = T('on'), value = true, pen = COLOR_LIGHTGREEN}, -- EN: "On"
                            {label = T('off'), value = false, pen = COLOR_LIGHTRED}} -- EN: "Off"
    -- the value a new fortress starts with, marked "(default)" in the options
    local defaults = {enabled = true, mode = DEFAULTS.mode, defekte = DEFAULTS.defects,
        supergene = DEFAULTS.prime, inzucht = DEFAULTS.inbreeding, nick_mode = DEFAULTS.nick_mode,
        show_mental = DEFAULTS.mental, relations = DEFAULTS.relations,
        protect_eggs = DEFAULTS.protect_eggs, details = DEFAULTS.details, hunger_alarm = DEFAULTS.hunger_alarm,
        announce_follow = DEFAULTS.announce_follow, sheet_follow = DEFAULTS.sheet_follow,
        camera_follow = DEFAULTS.camera_follow, catalog = DEFAULTS.catalog,
        groesse = DEFAULTS.size_genes, riesen = DEFAULTS.gigantism, riesen_arten = DEFAULTS.giant_species,
        stoffwechsel = DEFAULTS.metabolism, wolle = DEFAULTS.wool, fruchtbar = DEFAULTS.fertility,
        fell = DEFAULTS.coat, wesen = DEFAULTS.character, wesen_wild = DEFAULTS.character_wild, mut_extra = DEFAULTS.bonus, show_facets = DEFAULTS.all_facets,
        obergrenze = DEFAULTS.pop_cap, name_style = DEFAULTS.name_style, name_fallback = DEFAULTS.name_fallback}
    -- label column as wide as the longest label in the chosen language
    local label_w = 0
    for _, k in ipairs({'set_mod', 'set_mode', 'set_eggs', 'set_hunger', 'set_pop_cap', 'set_defects', 'set_prime', 'set_inbreeding',
            'set_details', 'set_catalog', 'set_nicknames', 'set_mental', 'set_relations', 'set_announce',
            'set_sheet_follow', 'set_camera_follow', 'set_name_style', 'set_name_fallback', 'set_size', 'set_giants', 'set_giant_species', 'set_metabolism', 'set_wool', 'set_fertility',
            'set_coat', 'set_character', 'set_character_wild', 'set_bonus', 'set_facets'}) do
        label_w = math.max(label_w, #T(k) + 1)
    end
    local default_mark = ' ' .. T('set_default') -- EN: "(default)"
    -- after: optional function to run after the setting changed
    local function cycle(hotkey, label_key, options, initial, field, after)
        local marked = {}
        for i, o in ipairs(options) do
            marked[i] = {label = o.label .. (o.value == defaults[field] and default_mark or ''),
                value = o.value, pen = o.pen}
        end
        return widgets.CycleHotkeyLabel{key = hotkey, label = T(label_key), label_width = label_w,
            options = marked, initial_option = initial,
            on_change = function(v)
                set_setting(field, v)
                if after then after() end
            end}
    end
    -- one tab page: settings with their help text below, one blank line between
    -- Pages are laid out again when the window changes width (help texts
    -- wrap to it). entry: a setting with its help below and a blank line;
    -- add: a widget placed by place(row) -> frame, taking `rows` rows
    local function new_page()
        local page = {views = {}, items = {}, row = 0}
        function page.entry(widget, help)
            local label = widgets.Label{frame = {t = 0, l = 4}, text = ''}
            table.insert(page.views, widget)
            table.insert(page.views, label)
            table.insert(page.items, {widget = widget, label = label, help = help})
        end
        function page.add(widget, place, rows)
            table.insert(page.views, widget)
            table.insert(page.items, {widget = widget, place = place, rows = rows or 0})
        end
        function page.layout(width)
            local row = 0
            for _, item in ipairs(page.items) do
                if item.help then
                    item.widget.frame = {t = row, l = 0, h = 1}
                    item.label.frame = {t = row + 1, l = 4}
                    item.label:setText(wrapped(item.help, width, COLOR_GREY))
                    row = row + #wrap_lines(item.help, width) + 2
                else
                    item.widget.frame = item.place(row, width)
                    if item.text then item.widget:setText(item.text(width)) end
                    row = row + item.rows
                end
            end
            page.row = row
        end
        return page
    end

    -- General: the mod itself, inheritance, eggs, statistics and language
    local general = new_page()
    general.entry(cycle('CUSTOM_E', 'set_mod', on_off_options, state.enabled and true or false, 'enabled'),
        T('set_mod_help')) -- EN: "Records the father of every pregnancy and pas..."
    general.entry(cycle('CUSTOM_M', 'set_mode',
            {{label = T('set_mode_mendel'), value = 'mendel', pen = COLOR_YELLOW}, -- EN: "Mendel"
             {label = T('set_mode_blend'), value = 'blend', pen = COLOR_YELLOW}}, -- EN: "Blend"
            inheritance_mode(), 'mode'),
        T('set_mode_help')) -- EN: "Mendel: gene pairs, variety is kept, breeding..."
    general.entry(cycle('CUSTOM_O', 'set_eggs', on_off_options,
            setting('protect_eggs', DEFAULTS.protect_eggs) and true or false, 'protect_eggs'),
        T('set_eggs_help')) -- EN: "Newly laid fertile eggs are forbidden, so dwa..."
    general.entry(cycle('CUSTOM_H', 'set_hunger',
            {{label = T('set_hunger_pause'), value = 'pause', pen = COLOR_LIGHTGREEN}, -- EN: "on, pause when starving"
             {label = T('set_hunger_on'), value = 'on', pen = COLOR_LIGHTGREEN}, -- EN: "on"
             {label = T('off'), value = 'off', pen = COLOR_LIGHTRED}}, -- EN: "Off"
            setting('hunger_alarm', DEFAULTS.hunger_alarm), 'hunger_alarm'),
        T('set_hunger_help')) -- EN: "Grazers going hungry, e.g. in a small breedin..."
    general.entry(cycle('CUSTOM_A', 'set_pop_cap',
            {{label = T('set_pop_cap_off'), value = 50}, {label = '100', value = 100}, {label = '200', value = 200}, -- EN: "off (game: 50)"
             {label = '500', value = 500}, {label = '1000', value = 1000}},
            species_cap(), 'obergrenze'),
        T('set_pop_cap_help')) -- EN: "The game stops breeding a species at 50 anima..."
    -- statistics on the left (room for 4- and 5-digit numbers), language from
    -- a fixed column, so that longer language names have room to the right
    general.add(widgets.Label{view_id = 'stats', frame = {t = 0, l = 0, w = 48, h = 1}, text = ''},
        function(row) return {t = row, l = 0, w = 48, h = 1} end)
    -- language of the mod's texts, right of the statistics: opens a small
    -- window with all languages
    local language_label = T('set_language') -- EN: "Language"
    local _, language_name = load_strings(active_language)
    language_name = to_cp437(language_name or active_language)
    local language_w = 3 + #language_label + 1 + #language_name
    general.add(widgets.Label{frame = {t = 0, l = 50, w = language_w},
        text = {{key = 'CUSTOM_L', key_sep = ': ', text = language_label .. ' ', on_activate = open_language_picker},
                {text = language_name, pen = COLOR_YELLOW}},
        on_click = open_language_picker},
        function(row) return {t = row, l = 50, w = language_w, h = 1} end, 1)

    -- Genes: defect and prime genes, inbreeding penalty
    local genes = new_page()
    genes.entry(cycle('CUSTOM_D', 'set_defects', on_off_options, defects_on() and true or false, 'defekte'),
        T('set_defects_help', math.floor(DEFECT_PENALTY * 100 + 0.5))) -- EN: "Rare hidden genes. Two in a pair lower the at..."
    genes.entry(cycle('CUSTOM_P', 'set_prime', on_off_options, prime_on() and true or false, 'supergene'),
        T('set_prime_help', math.floor(PRIME_CARRIER_BONUS * 100 + 0.5), math.floor(PRIME_BONUS * 100 + 0.5))) -- EN: "Very rare hidden genes. Carriers +%d %%, two..."
    genes.entry(cycle('CUSTOM_I', 'set_inbreeding',
            {{label = T('off'), value = 'off', pen = COLOR_LIGHTGREEN}, -- EN: "Off"
             {label = T('set_inbreeding_mild'), value = 'mild', pen = COLOR_YELLOW}, -- EN: "Mild"
             {label = T('set_inbreeding_strong'), value = 'strong', pen = COLOR_LIGHTRED}}, -- EN: "Strong"
            inbreeding_mode(), 'inzucht'),
        T('set_inbreeding_help')) -- EN: "Extra penalty on top of the genes: lowers Tou..."
    -- who sees the genes: the details window and the colour catalogue
    local details = cycle('CUSTOM_W', 'set_details',
        {{label = T('off'), value = 'off', pen = COLOR_LIGHTRED}, -- EN: "Off"
         {label = T('set_details_skill'), value = 'skill', pen = COLOR_LIGHTGREEN}, -- EN: "Skilled keeper"
         {label = T('set_details_always'), value = 'always', pen = COLOR_YELLOW}}, -- EN: "Always"
        details_mode(), 'details', function() self:update_info() end)
    genes.entry(details, T('set_details_help', skill_name(SKILL_FOR_VALUES), skill_name(SKILL_FOR_GENES))) -- EN: "Exact values of an animal (Ctrl+Shift+Z on it..."
    -- best keeper in the blank line after the help (two lines in case it wraps)
    genes.add(widgets.Label{view_id = 'keeper', frame = {t = 0, l = 4, r = 0, h = 2}, auto_height = false, text = ''},
        function(row) return {t = row - 1, l = 4, r = 0, h = 2} end, 1)
    genes.entry(cycle('CUSTOM_K', 'set_catalog',
            {{label = T('set_details_skill'), value = 'skill', pen = COLOR_LIGHTGREEN}, -- EN: "Skilled keeper"
             {label = T('set_details_always'), value = 'always', pen = COLOR_YELLOW}}, -- EN: "Always"
            setting('catalog', DEFAULTS.catalog) == 'always' and 'always' or 'skill', 'catalog'),
        T('set_catalog_help', skill_name(SKILL_FOR_GENES))) -- EN: "Every colour a species can have and how rare..."

    -- Body: size genes, gigantism and stunting, coat
    local size = new_page()
    size.entry(cycle('CUSTOM_G', 'set_size', on_off_options,
            setting('groesse', DEFAULTS.size_genes) and true or false, 'groesse'),
        T('set_size_help')) -- EN: "Height, length and broadness are inherited th..."
    size.entry(cycle('CUSTOM_H', 'set_giants', on_off_options,
            setting('riesen', DEFAULTS.gigantism) and true or false, 'riesen'),
        T('set_giants_help')) -- EN: "Very rare giant and stunting genes in the siz..."
    size.entry(cycle('CUSTOM_V', 'set_giant_species', on_off_options,
            setting('riesen_arten', DEFAULTS.giant_species) and true or false, 'riesen_arten'),
        T('set_giant_species_help')) -- EN: "Giant creatures (giant grizzly bear and the l..."

    size.entry(cycle('CUSTOM_C', 'set_coat', on_off_options,
            setting('fell', DEFAULTS.coat) and true or false, 'fell'),
        T('set_coat_help')) -- EN: "Curl, length and density of hair and feathers..."

    -- Traits: metabolism, wool, fertility
    local traits = new_page()
    traits.entry(cycle('CUSTOM_F', 'set_metabolism', on_off_options,
            setting('stoffwechsel', DEFAULTS.metabolism) and true or false, 'stoffwechsel'),
        T('set_metabolism_help')) -- EN: "Heritable metabolism (5 gene pairs, Mendel on..."
    traits.entry(cycle('CUSTOM_S', 'set_wool', on_off_options,
            setting('wolle', DEFAULTS.wool) and true or false, 'wolle'),
        T('set_wool_help')) -- EN: "Heritable wool (5 gene pairs, Mendel only) fo..."
    traits.entry(cycle('CUSTOM_Y', 'set_fertility', on_off_options,
            setting('fruchtbar', DEFAULTS.fertility) and true or false, 'fruchtbar'),
        T('set_fertility_help')) -- EN: "Heritable litter and clutch size (5 gene pair..."

    -- Character: inheritance, nature, braver sexes and mothers, all facets
    local character = new_page()
    character.entry(cycle('CUSTOM_C', 'set_character', on_off_options,
            setting('wesen', DEFAULTS.character) and true or false, 'wesen'),
        T('set_character_help')) -- EN: "Courage, nerves, sociability, drive and grit..."
    character.entry(cycle('CUSTOM_W', 'set_character_wild', on_off_options,
            setting('wesen_wild', DEFAULTS.character_wild) and true or false, 'wesen_wild'),
        T('set_character_wild_help')) -- EN: "Hunters are mostly brave, prey mostly timid,..."
    character.entry(cycle('CUSTOM_B', 'set_bonus', on_off_options,
            setting('mut_extra', DEFAULTS.bonus) and true or false, 'mut_extra'),
        T('set_bonus_help')) -- EN: "In some species one sex is braver, such as th..."
    character.entry(cycle('CUSTOM_F', 'set_facets', on_off_options,
            setting('show_facets', DEFAULTS.all_facets) and true or false, 'show_facets'),
        T('set_facets_help')) -- EN: "The Character page also shows the 40 facets w..."

    -- Names: nicknames, name style, the loaded name lists
    local names = new_page()
    names.entry(cycle('CUSTOM_N', 'set_nicknames', {
            {label = T('nick_mode_all'), value = 'all', pen = COLOR_LIGHTGREEN}, -- EN: "all animals"
            {label = T('nick_mode_programme'), value = 'programme', pen = COLOR_LIGHTCYAN}, -- EN: "breeding programme"
            {label = T('nick_mode_off'), value = 'off', pen = COLOR_LIGHTRED}}, -- EN: "none"
            nick_mode(), 'nick_mode'),
        T('set_nicknames_help')) -- EN: "Young of the chosen species get a nickname: a..."
    -- buttons in the blank line after the nickname help; their result goes into
    -- the blank line below, which separates it from the next setting
    names.add(widgets.HotkeyLabel{frame = {t = 0, l = 4, h = 1, w = 3 + #T('set_nicknames_apply')}, key = 'CUSTOM_A', -- EN: "Name earlier young now"
        label = T('set_nicknames_apply'), -- EN: "Name earlier young now"
        on_activate = function() self:apply_nicknames() end},
        function(row) return {t = row - 1, l = 4, h = 1, w = 3 + #T('set_nicknames_apply')} end) -- EN: "Name earlier young now"
    local apply_width = 3 + #T('set_nicknames_apply') -- EN: "Name earlier young now"
    names.add(widgets.HotkeyLabel{frame = {t = 0, l = 4 + apply_width + 3, h = 1, w = 3 + #T('set_nicknames_remove_out')}, key = 'CUSTOM_X', -- EN: "Remove outside the programme"
        label = T('set_nicknames_remove_out'), -- EN: "Remove outside the programme"
        on_activate = function() self:clear_nicknames(true) end},
        function(row) return {t = row - 1, l = 4 + apply_width + 3, h = 1, w = 3 + #T('set_nicknames_remove_out')} end) -- EN: "Remove outside the programme"
    -- X (all of the mod's nicknames) in the line below, the result after it
    local all_width = 3 + #T('set_nicknames_remove') -- EN: "Remove the mod's nicknames"
    names.add(widgets.HotkeyLabel{frame = {t = 0, l = 4, h = 1, w = 3 + #T('set_nicknames_remove')}, key = 'CUSTOM_SHIFT_X', -- EN: "Remove the mod's nicknames"
        label = T('set_nicknames_remove'), -- EN: "Remove the mod's nicknames"
        on_activate = function() self:clear_nicknames(false) end},
        function(row) return {t = row, l = 4, h = 1, w = 3 + #T('set_nicknames_remove')} end, 2) -- EN: "Remove the mod's nicknames"
    names.add(widgets.Label{view_id = 'nickname_result', frame = {t = 0, l = 4 + all_width + 3, r = 0, h = 1},
        auto_height = false, text = ''},
        function(row) return {t = row - 2, l = 4 + all_width + 3, r = 0, h = 1} end)   -- the X line
    names.entry(cycle('CUSTOM_S', 'set_name_style', {
            {label = T('name_style_list'), value = 'list', pen = COLOR_LIGHTGREEN}, -- EN: "name list"
            {label = T('name_style_gen'), value = 'gen', pen = COLOR_YELLOW}}, -- EN: "generation code"
            name_style(), 'name_style', function() self:refresh_name_lists() end),
        T('set_name_style_help')) -- EN: "Name list: a random free name from the name l..."
    names.entry(cycle('CUSTOM_F', 'set_name_fallback', {
            {label = T('name_fallback_all'), value = 'all', pen = COLOR_LIGHTGREEN}, -- EN: "list for all species"
            {label = T('name_fallback_species'), value = 'species', pen = COLOR_YELLOW}}, -- EN: "own names with numbers"
            name_fallback(), 'name_fallback'),
        T('set_name_fallback_help')) -- EN: "When a species has given all names of its own..."
    names.add(widgets.HotkeyLabel{frame = {t = 0, l = 0, h = 1, w = 3 + #T('names_reload')}, key = 'CUSTOM_R', -- EN: "Reload lists"
        label = T('names_reload'), -- EN: "Reload lists"
        on_activate = function() self:refresh_name_lists(true) end},
        function(row) return {t = row, l = 0, h = 1, w = 3 + #T('names_reload')} end) -- EN: "Reload lists"
    names.add(widgets.Label{view_id = 'names_summary', frame = {t = 0, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
        function(row) return {t = row, l = 3 + #T('names_reload') + 2, r = 0, h = 1} end, 2) -- EN: "Reload lists"
    names.add(widgets.WrappedLabel{frame = {t = 0, l = 0, r = 0, h = 3}, auto_height = false,
        text_to_wrap = T('names_heading'), text_pen = COLOR_GREY}, -- EN: "Enter or a click switches a list file on or o..."
        function(row) return {t = row, l = 0, r = 0, h = 3} end, 3)
    names.add(MarkedList{view_id = 'name_lists', frame = {t = 0, l = 0, r = 0, h = NAME_LIST_ROWS},
        on_submit = function(_, choice) self:name_list_submit(choice) end},
        function(row) return {t = row, l = 0, r = 0, h = NAME_LIST_ROWS} end, NAME_LIST_ROWS)
    names.add(widgets.HotkeyLabel{frame = {t = 0, l = 0, h = 1, w = 3 + #T('names_rename')}, key = 'CUSTOM_E', -- EN: "New names for the selected species"
        label = T('names_rename'), -- EN: "New names for the selected species"
        on_activate = function() self:rename_selected_species() end},
        function(row) return {t = row, l = 0, h = 1, w = 3 + #T('names_rename')} end) -- EN: "New names for the selected species"
    names.add(widgets.Label{view_id = 'rename_result', frame = {t = 0, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
        function(row) return {t = row, l = 3 + #T('names_rename') + 2, r = 0, h = 1} end, 1) -- EN: "New names for the selected species"

    -- Display: mental attributes, Relations tab, details window
    local display = new_page()
    display.entry(cycle('CUSTOM_T', 'set_mental', on_off_options, mental_shown() and true or false, 'show_mental'),
        T('set_mental_help')) -- EN: "Willpower, focus etc. in the window and annou..."
    display.entry(cycle('CUSTOM_R', 'set_relations', on_off_options,
            setting('relations', DEFAULTS.relations) and true or false, 'relations'),
        T('set_relations_help')) -- EN: "Parents and young on the game's Relations tab..."
    display.entry(cycle('CUSTOM_J', 'set_announce', on_off_options,
            setting('announce_follow', DEFAULTS.announce_follow) and true or false, 'announce_follow'),
        T('set_announce_help')) -- EN: "A click on a birth announcement jumps to the..."
    display.entry(cycle('CUSTOM_U', 'set_sheet_follow', on_off_options,
            setting('sheet_follow', DEFAULTS.sheet_follow) and true or false, 'sheet_follow'),
        T('set_sheet_follow_help')) -- EN: "The game's unit sheet follows the details win..."
    display.entry(cycle('CUSTOM_C', 'set_camera_follow', on_off_options,
            setting('camera_follow', DEFAULTS.camera_follow) and true or false, 'camera_follow'),
        T('set_camera_follow_help')) -- EN: "The map centres on the animal the details win..."

    -- every page fits the window's old height (34 rows) in English and German
    local pages = {general, genes, size, traits, character, names, display}
    self.setting_pages = pages
    local needed = 0
    for _, pg in ipairs(pages) do
        pg.layout(HELP_WIDTH)
        needed = math.max(needed, pg.row)
    end
    -- tall enough for the longest page: tabs 3, footer 2, frame and insets 4
    -- (measured: a page row at + 8 was still cut off)
    needed = needed + 9
    local _, screen_h = dfhack.screen.getWindowSize()
    if self.frame and self.frame.h and self.frame.h < needed then
        self.frame.h = math.min(needed, screen_h - 2)
    end
    local page_panels = {}
    for i, pg in ipairs(pages) do
        page_panels[i] = widgets.Panel{subviews = pg.views}
    end
    self:addviews{
        widgets.TabBar{frame = {t = 0, l = 0},
            labels = {T('set_tab_general'), T('set_tab_genes'), T('set_tab_size'), T('set_tab_traits'), T('set_tab_character'), T('set_tab_names'), T('set_tab_display')},
            on_select = function(idx) self.subviews.pages:setSelected(idx); self:updateLayout() end,
            get_cur_page = function() return self.subviews.pages:getSelected() end},
        widgets.Pages{view_id = 'pages', frame = {t = 3, l = 0, r = 0, b = 2}, subviews = page_panels},
        widgets.Label{frame = {b = 0, l = 0}, text = {
            {text = T(in_arena() and 'set_footer_arena' or 'set_footer', VERSION), pen = COLOR_GREY},
            {text = T('set_footer_key'), pen = COLOR_LIGHTGREEN}, -- EN: "Ctrl+Shift+B"
            {text = T('set_footer_end'), pen = COLOR_GREY}}}, -- EN: "opens this window."
    }
    self:update_info()
    self:refresh_name_lists()
end

-- wider or narrower window: help texts wrap to the new width
function SettingsWindow:postUpdateLayout(frame_body)
    if not frame_body or not self.setting_pages then return end
    local width = math.max(40, frame_body.width - 5)
    if width == self.help_width then return end
    self.help_width = width
    local needed = 0
    for _, pg in ipairs(self.setting_pages) do
        pg.layout(width)
        needed = math.max(needed, pg.row)
    end
    -- the real width may wrap the help texts into more rows than at init
    needed = needed + 9
    local _, screen_h = dfhack.screen.getWindowSize()
    if self.frame and self.frame.h and self.frame.h < needed then
        self.frame.h = math.min(needed, screen_h - 2)
    end
    self:updateLayout()
end

-- Statistics and what the best keeper can see
function SettingsWindow:update_info()
    local pregnancies, children = count_records()
    self.subviews.stats:setText({{text = T('set_stats', pregnancies, children), pen = COLOR_WHITE}}) -- EN: "Tracked pregnancies: %d    Recorded young: %d"
    local knowledge = knowledge_level()
    local knows = knowledge >= 2 and 'knows_genes' or knowledge == 1 and 'knows_values'
        or knowledge == 0 and 'knows_levels' or 'knows_off'
    self.subviews.keeper:setText(details_mode() == 'skill'
        and wrapped(T('set_details_keeper', keeper_text(), T(knows)), HELP_WIDTH, COLOR_LIGHTCYAN) or '') -- EN: "%s: %s."
end

-- The loaded name lists: where they come from, then every species with a
-- list or in the breeding programme, with its name style
NAME_LIST_ROWS = 10

function SettingsWindow:refresh_name_lists(reload)
    local list = self.subviews.name_lists
    if not list then return end
    local ok, data = pcall(name_lists, reload)
    if not ok then
        self.subviews.names_summary:setText({{text = T('error_prefix', tostring(data)), pen = COLOR_LIGHTRED}}) -- EN: "Error: %s"
        return
    end
    local function counts(l)
        l = l or {male = {}, female = {}, any = {}}
        return ('%s %3d  %s %3d  %s %3d'):format(string.char(11), #l.male, string.char(12), #l.female,
            T('names_any'), #l.any) -- EN: "any"
    end
    local function creature_name(token)
        for i, cr in ipairs(df.global.world.raws.creatures.all) do
            if cr.creature_id == token then return i, (cr.name[1] ~= '' and cr.name[1] or token) end
        end
    end
    -- every file of every source, with a box to switch it off
    local choices, total, files, on_files = {}, 0, 0, 0
    for _, src in ipairs(data.sources) do
        local text = src.label == 'player' and T('names_src_player', PLAYER_NAMES_DIR, #src.files, src.names) -- EN: "Your lists in %s: %d file(s), %d names"
            or src.label == 'world' and T('names_src_world', (src.kinds or {}).gods or 0, -- EN: "World legends: %d gods, %d rulers, %d general..."
                (src.kinds or {}).rulers or 0, (src.kinds or {}).generals or 0, (src.kinds or {}).heroes or 0,
                (src.kinds or {}).beasts or 0)
            or T('names_src_mod', src.label, #src.files, src.names) -- EN: "Mod %s: %d file(s), %d names"
        if src.skipped > 0 then text = text .. T('names_skipped', src.skipped) end -- EN: "(%d left out: too long or letters the game la..."
        table.insert(choices, {source = src, text = {{text = ' ' .. text, pen = COLOR_LIGHTCYAN}}})
        for _, file in ipairs(src.files) do
            local off = name_file_off(file.key)
            local _, cname = creature_name(file.id)
            local label = file.id == 'ALL' and T('names_all_species') or cname or file.id -- EN: "all species"
            if file.tag then label = label .. ': ' .. file.tag end
            table.insert(choices, {file_key = file.key, file_id = file.id, text = {
                {text = off and ' [ ] ' or ' [x] ', pen = off and COLOR_DARKGREY or COLOR_LIGHTGREEN},
                {text = ('%-26s '):format(label:sub(1, 26)), pen = off and COLOR_DARKGREY or COLOR_WHITE},
                {text = counts(file.lists), pen = COLOR_GREY}}})
            files = files + 1
            if not off then on_files, total = on_files + 1, total + file.names end
        end
    end
    -- the species and their name style (Enter switches it)
    table.insert(choices, {skip = true, text = {{text = ' ' .. T('names_species_heading'), pen = COLOR_LIGHTCYAN}}}) -- EN: "Name style per species (Enter: switch)"
    local tokens, seen = {}, {}
    for token in pairs(data.lists) do
        if token ~= 'ALL' then seen[token] = true table.insert(tokens, token) end
    end
    for token in pairs(state.programme or {}) do
        if not seen[token] then seen[token] = true table.insert(tokens, token) end
    end
    local entries = {}
    for _, token in ipairs(tokens) do
        local race, name = creature_name(token)
        if race then table.insert(entries, {token = token, race = race, name = name}) end
    end
    table.sort(entries, function(a, b) return a.name < b.name end)
    for _, e in ipairs(entries) do
        local own = (state.name_style_sp or {})[e.token]
        local style = name_style(e.race)
        table.insert(choices, {race = e.race, text = {
            {text = ('     %-26s '):format(e.name:sub(1, 26)), pen = COLOR_WHITE},
            {text = counts(data.lists[e.token]), pen = COLOR_GREY},
            {text = '  ' .. T(style == 'list' and 'name_style_list' or 'name_style_gen')
                .. (own and (' ' .. T('names_own')) or ''), -- EN: "(this species)"
                pen = style == 'list' and COLOR_LIGHTGREEN or COLOR_YELLOW}}})
    end
    local sel = list:getSelected()
    list:setChoices(choices, sel)
    self.subviews.names_summary:setText({{text = T('names_reloaded', total, on_files, files), pen = COLOR_GREY}}) -- EN: "%d names from %d of %d file(s)."
end

-- Enter or a click on a row: a file on or off, all files of a source (its
-- heading: all off if any is on, else all on), or a species' name style
function SettingsWindow:name_list_submit(choice)
    if not choice then return end
    if choice.source then
        local any_on = false
        for _, file in ipairs(choice.source.files) do
            if not name_file_off(file.key) then any_on = true break end
        end
        for _, file in ipairs(choice.source.files) do set_name_file_off(file.key, any_on) end
        persist()
        self:refresh_name_lists()
    elseif choice.file_key then
        set_name_file_off(choice.file_key, not name_file_off(choice.file_key))
        persist()
        self:refresh_name_lists()
    elseif choice.race then
        self:toggle_species_style(choice)
    end
end

-- a species: its own name style (list, generation code) or back to the fortress-wide one
function SettingsWindow:toggle_species_style(choice)
    if not choice or not choice.race then return end
    local own = (state.name_style_sp or {})[race_token(choice.race)]
    local global = state.name_style or DEFAULTS.name_style
    set_species_name_style(choice.race, not own and (global == 'list' and 'gen' or 'list') or nil)
    persist()
    self:refresh_name_lists()
end

-- e: new names for the species of the row with the arrow (a species row, or
-- the list file of a species)
function SettingsWindow:rename_selected_species()
    local _, choice = self.subviews.name_lists:getSelected()
    local race = choice and choice.race
    if not race and choice and choice.file_id and choice.file_id ~= 'ALL' then
        for i, cr in ipairs(df.global.world.raws.creatures.all) do
            if cr.creature_id == choice.file_id then race = i break end
        end
    end
    local result = self.subviews.rename_result
    if not race then
        result:setText({{text = T('names_rename_pick'), pen = COLOR_YELLOW}}) -- EN: "Put the arrow on a species or its list first."
        return
    end
    local ok, named = pcall(rename_species, race)
    if ok then
        persist()
        local cr = df.creature_raw.find(race)
        local name = cr and (cr.name[1] ~= '' and cr.name[1] or cr.creature_id) or '?'
        result:setText({{text = T('names_renamed', named, name), pen = COLOR_LIGHTCYAN}}) -- EN: "%d %s got new names."
    else
        result:setText({{text = T('error_prefix', tostring(named)), pen = COLOR_LIGHTRED}}) -- EN: "Error: %s"
    end
end

function SettingsWindow:clear_nicknames(outside_only)
    local ok, removed = pcall(remove_nicknames, outside_only)
    local result = self.subviews.nickname_result
    if ok then
        result:setText({{text = T('set_nicknames_removed', removed), pen = COLOR_LIGHTCYAN}}) -- EN: "%d nickname(s) removed."
    else
        result:setText({{text = T('error_prefix', tostring(removed)), pen = COLOR_LIGHTRED}}) -- EN: "Error: %s"
    end
end

function SettingsWindow:apply_nicknames()
    local ok, named, litters = pcall(backfill_nicknames)
    local result = self.subviews.nickname_result
    if ok then
        persist()
        result:setText({{text = named > 0 and T('set_nicknames_done', litters, named) -- EN: "%d litter(s) found, %d animal(s) named."
            or T('set_nicknames_none'), pen = COLOR_LIGHTCYAN}}) -- EN: "No unnamed young found."
    else
        result:setText({{text = T('error_prefix', tostring(named)), pen = COLOR_LIGHTRED}}) -- EN: "Error: %s"
    end
end

SettingsScreen = defclass(SettingsScreen, gui.ZScreen)
SettingsScreen.ATTRS{focus_path = 'bloodlines/settings', defocusable = false}   -- see DetailsScreen

function SettingsScreen:init()
    self:addviews{SettingsWindow{frame_title = T('settings_title'), frame = window_frame(80, 34, 30)}} -- EN: "Breeding settings"
end

function SettingsScreen:onDismiss()
    settings_screen = nil
end

-- Language picker: every language in its own name (so players find theirs
-- whatever is set now), each with its own hotkey a, b, c, ...
LanguageWindow = defclass(LanguageWindow, widgets.Window)
LanguageWindow.ATTRS{codes = DEFAULT_NIL}

function LanguageWindow:init()
    local views = {}
    for i, code in ipairs(self.codes) do
        local _, name = load_strings(code)
        table.insert(views, widgets.HotkeyLabel{frame = {t = i - 1, l = 0, h = 1},
            key = 'CUSTOM_' .. string.char(64 + i), label = to_cp437(name or code),
            text_pen = code == active_language and COLOR_YELLOW or COLOR_WHITE,
            on_activate = function()
                set_language(code, true)
                data_version = data_version + 1   -- overlays redraw in the new language
                if language_screen then language_screen:dismiss() end
                open_settings()   -- the settings window comes back in the new language
            end})
    end
    self:addviews(views)
end

LanguageScreen = defclass(LanguageScreen, gui.ZScreen)
LanguageScreen.ATTRS{focus_path = 'bloodlines/language', defocusable = false}   -- see DetailsScreen

function LanguageScreen:init()
    local codes = available_languages()
    while #codes > 26 do table.remove(codes) end   -- one letter each
    local width = #T('set_language') -- EN: "Language"
    for _, code in ipairs(codes) do
        local _, name = load_strings(code)
        width = math.max(width, 3 + #to_cp437(name or code))
    end
    self:addviews{LanguageWindow{codes = codes, frame_title = T('set_language'), -- EN: "Language"
        frame = {w = width + 6, h = #codes + 4}}}   -- a window takes 2 rows/columns on each side
end

function LanguageScreen:onDismiss()
    language_screen = nil
end

open_language_picker = function()
    if language_screen then language_screen:dismiss() end
    language_screen = LanguageScreen{}:show()
end

-- Global, so that a later console command can close the open window
open_settings = function()
    if settings_screen then settings_screen:dismiss() end
    settings_screen = SettingsScreen{}:show()
end
