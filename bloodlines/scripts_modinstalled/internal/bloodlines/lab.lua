-- Bloodlines: gene lab of the object testing arena (section 21)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 21. Gene lab (arena only)
--
-- Edits the genes and the fat of one animal; the animal changes at once. The
-- window opens from the breeding details window. Nothing here runs in a
-- fortress. There is no button that rolls offspring: it would spoil the
-- mystery of breeding (user 2026-12-04).

-- Per animal, until the map is unloaded: what it was before the first change
-- (orig) and its attribute values without the effect of its fat (base).
-- Values are always written from the base, so nothing drifts.
lab_data = lab_data or {}

local TRAIT_ROWS = {'size', 'meta'}
-- mental attributes that count in a fight; the others only with the setting
local FIGHT_MENTAL = {WILLPOWER = true, KINESTHETIC_SENSE = true, SPATIAL_SENSE = true}
local GENE_ORDER = {WEAK, STRONG, PRIME, DEFECT}   -- a click goes one step further; also keys 1 to 4
local FAT_BLOCKS = 20                              -- the fat bar: 5 % per block

-- how the body sizes grow with the volume, see resize_body
local BODY_SIZES = {size_base = 1, size_cur = 1, area_base = 2 / 3, area_cur = 2 / 3, length_base = 1 / 3, length_cur = 1 / 3}

function lab_forget() lab_data = {} end

-- The genes of a row, {kind = 'p' | 'm' | 't' (trait), a = attribute or trait}
function lab_genes(u, row)
    if row.kind == 't' then return (trait_genes(u, u.id, row.a)) end
    local g = get_genotype(u, u.id, u.race, u.caste)
    return g and g[row.kind][row.a]
end

local function each_attribute(u, fn)
    for _, a in ipairs(PHYSICAL) do fn('p', a, u.body.physical_attrs[a]) end
    local soul = soul_of(u)
    if soul then for _, a in ipairs(MENTAL) do fn('m', a, soul.mental_attrs[a]) end end
end

function lab_entry(u)
    local k = key(u.id)
    if lab_data[k] then return lab_data[k] end
    local e = {base = {p = {}, m = {}}, orig = {p = {}, m = {}, genes = {}, fat = u.counters2.stored_fat, size = {}}}
    each_attribute(u, function(kind, a, obj)
        e.base[kind][a] = obj.value
        e.orig[kind][a] = {value = obj.value, max = obj.max_value}
        e.orig.genes[a] = lab_genes(u, {kind = kind, a = a})
    end)
    for _, a in ipairs(TRAIT_ROWS) do e.orig.genes[a] = lab_genes(u, {kind = 't', a = a}) end
    for _, d in ipairs(size_dims(u.race, u.caste)) do e.orig.size[d.i] = u.appearance.body_modifiers[d.i] end
    e.orig.volume, e.orig.blood, e.orig.body = volume_factor(u), u.body.blood_max, {}
    for field in pairs(BODY_SIZES) do e.orig.body[field] = u.body.size_info[field] end
    lab_data[k] = e
    return e
end

-- Writes one attribute: its base value and the percent its fat adds or takes
local function write_attribute(u, kind, a)
    local obj = attribute_of(u, kind, a)
    if not obj then return end
    set_attribute(obj, lab_entry(u).base[kind][a], math.floor(att_range(u.race, u.caste, kind, a)[3]))
    if kind ~= 'p' then return end
    local mods = (state.fett_mod or {})[key(u.id)] or {}
    for short, attr in pairs(FAT_ATTRS) do
        if attr == a and (mods[short] or 0) ~= 0 then scale_attribute(obj, 0, mods[short]) end
    end
end

-- The effect of the animal's fat, after its fat or its metabolism changed
function lab_apply_fat(u)
    local genes = trait_genes(u, u.id, 'meta')
    if not genes then return end
    lab_entry(u)
    local met = metabolism_of(genes)
    state.fett_mod = state.fett_mod or {}
    state.fett_mod[key(u.id)] = metabolism_on() and fat_effect(u.counters2.stored_fat, met.neutral, met.target) or nil
    for _, a in pairs(FAT_ATTRS) do write_attribute(u, 'p', a) end
end

function lab_set_fat(u, fat)
    lab_entry(u)
    u.counters2.stored_fat = math.floor(math.max(0, math.min(FAT_MAX, fat)))
    lab_apply_fat(u)
