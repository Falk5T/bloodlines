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
-- Templates: named sets of genes for any species, saved for all arenas in a
-- file of their own. The mod's own ones are only the start of the list: the
-- player can change, rename and remove them like his own.

TEMPLATE_FILE = 'dfhack-config/bloodlines/lab_templates.json'
local AVERAGE, ALL_STRONG = '1010101010', '1111111111'
lab_templates_cache = nil
lab_template_gone = nil      -- the last removed one, for undo: {pos =, template =}

-- {name = or key = (text of a template of the mod), genes = {[attribute or
-- trait] = genes}, fat = share of FAT_MAX in percent, or nil: natural level}
-- Attributes a template does not name get average genes.
function default_templates()
    local function make(key_, genes, fat) return {key = key_, genes = genes, fat = fat} end
    local strong, prime = {}, {}
    for _, list in ipairs({PHYSICAL, MENTAL}) do
        for _, a in ipairs(list) do strong[a], prime[a] = ALL_STRONG, 'ss11111111' end
    end
    strong.size, prime.size = ALL_STRONG, ALL_STRONG
    return {
        make('tpl_average', {}),
        make('tpl_strong', strong),
        make('tpl_prime', prime),
        make('tpl_giant', {STRENGTH = ALL_STRONG, TOUGHNESS = ALL_STRONG, size = 'ssssssssss'}),
        make('tpl_tank', {STRENGTH = ALL_STRONG, TOUGHNESS = 'ss11111111', ENDURANCE = ALL_STRONG,
            WILLPOWER = ALL_STRONG, size = ALL_STRONG, meta = 'ssss000000'}, 80),   -- two prime pairs carry 80 % fat
        make('tpl_sprinter', {AGILITY = 'ss11111111', STRENGTH = ALL_STRONG, ENDURANCE = ALL_STRONG,
            size = AVERAGE, meta = ALL_STRONG}),
        make('tpl_runt', {STRENGTH = '0000000000', AGILITY = '0000000000', TOUGHNESS = '0000000000',
            ENDURANCE = '0000000000', size = 'dd00000000'}),
    }
end

local function valid_template(tpl)
    if type(tpl) ~= 'table' or type(tpl.genes) ~= 'table' or not (tpl.name or tpl.key) then return false end
    for _, genes in pairs(tpl.genes) do
        if type(genes) ~= 'string' or #genes ~= 2 * GENE_PAIRS or genes:find('[^01ds]') then return false end
    end
    return true
end

-- The file is UTF-8, names in memory are the game's CP437
function lab_templates()
    if lab_templates_cache then return lab_templates_cache end
    local ok, saved = pcall(json.decode_file, TEMPLATE_FILE)
    local list = {}
    if ok and type(saved) == 'table' and type(saved.templates) == 'table' then
        for _, tpl in ipairs(saved.templates) do
            if valid_template(tpl) then
                if tpl.name then tpl.name = dfhack.utf2df(tpl.name) end
                table.insert(list, tpl)
            end
        end
    else
        list = default_templates()
    end
    lab_templates_cache = list
    return list
end

function save_lab_templates()
    local out = {}
    for _, tpl in ipairs(lab_templates()) do
        table.insert(out, {name = tpl.name and dfhack.df2utf(tpl.name) or nil, key = tpl.key, genes = tpl.genes, fat = tpl.fat})
    end
    pcall(dfhack.filesystem.mkdir_recursive, 'dfhack-config/bloodlines')
    local ok, err = pcall(json.encode_file, {templates = out}, TEMPLATE_FILE)
    if not ok then dfhack.printerr('bloodlines: could not save the templates: ' .. tostring(err)) end
end

function template_name(tpl)
    return tpl.name or (ENGLISH[tpl.key] and T(tpl.key)) or tpl.key
end

-- Genes and fat of an animal as a template (without a name)
function template_of(u)
    local genes = {}
    each_attribute(u, function(kind, a) genes[a] = lab_genes(u, {kind = kind, a = a}) end)
    for _, a in ipairs(TRAIT_ROWS) do genes[a] = lab_genes(u, {kind = 't', a = a}) end
    return {genes = genes, fat = math.floor(u.counters2.stored_fat / FAT_MAX * 100 + 0.5)}
