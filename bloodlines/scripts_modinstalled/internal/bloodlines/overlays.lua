-- Bloodlines: UI helpers and the overlays on the unit sheet (sections 16-17)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 16. UI helpers

view_sheets = df.global.game.main_interface.view_sheets

local function on_off_screen(v) return v and T('on_lower') or T('off_lower') end -- EN: "on" | "off"

function skill_name(level, console)
    local tr = console and TC or T
    if not level or level < 0 then return tr('skill_none') end
    if ENGLISH['skill_level_' .. level] then return tr('skill_level_' .. level) end
    return tr('skill_legendary')
end

-- Best living animal trainer or caretaker of the fortress, as
-- {level, name, role}. Cached for 2 seconds (it is asked on every frame).
local keeper_cache
local function best_keeper()
    local now_ms = dfhack.getTickCount()
    if keeper_cache and now_ms - keeper_cache.time < 2000 then return keeper_cache end
    local best = {time = now_ms, level = -1}
    local skills = {{df.job_skill.ANIMALTRAIN, 'role_trainer'}, {df.job_skill.ANIMALCARE, 'role_caretaker'}}
    for _, u in ipairs(df.global.world.units.active) do
        if dfhack.units.isCitizen(u) and dfhack.units.isAlive(u) then
            for _, sk in ipairs(skills) do
                local ok, level = pcall(dfhack.units.getNominalSkill, u, sk[1], true)
                if ok and level and level > 0 and level > best.level then
                    -- first and last name only (no nickname or profession), so the line fits
                    local name = dfhack.units.getReadableName(u):gsub(',.*$', ''):gsub(' "[^"]*"', '')
                    best.level, best.name, best.role = level, name, sk[2]
                end
            end
        end
    end
    keeper_cache = best
    return best
end

-- What the details window may show: -1 = window off, 0 = nothing,
-- 1 = values, 2 = values and genes
function knowledge_level()
    local mode = details_mode()
    if mode == 'off' then return -1 end
    if mode == 'always' then return 2 end
    local best = best_keeper()
    if best.level >= SKILL_FOR_GENES then return 2 end
    if best.level >= SKILL_FOR_VALUES then return 1 end
    return 0
end

-- Fertile eggs are only forbidden when the fort can tell them apart: in the
-- skill mode a keeper at Proficient or better is needed.
function eggs_protected()
    if not setting('protect_eggs', DEFAULTS.protect_eggs) then return false end
    return details_mode() ~= 'skill' or knowledge_level() >= 1
end

function keeper_text(console)
    local tr = console and TC or T
    local best = best_keeper()
    if best.level < 1 then return tr('keeper_none') end
    return tr('keeper_best', best.name, skill_name(best.level, console), tr(best.role))
end

-- Splits text at spaces into lines of at most `width` characters. The first
-- line can be shorter (first_width) when something already stands before it.
-- Leading spaces of the text are kept.
function wrap_lines(text, width, first_width)
    local lines = {}
    local line = text:match('^%s*')
    local has_word = false
    local limit = first_width or width
    for word in text:gmatch('%S+') do
        if has_word and #line + 1 + #word > limit then
            table.insert(lines, line)
            line, limit = word, width
        elseif has_word then
            line = line .. ' ' .. word
        else
            line = line .. word
        end
        has_word = true
    end
    table.insert(lines, line)
    return lines
end

-- Label text tokens for wrapped text in one colour; later lines indented
function wrapped(text, width, pen, indent, first_width)
    indent = indent or 0
    local t = {}
    for i, line in ipairs(wrap_lines(text, width - indent, first_width)) do
        if i > 1 then
            table.insert(t, NEWLINE)
            line = (' '):rep(indent) .. line
        end
        table.insert(t, {text = line, pen = pen})
    end
    return t
end

function append(t, tokens)
    for _, x in ipairs(tokens) do table.insert(t, x) end
end