end

-- The game works out the body size again when these marks are gone, but only
-- every few hundred ticks. So the lab writes what comes out of it (measured
-- 2026-12-23: size and blood grow with the volume, area with its 2/3 power,
-- length with its 1/3 power).
local function resize_body(u)
    local e, s, b = lab_entry(u), u.body.size_info, u.body
    local f = volume_factor(u) / e.orig.volume
    for field, power in pairs(BODY_SIZES) do
        s[field] = math.max(1, math.floor(e.orig.body[field] * f ^ power + 0.5))
    end
    local full = math.max(1, math.floor(e.orig.blood * f + 0.5))
    b.blood_count = math.floor(b.blood_count * full / math.max(1, b.blood_max) + 0.5)
    b.blood_max = full
    u.appearance.size_modifier = math.floor(volume_factor(u) * 100 + 0.5)
    u.flags3.size_modifier_computed = false
    u.flags3.body_part_relsize_computed = false
end

function lab_set_genes(u, row, genes)
    local e, k = lab_entry(u), key(u.id)
    if row.kind == 't' then
        state.merkmale[k][row.a] = genes
        big_changed('merkmale', k)
        if row.a == 'meta' then lab_apply_fat(u) return end
        for _, d in ipairs(size_dims(u.race, u.caste)) do
            u.appearance.body_modifiers[d.i] = size_value(genes, d.r, u.race)
        end
        resize_body(u)
        return
    end
    local value = math.floor(genetic_value(genes, att_range(u.race, u.caste, row.kind, row.a)) + 0.5)
    state.gen[k][row.kind][row.a] = genes
    heritable_values(u)[row.kind][row.a] = value
    big_changed('gen', k)
    big_changed('erb', k)
    e.base[row.kind][row.a] = value
    write_attribute(u, row.kind, row.a)
end

-- Everything as it was when the lab first saw the animal
function lab_reset(u)
    local e, k = lab_data[key(u.id)], key(u.id)
    if not e then return end
    each_attribute(u, function(kind, a, obj)
        obj.value, obj.max_value = e.orig[kind][a].value, e.orig[kind][a].max
        if state.gen[k] then state.gen[k][kind][a] = e.orig.genes[a] end
        if state.erb[k] then state.erb[k][kind][a] = e.orig[kind][a].value end
    end)
    for _, a in ipairs(TRAIT_ROWS) do
        if state.merkmale[k] then state.merkmale[k][a] = e.orig.genes[a] end
    end
    for i, v in pairs(e.orig.size) do u.appearance.body_modifiers[i] = v end
    resize_body(u)
    u.counters2.stored_fat = e.orig.fat
    if state.fett_mod then state.fett_mod[k] = nil end
    for _, name in ipairs({'gen', 'erb', 'merkmale'}) do big_changed(name, k) end
    lab_data[k] = nil
end

-- The rows of the table for this animal; the fat row is the last one
function lab_rows(u)
    local rows = {}
    for _, a in ipairs(PHYSICAL) do table.insert(rows, {kind = 'p', a = a, name = attr_name(a)}) end
    if soul_of(u) then
        for _, a in ipairs(MENTAL) do
            if FIGHT_MENTAL[a] or mental_shown() then table.insert(rows, {kind = 'm', a = a, name = attr_name(a)}) end
        end
    end
    if #size_dims(u.race, u.caste) > 0 then
        table.insert(rows, {kind = 't', a = 'size', name = T('lab_size')}) -- EN: "Size"
    end
    table.insert(rows, {kind = 't', a = 'meta', name = T('lab_metabolism')}) -- EN: "Metabolism"
    table.insert(rows, {kind = 'fat', name = T('lab_fat')}) -- EN: "Fat"
    return rows
end

-------------------------------------------------------------------------------
-- The table: one row per attribute or trait, every gene two cells wide

local GENE_X, HERIT_X, NOW_X = 21, 47, 55
local function gene_x(i) return GENE_X + 2 * (i - 1) + (i - 1) // 2 end

