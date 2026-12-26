-- Bloodlines: herd book, breeding programme and pastures, pair planner (sections 18b-18c)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 18b. Herd book (Ctrl+Shift+H)
--
-- Tabs: species of the fortress with their breeding state, and the animals of
-- one species with filters. Click or Enter opens the details window. All names
-- here are globals: the main chunk is at its local limit.

-- Small picture of a species, drawn like DF's own creature lists: one
-- texture "anchored" over 5 x 3 cells (values read from DF's screen buffers
-- in the creature list). Fallback without graphics: the creature's letter.
ICON_W, ICON_H = 5, 3
species_texpos_cache = {}

function species_texpos(race)
    local cached = species_texpos_cache[race]
    if cached then return cached end
    -- as DF's creature list: the list icon if the species has one (large
    -- creatures), else its first creature texture; some species keep their
    -- graphics per caste only
    local found = 0
    local cr = df.global.world.raws.creatures.all[race]
    local sets = {}
    if cr and cr.graphics then table.insert(sets, cr.graphics) end
    if cr then
        for _, caste in ipairs(cr.caste) do
            if caste.caste_graphics then table.insert(sets, caste.caste_graphics) end
        end
    end
    for _, g in ipairs(sets) do
        if found == 0 and g.list_icon_texpos > 0 then found = g.list_icon_texpos end
    end
    for _, g in ipairs(sets) do
        if found == 0 then
            local ok, v = pcall(function() return g.creature_texture_texpos[0][0][0][0] end)
            if ok and v and v > 0 then found = v end
        end
    end
    -- Layered creatures (horses ...) have no single picture here. The mod
    -- used to search the layer tables blindly; some of their entries point to
    -- invalid memory, and reading one crashes the game (pcall cannot catch
    -- that, crash of 2026-12-12). Such species show their letter instead.
    -- not found: ask again later (DF may load a picture once such an animal appears)
    if found > 0 then species_texpos_cache[race] = found end
    return found
end