function pad(t, n) t = tostring(t) return #t >= n and t:sub(1, n) or t .. (' '):rep(n - #t) end
function rpad(t, n) t = tostring(t) return #t >= n and t or (' '):rep(n - #t) .. t end

-- Descriptive level like the game uses: steps of 250 around the species median
LEVEL_KEYS = {
    [-4] = 'level_terrible', [-3] = 'level_very_low', [-2] = 'level_low', [-1] = 'level_below_avg',
    [0] = 'level_average', [1] = 'level_above_avg', [2] = 'level_high', [3] = 'level_very_high',
    [4] = 'level_superb',
}
function level_of(value, median)
    local d = value - median
    if math.abs(d) < 250 then return 0 end
    local steps = math.min(4, math.floor(math.abs(d) / 250))
    return d > 0 and steps or -steps
end

function value_color(value, median)
    local level = level_of(value, median)
    if level > 0 then return COLOR_LIGHTGREEN elseif level < 0 then return COLOR_LIGHTRED end
    return COLOR_WHITE
end

-- Name of a colour pattern ("brown", "black/white", eye colours by iris)
raw_word, color_name = nil
do
    -- A word from the game's raws (colour, body part) in the chosen language:
    -- strings key prefix .. word (non-letters as _); without a key the
    -- fallback or the raw word
    function raw_word(prefix, word, fallback)
        local k = prefix .. (word:lower():gsub('[^%w]+', '_'))
        local s = active_strings[k] or ENGLISH[k]
        return s and to_cp437(s) or fallback or word
    end

    local PATTERN_KEYS = {STRIPES = 'pattern_stripes', SPOTS = 'pattern_spots', MOTTLED = 'pattern_mottled'}

    function color_name(pattern_id)
        local pattern = df.descriptor_pattern.find(pattern_id)
        if not pattern then return '?' end
        local function name_of(color_id)
            local c = df.descriptor_color.find(color_id)
            return c and raw_word('color_', c.id, c.name)
        end
        -- eye patterns consist of sclera/pupil/iris: only the iris counts
        local kind = df.pattern_type[pattern.pattern]
        if (kind == 'IRIS_EYE' or kind == 'PUPIL_EYE') and #pattern.colors > 0 then
            local c = name_of(pattern.colors[#pattern.colors - 1])
            if c then return c end
        end
        local names = {}
        for _, color_id in ipairs(pattern.colors) do
            local c = name_of(color_id)
            if c then table.insert(names, c) end
        end
        if #names == 0 then return pattern.id end
        local text = table.concat(names, '/')
        if PATTERN_KEYS[kind] then text = text .. T(PATTERN_KEYS[kind]) end
        return text
    end
end

-- Small filled boxes in a colour's real RGB from the raws, two cells wide.
-- Graphics mode draws generated 8x12 tiles (cached per colour), text mode a
-- block in the nearest console colour. Returns label tokens and their width.
SWATCH_TILES = SWATCH_TILES or {}
SWATCH_EDGE = 0xFF404040   -- dark grey rim, so black shows on black too
function color_swatch(color_id)
    local c = df.descriptor_color.find(color_id)
    if not c then return {}, 0 end
    local fg = c.color + ((c.bold or 0) ~= 0 and 8 or 0)
    if SWATCH_TILES[c.id] == nil and dfhack.screen.inGraphicsMode() then
        local function byte(v) return math.max(0, math.min(255, math.floor(v * 255 + 0.5))) end
        local fill = 0xFF000000 | (byte(c.blue) << 16) | (byte(c.green) << 8) | byte(c.red)
        local function make(left)
            local pixels = {}
            for y = 0, 11 do
                for x = 0, 7 do
                    local p = 0
                    local inside = y >= 1 and y <= 10 and ((left and x >= 1) or (not left and x <= 6))
                    if inside then
                        local edge = y == 1 or y == 10 or (left and x == 1) or (not left and x == 6)
                        p = edge and SWATCH_EDGE or fill
                    end
                    pixels[#pixels + 1] = p
                end
            end
            local ok, handle = pcall(dfhack.textures.createTile, pixels, 8, 12, true)
            return ok and handle or nil
        end
        local l, r = make(true), make(false)
        SWATCH_TILES[c.id] = (l and r) and {l, r} or false
    end
    local tokens = {}
    for i = 1, 2 do
        table.insert(tokens, {tile = function()
            local tiles = SWATCH_TILES[c.id]
            local texpos = tiles and dfhack.textures.getTexposByHandle(tiles[i]) or nil
            return dfhack.pen.parse{ch = 219, fg = fg, tile = texpos}
        end})
    end
    return tokens, 2
end

-- Swatches of a colour pattern: the iris for eyes, else each colour (max. 3)
function pattern_swatches(pattern_id)
    local tokens, width = {}, 0
    local pattern = df.descriptor_pattern.find(pattern_id)
    if not pattern then return tokens, width end
    local ids = {}
    local kind = df.pattern_type[pattern.pattern]
    if (kind == 'IRIS_EYE' or kind == 'PUPIL_EYE') and #pattern.colors > 0 then
        ids = {pattern.colors[#pattern.colors - 1]}
    else
        for _, color_id in ipairs(pattern.colors) do
            if #ids < 3 then table.insert(ids, color_id) end
        end
    end
    for _, color_id in ipairs(ids) do
        local t, w = color_swatch(color_id)
        append(tokens, t)
        width = width + w
    end
    return tokens, width
end

-- Hidden colours an animal is proven to carry: list of {part, color}
local function hidden_color_rows(u)
    local rows = {}
    local carried = u and (state.traeger or {})[key(u.id)]
    if not carried then return rows end
    local caste = caste_of(u)
    for index, pattern in pairs(carried) do
        local mod = caste.color_modifiers[tonumber(index)]
        table.insert(rows, {part = mod and raw_word('part_', mod.part) or '?', color = color_name(pattern)})
    end
    table.sort(rows, function(a, b) return a.part < b.part end)
    return rows
end

function offspring_count(id)
    local n = 0
    for _, c in pairs(state.children) do
        if c.mother == id or c.father == id then n = n + 1 end
    end
    return n
end

-- Screen row of the unit sheet's tabs, remembered for window placement
-- global, so a reload of the mod keeps it (the tabs may be covered by one of
-- the mod's windows when the next window opens)
last_tab_y = last_tab_y

-- Finds the "Overview" tab of the open unit sheet: returns its row and column
local function find_overview_tab()
    local sw, sh = dfhack.screen.getWindowSize()
    for y = 4, math.min(sh - 2, 25) do
        local line = {}
        for x = sw - 100, sw - 1 do
            local tile = dfhack.screen.readTile(x, y)
            line[#line + 1] = tile and tile.ch > 0 and tile.ch < 128 and string.char(tile.ch) or ' '
        end
        local s = table.concat(line):find('Overview')
        if s then
            last_tab_y = y
            return y, sw - 101 + s
        end
    end
end

-- Window frame: with a unit sheet open, below its tabs (DF draws the portrait
-- and tab graphics over DFHack windows); otherwise centred
function window_frame(w, wanted_h, min_h)
    local sw, sh = dfhack.screen.getWindowSize()
    w = math.min(w, sw - 2)
    if view_sheets.open and not last_tab_y then pcall(find_overview_tab) end
    if view_sheets.open and last_tab_y then
        local t = last_tab_y + 2
        local h = math.min(wanted_h, sh - t - 1)
        if h >= min_h then return {w = w, h = h, t = t} end
    end
    return {w = w, h = math.min(wanted_h, sh - 2)}
end

-------------------------------------------------------------------------------
-- 17. Overlays on the unit sheet
--
-- The overlays place themselves relative to the "Overview" tab, because the
-- sheet's layout depends on the window size. A player who moves an overlay in
-- DFHack's overlay settings keeps that position.

function overlay_moved_by_user(self)
    local config = overlay.get_state().config[self.name]
    return config and config.pos and
        (config.pos.x ~= self.default_pos.x or config.pos.y ~= self.default_pos.y)
end

-- Moves the overlay to (tab row + dy, tab column + dx); rescans after resizing
function anchor_to_tabs(self, dy, dx)
    if overlay_moved_by_user(self) then return end
    local sw, sh = dfhack.screen.getWindowSize()
    local scan_key = sw * 100000 + sh
    if scan_key == self.scan_key and self.anchored then return end
    self.scan_key = scan_key
    local y, x = find_overview_tab()
    if not y then self.anchored = false return end
    self.frame.t, self.frame.r, self.frame.l, self.frame.b = y + dy, nil, x + dx, nil
    self.anchored = true
    self:updateLayout(gui.ViewRect{rect = gui.get_interface_rect()})
end

-- Calls self:refresh(unit_id) when another animal is shown or data changed
local function refresh_if_changed(self)
    local id = view_sheets.active_id
    local k = tostring(id) .. ':' .. tostring(data_version)
    if k == self.last_key then return end
    self.last_key = k
    if not pcall(self.refresh, self, id) then
        for _, v in pairs(self.subviews) do v.visible = false end
    end
end

-- Does the game show relations itself? (animal is a historical figure with links)
local function game_shows_relations(u)
    local hf = u and df.historical_figure.find(u.hist_figure_id)
    return hf and #hf.histfig_links > 0
end

-- Where a recorded parent is now: nil = on the map, 'dead', 'left' = alive
-- but no longer on the map (sold, traded, released, wandered off; the game
-- does not tell which), 'gone' = the game no longer keeps the animal at all
local function parent_whereabouts(u)
    if not u then return 'gone' end
    if dfhack.units.isDead(u) then return 'dead' end
    if not dfhack.units.isActive(u) then return 'left' end
end

local WHEREABOUTS_TEXT = {dead = 'unit_dead', left = 'unit_left', gone = 'unit_gone'}

-- "Mother: name (deceased)" as label tokens. Unknown parents (founders) are
-- shown as "unknown", parents that are not on the map in grey with a note.
function parent_text(label_key, parent_id, saved_name)
    if not parent_id or parent_id == -1 then
        return {{text = T(label_key)}, {text = T('unknown'), pen = COLOR_DARKGREY}} -- EN: "unknown"
    end
    local u = df.unit.find(parent_id)
    local name = u and dfhack.units.getReadableName(u) or saved_name or T('unknown') -- EN: "unknown"
    local where = parent_whereabouts(u)
    return {{text = T(label_key)}, {text = name, pen = where and COLOR_GREY or COLOR_LIGHTCYAN},
            {text = where and T(WHEREABOUTS_TEXT[where]) or '', pen = COLOR_DARKGREY}}
end

-- Relations tab: recorded parents, for animals the game shows no relations for
ParentsOverlay = defclass(ParentsOverlay, overlay.OverlayWidget)
ParentsOverlay.ATTRS{
    desc = T('overlay_parents_desc'), -- EN: "Bloodlines: shows recorded parents on the Rel..."
    default_pos = {x = -60, y = 20},
    default_enabled = true,
    version = 2,
    viewscreens = {'dwarfmode/ViewSheets/UNIT/Relations'},
    frame = {w = 56, h = 5},
    overlay_onupdate_max_freq_seconds = 0,
}

function ParentsOverlay:init()
    self:addviews{
        widgets.Label{view_id = 'heading', frame = {t = 0, l = 0}, text = ''},
        widgets.Label{view_id = 'mother', frame = {t = 1, l = 0}, text = '',
            on_click = function() self:show_parent('mother') end},
        widgets.Label{view_id = 'father', frame = {t = 2, l = 0}, text = '',
            on_click = function() self:show_parent('father') end},
        widgets.Label{view_id = 'offspring', frame = {t = 3, l = 0}, text = ''},
    }
end

function ParentsOverlay:show_parent(which)
    local c = state.children[key(view_sheets.active_id)]
    local parent_id = c and c[which]
    if parent_id and parent_id ~= -1 and df.unit.find(parent_id) then
        view_sheets.active_id = parent_id
    end
end

function ParentsOverlay:refresh(id)
    local u = df.unit.find(id)
    local show = u and is_tracked(u) and not game_shows_relations(u)
    for _, v in pairs(self.subviews) do v.visible = show and true or false end
    if not show then return end
    local c = state.children[key(id)] or {}
    self.subviews.heading:setText({{text = T('relations_heading'), pen = COLOR_YELLOW}}) -- EN: "-- Breeding --"
    self.subviews.mother:setText(parent_text('label_mother', c.mother, c.mname))
    self.subviews.father:setText(parent_text('label_father', c.father, c.fname))
    self.subviews.offspring:setText({{text = T('label_offspring')}, -- EN: "Offspring:"
        {text = tostring(offspring_count(id)), pen = COLOR_WHITE}})
end

function ParentsOverlay:onRenderBody(dc)
    refresh_if_changed(self)
    ParentsOverlay.super.onRenderBody(self, dc)
end

-- directly below "No relationships"
function ParentsOverlay:overlay_onupdate()
    anchor_to_tabs(self, 5, -1)
end

-- Overview tab: proven hidden colours, in the third box (empty for animals)
HiddenColorsOverlay = defclass(HiddenColorsOverlay, overlay.OverlayWidget)
HiddenColorsOverlay.ATTRS{
    desc = T('overlay_hidden_colors_desc'), -- EN: "Bloodlines: shows proven hidden colors on the..."
    default_pos = {x = -60, y = 30},
    default_enabled = true,
    version = 2,
    viewscreens = {'dwarfmode/ViewSheets/UNIT/Overview'},
    frame = {w = 58, h = 6},
    overlay_onupdate_max_freq_seconds = 0,
}

function HiddenColorsOverlay:init()
    self:addviews{
        widgets.Label{view_id = 'left', frame = {t = 0, l = 0, w = 26, h = 6}, auto_height = false, text = ''},
        widgets.Label{view_id = 'right', frame = {t = 0, l = 31, w = 26, h = 6}, auto_height = false, text = ''},
    }
end

local function color_row(row)
    return {{text = ' ' .. row.part .. ': '}, {text = row.color, pen = COLOR_LIGHTGREEN}}
end

function HiddenColorsOverlay:refresh(id)
    local u = df.unit.find(id)
    local rows = (u and is_tracked(u)) and hidden_color_rows(u) or {}
    local show = #rows > 0
    for _, v in pairs(self.subviews) do v.visible = show end
    if not show then return end
    -- left: heading and 5 colours, right: up to 6 more
    local left = {{text = T('hidden_heading'), pen = COLOR_YELLOW}} -- EN: "Carries hidden:"
    local right = {}
    for i, row in ipairs(rows) do
        if i <= 5 then
            table.insert(left, NEWLINE)
            append(left, color_row(row))
        elseif i <= 10 or #rows == 11 then
            if #right > 0 then table.insert(right, NEWLINE) end
            append(right, color_row(row))
        else
            table.insert(right, NEWLINE)
            table.insert(right, {text = T('hidden_more', #rows - 10), pen = COLOR_GREY}) -- EN: "+%d more"
            break
        end
    end
    self.subviews.left:setText(left)
    self.subviews.right:setText(right)
end

function HiddenColorsOverlay:onRenderBody(dc)
    refresh_if_changed(self)
    HiddenColorsOverlay.super.onRenderBody(self, dc)
end

-- third box of the overview: 16 rows below the "Overview" tab
function HiddenColorsOverlay:overlay_onupdate()
    anchor_to_tabs(self, 16, -2)
end