-- Square or dot and its colour; the partner decides whether a pair acts
local function gene_look(genes, i, row)
    local g = genes:sub(i, i)
    local partner = i % 2 == 1 and genes:sub(i + 1, i + 1) or genes:sub(i - 1, i - 1)
    local meta = row.a == 'meta' and row.kind == 't'
    if g == PRIME then return GLYPH.square, partner == PRIME and COLOR_YELLOW or COLOR_BROWN end
    if g == DEFECT then return GLYPH.square, COLOR_RED end
    if g == STRONG then return GLYPH.square, meta and COLOR_LIGHTCYAN or COLOR_LIGHTGREEN end
    if meta then return GLYPH.square, COLOR_LIGHTMAGENTA end
    return GLYPH.dot, COLOR_GREY
end

LabTable = defclass(LabTable, widgets.Panel)
LabTable.ATTRS{unit_id = DEFAULT_NIL, on_change = DEFAULT_NIL}

function LabTable:init()
    self.row, self.gene = 1, 1
    self.rows = lab_rows(df.unit.find(self.unit_id))
end

function LabTable:onRenderBody(dc)
    local u = df.unit.find(self.unit_id)
    if not u then return end
    dc:seek(2, 0):string(T('col_attribute'), COLOR_YELLOW) -- EN: "Attribute"
    dc:seek(GENE_X, 0):string(T('col_genes'), COLOR_YELLOW) -- EN: "Genes"
    dc:seek(HERIT_X, 0):string(rpad(T('col_genetic'), 7), COLOR_YELLOW) -- EN: "Herit."
    dc:seek(NOW_X, 0):string(rpad(T('col_now'), 7), COLOR_YELLOW) -- EN: "Now"
    for y, row in ipairs(self.rows) do
        local selected = y == self.row
        if selected then dc:seek(0, y):string('\16', COLOR_YELLOW) end
        dc:seek(2, y):string(row.name, selected and COLOR_WHITE or COLOR_GREY)
        local herit, now_
        if row.kind == 'fat' then
            local share = u.counters2.stored_fat / FAT_MAX
            for i = 1, FAT_BLOCKS do
                dc:seek(GENE_X + i - 1, y):string(GLYPH.square, i <= share * FAT_BLOCKS + 0.5 and COLOR_WHITE or COLOR_DARKGREY)
            end
            now_ = ('%d %%'):format(math.floor(share * 100 + 0.5))
        else
            local genes = lab_genes(u, row)
            for i = 1, genes and #genes or 0 do
                local ch, pen = gene_look(genes, i, row)
                if selected and i == self.gene then pen = {fg = pen, bg = COLOR_BLUE} end
                dc:seek(gene_x(i), y):string(ch == GLYPH.dot and ch .. ' ' or ch:rep(2), pen)
            end
            if row.a == 'size' then
                herit = ('%d %%'):format(math.floor(size_volume(genes, u.race, u.caste) * 100 + 0.5))
                now_ = ('%d %%'):format(math.floor(volume_factor(u) * 100 + 0.5))
            elseif row.a == 'meta' then
                herit = ('%d %%'):format(math.floor(metabolism_of(genes).m + 0.5))
            else
                herit = tostring(heritable_values(u)[row.kind][row.a])
                now_ = tostring(attribute_of(u, row.kind, row.a).value)
            end
        end
        if herit then dc:seek(HERIT_X, y):string(rpad(herit, 7), COLOR_GREY) end
        if now_ then dc:seek(NOW_X, y):string(rpad(now_, 7), COLOR_WHITE) end
    end
end

-- What the mouse is over: row, and gene or fat block
function LabTable:spot()
    local x, y = self:getMousePos()
    local row = y and self.rows[y]
    if not row then return end
    if row.kind == 'fat' then
        local block = x - GENE_X + 1
        return y, block >= 0 and block <= FAT_BLOCKS and block or nil
    end
    for i = 1, 2 * GENE_PAIRS do
        if x == gene_x(i) or x == gene_x(i) + 1 then return y, i end
    end
    return y
end

function LabTable:changed()
    if self.on_change then self.on_change() end
end