-- An animal's own small picture, if the game has made one. Layered
-- creatures (horses, donkeys, yaks, camels ...) have no species picture;
-- DF composes one per animal when it draws the animal on the map or in a
-- list, and draws it like a species picture (5 x 3 cells, anchor 2; read
-- from DF's screen buffers in the creature list, 2026-12-12). Only pictures
-- the game marks as in use are taken, never a freed one.
function own_texpos(u)
    local ok, t = pcall(function()
        return u.texpos_currently_in_use[0][0] and u.texpos[0][0] or 0
    end)
    return ok and t or 0
end

-- 0 baby, 1 child, 2 adult: a borrowed picture must show the same age
function age_class(u)
    if dfhack.units.isBaby(u) then return 0 end
    if dfhack.units.isChild(u) then return 1 end
    return 2
end

-- Picture of a species: its fixed picture, else the own picture of any
-- animal of the species in the given age class (adult if nil). Lists ask
-- every frame, so the animal found is kept for 2 seconds, but never its
-- picture: that is read again on every call, with the game's in-use mark,
-- because the game may free it at any moment (an animal grows up, dies or
-- leaves) and drawing a freed picture can crash the game.
species_picture_cache = {}
function species_picture(race, age)
    local t = species_texpos(race)
    if t > 0 then return t end
    age = age or 2
    local k = race .. ':' .. age
    local c = species_picture_cache[k]
    local now_ms = dfhack.getTickCount()
    if c and now_ms - c.at < 2000 then
        local o = c.id and df.unit.find(c.id)
        if not c.id then return 0 end
        if o and not dfhack.units.isDead(o) and o.race == race and age_class(o) == age then
            t = own_texpos(o)
            if t > 0 then return t end
        end
    end
    t = 0
    local found
    for _, o in ipairs(df.global.world.units.active) do
        if o.race == race and not dfhack.units.isDead(o) and age_class(o) == age then
            t = own_texpos(o)
            if t > 0 then found = o.id break end
        end
    end
    species_picture_cache[k] = {id = found, at = now_ms}
    return t
end

-- Small picture (5 x 3 cells) of one animal: its own, else its species'
function unit_icon(u)
    local t = own_texpos(u)
    if t > 0 then return t end
    return species_picture(u.race, age_class(u))
end

-- Draws a texture over w x h cells with its top left cell at screen x, y,
-- inside the painter's clip rectangle (never outside the screen buffers)
-- Pictures in the anchored layer are drawn above all text, also above
-- windows opened later on top. So they are only drawn while the view's own
-- screen is the topmost one.
-- Screens of the mod clear the pictures under their windows (clear_anchored),
-- so a view covered only by them may still draw its pictures.
function view_on_top(view)
    local v = view
    while v and v.parent_view do v = v.parent_view end
    if not v or not v._native then return true end
    local ok, top = pcall(dfhack.gui.getCurViewscreen, true)
    if not ok or top == v._native then return true end
    local vs = top
    for _ = 1, 12 do
        if not vs then return false end
        if vs == v._native then return true end
        local ok2, foci = pcall(dfhack.gui.getFocusStrings, vs)
        if not ok2 or not foci or not foci[1] or not foci[1]:find('^dfhack/lua/bloodlines') then return false end
        vs = vs.parent
    end
    return false
end

-- anchor: DF's own creature lists use 2, its portraits 0
function draw_anchored(texpos, x, y, w, h, dc, anchor)
    local gps = df.global.gps
    local dimx, dimy = gps.dimx, gps.dimy
    for dy = 0, h - 1 do
        for dx = 0, w - 1 do
            local cx, cy = x + dx, y + dy
            if cx >= math.max(0, dc.clip_x1) and cx <= math.min(dimx - 1, dc.clip_x2)
                and cy >= math.max(0, dc.clip_y1) and cy <= math.min(dimy - 1, dc.clip_y2) then
                local i = cx * dimy + cy
                gps.screentexpos_anchored[i] = texpos
                gps.screentexpos_anchored_x[i] = anchor or 2
                gps.screentexpos_anchored_y[i] = anchor or 2
                gps.screentexpos_flag[i] = (dx == 0 and dy == 0) and 0 or (4 + dx * 64 + dy * 4096)
            end
        end
    end
end

function species_icon(race)
    local cr = df.global.world.raws.creatures.all[race]
    local ch = cr and cr.creature_tile or 63
    local color = cr and (cr.color[0] + (cr.color[2] ~= 0 and 8 or 0)) or COLOR_WHITE
    return {text = string.char(ch), pen = color}
end

-- List with a species picture per entry (choice.race); rows are 4 lines high,
-- the text sits in the middle line (start it with NEWLINE)
IconList = defclass(IconList, widgets.List)
IconList.ATTRS{row_height = ICON_H + 1, icon_width = ICON_W + 2, own_place = false}   -- own_place: never under another window

-- Background of DF's creature lists (page INTERFACE_BITS): a framed box
-- behind the picture and a hatched band behind the text, 3 rows each
function row_tiles()
    if row_tiles_cache then return row_tiles_cache end
    local function tile(x, y)
        local ok, texpos = pcall(dfhack.screen.findGraphicsTile, 'INTERFACE_BITS', x, y)
        return ok and texpos or 0
    end
    local t = {box = {}, band = {}, band_end = {}}
    for row = 0, 2 do
        t.box[row] = {tile(0, 10 + row), tile(1, 10 + row), tile(2, 10 + row)}
        t.band[row] = tile(2, 7 + row)
        t.band_end[row] = tile(1, 7 + row)
    end
    if t.band[0] > 0 then row_tiles_cache = t end
    return t
end

-- Writer for the lower layer of the screen (behind the text), clipped to dc.
-- Returns put(texpos, x, y). Made once per frame and widget: every field of
-- the game read from Lua is a call into DFHack, and the lists write a few
-- thousand cells per frame, so the screen fields are read once here instead
-- of once per cell (herd book species tab: 5.0 -> 2.0 ms per frame). The
-- buffer is not kept across frames: the game replaces it on a resize.
function lower_writer(dc)
    local gps = df.global.gps
    local lower, dimy = gps.screentexpos_lower, gps.dimy
    local x1, x2 = math.max(0, dc.clip_x1), math.min(gps.dimx - 1, dc.clip_x2)
    local y1, y2 = math.max(0, dc.clip_y1), math.min(dimy - 1, dc.clip_y2)
    return function(texpos, x, y)
        if texpos > 0 and x >= x1 and x <= x2 and y >= y1 and y <= y2 then lower[x * dimy + y] = texpos end
    end
end

function IconList:draw_rows(dc)
    IconList.super.onRenderBody(self, dc)
    if not dfhack.screen.inGraphicsMode() then return end
    local tiles = row_tiles()
    local top = self.page_top
    local width = dc.width
    local ok_w, put = pcall(lower_writer, dc)
    for i = top, math.min(#self.choices, top + self.page_size - 1) do
        local y0 = dc.y1 + (i - top) * self.row_height
        if ok_w then pcall(function()
            for row = 0, ICON_H - 1 do
                local box = tiles.box[row]
                for col = 0, ICON_W - 1 do
                    put(col == 0 and box[1] or col == ICON_W - 1 and box[3] or box[2], dc.x1 + col, y0 + row)
                end
                local band = tiles.band[row]
                for col = ICON_W, width - 2 do put(band, dc.x1 + col, y0 + row) end
                put(tiles.band_end[row], dc.x1 + width - 1, y0 + row)
            end
        end) end
        local choice = self.choices[i]
        local id = choice.id or (choice.pair and choice.pair.w)
        local u = id and df.unit.find(id)
        local tex = (u and unit_icon(u)) or (choice.race and species_picture(choice.race)) or 0
        if tex > 0 and (self.own_place or view_on_top(self)) then
            pcall(draw_anchored, tex, dc.x1, y0, ICON_W, ICON_H, dc)
        end
    end
end

-- The rows colour their own text, so the list's cursor colour does not show;
-- a yellow arrow between picture and text marks the selected row (the mouse
-- only highlights the row under it, x / w and the other keys act on the
-- marked one). Also in text mode.
-- A click on the picture or on the marker column only moves the marker
-- (no opening); a click on the text works as in every list.
function IconList:onInput(keys)
    if keys._MOUSE_L then
        local x = self:getMousePos()
        local idx = self:getIdxUnderMouse()
        if x and idx and x < self.icon_width then
            self:setSelected(idx)
            return true
        end
    end
    return IconList.super.onInput(self, keys)
end

function IconList:onRenderBody(dc)
    self:draw_rows(dc)
    local sel = self:getSelected()
    local top = self.page_top or 1
    if sel and self.choices[sel] and sel >= top and sel < top + (self.page_size or 1) then
        dc:seek(ICON_W, (sel - top) * self.row_height + 1):char(16, COLOR_YELLOW)
    end
end

function marked_for_gelding(u)
    local ok, v = pcall(function() return u.flags3.marked_for_gelding end)
    return ok and v or false
end

-- Attributes that matter for an animal: all physical ones and, when mental
-- attributes are shown, the three that work in combat
SORT_MENTAL = {'WILLPOWER', 'KINESTHETIC_SENSE', 'SPATIAL_SENSE'}

-- Sort value of an animal's attributes, from what the keepers know, so the
-- list cannot be used to see more than the details window shows: with exact
-- values (Proficient or better, or the "always" mode) the mean of the values
-- against the species median (so an attribute with a high median does not
-- outweigh the others); with levels only the mean of the level steps as the
-- game describes them. Never displayed.
function average_attribute(u)
    local exact = knowledge_level() >= 1
    local sum, n = 0, 0
    local function add(kind, a)
        local ok, v, r = pcall(function()
            return attribute_of(u, kind, a).value, att_range(u.race, u.caste, kind, a)
        end)
        if not ok or not v or not r or r[3] <= 0 then return end
        if exact then sum = sum + v / r[3]
        else sum = sum + (v > r[6] and 5 or level_of(v, r[3])) end
        n = n + 1
    end
    for _, a in ipairs(PHYSICAL) do add('p', a) end
    if mental_shown() and u.status.current_soul then
        for _, a in ipairs(SORT_MENTAL) do add('m', a) end
    end
    return n > 0 and sum / n or 0
end

-- Sort value of size and fertility, from what the keepers know, like the
-- traits page. With exact values: size times fertility, each against the
-- species average (1 = average). With levels only: the size level plus the
-- fertility level (0 = average). Fertility is the expected litter from the
-- genes (Expert) or else the litters so far (a male: his daughters');
-- unknown counts as average, known infertility puts the animal last.
function trait_score(u)
    local knowledge = knowledge_level()
    local exact = knowledge >= 1
    local size, lo, hi, dims = 1, 1, 1, 0
    pcall(function()
        local caste = df.creature_raw.find(u.race).caste[u.caste]
        for i, m in ipairs(caste.body_appearance_modifiers) do
            local v = u.appearance.body_modifiers[i]
            if SIZE_DIMS[df.appearance_modifier_type[m.modifier.type]] and v then
                size = size * v / 100
                lo = lo * m.modifier.ranges[0] / 100
                hi = hi * m.modifier.ranges[6] / 100
                dims = dims + 1
            end
        end
    end)
    local size_level = 0
    if dims > 0 then
        -- the same steps as the size words on the traits page
        local per = size ^ (1 / dims)
        size_level = size > hi and 3 or size < lo and -3 or per < 0.94 and -2 or per < 0.98 and -1
            or per <= 1.02 and 0 or per <= 1.06 and 1 or 2
    end
    local ratio
    if fertility_on() then
        local saved = (state.merkmale or {})[key(u.id)]
        local g = saved and saved.fert
        local f = type(g) == 'string' and #g == 2 * GENE_PAIRS and fertility_of(g) or nil
        if f and f.infertile and (knowledge >= 2 or (knowledge >= 1 and (state.fehl or {})[key(u.id)] ~= nil)) then
            return -100
        end
        local ok, l, h, rare, eggs = pcall(offspring_range, u.race, u.caste)
        if ok then
            local avg = rare and 1 or (l + h) / 2
            local e = f and knowledge >= 2 and expected_offspring(f, l, h, rare, eggs) or nil
            if not e then
                local _, _, sum, n
                if dfhack.units.isMale(u) then _, _, sum, n = daughter_litter_stats(u.id)
                else _, _, sum, n = litter_stats(u.id) end
                if n > 0 then e = sum / n end
            end
            if e and avg > 0 then ratio = e / avg end
        end
    end
    if exact then return size * (ratio or 1) end
    -- the same steps as the fertility words on the traits page
    local fert_level = not ratio and 0 or ratio < 0.85 and -1 or ratio <= 1.15 and 0 or ratio <= 1.6 and 1 or 2
    return size_level + fert_level
end

-- Fort animals (not citizens), alive and on the map
function herd_animals(race)
    local list = {}
    for _, u in ipairs(df.global.world.units.active) do
        if (not race or u.race == race) and dfhack.units.isActive(u) and not dfhack.units.isDead(u)
            and dfhack.units.isFortControlled(u) and not dfhack.units.isCitizen(u)
            and dfhack.units.isAnimal(u) then
            table.insert(list, u)
        end
    end
    return list
end

-- Able to breed now: adult, a male not gelded, interested in the other sex
function can_breed(u)
    if not dfhack.units.isAdult(u) then return false end
    local ok, gelded = pcall(dfhack.units.isGelded, u)
    if ok and gelded then return false end
    return animal_interested(u) ~= false
end

-- Species that can breed at all: both sexes exist (mules have only one caste)
function species_breeds(race)
    local cr = df.global.world.raws.creatures.all[race]
    return cr and cr.flags.HAS_MALE and cr.flags.HAS_FEMALE or false
end

-- One row per species that can breed: {race, name, females, males, young, adults}
function herd_species()
    local by_race, rows = {}, {}
    for _, u in ipairs(herd_animals()) do
        local row = species_breeds(u.race) and by_race[u.race]
        if not species_breeds(u.race) then goto continue end
        if not row then
            local cr = df.creature_raw.find(u.race)
            local name = cr and cr.name[1] or '?'
            row = {race = u.race, name = name:sub(1, 1):upper() .. name:sub(2),
                females = 0, males = 0, young = 0, adults = 0}
            by_race[u.race] = row
            table.insert(rows, row)
        end
        if dfhack.units.isAdult(u) then row.adults = row.adults + 1 else row.young = row.young + 1 end
        if can_breed(u) then
            if dfhack.units.isFemale(u) then row.females = row.females + 1
            elseif dfhack.units.isMale(u) then row.males = row.males + 1 end
        end
        ::continue::
    end
    table.sort(rows, function(a, b)
        local na, nb = a.females + a.males, b.females + b.males
        if na ~= nb then return na > nb end
        return a.name < b.name
    end)
    return rows
end

HerdBookWindow = defclass(HerdBookWindow, widgets.Window)
HerdBookWindow.ATTRS{resizable = true}

function HerdBookWindow:init()
    self.race = nil          -- species shown on the animals tab
    self.sex = 'all'         -- animals tab filters
    self.age = 'all'
    self.star = 'all'
    local sex_options = {{label = T('hb_all'), value = 'all'}, -- EN: "all"
        {label = T('hb_females'), value = 'female'}, {label = T('hb_males'), value = 'male'}} -- EN: "females" | "males"
    local age_options = {{label = T('hb_all'), value = 'all'}, -- EN: "all"
        {label = T('hb_adults'), value = 'adult'}, {label = T('hb_young'), value = 'young'}} -- EN: "adults" | "young"
    local star_options = {{label = T('hb_all'), value = 'all'}, {label = T('hb_any_star'), value = 'any'}} -- EN: "all" | "any star"
    for _, color in ipairs(FAV_COLORS) do
        table.insert(star_options, {label = FAV_GLYPH .. ' ' .. favourite_name(color), value = color, pen = color})
    end
    self:addviews{
        widgets.HotkeyLabel{frame = {t = 0, r = 0, w = 3 + #T('details_help'), h = 1}, key = 'STRING_A063', -- EN: "Help"
            label = T('details_help'), on_activate = open_herdbook_help}, -- EN: "Help"
        widgets.HotkeyLabel{frame = {t = 1, r = 0, w = 8 + #T('details_settings'), h = 1}, key = 'CUSTOM_CTRL_S', -- EN: "Settings"
            label = T('details_settings'), on_activate = function() open_settings() end}, -- EN: "Settings"
        widgets.TabBar{frame = {t = 0, l = 0},
            labels = {T('hb_tab_species'), T('hb_tab_animals'), T('hb_tab_stars'), T('hb_tab_pairs'), T('hb_tab_colors'), T('hb_tab_offspring'),
                T('hb_tab_programme')}, -- EN: "Programme"
            on_select = function(idx)
                if idx == 6 then self:offspring_from_animals() end
                self:set_page(idx)
            end,
            get_cur_page = function() return self.subviews.pages:getSelected() end},
        widgets.Pages{view_id = 'pages', frame = {t = 3, l = 0, r = 0, b = 2}, subviews = {
            widgets.Panel{subviews = {
                widgets.Label{view_id = 'species_head', frame = {t = 0, l = 0}, text = ''},
                IconList{view_id = 'species', frame = {t = 1, l = 0, r = 0, b = 1},
                    on_submit = function(_, choice) self:show_species(choice.race) end},
                widgets.HotkeyLabel{frame = {b = 0, l = 0, h = 1, w = 3 + #T('hb_programme_toggle')}, key = 'CUSTOM_Z', -- EN: "Breeding programme on/off"
                    label = T('hb_programme_toggle'), -- EN: "Breeding programme on/off"
                    on_activate = function() self:toggle_programme() end},
                widgets.HotkeyLabel{frame = {b = 0, l = 6 + #T('hb_programme_toggle'), h = 1, w = 3 + #T('hb_cap_key')}, key = 'CUSTOM_K', -- EN: "Breeding programme on/off" | "Species cap"
                    label = T('hb_cap_key'), -- EN: "Species cap"
                    on_activate = function() self:ask_species_cap() end},
            }},
            widgets.Panel{subviews = {
                widgets.Label{view_id = 'animals_title', frame = {t = 0, l = 0}, text = ''},
                widgets.CycleHotkeyLabel{view_id = 'sex_filter', frame = {t = 1, l = 0, w = 22, h = 1}, key = 'CUSTOM_X', label = T('hb_sex'), -- EN: "Sex"
                    options = sex_options, initial_option = 'all',
                    on_change = function(v) self.sex = v self:refresh_animals() end},
                widgets.CycleHotkeyLabel{view_id = 'age_filter', frame = {t = 1, l = 25, w = 22, h = 1}, key = 'CUSTOM_J', label = T('hb_age'), -- EN: "Age"
                    options = age_options, initial_option = 'all',
                    on_change = function(v) self.age = v self:refresh_animals() end},
                widgets.CycleHotkeyLabel{view_id = 'star_filter', frame = {t = 1, l = 50, w = 28, h = 1}, key = 'CUSTOM_T', label = T('hb_star'), -- EN: "Star"
                    options = star_options, initial_option = 'all',
                    on_change = function(v) self.star = v self:refresh_animals() end},
                widgets.Label{view_id = 'animals_head', frame = {t = 3, l = 0}, text = '',
                    on_click = function() self:click_animals_head() end},
                IconList{view_id = 'animals', frame = {t = 4, l = 0, r = 0, b = 1},
                    on_submit = function(_, choice) self:open_animal(choice.id) end},
                widgets.HotkeyLabel{frame = {b = 0, l = 0, h = 1, w = 3 + #T('hb_pair_planner')}, key = 'CUSTOM_P', label = T('hb_pair_planner'), -- EN: "Pair planner for this species" | "Pair planner for this species"
                    on_activate = function()
                        local _, choice = self.subviews.animals:getSelected()
                        local id = choice and choice.id
                        if not id then
                            local list = self.race ~= 'all' and self.race and herd_animals(self.race) or {}
                            id = list[1] and list[1].id
                        end
                        if id then open_pair_planner(id) end
                    end},
                widgets.HotkeyLabel{frame = {b = 0, l = 3 + #T('hb_pair_planner') + 4, h = 1, w = 3 + #T('hb_offspring')}, key = 'CUSTOM_O', -- EN: "Pair planner for this species" | "Offspring of the animal"
                    label = T('hb_offspring'), -- EN: "Offspring of the animal"
                    on_activate = function()
                        local _, choice = self.subviews.animals:getSelected()
                        local u = choice and choice.id and df.unit.find(choice.id)
                        if not u then return end
                        -- b on the offspring tab comes back here
                        self.off_return = {page = 2, select = u.id}
                        local parent, select_id = offspring_target(u)
                        self:show_offspring(parent, select_id)
                    end},
            }},
            widgets.Panel{subviews = {
                widgets.Label{frame = {t = 0, l = 0}, text = {{text = T('hb_stars_help'), pen = COLOR_GREY}}}, -- EN: "Name your star colours, e.g. green = AGI. The..."
                widgets.List{view_id = 'stars', frame = {t = 2, l = 0, r = 0, b = 2},
                    on_submit = function(_, choice) self:show_star(choice.color) end},
                widgets.HotkeyLabel{frame = {b = 0, l = 0, h = 1, w = 3 + #T('hb_rename')}, key = 'CUSTOM_R', label = T('hb_rename'), -- EN: "Rename the selected colour" | "Rename the selected colour"
                    on_activate = function() self:rename_star() end},
            }},
            widgets.Panel{subviews = {
                widgets.Label{view_id = 'pairs_head', frame = {t = 0, l = 0}, text = ''},
                IconList{view_id = 'pairs', frame = {t = 1, l = 0, r = 0, b = 3},
                    on_submit = function(_, choice) if choice.pair then open_pair_planner(choice.pair.w, choice.pair.m) end end},
                widgets.HotkeyLabel{frame = {b = 1, l = 0, w = 3 + #T('hb_pair_remove'), h = 1}, key = 'CUSTOM_X', label = T('hb_pair_remove'), -- EN: "Remove the pair" | "Remove the pair"
                    on_activate = function() self:remove_pair() end},
                widgets.HotkeyLabel{frame = {b = 1, l = 24, w = 21, h = 1}, key = 'CUSTOM_U',
                    label = function() return T('hb_pair_undo', #(state.paare_weg or {})) end, -- EN: "Undo (%d)"
                    enabled = function() return #(state.paare_weg or {}) > 0 end,
                    on_activate = function() self:undo_remove() end},
                widgets.Label{frame = {b = 1, l = 47, h = 1}, text = {{text = T('hb_arrows'), pen = COLOR_GREY}}}, -- EN: "Up/Down: move the ►"
                widgets.HotkeyLabel{frame = {b = 0, l = 0, h = 1, w = 3 + #T('hb_pair_pasture')}, key = 'CUSTOM_W', label = T('hb_pair_pasture'), -- EN: "Put both on a pasture" | "Put both on a pasture"
                    on_activate = function()
                        local _, choice = self.subviews.pairs:getSelected()
                        if choice and choice.pair then
                            pair_to_pasture(choice.pair.w, choice.pair.m, function() self:refresh_pairs() end, false, {
                                on_camera = function() show_pair_strip(choice) end,
                                on_close = function() show_pair_strip(nil) end})
                        end
                    end},
            }},
            widgets.Panel{subviews = {
                widgets.CycleHotkeyLabel{view_id = 'cat_species', frame = {t = 0, l = 0, w = 36, h = 1},
                    key = 'CUSTOM_S', key_back = 'CUSTOM_SHIFT_S', label = T('cat_species'), -- EN: "Species"
                    options = {{label = '-', value = -1}},
                    on_change = function(v) self.cat_race, self.cat_zone = v, 0 self:refresh_colors() end},
                widgets.CycleHotkeyLabel{view_id = 'cat_zone', frame = {t = 0, l = 38, w = 40, h = 1},
                    key = 'CUSTOM_Z', key_back = 'CUSTOM_SHIFT_Z', label = T('cat_zone'), -- EN: "Part"
                    options = {{label = '-', value = 0}},
                    on_change = function(v) self.cat_zone = v self:refresh_colors() end},
                widgets.CycleHotkeyLabel{view_id = 'cat_order', frame = {t = 1, l = 0, w = 36, h = 1},
                    key = 'CUSTOM_O', label = T('cat_order'), -- EN: "Order"
                    options = {{label = T('cat_order_common'), value = 'common'}, -- EN: "common first"
                        {label = T('cat_order_rare'), value = 'rare'}, -- EN: "rare first"
                        {label = T('cat_order_name'), value = 'name'}}, -- EN: "by name"
                    initial_option = 'common',
                    on_change = function() self:refresh_colors() end},
                widgets.CycleHotkeyLabel{view_id = 'cat_sex', frame = {t = 1, l = 38, w = 30, h = 1},
                    key = 'CUSTOM_X', label = T('hb_sex'), -- EN: "Sex"
                    options = {{label = '-', value = 1}},
                    on_change = function(v) self.cat_caste = v self.cat_zone = 0 self:refresh_colors() end},
                widgets.Label{view_id = 'cat_head', frame = {t = 3, l = 0}, text = ''},
                widgets.List{view_id = 'colors', frame = {t = 4, l = 0, r = 0, b = 3},
                    on_submit = function(_, choice) self:show_color(choice) end},
                widgets.Label{view_id = 'cat_help', frame = {b = 0, l = 0}, text = {
                    {text = T('cat_help_freq'), pen = COLOR_GREY}, NEWLINE, -- EN: "Freq.: share of random animals of the species..."
                    {text = T('cat_help_enter'), pen = COLOR_GREY}}}, -- EN: "Enter: the fort's animals showing or carrying..."
            }},
            widgets.Panel{subviews = {
                widgets.Label{view_id = 'off_head', frame = {t = 0, l = 0, h = 2}, text = ''},
                MarkedList{view_id = 'offspring', frame = {t = 3, l = 0, r = 0, b = 2},
                    -- a young: its details; a litter line: the partner's young
                    on_submit = function(_, choice)
                        if choice and choice.id then self:open_animal(choice.id)
                        elseif choice and choice.partner then self:show_offspring(choice.partner, nil, true) end
                    end},
                widgets.HotkeyLabel{frame = {b = 0, l = 0, h = 1, w = 3 + #T('off_open')}, key = 'CUSTOM_O', -- EN: "young of the selected animal"
                    label = T('off_open'), -- EN: "young of the selected animal"
                    on_activate = function()
                        local _, choice = self.subviews.offspring:getSelected()
                        local target = choice and (choice.id or choice.partner)
                        if target then self:show_offspring(target, nil, true) end
                    end},
                widgets.HotkeyLabel{frame = {b = 0, l = 3 + #T('off_open') + 4, h = 1, w = 3 + #T('ped_back')}, key = 'CUSTOM_B', -- EN: "young of the selected animal" | "back"
                    label = T('ped_back'), -- EN: "back"
                    enabled = function() return #(self.off_history or {}) > 0 or self.off_return ~= nil end,
                    on_activate = function() self:offspring_back() end},
            }},
            widgets.Panel{subviews = {
                widgets.CycleHotkeyLabel{view_id = 'prog_species', frame = {t = 0, l = 0, r = 0, h = 1},
                    key = 'CUSTOM_S', key_back = 'CUSTOM_SHIFT_S', label = T('cat_species'), -- EN: "Species"
                    options = {{label = '-', value = -1}},
                    on_change = function(v) self.prog_race = v prog_state.race = v self:refresh_programme() end},
                widgets.Label{view_id = 'prog_status', frame = {t = 1, l = 0, r = 0, h = 2}, auto_height = false, text = ''},
                widgets.HotkeyLabel{frame = {t = 4, l = 0, h = 1, w = 3 + #T('prog_out_of_boxes')}, key = 'CUSTOM_SHIFT_O', -- EN: "Everything out of the breeding boxes onto the..."
                    label = T('prog_out_of_boxes'), -- EN: "Everything out of the breeding boxes onto the..."
                    on_activate = function() self:empty_breeding_boxes() end},
                widgets.HotkeyLabel{frame = {t = 3, l = 0, h = 1, w = 3 + #T('prog_sort_now')}, key = 'CUSTOM_O', -- EN: "Sort onto the pastures of their sex now"
                    label = T('prog_sort_now'), -- EN: "Sort onto the pastures of their sex now"
                    on_activate = function() self:sort_programme() end},
                widgets.HotkeyLabel{frame = {t = 3, l = 3 + #T('prog_sort_now') + 4, h = 1}, key = 'CUSTOM_A', -- EN: "Sort onto the pastures of their sex now"
                    label = function()
                        local on = self.prog_race and self.prog_race ~= -1 and auto_sort_on(self.prog_race)
                        return T('prog_auto', on and T('on_lower') or T('off_lower'))
                    end,
                    on_activate = function()
                        if not self.prog_race or self.prog_race == -1 then return end
                        set_auto_sort(self.prog_race, not auto_sort_on(self.prog_race))
                        persist()
                    end},
                clickable_tokens(ClickLabel{frame = {t = 5, l = 0}, text = {
                    {key = 'CUSTOM_P', key_sep = ': ', text = function()
                        return (setting('sort_respect', true) and '[x] ' or '[ ] ') .. T('prog_opt_respect') .. '   ' end, -- EN: "Leave animals you placed on a pasture"
                        on_activate = function() self:toggle_option('sort_respect', true) end},
                    {key = 'CUSTOM_H', key_sep = ': ', text = function()
                        return (setting('sort_hunters', false) and '[x] ' or '[ ] ') .. T('prog_opt_hunters') end, -- EN: "Hunting and war animals too"
                        on_activate = function() self:toggle_option('sort_hunters', false) end}}}),
                widgets.Label{view_id = 'prog_result', frame = {t = 6, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
                widgets.Label{view_id = 'prog_head', frame = {t = 7, l = 0}, text = ''},
                PastureList{view_id = 'pastures', frame = {t = 8, l = 0, r = 0, b = 4},
                    on_select = function(_, choice) self:update_grass_line(choice) end,
                    on_double_click = function(_, choice) if choice and choice.zone then rename_pasture(choice.zone, function() self:refresh_programme() end) end end},
                -- how long the grass of the selected pasture lasts
                widgets.Label{view_id = 'prog_grass', frame = {b = 3, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
                widgets.Label{view_id = 'prog_touch', frame = {b = 2, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
                clickable_tokens(ClickLabel{frame = {b = 1, l = 0}, text = {
                    {key = 'CUSTOM_M', key_sep = ': ', text = T('role_m') .. '   ', on_activate = function() self:set_role('m') end}, -- EN: "male pasture"
                    {key = 'CUSTOM_F', key_sep = ': ', text = T('role_f') .. '   ', on_activate = function() self:set_role('f') end}, -- EN: "female pasture"
                    {key = 'CUSTOM_B', key_sep = ': ', text = T('role_b') .. '   ', on_activate = function() self:set_role('b') end}, -- EN: "breeding box"
                    {key = 'CUSTOM_N', key_sep = ': ', text = T('role_none'), on_activate = function() self:set_role(nil) end}}}), -- EN: "no role"
                clickable_tokens(ClickLabel{frame = {b = 0, l = 0}, text = {
                    {key = 'CUSTOM_C', key_sep = ': ', text = T('prog_key_show') .. '   ', on_activate = function() self:pasture_action('show') end}, -- EN: "show on the map"
                    {key = 'CUSTOM_R', key_sep = ': ', text = T('prog_key_autoname') .. '   ', on_activate = function() self:pasture_action('autoname') end}, -- EN: "name by role"
                    {key = 'CUSTOM_SHIFT_R', key_sep = ': ', text = T('prog_key_rename') .. '   ', on_activate = function() self:pasture_action('rename') end}, -- EN: "rename (or double click)"
                    {key = 'CUSTOM_CTRL_M', key_sep = ': ', text = T('prog_key_small'), on_activate = function() toggle_programme_strip() end}}}), -- EN: "small window"
            }},
        }},
        widgets.Label{frame = {b = 0, l = 0}, text = {{text = T('hb_footer'), pen = COLOR_GREY}}}, -- EN: "Enter or click: open. Ctrl+T / Ctrl+Y: tabs...."
    }
    self:refresh_species()
end

-- wider window: longer name columns (the lists are filled again)
function HerdBookWindow:postUpdateLayout(frame_body)
    if not frame_body or frame_body.width == self.body_width then return end
    self.body_width = frame_body.width
    -- animal row: picture 7, star 2, name, sex 8, age 8, line 12, state 16,
    -- the attributes head 12 (sorting only, no values)
    self.name_w = math.max(36, frame_body.width - ICON_W - 4 - 8 - 8 - 12 - 16)
    -- pair row: picture 7, then two names with their sex symbol
    self.pair_name_w = math.max(26, (frame_body.width - ICON_W - 2 - 6) // 2 - 2)
    local page = self.subviews.pages:getSelected()
    if page == 2 then self:refresh_animals() elseif page == 4 then self:refresh_pairs()
    elseif page == 6 then self:refresh_offspring() end
end

-- animals tab: Shift + the filter key sets that filter back to "all"
function HerdBookWindow:onInput(keys)
    -- species tab: a click on the [x] ticks the species for the programme
    if keys._MOUSE_L and self.subviews.pages:getSelected() == 1 then
        local list = self.subviews.species
        local x = list:getMousePos()
        local idx = list:getIdxUnderMouse()
        if x and idx and x >= ICON_W + 2 and x <= ICON_W + 6 then
            self:toggle_programme(idx)
            return true
        end
        -- a click on All/cap: the species' own cap
        if x and idx and x >= ICON_W + 44 and x <= ICON_W + 53 then
            list:setSelected(idx)
            self:ask_species_cap(idx)
            return true
        end
    end
    if self.subviews.pages:getSelected() == 2 then
        for code, view in pairs({CUSTOM_SHIFT_X = 'sex_filter', CUSTOM_SHIFT_J = 'age_filter', CUSTOM_SHIFT_T = 'star_filter'}) do
            if keys[code] then
                self.subviews[view]:setOption('all', true)
                return true
            end
        end
    end
    return HerdBookWindow.super.onInput(self, keys)
end

function HerdBookWindow:set_page(idx)
    self.subviews.pages:setSelected(idx)
    if idx == 2 then self:refresh_animals()
    elseif idx == 3 then self:refresh_stars()
    elseif idx == 4 then self:refresh_pairs()
    elseif idx == 5 then self:refresh_colors()
    elseif idx == 6 then self:refresh_offspring()
    elseif idx == 7 then
        -- the species chosen on the first tab, if it is in the programme
        local _, choice = self.subviews.species:getSelected()
        if not self.keep_prog and choice and choice.race and in_programme(choice.race) then self.prog_race = choice.race end
        self.keep_prog = nil
        self:refresh_programme()
    else self:refresh_species() end
    self:updateLayout()
end

-- Programme tab: the programme species to sort, the pastures with their role
function HerdBookWindow:refresh_programme()
    local options = programme_options()
    self.prog_race = self.prog_race or prog_state.race
    local found = false
    for _, o in ipairs(options) do if o.value == self.prog_race then found = true end end
    if not found then self.prog_race = options[1].value end
    prog_state.race = self.prog_race
    local cycle = self.subviews.prog_species
    cycle.options = options
    cycle:setOption(self.prog_race)

    -- status of the chosen species
    local race = self.prog_race
    if race and race ~= -1 then
        local to_sort, why = 0, {}
        for _, u in ipairs(herd_animals(race)) do
            local role, reason = sort_reason(u)
            if role then to_sort = to_sort + 1
            elseif reason then why[reason] = (why[reason] or 0) + 1 end
        end
        local text = {{text = T('prog_status', to_sort, why.right or 0), -- EN: "%d to sort, %d already on pastures of their sex."
            pen = to_sort > 0 and COLOR_YELLOW or COLOR_GREY}}
        local stays = {}
        for _, r in ipairs{'placed', 'box', 'pair', 'brooding', 'caged', 'pet', 'hunt'} do
            if (why[r] or 0) > 0 then table.insert(stays, T('prog_stay_' .. r, why[r])) end
        end
        if #stays > 0 then
            table.insert(text, NEWLINE)
            table.insert(text, {text = T('prog_stay', table.concat(stays, ', ')), pen = COLOR_GREY}) -- EN: "Stay: %s."
        end
        self.subviews.prog_status:setText(text)
    else
        self.subviews.prog_status:setText({{text = T('prog_none_help'), pen = COLOR_GREY}}) -- EN: "Tick species for the breeding programme on th..."
    end

    -- pastures
    local plist = self.subviews.pastures
    plist.on_width = function(w) self.subviews.prog_head:setText(pasture_head(w)) end
    self.subviews.prog_head:setText(pasture_head(plist.frame_body and plist.frame_body.width))
    local rows = {}
    local pens = all_pastures()
    table.sort(pens, function(a, b) return (a.zone_num or a.id) < (b.zone_num or b.id) end)
    for _, zone in ipairs(pens) do
        table.insert(rows, {zone = zone, make = function(w) return pasture_cells(zone, race, w) end})
    end
    if #rows == 0 then
        table.insert(rows, {cells = {{text = T('prog_no_pastures'), fg = COLOR_GREY}}}) -- EN: "No pastures. Make one in the game's zone view..."
    end
    local sel = selected_pasture()
    self.zone_sel = sel and sel.id or -1
    self.subviews.prog_touch:setText(next(touching_pastures()) and {{text = T('prog_touch_warn'), pen = COLOR_LIGHTRED}} or '') -- EN: "(!) Male and female pastures of one species t..."
    self.subviews.pastures:set_rows(rows, not self.prog_picked and sel and sel.id or nil)
    self.prog_picked = true
    local _, choice = self.subviews.pastures:getSelected()
    self:update_grass_line(choice)
end

function HerdBookWindow:update_grass_line(choice)
    local label = self.subviews.prog_grass
    if not label then return end
    local ok, text, pen = pcall(grass_line, choice and choice.zone)
    label:setText(ok and text and {{text = text, pen = pen}} or '')
end

-- The zone view's pasture changed: mark it and select its row
function HerdBookWindow:onRenderBody(dc)
    if self.subviews.pages:getSelected() == 7 then
        local sel = selected_pasture()
        local id = sel and sel.id or -1
        if id ~= self.zone_sel then
            self.prog_picked = false
            self:refresh_programme()
        end
    end
end

function HerdBookWindow:toggle_option(field, default)
    state[field] = not setting(field, default)
    persist()
    self:refresh_programme()
end

-- c / r / R on the selected pasture
function HerdBookWindow:pasture_action(what)
    local _, choice = self.subviews.pastures:getSelected()
    if not choice or not choice.zone then return end
    if what == 'show' then
        toggle_programme_strip(true, choice.zone)
        center_on_pasture(choice.zone)
    elseif what == 'autoname' then
        if auto_name_pasture(choice.zone, self.prog_race) then self:refresh_programme() end
    else
        rename_pasture(choice.zone, function() self:refresh_programme() end)
    end
end

function HerdBookWindow:set_role(role)
    local _, choice = self.subviews.pastures:getSelected()
    if not choice or not choice.zone then return end
    set_pasture_role(choice.zone.id, role, self.prog_race)
    persist()
    self:refresh_programme()
end

-- Shared by the herd book and the small window: the species chosen
prog_state = prog_state or {}

function HerdBookWindow:sort_programme()
    local race = self.prog_race
    if not race or race == -1 then return end
    local take_placed = not setting('sort_respect', true)
    local ok, moved, stayed, missing = pcall(sort_onto_pastures, herd_animals(race), take_placed)
    local result = self.subviews.prog_result
    if not ok then
        result:setText({{text = T('error_prefix', tostring(moved)), pen = COLOR_LIGHTRED}}) -- EN: "Error: %s"
        return
    end
    persist()
    local text = {{text = T('prog_sorted', moved, stayed), pen = COLOR_LIGHTCYAN}} -- EN: "%d moved, %d already on a pasture of their sex."
    if (missing.f or 0) > 0 then table.insert(text, {text = '  ' .. T('prog_missing_f', missing.f), pen = COLOR_YELLOW}) end -- EN: "No female pasture: %d stay."
    if (missing.m or 0) > 0 then table.insert(text, {text = '  ' .. T('prog_missing_m', missing.m), pen = COLOR_YELLOW}) end -- EN: "No male pasture: %d stay."
    result:setText(text)
    self:refresh_programme()
end

-- O: the species' animals in breeding boxes go back to the pastures of
-- their sex (asks first)
function HerdBookWindow:empty_breeding_boxes()
    local race = self.prog_race
    if not race or race == -1 then return end
    local list, stay = breeding_box_animals(race)
    local result = self.subviews.prog_result
    if #list == 0 then
        result:setText({{text = T('prog_boxes_empty', stay), pen = COLOR_GREY}}) -- EN: "No animals of this species in breeding boxes..."
        return
    end
    ask_choice(T('pasture_title'), T('prog_out_ask', #list, species_title(race, true)) -- EN: "Pasture" | "Move %d %s out of the breeding boxes onto the..."
        .. (stay > 0 and ' ' .. T('prog_out_brooding', stay) or ''), COLOR_WHITE, { -- EN: "%d brooding mother(s) stay with the eggs."
        {key = 'SELECT', text = T('prog_out_yes'), fn = function() -- EN: "yes, move them"
            local ok, moved, _, missing = pcall(sort_onto_pastures, list, true, true)
            if not ok then
                result:setText({{text = T('error_prefix', tostring(moved)), pen = COLOR_LIGHTRED}}) -- EN: "Error: %s"
                return
            end
            persist()
            local text = {{text = T('prog_out_done', moved), pen = COLOR_LIGHTCYAN}} -- EN: "%d moved out of the breeding boxes."
            if stay > 0 then table.insert(text, {text = '  ' .. T('prog_out_brooding', stay), pen = COLOR_YELLOW}) end -- EN: "%d brooding mother(s) stay with the eggs."
            if (missing.f or 0) > 0 then table.insert(text, {text = '  ' .. T('prog_missing_f', missing.f), pen = COLOR_YELLOW}) end -- EN: "No female pasture: %d stay."
            if (missing.m or 0) > 0 then table.insert(text, {text = '  ' .. T('prog_missing_m', missing.m), pen = COLOR_YELLOW}) end -- EN: "No male pasture: %d stay."
            result:setText(text)
            self:refresh_programme()
        end}})
end

-- Star colours with their names and how many animals of the fort carry them
function HerdBookWindow:refresh_stars()
    local count = {}
    for _, u in ipairs(herd_animals()) do
        local star = favourite_of(u.id)
        if star then count[star] = (count[star] or 0) + 1 end
    end
    local choices = {}
    for _, color in ipairs(FAV_COLORS) do
        table.insert(choices, {color = color, text = {
            {text = FAV_GLYPH .. ' ', pen = color},
            {text = pad(favourite_name(color), 30), pen = COLOR_WHITE},
            {text = T('hb_star_count', count[color] or 0), pen = COLOR_GREY}}}) -- EN: "%d animals"
    end
    local list = self.subviews.stars
    local selected = list:getSelected()
    list:setChoices(choices, selected)
end

-- All animals with this star, of every species
function HerdBookWindow:show_star(color)
    self.color_filter = nil
    self.race = 'all'
    self.star = color
    self.subviews.star_filter:setOption(color)
    self:set_page(2)
end

function HerdBookWindow:rename_star()
    local _, choice = self.subviews.stars:getSelected()
    if not choice then return end
    local color = choice.color
    input_prompt(T('hb_rename_title'), -- EN: "Star colour"
        {{text = FAV_GLYPH .. ' ', pen = color}, {text = T('hb_rename_prompt'), pen = COLOR_GREY}}, -- EN: "New name (empty = default name):"
        nil, favourite_name(color), function(text)
            rename_favourite(color, text)
            self:refresh_stars()
        end, nil, 40)
end

function HerdBookWindow:show_species(race)
    self.color_filter = nil
    self.race = race
    -- the species is also selected on the first tab, so the other tabs
    -- (Programme, Colours ...) open at it too
    if type(race) == 'number' then
        local list = self.subviews.species
        if #list:getChoices() <= 1 then pcall(self.refresh_species, self) end
        for i, c in ipairs(list:getChoices()) do
            if c.race == race then list:setSelected(i) break end
        end
        self.cat_race = race
    end
    self:set_page(2)
end

function HerdBookWindow:refresh_species()
    self.subviews.species_head:setText({{text = (' '):rep(ICON_W + 2) .. '  ' .. pad(T('hb_col_prog'), 4) -- EN: "Pr."
        .. pad(T('hb_col_species'), 20) -- EN: "Species"
        .. rpad(GLYPH.female, 5) .. rpad(GLYPH.male, 5) .. rpad(T('hb_col_young'), 8) -- EN: "Young"
        .. rpad(T('hb_col_total'), 10) .. '  ' .. T('hb_col_state'), pen = COLOR_YELLOW}}) -- EN: "All/cap" | "Breeding"
    local choices = {}
    for _, row in ipairs(herd_species()) do
        local state_text, state_pen
        local cap = species_cap(row.race)
        if row.adults + row.young >= cap then   -- young count too (see GAME_CAP)
            state_text, state_pen = T('warn_species_limit'), COLOR_LIGHTRED -- EN: "species limit reached"
        elseif row.young > 0.75 * (row.adults + row.young) then
            state_text, state_pen = T('warn_too_many_young'), COLOR_LIGHTRED -- EN: "too many young"
        elseif row.females > 0 and row.males > 0 then
            state_text, state_pen = T('hb_pair_possible'), COLOR_LIGHTGREEN -- EN: "pair possible"
        else
            state_text, state_pen = T('hb_no_pair'), COLOR_GREY -- EN: "no pair"
        end
        local graphics = dfhack.screen.inGraphicsMode() and species_picture(row.race) > 0
        table.insert(choices, {race = row.race, search_key = row.name, text = {NEWLINE,
            graphics and ' ' or species_icon(row.race), ' ',
            in_programme(row.race) and {text = '[x] ', pen = COLOR_LIGHTGREEN} or {text = '[ ] ', pen = COLOR_GREY},
            {text = pad(to_cp437(row.name), 20), pen = COLOR_WHITE},
            {text = rpad(row.females, 5), pen = COLOR_LIGHTMAGENTA},
            {text = rpad(row.males, 5), pen = COLOR_LIGHTCYAN},
            {text = rpad(row.young, 8)},
            -- all animals of the species against the cap (the game counts young too)
            -- (white: the species has its own cap; a click on it changes it)
            {text = rpad((row.adults + row.young) .. '/' .. cap, 10), pen = row.adults + row.young >= 0.9 * cap and COLOR_YELLOW
                or species_cap_own(row.race) and COLOR_WHITE or nil},
            '  ', {text = state_text, pen = state_pen}}})
    end
    if #choices == 0 then
        table.insert(choices, {text = {{text = T('hb_none'), pen = COLOR_GREY}}}) -- EN: "No animals in the fortress."
    end
    self.subviews.species:setChoices(choices)
end

-- The cap of the selected species: its own, or the setting for all
SPECIES_CAPS = {100, 200, 500, 1000}   -- 50 is the game's own (default)
function HerdBookWindow:ask_species_cap(idx)
    local list = self.subviews.species
    local choice = list:getChoices()[idx or list:getSelected() or 0]
    if not choice or not choice.race then return end
    local race = choice.race
    local name = species_title(race, true)
    local own = species_cap_own(race)
    local general = tonumber(state.obergrenze) or DEFAULTS.pop_cap
    local options = {{key = 'CUSTOM_D', text = T('cap_choice_default', general), fn = function() -- EN: "default (%d)"
        set_species_cap(race, nil)
        persist()
        self:refresh_species()
    end}}
    for i, n in ipairs(SPECIES_CAPS) do
        table.insert(options, {key = ('STRING_A%03d'):format(48 + i), text = tostring(n), fn = function()   -- keys 1 to 4
            local before = species_cap(race)
            set_species_cap(race, n)
            persist()
            self:refresh_species()
            if n > before then
                ask_choice(T('cap_title'), T('cap_raised', species_title(race, false), n), COLOR_YELLOW, -- EN: "Species cap" | "%s cap raised to %d. Warning: Keep an eye on..."
                    {{key = 'SELECT', text = T('input_ok'), fn = function() end}}, true) -- EN: "OK"
            end
        end})
    end
    ask_choice(T('cap_title'), T(own and 'cap_question_own' or 'cap_question', name, species_cap(race)), COLOR_WHITE, options) -- EN: "Species cap"
end

-- Ticks or unticks the selected species for the breeding programme
function HerdBookWindow:toggle_programme(idx)
    local list = self.subviews.species
    local choice = list:getChoices()[idx or list:getSelected() or 0]
    if not choice or not choice.race then return end
    local now_on = not in_programme(choice.race)
    set_programme(choice.race, now_on)
    -- with nicknames on, its animals get theirs at once, founders too
    if now_on and nicknames_for(choice.race) then
        local ok, err = pcall(backfill_nicknames, choice.race)
        if not ok then dfhack.printerr('bloodlines: nicknames: ' .. tostring(err)) end
    end
    persist()
    if now_on and not auto_sort_on(choice.race) and not state.no_auto_ask then self:ask_auto_sort(choice.race) end
    -- the list keeps its scroll position and the ticked row stays selected
    local top = list.page_top
    self:refresh_species()
    list:setSelected(idx or list:getSelected())
    list.page_top = math.max(1, math.min(top or 1, #list:getChoices()))
    list:setSelected(list:getSelected())   -- page_top adjusted only if the row is off screen
end

-- After a tick: separate the young automatically? Yes leads to the
-- Programme tab and, without pastures for the species, to a hint on them.
function HerdBookWindow:ask_auto_sort(race)
    local name = species_title(race, true)
    ask_choice(T('hb_tab_programme'), T('prog_ask_auto', name), COLOR_WHITE, { -- EN: "Programme" | "Separate the young of %s from their parents a..."
        {key = 'SELECT', text = T('prog_ask_yes'), fn = function() -- EN: "yes"
            set_auto_sort(race, true)
            persist()
            self.prog_race, self.keep_prog = race, true
            self:set_page(7)
            local has = {}
            for _, zone in ipairs(all_pastures()) do
                local role = pasture_role(zone.id)
                if (role == 'm' or role == 'f') and pasture_for_species(zone, race) then has[role] = true end
            end
            if not (has.m and has.f) then
                ask_choice(T('hb_tab_programme'), T('prog_ask_pastures', name), COLOR_WHITE, { -- EN: "Programme" | "Now mark pastures for %s: one for the males (..."
                    {key = 'SELECT', text = T('prog_ask_small'), fn = function() toggle_programme_strip(true) end}}) -- EN: "small window (pick pastures on the map)"
            end
        end},
        {key = 'CUSTOM_N', text = T('prog_ask_no'), fn = function() end}, -- EN: "no"
        {key = 'CUSTOM_D', text = T('prog_ask_never'), fn = function() state.no_auto_ask = true persist() end}}) -- EN: "no, don't ask again"
end

function HerdBookWindow:refresh_animals()
    local all = self.race == 'all'
    local cr = self.race and not all and df.global.world.raws.creatures.all[self.race]
    if not cr and not all then
        self.subviews.animals_title:setText({{text = T('hb_pick_species'), pen = COLOR_GREY}}) -- EN: "Pick a species on the first tab."
        self.subviews.animals:setChoices({})
        self.subviews.animals_head:setText('')
        return
    end
    if all then
        local title = {{text = T('hb_all_species'), pen = COLOR_WHITE}} -- EN: "All species"
        if self.star ~= 'all' and self.star ~= 'any' then
            table.insert(title, {text = '  ' .. FAV_GLYPH .. ' ', pen = self.star})
            table.insert(title, {text = favourite_name(self.star), pen = COLOR_WHITE})
        end
        self.subviews.animals_title:setText(title)
    else
        local name = cr.name[1]
        local title = {species_icon(self.race), ' ',
            {text = to_cp437(name:sub(1, 1):upper() .. name:sub(2)), pen = COLOR_WHITE}}
        local cf = self.color_filter
        if cf then
            table.insert(title, {text = '   ' .. cf.part .. ': ', pen = COLOR_GREY})
            append(title, (pattern_swatches(cf.pattern)))
            table.insert(title, {text = ' ' .. cf.name, pen = COLOR_WHITE})
        end
        self.subviews.animals_title:setText(title)
    end
    -- column heads; a click sorts by the column, a second click turns it round
    local key_now, desc = self.sort_key or 'name', self.sort_desc
    local arrow = desc and '\31' or '\30'
    -- the attributes head sits in the free right part of the name column (it has no values of its own)
    local name_w = self.name_w or 24
    local attrs_w, traits_w = 14, 12
    local cols = {{'name', T('hb_col_name'), math.max(6, name_w - attrs_w - traits_w)}, -- EN: "Name"
        {'traits', T('hb_col_traits'), traits_w}, {'attrs', T('hb_col_attrs'), attrs_w}, -- EN: "Traits" | "Attributes"
        {'sex', T('hb_col_sex'), 8}, {'age', T('hb_col_age'), 8}, {'line', T('hb_col_line'), 12},
        {'state', T('hb_col_state'), 16}} -- EN: "Breeding"
    local sort_by = T('hb_sort_by'):sub(1, ICON_W + 3) -- EN: "Sort by:"
    local head, x = {{text = pad(sort_by, ICON_W + 4), pen = COLOR_GREY}}, ICON_W + 4
    self.head_cols = {}
    for _, c in ipairs(cols) do
        local label = c[2] .. (c[1] == key_now and (' ' .. arrow) or '')
        table.insert(head, {text = pad(label, c[3]), pen = c[1] == key_now and COLOR_WHITE or COLOR_YELLOW})
        table.insert(self.head_cols, {key = c[1], x1 = x, x2 = x + c[3] - 1})
        x = x + c[3]
    end
    self.subviews.animals_head:setText(head)
    local rows = {}
    for _, u in ipairs(herd_animals(not all and self.race or nil)) do
        local female, adult = dfhack.units.isFemale(u), dfhack.units.isAdult(u)
        local star = favourite_of(u.id)
        if (self.sex == 'all' or (self.sex == 'female') == female)
            and (self.age == 'all' or (self.age == 'adult') == adult)
            and (self.star == 'all' or (self.star == 'any' and star) or star == self.star)
            and (not self.color_filter or shows_color(u, self.color_filter)) then
            local has = self.color_filter and shows_color(u, self.color_filter)
            local c = state.children[key(u.id)]
            local line = c and c.mother and ('G' .. generation_of(u.id) .. (c.wurf and (' ' .. c.wurf .. (c.nr or '')) or ''))
                or T('founder') -- EN: "founder"
            local warning = breeding_warning(u)
            local status, status_pen
            if u.flags2.slaughter then status, status_pen = T('hb_marked_butcher'), COLOR_LIGHTRED -- EN: "to butcher"
            elseif marked_for_gelding(u) then status, status_pen = T('hb_marked_geld'), COLOR_YELLOW -- EN: "to geld"
            elseif warning then
                -- short form where the full text does not fit the column
                status, status_pen = T(ENGLISH['hb_' .. warning] and ('hb_' .. warning) or warning), COLOR_LIGHTRED
            elseif female and u.pregnancy_timer > 0 then status, status_pen = preg_word(u), COLOR_LIGHTCYAN
            elseif can_breed(u) then status, status_pen = T('hb_ready'), COLOR_LIGHTGREEN -- EN: "ready"
            else status, status_pen = '', nil end
            local uname = dfhack.units.getReadableName(u)
            local second = note_of(u.id) or ''
            if has == 'carries' then
                second = T('cat_carries_hidden') .. (second ~= '' and ('  ' .. second) or '') -- EN: "carries it hidden"
            end
            local gen = c and c.mother and generation_of(u.id) or 0
            table.insert(rows, {id = u.id, race = u.race, search_key = uname,
                group = has == 'carries' and 1 or 0,
                keys = {name = uname:lower(), sex = female and 0 or 1, age = dfhack.units.getAge(u, true) or 0,
                    line = string.format('%04d%s%04d', gen, c and c.wurf or '', c and c.nr or 0),
                    state = status or '', attrs = key_now == 'attrs' and average_attribute(u) or 0,
                    traits = key_now == 'traits' and trait_score(u) or 0}, text = {
                NEWLINE, {text = FAV_GLYPH, pen = star or COLOR_DARKGREY}, ' ',
                {text = pad(uname, (self.name_w or 24) - 1) .. ' ', pen = COLOR_WHITE},
                {text = pad(female and GLYPH.female or GLYPH.male, 8), pen = female and COLOR_LIGHTMAGENTA or COLOR_LIGHTCYAN},
                {text = pad(adult and T('hb_adult') or T('hb_young_one'), 8)}, -- EN: "adult" | "young"
                {text = pad(line, 12), pen = COLOR_GREY},
                {text = status, pen = status_pen},
                NEWLINE, {text = '  ' .. second, pen = COLOR_LIGHTCYAN}}})
        end
    end
    table.sort(rows, function(a, b)
        if a.group ~= b.group then return a.group < b.group end
        local va, vb = a.keys[key_now], b.keys[key_now]
        if va ~= vb then
            if desc then return va > vb else return va < vb end
        end
        return a.keys.name < b.keys.name
    end)
    if #rows == 0 then table.insert(rows, {text = {{text = T('hb_no_match'), pen = COLOR_GREY}}}) end -- EN: "No animal matches the filters."
    local list = self.subviews.animals
    local _, was = list:getSelected()
    local top = list.page_top
    list:setChoices(rows)
    -- the same animal stays selected, the list keeps its scroll position
    if was and was.id then
        for i, r in ipairs(rows) do if r.id == was.id then list:setSelected(i) end end
    end
    local sel = list:getSelected()
    if self.sort_changed then
        -- a new sort order starts at the top of the list
        self.sort_changed = nil
        list:setSelected(1)
        list.page_top = 1
    elseif top and sel and sel >= top and sel < top + (list.page_size or 1) then
        list.page_top = math.max(1, math.min(top, math.max(1, #rows - (list.page_size or 1) + 1)))
    end
end

-- Planned pairs: both animals, whether both are still there, pregnancy and
-- pasture
function HerdBookWindow:refresh_pairs()
    self.subviews.pairs_head:setText({{text = (' '):rep(ICON_W + 2) .. '  ' .. T('hb_pairs_head'), pen = COLOR_YELLOW}}) -- EN: "Female and her state, male and the inbreeding..."
    local choices = {}
    for _, pair in ipairs(state.paare or {}) do
        local f, m = df.unit.find(pair.w), df.unit.find(pair.m)
        local here = f and m and dfhack.units.isActive(f) and dfhack.units.isActive(m)
            and not dfhack.units.isDead(f) and not dfhack.units.isDead(m)
        local status, pen
        local others, others_pen = 0, COLOR_YELLOW
        local zone = here and pasture_of(f) and df.building.find(pasture_of(f)) or nil
        if zone then
            -- other animals on the female's pasture: young, other species or
            -- other females (yellow), or a male that could father her young
            -- (red; another female, e.g. of a shared male's second pair, is no
            -- threat)
            for _, uid in ipairs(zone and zone.assigned_units or {}) do
                if uid ~= f.id and uid ~= m.id then
                    others = others + 1
                    local o = df.unit.find(uid)
                    if o and o.race == f.race and not dfhack.units.isDead(o) and dfhack.units.isMale(o) and can_breed(o) then
                        others_pen = COLOR_LIGHTRED
                    end
                end
            end
        end
        -- where the two are: always shown, also while she is pregnant
        local together = here and pasture_of(f) and pasture_of(f) == pasture_of(m)
        if not here then status, pen = T('pair_gone'), COLOR_GREY -- EN: "one is gone"
        elseif together then status, pen = T('pair_together'), COLOR_LIGHTGREEN -- EN: "same pasture"
        -- apart because one of them stands with the partner of another pair
        elseif with_other_pair(m, f.id) then status, pen = T('pair_apart_he'), COLOR_YELLOW -- EN: "he is with another pair"
        elseif with_other_pair(f, m.id) then status, pen = T('pair_apart_she'), COLOR_YELLOW -- EN: "she is with another pair"
        else status, pen = T('pair_apart'), COLOR_YELLOW end -- EN: "not on one pasture"
        if not together then others = 0 end
        local suffix = others > 0 and T('pair_others', others) or '' -- EN: ", +%d others"
        if others > 0 then pen = others_pen end
        -- pregnant / fertilized: green if the father is the male of the pair,
        -- red if another male, cyan if the father is not known
        local preg, preg_pen = '', nil
        if f and not dfhack.units.isDead(f) and f.pregnancy_timer > 0 then
            local rec = state.pregnancies[key(f.id)]
            local father = rec and rec.father
            if not father then
                -- the game keeps the father as historical figure, not as unit
                local hf = df.historical_figure.find(f.pregnancy_spouse)
                father = hf and hf.unit_id or -1
            end
            if father == pair.m then preg, preg_pen = preg_word(f), COLOR_LIGHTGREEN
            elseif father and father >= 0 then preg, preg_pen = T('pair_preg_other', preg_word(f)), COLOR_LIGHTRED -- EN: "%s by another male"
            else preg, preg_pen = preg_word(f), COLOR_LIGHTCYAN end
        end
        -- young animals cannot breed yet: said before the pregnancy and note
        local f_young = f and not dfhack.units.isDead(f) and not dfhack.units.isAdult(f)
        local m_young = m and not dfhack.units.isDead(m) and not dfhack.units.isAdult(m)
        if f_young or m_young then
            preg = T(f_young and m_young and 'pair_young_both' or f_young and 'pair_young_female' or 'pair_young_male')
            preg_pen = COLOR_YELLOW
        end
        -- egg layers together on a pasture: is there a nest box for her?
        local nest, nest_pen = '', nil
        if together and zone and f and df.creature_raw.find(f.race).caste[f.caste].flags.LAYS_EGGS then
            local boxes, layers = pasture_nest_boxes(zone, f.id)
            if boxes == 0 then nest, nest_pen = T('pair_no_nest'), COLOR_LIGHTRED -- EN: "no nest box"
            elseif boxes < layers + 1 then nest, nest_pen = T('pair_few_nest'), COLOR_YELLOW end -- EN: "too few nest boxes"
        end
        local note = pair.note or ''
        local coi = inbreeding_coefficient(pair.w, pair.m)
        -- an animal in more than one pair: its name yellow, the count after
        -- the inbreeding (it can only stand on one pasture at a time)
        local f_pairs, m_pairs = pairs_of(pair.w), pairs_of(pair.m)
        local shared = math.max(f_pairs, m_pairs)
        -- three lines beside the picture: names, place and inbreeding,
        -- pregnancy and note; the fourth line is the gap to the next pair
        table.insert(choices, {pair = pair, race = f and f.race or m and m.race, text = {
            {text = GLYPH.female .. ' ', pen = COLOR_LIGHTMAGENTA},
            {text = pad(f and dfhack.units.getReadableName(f) or '?', (self.pair_name_w or 26) - 1) .. ' ',
                pen = f_pairs > 1 and COLOR_YELLOW or COLOR_WHITE},
            {text = GLYPH.male .. ' ', pen = COLOR_LIGHTCYAN},
            {text = pad(m and dfhack.units.getReadableName(m) or '?', (self.pair_name_w or 26) - 1) .. ' ',
                pen = m_pairs > 1 and COLOR_YELLOW or COLOR_WHITE},
            NEWLINE, {text = '  ' .. status, pen = pen},
            {text = pad(suffix, math.max(0, (self.pair_name_w or 26) - #status)), pen = others_pen},
            {text = '  ' .. T('pair_coi', decimal(coi * 100, 1)), pen = coi > 0 and COLOR_YELLOW or COLOR_GREY}, -- EN: "Inbreeding of the young: %s%%"
            {text = shared > 1 and '  ' .. T('pair_in_pairs', shared) or '', pen = COLOR_YELLOW}, -- EN: "%d pairs"
            NEWLINE, {text = '  ' .. preg, pen = preg_pen},
            {text = (preg ~= '' and nest ~= '' and '  ' or '') .. nest, pen = nest_pen},
            {text = ((preg ~= '' or nest ~= '') and note ~= '' and '  ' or '') .. note, pen = COLOR_LIGHTCYAN},
            NEWLINE}})
    end
    if #choices == 0 then table.insert(choices, {text = {NEWLINE, {text = T('hb_no_pairs'), pen = COLOR_GREY}}}) end -- EN: "No pairs yet. Press p on an animal to find a..."
    self.subviews.pairs:setChoices(choices)
end

-- removed pairs are kept (state.paare_weg, newest last, at most 10), so that
-- u can bring them back
function HerdBookWindow:remove_pair()
    local _, choice = self.subviews.pairs:getSelected()
    if not choice or not choice.pair then return end
    for i, pair in ipairs(state.paare or {}) do
        if pair == choice.pair then
            table.remove(state.paare, i)
            state.paare_weg = state.paare_weg or {}
            table.insert(state.paare_weg, {w = pair.w, m = pair.m, pos = i})
            while #state.paare_weg > 10 do table.remove(state.paare_weg, 1) end
            break
        end
    end
    persist()
    self:refresh_pairs()
end

function HerdBookWindow:undo_remove()
    local gone = state.paare_weg or {}
    local last = table.remove(gone)
    if not last then return end
    state.paare = state.paare or {}
    table.insert(state.paare, math.min(last.pos or #state.paare + 1, #state.paare + 1), {w = last.w, m = last.m})
    persist()
    self:refresh_pairs()
end

-------------------------------------------------------------------------------
-- Colour catalogue (herd book, last tab): every colour a species can have per
-- body part, how often it shows, and how many of the fort's animals show or
-- carry it

-- Groups of castes with the same colour lists (most species: one group; the
-- peafowl: hen and peacock): {castes = {index = true}, label}
function catalogue_castes(race)
    local cr = df.creature_raw.find(race)
    local groups, by_sig = {}, {}
    if not cr then return groups end
    for ci, caste in ipairs(cr.caste) do
        local sig = {}
        for _, mod in ipairs(caste.color_modifiers) do
            local ids = {}
            for _, pid in ipairs(mod.pattern_index) do table.insert(ids, pid) end
            table.insert(sig, mod.part .. ':' .. table.concat(ids, ','))
        end
        sig = table.concat(sig, ';')
        local group = by_sig[sig]
        if not group then
            group = {castes = {}, first = ci, female = false, male = false}
            by_sig[sig] = group
            table.insert(groups, group)
        end
        group.castes[ci] = true
        if caste.sex == 0 then group.female = true elseif caste.sex == 1 then group.male = true end
    end
    for _, group in ipairs(groups) do
        group.label = group.female and not group.male and GLYPH.female
            or group.male and not group.female and GLYPH.male or T('hb_all') -- EN: "all"
    end
    return groups
end

-- How often each colour of a body part shows in a random animal, from the
-- weights in the raws and the way two colours decide (vanilla: of the two
-- colours an animal carries, the one earlier in the list shows)
function color_frequencies(mod)
    local n = #mod.pattern_index
    local w, total = {}, 0
    for j = 0, n - 1 do
        w[j] = math.max(0, j < #mod.pattern_frequency and mod.pattern_frequency[j] or 0)
        total = total + w[j]
    end
    local p = {}
    if total <= 0 then return p end
    for j = 0, n - 1 do w[j] = w[j] / total end
    if mod.genetic_model == df.genetic_model_type.DOMINANT_LESS then
        local from = 1   -- share of colours at this place of the list or later
        for j = 0, n - 1 do
            local after = math.max(0, from - w[j])
            p[j] = from * from - after * after
            from = after
        end
    elseif mod.genetic_model == df.genetic_model_type.DOMINANT_MORE then
        local upto = 0
        for j = 0, n - 1 do
            local next_ = upto + w[j]
            p[j] = next_ * next_ - upto * upto
            upto = next_
        end
    else
        for j = 0, n - 1 do p[j] = w[j] end
    end
    return p
end

-- The hidden colour (index in the body part's list) an animal is known to
-- carry: from the genes with an Expert keeper, from its offspring with a
-- Proficient one
function hidden_color_index(u, zone)
    local caste = caste_of(u)
    local mod = caste and caste.color_modifiers[zone]
    if not mod then return nil end
    local knowledge = knowledge_level()
    local ok, index = pcall(function()
        local shown = u.appearance.colors[zone]
        local genes = u.appearance.genes.colors
        if knowledge >= 2 and mod.genetic_model ~= df.genetic_model_type.NONE
            and mod.genetic_index >= 0 and mod.genetic_index + 1 < #genes then
            local a, b = genes[mod.genetic_index], genes[mod.genetic_index + 1]
            local other = (a == shown) and b or a
            if a ~= b and other ~= shown then return other end
        elseif knowledge >= 1 then
            local pid = ((state.traeger or {})[key(u.id)] or {})[tostring(zone)]
            for j = 0, #mod.pattern_index - 1 do
                if pid and mod.pattern_index[j] == pid and j ~= shown then return j end
            end
        end
    end)
    return ok and index or nil
end

-- 'shows' or 'carries' when the animal has the colour {race, zone, index} of
-- the filter, else nil
function shows_color(u, filter)
    if u.race ~= filter.race then return nil end
    local ok, shown = pcall(function() return u.appearance.colors[filter.zone] end)
    if ok and shown == filter.index then return 'shows' end
    if hidden_color_index(u, filter.zone) == filter.index then return 'carries' end
    return nil
end

RARITY_STEPS = {{1, 'cat_common', COLOR_GREY}, {0.5, 'cat_uncommon', COLOR_WHITE},
    {0.15, 'cat_rare', COLOR_YELLOW}, {0, 'cat_very_rare', COLOR_LIGHTMAGENTA}}

-- rarity word and pen: the share compared with an even share of all colours
-- of the body part (at least an even share = common)
function rarity_of(p, n)
    if n <= 1 then return T('cat_only'), COLOR_GREY end -- EN: "only colour"
    local ratio = p * n
    for _, step in ipairs(RARITY_STEPS) do
        if ratio >= step[1] - 1e-9 then return T(step[2]), step[3] end
    end
end

function HerdBookWindow:show_catalogue(race, caste, zone)
    self.cat_race, self.cat_caste_of, self.cat_zone = race, caste, zone or 0
    self:set_page(5)
end

function HerdBookWindow:refresh_colors()
    local v = self.subviews
    -- species: the fort's breeding species and the one asked for
    local options, have = {}, {}
    for _, row in ipairs(herd_species()) do
        table.insert(options, {label = to_cp437(row.name), value = row.race})
        have[row.race] = true
    end
    local race = self.cat_race
    if not race and type(self.race) == 'number' then race = self.race end
    if race and race >= 0 and not have[race] then
        local cr = df.creature_raw.find(race)
        if cr then
            local name = cr.name[1]
            table.insert(options, 1, {label = to_cp437(name:sub(1, 1):upper() .. name:sub(2)), value = race})
            have[race] = true
        end
    end
    if not (race and have[race]) then race = options[1] and options[1].value end
    v.colors:setChoices({})
    v.cat_head:setText('')
    if not race then
        v.cat_species.options = {{label = '-', value = -1}}
        v.cat_species:setOption(-1)
        v.colors:setChoices({{text = {{text = T('hb_none'), pen = COLOR_GREY}}}}) -- EN: "No animals in the fortress."
        return
    end
    self.cat_race = race
    v.cat_species.options = options
    v.cat_species:setOption(race)

    -- caste group (only shown when the sexes differ in colour)
    local groups = catalogue_castes(race)
    local caste_options = {}
    for gi, group in ipairs(groups) do
        table.insert(caste_options, {label = group.label, value = gi})
        if self.cat_caste_of and group.castes[self.cat_caste_of] then self.cat_caste = gi end
    end
    self.cat_caste_of = nil
    if not groups[self.cat_caste or 0] then self.cat_caste = 1 end
    v.cat_sex.visible = #groups > 1
    if #caste_options == 0 then caste_options = {{label = '-', value = 1}} end
    v.cat_sex.options = caste_options
    v.cat_sex:setOption(self.cat_caste)
    local group = groups[self.cat_caste]
    local cr = df.creature_raw.find(race)
    local caste = group and cr.caste[group.first]
    local mods = caste and caste.color_modifiers
    if not mods or #mods == 0 then
        v.cat_zone.options = {{label = '-', value = 0}}
        v.cat_zone:setOption(0)
        v.colors:setChoices({{text = {{text = T('cat_none'), pen = COLOR_GREY}}}}) -- EN: "This species has no colours in its raws."
        return
    end

    -- body part
    local zone_options = {}
    for i, mod in ipairs(mods) do
        table.insert(zone_options, {label = raw_word('part_', mod.part) .. ' (' .. (i + 1) .. '/' .. #mods .. ')', value = i})
    end
    if (self.cat_zone or 0) >= #mods then self.cat_zone = 0 end
    local zone = self.cat_zone or 0
    v.cat_zone.options = zone_options
    v.cat_zone:setOption(zone)
    local mod = mods[zone]

    -- the fort's animals: who shows which colour, who carries it hidden
    local n = #mod.pattern_index
    local knowledge = knowledge_level()
    local shown, carried = {}, {}
    for _, u in ipairs(herd_animals(race)) do
        if group.castes[u.caste] then
            local ok, j = pcall(function() return u.appearance.colors[zone] end)
            if ok and j then shown[j] = (shown[j] or 0) + 1 end
            local hidden = hidden_color_index(u, zone)
            if hidden then carried[hidden] = (carried[hidden] or 0) + 1 end
        end
    end

    -- an Expert knows every colour of the species and how rare it is; below
    -- that only the colours the fort's animals show (or are known to carry)
    -- are listed, ordered by how many have them
    local expert = knowledge >= 2 or setting('catalog', DEFAULTS.catalog) == 'always'
    local freq = color_frequencies(mod)
    local part = raw_word('part_', mod.part)
    local rows = {}
    for j = 0, n - 1 do
        if not expert and not shown[j] and not carried[j] then goto continue end
        local pid = mod.pattern_index[j]
        local p = expert and (freq[j] or 0) or ((shown[j] or 0) + (carried[j] or 0))
        local name = color_name(pid)
        local text = {}
        local swatches, width = pattern_swatches(pid)
        append(text, swatches)
        table.insert(text, (' '):rep(math.max(1, 7 - width)))
        table.insert(text, {text = pad(name, 27) .. ' ', pen = COLOR_WHITE})
        if expert then
            local word, pen = rarity_of(p, n)
            local percent = p * 100 < 0.1 and '<0.1%' or (decimal(p * 100, 1) .. '%')
            table.insert(text, {text = rpad(percent, 7) .. '  ', pen = pen})
            table.insert(text, {text = pad(word, 13), pen = pen})
        end
        table.insert(text, {text = rpad(shown[j] or '-', 6), pen = shown[j] and COLOR_LIGHTGREEN or COLOR_DARKGREY})
        if knowledge >= 1 then
            table.insert(text, {text = rpad(carried[j] or '-', 8), pen = carried[j] and COLOR_LIGHTCYAN or COLOR_DARKGREY})
        end
        table.insert(rows, {text = text, p = p, j = j, name = name, search_key = name,
            filter = {race = race, zone = zone, index = j, pattern = pid, name = name, part = part}})
        ::continue::
    end
    local order = v.cat_order:getOptionValue()
    table.sort(rows, function(a, b)
        if order == 'name' then return a.name < b.name end
        if a.p ~= b.p then
            if order == 'rare' then return a.p < b.p end
            return a.p > b.p
        end
        return a.j < b.j
    end)
    local head = (' '):rep(7) .. pad(T('cat_col_color'), 28) -- EN: "Colour"
    if expert then
        head = head .. rpad(T('cat_col_freq'), 7) .. '  ' .. pad(T('cat_col_rarity'), 13) -- EN: "Freq." | "Rarity"
    end
    head = head .. rpad(T('cat_col_fort'), 6) -- EN: "Fort"
    if knowledge >= 1 then head = head .. rpad(T('cat_col_carriers'), 8) end -- EN: "Carry"
    v.cat_head:setText({{text = head, pen = COLOR_YELLOW}})
    if #rows == 0 then
        table.insert(rows, {text = {{text = T('cat_none_in_fort'), pen = COLOR_GREY}}}) -- EN: "None of the fort's animals has a colour here..."
    end
    v.cat_help:setText({
        expert and {text = T('cat_help_freq'), pen = COLOR_GREY} -- EN: "Freq.: share of random animals of the species..."
            or {text = T('cat_locked', skill_name(SKILL_FOR_GENES)), pen = COLOR_DARKGREY}, NEWLINE, -- EN: "All colours of the species and their rarity n..."
        {text = T('cat_help_enter'), pen = COLOR_GREY}}) -- EN: "Enter: the fort's animals showing or carrying..."
    v.colors:setChoices(rows)
    self:updateLayout()
end

-- the fort's animals of this species that show the colour
function HerdBookWindow:show_color(choice)
    if not choice or not choice.filter then return end
    self.race = choice.filter.race
    self.star = 'all'
    self.subviews.star_filter:setOption('all')
    self.color_filter = choice.filter
    self:set_page(2)
end

-- herd book opened at the colour catalogue of an animal's species
function open_colour_catalogue(u)
    open_herdbook()
    local book = herdbook_screen and herdbook_screen.subviews.book
    if book then book:show_catalogue(u.race, u.caste, 0) end
end

-------------------------------------------------------------------------------
-- Offspring (herd book, last tab): all recorded young of one animal, by
-- litter, with the other parent of each litter (half siblings show as
-- litters with different partners). Opened with o in the details window or
-- on the animals tab.

-- remember: the animal shown before can be reached with b
function HerdBookWindow:show_offspring(id, select_id, remember)
    self.off_history = self.off_history or {}
    if remember and self.off_parent then
        local _, choice = self.subviews.offspring:getSelected()
        table.insert(self.off_history, {id = self.off_parent, select = choice and choice.id})
    end
    self.off_parent, self.off_select = id, select_id
    self:set_page(6)
end

-- Opening the Offspring tab shows the young of the animal with the ► on the
-- Animals tab. While that stays the same, the tab keeps where you went in it.
function HerdBookWindow:offspring_from_animals()
    local _, choice = self.subviews.animals:getSelected()
    local id = choice and choice.id
    if not id or id == self.off_taken then return end
    self.off_taken = id
    self.off_parent, self.off_select = id, nil
    self.off_history, self.off_return = {}, nil
end

-- b: the animal shown before, or the tab the list was opened from
function HerdBookWindow:offspring_back()
    local back = table.remove(self.off_history or {})
    if back then
        self:show_offspring(back.id, back.select)
        return
    end
    local ret = self.off_return
    if not ret then return end
    self.off_return = nil
    self:set_page(ret.page)
    local list = ret.page == 2 and self.subviews.animals
    if list and ret.select then
        for i, choice in ipairs(list:getChoices()) do
            if choice.id == ret.select then list:setSelected(i) break end
        end
    end
end

-- short name: the nickname alone, else the readable name, else what the mod
-- recorded
function short_name(id, recorded)
    local u = id and id ~= -1 and df.unit.find(id)
    if u then
        local nick = u.name.nickname
        return nick ~= '' and nick or dfhack.units.getReadableName(u)
    end
    return recorded or T('ped_unknown') -- EN: "unknown"
end

function HerdBookWindow:refresh_offspring()
    local v = self.subviews
    local id = self.off_parent
    if not id then
        v.off_head:setText({{text = T('off_pick'), pen = COLOR_GREY}}) -- EN: "Pick an animal on the Animals tab and press o..."
        v.offspring:setChoices({})
        return
    end
    local parent = df.unit.find(id)
    -- the young, grouped by litter (mother and litter letter)
    local litters, by_key, total, here = {}, {}, 0, 0
    for k, c in pairs(state.children) do
        if c.mother == id or c.father == id then
            local kid = tonumber(k)
            local lk = tostring(c.mother) .. ':' .. (c.wurf or ('#' .. k))
            local litter = by_key[lk]
            if not litter then
                litter = {mother = c.mother, father = c.father, mname = c.mname, fname = c.fname,
                    wurf = c.wurf, young = {}, born = math.huge}
                by_key[lk] = litter
                table.insert(litters, litter)
            end
            local u = df.unit.find(kid)
            if u then
                local t = u.birth_year * 403200 + u.birth_time
                if t < litter.born then litter.born, litter.year, litter.time = t, u.birth_year, u.birth_time end
            end
            table.insert(litter.young, {id = kid, c = c, u = u})
            total = total + 1
            if u and dfhack.units.isActive(u) and not dfhack.units.isDead(u) then here = here + 1 end
        end
    end
    table.sort(litters, function(a, b)
        if a.born ~= b.born then return a.born < b.born end
        return (a.wurf or '') < (b.wurf or '')
    end)
    -- heading: the animal and the counts
    local female = parent and dfhack.units.isFemale(parent)
    local head = {{text = FAV_GLYPH .. ' ', pen = favourite_of(id) or COLOR_DARKGREY},
        {text = parent and dfhack.units.getReadableName(parent) or ('#' .. id), pen = COLOR_WHITE}}
    if parent then
        table.insert(head, {text = ' ' .. (female and GLYPH.female or GLYPH.male),
            pen = female and COLOR_LIGHTMAGENTA or COLOR_LIGHTCYAN})
    end
    table.insert(head, NEWLINE)
    table.insert(head, {text = total > 0 and T('off_head', total, #litters, here) -- EN: "%d young in %d litters, %d of them still here"
        or T('off_none'), pen = COLOR_GREY}) -- EN: "No recorded young."
    v.off_head:setText(head)
    -- egg layers say clutch
    local eggs = false
    local race = parent and parent.race
    if race then
        for _, caste in ipairs(df.creature_raw.find(race).caste) do
            if caste.flags.LAYS_EGGS then eggs = true end
        end
    end
    -- columns: litter, date, partner (takes the free width), count; the
    -- young's sex symbol stands under the partner column
    local heads, partner_count = {}, {}
    local lw, dw, nw = 0, 0, 0
    for _, litter in ipairs(litters) do
        table.sort(litter.young, function(a, b) return (a.c.nr or 0) < (b.c.nr or 0) end)
        local partner_id = litter.mother == id and litter.father or litter.mother
        local partner = litter.mother == id and short_name(litter.father, litter.fname) or short_name(litter.mother, litter.mname)
        local h = {label = T(eggs and 'off_clutch' or 'off_litter', litter.wurf or '?'),
            date = litter.year and df_date(litter.year, litter.time) or '',
            partner = T('off_with', partner), partner_name = partner, count = T('off_count', #litter.young), -- EN: "with %s" | "%d young"
            partner_id = partner_id and partner_id ~= -1 and partner_id or nil}
        if h.partner_id then partner_count[h.partner_id] = (partner_count[h.partner_id] or 0) + 1 end
        heads[litter] = h
        lw, dw, nw = math.max(lw, #h.label), math.max(dw, #h.date), math.max(nw, #h.count)
    end
    local width = (self.body_width or 80) - 4   -- room for the scroll bar
    local pw = math.max(12, width - lw - dw - nw - 7)   -- 7: the arrow column and the gaps
    -- a partner of several litters gets a colour of its own, like repeated
    -- ancestors in the pedigree (yellow stays for the litter lines)
    local pens, used = {}, 0
    local partner_pens = {COLOR_LIGHTRED, COLOR_LIGHTMAGENTA, COLOR_LIGHTCYAN, COLOR_LIGHTGREEN, COLOR_LIGHTBLUE}
    local rows, selected = {}, 1
    for _, litter in ipairs(litters) do
        local h = heads[litter]
        local pen = COLOR_YELLOW
        if h.partner_id and partner_count[h.partner_id] > 1 then
            if not pens[h.partner_id] then
                used = used + 1
                pens[h.partner_id] = partner_pens[(used - 1) % #partner_pens + 1]
            end
            pen = pens[h.partner_id]
        elseif not h.partner_id then
            pen = COLOR_GREY
        end
        -- "with " before the name, any text after it, all within the column
        local s1, e1 = h.partner:find(h.partner_name, 1, true)
        local before = s1 and h.partner:sub(1, s1 - 1) or ''
        local after = e1 and h.partner:sub(e1 + 1) or ''
        local name = (s1 and h.partner_name or h.partner):sub(1, math.max(0, pw - #before - #after))
        table.insert(rows, {partner = h.partner_id, text = {
            {text = ' ' .. pad(h.label, lw) .. '  ' .. pad(h.date, dw) .. '  ' .. before, pen = COLOR_YELLOW},
            {text = name, pen = pen},
            {text = pad(after, math.max(0, pw - #before - #name)) .. '  ' .. h.count, pen = COLOR_YELLOW}}})
        for _, kid in ipairs(litter.young) do
            local u, c = kid.u, kid.c
            local name = u and short_name(kid.id)
                or nickname(generation_of(kid.id), c.wurf or '?', c.nr or 0)
            local status, pen = '', COLOR_GREY
            if not u or dfhack.units.isDead(u) then
                status, pen = u and T('ped_dead') or T('ped_gone'), COLOR_DARKGREY -- EN: "dead" | "gone"
            elseif not dfhack.units.isActive(u) then
                status, pen = T('ped_gone'), COLOR_DARKGREY -- EN: "gone"
            else
                local ok, st = pcall(standout_of, u)
                status = (ok and st) or ''
                if not dfhack.units.isAdult(u) then
                    status = T('hb_young_one') .. (status ~= '' and ('  ' .. status) or '') -- EN: "young"
                end
            end
            local kid_female = u and dfhack.units.isFemale(u)
            local star = favourite_of(kid.id)
            table.insert(rows, {id = kid.id, text = {
                '  ', {text = FAV_GLYPH, pen = star or COLOR_DARKGREY}, ' ',
                {text = pad(name, math.max(8, lw + dw - 1)) .. ' ', pen = u and not dfhack.units.isDead(u) and COLOR_WHITE or COLOR_DARKGREY},
                {text = u and (kid_female and GLYPH.female or GLYPH.male) or ' ',
                 pen = kid_female and COLOR_LIGHTMAGENTA or COLOR_LIGHTCYAN}, '  ',
                {text = status, pen = pen}}})
            if kid.id == self.off_select then selected = #rows end
        end
    end
    v.offspring:setChoices(rows, selected)
end

-- Whose young to show for an animal: its own, or, if it has none, its
-- mother's (or father's) with the animal selected (its siblings)
function offspring_target(u)
    local parent, select_id = u.id, nil
    local has = false
    for _, c in pairs(state.children) do
        if c.mother == u.id or c.father == u.id then has = true break end
    end
    if not has then
        local c = state.children[key(u.id)]
        if c and c.mother and c.mother ~= -1 then parent, select_id = c.mother, u.id
        elseif c and c.father and c.father ~= -1 then parent, select_id = c.father, u.id end
    end
    return parent, select_id
end

-- o in the details window (see offspring_target)
function open_offspring(u)
    local parent, select_id = offspring_target(u)
    open_herdbook()
    local book = herdbook_screen and herdbook_screen.subviews.book
    if book then book:show_offspring(parent, select_id) end
end

-- From the animals tab the details window steps through this list (in its
-- order) instead of the litter
function HerdBookWindow:open_animal(id)
    local u = id and df.unit.find(id)
    if not u or details_mode() == 'off' then return end
    local ids = {}
    for _, r in ipairs(self.subviews.animals:getChoices()) do
        if r.id then table.insert(ids, r.id) end
    end
    local label = self.race ~= 'all' and self.race and species_title(self.race, true) or T('hb_all_species') -- EN: "All species"
    -- sorted by attributes or traits: the details window opens on that page
    if self.sort_key == 'attrs' then details_page = 1 elseif self.sort_key == 'traits' then details_page = 2 end
    open_details(u, {ids = ids, label = label})
end

function HerdBookWindow:click_animals_head()
    local x = self.subviews.animals_head:getMousePos()
    for _, c in ipairs(self.head_cols or {}) do
        if x and x >= c.x1 and x <= c.x2 then
            -- attributes and traits start with the best on top
            if self.sort_key == c.key then self.sort_desc = not self.sort_desc
            else self.sort_key, self.sort_desc = c.key, c.key == 'attrs' or c.key == 'traits' end
            self.sort_changed = true
            self:refresh_animals()
            return
        end
    end
end


-------------------------------------------------------------------------------
-- Pasture lists of the breeding programme (herd book tab and small window)

-- A list whose selected row gets a blue background over its whole width.
-- Rows: {zone = zone or nil, cells = {{text =, fg =}, ...}}
PastureList = defclass(PastureList, widgets.List)
PastureList.ATTRS{row_bg = COLOR_BLUE}

function PastureList:set_rows(rows, select_zone_id)
    self.rows = rows
    local pick
    if select_zone_id then
        for i, row in ipairs(rows) do
            if row.zone and row.zone.id == select_zone_id then pick = i end
        end
    end
    self.lit = nil
    self:build(pick or math.min(self:getSelected() or 1, math.max(1, #rows)))
end

function PastureList:build(sel)
    local width = self.frame_body and self.frame_body.width or 96
    self.built_w = width
    if self.on_width then self.on_width(width) end
    local choices = {}
    for i, row in ipairs(self.rows or {}) do
        local text, used = {}, 0
        if row.make then row.cells = row.make(width) end
        for _, cell in ipairs(row.cells) do
            local pen = i == sel and dfhack.pen.parse{fg = cell.fg or COLOR_GREY, bg = self.row_bg} or (cell.fg or COLOR_GREY)
            table.insert(text, {text = cell.text, pen = pen})
            used = used + #cell.text
        end
        if i == sel and used < width then
            table.insert(text, {text = (' '):rep(width - used), pen = dfhack.pen.parse{fg = COLOR_GREY, bg = self.row_bg}})
        end
        table.insert(choices, {zone = row.zone, text = text})
    end
    local top = self.page_top
    self:setChoices(choices, sel)
    self.page_top = math.max(1, math.min(top or 1, math.max(1, #choices - self.page_size + 1)))
    self:setSelected(sel)
    self.lit = sel
end

function PastureList:onRenderBody(dc)
    local sel = self:getSelected()
    if self.rows and (sel ~= self.lit or (self.frame_body and self.frame_body.width ~= self.built_w)) then self:build(sel) end
    PastureList.super.onRenderBody(self, dc)
end

function pasture_head(width)
    return {{text = '  ' .. pad(T('prog_col_pasture'), pasture_name_width(width)) .. pad(T('prog_col_role'), 15) -- EN: "Pasture" | "Role"
        .. pad(T('prog_col_for'), 11) .. rpad(T('prog_col_tiles'), 6) .. rpad(T('prog_col_grass'), 6) .. '  ' .. T('prog_col_animals'), pen = COLOR_YELLOW}}
end

-- One row of a pasture for a list `width` wide: name, role, species it is
-- for, tiles, grass, all animals, then the animals by species (the chosen
-- species first) as far as the width allows. A wider window gives the
-- names and the species more room.
PASTURE_FIXED = 2 + 15 + 11 + 6 + 6 + 2 + 9    -- all columns but the name
function pasture_name_width(width)
    return math.max(16, math.min(30, (width or 96) - PASTURE_FIXED - 26))
end

function pasture_cells(zone, race, width)
    width = width or 96
    local name_w = pasture_name_width(width)
    local st, o = pasture_stats(zone), pasture_occupants(zone)
    local role = pasture_role(zone.id)
    local sel = selected_pasture()
    local cells = {
        {text = sel and sel.id == zone.id and '* ' or '  ', fg = COLOR_YELLOW},
        {text = pad(pasture_name(zone), name_w - 1) .. ' ', fg = COLOR_WHITE},
        {text = pad(role and T('role_' .. role) or '-', 14) .. ' ', fg = role == 'f' and COLOR_LIGHTMAGENTA
            or role == 'm' and COLOR_LIGHTCYAN or role == 'b' and COLOR_LIGHTGREEN or COLOR_GREY},
        touching_pastures()[zone.id] and {text = '(!)', fg = COLOR_LIGHTRED} or {text = ''},
        {text = pad(pasture_owner_names(zone), touching_pastures()[zone.id] and 7 or 10) .. ' ', fg = COLOR_WHITE},
        {text = rpad(st.area, 6), fg = COLOR_CYAN},
        {text = rpad(st.grass, 6), fg = st.grass == 0 and COLOR_GREY or COLOR_GREEN},
        {text = '  '},
        {text = rpad(o.f, 3) .. GLYPH.female, fg = COLOR_LIGHTMAGENTA}, {text = ' '},
        {text = rpad(o.m, 3) .. GLYPH.male, fg = COLOR_LIGHTCYAN}}
    local used = 2 + name_w + 15 + 11 + 6 + 6 + 2 + 9
    if o.grazers > 0 and st.grass == 0 then
        table.insert(cells, {text = '  ' .. T('prog_no_grass'), fg = COLOR_LIGHTRED}) -- EN: "no grass!"
        used = used + 2 + #T('prog_no_grass') -- EN: "no grass!"
    end
    -- animals by species: the chosen one first, then the most numerous
    local list = {}
    for r, n in pairs(o.by_race) do table.insert(list, {r = r, n = n}) end
    table.sort(list, function(a, b)
        if (a.r == race) ~= (b.r == race) then return a.r == race end
        return a.n.f + a.n.m > b.n.f + b.n.m
    end)
    for _, item in ipairs(list) do
        local name = species_title(item.r, true)
        local piece = 3 + #name + 1 + #tostring(item.n.f) + 2 + #tostring(item.n.m) + 1
        if used + piece > width then break end
        table.insert(cells, {text = '   ' .. name .. ' ', fg = item.r == race and COLOR_WHITE or COLOR_GREY})
        table.insert(cells, {text = item.n.f .. GLYPH.female, fg = COLOR_LIGHTMAGENTA})
        table.insert(cells, {text = ' '})
        table.insert(cells, {text = item.n.m .. GLYPH.male, fg = COLOR_LIGHTCYAN})
        used = used + piece
    end
    return cells
end

-- "Dogs" / "Dog" from the raws, first letter upper case
function species_title(race, plural)
    local cr = df.global.world.raws.creatures.all[race]
    local name = cr and cr.name[plural and 1 or 0] or '?'
    return name:sub(1, 1):upper() .. name:sub(2)
end

-- The species in the programme, for the species switch
function programme_options()
    local options = {}
    for _, row in ipairs(herd_species()) do
        if in_programme(row.race) then table.insert(options, {label = to_cp437(row.name), value = row.race}) end
    end
    if #options == 0 then options = {{label = T('prog_none'), value = -1}} end -- EN: "none: tick species on the first tab"
    return options
end

function center_on_pasture(zone)
    pcall(dfhack.gui.revealInDwarfmodeMap,
        xyz2pos((zone.x1 + zone.x2) // 2, (zone.y1 + zone.y2) // 2, zone.z), true, true)
end

-- Typed name for a pasture; empty gives the game's own name back
function rename_pasture(zone, on_done)
    limit_input(input_prompt(T('prog_rename_title'), -- EN: "Pasture name"
        T('prog_rename_text'), COLOR_WHITE, zone.name or '', -- EN: "Name of the pasture (empty: the game's name):"
        function(text)
            zone.name = text or ''
            if on_done then on_done() end
        end), 40)
end

-- Name by role and species: "Male Dog Pasture 1", "Dog Breeding Box 2".
-- The species is the one most often on the pasture, else the chosen one.
-- Returns the name, or nil (no role, no species).
function auto_name_pasture(zone, race)
    local role = pasture_role(zone.id)
    if not role then return end
    local best, count = nil, 0
    for r, n in pairs(pasture_occupants(zone).by_race) do
        if n.f + n.m > count then best, count = r, n.f + n.m end
    end
    best = best or (race ~= -1 and race) or nil
    if not best then return end
    local taken = {}
    for _, z in ipairs(all_pastures()) do
        if z.id ~= zone.id and z.name then taken[z.name] = true end
    end
    local n, name = 1, nil
    repeat
        name = T('prog_name_' .. role, species_title(best), n)
        n = n + 1
    until not taken[name]
    zone.name = name
    return name
end

-- The small window: the chosen species, the pastures with a role, and one
-- row for the pasture selected with the game's zone tool
ProgrammeStrip = defclass(ProgrammeStrip, widgets.Window)
ProgrammeStrip.ATTRS{resizable = false, visible = false, frame_inset = {t = 0, b = 0, l = 1, r = 1}}

function ProgrammeStrip:init()
    self:addviews{
        widgets.CycleHotkeyLabel{view_id = 'species', frame = {t = 0, l = 0, w = 50, h = 1},
            key = 'CUSTOM_S', key_back = 'CUSTOM_SHIFT_S', label = T('cat_species'), -- EN: "Species"
            options = {{label = '-', value = -1}},
            on_change = function(v) prog_state.race = v self:refresh() end},
        widgets.HotkeyLabel{frame = {t = 0, r = 0, h = 1, w = 10 + #T('prog_key_big')}, key = 'CUSTOM_CTRL_M', -- EN: "big window"
            label = T('prog_key_big'), on_activate = function() toggle_programme_strip(false) end}, -- EN: "big window"
        widgets.Label{view_id = 'head', frame = {t = 1, l = 0}, text = pasture_head(96)},
        PastureList{view_id = 'list', frame = {t = 2, l = 0, r = 0, h = 1},
            on_double_click = function(_, choice) if choice and choice.zone then rename_pasture(choice.zone, function() self:refresh() end) end end},
        clickable_tokens(ClickLabel{view_id = 'keys', frame = {b = 0, l = 0}, text = {
            {key = 'CUSTOM_M', key_sep = ': ', text = T('role_short_m') .. '  ', on_activate = function() self:action('m') end}, -- EN: "male"
            {key = 'CUSTOM_F', key_sep = ': ', text = T('role_short_f') .. '  ', on_activate = function() self:action('f') end}, -- EN: "female"
            {key = 'CUSTOM_B', key_sep = ': ', text = T('role_short_b') .. '  ', on_activate = function() self:action('b') end}, -- EN: "breeding"
            {key = 'CUSTOM_N', key_sep = ': ', text = T('role_short_none') .. '  ', on_activate = function() self:action('n') end}, -- EN: "none"
            {key = 'CUSTOM_R', key_sep = ': ', text = T('prog_key_autoname') .. '  ', on_activate = function() self:action('autoname') end}, -- EN: "name by role"
            {key = 'CUSTOM_SHIFT_R', key_sep = ': ', text = T('prog_key_rename_short') .. '  ', on_activate = function() self:action('rename') end}, -- EN: "rename"
            {key = 'CUSTOM_C', key_sep = ': ', text = T('prog_key_show_short'), on_activate = function() self:action('show') end}}}), -- EN: "show"
    }
end

function ProgrammeStrip:refresh()
    local options = programme_options()
    local race = prog_state.race
    local found = false
    for _, o in ipairs(options) do if o.value == race then found = true end end
    if not found then race = options[1].value prog_state.race = race end
    self.subviews.species.options = options
    self.subviews.species:setOption(race)

    local rows = {}
    local pens = all_pastures()
    table.sort(pens, function(a, b) return (a.zone_num or a.id) < (b.zone_num or b.id) end)
    for _, zone in ipairs(pens) do
        if pasture_role(zone.id) and pasture_for_species(zone, race) then
            table.insert(rows, {zone = zone, make = function(w) return pasture_cells(zone, race, w) end})
        end
    end
    -- the free row: the pasture opened from the big window (c), else the
    -- one picked with the zone tool, if the list does not hold it already
    local sel = selected_pasture()
    local focus = self.focus_zone and df.building.find(self.focus_zone)
    local extra = focus or sel
    if extra and not (pasture_role(extra.id) and pasture_for_species(extra, race)) then
        table.insert(rows, {zone = extra, make = function(w) return pasture_cells(extra, race, w) end})
    else
        table.insert(rows, {cells = {{text = '  ' .. T('prog_pick_zone'), fg = COLOR_GREY}}}) -- EN: "Choose a pasture with the zone tool."
    end
    self.zone_sel = sel and sel.id or -1
    local list = self.subviews.list
    list.on_width = function(w) self.subviews.head:setText(pasture_head(w)) end
    list.frame.h = #rows
    self.frame.h = #rows + 5
    if herdbook_screen then herdbook_screen:updateLayout() else self:updateLayout() end
    list:set_rows(rows, self.focus_pick and focus and focus.id or self.pick_zone and sel and sel.id or nil)
    self.pick_zone, self.focus_pick = false, false
end

function ProgrammeStrip:onRenderBody(dc)
    local sel = selected_pasture()
    if (sel and sel.id or -1) ~= self.zone_sel then
        self.pick_zone = true
        self.focus_zone = nil   -- the zone tool takes over
        self:refresh()
    end
end

function ProgrammeStrip:action(what)
    local _, choice = self.subviews.list:getSelected()
    if not choice or not choice.zone then return end
    local zone = choice.zone
    if what == 'show' then center_on_pasture(zone) return end
    if what == 'rename' then rename_pasture(zone, function() self:refresh() end) return end
    if what == 'autoname' then auto_name_pasture(zone, prog_state.race)
    else
        set_pasture_role(zone.id, what ~= 'n' and what or nil, prog_state.race)
        persist()
    end
    self:refresh()
    -- keep the same pasture selected
    for i, row in ipairs(self.subviews.list.rows) do
        if row.zone and row.zone.id == zone.id then self.subviews.list:setSelected(i) end
    end
end

-- Switches the herd book between the big window and the small one
-- (small = true / false, or nil to toggle); focus_zone: the pasture the
-- small window selects (shown in its free row if the list lacks it)
function toggle_programme_strip(small, focus_zone)
    local screen = herdbook_screen
    if not screen then return end
    local book, strip = screen.subviews.book, screen.subviews.strip
    if small == nil then small = not strip.visible end
    if small == strip.visible then return end
    strip.visible = small
    book.visible = not small
    screen.pass_movement_keys = small   -- look around the fort with the map keys
    if small then
        strip.pick_zone = true
        strip.focus_zone = focus_zone and focus_zone.id or nil
        strip.focus_pick = focus_zone ~= nil
        strip:refresh()
    else
        book.prog_race = prog_state.race
        book.keep_prog = true
        book:set_page(7)
    end
    screen:updateLayout()
end

-- While a pasture is looked at on the map (c in the pasture dialog), the
-- herd book shrinks to the pair alone, docked under the dialog (it cannot
-- be dragged or clicked, so Esc always reaches the dialog); closing the
-- dialog brings the book back
PairStrip = defclass(PairStrip, widgets.Window)
PairStrip.ATTRS{resizable = false, draggable = false, visible = false, frame_inset = {t = 0, b = 0, l = 1, r = 1}}

function PairStrip:init()
    self:addviews{IconList{view_id = 'row', frame = {t = 0, l = 0, r = 0, h = ICON_H}, own_place = true}}
end

-- puts the strip right under the pasture dialog
function dock_pair_strip()
    local screen = herdbook_screen
    if not screen or not screen.subviews.pairstrip.visible then return end
    local dialog = pasture_choice_screen
    local ok, gone = pcall(function() return dialog:isDismissed() end)
    if not dialog or not ok or gone then return end
    local strip = screen.subviews.pairstrip
    local win = dialog.subviews[1]
    strip.frame.t = (win.frame.t or 0) + (win.frame.h or 0)
    screen:updateLayout()
end

function show_pair_strip(choice)
    local screen = herdbook_screen
    if not screen then return end
    local book, strip = screen.subviews.book, screen.subviews.pairstrip
    if choice then
        strip.subviews.row:setChoices({choice}, 1)
        strip.visible, book.visible = true, false
        screen.pass_movement_keys = true
        dock_pair_strip()
    elseif strip.visible then
        strip.visible, book.visible = false, true
        screen.pass_movement_keys = false
        refresh_herdbook()
    end
    screen:updateLayout()
end

HerdBookScreen = defclass(HerdBookScreen, gui.ZScreen)
HerdBookScreen.ATTRS{focus_path = 'bloodlines/herdbook', defocusable = false}   -- see DetailsScreen

function HerdBookScreen:init()
    self:addviews{HerdBookWindow{view_id = 'book', frame_title = T('hb_title'), frame = window_frame(100, 40, 30)}, -- EN: "Herd book"
        ProgrammeStrip{view_id = 'strip', frame_title = T('hb_tab_programme'), frame = {t = 4, w = 100, h = 6}}, -- EN: "Programme"
        PairStrip{view_id = 'pairstrip', frame_title = T('hb_tab_pairs'), frame = {t = 18, w = 100, h = ICON_H + 2}}} -- EN: "Pairs"
end

function HerdBookScreen:isMouseOver()
    if self.subviews.pairstrip.visible then return false end
    return HerdBookScreen.super.isMouseOver(self)
end

function HerdBookScreen:onDismiss()
    herdbook_screen = nil
end

function open_herdbook()
    if herdbook_screen then herdbook_screen:dismiss() end
    herdbook_screen = HerdBookScreen{}:show()
end

-- The animals tab at a species, one animal selected
function open_herdbook_at(race, unit_id)
    open_herdbook()
    local book = herdbook_screen.subviews.book
    book:show_species(race)
    local list = book.subviews.animals
    for i, r in ipairs(list:getChoices()) do
        if r.id == unit_id then list:setSelected(i) end
    end
end

-- The Programme tab at a pasture (its species, if in the programme)
function open_herdbook_programme(zone)
    open_herdbook()
    local book = herdbook_screen.subviews.book
    for t in pairs(pasture_species_set(zone)) do
        for r, c in ipairs(df.global.world.raws.creatures.all) do
            if c.creature_id == t and in_programme(r) then book.prog_race = r end
        end
    end
    book.keep_prog = true
    book.prog_picked = false
    book:set_page(7)
end

-------------------------------------------------------------------------------
-- 18c. Pair planner
--
-- The chosen animal's details window on the left, a partner's on the right,
-- below the list of possible partners (other sex, same species, able to
-- breed). Pairs are saved (state.paare) and can be put on the pasture that is
-- selected in the game. Pasture assignment works like DFHack's own zone tool.

-- The pasture (pen) selected in the game's zone mode, or nil
function selected_pasture()
    local mi = df.global.game.main_interface
    local zone = mi.bottom_mode_selected == df.main_bottom_mode_type.ZONE and mi.civzone.cur_bld
    if zone and zone.type == df.civzone_type.Pen then return zone end
end

-- Saved pairs an animal is in (state.paare), and its partners in them
function pairs_of(id)
    local n, partners = 0, {}
    for _, p in ipairs(state.paare or {}) do
        if p.w == id then n = n + 1 table.insert(partners, p.m)
        elseif p.m == id then n = n + 1 table.insert(partners, p.w) end
    end
    return n, partners
end

-- A partner from another saved pair that this animal stands with on one
-- pasture right now (except `not_id`): returns the partner and the pasture
function with_other_pair(u, not_id)
    local zone = u and pasture_of(u)
    if not zone then return nil end
    local _, partners = pairs_of(u.id)
    for _, pid in ipairs(partners) do
        local p = pid ~= not_id and df.unit.find(pid)
        if p and not dfhack.units.isDead(p) and pasture_of(p) == zone then return p, zone end
    end
end

-- Id of the pasture an animal is assigned to, or nil
function pasture_of(u)
    for _, ref in ipairs(u.general_refs) do
        if df.general_ref_building_civzone_assignedst:is_instance(ref) then return ref.building_id end
    end
end

do
    -- Removes an animal from every pasture it is assigned to
    local function leave_pastures(u)
        for i = #u.general_refs - 1, 0, -1 do
            local ref = u.general_refs[i]
            if df.general_ref_building_civzone_assignedst:is_instance(ref) then
                local zone = df.building.find(ref.building_id)
                if zone then
                    for j, id in ipairs(zone.assigned_units) do
                        if id == u.id then zone.assigned_units:erase(j) break end
                    end
                end
                u.general_refs:erase(i)
                ref:delete()
            end
        end
    end

    local function join_pasture(u, zone)
        local ref = df.new(df.general_ref_building_civzone_assignedst)
        ref.building_id = zone.id
        u.general_refs:insert('#', ref)
        utils.insert_sorted(zone.assigned_units, u.id)
    end

    -- Moves an animal to a pasture (out of any other)
    function assign_pasture(u, zone)
        if pasture_of(u) == zone.id then return end
        leave_pastures(u)
        join_pasture(u, zone)
    end

    -- Puts both animals on the selected pasture; other animals there leave it
    -- (after a warning). Caged or chained animals are not moved. always_ask:
    -- ask even when the pasture is empty (pair planner).
    -- Puts both animals on the pasture selected in the game's zone view, or
    -- (none selected) offers a free breeding pasture of the programme. Other
    -- animals there leave it (after a warning). Caged or chained animals are
    -- not moved. always_ask: ask even when the pasture is empty (pair planner).
    function pair_to_pasture(w_id, m_id, on_done, always_ask, hooks)
        local pair = {df.unit.find(w_id), df.unit.find(m_id)}
        for _, u in ipairs(pair) do
            if not u or dfhack.units.isDead(u) then return end
        end
        for _, u in ipairs(pair) do
            if u.flags1.caged or u.flags1.chained then
                require('gui.dialogs').showMessage(T('pasture_title'), -- EN: "Pasture"
                    T('pasture_restrained', dfhack.units.getReadableName(u)), COLOR_YELLOW) -- EN: "%s is caged or chained. Release it first."
                return
            end
        end
        local grazer = is_grazer(pair[1])
        -- names for the dialog: animals in the colour of their sex, pastures
        -- dark green (markup, see rich_wrap)
        -- (the nickname alone if it has one: the species is clear here)
        local function uname(u)
            local nick = u.name.nickname
            local name = nick ~= '' and '`' .. nick .. "'" or dfhack.units.getReadableName(u)
            return rich_name(name, dfhack.units.isFemale(u) and 'm' or dfhack.units.isMale(u) and 'c' or 'w')
        end
        local function zname(zone) return rich_name(pasture_name(zone), 'G') end
        local w_name, m_name = uname(pair[1]), uname(pair[2])

        -- the text for one pasture (cand.selected: the one chosen in the zone
        -- view); returns lines {text =, warn =}, whether to ask anyway, and
        -- the number of other animals there
        -- adults of the pair's species have to leave the pasture; young and
        -- other species may stay (they cannot father her young)
        -- females the male is paired with in other saved pairs may stay:
        -- several females can share one stud (another male never stays)
        local _, m_partners = pairs_of(m_id)
        local his_females = {}
        for _, id in ipairs(m_partners) do his_females[id] = true end
        local function must_leave(id)
            if id == w_id or id == m_id or his_females[id] then return false end
            local u = df.unit.find(id)
            if not u or dfhack.units.isDead(u) then return false end
            return u.race == pair[1].race and dfhack.units.isAdult(u)
        end
        -- where one of the two stands with its partner from another pair now
        local elsewhere = {}
        for i, u in ipairs(pair) do
            local other, at = with_other_pair(u, pair[3 - i].id)
            if other then table.insert(elsewhere, {u = u, other = other, zone = at}) end
        end
        -- the male's box with another of his females: offered first
        local shared_zone
        for _, e in ipairs(elsewhere) do
            if e.u.id == m_id then shared_zone = df.building.find(e.zone) end
        end

        local function lines_for(zone, cand)
            local others, other_species, young = {}, 0, 0
            for _, id in ipairs(zone.assigned_units) do
                local u = df.unit.find(id)
                if must_leave(id) then
                    table.insert(others, uname(u))
                elseif id ~= w_id and id ~= m_id and not his_females[id] and u and not dfhack.units.isDead(u) then
                    -- (his other females are named in their own line)
                    if u.race == pair[1].race then young = young + 1 else other_species = other_species + 1 end
                end
            end
            local st = pasture_stats(zone)
            local no_grass = grazer and st.grass == 0
            local lines = {}
            if cand.shared then
                local e = elsewhere[1]
                for _, x in ipairs(elsewhere) do if x.u.id == m_id then e = x end end
                table.insert(lines, {text = T('pasture_suggest_shared', w_name, zname(zone), m_name, -- EN: "No pasture is selected. Put %1$s on "%2$s" to..."
                    uname(e.other))})
            elseif not cand.selected then
                if cand.empty and (cand.occ or 0) == 0 then
                    table.insert(lines, {text = T('pasture_suggest_empty', w_name, m_name, zname(zone))}) -- EN: "No pasture is selected and no breeding box is..."
                elseif cand.empty then
                    table.insert(lines, {text = T('pasture_suggest_used', w_name, m_name, zname(zone))}) -- EN: "No pasture is selected and no breeding box is..."
                else
                    table.insert(lines, {text = T('pasture_suggest', w_name, m_name, zname(zone))}) -- EN: "No pasture is selected. Put %s and %s on the..."
                end
                if cand.other then table.insert(lines, {text = T('pasture_other_species', cand.other), warn = true}) end -- EN: "No breeding box of this species is free; this..."
            elseif #others == 0 then
                table.insert(lines, {text = T('pasture_confirm', w_name, m_name)}) -- EN: "Put %s and %s on the selected pasture?"
            end
            -- one of the two leaves the partner of another pair
            for _, e in ipairs(elsewhere) do
                if e.zone ~= zone.id then
                    local at = df.building.find(e.zone)
                    table.insert(lines, {text = T('pasture_leaves_pair', uname(e.u), -- EN: "%s leaves %s on "%s"."
                        uname(e.other), at and zname(at) or '?'), warn = true})
                elseif cand.selected and e.u.id == m_id then
                    table.insert(lines, {text = T('pasture_shares', uname(e.u), -- EN: "%s is already here with %s. She stays as his..."
                        uname(e.other))})
                end
            end
            if no_grass then table.insert(lines, {text = T('pasture_no_grass_warn'), warn = true}) end -- EN: "This pasture has no grass, and these animals..."
            if st.area > 9 then table.insert(lines, {text = T('pasture_large'), warn = true}) end -- EN: "The pasture is quite large for breeding."
            if #others > 0 then
                local list = table.concat(others, ', ', 1, math.min(#others, 6))
                if #others > 6 then list = T('reasons_more', list) end -- EN: "%s and more"
                table.insert(lines, {text = T('pasture_others', #others, list), warn = 'red'}) -- EN: "%d adult(s) of the same species will leave th..."
            end
            if other_species > 0 then table.insert(lines, {text = T('pasture_other_stay', other_species), warn = true}) end -- EN: "%d animal(s) of another species stay on the p..."
            -- egg layers need a nest box on the pasture, one per laying female
            if df.creature_raw.find(pair[1].race).caste[pair[1].caste].flags.LAYS_EGGS then
                local boxes, layers = pasture_nest_boxes(zone, w_id)
                local need = layers + 1
                if boxes == 0 then
                    table.insert(lines, {text = T('nest_none', need), warn = 'red'}) -- EN: "No nest box on this pasture. Build %d later."
                elseif boxes < need then
                    table.insert(lines, {text = T('nest_short', boxes, need, need - boxes), warn = true}) -- EN: "Not enough nest boxes: %d for %d laying femal..."
                else
                    table.insert(lines, {text = T('nest_ok')}) -- EN: "Nest box available."
                end
            end
            if young > 0 then
                if in_programme(pair[1].race) and auto_sort_on(pair[1].race) then
                    table.insert(lines, {text = T('pasture_young_auto', young)}) -- EN: "%d young of this species stay; they go to the..."
                else
                    table.insert(lines, {text = T('pasture_young_manual', young), warn = true}) -- EN: "%d young of this species stay. Automatic sort..."
                end
            end
            return lines, no_grass or #others > 0, #others
        end

        local function apply(zone, cand)
            for i = #zone.assigned_units - 1, 0, -1 do
                local id = zone.assigned_units[i]
                if not df.unit.find(id) then zone.assigned_units:erase(i)
                elseif must_leave(id) then leave_pastures(df.unit.find(id)) end
            end
            for _, u in ipairs(pair) do
                assign_pasture(u, zone)
                if state.mod_pasture then state.mod_pasture[key(u.id)] = nil end   -- placed on purpose
            end
            -- an unmarked breeding pasture belongs to this species from now on
            local marked = (state.pasture_species or {})[key(zone.id)]
            if cand and pasture_role(zone.id) == 'b' and not (marked and next(marked)) then
                set_pasture_role(zone.id, 'b', pair[1].race)
                persist()
            end
            if on_done then on_done() end
        end

        -- the candidates; the male's shared box first
        local function find_cands()
            local list = pasture_candidates({w_id, m_id}, grazer, pair[1].race, pair[1].pos)
            if shared_zone then
                for i = #list, 1, -1 do
                    if list[i].zone.id == shared_zone.id then table.remove(list, i) end
                end
                table.insert(list, 1, {zone = shared_zone, shared = true})
            end
            return list
        end

        local zone = selected_pasture()
        local cands
        if zone then
            local _, ask = lines_for(zone, {selected = true})
            if #elsewhere > 0 then ask = true end
            if not ask and not always_ask then apply(zone) return end
            cands = {{zone = zone, selected = true}}
        else
            cands = find_cands()
            if #cands == 0 then
                require('gui.dialogs').showMessage(T('pasture_title'), -- EN: "Pasture"
                    table.concat(wrap_lines(T('pasture_none_free'), 70), '\n'), COLOR_YELLOW) -- EN: "No pasture is selected in the zone view, no b..."
                return
            end
        end
        hooks = hooks or {}
        PastureChoiceScreen{cands = cands, lines_for = lines_for, apply = apply,
            on_camera = hooks.on_camera, on_close = hooks.on_close,
            find = find_cands}:show()
    end
end

-- Dialog for a suggested pasture: n (or a click) steps to the next
-- possible pasture, c moves the camera there, Enter puts the pair on it
PastureChoiceWindow = defclass(PastureChoiceWindow, widgets.Window)
PastureChoiceWindow.ATTRS{cands = {}, lines_for = DEFAULT_NIL, apply = DEFAULT_NIL, on_camera = DEFAULT_NIL, find = DEFAULT_NIL, resizable = false,
    draggable = false,
    frame_inset = {t = 0, b = 0, l = 1, r = 1}}

function PastureChoiceWindow:init()
    self.idx = 1
    self:addviews{
        widgets.Label{view_id = 'text', frame = {t = 0, l = 0, r = 0}, text = ''},
        clickable_tokens(ClickLabel{view_id = 'keys', frame = {b = 0, l = 0}, text = {
            {key = 'SELECT', key_sep = ': ', text = T('pasture_key_yes') .. '   ', on_activate = function() self:accept() end}, -- EN: "put them there"
            {key = 'CUSTOM_N', key_sep = ': ', text = T('pasture_key_next') .. '   ', on_activate = function() self:step() end}, -- EN: "next pasture"
            {key = 'CUSTOM_C', key_sep = ': ', text = T('prog_key_show') .. '   ', -- EN: "show on the map"
                on_activate = function()
                    if self.on_camera and not self.camera_used then self.camera_used = true self.on_camera() end
                    center_on_pasture(self.cands[self.idx].zone)
                end},
            {key = 'LEAVESCREEN', key_sep = ': ', text = T('pasture_key_cancel'), on_activate = function() self.parent_view:dismiss() end}}}), -- EN: "cancel"
    }
    self:show_cand()
end

function PastureChoiceWindow:show_cand()
    local cand = self.cands[self.idx]
    local lines = self.lines_for(cand.zone, cand)
    local text, rows = {}, 0
    for _, line in ipairs(lines) do
        -- names in their colours (markup from lines_for), the rest in the
        -- line's colour
        local base = line.warn == 'red' and COLOR_LIGHTRED or line.warn and COLOR_YELLOW or COLOR_WHITE
        rows = rows + 1
        for _, tok in ipairs(rich_wrap(line.text, 70, base)) do
            table.insert(text, tok)
            if tok == NEWLINE then rows = rows + 1 end
        end
        table.insert(text, NEWLINE)
    end
    if not cand.selected or #self.cands > 1 then
        table.insert(text, NEWLINE)
        table.insert(text, {text = #self.cands > 1 and T('pasture_more', self.idx, #self.cands) or T('pasture_only_one'), -- EN: "Pasture %d of %d that could take them." | "No other pasture could take them."
            pen = COLOR_GREY})
        rows = rows + 2
    end
    self.subviews.text:setText(text)
    self.frame.h = rows + 3
    if self.parent_view then self.parent_view:updateLayout() end
    dock_pair_strip()
end

-- While the dialog is open: a pasture made or picked with the zone tool
-- becomes the suggestion (a new one joins the list)
function PastureChoiceWindow:onRenderBody(dc)
    self.ticks = (self.ticks or 0) + 1
    if self.ticks % 10 ~= 0 then return end
    local sel = selected_pasture()
    local sel_id = sel and sel.id or -1
    local count = #all_pastures()
    if self.last_count == nil then self.last_count, self.last_sel = count, sel_id return end
    if count == self.last_count and sel_id == self.last_sel then return end
    self.last_count, self.last_sel = count, sel_id
    if self.find then
        local fresh = self.find()
        if #fresh > 0 or sel then
            local cur = self.cands[self.idx] and self.cands[self.idx].zone.id
            self.cands = fresh
            self.idx = 1
            for i, c in ipairs(fresh) do if c.zone.id == cur then self.idx = i end end
        end
    end
    if sel then
        local found
        for i, c in ipairs(self.cands) do if c.zone.id == sel.id then found = i end end
        if found then
            self.cands[found].selected = true
            self.idx = found
        else
            table.insert(self.cands, 1, {zone = sel, selected = true})
            self.idx = 1
        end
    end
    if #self.cands == 0 then return end
    self:show_cand()
end

function PastureChoiceWindow:step()
    if #self.cands < 2 then return end
    self.idx = self.idx % #self.cands + 1
    self:show_cand()
end

function PastureChoiceWindow:accept()
    local cand = self.cands[self.idx]
    self.parent_view.accepted = true
    self.parent_view:dismiss()
    self.apply(cand.zone, cand)
end

-- A question with its answers as keys (all shown and clickable); Esc
-- cancels. options: {{key =, text =, fn =}, ...}
AskChoiceWindow = defclass(AskChoiceWindow, widgets.Window)
AskChoiceWindow.ATTRS{text = '', pen = COLOR_WHITE, options = {}, no_cancel = false, resizable = false, draggable = false,
    frame_inset = {t = 0, b = 0, l = 1, r = 1}}

function AskChoiceWindow:init()
    local text = {}
    for _, part in ipairs(wrap_lines(self.text, 70)) do
        table.insert(text, {text = part, pen = self.pen})
        table.insert(text, NEWLINE)
    end
    local keys = {}
    for _, o in ipairs(self.options) do
        table.insert(keys, {key = o.key, key_sep = ': ', text = o.text .. '   ',
            on_activate = function() self.parent_view:dismiss() o.fn() end})
    end
    if not self.no_cancel then
        table.insert(keys, {key = 'LEAVESCREEN', key_sep = ': ', text = T('pasture_key_cancel'), -- EN: "cancel"
            on_activate = function() self.parent_view:dismiss() end})
    end
    self.frame.h = #text // 2 + 4
    self:addviews{
        widgets.Label{frame = {t = 0, l = 0, r = 0}, text = text},
        clickable_tokens(ClickLabel{frame = {b = 0, l = 0}, text = keys}),
    }
end

AskChoiceScreen = defclass(AskChoiceScreen, gui.ZScreen)
AskChoiceScreen.ATTRS{focus_path = 'bloodlines/ask', title = '', text = '', pen = COLOR_WHITE, options = {}, no_cancel = false,
    defocusable = false}

function AskChoiceScreen:init()
    self:addviews{AskChoiceWindow{frame_title = self.title, frame = {w = 90, h = 8},
        text = self.text, pen = self.pen, options = self.options, no_cancel = self.no_cancel}}
end

-- no_cancel: a message with only its options (Esc still closes it)
function ask_choice(title, text, pen, options, no_cancel)
    AskChoiceScreen{title = title, text = text, pen = pen, options = options, no_cancel = no_cancel}:show()
end

PastureChoiceScreen = defclass(PastureChoiceScreen, gui.ZScreen)
PastureChoiceScreen.ATTRS{focus_path = 'bloodlines/pasture_choice', cands = {}, lines_for = DEFAULT_NIL, apply = DEFAULT_NIL,
    on_camera = DEFAULT_NIL, on_close = DEFAULT_NIL, find = DEFAULT_NIL, pass_movement_keys = true, defocusable = false}

function PastureChoiceScreen:init()
    self:addviews{PastureChoiceWindow{frame_title = T('pasture_title'), frame = {t = 4, w = 78, h = 10}, -- EN: "Pasture"
        cands = self.cands, lines_for = self.lines_for, apply = self.apply, on_camera = self.on_camera, find = self.find}}
    pasture_choice_screen = self
end

function PastureChoiceScreen:onDismiss()
    if self.on_close then self.on_close(self.accepted) end
end

-------------------------------------------------------------------------------
-- Breeding programme: pastures with a role (male, female, breeding), animals
-- sorted onto the pastures of their sex. The mod only moves animals without a
-- pasture or ones it put there itself (state.mod_pasture); an animal the
-- player moved, caged or chained, a pet with an owner and animals on a
-- breeding pasture stay where they are.

-- All pastures (pens) of the fort
function all_pastures()
    local ok, pens = pcall(function() return df.global.world.buildings.other.ZONE_PEN end)
    local list = {}
    if ok and pens then
        for _, z in ipairs(pens) do table.insert(list, z) end
    else
        for _, b in ipairs(df.global.world.buildings.all) do
            if df.building_civzonest:is_instance(b) and b.type == df.civzone_type.Pen then table.insert(list, b) end
        end
    end
    return list
end

function pasture_role(zone_id)
    return (state.pasture_roles or {})[key(zone_id)]
end

-- race: the species the pasture was marked for (shown for it in the small
-- window even while empty); no role forgets the species too
function set_pasture_role(zone_id, role, race)
    state.pasture_roles = state.pasture_roles or {}
    state.pasture_roles[key(zone_id)] = role
    state.pasture_species = state.pasture_species or {}
    local k = key(zone_id)
    if not role then
        state.pasture_species[k] = nil
    elseif race and race ~= -1 and race_token(race) then
        state.pasture_species[k] = state.pasture_species[k] or {}
        state.pasture_species[k][race_token(race)] = true
    end
end

-- Does a pasture with a role belong to this species: animals of it stand
-- there, or it was marked while the species was chosen
function pasture_for_species(zone, race)
    if not race or race == -1 then return true end
    local r = pasture_occupants(zone).by_race[race]
    if r and r.f + r.m > 0 then return true end
    local marked = (state.pasture_species or {})[key(zone.id)]
    return marked ~= nil and marked[race_token(race)] == true
end

function pasture_name(zone)
    if zone.name and zone.name ~= '' then return zone.name end
    return T('pasture_n', zone.zone_num or zone.id) -- EN: "Pasture %d"
end

-- Tiles and grass tiles of a pasture, cached for a game day
PASTURE_GRASS = {GRASS_LIGHT = true, GRASS_DARK = true}
pasture_cache = pasture_cache or {}
function pasture_stats(zone)
    local now = df.global.cur_year * TICKS_PER_YEAR + df.global.cur_year_tick
    local c = pasture_cache[zone.id]
    if c and now - c.t < 1200 and c.x1 == zone.x1 and c.y1 == zone.y1 and c.x2 == zone.x2 and c.y2 == zone.y2 then return c end
    c = {t = now, area = 0, grass = 0, x1 = zone.x1, y1 = zone.y1, x2 = zone.x2, y2 = zone.y2}
    for x = zone.x1, zone.x2 do
        for y = zone.y1, zone.y2 do
            if dfhack.buildings.containsTile(zone, x, y) then
                c.area = c.area + 1
                local tt = dfhack.maps.getTileType(x, y, zone.z)
                local mat = tt and df.tiletype_material[df.tiletype.attrs[tt].material]
                if mat and PASTURE_GRASS[mat] then c.grass = c.grass + 1 end
            end
        end
    end
    pasture_cache[zone.id] = c
    return c
end

function is_grazer(u)
    local caste = df.creature_raw.find(u.race).caste[u.caste]
    return caste.flags.GRAZER and true or false
end

-- How long the grass of a pasture lasts. Measured 2026-12-18 (grass.csv,
-- 200 days, spring to autumn): on most pastures the grass grows back about
-- as fast as it is eaten, a few lose a little every day, and small boxes
-- run empty within days (the user's draltha pair starved in one). So the
-- mod measures each pasture's grass once a day and estimates from the trend
-- of the last days. Until there are three measurements with about the same
-- grazers it only guesses, to warn about small boxes at once: the grazers
-- eat about 2.5 per need unit a day (1200 / the caste's grazer value), and a
-- grass tile grew back up to about 8 a day (Pasture 4, 125 grass tiles,
-- 156 grazers, lost only 19 a day).
-- state.grass_hist: [zone id] = {{d = day, a = amount, n = need}, ...}
GRASS_HISTORY = 14

-- all grass on a pasture (each tile up to 100 per grass type)
function grass_amount(zone)
    -- map block by map block: the grass of a block is looked up once, not
    -- once per tile (region18, 11 pastures: 31 ms before)
    local total, z = 0, zone.z
    for bx = zone.x1 // 16, zone.x2 // 16 do
        for by = zone.y1 // 16, zone.y2 // 16 do
            local b = dfhack.maps.getTileBlock(bx * 16, by * 16, z)
            local grass = {}
            for _, ev in ipairs(b and b.block_events or {}) do
                if df.block_square_event_grassst:is_instance(ev) then grass[#grass + 1] = ev.amount end
            end
            if #grass > 0 then
                for x = math.max(zone.x1, bx * 16), math.min(zone.x2, bx * 16 + 15) do
                    local columns = {}
                    for i, amount in ipairs(grass) do columns[i] = amount[x % 16] end
                    for y = math.max(zone.y1, by * 16), math.min(zone.y2, by * 16 + 15) do
                        local here = 0
                        for i = 1, #columns do here = here + columns[i][y % 16] end
                        if here > 0 and dfhack.buildings.containsTile(zone, x, y) then total = total + here end
                    end
                end
            end
        end
    end
    return total
end

-- grass the grazers assigned to a pasture need a day, and how many they are
function pasture_grazer_need(zone)
    local need, n = 0, 0
    for _, id in ipairs(zone.assigned_units) do
        local u = df.unit.find(id)
        if u and not dfhack.units.isDead(u) and is_grazer(u) then
            n = n + 1
            need = need + 1200 / math.max(1, df.creature_raw.find(u.race).caste[u.caste].misc.grazer)
        end
    end
    return need, n
end

-- once a day: the grass of every pasture with grazers
function grass_daily()
    state.grass_hist = state.grass_hist or {}
    local hist = state.grass_hist
    local day = df.global.cur_year * 336 + df.global.cur_year_tick // 1200
    local seen = {}
    for _, zone in ipairs(all_pastures()) do
        local need, n = pasture_grazer_need(zone)
        if n > 0 then
            local k = key(zone.id)
            seen[k] = true
            local h = hist[k] or {}
            if not h[#h] or h[#h].d ~= day then
                table.insert(h, {d = day, a = grass_amount(zone), n = math.floor(need * 10 + 0.5) / 10})
                while #h > GRASS_HISTORY do table.remove(h, 1) end
            end
            hist[k] = h
        end
    end
    for k in pairs(hist) do if not seen[k] then hist[k] = nil end end
    return true
end

-- days the grass lasts (math.huge: it grows back as fast as it is eaten),
-- whether that is only a guess, and the grazers on it; nil without grazers
function grass_estimate(zone)
    local need, n = pasture_grazer_need(zone)
    if n == 0 then return nil end
    local amount = grass_amount(zone)
    local pts = {}
    for _, e in ipairs((state.grass_hist or {})[key(zone.id)] or {}) do
        if math.abs(e.n - need) <= 0.25 * math.max(need, 1) then table.insert(pts, e) end
    end
    local loss, guess
    if #pts >= 3 then
        -- slope of the amount over the days (least squares)
        local sx, sy, sxx, sxy = 0, 0, 0, 0
        for _, e in ipairs(pts) do sx, sy, sxx, sxy = sx + e.d, sy + e.a, sxx + e.d * e.d, sxy + e.d * e.a end
        local m = #pts
        local den = m * sxx - sx * sx
        loss = den ~= 0 and -(m * sxy - sx * sy) / den or 0
    else
        loss = need * 2.5 - pasture_stats(zone).grass * 8
        guess = true
    end
    if amount <= 0 then return 0, guess, n end
    if loss <= 0.5 then return math.huge, guess, n end
    return amount / loss, guess, n
end

-- the line under the programme table for a pasture: text and pen, or nil
-- (level: the fort's knowledge, given by the tests)
function grass_line(zone, level)
    local days, guess = grass_estimate(zone)
    if not days then return nil end
    local name = pasture_name(zone)
    if #name > 28 then name = name:sub(1, 26) .. '..' end   -- the line has one row
    level = level or knowledge_level()
    if days == 0 then return T('grass_empty', name), COLOR_LIGHTRED end -- EN: "%s: the grass is used up."
    if guess and days == math.huge then return T('grass_measuring', name), COLOR_GREY end -- EN: "%s: grass is being measured; estimate in a fe..."
    local pen = days < 28 and COLOR_LIGHTRED or days < 84 and COLOR_YELLOW or COLOR_GREEN
    local text
    if days == math.huge then
        text = T('grass_keeps_up', name) -- EN: "%s: the grass grows back as fast as it is eaten."
    elseif level >= 2 then
        local d = math.floor(days + 0.5)
        text = days >= 336 and T('grass_year', name) or d <= 1 and T('grass_day1', name) -- EN: "%s: the grass will probably last a year or more." | "%s: the grass will probably last about a day."
            or T('grass_days', name, d) -- EN: "%s: the grass will probably last about %d days."
    elseif level == 1 then
        local key_ = days < 84 and 'grass_season_less' or days < 168 and 'grass_season_1' or days < 252 and 'grass_season_2'
            or days < 336 and 'grass_season_3' or 'grass_year'
        text = T(key_, name)
    else
        text = T(days < 56 and 'grass_short' or 'grass_enough', name)
        if days >= 56 then pen = COLOR_GREEN end
    end
    if guess and level >= 1 and days ~= math.huge then text = text .. T('grass_guess') end -- EN: "(first guess)"
    return text, pen
end

-- How much room an animal takes: its species' adult size (young grow into it)
function pasture_weight(u)
    local caste = df.creature_raw.find(u.race).caste[u.caste]
    return math.max(1, caste.misc.adult_size or 1)
end

-- Animals on a pasture: {n, f, m, grazers, grazer_load, load, by_race = {[race] = {f, m}}}
function pasture_occupants(zone)
    local o = {n = 0, f = 0, m = 0, grazers = 0, grazer_load = 0, load = 0, by_race = {}}
    for _, id in ipairs(zone.assigned_units) do
        local u = df.unit.find(id)
        if u and not dfhack.units.isDead(u) then
            o.n = o.n + 1
            local r = o.by_race[u.race] or {f = 0, m = 0}
            o.by_race[u.race] = r
            if dfhack.units.isFemale(u) then o.f, r.f = o.f + 1, r.f + 1
            elseif dfhack.units.isMale(u) then o.m, r.m = o.m + 1, r.m + 1 end
            local w = pasture_weight(u)
            o.load = o.load + w
            if is_grazer(u) then o.grazers, o.grazer_load = o.grazers + 1, o.grazer_load + w end
        end
    end
    return o
end

-- Species tokens a pasture is for (marked, else the most numerous there)
function pasture_species_set(zone)
    local set = {}
    local marked = (state.pasture_species or {})[key(zone.id)]
    if marked and next(marked) then
        for t in pairs(marked) do set[t] = true end
    else
        local best, n = nil, 0
        for r, c in pairs(pasture_occupants(zone).by_race) do
            if c.f + c.m > n then best, n = r, c.f + c.m end
        end
        if best then set[race_token(best)] = true end
    end
    return set
end

-- Do two pastures touch (a tile of one next to a tile of the other)?
-- An animal can stand on this tile (a zone also covers the walls drawn over)
function walkable_tile(x, y, z)
    local tt = dfhack.maps.getTileType(x, y, z)
    if not tt then return false end
    local shape = df.tiletype.attrs[tt].shape
    return df.tiletype_shape.attrs[shape].walkable and true or false
end

function pastures_touch(a, b)
    -- within two tiles: a single free tile between two pastures does not
    -- keep the animals apart (2026-12-18: ten dog conceptions between
    -- Pasture 8 and Pasture 9, one grass tile apart)
    if a.z ~= b.z or a.x1 > b.x2 + 2 or b.x1 > a.x2 + 2 or a.y1 > b.y2 + 2 or b.y1 > a.y2 + 2 then return false end
    local z = a.z
    for x = math.max(a.x1, b.x1 - 2), math.min(a.x2, b.x2 + 2) do
        for y = math.max(a.y1, b.y1 - 2), math.min(a.y2, b.y2 + 2) do
            if dfhack.buildings.containsTile(a, x, y) and walkable_tile(x, y, z) then
                for dx = -2, 2 do
                    for dy = -2, 2 do
                        local bx, by = x + dx, y + dy
                        -- only tiles both animals can stand on: walls between
                        -- the two pastures keep them apart
                        if dfhack.buildings.containsTile(b, bx, by) and walkable_tile(bx, by, z) then
                            if math.abs(dx) <= 1 and math.abs(dy) <= 1 then return true end
                            -- two apart: a free tile next to both joins them
                            for cx = math.max(x, bx) - 1, math.min(x, bx) + 1 do
                                for cy = math.max(y, by) - 1, math.min(y, by) + 1 do
                                    if math.abs(cx - x) <= 1 and math.abs(cy - y) <= 1 and math.abs(cx - bx) <= 1
                                        and math.abs(cy - by) <= 1 and walkable_tile(cx, cy, z) then return true end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return false
end

-- Male and female pastures of the same species that touch: {[zone id] = true}
-- (animals mate across the border); cached for a moment
touch_cache = touch_cache or {}
function touching_pastures()
    local now = dfhack.getTickCount()
    if touch_cache.t and now - touch_cache.t < 2000 then return touch_cache.set end
    local m, f = {}, {}
    for _, zone in ipairs(all_pastures()) do
        local role = pasture_role(zone.id)
        if role == 'm' then table.insert(m, zone) elseif role == 'f' then table.insert(f, zone) end
    end
    local set = {}
    for _, a in ipairs(m) do
        local sa = pasture_species_set(a)
        for _, b in ipairs(f) do
            local shared = false
            for t in pairs(pasture_species_set(b)) do if sa[t] then shared = true end end
            if shared and pastures_touch(a, b) then set[a.id], set[b.id] = true, true end
        end
    end
    touch_cache.t, touch_cache.set = now, set
    return set
end

-- Species a pasture is for: those it was marked for, else (with a role)
-- the species most of its animals belong to. Plural names, comma separated.
function pasture_owner_names(zone)
    local names = {}
    local marked = (state.pasture_species or {})[key(zone.id)]
    if marked and next(marked) then
        for r, c in ipairs(df.global.world.raws.creatures.all) do
            if marked[c.creature_id] then table.insert(names, species_title(r, true)) end
        end
    elseif pasture_role(zone.id) then
        local list = {}
        for r, n in pairs(pasture_occupants(zone).by_race) do table.insert(list, {r = r, n = n.f + n.m}) end
        table.sort(list, function(a, b) return a.n > b.n end)
        if list[1] then table.insert(names, species_title(list[1].r, true)) end
    end
    table.sort(names)
    return table.concat(names, ', ')
end

-- Nest boxes on a pasture, and the laying females there (but the given one)
function pasture_nest_boxes(zone, except_id)
    local boxes = 0
    local ok, list = pcall(function() return df.global.world.buildings.other.NEST_BOX end)
    for _, b in ipairs(ok and list or {}) do
        if b.z == zone.z and dfhack.buildings.containsTile(zone, b.centerx, b.centery) then boxes = boxes + 1 end
    end
    local layers = 0
    for _, id in ipairs(zone.assigned_units) do
        local u = df.unit.find(id)
        if u and id ~= except_id and not dfhack.units.isDead(u) and dfhack.units.isFemale(u) and dfhack.units.isAdult(u) then
            local caste = df.creature_raw.find(u.race).caste[u.caste]
            if caste.flags.LAYS_EGGS then layers = layers + 1 end
        end
    end
    return boxes, layers
end

-- Pastures a pair could go to when none is selected, best first:
-- breeding pastures without adults of the species (those marked for the
-- species, then unmarked ones, then those of other species; empty before
-- ones with other species before ones with young of the species; grazers
-- prefer grass; then the nearest to pos, same level first), then the other
-- pastures that are not male or female pastures, in the same occupancy
-- order (grazers prefer grass, then the smallest, then the nearest).
-- Entries: {zone =, other = species names or nil, empty = bool, occ = 0-2}.
function pasture_candidates(ids, grazer, race, pos)
    local token = race and race_token(race)
    local list = {}
    -- 0 empty, 1 only other species, 2 also young of the species;
    -- nil: adults of the species there
    local function occupancy(zone)
        local occ = 0
        for _, id in ipairs(zone.assigned_units) do
            local u = df.unit.find(id)
            if u and not dfhack.units.isDead(u) and id ~= ids[1] and id ~= ids[2] then
                if u.race ~= race then occ = math.max(occ, 1)
                elseif dfhack.units.isAdult(u) then return nil
                else occ = 2 end
            end
        end
        return occ
    end
    local function where(zone)
        if not pos then return 0, 0 end
        return math.abs(zone.z - pos.z),
            math.sqrt(((zone.x1 + zone.x2) / 2 - pos.x) ^ 2 + ((zone.y1 + zone.y2) / 2 - pos.y) ^ 2)
    end
    for _, zone in ipairs(all_pastures()) do
        local role = pasture_role(zone.id)
        local occ = (role ~= 'm' and role ~= 'f') and occupancy(zone)
        if occ then
            local st = pasture_stats(zone)
            local no_grass = grazer and st.grass == 0 and 1 or 0
            local dz, dist = where(zone)
            if role == 'b' then
                local marked = (state.pasture_species or {})[key(zone.id)]
                local tier, other = 2, nil
                if marked and next(marked) then
                    if token and marked[token] then tier = 1
                    else
                        tier = 3
                        local names = {}
                        for t in pairs(marked) do
                            local name = t
                            for r, c in ipairs(df.global.world.raws.creatures.all) do
                                if c.creature_id == t then name = species_title(r, true) break end
                            end
                            table.insert(names, name)
                        end
                        table.sort(names)
                        other = table.concat(names, ', ')
                    end
                end
                table.insert(list, {zone = zone, other = other, occ = occ, k = {0, tier, occ, no_grass, dz, dist}})
            else
                table.insert(list, {zone = zone, empty = true, occ = occ, k = {1, occ, no_grass, st.area, dz, dist}})
            end
        end
    end
    table.sort(list, function(a, b)
        for n = 1, 6 do
            if a.k[n] ~= b.k[n] then return a.k[n] < b.k[n] end
        end
        return a.zone.id < b.zone.id
    end)
    return list
end

-- Where the mod may put this animal: nil if it must stay where it is.
-- Returns 'f' or 'm' (the role it belongs on). take_placed: the player
-- agreed that animals he put on a pasture that is not a breeding pasture
-- and not one of their sex are moved too.
function sort_role(u, take_placed, from_breeding)
    local role = sort_reason(u, take_placed, from_breeding)
    return role
end

-- Hunting and war animals (trained for it, or one assigned to a dwarf)
function hunt_or_war(u)
    local ok1, war = pcall(dfhack.units.isWar, u)
    local ok2, hunt = pcall(dfhack.units.isHunter, u)
    return (ok1 and war) or (ok2 and hunt) or false
end

-- As sort_role, but says why an animal stays: 'caged', 'pet', 'hunt',
-- 'box' (breeding box), 'placed' (by the player), 'right' (already on a
-- pasture of its sex) or nil (not a fort animal)
-- Pasture (zone) at a tile, or nil
function pasture_at(x, y, z)
    for _, zone in ipairs(all_pastures()) do
        if zone.z == z and dfhack.buildings.containsTile(zone, x, y) then return zone end
    end
end

-- The animal that claimed a nest box and its pasture, if that pasture does
-- not hold the box: a pastured animal cannot leave its pasture, so it never
-- sits on that box. (The game broods her eggs there anyway: the incubation
-- counts on with the claim alone, measured 2026-12-18 with elk bird 760 a
-- level away. But no other hen can use the box.)
function nest_claim_away(b)
    if not b.claimed_by or b.claimed_by < 0 then return nil end
    local u = df.unit.find(b.claimed_by)
    if not u or dfhack.units.isDead(u) then return nil end
    local here = pasture_of(u)
    if not here then return nil end
    local box_zone = pasture_at(b.x1, b.y1, b.z)
    if box_zone and box_zone.id == here then return nil end
    -- only while she is on her pasture: an animal assigned but not yet led
    -- there (or just trained somewhere else) still walks around and can
    -- reach the box (2026-12-18: elk bird G1 D2, trained on the surface,
    -- claimed a box next to her while her pasture was a level below)
    local zone = df.building.find(here)
    if not zone or u.pos.z ~= zone.z or not dfhack.buildings.containsTile(zone, u.pos.x, u.pos.y) then return nil end
    return u, zone
end

-- Hens on a pasture keep claiming nest boxes outside it, which they can
-- never reach (seen 2026-12-18: one peahen held three boxes at once, a
-- T-rex's box went to a peahen on another pasture). Every 100 ticks such
-- claims are released, unless the box holds the claimant's own eggs: the
-- game broods them as long as the claim stands (user 2026-12-18: keep
-- those). The claim lives on the box alone (claimed_by, claim_timeout).
-- A mother moved to another pasture away from her clutch (by hand: the
-- sorting leaves brooding mothers alone) has a day to come back, like a
-- real clutch that survives some hours without warmth (user 2026-12-18).
-- After that the eggs are cold: the claim is released, so the game stops
-- brooding them, and the eggs are allowed again for the kitchen.
-- state.nest_away: [nest box id] = tick the mother was first seen away.
STALE_CLAIM_TICKS = 100
EGGS_COLD_TICKS = 1200   -- a day
last_claim_check = last_claim_check or 0
function release_stale_claims()
    local t = now()
    if t >= last_claim_check and t - last_claim_check < STALE_CLAIM_TICKS then return false end
    last_claim_check = t
    state.nest_away = state.nest_away or {}
    local away, changed = state.nest_away, false
    local seen = {}
    for _, b in ipairs(df.global.world.buildings.other.NEST_BOX) do
        local u = nest_claim_away(b)
        if u then
            local own = {}
            for _, egg in ipairs(df.global.world.items.other.EGG) do
                if egg.hatchling_mother_id == u.id then
                    local x, y, z = dfhack.items.getPosition(egg)
                    if x == b.x1 and y == b.y1 and z == b.z then table.insert(own, egg) end
                end
            end
            local k = key(b.id)
            if #own == 0 then
                b.claimed_by = -1
                b.claim_timeout = 0
            elseif not away[k] then
                away[k] = t
                seen[k] = true
                changed = true
            elseif t - away[k] >= EGGS_COLD_TICKS then
                -- cold: given up
                local n = 0
                for _, egg in ipairs(own) do
                    egg.flags.forbid = false
                    n = n + egg.stack_size
                    local rec = state.eggs and state.eggs[key(egg.id)]
                    if rec then rec.freed = true end
                end
                b.claimed_by = -1
                b.claim_timeout = 0
                local cr = df.creature_raw.find(u.race)
                table.insert(pending_announcements, {text = T('announce_clutch_cold', n, cr and cr.name[0] or '?'), -- EN: "A clutch of %d %s eggs got cold: its mother w..."
                    unit = u.id})
                away[k] = nil
                changed = true
            else
                seen[k] = true
            end
        end
    end
    for k in pairs(away) do
        if not seen[k] then away[k] = nil changed = true end   -- she is back, or the clutch is gone
    end
    return changed
end

-- unit id -> true for mothers with fertile eggs in a nest box they claimed
-- and can reach; built once per tick
brood_claims_cache = brood_claims_cache or {}
function brooding_claim(u)
    local t = now()
    if brood_claims_cache.t ~= t then
        local boxes, map = {}, {}
        for _, b in ipairs(df.global.world.buildings.other.NEST_BOX) do
            if b.claimed_by and b.claimed_by >= 0 then boxes[b.x1 .. ',' .. b.y1 .. ',' .. b.z] = b end
        end
        if next(boxes) then
            for _, egg in ipairs(df.global.world.items.other.EGG) do
                if egg.egg_flags.fertile then
                    local x, y, z = dfhack.items.getPosition(egg)
                    local b = x and boxes[x .. ',' .. y .. ',' .. z]
                    if b and egg.hatchling_mother_id == b.claimed_by and not nest_claim_away(b) then
                        map[b.claimed_by] = true
                    end
                end
            end
        end
        brood_claims_cache = {t = t, map = map}
    end
    return brood_claims_cache.map[u.id] == true
end

function sort_reason(u, take_placed, from_breeding)
    if dfhack.units.isDead(u) or not dfhack.units.isFortControlled(u) or dfhack.units.isCitizen(u)
        or not dfhack.units.isAnimal(u) then return end
    if u.flags1.caged or u.flags1.chained then return nil, 'caged' end
    -- a mother on her clutch stays with it (moved away she can no longer
    -- reach her nest box)
    if brooding_claim(u) then return nil, 'brooding' end
    if u.relationship_ids.PetOwner ~= -1 then return nil, 'pet' end
    if not setting('sort_hunters', false) and hunt_or_war(u) then return nil, 'hunt' end
    local sex = dfhack.units.isFemale(u) and 'f' or dfhack.units.isMale(u) and 'm'
    if not sex then return end
    if take_placed == nil then take_placed = not setting('sort_respect', true) end
    local now = pasture_of(u)
    if now then
        local k = key(u.id)
        local mine = (state.mod_pasture or {})[k]
        if from_breeding == true and pasture_role(now) == 'b' then return sex end   -- O: out of the breeding boxes
        -- standing with a partner of a saved pair (e.g. young females put
        -- with their future stud): kept together, also by the automatic
        if with_other_pair(u) then return nil, 'pair' end
        if pasture_role(now) == 'b' then
            -- automatic: young born there (recorded as the mod's) leave
            if from_breeding == 'auto' and mine == now then return sex end
            return nil, 'box'
        end
        if pasture_role(now) == sex then return nil, 'right' end
        if mine ~= now then
            -- the player put it there (or moved it since): never touched
            -- again, unless he asked for it
            if mine and state.mod_pasture then state.mod_pasture[k] = nil end
            if not take_placed then return nil, 'placed' end
        end
    end
    return sex
end

-- Puts animals on the pastures of their sex, each where it takes the least
-- share: grazers by grass tiles, others by tiles, counting every species
-- already there. Returns moved, stayed (already right), and a table of the
-- sexes with no pasture ({f = n, m = n}).
-- How well a pasture of the right sex fits a species, lower is better:
-- 1 marked for it, 2 not marked and the species already stands there,
-- 3 not marked and empty, 4 not marked with only other species, 5 marked
-- for other species. Shared pastures (one for all species) still work, a
-- pasture of another species is only used when nothing else is left.
-- self_here: the animal itself stands there (it does not count)
function pen_tier(p, race, token, self_here)
    if p.marked then return (token and p.marked[token]) and 1 or 5 end
    local own = self_here and 1 or 0
    if (p.races[race] or 0) > own then return 2 end
    if (p.n or 0) <= own then return 3 end
    return 4
end

-- An animal on a pasture of its sex moves on when the mod put it there (or
-- the player allows moving placed ones) and a pasture that fits its species
-- better exists, e.g. a young smilodon the old sorting put with the dogs
function better_pen_free(u, here, pens, take_placed, from_breeding)
    local _, why = sort_reason(u, take_placed, from_breeding)
    if why ~= 'right' then return false end   -- pair, cage, pet ... stay
    if take_placed == nil then take_placed = not setting('sort_respect', true) end
    if not take_placed and (state.mod_pasture or {})[key(u.id)] ~= here then return false end
    local token, now_tier = race_token(u.race), nil
    for _, p in ipairs(pens) do
        if p.zone.id == here then now_tier = pen_tier(p, u.race, token, true) end
    end
    if not now_tier then return false end
    local grazer = is_grazer(u)
    for _, p in ipairs(pens) do
        if p.zone.id ~= here and not (grazer and p.grass == 0)
            and pen_tier(p, u.race, token, false) < now_tier then
            return true
        end
    end
    return false
end

-- Compares two lists of numbers, first entry first
function sort_key_less(a, b)
    for i = 1, #a do
        if a[i] ~= b[i] then return a[i] < b[i] end
    end
    return false
end

function sort_onto_pastures(units, take_placed, from_breeding)
    local pens = {f = {}, m = {}}
    for _, zone in ipairs(all_pastures()) do
        local role = pasture_role(zone.id)
        if pens[role] then
            local st, o = pasture_stats(zone), pasture_occupants(zone)
            local races = {}   -- race -> animals of it there
            for r, c in pairs(o.by_race) do races[r] = c.f + c.m end
            local marked = (state.pasture_species or {})[key(zone.id)]
            table.insert(pens[role], {zone = zone, area = st.area, grass = st.grass,
                load = o.load, grazer_load = o.grazer_load, races = races, n = o.n,
                marked = marked and next(marked) and marked or nil})
        end
    end
    local moved, stayed, missing = 0, 0, {}
    -- the largest animals first, so they get the roomiest places
    local list = {}
    for _, u in ipairs(units) do
        local sex = dfhack.units.isFemale(u) and 'f' or dfhack.units.isMale(u) and 'm'
        local here = pasture_of(u)
        if sex and here and pasture_role(here) == sex and not dfhack.units.isDead(u) then
            if better_pen_free(u, here, pens[sex], take_placed, from_breeding) then
                table.insert(list, {u = u, role = sex, w = pasture_weight(u), from = here})
            else
                stayed = stayed + 1   -- already on a fitting pasture of its sex
            end
        else
            local role = sort_role(u, take_placed, from_breeding)
            if role then table.insert(list, {u = u, role = role, w = pasture_weight(u)}) end
        end
    end
    table.sort(list, function(a, b) return a.w > b.w end)
    for _, item in ipairs(list) do
        local u, role = item.u, item.role
        local here = pasture_of(u)
        local grazer = is_grazer(u)
        local token = race_token(u.race)
        local best, best_key
        for _, p in ipairs(pens[role]) do
            local share = grazer and (p.grazer_load + item.w) / math.max(p.grass, 0.5)
                or (p.load + item.w) / math.max(p.area, 1)
            local k = {grazer and p.grass == 0 and 1 or 0,   -- a grazer needs grass first
                pen_tier(p, u.race, token, p.zone.id == here), share}
            if not best or sort_key_less(k, best_key) then best, best_key = p, k end
        end
        if not best then
            missing[role] = (missing[role] or 0) + 1
        elseif best.zone.id == item.from then
            stayed = stayed + 1   -- nothing better left after all
        else
            assign_pasture(u, best.zone)
            state.mod_pasture = state.mod_pasture or {}
            state.mod_pasture[key(u.id)] = best.zone.id
            if item.from then
                for _, p in ipairs(pens[role]) do
                    if p.zone.id == item.from then
                        p.load, p.n = p.load - item.w, p.n - 1
                        p.races[u.race] = (p.races[u.race] or 1) - 1
                        if p.races[u.race] <= 0 then p.races[u.race] = nil end
                        if grazer then p.grazer_load = p.grazer_load - item.w end
                    end
                end
            end
            best.load, best.n = best.load + item.w, best.n + 1
            best.races[u.race] = (best.races[u.race] or 0) + 1   -- the next ones of the species follow it
            if grazer then best.grazer_load = best.grazer_load + item.w end
            moved = moved + 1
        end
    end
    return moved, stayed, missing
end

-- Animals of a species on breeding boxes that O may move out; mothers
-- brooding a clutch stay (they would leave the eggs). Returns the list and
-- the number that stay brooding.
function breeding_box_animals(race)
    local brooding = brooding_mothers()
    local list, stay = {}, 0
    for _, u in ipairs(herd_animals(race)) do
        local here = pasture_of(u)
        if here and pasture_role(here) == 'b' then
            if brooding[u.id] or brooding_claim(u) then stay = stay + 1 else table.insert(list, u) end
        end
    end
    return list, stay
end

function auto_sort_on(race)
    local t = race_token(race)
    return t ~= nil and (state.auto_sort or {})[t] == true
end

function set_auto_sort(race, on)
    local t = race_token(race)
    if not t then return end
    state.auto_sort = state.auto_sort or {}
    state.auto_sort[t] = on or nil
end

-- Once a day: young born in the fort go onto the pastures of their sex a
-- week before they grow up (species in the programme with automatic
-- sorting), so they can be looked at in the breeding box until then. Young
-- that grew up in the last four weeks are caught too.
AUTO_SORT_BEFORE = 7 / 336    -- years
YOUNG_HUNGER_SORT = 20000     -- young grazers without grass go at this hunger (fed ones stay near 10,000)
AUTO_SORT_AFTER = 28 / 336
function auto_sort_daily()
    if not next(state.auto_sort or {}) then return end
    local list = {}
    for _, u in ipairs(herd_animals()) do
        if state.children[key(u.id)] and in_programme(u.race) and auto_sort_on(u.race) then
            local caste = df.creature_raw.find(u.race).caste[u.caste]
            local grown = caste.misc.child_age or 0
            local age = dfhack.units.getAge(u, true) or 0
            -- young grazers without grass (a breeding box without grass, or
            -- no pasture at all) go at once, before they get hungry
            local here_ = pasture_of(u)
            -- (once they start to get hungry, so they can still be seen in
            -- the breeding box for a while: about one to two weeks)
            local no_grass = is_grazer(u) and age < grown and u.counters2.hunger_timer >= YOUNG_HUNGER_SORT
                and (not here_ or pasture_stats(df.building.find(here_)).grass == 0)
            if no_grass or (age >= grown - AUTO_SORT_BEFORE and age <= grown + AUTO_SORT_AFTER) then
                -- the game puts young on their mother's pasture at birth: that
                -- counts as placed by the mod, not by the player
                local here, mother = pasture_of(u), df.unit.find(state.children[key(u.id)].mother or -1)
                state.mod_pasture = state.mod_pasture or {}
                if here and not state.mod_pasture[key(u.id)] and mother and pasture_of(mother) == here then
                    state.mod_pasture[key(u.id)] = here
                end
                table.insert(list, u)
            end
        end
    end
    if #list > 0 then return (sort_onto_pastures(list, nil, 'auto')) > 0 end
end

-- Closest relation between two recorded animals, as a text key, or nil
function relation_key(a, b)
    local function parents(id) local m, f = parents_of(id) return {m, f} end
    local pa, pb = parents(a), parents(b)
    for _, p in ipairs(pa) do if p == b then return 'rel_parent' end end
    for _, p in ipairs(pb) do if p == a then return 'rel_child' end end
    if pa[1] ~= -1 and pa[1] == pb[1] and pa[2] ~= -1 and pa[2] == pb[2] then return 'rel_siblings' end
    for _, x in ipairs(pa) do
        for _, y in ipairs(pb) do
            if x ~= -1 and x == y then return 'rel_half_siblings' end
        end
    end
    for _, p in ipairs(pa) do
        if p ~= -1 then for _, g in ipairs(parents(p)) do if g == b then return 'rel_grandparent' end end end
    end
    for _, p in ipairs(pb) do
        if p ~= -1 then for _, g in ipairs(parents(p)) do if g == a then return 'rel_grandchild' end end end
    end
end

-- List whose selected row lies on the hatched band of DF's lists (the rows
-- carry their own colours, so the usual cursor colour would not show), with a
-- yellow arrow in the first column. The rows leave that column free. A click
-- on the arrow column only moves the arrow (no opening); a click on the text
-- works as in every list. Rows with skip = true (headings) are passed over.
MarkedList = defclass(MarkedList, widgets.List)

function MarkedList:moveCursor(delta, force_cb)
    MarkedList.super.moveCursor(self, delta, force_cb)
    local step = (delta or 0) < 0 and -1 or 1
    for _ = 1, #self.choices do
        local choice = self.choices[self.selected]
        if not (choice and choice.skip) then return end
        MarkedList.super.moveCursor(self, step, force_cb)
    end
end

function MarkedList:onInput(keys)
    if keys._MOUSE_L then
        local x = self:getMousePos()
        local idx = self:getIdxUnderMouse()
        if idx and self.choices[idx] and self.choices[idx].skip then return true end
        if x and idx and x < 1 then
            self:setSelected(idx)
            return true
        end
    end
    return MarkedList.super.onInput(self, keys)
end

function MarkedList:onRenderBody(dc)
    MarkedList.super.onRenderBody(self, dc)
    local idx = self:getSelected()
    if not idx or idx < self.page_top or idx > self.page_top + self.page_size - 1 then return end
    local row = (idx - self.page_top) * self.row_height
    local y = dc.y1 + row
    dc:seek(0, row):char(16, COLOR_YELLOW)   -- arrow in the free first column
    if dfhack.screen.inGraphicsMode() then
        local tiles = row_tiles()
        pcall(function()
            local put = lower_writer(dc)
            local band = tiles.band[1]
            for col = 0, dc.width - 2 do put(band, dc.x1 + col, y) end
            put(tiles.band_end[1], dc.x1 + dc.width - 1, y)
        end)
    end
end

-- Asks before a pair is saved: only Enter (or a click on "save") saves it,
-- n saves it with a note why the two were paired (shown in the herd book),
-- Esc or a right click closes without saving. For a pair that is already
-- saved it only says so; n changes its note.
PairSavedScreen = defclass(PairSavedScreen, gui.ZScreen)
PairSavedScreen.ATTRS{focus_path = 'bloodlines/pair_saved', defocusable = false,
    pair = DEFAULT_NIL, known = false}

function PairSavedScreen:init()
    local fu, mu = df.unit.find(self.pair.w), df.unit.find(self.pair.m)
    local f_name = fu and dfhack.units.getReadableName(fu) or '?'
    local m_name = mu and dfhack.units.getReadableName(mu) or '?'
    local message = T(self.known and 'pair_known' or 'pair_confirm')
    local hint = self.known and {
            {key = 'SELECT', key_sep = ': ', text = T('ok') .. '   ', on_activate = function() self:dismiss() end}, -- EN: "OK"
            {key = 'CUSTOM_N', key_sep = ': ', text = T('pair_note_change'), on_activate = function() self:note() end}} -- EN: "note why they were paired"
        or {
            {key = 'SELECT', key_sep = ': ', text = T('pair_confirm_save') .. '   ', on_activate = function() self:save() end}, -- EN: "save"
            {key = 'CUSTOM_N', key_sep = ': ', text = T('pair_confirm_note') .. '   ', on_activate = function() self:note() end}, -- EN: "save with a note"
            {key = 'LEAVESCREEN', key_sep = ': ', text = T('pair_confirm_cancel'), on_activate = function() self:dismiss() end}} -- EN: "cancel"
    local hint_w = 0
    for _, tok in ipairs(hint) do hint_w = hint_w + #tok.text + 2 + (tok.key == 'LEAVESCREEN' and 3 or tok.key == 'SELECT' and 5 or 1) end
    local w = math.max(#f_name + 3 + #m_name, #message, hint_w, 30) + 4
    self:addviews{widgets.Window{view_id = 'pair_saved_window', frame_title = T('pair_saved_title'), frame = {w = w, h = 9}, -- EN: "Pair"
        subviews = {
            widgets.Label{frame = {t = 0, l = 0}, text = {
                {text = f_name, pen = COLOR_LIGHTMAGENTA}, ' + ', {text = m_name, pen = COLOR_LIGHTCYAN}, NEWLINE,
                {text = message, pen = self.known and COLOR_YELLOW or COLOR_WHITE}, NEWLINE,
                {text = self.pair.note or '', pen = COLOR_LIGHTCYAN}}},
            clickable_tokens(ClickLabel{frame = {b = 0, l = 0}, text = hint}),
        }}}
    -- clears the pictures of the windows below in its area (see clear_anchored)
    local win = self.subviews.pair_saved_window
    function win:onRenderFrame(dc, rect)
        widgets.Window.onRenderFrame(self, dc, rect)
        if dfhack.screen.inGraphicsMode() then pcall(clear_anchored, rect) end
    end
end

-- adds the pair to the herd book (once)
function PairSavedScreen:store()
    if self.known then return end
    state.paare = state.paare or {}
    table.insert(state.paare, self.pair)
    self.known = true
    persist()
    refresh_herdbook()
end

function PairSavedScreen:save()
    self:store()
    self:dismiss()
end

function PairSavedScreen:note()
    self:store()
    local pair = self.pair
    self:dismiss()
    limit_input(input_prompt(T('pair_note_title'), -- EN: "Note for the pair"
        {{text = T('note_prompt', NOTE_MAX), pen = COLOR_GREY}}, nil, pair.note or '', -- EN: "A short note (max. %d characters), empty = de..."
        function(text)
            text = (text or ''):sub(1, NOTE_MAX):match('^%s*(.-)%s*$')
            pair.note = text ~= '' and text or nil
            persist()
            refresh_herdbook()
        end, nil, NOTE_MAX + 4), NOTE_MAX)
end

function PairSavedScreen:onInput(keys)
    if keys.CUSTOM_N then self:note() return true end
    if keys.SELECT then
        if self.known then self:dismiss() else self:save() end
        return true
    end
    if keys.LEAVESCREEN or keys._MOUSE_R then
        self:dismiss()   -- closes without saving
        return true
    end
    return PairSavedScreen.super.onInput(self, keys)
end

-- The window of the two lists can be widened: the lists share its width, and
-- the name columns grow with it
PairListWindow = defclass(PairListWindow, widgets.Window)
PairListWindow.ATTRS{planner = DEFAULT_NIL}

function PairListWindow:postUpdateLayout(frame_body)
    local p = self.planner
    if not p or not frame_body then return end
    local half = frame_body.width // 2
    if half == p.list_half then return end
    p.list_half = half
    p.females.frame = {t = 1, l = 0, w = half - 2, b = 3}
    p.males.frame = {t = 1, l = half, r = 0, b = 3}
    p.subviews.m_head.frame = {t = 0, l = half}
    -- female row: star 3, name, "pregnant"/"young" 10; male row: star 3,
    -- name, inbreeding 9, relation and "young" 22
    -- room for the longest state word (young / pregnant / fertilized) and the scroll bar
    local state_w = math.max(#T('hb_young_one'), #T('preg_yes'), #T('preg_eggs'))
    p.f_name_w = math.max(24, half - 2 - 5 - state_w)
    p.m_name_w = math.max(22, frame_body.width - half - 34)
    self:updateSubviewLayout(frame_body)
    local _, fc = p.females:getSelected()
    local _, mc = p.males:getSelected()
    p:fill_females(fc and fc.id)
    p:fill_males(mc and mc.id)
    p:update_heads()
end

PairPlannerScreen = defclass(PairPlannerScreen, gui.ZScreen)
PairPlannerScreen.ATTRS{focus_path = 'bloodlines/pairs', defocusable = false,   -- see DetailsScreen
    unit_id = DEFAULT_NIL, partner_id = DEFAULT_NIL}

-- Females on the left, males on the right, each list under its details
-- window. The male list shows the inbreeding of the young and the relation to
-- the selected female. Up/Down move in the active list, Left/Right switch.
function PairPlannerScreen:init()
    local u = df.unit.find(self.unit_id)
    self.race = u.race
    local first_f = dfhack.units.isFemale(u) and self.unit_id or self.partner_id
    local first_m = dfhack.units.isFemale(u) and self.partner_id or self.unit_id
    self.active = dfhack.units.isFemale(u) and 'f' or 'm'
    -- young animals only on request (off at every opening), unless the
    -- planner is opened from a young animal
    self.show_young = not dfhack.units.isAdult(u)
    -- two narrow windows between DF's buttons on the left edge and its
    -- minimap, below the top bar: the game draws those over DFHack windows
    local sw, sh = dfhack.screen.getWindowSize()
    local list_h, top = 15, 4
    local win_w = COMPACT_WIDTH + 4
    local top_h = math.max(30, math.min(51, sh - list_h - top))
    local left_l = 5   -- right of DF's round buttons on the left edge
    self.left = DetailsWindow{unit_id = self.unit_id, passive = true, compact = true,
        frame_title = T('pair_female_title'), frame = {l = left_l, t = top, w = win_w, h = top_h}} -- EN: "Female"
    self.right = DetailsWindow{unit_id = self.unit_id, passive = true, compact = true,
        frame_title = T('pair_male_title'), frame = {l = left_l + win_w + 1, t = top, w = win_w, h = top_h}} -- EN: "Male"
    self.females = MarkedList{frame = {t = 1, l = 0, w = win_w - 4, b = 3},
        on_select = function(_, choice) self:picked('f', choice) end}
    self.males = MarkedList{frame = {t = 1, l = win_w + 1, r = 0, b = 3},
        on_select = function(_, choice) self:picked('m', choice) end}
    local cr = df.global.world.raws.creatures.all[u.race]
    local name = cr and cr.name[1] or ''
    self:addviews{self.left, self.right, PairListWindow{planner = self, resizable = true,
        frame_title = T('pair_title', to_cp437(name:sub(1, 1):upper() .. name:sub(2))), -- EN: "Pair planner: %s"
        frame = {l = left_l, w = 2 * win_w + 1, b = 0, h = list_h},
        subviews = {
            widgets.Label{view_id = 'f_head', frame = {t = 0, l = 0}, text = ''},
            widgets.Label{view_id = 'm_head', frame = {t = 0, l = win_w + 1}, text = ''},
            self.females, self.males,
            clickable_tokens(ClickLabel{frame = {b = 1, l = 0}, text = {
                {key = 'SELECT', key_sep = ': ', text = T('pair_save') .. '   ', -- EN: "Save the pair"
                 on_activate = function() self:save_pair() end},
                {key = 'CUSTOM_W', key_sep = ': ', text = T('hb_pair_pasture') .. '   ', -- EN: "Put both on a pasture"
                 on_activate = function() self:to_pasture() end},
                -- the selected female and male are a saved pair already
                {text = function() return self:pair_known() and T('pair_is_saved') or '' end, pen = COLOR_LIGHTGREEN}, -- EN: "saved as a pair"
                -- and its note, if it has one
                {text = function()
                    local pair = self:pair_known()
                    return pair and pair.note and ('  ' .. pair.note) or ''
                end, pen = COLOR_LIGHTCYAN}}}),
            clickable_tokens(ClickLabel{frame = {b = 0, l = 0}, text = {
                {key = 'CUSTOM_L', key_sep = ': ', text = T('pair_freeze') .. ' ', -- EN: "Keep the order of the males"
                 on_activate = function() self:toggle_freeze() end},
                {text = function() return self.frozen and T('on') or T('off') end, -- EN: "On" | "Off"
                 pen = function() return self.frozen and COLOR_LIGHTGREEN or COLOR_GREY end},
                {text = '   '},
                {key = 'CUSTOM_J', key_sep = ': ', text = T('pair_young') .. ' ', -- EN: "Young too"
                 on_activate = function() self:toggle_young() end},
                {text = function() return self.show_young and T('on') or T('off') end, -- EN: "On" | "Off"
                 pen = function() return self.show_young and COLOR_LIGHTGREEN or COLOR_GREY end},
                {text = '   ' .. T('pair_keys'), pen = COLOR_GREY}}}), -- EN: "Up/Down: animal  Left/Right: list"
        }}}
    self:fill_females(first_f)
    self:fill_males(first_m)
    self:update_heads()
end

local function star_name_tokens(v, width)
    local star = favourite_of(v.id)
    return {text = ' ' .. FAV_GLYPH, pen = star or COLOR_DARKGREY}, ' ',
        {text = pad(dfhack.units.getReadableName(v), width - 1) .. ' ', pen = COLOR_WHITE}
end

-- may appear in the lists: able to breed now, or young (if shown) that will be
function PairPlannerScreen:eligible(v)
    if can_breed(v) then return true end
    if not self.show_young or dfhack.units.isAdult(v) then return false end
    local ok, gelded = pcall(dfhack.units.isGelded, v)
    return not (ok and gelded) and animal_interested(v) ~= false
end

function PairPlannerScreen:toggle_young()
    self.show_young = not self.show_young
    local _, fc = self.females:getSelected()
    local _, mc = self.males:getSelected()
    self:fill_females(fc and fc.id)
    self:fill_males(mc and mc.id)
end

function PairPlannerScreen:fill_females(select_id)
    local rows = {}
    for _, v in ipairs(herd_animals(self.race)) do
        if dfhack.units.isFemale(v) and self:eligible(v) then
            local note = note_of(v.id)
            local a, b, c = star_name_tokens(v, self.f_name_w or 28)
            local young = not dfhack.units.isAdult(v)
            table.insert(rows, {id = v.id, star = favourite_of(v.id), name = dfhack.units.getReadableName(v),
                text = {a, b, c, {text = young and T('hb_young_one') or v.pregnancy_timer > 0 and preg_word(v) or '', -- EN: "young"
                    pen = young and COLOR_GREY or COLOR_LIGHTCYAN},
                    {text = note and ('  ' .. note) or '', pen = COLOR_LIGHTCYAN}}})
        end
    end
    table.sort(rows, function(x, y)
        if (x.star ~= nil) ~= (y.star ~= nil) then return x.star ~= nil end
        return x.name < y.name
    end)
    self:set_rows(self.females, rows, select_id)
end

-- both lists again after a star changed, the same animals selected
function PairPlannerScreen:refresh_stars()
    local _, f = self.females:getSelected()
    local _, m = self.males:getSelected()
    local fid, mid = f and f.id, m and m.id
    self:fill_females(fid)
    self:fill_males(mid)
end

-- males, the least related to the selected female first
function PairPlannerScreen:fill_males(select_id)
    local _, fc = self.females:getSelected()
    local female = fc and fc.id
    local rows = {}
    for _, v in ipairs(herd_animals(self.race)) do
        if dfhack.units.isMale(v) and self:eligible(v) then
            local coi = female and inbreeding_coefficient(female, v.id) or 0
            local rel = female and relation_key(female, v.id)   -- what the male is to her
            local a, b, c = star_name_tokens(v, self.m_name_w or 26)
            table.insert(rows, {id = v.id, coi = coi, star = favourite_of(v.id), name = dfhack.units.getReadableName(v),
                text = {a, b, c,
                    {text = rpad(decimal(coi * 100, 1) .. '%', 7) .. '  ', pen = coi > 0 and COLOR_YELLOW or COLOR_GREY},
                    {text = rel and (T(rel) .. ' ') or '', pen = COLOR_LIGHTRED},
                    {text = not dfhack.units.isAdult(v) and T('hb_young_one') or '', pen = COLOR_GREY}}}) -- EN: "young"
        end
    end
    local order = self.frozen and self.male_order
    table.sort(rows, function(x, y)
        if order then   -- frozen: keep the order the player last saw
            local px, py = order[x.id] or math.huge, order[y.id] or math.huge
            if px ~= py then return px < py end
        end
        if x.coi ~= y.coi then return x.coi < y.coi end
        if (x.star ~= nil) ~= (y.star ~= nil) then return x.star ~= nil end
        return x.name < y.name
    end)
    self.male_order = {}
    for i, r in ipairs(rows) do self.male_order[r.id] = i end
    self:set_rows(self.males, rows, select_id)
end

-- Why a list is empty: no animal of that sex at all, only young ones (while
-- young are hidden), or adults that cannot breed. Returns title and lines.
function PairPlannerScreen:none_text(female)
    local young, adults, total = 0, 0, 0
    for _, v in ipairs(herd_animals(self.race)) do
        if (female and dfhack.units.isFemale(v)) or (not female and dfhack.units.isMale(v)) then
            total = total + 1
            if not dfhack.units.isAdult(v) then young = young + 1 else adults = adults + 1 end
        end
    end
    local sex = female and 'female' or 'male'
    local title = T('pair_no_' .. sex)
    local lines = {}
    if total == 0 then
        table.insert(lines, T('pair_none_' .. sex))
    else
        if young > 0 and not self.show_young then
            table.insert(lines, T('pair_young_count_' .. sex, young))
        end
        if adults > 0 then
            table.insert(lines, T('pair_unable_' .. sex, adults))
        end
    end
    return title, lines
end

function PairPlannerScreen:set_rows(list, rows, select_id)
    local selected = 1
    for i, r in ipairs(rows) do if r.id == select_id then selected = i end end
    local female = list == self.females
    local window = female and self.left or self.right
    if #rows == 0 then
        local title, lines = self:none_text(female)
        table.insert(rows, {text = {{text = '  ' .. title, pen = COLOR_GREY}}})
        window:show_none(title, lines)
    end
    self.filling = true
    list:setChoices(rows, selected)
    self.filling = false
    local _, choice = list:getSelected()
    if choice and choice.id then window:show_unit(choice.id) end
end

-- a list's cursor moved (key or mouse): show that animal; a new female
-- re-sorts the males by relationship
function PairPlannerScreen:picked(which, choice)
    if self.filling or not choice or not choice.id then return end
    self.active = which
    if which == 'f' then
        self.left:show_unit(choice.id)
        local _, mc = self.males:getSelected()
        self:fill_males(mc and mc.id)
    else
        self.right:show_unit(choice.id)
    end
    self:update_heads()
end

function PairPlannerScreen:update_heads()
    local function head(which, text)
        return {{text = (self.active == which and '> ' or '  ') .. ' ' .. text,
            pen = self.active == which and COLOR_YELLOW or COLOR_GREY}}
    end
    self.subviews.f_head:setText(head('f', GLYPH.female .. ' ' .. T('pair_females'))) -- EN: "Females"
    self.subviews.m_head:setText(head('m', GLYPH.male .. ' ' .. pad(T('pair_males'), (self.m_name_w or 26) + 1) -- EN: "Males"
        .. pad(T('pair_col_coi'), 9) .. T('pair_col_relation'))) -- EN: "Inbr." | "Relation"
end

-- freezes the order of the male list (or sorts it again by inbreeding)
function PairPlannerScreen:toggle_freeze()
    self.frozen = not self.frozen
    if not self.frozen then
        local _, mc = self.males:getSelected()
        self:fill_males(mc and mc.id)
    end
end

function PairPlannerScreen:pair_ids()
    local _, f = self.females:getSelected()
    local _, m = self.males:getSelected()
    return f and f.id, m and m.id
end

-- the saved pair of the selected female and male, if there is one
function PairPlannerScreen:pair_known()
    local w, m = self:pair_ids()
    for _, pair in ipairs(state.paare or {}) do
        if pair.w == w and pair.m == m then return pair end
    end
end

-- Asks before saving (PairSavedScreen); quiet: saves at once without asking
-- (used by the pasture button, which is an explicit action of its own)
function PairPlannerScreen:save_pair(quiet)
    local w, m = self:pair_ids()
    if not w or not m then return end
    state.paare = state.paare or {}
    for _, pair in ipairs(state.paare) do
        if pair.w == w and pair.m == m then
            if not quiet then PairSavedScreen{pair = pair, known = true}:show() end
            return
        end
    end
    if quiet then
        table.insert(state.paare, {w = w, m = m})
        persist()
    else
        PairSavedScreen{pair = {w = w, m = m}, known = false}:show()
    end
end

function PairPlannerScreen:to_pasture()
    local w, m = self:pair_ids()
    if not w or not m then return end
    -- asks first; the pair is saved only once the two are moved
    pair_to_pasture(w, m, function() self:save_pair(true) end, true)
end

function PairPlannerScreen:onInput(keys)
    local list = self.active == 'f' and self.females or self.males
    if keys.KEYBOARD_CURSOR_LEFT or keys.KEYBOARD_CURSOR_RIGHT then
        self.active = keys.KEYBOARD_CURSOR_LEFT and 'f' or 'm'
        self:update_heads()
        return true
    end
    if keys.KEYBOARD_CURSOR_UP or keys.KEYBOARD_CURSOR_DOWN then
        list:moveCursor(keys.KEYBOARD_CURSOR_UP and -1 or 1)
        return true
    end
    if keys.SELECT then
        self:save_pair()
        return true
    end
    return PairPlannerScreen.super.onInput(self, keys)
end

-- the lists were filled before their size was known: scroll the selected
-- animals into view once the layout is done
function PairPlannerScreen:postUpdateLayout()
    self.filling = true   -- not a choice of the player: keep the active list
    for _, list in ipairs({self.females, self.males}) do
        local i = list:getSelected()
        if i then list:setSelected(i) end
    end
    self.filling = false
end

function PairPlannerScreen:onDismiss()
    pair_screen = nil
    refresh_herdbook()
end

-- The herd book below shows the current page again (a pair or note saved in
-- the planner), with the ► on the same row
function refresh_herdbook()
    if not herdbook_screen then return end
    local book = herdbook_screen.subviews.book
    if not book then return end
    local page = book.subviews.pages:getSelected()
    local list = ({[2] = 'animals', [4] = 'pairs', [6] = 'offspring'})[page]
    local idx = list and book.subviews[list]:getSelected()
    book:set_page(page)
    if idx then book.subviews[list]:setSelected(math.min(idx, math.max(1, #book.subviews[list]:getChoices()))) end
end

function open_pair_planner(unit_id, partner_id)
    local u = unit_id and df.unit.find(unit_id)
    if not u or details_mode() == 'off' then return end
    if pair_screen then pair_screen:dismiss() end
    pair_screen = PairPlannerScreen{unit_id = unit_id, partner_id = partner_id}:show()
end
