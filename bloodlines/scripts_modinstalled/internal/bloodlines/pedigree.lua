-- Bloodlines: pedigree window (section 18d)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 18d. Pedigree
--
-- The animal on the left, its parents, grandparents and great-grandparents to
-- the right, like a horse's pedigree. An ancestor that appears more than once
-- (inbreeding) gets a colour of its own in every place it appears.

PEDIGREE_GENS = 4   -- the animal and three generations of ancestors
PEDIGREE_DUP_PENS = {COLOR_LIGHTRED, COLOR_YELLOW, COLOR_LIGHTMAGENTA, COLOR_LIGHTCYAN,
    COLOR_LIGHTGREEN, COLOR_LIGHTBLUE}

-- Name and unit of an animal; one no longer in the world keeps the name the
-- mod recorded with its young
function pedigree_name(id, recorded)
    local ok, u = pcall(df.unit.find, id)
    if ok and u then return dfhack.units.getReadableName(u), u end
    return recorded or ('#' .. id), nil
end

-- nodes[g][i]: g = 0 the animal, 1 its parents, ...; the parents of node i
-- are 2i (mother) and 2i + 1 (father)
function pedigree_nodes(root)
    local last = PEDIGREE_GENS - 1
    local nodes = {[0] = {[0] = {id = root}}}
    for g = 0, last - 1 do
        nodes[g + 1] = {}
        for i = 0, (1 << g) - 1 do
            local node = nodes[g][i]
            if node and node.id then
                local m, f = parents_of(node.id)
                local c = state.children[key(node.id)] or {}
                nodes[g + 1][2 * i] = {id = m ~= -1 and m or nil, recorded = c.mname, female = true}
                nodes[g + 1][2 * i + 1] = {id = f ~= -1 and f or nil, recorded = c.fname, female = false}
            end
        end
    end
    local count = {}
    for g = 0, last do
        for i = 0, (1 << g) - 1 do
            local node = nodes[g][i]
            if node and node.id then
                node.name, node.unit = pedigree_name(node.id, node.recorded)
                -- a nickname alone is enough in the tree (the species is the
                -- same for all); the full name stays at the top
                local nick = node.unit and node.unit.name.nickname or ''
                if nick ~= '' then node.short = nick end
                node.root = g == 0
                if g == 0 and node.unit then
                    local ok, kills = pcall(kill_count, node.unit)
                    node.kills = ok and kills or 0
                end
                if g == 0 and node.unit then node.female = dfhack.units.isFemale(node.unit) end
                count[node.id] = (count[node.id] or 0) + 1
            end
        end
    end
    local pens, used = {}, 0
    for g = 0, last do
        for i = 0, (1 << g) - 1 do
            local node = nodes[g][i]
            if node and node.id and count[node.id] > 1 then
                if not pens[node.id] then
                    used = used + 1
                    pens[node.id] = PEDIGREE_DUP_PENS[(used - 1) % #PEDIGREE_DUP_PENS + 1]
                end
                node.dup_pen = pens[node.id]
                nodes.has_dup = true
            end
            if g == last and node and node.id then
                local m, f = parents_of(node.id)
                node.more = m ~= -1 or f ~= -1
            end
        end
    end
    return nodes
end

-- screen row of a node: the outermost generation shown (leaf) 4 rows apart,
-- every other one between its two parents
function pedigree_row(g, i, leaf)
    if g >= leaf then return 4 * i end
    return (pedigree_row(g + 1, 2 * i, leaf) + pedigree_row(g + 1, 2 * i + 1, leaf)) // 2
end

PedigreeView = defclass(PedigreeView, widgets.Widget)
PedigreeView.ATTRS{on_open = DEFAULT_NIL, on_shift = DEFAULT_NIL, on_back = DEFAULT_NIL}

-- selects the entry of an animal (first place it appears)
function PedigreeView:select_id(id)
    for g = 0, PEDIGREE_GENS - 1 do
        for i = 0, (1 << g) - 1 do
            local node = self.nodes[g] and self.nodes[g][i]
            if node and node.id == id then
                self.sel_g, self.sel_i = g, i
                return
            end
        end
    end
end

function PedigreeView:init()
    self.nodes = {}
    self.sel_g, self.sel_i = 0, 0
end

function PedigreeView:set_root(id)
    self.root = id
    self.nodes = pedigree_nodes(id)
    self.sel_g, self.sel_i = 0, 0
end

function PedigreeView:selected()
    local gen = self.nodes[self.sel_g]
    return gen and gen[self.sel_i]
end

PEDIGREE_COL_W = 26
function PedigreeView:col_width()
    return PEDIGREE_COL_W
end

-- second line of an entry: main colour, sex, generation, dead or gone
function PedigreeView:info_text(node)
    local c = state.children[key(node.id)]
    -- generation and litter (G3 B4), so that animals without a name can be
    -- told apart
    local gen_text = c and c.mother and ('G' .. generation_of(node.id)
        .. (c.wurf and (' ' .. c.wurf .. (c.nr or '')) or '')) or T('founder') -- EN: "founder"
    -- the mod's nickname already says it ("G2 K2"): not twice
    if node.shown_name == gen_text then gen_text = '' end
    local parts = {gen_text}
    local u = node.unit
    if not u or dfhack.units.isDead(u) then
        table.insert(parts, u and T('ped_dead') or T('ped_gone')) -- EN: "dead" | "gone"
    elseif not dfhack.units.isActive(u) then
        table.insert(parts, T('ped_gone')) -- EN: "gone"
    end
    return (table.concat(parts, ' '):gsub('^ +', ''))
end

function PedigreeView:draw_node(dc, node, x, y, w, selected)
    if not node.id then
        dc:seek(x, y):string(pad(T('ped_unknown'), w), selected -- EN: "unknown"
            and dfhack.pen.parse{fg = COLOR_BLACK, bg = COLOR_GREY} or COLOR_DARKGREY)
        return
    end
    local star = favourite_of(node.id)
    local fg = node.dup_pen or COLOR_WHITE
    dc:seek(x, y):string(FAV_GLYPH, star or COLOR_DARKGREY):string(' ')
    -- the animal itself keeps its full name if it fits
    local name = node.name
    if node.short and not (node.root and #node.name <= w - 2) then name = node.short end
    name = name:sub(1, w - 2)
    node.shown_name = name
    dc:string(name, selected and dfhack.pen.parse{fg = COLOR_BLACK, bg = fg} or fg)
    node.name_end = x + 2 + #name   -- the line to the parents starts after it
    -- second line: swatch of the first colour zone, sex symbol, generation
    dc:seek(x + 2, y + 1)
    local used = 0
    local u = node.unit
    if u then
        pcall(function()
            local mod = caste_of(u).color_modifiers[0]
            local tokens = pattern_swatches(mod.pattern_index[u.appearance.colors[0]])
            for k = 1, math.min(2, #tokens) do dc:char(nil, tokens[k].tile()) end
            dc:string(' ')
            used = 3
        end)
    end
    dc:string(node.female and GLYPH.female or GLYPH.male, node.female and COLOR_LIGHTMAGENTA or COLOR_LIGHTCYAN)
    dc:string(' ' .. pad(self:info_text(node), math.max(0, w - 4 - used)), COLOR_GREY)
    -- third line: what stands out about the animal
    if u and node.standout == nil then
        local ok, text, pen, short = pcall(standout_of, u)
        node.standout = ok and text and {text = text, pen = pen, short = short} or false
    end
    local st = node.standout
    if st then
        local text = (#st.text > w - 2 and st.short) or st.text
        dc:seek(x + 2, y + 2):string(text:sub(1, w - 2), COLOR_GREY)   -- a side note, not a highlight
    end
end

-- Picture of an animal: its portrait once the game has made one (when its
-- unit sheet was shown; 12 x 8 cells), else its own small picture or its
-- species' picture (see unit_icon; the unit's sheet icon is drawn by the game
-- with another size and offset, so it is not used). Returns texpos, width,
-- height and anchor mode for draw_anchored.
PORTRAIT_W, PORTRAIT_H = 12, 8
function unit_picture(u)
    if (u.portrait_texpos or 0) > 0 then return u.portrait_texpos, PORTRAIT_W, PORTRAIT_H, 0 end
    return unit_icon(u), ICON_W, ICON_H, 2
end

-- "12th Granite, year 7" from a year and the tick in that year
function df_date(year, ticks)
    local day_of_year = ticks // 1200
    local day, month = day_of_year % 28 + 1, day_of_year // 28 + 1
    local suffixes = {}
    for suffix in (T('date_suffixes') .. ','):gmatch('([^,]*),') do table.insert(suffixes, suffix) end -- EN: "st,nd,rd,th"
    local n = (day % 100 >= 11 and day % 100 <= 13) and 4 or math.min(4, (day % 10 == 0) and 4 or day % 10)
    local months = {'Granite', 'Slate', 'Felsite', 'Hematite', 'Malachite', 'Galena', 'Limestone',
        'Sandstone', 'Timber', 'Moonstone', 'Opal', 'Obsidian'}
    return T('date_format', day .. (suffixes[n] or ''), months[month] or '?', year) -- EN: "%s %s, year %d"
end

-- "2 years, 3 months" from a number of days
function age_text(days)
    local function part(n, one, many) return n == 1 and T(one) or T(many, n) end
    local years, months, rest = days // 336, (days % 336) // 28, days % 28
    if years > 0 then
        local text = part(years, 'age_year', 'age_years')
        if months > 0 then text = text .. ', ' .. part(months, 'age_month', 'age_months') end
        return text
    end
    if months > 0 then
        local text = part(months, 'age_month', 'age_months')
        if rest > 0 then text = text .. ', ' .. part(rest, 'age_day', 'age_days') end
        return text
    end
    return part(rest, 'age_day', 'age_days')
end

-- picture above the animal, birth date and age below it
function PedigreeView:draw_root_extras(dc, node, x, y, w)
    local u = node.unit
    if not u then return end
    if dfhack.screen.inGraphicsMode() and view_on_top(self) then
        local tex, pw, ph, anchor = unit_picture(u)
        if tex and tex > 0 and y >= ph + 1 then
            pcall(draw_anchored, tex, dc.x1 + x + 2, dc.y1 + y - ph - 1, pw, ph, dc, anchor)
        end
    end
    -- animals older than the world (wild ones like cave blobs) have a
    -- negative birth year; the game counts their age the same way
    do
        dc:seek(x + 2, y + 4):string(T('ped_born'), COLOR_YELLOW) -- EN: "Born"
        -- a long date (negative years) goes on two lines, the year below
        local date = df_date(u.birth_year, u.birth_time)
        local day_month, year = date:match('^(.-,)%s*(.*)$')
        local lines = (#date > w - 2 and day_month) and {day_month, year} or {date}
        for n, line in ipairs(lines) do
            dc:seek(x + 2, y + 4 + n):string(pad(line, w - 2), COLOR_WHITE)
        end
        local below = y + 5 + #lines
        if not dfhack.units.isDead(u) then
            local days = (df.global.cur_year - u.birth_year) * 336 + (df.global.cur_year_tick - u.birth_time) // 1200
            dc:seek(x + 2, below + 1):string(T('ped_age'), COLOR_YELLOW) -- EN: "Age"
            dc:seek(x + 2, below + 2):string(pad(age_text(math.max(0, days)), w - 2), COLOR_WHITE)
            below = below + 3
        end
        if (node.kills or 0) > 0 then
            -- hunting animals bag game; war animals and the rest kill
            local hunter = u.profession == df.profession.TRAINED_HUNTER
            dc:seek(x + 2, below + 1):string(T(hunter and 'ped_kills_hunt' or 'ped_kills'), COLOR_YELLOW)
            dc:seek(x + 2, below + 2):string(tostring(node.kills), COLOR_WHITE)
        end
    end
end

-- Kills of a unit: what its historical figure counts (notable kills and
-- other kills), or the deaths the game recorded with it as the killer,
-- whichever is more
function kill_count(u)
    local n = 0
    local hf = u.hist_figure_id ~= -1 and df.historical_figure.find(u.hist_figure_id)
    if hf and hf.info and hf.info.kills then
        local k = hf.info.kills
        n = #k.events
        for _, c in ipairs(k.killed_count) do n = n + c end
    end
    local m = 0
    for _, i in ipairs(df.global.world.incidents.all) do
        if i.type == df.incident_type.Death and i.criminal == u.id then m = m + 1 end
    end
    return math.max(n, m)
end

-- Column width, outermost generation shown and the offset for drawing and
-- clicks (the picture above the animal may need rows above the tree); also
-- the size the tree needs, for the window to fit it
function PedigreeView:layout()
    local depth = 0
    for g = 1, PEDIGREE_GENS - 1 do
        if self.nodes[g] and next(self.nodes[g]) then depth = g end
    end
    local cw = self:col_width()
    local root_row = pedigree_row(0, 0, depth)
    local root = self.nodes[0] and self.nodes[0][0]
    local pic_h = ICON_H
    if root and root.unit and dfhack.screen.inGraphicsMode() then
        local _, _, ph = unit_picture(root.unit)
        pic_h = ph or ICON_H
    end
    local top = math.min(0, root_row - pic_h - 1)                     -- picture above the animal
    local below_root = root_row + 9 + ((root and (root.kills or 0) > 0) and 3 or 0)
    local bottom = math.max(4 * ((1 << depth) - 1) + 2, below_root) -- birth date, age and kills below
    self.cw, self.leaf = cw, depth
    self.ox, self.oy = 0, -top
    self.need_w, self.need_h = (depth + 1) * cw, bottom - top + 1
end

function PedigreeView:onRenderBody(dc)
    self:layout()
    local cw, leaf = self.cw, self.leaf
    local last = PEDIGREE_GENS - 1
    for g = 0, last do
        for i = 0, (1 << g) - 1 do
            local node = self.nodes[g] and self.nodes[g][i]
            if node then
                local x, y = self.ox + g * cw, self.oy + pedigree_row(g, i, leaf)
                self:draw_node(dc, node, x, y, cw - 3, g == self.sel_g and i == self.sel_i)
                if g == 0 then self:draw_root_extras(dc, node, x, y, cw - 3) end
                local vx = x + cw - 2
                if g < last and node.id then
                    -- bracket to both parents
                    local ym, yf = self.oy + pedigree_row(g + 1, 2 * i, leaf), self.oy + pedigree_row(g + 1, 2 * i + 1, leaf)
                    for yy = ym, yf do
                        local ch = yy == ym and 218 or yy == yf and 192 or yy == y and 180 or 179
                        dc:seek(vx, yy):char(ch, COLOR_GREY)
                    end
                    for lx = (node.name_end or vx - 1) + 1, vx - 1 do dc:seek(lx, y):char(196, COLOR_GREY) end
                    dc:seek(vx + 1, ym):char(196, COLOR_GREY)
                    dc:seek(vx + 1, yf):char(196, COLOR_GREY)
                elseif node.more then
                    dc:seek(vx, y):char(16, COLOR_DARKGREY)   -- more ancestors: Enter shows them
                end
            end
        end
    end
end

-- a click selects an entry; a second click on it shows its pedigree
function PedigreeView:onInput(keys)
    if not keys._MOUSE_L then return false end
    local x, y = self:getMousePos()
    if not x then return false end
    if not self.cw then return false end
    local cw = self.cw
    x = x - self.ox
    if x < 0 then return false end
    local g = x // cw
    if g > PEDIGREE_GENS - 1 then return false end
    for i = 0, (1 << g) - 1 do
        local node = self.nodes[g] and self.nodes[g][i]
        local row = self.oy + pedigree_row(g, i, self.leaf)
        if node and (y == row or y == row + 1) and x - g * cw <= cw - 3 then
            if g == self.sel_g and i == self.sel_i then
                if self.on_open then self.on_open(node) end
            else
                self.sel_g, self.sel_i = g, i
            end
            return true
        end
    end
    return false
end

-- arrow keys: Right to the mother, Left to the child, Up/Down in the column
function PedigreeView:move(dx, dy)
    local g, i = self.sel_g, self.sel_i
    local last = PEDIGREE_GENS - 1
    if dx > 0 and g == last then
        -- right edge: the tree moves one generation, the selected ancestor's
        -- parents come into view
        local node = self:selected()
        local child = self.nodes[1] and self.nodes[1][i >> (last - 1)]
        if node and node.more and child and child.id and self.on_shift then
            self.on_shift(child.id, node.id)
        end
        return
    elseif dx < 0 and g == 0 then
        if self.on_back then self.on_back() end
        return
    elseif dx > 0 and g < last then
        local node = self:selected()
        if node and node.id then g, i = g + 1, 2 * i end
    elseif dx < 0 and g > 0 then
        g, i = g - 1, i // 2
    elseif dy ~= 0 then
        local j = i + dy
        while j >= 0 and j < (1 << g) and not (self.nodes[g] and self.nodes[g][j]) do j = j + dy end
        if j >= 0 and j < (1 << g) then i = j end
    end
    self.sel_g, self.sel_i = g, i
end

PedigreeWindow = defclass(PedigreeWindow, widgets.Window)
PedigreeWindow.ATTRS{resizable = true, unit_id = DEFAULT_NIL}

function PedigreeWindow:init()
    self.history = {}
    self:addviews{
        widgets.Label{view_id = 'head', frame = {t = 0, l = 0}, text = ''},
        PedigreeView{view_id = 'tree', frame = {t = 2, l = 0, r = 0, b = 3},
            on_open = function(node) self:open_node(node) end,
            on_shift = function(root, keep) self:show_root(root, true, keep) end,
            on_back = function() self:go_back() end},
        widgets.Label{view_id = 'legend', frame = {b = 1, l = 0}, text = ''},
    }
    -- bottom line: a hint, then the keys as clickable buttons
    local select_hint = T('ped_select') -- EN: "Arrows or click: select"
    local x = #select_hint + 3
    local views = {widgets.Label{frame = {b = 0, l = 0, w = #select_hint, h = 1},
        text = {{text = select_hint, pen = COLOR_GREY}}}}
    for _, button in ipairs({
            {key = 'SELECT', label = T('ped_open'), fn = function() self:open_node(self.subviews.tree:selected()) end}, -- EN: "its pedigree"
            {key = 'CUSTOM_O', label = T('ped_details'), fn = function() self:open_details() end}, -- EN: "details"
            {key = 'CUSTOM_B', label = T('ped_back'), fn = function() self:go_back() end, -- EN: "back"
             enabled = function() return #self.history > 0 end}}) do
        local key_text = dfhack.screen.getKeyDisplay(df.interface_key[button.key]) or ''
        local width = #key_text + 2 + #button.label
        table.insert(views, widgets.HotkeyLabel{frame = {b = 0, l = x, w = width, h = 1}, key = button.key,
            label = button.label, on_activate = button.fn, enabled = button.enabled})
        x = x + width + 3
    end
    self.footer_w = x - 3
    self:addviews(views)
    self:show_root(self.unit_id)
end

-- the animal shown before; the one we came from stays selected
function PedigreeWindow:go_back()
    local id = table.remove(self.history)
    if id then self:show_root(id, false, self.root) end
end

function PedigreeWindow:open_details()
    local node = self.subviews.tree:selected()
    local u = node and node.id and df.unit.find(node.id)
    if u then open_details(u) end
end

-- select_id: the animal to select afterwards (else the new root)
function PedigreeWindow:show_root(id, remember, select_id)
    if remember and self.root then table.insert(self.history, self.root) end
    self.root = id
    local tree = self.subviews.tree
    tree:set_root(id)
    if select_id then tree:select_id(select_id) end
    local root = tree.nodes[0][0]
    local head = {{text = FAV_GLYPH .. ' ', pen = favourite_of(id) or COLOR_DARKGREY},
        {text = root.name, pen = COLOR_WHITE}}
    local m, f = parents_of(id)
    if m ~= -1 and f ~= -1 then
        local coi = inbreeding_coefficient(m, f)
        table.insert(head, {text = '   ' .. T('details_inbreeding', decimal(coi * 100, 1)), -- EN: "Inbreeding: %s%%"
            pen = coi > 0 and COLOR_YELLOW or COLOR_GREY})
    end
    self.subviews.head:setText(head)
    self.subviews.legend:setText(tree.nodes.has_dup
        and {{text = T('ped_dup'), pen = COLOR_GREY}} or '') -- EN: "Same colour: the same animal appears more tha..."
    self:fit(head)
end

-- window as small as the tree allows (and as large as a full tree needs);
-- border and inset take 4 columns and 4 rows, head 2 rows, legend and keys 3
function PedigreeWindow:fit(head)
    local tree = self.subviews.tree
    tree:layout()
    local head_w = 0
    for _, token in ipairs(head) do head_w = head_w + #(token.text or '') end
    local sw, sh = dfhack.screen.getWindowSize()
    local w = math.max(tree.need_w, head_w, self.footer_w or 0, #T('ped_dup')) + 5 -- EN: "Same colour: the same animal appears more tha..."
    local h = 2 + tree.need_h + 3 + 4
    -- below the unit sheet's tabs when it is open: the game draws its portrait
    -- over every DFHack window
    self.frame = window_frame(math.min(sw - 2, w), math.min(sh - 2, h), math.min(sh - 2, h))
    -- dragging may make it larger, but never smaller than its content
    self.resize_min = {w = self.frame.w, h = self.frame.h}
    if self.frame_rect then self:updateLayout() end
end

-- an ancestor's own pedigree (the animal shown now stays in the history)
function PedigreeWindow:open_node(node)
    if node and node.id and node.id ~= self.root then self:show_root(node.id, true) end
end

function PedigreeWindow:onInput(keys)
    local tree = self.subviews.tree
    if keys.KEYBOARD_CURSOR_LEFT or keys.KEYBOARD_CURSOR_RIGHT then
        tree:move(keys.KEYBOARD_CURSOR_RIGHT and 1 or -1, 0)
        return true
    end
    if keys.KEYBOARD_CURSOR_UP or keys.KEYBOARD_CURSOR_DOWN then
        tree:move(0, keys.KEYBOARD_CURSOR_DOWN and 1 or -1)
        return true
    end
    return PedigreeWindow.super.onInput(self, keys)
end

PedigreeScreen = defclass(PedigreeScreen, gui.ZScreen)
PedigreeScreen.ATTRS{focus_path = 'bloodlines/pedigree', defocusable = false, unit_id = DEFAULT_NIL}

function PedigreeScreen:init()
    local sw, sh = dfhack.screen.getWindowSize()
    self:addviews{PedigreeWindow{unit_id = self.unit_id, frame_title = T('ped_title'), -- EN: "Pedigree"
        frame = {w = math.min(sw - 4, PEDIGREE_GENS * 26 + 2), h = math.min(sh - 2, 3 * (1 << (PEDIGREE_GENS - 1)) + 7)}}}
end

function PedigreeScreen:onDismiss()
    pedigree_screen = nil
end

function open_pedigree(unit_id)
    if not unit_id or not df.unit.find(unit_id) or details_mode() == 'off' then return end
    if pedigree_screen then pedigree_screen:dismiss() end
    pedigree_screen = PedigreeScreen{unit_id = unit_id}:show()
end