-- Another gene at the selected place; what: a gene, or a step in GENE_ORDER
function LabTable:put(what)
    local u, row = df.unit.find(self.unit_id), self.rows[self.row]
    if not u or row.kind == 'fat' then return end
    local genes = lab_genes(u, row)
    if not genes then return end
    if type(what) == 'number' then
        local at = 1
        for i, g in ipairs(GENE_ORDER) do if g == genes:sub(self.gene, self.gene) then at = i end end
        what = GENE_ORDER[(at - 1 + what) % #GENE_ORDER + 1]
    end
    lab_set_genes(u, row, genes:sub(1, self.gene - 1) .. what .. genes:sub(self.gene + 1))
    self:changed()
end

-- The whole row like the selected gene
function LabTable:fill_row()
    local u, row = df.unit.find(self.unit_id), self.rows[self.row]
    if not u or row.kind == 'fat' then return end
    local genes = lab_genes(u, row)
    if not genes then return end
    lab_set_genes(u, row, genes:sub(self.gene, self.gene):rep(#genes))
    self:changed()
end

function LabTable:set_fat(fat)
    local u = df.unit.find(self.unit_id)
    if not u then return end
    lab_set_fat(u, fat)
    self:changed()
end

function LabTable:onInput(keys)
    if keys._MOUSE_L or keys._MOUSE_R then
        local y, spot = self:spot()
        if not y or (keys._MOUSE_R and not spot) then return false end
        self.row = y
        if spot and self.rows[y].kind == 'fat' then
            if keys._MOUSE_R then return false end
            self:set_fat(spot * FAT_MAX // FAT_BLOCKS)
        elseif spot then
            self.gene = spot
            self:put(keys._MOUSE_R and -1 or 1)
        end
        return true
    end
    local fat_row = self.rows[self.row].kind == 'fat'
    if keys.KEYBOARD_CURSOR_UP then self.row = (self.row - 2) % #self.rows + 1
    elseif keys.KEYBOARD_CURSOR_DOWN then self.row = self.row % #self.rows + 1
    elseif keys.KEYBOARD_CURSOR_LEFT or keys.KEYBOARD_CURSOR_RIGHT then
        local step = keys.KEYBOARD_CURSOR_LEFT and -1 or 1
        if fat_row then
            local u = df.unit.find(self.unit_id)
            if u then self:set_fat(u.counters2.stored_fat + step * FAT_MAX // FAT_BLOCKS) end
        else
            self.gene = (self.gene - 1 + step) % (2 * GENE_PAIRS) + 1
        end
    elseif keys.SELECT then self:put(1)
    elseif keys._STRING and keys._STRING >= 49 and keys._STRING <= 52 then   -- 1 to 4
        self:put(GENE_ORDER[keys._STRING - 48])
        if not fat_row then self.gene = self.gene % (2 * GENE_PAIRS) + 1 end
    else
        return false
    end
    return true
end

-------------------------------------------------------------------------------
-- The window

LabWindow = defclass(LabWindow, widgets.Window)
LabWindow.ATTRS{unit_id = DEFAULT_NIL}

function LabWindow:init()
    local u = df.unit.find(self.unit_id)
    local rows = #lab_rows(u)
    local x = 0
    local function place(text)
        local frame = {b = 0, l = x, w = 3 + #text, h = 1}
        x = x + 3 + #text + 3
        return frame
    end
    self:addviews{
        widgets.Label{frame = {t = 0, l = 0, h = 1}, text = {{text = dfhack.units.getReadableName(u), pen = COLOR_WHITE}}},
        LabTable{view_id = 'table', frame = {t = 2, l = 0, r = 0, h = rows + 1}, unit_id = self.unit_id,
            on_change = function() self:show_info() end},
        widgets.Label{view_id = 'info', frame = {t = rows + 4, l = 0, r = 0, h = 3}, auto_height = false, text = ''},
        widgets.Label{frame = {b = 2, l = 0, r = 0, h = 4}, auto_height = false, text = {
            {text = GLYPH.dot, pen = COLOR_GREY}, {text = ' 1 ' .. T('lab_weak') .. '   ', pen = COLOR_GREY}, -- EN: "weak"
            {text = GLYPH.square, pen = COLOR_LIGHTGREEN}, {text = ' 2 ' .. T('lab_strong') .. '   ', pen = COLOR_GREY}, -- EN: "strong"
            {text = GLYPH.square, pen = COLOR_YELLOW}, {text = ' 3 ' .. T('lab_prime') .. '   ', pen = COLOR_GREY}, -- EN: "prime or giant"
            {text = GLYPH.square, pen = COLOR_RED}, {text = ' 4 ' .. T('lab_defect'), pen = COLOR_GREY}, NEWLINE, -- EN: "defect or stunting"
            {text = T('lab_metabolism') .. ': ', pen = COLOR_GREY}, -- EN: "Metabolism"
            {text = GLYPH.square, pen = COLOR_LIGHTMAGENTA}, {text = ' 1 ' .. T('lab_slow') .. '   ', pen = COLOR_GREY}, -- EN: "slow"
            {text = GLYPH.square, pen = COLOR_LIGHTCYAN}, {text = ' 2 ' .. T('lab_fast'), pen = COLOR_GREY}, NEWLINE, -- EN: "fast"
            {text = T('lab_hint_click'), pen = COLOR_GREY}, NEWLINE, -- EN: "Click a gene to change it (right click: back)..."
            {text = T('lab_hint_fat'), pen = COLOR_GREY}}}, -- EN: "Fat: click the bar, or Left and Right in its..."
        widgets.HotkeyLabel{frame = place(T('lab_fill')), key = 'CUSTOM_F', label = T('lab_fill'), -- EN: "Whole row like this gene" | "Whole row like this gene"
            on_activate = function() self.subviews.table:fill_row() end},
        widgets.HotkeyLabel{frame = place(T('lab_natural')), key = 'CUSTOM_N', label = T('lab_natural'), -- EN: "Natural fat" | "Natural fat"
            on_activate = function() self:natural_fat() end},
        widgets.HotkeyLabel{frame = place(T('lab_reset')), key = 'CUSTOM_X', label = T('lab_reset'), -- EN: "Reset animal" | "Reset animal"
            on_activate = function()
                local unit = df.unit.find(self.unit_id)
                if unit then lab_reset(unit) end
                self:show_info()
            end},
    }
    self:show_info()
end

function LabWindow:natural_fat()
    local u = df.unit.find(self.unit_id)
    local genes = u and trait_genes(u, u.id, 'meta')
    if genes then self.subviews.table:set_fat(metabolism_of(genes).target) end
end

-- What the fat does right now, and where the metabolism puts its limits
function LabWindow:show_info()
    local u = df.unit.find(self.unit_id)
    local genes = u and trait_genes(u, u.id, 'meta')
    if not genes then return end
    local met = metabolism_of(genes)
    local mods = (state.fett_mod or {})[key(u.id)] or {}
    local function pct(short)
        local v = mods[short] or 0
        return (v > 0 and '+' or '') .. v
    end
    local text = {
        {text = T('lab_levels', math.floor(met.target / 10000 + 0.5), math.floor(met.neutral / 10000 + 0.5)), pen = COLOR_GREY}, NEWLINE, -- EN: "Natural fat level %d %%, slows the animal dow..."
        {text = T('meta_fat_effect', pct('a'), pct('e')), pen = (mods.a or 0) < 0 and COLOR_LIGHTRED or COLOR_LIGHTGREEN}, NEWLINE, -- EN: "From fat: Agility %s %%, Endurance %s %%"
    }
    if (mods.r or 0) ~= 0 then
        table.insert(text, {text = T('lab_underfed', pct('r'), pct('d'), pct('t')), pen = COLOR_LIGHTRED}) -- EN: "Underfed: Recuperation %s %%, Disease resista..."
    end
    self.subviews.info:setText(text)
end

LabScreen = defclass(LabScreen, gui.ZScreen)
LabScreen.ATTRS{focus_path = 'bloodlines/lab', defocusable = false, unit_id = DEFAULT_NIL}   -- see DetailsScreen

function LabScreen:init()
    local rows = #lab_rows(df.unit.find(self.unit_id))
    self:addviews{LabWindow{unit_id = self.unit_id, frame_title = T('lab_title'), -- EN: "Gene lab"
        frame = window_frame(74, rows + 17, rows + 17)}}
end

function LabScreen:onDismiss()
    lab_screen = nil
    -- the details window below shows the new values
    local win = details_screen and details_screen.subviews and details_screen.subviews[1]
    if win and win.show_unit then pcall(win.show_unit, win, win.unit_id) end
end

function open_lab(u)
    if not in_arena() or not u or not is_tracked(u) then return end
    if lab_screen then lab_screen:dismiss() end
    lab_entry(u)
    lab_screen = LabScreen{unit_id = u.id}:show()
end