end

function apply_template(u, tpl)
    lab_entry(u)
    each_attribute(u, function(kind, a) lab_set_genes(u, {kind = kind, a = a}, tpl.genes[a] or AVERAGE) end)
    if #size_dims(u.race, u.caste) > 0 then
        lab_set_genes(u, {kind = 't', a = 'size'}, tpl.genes.size or AVERAGE)
    end
    local meta = tpl.genes.meta or AVERAGE
    lab_set_genes(u, {kind = 't', a = 'meta'}, meta)
    lab_set_fat(u, tpl.fat and tpl.fat * FAT_MAX // 100 or metabolism_of(meta).target)
end

-- To every living animal of the species; returns how many
function apply_template_to_species(race, tpl)
    local n = 0
    for _, u in ipairs(df.global.world.units.active) do
        if u.race == race and dfhack.units.isActive(u) and not dfhack.units.isDead(u) then
            apply_template(u, tpl)
            n = n + 1
        end
    end
    return n
end

-- One line of the list: name and what the genes give in this species
local TPL_COLUMNS = {{'p', 'STRENGTH'}, {'p', 'AGILITY'}, {'p', 'TOUGHNESS'}, {'p', 'ENDURANCE'}}
function template_line(u, tpl)
    local line = pad(template_name(tpl), 22)
    for _, col in ipairs(TPL_COLUMNS) do
        local v = genetic_value(tpl.genes[col[2]] or AVERAGE, att_range(u.race, u.caste, col[1], col[2]))
        line = line .. rpad(math.floor(v + 0.5), 6)
    end
    local volume = #size_dims(u.race, u.caste) > 0 and size_volume(tpl.genes.size or AVERAGE, u.race, u.caste) or 1
    local met = metabolism_of(tpl.genes.meta or AVERAGE)
    return line .. rpad(('%d %%'):format(math.floor(volume * 100 + 0.5)), 8)
        .. rpad(('%d %%'):format(math.floor(met.m + 0.5)), 8)
        .. rpad(('%d %%'):format(tpl.fat or math.floor(met.target / 10000 + 0.5)), 7)
end

TemplateWindow = defclass(TemplateWindow, widgets.Window)
TemplateWindow.ATTRS{unit_id = DEFAULT_NIL, on_apply = DEFAULT_NIL}

function TemplateWindow:init()
    local rows = {{x = 0}, {x = 0}, {x = 0}}
    local function button(row, key_, label, fn, enabled)
        local r = rows[row]
        local view = widgets.HotkeyLabel{frame = {b = 3 - row, l = r.x, w = 3 + #label + (key_:find('SELECT') and 4 or 0), h = 1},
            key = key_, label = label, on_activate = fn, enabled = enabled}
        r.x = r.x + view.frame.w + 3
        return view
    end
    local function chosen() return self:selected() ~= nil end
    local head = pad(T('tpl_col_name'), 22) -- EN: "Template"
    for _, col in ipairs(TPL_COLUMNS) do head = head .. rpad(attr_name(col[2]):sub(1, 3), 6) end
    head = head .. rpad(T('lab_size'), 8) .. rpad(T('tpl_col_meta'), 8) .. rpad(T('lab_fat'), 7)
    self:addviews{
        widgets.Label{frame = {t = 0, l = 2, h = 1}, text = {{text = head, pen = COLOR_YELLOW}}},
        widgets.List{view_id = 'list', frame = {t = 1, l = 0, r = 0, b = 5}, text_pen = COLOR_GREY, cursor_pen = COLOR_WHITE,
            icon_width = 2, on_submit = function() self:apply() end},
        widgets.Label{view_id = 'message', frame = {b = 3, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
        button(1, 'SELECT', T('tpl_apply'), function() self:apply() end, chosen), -- EN: "Apply"
        button(1, 'CUSTOM_A', T('tpl_apply_all'), function() self:apply_all() end, chosen), -- EN: "Apply to every animal of the species"
        button(2, 'CUSTOM_S', T('tpl_save'), function() self:save_new() end), -- EN: "Save this animal as a new template"
        button(2, 'CUSTOM_O', T('tpl_overwrite'), function() self:overwrite() end, chosen), -- EN: "Overwrite with this animal"
        button(3, 'CUSTOM_N', T('tpl_rename'), function() self:rename() end, chosen), -- EN: "Rename"
        button(3, 'CUSTOM_X', T('tpl_remove'), function() self:remove() end, chosen), -- EN: "Remove"
        button(3, 'CUSTOM_U', T('tpl_undo'), function() self:undo() end, function() return lab_template_gone ~= nil end), -- EN: "Undo"
        button(3, 'CUSTOM_D', T('tpl_defaults'), function() self:defaults() end), -- EN: "Bring back the originals"
    }
    self:refresh(1)
end

function TemplateWindow:unit() return df.unit.find(self.unit_id) end

function TemplateWindow:selected()
    local list = self.subviews.list
    local at = list and list:getSelected()
    return at and lab_templates()[at], at
end

function TemplateWindow:say(text) self.subviews.message:setText({{text = text, pen = COLOR_LIGHTGREEN}}) end

function TemplateWindow:refresh(at)
    local u, choices = self:unit(), {}
    if not u then return end
    for _, tpl in ipairs(lab_templates()) do table.insert(choices, {text = template_line(u, tpl), icon = '\7'}) end
    self.subviews.list:setChoices(choices, math.max(1, math.min(at or 1, #choices)))
end

function TemplateWindow:apply()
    local u, tpl = self:unit(), self:selected()
    if not u or not tpl then return end
    apply_template(u, tpl)
    self:say(T('tpl_applied', template_name(tpl))) -- EN: "%s: applied."
    if self.on_apply then self.on_apply() end
end

function TemplateWindow:apply_all()
    local u, tpl = self:unit(), self:selected()
    if not u or not tpl then return end
    self:say(T('tpl_applied_all', template_name(tpl), apply_template_to_species(u.race, tpl))) -- EN: "%s: applied to %d animal(s)."
    if self.on_apply then self.on_apply() end
end

local function ask_name(old, fn)
    input_prompt(T('tpl_title'), {{text = T('tpl_ask_name'), pen = COLOR_GREY}}, nil, old, function(text) -- EN: "Gene lab: templates" | "Name of the template:"
        text = (text or ''):match('^%s*(.-)%s*$'):sub(1, 21)
        if text ~= '' then fn(text) end
    end, nil, 40)
end

function TemplateWindow:save_new()
    local u = self:unit()
    if not u then return end
    local tpl = template_of(u)
    ask_name(T('tpl_new_name', #lab_templates() + 1), function(name) -- EN: "My template %d"
        tpl.name = name
        table.insert(lab_templates(), tpl)
        save_lab_templates()
        self:refresh(#lab_templates())
        self:say(T('tpl_saved', name)) -- EN: "%s: saved."
    end)
end

function TemplateWindow:overwrite()
    local u, tpl, at = self:unit(), self:selected()
    if not u or not tpl then return end
    local new = template_of(u)
    lab_template_gone = {pos = at, template = {name = tpl.name, key = tpl.key, genes = tpl.genes, fat = tpl.fat}, replace = true}
    tpl.genes, tpl.fat = new.genes, new.fat
    save_lab_templates()
    self:refresh(at)
    self:say(T('tpl_saved', template_name(tpl))) -- EN: "%s: saved."
end

function TemplateWindow:rename()
    local tpl, at = self:selected()
    if not tpl then return end
    ask_name(template_name(tpl), function(name)
        tpl.name = name
        save_lab_templates()
        self:refresh(at)
    end)
end

function TemplateWindow:remove()
    local tpl, at = self:selected()
    if not tpl then return end
    lab_template_gone = {pos = at, template = table.remove(lab_templates(), at)}
    save_lab_templates()
    self:refresh(at)
    self:say(T('tpl_removed', template_name(tpl))) -- EN: "%s: removed (u: undo)."
end

function TemplateWindow:undo()
    local gone = lab_template_gone
    if not gone then return end
    local list = lab_templates()
    if gone.replace then list[math.min(gone.pos, #list + 1)] = gone.template
    else table.insert(list, math.min(gone.pos, #list + 1), gone.template) end
    lab_template_gone = nil
    save_lab_templates()
    self:refresh(gone.pos)
    self:say(T('tpl_restored', template_name(gone.template))) -- EN: "%s: restored."
end

-- Puts back the mod's templates that are missing; own ones stay
function TemplateWindow:defaults()
    local list, have, n = lab_templates(), {}, 0
    for _, tpl in ipairs(list) do if tpl.key then have[tpl.key] = true end end
    for _, tpl in ipairs(default_templates()) do
        if not have[tpl.key] then table.insert(list, tpl) n = n + 1 end
    end
    if n > 0 then save_lab_templates() end
    self:refresh(#list)
    self:say(T('tpl_defaults_done', n)) -- EN: "%d template(s) of the mod brought back."
end

TemplateScreen = defclass(TemplateScreen, gui.ZScreen)
TemplateScreen.ATTRS{focus_path = 'bloodlines/lab/templates', defocusable = false, unit_id = DEFAULT_NIL, on_apply = DEFAULT_NIL}

function TemplateScreen:init()
    self:addviews{TemplateWindow{unit_id = self.unit_id, on_apply = self.on_apply, frame_title = T('tpl_title'), -- EN: "Gene lab: templates"
        resizable = true, resize_min = {w = 76, h = 14}, frame = {w = 76, h = 24}}}
end

function TemplateScreen:onDismiss() template_screen = nil end

function open_templates(unit_id, on_apply)
    if template_screen then template_screen:dismiss() end
    template_screen = TemplateScreen{unit_id = unit_id, on_apply = on_apply}:show()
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
        widgets.Label{frame = {b = 3, l = 0, r = 0, h = 4}, auto_height = false, text = {
            {text = GLYPH.dot, pen = COLOR_GREY}, {text = ' 1 ' .. T('lab_weak') .. '   ', pen = COLOR_GREY}, -- EN: "weak"
            {text = GLYPH.square, pen = COLOR_LIGHTGREEN}, {text = ' 2 ' .. T('lab_strong') .. '   ', pen = COLOR_GREY}, -- EN: "strong"
            {text = GLYPH.square, pen = COLOR_YELLOW}, {text = ' 3 ' .. T('lab_prime') .. '   ', pen = COLOR_GREY}, -- EN: "prime or giant"
            {text = GLYPH.square, pen = COLOR_RED}, {text = ' 4 ' .. T('lab_defect'), pen = COLOR_GREY}, NEWLINE, -- EN: "defect or stunting"
            {text = T('lab_metabolism') .. ': ', pen = COLOR_GREY}, -- EN: "Metabolism"
            {text = GLYPH.square, pen = COLOR_LIGHTMAGENTA}, {text = ' 1 ' .. T('lab_slow') .. '   ', pen = COLOR_GREY}, -- EN: "slow"
            {text = GLYPH.square, pen = COLOR_LIGHTCYAN}, {text = ' 2 ' .. T('lab_fast'), pen = COLOR_GREY}, NEWLINE, -- EN: "fast"
            {text = T('lab_hint_click'), pen = COLOR_GREY}, NEWLINE, -- EN: "Click a gene to change it (right click: back)..."
            {text = T('lab_hint_fat'), pen = COLOR_GREY}}}, -- EN: "Fat: click the bar, or Left and Right in its..."
        widgets.HotkeyLabel{frame = {b = 1, l = 0, w = 3 + #T('tpl_open'), h = 1}, key = 'CUSTOM_T', label = T('tpl_open'), -- EN: "Templates" | "Templates"
            on_activate = function() open_templates(self.unit_id, function() self:show_info() end) end},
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
        frame = window_frame(74, rows + 18, rows + 18)}}
end

function LabScreen:onDismiss()
    lab_screen = nil
    if template_screen then template_screen:dismiss() end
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
