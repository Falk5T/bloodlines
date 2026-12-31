-- Bloodlines: breeding details window, favourites, notes, nest box and button overlays (section 18)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 18. Breeding details window (Ctrl+Shift+Z)

-- Set when the window derived founder genes, so they get saved
local genes_created = false

-- Genes of an attribute for display. Founders (bought, tamed, or there before
-- the mod) get genes derived from their current values, as would otherwise
-- only happen at their first mating.
local function display_genes(u, kind, a)
    local g = state.gen[key(u.id)]
    if not genotype_valid(g) and inheritance_mode() == 'mendel' and not dfhack.units.isDead(u) then
        g = get_genotype(u, u.id, u.race, u.caste)
        if g then genes_created = true end
    end
    if genotype_valid(g) and g[kind] and g[kind][a] then return g[kind][a] end
end

-- Current value of a parent, or its saved heritable value if it is gone
local function parent_value(parent_id, kind, a)
    if not parent_id or parent_id == -1 then return nil end
    local p = df.unit.find(parent_id)
    local obj = p and attribute_of(p, kind, a)
    if obj then return obj.value end
    local e = state.erb[key(parent_id)]
    return e and e[kind] and e[kind][a]
end

-- Last legend line: the symbols of the current gene view
local function gene_view_legend()
    local line = {}
    local function add(text, pen) table.insert(line, {text = text, pen = pen or COLOR_GREY}) end
    if gene_view == 'pairs' then
        add(T('legend_view_pairs') .. ' ') -- EN: "Pairs:"
        add(GLYPH.square, COLOR_LIGHTGREEN) add(' ' .. T('legend_good') .. '  ') -- EN: "good gene"
        add(GLYPH.dot, COLOR_DARKGREY) add(' ' .. T('legend_weak')) -- EN: "weak gene"
    else
        add(T('legend_view_bars') .. ' ') -- EN: "Bars:"
        add(GLYPH.square:rep(2), COLOR_LIGHTGREEN) add(' ' .. T('legend_good_pair') .. '  ') -- EN: "good pair"
        add(GLYPH.bar, COLOR_LIGHTGREEN) add(' ' .. T('legend_good_single') .. '  ') -- EN: "good gene without a pair"
        add(GLYPH.dot, COLOR_DARKGREY) add(' ' .. T('legend_weak')) -- EN: "weak gene"
    end
    return line
end

-- Whether the last details text showed genes (the gene view button is only
-- shown then)
local details_show_genes = false
details_page = 1   -- page the details window opens with (1 attributes, 2 traits, 3 character)

-- text width inside the details window (global, so that the compact windows of
-- the pair planner can narrow it while they draw)
DETAILS_WIDTH = 76
COMPACT_WIDTH = 58        -- the same in the pair planner's two windows
details_compact = false   -- pair planner: no parent columns, no legend

-- All text of the details window as label tokens
local function details_text(u, win)
    local c = state.children[key(u.id)] or {}
    local t = {}
    local function add(text, pen) table.insert(t, {text = text, pen = pen}) end
    local function nl() table.insert(t, NEWLINE) end
    local function add_wrapped(text, pen, used, indent)
        append(t, wrapped(text, DETAILS_WIDTH, pen, indent, DETAILS_WIDTH - (used or 0)))
    end
    -- parents, generation, inbreeding, rules. Both parents share a line if
    -- it is wide enough, otherwise the father gets his own.
    local mother = parent_text('label_mother', c.mother, c.mname)
    local father = parent_text('details_parents_father', c.father, c.fname)
    local width = 0
    for _, part in ipairs({mother, father}) do
        for _, token in ipairs(part) do width = width + #token.text end
    end
    append(t, mother)
    if width > DETAILS_WIDTH then
        nl()
        father = parent_text('label_father', c.father, c.fname)
    end
    append(t, father)
    nl()
    local generation = c.mother and T('details_generation', generation_of(u.id)) or T('founder') -- EN: "G%d" | "founder"
    local summary = T('details_summary', generation, offspring_count(u.id), T('mode_name_' .. inheritance_mode())) -- EN: "Generation: %s    Offspring: %d    Inheritanc..."
    -- too long (e.g. two-digit offspring): narrow the gaps evenly first;
    -- wrapping would squeeze them to single spaces
    for gap = 3, 2, -1 do
        if #summary <= DETAILS_WIDTH then break end
        summary = summary:gsub('    ', (' '):rep(gap)):gsub('   +', (' '):rep(gap))
    end
    if #summary <= DETAILS_WIDTH then add(summary, COLOR_GREY) else add_wrapped(summary, COLOR_GREY) end
    nl()
    local penalty_mode = inbreeding_mode()
    local coi = coi_of(c)
    if coi then
        local text = T('details_inbreeding', decimal(coi * 100, 1)) -- EN: "Inbreeding: %s%%"
        -- the penalty that was applied at birth, not what the current setting
        -- would give: switching the setting later changes no animal. Young
        -- recorded before 1.2.0 have no such record and show none.
        if (c.penalty or 0) > 0 then
            text = text .. T('details_inbreeding_penalty', c.penalty) -- EN: "(fitness -%d%%, not inherited)"
        end
        add(text, coi >= SICKLY_COI and COLOR_YELLOW or COLOR_GREY)
    else
        add(T('details_inbreeding_unknown'), COLOR_DARKGREY) -- EN: "Inbreeding: unknown (no recorded parents)"
    end
    nl()
    -- butcher / geld right here (not in the pair planner)
    if win and not win.passive then
        table.insert(t, {key = 'CUSTOM_SHIFT_B', key_sep = ': ', text = T('hb_butcher'), -- EN: "Butcher"
            on_activate = function() win:mark_animal('butcher') end})
        if u.flags2.slaughter then add(' ' .. T('hb_marked_butcher'), COLOR_LIGHTRED) end -- EN: "to butcher"
        if dfhack.units.isMale(u) and not dfhack.units.isGelded(u) then
            add('   ')
            table.insert(t, {key = 'CUSTOM_SHIFT_G', key_sep = ': ', text = T('hb_geld'), -- EN: "Geld"
                on_activate = function() win:mark_animal('geld') end})
            if marked_for_gelding(u) then add(' ' .. T('hb_marked_geld'), COLOR_YELLOW) end -- EN: "to geld"
        end
    end
    nl() nl()

    -- attribute table. knowledge: 0 = levels only (as the game describes the
    -- animal), 1 = exact values, 2 = values and genes
    local knowledge = knowledge_level()
    local show_values = knowledge >= 1
    local show_genes = knowledge >= 2
    details_show_genes = show_genes
    local gene_width = gene_view == 'pairs' and 3 * GENE_PAIRS or 2 * GENE_PAIRS + 1
    if show_genes then
        add(pad(T('col_attribute'), 19) .. (details_compact and '' or rpad(T('col_now'), 6)) .. rpad(T('col_genetic'), 7) .. '  '
            .. pad(T('col_genes'), gene_width) .. pad(T('col_level'), 11) -- EN: "Genes" | "Level"
            .. (details_compact and '' or rpad(T('col_mother'), 7) .. rpad(T('col_father'), 7)), COLOR_YELLOW) -- EN: "Mother" | "Father"
    elseif show_values then
        add(pad(T('col_attribute'), 19) .. rpad(T('col_now'), 6) .. '  ' .. pad(T('col_level'), 13)
            .. (details_compact and '' or rpad(T('col_mother'), 7) .. rpad(T('col_father'), 7)), COLOR_YELLOW) -- EN: "Mother" | "Father"
    else
        add(pad(T('col_attribute'), 20) .. pad(T('col_level'), 13) -- EN: "Attribute" | "Level"
            .. (details_compact and '' or pad(T('col_mother'), 13) .. T('col_father')), COLOR_YELLOW) -- EN: "Mother" | "Father"
    end
    nl()

    -- Genes as a bar, sorted: squares for pairs (both genes good, or an
    -- expressed prime/defect pair), then dashes for good genes whose pair
    -- partner is weak, then the weak genes.
    local function gene_bar(genes)
        local prime_pairs, defect_pairs = 0, 0
        local good_pairs, prime_in_pairs = 0, 0      -- genes in good pairs
        local good_single, prime_single, defect_single = 0, 0, 0
        for i = 1, #genes - 1, 2 do
            local a, b = genes:sub(i, i), genes:sub(i + 1, i + 1)
            if prime_on() and a == PRIME and b == PRIME then
                prime_pairs = prime_pairs + 1
            elseif defects_on() and a == DEFECT and b == DEFECT then
                defect_pairs = defect_pairs + 1
            elseif is_strong(a) and is_strong(b) then
                for _, g in ipairs({a, b}) do
                    if g == PRIME and prime_on() then prime_in_pairs = prime_in_pairs + 1
                    else good_pairs = good_pairs + 1 end
                end
            else
                for _, g in ipairs({a, b}) do
                    if g == PRIME and prime_on() then prime_single = prime_single + 1
                    elseif is_strong(g) then good_single = good_single + 1
                    elseif g == DEFECT and defects_on() then defect_single = defect_single + 1 end
                end
            end
        end
        add(GLYPH.square:rep(2 * prime_pairs), COLOR_YELLOW)
        add(GLYPH.square:rep(good_pairs), COLOR_LIGHTGREEN)
        add(GLYPH.square:rep(prime_in_pairs), COLOR_BROWN)
        add(GLYPH.bar:rep(good_single), COLOR_LIGHTGREEN)
        add(GLYPH.bar:rep(prime_single), COLOR_BROWN)
        add(GLYPH.bar:rep(defect_single), COLOR_RED)
        add(GLYPH.square:rep(2 * defect_pairs), COLOR_RED)
        local shown = 2 * prime_pairs + good_pairs + prime_in_pairs + good_single + prime_single
            + defect_single + 2 * defect_pairs
        add(GLYPH.dot:rep(#genes - shown), COLOR_DARKGREY)
        add((' '):rep(math.max(1, gene_width - #genes)))
        return defect_pairs
    end

    -- The same genes pair by pair, in their real order. Bred animals got the
    -- left gene of each pair from the mother and the right one from the father.
    local function gene_pairs(genes)
        local defect_pairs = 0
        for i = 1, #genes - 1, 2 do
            local pair = {genes:sub(i, i), genes:sub(i + 1, i + 1)}
            local both_defect = defects_on() and pair[1] == DEFECT and pair[2] == DEFECT
            local both_prime = prime_on() and pair[1] == PRIME and pair[2] == PRIME
            if both_defect then defect_pairs = defect_pairs + 1 end
            for _, g in ipairs(pair) do
                if both_defect then add(GLYPH.square, COLOR_RED)
                elseif both_prime then add(GLYPH.square, COLOR_YELLOW)
                elseif g == PRIME and prime_on() then add(GLYPH.square, COLOR_BROWN)
                elseif is_strong(g) then add(GLYPH.square, COLOR_LIGHTGREEN)
                elseif g == DEFECT and defects_on() then add(GLYPH.square, COLOR_RED)
                else add(GLYPH.dot, COLOR_DARKGREY) end
            end
            add(' ')
        end
        add((' '):rep(math.max(0, gene_width - #genes * 3 // 2)))
        return defect_pairs
    end

    -- Descriptive level of a value and its colour
    local function level_text(value, r)
        if value > r[6] then return T('level_exceptional'), COLOR_YELLOW end -- EN: "EXCEPTIONAL"
        return T(LEVEL_KEYS[level_of(value, r[3])]), value_color(value, r[3])
    end

    local function group(title_key, kind, list)
        add(T(title_key), COLOR_GREY) nl()
        for _, a in ipairs(list) do
            local obj = attribute_of(u, kind, a)
            if obj then
                local r = att_range(u.race, u.caste, kind, a)
                local mother_value, father_value = parent_value(c.mother, kind, a), parent_value(c.father, kind, a)
                add(pad(' ' .. attr_name(a), 19))
                if not show_values then
                    -- levels only, for the animal and both parents
                    add(' ')
                    local text, color = level_text(obj.value, r)
                    add(pad(text, 13), color)
                    for _, v in ipairs(details_compact and {} or {mother_value, father_value}) do
                        if v then
                            local parent_text_, parent_color = level_text(v, r)
                            add(pad(parent_text_, 13), parent_color)
                        else
                            add(pad('-', 13), COLOR_DARKGREY)
                        end
                    end
                else
                    local e = state.erb[key(u.id)]
                    local heritable = e and e[kind] and e[kind][a]
                    local genes = display_genes(u, kind, a)
                    -- in Mendel mode the heritable value is what the genes give
                    if genes and inheritance_mode() == 'mendel' then
                        heritable = math.floor(genetic_value(genes, r) + 0.5)
                    end
                    -- compact (pair planner) with genes: only the heritable value
                    local compact_genes = details_compact and show_genes and heritable
                    if not (details_compact and show_genes) then
                        add(rpad(obj.value, 6), value_color(obj.value, r[3]))
                    end
                    if show_genes then
                        add(rpad(heritable or '-', 7), heritable and value_color(heritable, r[3]) or COLOR_DARKGREY)
                    end
                    add('  ')
                    local defect_pairs = 0
                    if show_genes then
                        if genes then
                            defect_pairs = (gene_view == 'pairs' and gene_pairs or gene_bar)(genes)
                        else
                            add(pad('-', gene_width), COLOR_DARKGREY)
                        end
                    end
                    local level_width = show_genes and 11 or 13
                    local level_value = compact_genes and heritable or obj.value
                    if defect_pairs > 0 and level_value <= r[6] then
                        add(pad(T('level_defect'), level_width), COLOR_RED) -- EN: "DEFECT"
                    else
                        local text, color = level_text(level_value, r)
                        add(pad(text, level_width), color)
                    end
                    if not details_compact then
                        add(rpad(mother_value or '-', 7), mother_value and value_color(mother_value, r[3]) or COLOR_DARKGREY)
                        add(rpad(father_value or '-', 7), father_value and value_color(father_value, r[3]) or COLOR_DARKGREY)
                    end
                end
                nl()
            end
        end
    end
    group('group_physical', 'p', PHYSICAL)
    if soul_of(u) and mental_shown() then group('group_mental', 'm', MENTAL) end

    nl()

    -- notes and legend (not in the narrow windows of the pair planner)
    if details_compact then return t end
    if not show_values then
        add_wrapped(T('details_locked'), COLOR_DARKGREY) -- EN: "Levels only, as the game describes the animal..."
        nl()
        add_wrapped(T('details_locked_need', skill_name(SKILL_FOR_VALUES), skill_name(SKILL_FOR_GENES)), COLOR_DARKGREY) -- EN: "Exact values need a %s animal trainer or anim..."
        nl()
        add_wrapped(keeper_text() .. '.', COLOR_LIGHTCYAN)
        return t
    end
    if not show_genes then
        add(T('details_note_values'), COLOR_DARKGREY) nl() -- EN: "Now = current value (training, age and mood c..."
        add(T('details_note_need_genes', skill_name(SKILL_FOR_GENES)), COLOR_DARKGREY) nl() -- EN: "Reading the genes needs an %s animal trainer..."
        add_wrapped(keeper_text() .. '.', COLOR_DARKGREY)
        return t
    end
    add(T('details_note_genes'), COLOR_DARKGREY) -- EN: "Herit. = heritable value, Now = current value..."
    local function percent(x) return math.floor(x * 100 + 0.5) end
    local single = gene_view == 'pairs' and GLYPH.square or GLYPH.bar
    local pair = GLYPH.square:rep(2)   -- an expressed pair: two squares of one colour
    -- symbol (one or two characters) and its explanation, aligned
    local function legend(glyph, color, text)
        nl()
        add(glyph, color)
        if #glyph < 2 then add(' ') end
        add_wrapped(text, COLOR_DARKGREY, 2, 5)
    end
    if defects_on() then
        legend(single, COLOR_RED, T('legend_defect_carrier')) -- EN: "= defect gene: harmless alone, but possibly p..."
        legend(pair, COLOR_RED, T('legend_defect_expressed', percent(DEFECT_PENALTY))) -- EN: "= defect pair: attribute -%d%%, shows DEFECT..."
    end
    if prime_on() then
        legend(single, COLOR_BROWN, T('legend_prime_carrier', percent(PRIME_CARRIER_BONUS))) -- EN: "= prime gene: barely noticeable (+%d%%), poss..."
        legend(pair, COLOR_YELLOW, T('legend_prime_expressed', percent(PRIME_BONUS))) -- EN: "= prime pair: attribute +%d%%, may pass the s..."
    end
    nl()
    for _, token in ipairs(gene_view_legend()) do table.insert(t, token) end
    -- where the genes of a pair came from, and how they are passed on: the
    -- second line keeps the first from reading as "the left one goes to the young"
    if gene_view == 'pairs' then
        nl()
        add_wrapped(T('legend_sides'), COLOR_GREY) -- EN: "Bred animals: left gene came from the mother,..."
    end
    nl()
    add_wrapped(T('legend_inheritance'), COLOR_GREY) -- EN: "Inheritance: each parent passes on one of its..."
    return t
end

-- Genes of a trait as label tokens, in the current gene view (bars or pairs),
-- like the attribute genes. special: whether the trait's prime and defect
-- genes (giant and stunting genes for size) act. colors: optional {strong, weak}
-- pens for traits whose genes are not good and weak but two directions
-- (metabolism: fast and slow); weak genes are then drawn like strong ones.
function trait_gene_tokens(genes, special, colors)
    local t = {}
    local function add(text, pen) table.insert(t, {text = text, pen = pen}) end
    local good = colors and colors.strong or COLOR_LIGHTGREEN
    local weak_pen = colors and colors.weak
    if gene_view == 'pairs' then
        for i = 1, #genes - 1, 2 do
            local a, b = genes:sub(i, i), genes:sub(i + 1, i + 1)
            local both_defect = special and a == DEFECT and b == DEFECT
            local both_prime = special and a == PRIME and b == PRIME
            for _, g in ipairs({a, b}) do
                if both_defect then add(GLYPH.square, COLOR_RED)
                elseif both_prime then add(GLYPH.square, COLOR_YELLOW)
                elseif special and g == PRIME then add(GLYPH.square, COLOR_BROWN)
                elseif is_strong(g) then add(GLYPH.square, good)
                elseif special and g == DEFECT then add(GLYPH.square, COLOR_RED)
                elseif weak_pen then add(GLYPH.square, weak_pen)
                else add(GLYPH.dot, COLOR_DARKGREY) end
            end
            if i < #genes - 1 then add(' ') end
        end
        return t, #genes * 3 // 2 - 1
    end
    local n = {pp = 0, dp = 0, good = 0, pin = 0, gs = 0, ps = 0, ds = 0}
    for i = 1, #genes - 1, 2 do
        local a, b = genes:sub(i, i), genes:sub(i + 1, i + 1)
        if special and a == PRIME and b == PRIME then n.pp = n.pp + 1
        elseif special and a == DEFECT and b == DEFECT then n.dp = n.dp + 1
        elseif is_strong(a) and is_strong(b) then
            for _, g in ipairs({a, b}) do
                if special and g == PRIME then n.pin = n.pin + 1 else n.good = n.good + 1 end
            end
        else
            for _, g in ipairs({a, b}) do
                if special and g == PRIME then n.ps = n.ps + 1
                elseif is_strong(g) then n.gs = n.gs + 1
                elseif special and g == DEFECT then n.ds = n.ds + 1 end
            end
        end
    end
    add(GLYPH.square:rep(2 * n.pp), COLOR_YELLOW)
    add(GLYPH.square:rep(n.good), good)
    add(GLYPH.square:rep(n.pin), COLOR_BROWN)
    add(GLYPH.bar:rep(n.gs), good)
    add(GLYPH.bar:rep(n.ps), COLOR_BROWN)
    add(GLYPH.bar:rep(n.ds), COLOR_RED)
    add(GLYPH.square:rep(2 * n.dp), COLOR_RED)
    local shown = 2 * n.pp + n.good + n.pin + n.gs + n.ps + n.ds + 2 * n.dp
    if weak_pen then add(GLYPH.bar:rep(#genes - shown), weak_pen)
    else add(GLYPH.dot:rep(#genes - shown), COLOR_DARKGREY) end
    return t, #genes
end

-- Second page of the details window: what the game itself stores about the
-- animal (colours, size, fat, wool, breeding state), described in words and,
-- with a skilled keeper, in numbers. Also the breeding warning next to the
-- sex symbol.
breeding_warning = nil
-- Rows that other mods add to the body table of the Traits page:
--   reqscript('bloodlines').trait_sources.my_mod = function(unit) return rows end
-- rows = {{label = 'Feed', now = '80%', word = 'well fed', pen = COLOR_GREEN}, ...}
-- or nil. label and word are shown as they are, now (up to 5 characters) from
-- Proficient on. Inherited traits can add gen (up to 6 characters) and genes
-- ('10' for each pair, 1 = strong, at most 5 pairs) for the columns of an
-- Expert. All but label and word may be left out. An error in a source only
-- leaves out its rows.
trait_sources = trait_sources or {}
local traits_text
do
    local GESTATION_TICKS = 201600   -- 168 days, all non-sentient animals
    local TICKS_PER_DAY, DAYS_PER_MONTH = 1200, 28
    local YOUNG_SHARE = 0.75         -- vanilla: none while young are over 75 %
    local SIZE_TYPES = {HEIGHT = 'traits_height', LENGTH = 'traits_length', BROADNESS = 'traits_broadness'}
    local FAT_MAX = 1000000

    -- Interest in the opposite sex: true, false, or nil when it does not apply
    local function interested(u)
        local soul = u.status.current_soul
        if not soul then return nil end
        local f = soul.orientation_flags
        if dfhack.units.isMale(u) then return f.romance_female or f.marry_female end
        if dfhack.units.isFemale(u) then return f.romance_male or f.marry_male end
    end

    -- Adults and young of the fort's animals of a species
    local function herd_counts(race)
        local adults, young = 0, 0
        for _, v in ipairs(df.global.world.units.active) do
            if v.race == race and dfhack.units.isActive(v) and not dfhack.units.isDead(v)
                and dfhack.units.isFortControlled(v) and not dfhack.units.isCitizen(v) then
                if dfhack.units.isAdult(v) then adults = adults + 1 else young = young + 1 end
            end
        end
        return adults, young
    end

    -- for the herd book (globals: the main chunk is at its local limit)
    animal_interested = interested

    -- Why the animal will not breed: text key, or nil. The most important
    -- reason wins: no interest > species limit > too many young.
    -- The one thing that stands out about an animal, for the pedigree: an
    -- expressed prime pair (Expert), else its best attribute (physical first;
    -- mental ones only when shown, Willpower only if it beats all physical
    -- ones), else a large size, a lot of fat, or a rare colour (when the
    -- colour catalogue shows rarity). Returns text, pen and a shorter text
    -- (the attribute with arrows), or nil.
    function standout_of(u)
        local knowledge = knowledge_level()
        if knowledge < 0 then return nil end
        local caste = caste_of(u)
        local g = state.gen[key(u.id)]
        local genes_ok = inheritance_mode() == 'mendel' and genotype_valid(g)
        local mental = mental_shown()
        local kinds = {{'p', PHYSICAL}}
        if mental then table.insert(kinds, {'m', MENTAL}) end
        if knowledge >= 2 and prime_on() and genes_ok then
            for _, kl in ipairs(kinds) do
                for _, a in ipairs(kl[2]) do
                    local genes = g[kl[1]] and g[kl[1]][a]
                    if genes and prime_counts(genes) > 0 then
                        return T('ped_prime', attr_name(a)), COLOR_YELLOW, attr_name(a) .. ' ' .. GLYPH.square .. GLYPH.square -- EN: "%s prime pair"
                    end
                end
            end
        end
        -- heritable value where the keeper knows it, else the current one
        local function value_of(kind, a)
            local obj = attribute_of(u, kind, a)
            if not obj then return nil end
            local r = att_range(u.race, u.caste, kind, a)
            local v = obj.value
            if knowledge >= 1 then
                local genes = genes_ok and g[kind] and g[kind][a]
                local e = state.erb[key(u.id)]
                if genes then v = genetic_value(genes, r)
                elseif e and e[kind] and e[kind][a] then v = e[kind][a] end
            end
            return v, r
        end
        local function best(kind, list, only)
            local best_a, best_level, best_d
            for _, a in ipairs(list) do
                if not only or only == a then
                    local v, r = value_of(kind, a)
                    if v then
                        local level = v > r[6] and 5 or level_of(v, r[3])
                        local d = (v - r[3]) / math.max(1, r[3])
                        if level > 0 and (not best_level or level > best_level
                                or (level == best_level and d > best_d)) then
                            best_a, best_level, best_d = a, level, d
                        end
                    end
                end
            end
            return best_a, best_level
        end
        local a, level = best('p', PHYSICAL)
        if mental then
            local wa, wl = best('m', MENTAL, 'WILLPOWER')
            if wa and (not level or wl > level) then a, level = wa, wl
            elseif not a then a, level = best('m', MENTAL) end
        end
        if a then
            local word = level == 5 and T('level_exceptional') or T(LEVEL_KEYS[level]) -- EN: "EXCEPTIONAL"
            local name = attr_name(a)
            -- English reads "High intuition"; German keeps "Intuition hoch"
            -- (the adjective would need the noun's gender)
            local text = name .. ' ' .. word
            if T('ped_level_first') == 'yes' then -- EN: "yes"
                text = word .. ' ' .. name:lower()
                text = text:sub(1, 1):upper() .. text:sub(2)
            end
            return text, level == 5 and COLOR_YELLOW or COLOR_LIGHTGREEN,
                attr_name(a) .. ' ' .. string.char(30):rep(math.min(level, 4))
        end
        -- size
        local factor, hi, n = 1, 1, 0
        for i, m in ipairs(caste.body_appearance_modifiers) do
            local name = df.appearance_modifier_type[m.modifier.type]
            local value = u.appearance.body_modifiers[i]
            if SIZE_TYPES[name] and value then
                factor = factor * value / 100
                hi = hi * m.modifier.ranges[6] / 100
                n = n + 1
            end
        end
        if n > 0 then
            local per = factor ^ (1 / n)
            local stage = factor > hi and 'size_gigantic' or per > 1.06 and 'size_very_large'
                or per > 1.02 and 'size_large'
            if stage then return T('traits_size') .. ' ' .. T(stage), COLOR_LIGHTGREEN end -- EN: "Size"
        end
        -- fat
        local fat = u.counters2.stored_fat
        if fat >= 600000 then
            return T('traits_fat') .. ' ' .. T(fat >= 800000 and 'fat_very_fat' or 'fat_fat'), COLOR_LIGHTGREEN -- EN: "Fat"
        end
        -- rare colour
        if knowledge >= 2 or setting('catalog', DEFAULTS.catalog) == 'always' then
            local rarest, rarest_ratio, rarest_n
            for i, mod in ipairs(caste.color_modifiers) do
                local index = u.appearance.colors[i]
                local p = color_frequencies(mod)[index]
                local count = #mod.pattern_index
                if p and count > 1 and (not rarest_ratio or p * count < rarest_ratio) then
                    rarest, rarest_ratio, rarest_n = {p = p, pattern = mod.pattern_index[index]}, p * count, count
                end
            end
            if rarest and rarest_ratio < 0.5 then
                local word, pen = rarity_of(rarest.p, rarest_n)
                return color_name(rarest.pattern) .. ' (' .. word .. ')', pen, color_name(rarest.pattern)
            end
        end
        return nil
    end

    function breeding_warning(u)
        local ok_gelded, gelded = pcall(dfhack.units.isGelded, u)
        if ok_gelded and gelded then return nil end
        -- infertile: Expert from the genes, Proficient once a failed mating showed it
        if is_infertile(u.id) then
            local knowledge = knowledge_level()
            if knowledge >= 2 or (knowledge >= 1 and (state.fehl or {})[key(u.id)]) then return 'warn_infertile' end
        end
        if interested(u) == false then
            return dfhack.units.isMale(u) and 'warn_no_females' or 'warn_no_males'
        end
        if not dfhack.units.isAdult(u) then return nil end
        local adults, young = herd_counts(u.race)
        if adults + young >= species_cap(u.race) then return 'warn_species_limit' end   -- young count too
        if young > YOUNG_SHARE * (adults + young) then return 'warn_too_many_young' end
    end

    function traits_text(u)
        local caste = caste_of(u)
        local knowledge = knowledge_level()
        size_genes_shown = false
        meta_genes_shown = false
        wool_genes_shown = false
        fat_target_shown = false
        fat_now_shown = false
        fert_genes_shown = false
        local t = {}
        local function add(text, pen) table.insert(t, {text = text, pen = pen}) end
        local function nl() table.insert(t, NEWLINE) end
        -- a text key, or {text =} for a row of another mod
        local function label(key_) add(pad(' ' .. (type(key_) == 'table' and key_.text or T(key_)), 19)) end
        -- clickable key hints ("c: colour catalogue"): the key in green, the
        -- line remembered for the window's click handler
        -- like DFHack's buttons, the text after the key lights up under the
        -- mouse (hover.line is set by the label while it draws)
        local actions, hover = {}, {}
        local function hint(text, action)
            local line = 1
            for _, token in ipairs(t) do if token == NEWLINE then line = line + 1 end end
            actions[line] = action
            local k, rest = text:match('^(.-)(:.*)$')
            if not k then k, rest = '', text end
            add(k, COLOR_LIGHTGREEN)
            table.insert(t, {text = rest, pen = function()
                return hover.line == line and HOVER_PEN or COLOR_GREY
            end})
        end

        -- colours per body zone, with the hidden colour a keeper knows of
        add(T('traits_colors'), COLOR_YELLOW) -- EN: "Colours"
        if not details_compact then add('   ') hint(T('traits_catalog_key'), 'catalog') end -- EN: "c: colour catalogue"
        nl()
        local carried = (state.traeger or {})[key(u.id)] or {}
        local genes = u.appearance.genes.colors
        for i, mod in ipairs(caste.color_modifiers) do
            local pattern = mod.pattern_index[u.appearance.colors[i]]
            if pattern then
                add(pad(' ' .. raw_word('part_', mod.part), 19))
                local color = color_name(pattern)
                local swatches, sw = pattern_swatches(pattern)
                append(t, swatches)
                if sw > 0 then add(' ') sw = sw + 1 end
                add(color, COLOR_WHITE)
                local hidden, hidden_pattern
                if knowledge >= 2 and mod.genetic_model == df.genetic_model_type.DOMINANT_LESS
                    and mod.genetic_index + 1 < #genes then
                    local a, b = genes[mod.genetic_index], genes[mod.genetic_index + 1]
                    local shown = u.appearance.colors[i]
                    local other = (a == shown) and b or a
                    local other_pattern = mod.pattern_index[other]
                    if a ~= b and other_pattern and other_pattern ~= pattern then
                        hidden_pattern = other_pattern
                        hidden = T('traits_carries', color_name(other_pattern)) -- EN: "carries %s"
                    end
                elseif knowledge >= 1 and carried[tostring(i)] then
                    hidden_pattern = carried[tostring(i)]
                    hidden = T('traits_seen_offspring', color_name(carried[tostring(i)])) -- EN: "seen in offspring: %s"
                end
                if hidden then
                    -- next to the colour from column 47, else on its own line
                    local used = 19 + sw + #color
                    local hsw, hw = pattern_swatches(hidden_pattern)
                    local need = #hidden + (hw > 0 and hw + 1 or 0)
                    if used + 2 <= 47 and 47 + need <= DETAILS_WIDTH then
                        add((' '):rep(47 - used))
                    elseif used + 2 + need <= DETAILS_WIDTH then
                        add('  ')
                    else
                        nl() add((' '):rep(21))
                    end
                    if hw > 0 then append(t, hsw) add(' ') end
                    add(hidden, COLOR_LIGHTCYAN)
                end
                nl()
            end
        end
        nl()

        -- body: a table like the attributes (name, Now, Gen., Genes, level):
        -- size, metabolism, fat and wool one under the other, so their gene
        -- bars line up. Below the table what the fat does and the food need.
        -- Now from Proficient, Gen. and the genes from Expert (Gen. of the fat
        -- is its target, which the metabolism genes set).
        local show_now = knowledge >= 1 and not details_compact
        local show_gen = knowledge >= 2
        local gene_w = gene_view == 'pairs' and 3 * GENE_PAIRS or 2 * GENE_PAIRS + 1
        local function signed(n) return (n > 0 and '+' or '') .. n end
        local function row(label_key, now_text, gen_text, genes, word, word_pen, note)
            label(label_key)
            if show_now then add(rpad(now_text or '', 6), COLOR_WHITE) end
            if show_gen then
                add(rpad(gen_text or '', 7), COLOR_WHITE)
                add('  ')
                if genes then
                    append(t, genes.tokens)
                    add((' '):rep(math.max(0, gene_w - genes.w)))
                else
                    add((' '):rep(gene_w))
                end
            elseif show_now then
                add('  ')
            end
            add(word, word_pen or COLOR_WHITE)
            if note then add('  ' .. note, COLOR_GREY) end
            nl()
        end

        add(pad(T('traits_body'), 19), COLOR_YELLOW) -- EN: "Body"
        if show_now then add(rpad(T('col_now'), 6), COLOR_YELLOW) end -- EN: "Now"
        if show_gen then
            add(rpad(T('col_genetic'), 7) .. '  ' .. pad(T('col_genes'), gene_w), COLOR_YELLOW) -- EN: "Herit." | "Genes"
        elseif show_now then
            add('  ')
        end
        add(T('col_level'), COLOR_YELLOW) -- EN: "Level"
        nl()

        -- size
        local factor, lo, hi, n = 1, 1, 1, 0
        for i, m in ipairs(caste.body_appearance_modifiers) do
            local name = df.appearance_modifier_type[m.modifier.type]
            local value = u.appearance.body_modifiers[i]
            if SIZE_TYPES[name] and value then
                factor = factor * value / 100
                lo = lo * m.modifier.ranges[0] / 100
                hi = hi * m.modifier.ranges[6] / 100
                n = n + 1
            end
        end
        if n > 0 then
            local per = factor ^ (1 / n)
            local stage = factor > hi and 'size_gigantic' or factor < lo and 'size_stunted'
                or per < 0.94 and 'size_very_small' or per < 0.98 and 'size_small'
                or per <= 1.02 and 'size_average' or per <= 1.06 and 'size_large' or 'size_very_large'
            local genes, gen_text
            if show_gen and size_genes_on() then
                local g, created = trait_genes(u, u.id, 'size')
                if created then genes_created = true end
                if g then
                    size_genes_shown = not details_compact
                    local tokens, w = trait_gene_tokens(g, giants_act(u.race))
                    genes = {tokens = tokens, w = w}
                    gen_text = signed(math.floor((size_volume(g, u.race, u.caste) - 1) * 100 + 0.5)) .. '%'
                end
            end
            row('traits_size', signed(math.floor((factor - 1) * 100 + 0.5)) .. '%', gen_text, genes, T(stage),
                (stage == 'size_gigantic' and COLOR_YELLOW) or (stage == 'size_stunted' and COLOR_LIGHTRED) or COLOR_WHITE)
        end

        -- metabolism and fat
        local met, met_genes
        if metabolism_on() then
            local g, created = trait_genes(u, u.id, 'meta')
            if created then genes_created = true end
            if g then met, met_genes = metabolism_of(g), g end
        end
        if met then
            local m = math.floor(met.m + 0.5)
            local stage = m <= 85 and 'meta_very_slow' or m <= 95 and 'meta_slow' or m <= 104 and 'meta_normal'
                or m <= 114 and 'meta_fast' or 'meta_very_fast'
            local genes
            if show_gen then
                meta_genes_shown = not details_compact
                local tokens, w = trait_gene_tokens(met_genes, true, {strong = COLOR_LIGHTCYAN, weak = COLOR_LIGHTMAGENTA})
                genes = {tokens = tokens, w = w}
            end
            row('traits_metabolism', m .. '%', m .. '%', genes, T(stage))
        end
        local fat = u.counters2.stored_fat
        local fat_stage = fat < 300000 and 'fat_lean' or fat < 400000 and 'fat_slim'
            or fat < 600000 and 'fat_normal' or fat < 800000 and 'fat_fat' or 'fat_very_fat'
        -- in the genes column a scale of 0..100 % fat with two white blocks at
        -- the natural fat level (from the metabolism genes). From FAT_NOW_OFF
        -- away, one light blue block marks the fat now: one of the white blocks
        -- turns light blue while the fat is still inside them, otherwise a
        -- block of its own appears on the scale.
        local fat_scale
        if met and show_gen then
            fat_target_shown = not details_compact
            fat_scale = {tokens = fat_scale_tokens(fat, met.target, gene_w - 1), w = gene_w - 1}
        end
        row('traits_fat', math.floor(fat * 100 / FAT_MAX + 0.5) .. '%',
            met and (math.floor(met.target * 100 / FAT_MAX + 0.5) .. '%'), fat_scale, T(fat_stage))

        -- wool: length now / length at which it can be shorn
        for _, layer in ipairs{wool_layer(u.race, u.caste)} do
            local length
            for _, idx in ipairs(layer.bp_modifiers_idx) do
                local v = u.appearance.bp_modifiers[idx]
                if v and (not length or v < length) then length = v end
            end
            if length then
                local full = layer.length
                local stage = length >= full and 'wool_ready' or length < 10 and 'wool_shorn'
                    or length < full / 3 and 'wool_short' or length < full * 2 / 3 and 'wool_medium' or 'wool_long'
                -- wool genes: Herit. = growth speed (100 % = vanilla)
                local genes, gen_text, pen = nil, nil, stage == 'wool_ready' and COLOR_LIGHTGREEN or COLOR_WHITE
                if wool_on() then
                    local g, created = trait_genes(u, u.id, 'wool')
                    if created then genes_created = true end
                    if g then
                        local w = wool_of(g)
                        if w.hairless then stage, pen = 'wool_hairless', COLOR_LIGHTRED end
                        if show_gen then
                            wool_genes_shown = not details_compact
                            local tokens, tw = trait_gene_tokens(g, true)
                            genes = {tokens = tokens, w = tw}
                            gen_text = math.floor(w.rate * 100 + 0.5) .. '%'
                        end
                    end
                end
                row('traits_wool', tostring(length), gen_text, genes, T(stage), pen)
            end
            break
        end

        -- fertility: Now = the litters or clutches so far, Herit. = the
        -- expected size (Expert), Level from the genes (Expert) or from the
        -- litters so far; infertility shows once the keeper can know it.
        -- Young too: their genes are fixed at birth and matter for choosing
        -- which ones to keep.
        if fertility_on() then
            local g, created = trait_genes(u, u.id, 'fert')
            if created then genes_created = true end
            if g then
                local f = fertility_of(g)
                local lo, hi, rare, eggs = offspring_range(u.race, u.caste)
                local avg = rare and 1 or (lo + hi) / 2
                -- a male shows his daughters' litters (an observation, no skill needed)
                local by_daughters = dfhack.units.isMale(u)
                local seen_lo, seen_hi, seen_sum, seen_n
                if by_daughters then seen_lo, seen_hi, seen_sum, seen_n = daughter_litter_stats(u.id)
                else seen_lo, seen_hi, seen_sum, seen_n = litter_stats(u.id) end
                local now_text = seen_n > 0 and (seen_lo == seen_hi and tostring(seen_lo)
                    or seen_lo .. '-' .. seen_hi) or '-'
                local known_infertile = f.infertile and (knowledge >= 2
                    or (knowledge >= 1 and (state.fehl or {})[key(u.id)] ~= nil))
                local level, pen = 'fert_unknown', COLOR_GREY
                local e = show_gen and expected_offspring(f, lo, hi, rare, eggs)
                local measure = e or (seen_n > 0 and seen_sum / seen_n)
                if known_infertile then level, pen = 'fert_infertile', COLOR_LIGHTRED
                elseif measure then
                    local r = measure / avg
                    level = r < 0.85 and 'fert_low' or r <= 1.15 and 'fert_normal' or r <= 1.6 and 'fert_high' or 'fert_very_high'
                    pen = COLOR_WHITE
                end
                local genes
                if show_gen then
                    fert_genes_shown = not details_compact
                    local tokens, w = trait_gene_tokens(g, true)
                    genes = {tokens = tokens, w = w}
                end
                local note = not dfhack.units.isAdult(u) and T('fert_immature') -- EN: "(not mature)"
                    or by_daughters and seen_n > 0 and not show_gen and T('fert_daughters') or nil -- EN: "(daughters' litters)"
                row('traits_fertility', now_text, e and (f.infertile and '0' or decimal(e, 1)), genes, T(level), pen, note)
            end
        end

        -- hair, feathers, scales
        for _, r in ipairs(coat_rows(u)) do
            local genes
            if show_gen and r.genes then
                local tokens, w = trait_gene_tokens(r.genes, false)
                genes = {tokens = tokens, w = w}
            end
            row(r.label, r.now, r.gen, genes, r.word, r.pen)
        end

        -- rows of other mods, in a fixed order
        local sources = {}
        for name in pairs(trait_sources) do table.insert(sources, name) end
        table.sort(sources)
        for _, name in ipairs(sources) do
            local ok_rows, rows = pcall(trait_sources[name], u)
            for _, r in ipairs(ok_rows and type(rows) == 'table' and rows or {}) do
                local genes
                if show_gen and type(r.genes) == 'string' and #r.genes <= 2 * GENE_PAIRS then
                    local tokens, w = trait_gene_tokens(r.genes, false)
                    genes = {tokens = tokens, w = w}
                end
                row({text = tostring(r.label)}, r.now and tostring(r.now), r.gen and tostring(r.gen), genes,
                    tostring(r.word or ''), r.pen)
            end
        end

        -- below the table: what the fat does, a grazer's food need
        local had = met and (state.fett_mod or {})[key(u.id)]
        if had and knowledge >= 1 then
            if (had.a or 0) ~= 0 or (had.e or 0) ~= 0 then
                add(' ' .. T('meta_fat_effect', signed(had.a or 0), signed(had.e or 0)), -- EN: "From fat: Agility %s %%, Endurance %s %%"
                    (had.a or 0) < 0 and COLOR_LIGHTRED or COLOR_LIGHTGREEN)
                nl()
            end
            if (had.r or 0) ~= 0 or (had.d or 0) ~= 0 or (had.t or 0) ~= 0 then
                -- three stages by how far below its fat target the animal is
                local limit = met.target * (1 - STARVE_GRACE)
                local p = limit > 0 and math.max(0, (limit - fat) / limit) or 0
                local stage = p < 1 / 3 and 1 or p < 2 / 3 and 2 or 3
                add(' ' .. T('meta_underfed_' .. stage, signed(had.r or 0), signed(had.d or 0), signed(had.t or 0)),
                    stage == 1 and COLOR_YELLOW or COLOR_LIGHTRED)
                nl()
            end
        end
        -- brooding: she lives off her fat; a grazer whose fat runs out before
        -- the eggs hatch needs a chain next to the nest box (a caretaker feeds her)
        local ok_b, brood, idle = pcall(brooding_mothers)
        local brood_left = ok_b and brood[u.id]
        local idle_brooding = ok_b and idle and idle[u.id] or false
        -- Expert: days to go and how long her fat lasts; Proficient: that she
        -- lives off her fat; without a skilled keeper only a thin grazer
        -- stands out. A grazer whose fat will not last gets the chain advice.
        local caste_ = df.creature_raw.find(u.race).caste[u.caste]
        if met and idle_brooding and caste_.flags.GRAZER and (knowledge >= 1 or u.flags1.chained) then
            -- an infertile clutch: no days to go, only how long her fat lasts
            -- (chained: a caretaker feeds her, see metabolism_day)
            local width = details_compact and COMPACT_WIDTH or DETAILS_WIDTH
            local lasts = math.floor(fat / math.max(1, brood_drain(met)))
            local text = u.flags1.chained and T('meta_brooding_chained') -- EN: "Brooding. Chained, she does not live off her..."
                or knowledge >= 2 and T('meta_brooding_idle_days', day_count(lasts)) -- EN: "Brooding: she lives off her fat, it lasts abo..."
                or T('meta_brooding') -- EN: "Brooding: she lives off her fat."
            append(t, wrapped(' ' .. text, width, COLOR_LIGHTCYAN, 1))
            nl()
        end
        if met and brood_left and brood_left > 0 and caste_.flags.GRAZER then
            local left_days = (brood_left + TICKS_PER_DAY - 1) // TICKS_PER_DAY
            local lasts = math.floor(fat / math.max(1, brood_drain(met)))
            -- these lines are long: wrapped to the window, indented by one
            local width = details_compact and COMPACT_WIDTH or DETAILS_WIDTH
            local function line(text, pen)
                append(t, wrapped(' ' .. text, width, pen, 1))
                nl()
            end
            if u.flags1.chained then
                -- a caretaker feeds her, her fat is not used up (metabolism_day)
                line(knowledge >= 2 and T('meta_brooding_chained_days', day_count(left_days)) -- EN: "Brooding: %s to go. Chained, she does not liv..."
                    or T('meta_brooding_chained'), COLOR_LIGHTCYAN) -- EN: "Brooding. Chained, she does not live off her..."
            elseif knowledge >= 2 then
                line(T('meta_brooding_days', day_count(left_days), day_count(lasts)), COLOR_LIGHTCYAN) -- EN: "Brooding: %s to go; she lives off her fat, it..."

            elseif knowledge == 1 then
                line(T('meta_brooding'), COLOR_LIGHTCYAN) -- EN: "Brooding: she lives off her fat."

            end
            local warn_key, warn_pen = brood_warning(u, met, left_days, knowledge)
            if warn_key then line(T(warn_key), warn_pen) end
        end
        if met and not (brood_left and brood_left > 0) then
            local warn_key, warn_pen = lay_warning(u, met, knowledge)
            if warn_key then
                append(t, wrapped(' ' .. T(warn_key), DETAILS_WIDTH, warn_pen, 1))
                nl()
            end
        end
        if met and knowledge >= 1 and caste.flags.GRAZER and not (brood_left and brood_left > 0) then
            local factor = appetite(fat, met.target, met)
            -- wrapped like the warnings above (the German text did not fit)
            append(t, wrapped(' ' .. T(factor > 1 and 'meta_food_catch_up' or factor < 1 and 'meta_food_hold_back' or 'meta_food',
                math.floor(food_need(u, met) * 100 + 0.5)), DETAILS_WIDTH, COLOR_GREY, 1))
            nl()
        end
        nl()

        -- breeding
        add(T('traits_breeding'), COLOR_YELLOW) nl() -- EN: "Breeding"
        local interest = interested(u)
        if interest ~= nil then
            label('traits_interest')
            local male = dfhack.units.isMale(u)
            if interest then
                add(T(male and 'interest_females' or 'interest_males'), COLOR_WHITE)
            else
                add(T(male and 'interest_no_females' or 'interest_no_males'), COLOR_LIGHTRED)
            end
            nl()
        end
        -- a mating the mod ended (infertile parent): an untrained keeper sees
        -- "mated" for the first fifth of a gestation, then the failure;
        -- Proficient sees it at once
        local fail = (state.fehl or {})[key(u.id)]
        local fail_shown = fail and (knowledge >= 1 or now() - fail.t > GESTATION_TICKS * 0.2)
        local function fail_text(k)
            local partner = fail.p and fail.p ~= -1 and df.unit.find(fail.p)
            return T(k, fail.n, partner and dfhack.units.getReadableName(partner) or '?')
        end
        if dfhack.units.isFemale(u) and dfhack.units.isAdult(u) and caste.flags.LAYS_EGGS then
            label('traits_eggs')
            if fail and u.pregnancy_timer <= 0 and fail_shown then
                add(fail_text('eggs_failed'), COLOR_YELLOW)
            elseif fail and u.pregnancy_timer <= 0 and now() - fail.t <= GESTATION_TICKS * 0.2 then
                add(T('eggs_fertile'), COLOR_LIGHTCYAN) -- EN: "fertile (mated)"
            elseif u.pregnancy_timer > 0 then
                add(T('eggs_fertile'), COLOR_LIGHTCYAN) -- EN: "fertile (mated)"
            else
                add(T('eggs_infertile'), COLOR_GREY) -- EN: "infertile (not mated)"
            end
            nl()
            -- sitting on an infertile clutch: she never stops by herself (the
            -- eggs are known infertile from a skilled keeper, or when she was
            -- never mated)
            local ok_i, _, idle = pcall(brooding_mothers)
            if ok_i and idle and idle[u.id] and (knowledge >= 1 or (u.pregnancy_timer <= 0 and not fail)) then
                append(t, wrapped(' ' .. T('eggs_brooding_idle'), details_compact and COMPACT_WIDTH or DETAILS_WIDTH, -- EN: "She broods infertile eggs. They never hatch:..."
                    COLOR_YELLOW, 1))
                nl()
            end
        elseif dfhack.units.isFemale(u) and dfhack.units.isAdult(u) then
            label('traits_pregnancy')
            local timer = u.pregnancy_timer
            if timer <= 0 and fail and fail_shown then
                add(fail_text('preg_failed'), COLOR_YELLOW)
            elseif timer <= 0 and fail and now() - fail.t <= GESTATION_TICKS * 0.2 then
                add(T('preg_mated'), COLOR_LIGHTCYAN) -- EN: "mated"
            elseif timer <= 0 then
                add(T('preg_none'), COLOR_GREY) -- EN: "not mated"
            elseif knowledge == 0 and timer > GESTATION_TICKS * 0.8 then
                add(T('preg_mated'), COLOR_LIGHTCYAN) -- EN: "mated"
            else
                local days = (timer + TICKS_PER_DAY - 1) // TICKS_PER_DAY
                local months = math.floor(days / DAYS_PER_MONTH + 0.5)
                if knowledge >= 2 then
                    add(T('preg_days', day_count(days, true)), COLOR_LIGHTCYAN) -- EN: "pregnant, due in %s"
                elseif knowledge == 1 then
                    add(T(months >= 2 and 'preg_months' or months == 1 and 'preg_month' or 'preg_soon', months), COLOR_LIGHTCYAN)
                else
                    add(T('preg_yes'), COLOR_LIGHTCYAN) -- EN: "pregnant"
                end
            end
            nl()
        end
        -- origin: bought or wild-caught (watched by the mod), else founder if
        -- no parents are recorded; young bred here show their parents elsewhere
        local origin = (state.herkunft or {})[key(u.id)]
        local origin_key = origin == 'wild' and 'origin_wild' or origin == 'gekauft' and 'origin_bought'
            or (not state.children[key(u.id)] and 'origin_founder')
        if origin_key then
            label('traits_origin')
            add(T(origin_key), COLOR_WHITE) nl()
        end
        local warning = breeding_warning(u)
        if warning and interest ~= false then   -- missing interest already has its own line
            label('traits_note')
            add(T(warning), COLOR_LIGHTRED) nl()
        end
        nl()
        add(T('traits_note_head'), COLOR_YELLOW) -- EN: "Note"
        local note = note_of(u.id)
        nl()
        if note then append(t, wrapped(' ' .. note, DETAILS_WIDTH, COLOR_LIGHTCYAN, 1)) nl() end
        if not details_compact then   -- the pair planner's windows take no keys
            add(' ') hint(T('traits_note_key'), 'note') nl() -- EN: "n: write or change the note"
            add(' ') hint(T('traits_pair_key'), 'pair') nl() -- EN: "p: find a breeding partner (pair planner)"
            add(' ') hint(T('traits_tree_key'), 'tree') nl() -- EN: "t: family tree (pedigree)"
            add(' ') hint(T('traits_offspring_key'), 'offspring') nl() -- EN: "o: offspring and siblings"
        end
        -- one short colour legend for all trait genes; the details (what a
        -- pair does, how much) are in the help window (?)
        if (size_genes_shown or meta_genes_shown or wool_genes_shown or fert_genes_shown) and not details_compact then
            nl()
            local single = gene_view == 'pairs' and GLYPH.square or GLYPH.bar
            local pair = GLYPH.square:rep(2)
            local items = {{pair, COLOR_YELLOW, 'legend_traits_prime_pair'}, {single, COLOR_BROWN, 'legend_traits_prime_gene'},
                {pair, COLOR_RED, 'legend_traits_defect_pair'}, {single, COLOR_RED, 'legend_traits_defect_gene'}}
            if fat_target_shown then
                table.insert(items, {pair, COLOR_WHITE, 'legend_fat_target'})
                if fat_now_shown then table.insert(items, {single, COLOR_LIGHTBLUE, 'legend_fat_now'}) end
            end
            if meta_genes_shown then
                table.insert(items, {single, COLOR_LIGHTCYAN, 'legend_fast'})
                table.insert(items, {single, COLOR_LIGHTMAGENTA, 'legend_slow'})
            end
            local used = 0
            for i, l in ipairs(items) do
                local text = ' ' .. T(l[3])
                local w = (i > 1 and 2 or 0) + #l[1] + #text
                if used > 0 and used + w > DETAILS_WIDTH then nl() used = 0 w = w - 2 end
                if used > 0 then add('  ') end
                add(l[1], l[2]) add(text, COLOR_GREY)
                used = used + w
            end
            nl()
        end
        if knowledge < 1 then
            nl()
            append(t, wrapped(T('traits_locked', skill_name(SKILL_FOR_VALUES)), DETAILS_WIDTH, COLOR_DARKGREY)) -- EN: "Numbers and hidden colours need a %s animal t..."
        elseif knowledge < 2 then
            nl()
            append(t, wrapped(T('traits_need_genes', skill_name(SKILL_FOR_GENES)), DETAILS_WIDTH, COLOR_DARKGREY)) -- EN: "Hidden colours the animal has not passed on y..."
        end
        return t, actions, hover
    end
end

-- Favourites: a star in one of the game's colours per animal
-- (state.favoriten: [unit id] = colour 1..15, kept after death or sale). The
-- colour names are a player preference (dfhack-config/bloodlines.json,
-- fav_names), the same in every fortress. Globals: the main chunk is at its
-- local limit.
FAV_COLORS = {COLOR_YELLOW, COLOR_LIGHTGREEN, COLOR_LIGHTRED, COLOR_LIGHTCYAN, COLOR_LIGHTMAGENTA,
    COLOR_LIGHTBLUE, COLOR_WHITE, COLOR_GREEN, COLOR_RED, COLOR_CYAN, COLOR_MAGENTA, COLOR_BLUE,
    COLOR_BROWN, COLOR_GREY}
FAV_GLYPH = '*'

function favourite_of(id)
    return (state.favoriten or {})[key(id)]
end

function set_favourite(id, color)
    state.favoriten = state.favoriten or {}
    state.favoriten[key(id)] = color
    persist()
    -- the pair planner's lists show the stars too
    if pair_screen then pcall(pair_screen.refresh_stars, pair_screen) end
end

function favourite_name(color)
    local names = read_config().fav_names
    local own = type(names) == 'table' and names[tostring(color)]
    if type(own) == 'string' and own ~= '' then return to_cp437(own) end
    return T('fav_color_' .. color)
end

-- Renames a star colour for every fortress; empty text = default name.
-- Text typed in the game is CP437; the config file holds UTF-8.
function rename_favourite(color, text)
    local cfg = read_config()
    if type(cfg.fav_names) ~= 'table' then cfg.fav_names = {} end
    text = (text or ''):match('^%s*(.-)%s*$')
    cfg.fav_names[tostring(color)] = text ~= '' and (dfhack.df2utf and dfhack.df2utf(text) or text) or nil
    pcall(json.encode_file, cfg, CONFIG_FILE)
end

-- Short note per animal (state.notizen: [unit id] = text as typed, CP437),
-- kept after death or sale
function note_of(id)
    return (state.notizen or {})[key(id)]
end

function set_note(id, text)
    state.notizen = state.notizen or {}
    text = (text or ''):match('^%s*(.-)%s*$')
    state.notizen[key(id)] = text ~= '' and text or nil
    persist()
end

NOTE_MAX = 60   -- characters, so a note fits one line everywhere

-- The game's input box takes any length; this stops typing at max characters
-- (a pasted text is cut when it is saved)
-- Input dialog with clickable "Enter: OK" and "Esc: Cancel" under the field
-- (DFHack's InputBox only takes the keys)
OkInputBox = defclass(OkInputBox, (require('gui.dialogs') or {}).InputBox)
OkInputBox.focus_path = 'bloodlines/input'   -- a mod screen: clears pictures under it

-- extras: optional buttons in a line above OK/Cancel, {key, label, fill}:
-- fill() returns a text for the input field (e.g. a name from the lists)
OkInputBox.ATTRS{extras = DEFAULT_NIL}

function OkInputBox:init()
    local ok, cancel = T('input_ok'), T('input_cancel') -- EN: "OK" | "Cancel"
    self:addviews{
        widgets.HotkeyLabel{view_id = 'ok_button', frame = {l = 0, h = 1, w = 7 + #ok},
            key = 'SELECT', label = ok, on_activate = function() self:onInput({SELECT = true}) end},
        widgets.HotkeyLabel{view_id = 'cancel_button', frame = {l = 7 + #ok + 3, h = 1, w = 5 + #cancel},
            key = 'LEAVESCREEN', label = cancel, on_activate = function() self:onInput({LEAVESCREEN = true}) end},
    }
    self.extra_buttons = {}
    local left = 0
    for _, extra in ipairs(self.extras or {}) do
        local w = 8 + #extra.label
        local button = widgets.HotkeyLabel{frame = {l = left, h = 1, w = w}, key = extra.key, label = extra.label,
            on_activate = function()
                local text = extra.fill()
                local edit = self.subviews.edit
                if text and edit then edit:setText(text) end
            end}
        self:addviews{button}
        table.insert(self.extra_buttons, button)
        left = left + w + 2
    end
end

function OkInputBox:getWantedFrameSize()
    local mw, mh = OkInputBox.super.getWantedFrameSize(self)
    local extra_rows = #(self.extra_buttons or {}) > 0 and 1 or 0
    local width = 0
    for _, b in ipairs(self.extra_buttons or {}) do
        b.frame.t = mh + 1
        width = b.frame.l + b.frame.w
    end
    self.subviews.ok_button.frame.t = mh + 1 + extra_rows
    self.subviews.cancel_button.frame.t = mh + 1 + extra_rows
    return math.max(mw, width), mh + 2 + extra_rows
end

-- Same arguments as dialogs.showInputPrompt, plus optional extra buttons
function input_prompt(title, text, tcolor, input, on_input, on_cancel, min_width, extras)
    local box = OkInputBox{frame_title = title, text = text, text_pen = tcolor, input = input,
        on_input = on_input, on_cancel = on_cancel, frame_width = min_width, extras = extras}
    box:show()
    return box
end

function limit_input(box, max)
    local edit = box and box.subviews and box.subviews.edit
    if edit and edit.text_area then
        edit.text_area.on_char = function(_, text) return #text < max end
    end
    return box
end

function edit_note(id, on_done)
    local u = df.unit.find(id)
    limit_input(input_prompt(T('note_title'), -- EN: "Note"
        {{text = u and dfhack.units.getReadableName(u) or '', pen = COLOR_WHITE}, NEWLINE,
         {text = T('note_prompt', NOTE_MAX), pen = COLOR_GREY}}, nil, note_of(id) or '', -- EN: "A short note (max. %d characters), empty = de..."
        function(text)
            set_note(id, text:sub(1, NOTE_MAX))
            if on_done then on_done() end
        end, nil, NOTE_MAX + 4), NOTE_MAX)
end

-- Help for the details window (?): what the columns, genes and traits mean,
-- with the numbers the pages leave out. Scrolls with the mouse wheel or the
-- cursor keys if it does not fit.
HELP_PARTS = {'columns', 'knowledge', 'genes', 'size', 'meta', 'fat', 'wool', 'coat', 'fertility', 'character', 'colours'}

DetailsHelpWindow = defclass(DetailsHelpWindow, widgets.Window)
DetailsHelpWindow.ATTRS{resizable = true}

function DetailsHelpWindow:init()
    self:addviews{widgets.Label{view_id = 'text', frame = {t = 0, l = 0, r = 0, b = 0}, auto_height = false, text = ''}}
end

function DetailsHelpWindow:postUpdateLayout(frame_body)
    if not frame_body or frame_body.width == self.text_w then return end
    self.text_w = frame_body.width
    local t = {}
    for i, part in ipairs(HELP_PARTS) do
        if i > 1 then table.insert(t, NEWLINE) table.insert(t, NEWLINE) end
        table.insert(t, {text = T('help_h_' .. part), pen = COLOR_YELLOW})
        table.insert(t, NEWLINE)
        append(t, rich_wrap(T('help_' .. part), frame_body.width - 3))   -- room for the scroll bar
    end
    self.subviews.text:setText(t)
end

DetailsHelpScreen = defclass(DetailsHelpScreen, gui.ZScreen)
DetailsHelpScreen.ATTRS{focus_path = 'bloodlines/help', defocusable = false}

function DetailsHelpScreen:init()
    self:addviews{DetailsHelpWindow{frame_title = T('help_title'), frame = window_frame(82, 50, 20)}} -- EN: "Breeding details: help"
end

function open_details_help()
    DetailsHelpScreen{}:show()
end

-- Help texts with colours: {g}green{/}, {r} red, {y} yellow, {c} cyan,
-- {m} magenta, {k} a key (light green), {d} grey, {w} white, {o} brown,
-- {x} dark red, {b} light blue, {D} dark grey; {/} back to
-- white. A | in the text starts a new line (a real line break would not
-- survive the conversion to the game's character set), a line starting with
-- "- " is a list item (wrapped lines are indented under it). A ~ is a
-- space that never breaks, e.g. "(g~switches)" stays on one line.
RICH_PENS = {g = COLOR_LIGHTGREEN, r = COLOR_LIGHTRED, y = COLOR_YELLOW, c = COLOR_LIGHTCYAN,
    m = COLOR_LIGHTMAGENTA, k = COLOR_LIGHTGREEN, d = COLOR_GREY, w = COLOR_WHITE,
    o = COLOR_BROWN, x = COLOR_RED, b = COLOR_LIGHTBLUE, D = COLOR_DARKGREY, G = COLOR_GREEN}

-- A name put into markup: in the given tag's colour, without characters
-- that mean something there
function rich_name(name, tag)
    return '{' .. tag .. '}' .. tostring(name):gsub('[{}|~]', '') .. '{/}'
end

-- the text split into pieces of one colour: {{text, pen}, ...}; {/} goes
-- back to `base` (white if not given)
function rich_pieces(line, base)
    base = base or COLOR_WHITE
    local pieces, pen, pos = {}, base, 1
    while pos <= #line do
        local a, b, tag = line:find('{([%a/])}', pos)
        if not a then
            table.insert(pieces, {line:sub(pos), pen})
            break
        end
        if a > pos then table.insert(pieces, {line:sub(pos, a - 1), pen}) end
        pen = tag == '/' and base or RICH_PENS[tag] or base
        pos = b + 1
    end
    return pieces
end

-- Label tokens of the text, wrapped to width
function rich_wrap(markup, width, base)
    local out = {}
    local first = true
    for line in (markup .. '|'):gmatch('(.-)|') do
        if not first then table.insert(out, NEWLINE) end
        first = false
        local indent = line:sub(1, 2) == '- ' and 2 or 0
        -- words made of pieces (a word may change colour, e.g. "red," )
        local words, word = {}, nil
        for _, piece in ipairs(rich_pieces(line, base)) do
            local text, pen = piece[1], piece[2]
            local pos = 1
            while pos <= #text do
                local sp = text:find(' ', pos, true)
                local part = text:sub(pos, (sp or #text + 1) - 1)
                if part ~= '' then
                    word = word or {len = 0}
                    table.insert(word, {text = part, pen = pen})
                    word.len = word.len + #part
                end
                if sp then
                    if word then table.insert(words, word) word = nil end
                    pos = sp + 1
                else
                    pos = #text + 1
                end
            end
        end
        if word then table.insert(words, word) end
        local x = 0
        for _, w in ipairs(words) do
            if x > 0 and x + 1 + w.len > width then
                table.insert(out, NEWLINE)
                if indent > 0 then table.insert(out, (' '):rep(indent)) end
                x = indent
            elseif x > 0 then
                table.insert(out, ' ')
                x = x + 1
            end
            for _, part in ipairs(w) do
                table.insert(out, {text = part.text:gsub('~', ' '), pen = part.pen})
            end
            x = x + w.len
        end
    end
    return out
end

-- Help of the herd book: one heading and one coloured text per part
HB_HELP_PARTS = {'overview', 'species', 'animals', 'pairs', 'planner', 'colours', 'offspring', 'stars', 'programme', 'pitfalls'}

HerdBookHelpWindow = defclass(HerdBookHelpWindow, widgets.Window)
HerdBookHelpWindow.ATTRS{resizable = true}

function HerdBookHelpWindow:init()
    self:addviews{widgets.Label{view_id = 'text', frame = {t = 0, l = 0, r = 0, b = 0}, auto_height = false, text = ''}}
end

function HerdBookHelpWindow:postUpdateLayout(frame_body)
    if not frame_body or frame_body.width == self.text_w then return end
    self.text_w = frame_body.width
    local t = {}
    for i, part in ipairs(HB_HELP_PARTS) do
        if i > 1 then table.insert(t, NEWLINE) table.insert(t, NEWLINE) end
        table.insert(t, {text = T('hbhelp_h_' .. part), pen = COLOR_YELLOW})
        table.insert(t, NEWLINE)
        append(t, rich_wrap(T('hbhelp_' .. part), frame_body.width - 3))   -- room for the scroll bar
    end
    self.subviews.text:setText(t)
end

HerdBookHelpScreen = defclass(HerdBookHelpScreen, gui.ZScreen)
HerdBookHelpScreen.ATTRS{focus_path = 'bloodlines/hb_help', defocusable = false}

function HerdBookHelpScreen:init()
    self:addviews{HerdBookHelpWindow{frame_title = T('hbhelp_title'), frame = window_frame(86, 50, 20)}} -- EN: "Herd book: help"
end

function open_herdbook_help()
    HerdBookHelpScreen{}:show()
end

-- Small window to pick the star colour (or no star) for one animal
FavouriteWindow = defclass(FavouriteWindow, widgets.Window)
FavouriteWindow.ATTRS{unit_id = DEFAULT_NIL, on_done = DEFAULT_NIL}

function FavouriteWindow:init()
    local current = favourite_of(self.unit_id)
    local views = {}
    local function pick(color)
        set_favourite(self.unit_id, color)
        if self.on_done then self.on_done() end
        if favourite_screen then favourite_screen:dismiss() end
    end
    for i, color in ipairs(FAV_COLORS) do
        local choose = function() pick(color) end
        table.insert(views, widgets.Label{frame = {t = i - 1, l = 0},
            text = {{key = 'CUSTOM_' .. string.char(64 + i), key_sep = ': ', on_activate = choose},
                    {text = FAV_GLYPH .. ' ', pen = color},
                    {text = favourite_name(color), pen = color == current and COLOR_YELLOW or COLOR_WHITE}},
            on_click = choose})
    end
    local remove = function() pick(nil) end
    table.insert(views, widgets.Label{frame = {t = #FAV_COLORS + 1, l = 0},
        text = {{key = 'CUSTOM_X', key_sep = ': ', on_activate = remove},
                {text = T('fav_none'), pen = current and COLOR_WHITE or COLOR_YELLOW}}, -- EN: "No star"
        on_click = remove})
    self:addviews(views)
end

FavouriteScreen = defclass(FavouriteScreen, gui.ZScreen)
FavouriteScreen.ATTRS{focus_path = 'bloodlines/favourite', defocusable = false,   -- see DetailsScreen
    unit_id = DEFAULT_NIL, on_done = DEFAULT_NIL}

function FavouriteScreen:init()
    local width = #T('fav_title') -- EN: "Favourite star"
    for _, color in ipairs(FAV_COLORS) do width = math.max(width, 5 + #favourite_name(color)) end
    width = math.max(width, 3 + #T('fav_none')) -- EN: "No star"
    self:addviews{FavouriteWindow{unit_id = self.unit_id, on_done = self.on_done,
        frame_title = T('fav_title'), frame = {w = width + 6, h = #FAV_COLORS + 6}}} -- EN: "Favourite star"
end

function FavouriteScreen:onDismiss()
    favourite_screen = nil
end

function open_favourite_picker(unit_id, on_done)
    if favourite_screen then favourite_screen:dismiss() end
    favourite_screen = FavouriteScreen{unit_id = unit_id, on_done = on_done}:show()
end

open_settings = nil   -- defined in section 19
open_language_picker = nil   -- defined in section 19

-- A label that takes clicks but is not highlighted as a whole under the
-- mouse (Label highlights all its text once it has on_click). Instead it
-- tells its text which line is under the mouse (self.hover.line), so single
-- lines can light up.
ClickLabel = defclass(ClickLabel, widgets.Label)
ClickLabel.ATTRS{hover = DEFAULT_NIL,
    token_clicks = false}   -- key tokens with on_activate on any line take clicks and light up
HOVER_PEN = {fg = COLOR_BLACK, bg = COLOR_WHITE}
function ClickLabel:shouldHover() return false end

function ClickLabel:init()
    if self.token_clicks and not self.on_click then
        self.on_click = function()
            local tok = self:token_under_mouse()
            if tok then tok.on_activate() end
        end
    end
end

-- The key token under the mouse (positions from the last drawing)
function ClickLabel:token_under_mouse()
    local x, y = self:getMousePos()
    if not x then return nil end
    for _, tok in ipairs((self.text_lines or {})[y + (self.start_line_num or 1)] or {}) do
        if type(tok) == 'table' and tok.on_activate and tok.x1 and tok.x2 and x >= tok.x1 and x < tok.x2 then
            return tok
        end
    end
end

function ClickLabel:onRenderBody(dc)
    if self.token_clicks then
        local lit = self:token_under_mouse()
        for _, line in ipairs(self.text_lines or {}) do
            for _, tok in ipairs(line) do
                if type(tok) == 'table' and tok.on_activate then
                    if not tok.plain_pens then tok.plain_pens = {pen = tok.pen, key_pen = tok.key_pen} end
                    if tok == lit then tok.pen, tok.key_pen = HOVER_PEN, HOVER_PEN
                    else tok.pen, tok.key_pen = tok.plain_pens.pen, tok.plain_pens.key_pen end
                end
            end
        end
    end
    if self.token_at then
        local x = self:getMousePos()
        self.hover_index = x and self.token_at(x) or nil
        for _, line in ipairs(self.text_lines or {}) do
            for _, tok in ipairs(line) do
                if type(tok) == 'table' and tok.click_lit then
                    tok.key_pen = tok.click_lit() and HOVER_PEN or tok.key_pen_plain
                end
            end
        end
    end
    if self.hover then
        local _, y = self:getMousePos()
        self.hover.line = y and (y + (self.start_line_num or 1)) or nil
    end
    ClickLabel.super.onRenderBody(self, dc)
end

-- Label tokens with a key react only to the key, not to a click. This makes
-- a one-line label clickable: a click runs the on_activate of the token under
-- the mouse (key text + separator + text, as Label draws it).
function token_width(tok)
    if type(tok) ~= 'table' then return #tostring(tok) end
    local text = tok.text
    if type(text) == 'function' then text = text() end
    local w = #tostring(text or '')
    if tok.key then
        local ok, shown = pcall(dfhack.screen.getKeyDisplay, df.interface_key[tok.key])
        w = w + #(ok and shown or tok.key) + #(tok.key_sep or '')
    end
    return w
end

function clickable_tokens(label)
    -- the token under the mouse lights up like the buttons elsewhere
    local function token_at(x)
        local pos = 0
        for i, tok in ipairs(label.text or {}) do
            local w = token_width(tok)
            if x >= pos and x < pos + w then return i, tok end
            pos = pos + w
        end
    end
    for i, tok in ipairs(label.text or {}) do
        if type(tok) == 'table' and tok.on_activate then
            local pen, key_pen = tok.pen, tok.key_pen
            local function lit()
                if label.hover_index ~= i then return false end
                local enabled = tok.enabled
                if type(enabled) == 'function' then enabled = enabled() end
                return enabled ~= false
            end
            tok.pen = function()
                if lit() then return HOVER_PEN end
                if type(pen) == 'function' then return pen() end
                return pen
            end
            -- Label does not evaluate a function as key pen: ClickLabel sets
            -- it before each frame from these two fields
            tok.click_lit, tok.key_pen_plain = lit, key_pen or COLOR_LIGHTGREEN
        end
    end
    label:setText(label.text)   -- Label may have copied the tokens
    label.token_at = token_at   -- ClickLabel:onRenderBody sets hover_index with it
    label.on_click = function()
        local x = label:getMousePos()
        if not x then return end
        local pos = 0
        for _, tok in ipairs(label.text or {}) do
            local w = token_width(tok)
            if x >= pos and x < pos + w then
                if type(tok) == 'table' and tok.on_activate then
                    local enabled = tok.enabled
                    if type(enabled) == 'function' then enabled = enabled() end
                    if enabled ~= false then tok.on_activate() end
                end
                return
            end
            pos = pos + w
        end
    end
    return label
end

DetailsWindow = defclass(DetailsWindow, widgets.Window)
DetailsWindow.ATTRS{
    resizable = true,
    unit_id = DEFAULT_NIL,
    passive = false,   -- inside the pair planner: mouse only, no sheet/camera follow
    compact = false,   -- pair planner: narrower, without parent columns and legend
    browse = DEFAULT_NIL,   -- {ids =, label =}: arrows step through these animals
}

function DetailsWindow:init()
    self.history = {}   -- animals shown before, for the Back button
    -- the buttons sit side by side in the bottom line, each as wide as its
    -- text (key + ': ' + label), so translations may use longer words
    local x = 0
    -- the width matters: without it a button reaches to the right edge, and a
    -- click on a greyed-out button further right would land on it
    local function place(text_width)
        local frame = {b = 0, l = x, w = 3 + text_width, h = 1}
        x = x + 3 + text_width + 3
        return frame
    end
    local mother, father = T('details_show_mother'), T('details_show_father') -- EN: "Mother" | "Father"
    local back, settings = T('details_back'), T('details_settings') -- EN: "Back" | "Settings"
    local star = T('details_star') -- EN: "Star"
    local genes = T('details_genes') -- EN: "Genes"
    -- each tab is as wide as its label and 5 more
    local litter_x = 2
    for _, k in ipairs{'details_tab_attributes', 'details_tab_traits', 'details_tab_character'} do litter_x = litter_x + #T(k) + 5 end
    local bars, pairs_ = T('details_genes_bars'), T('details_genes_pairs') -- EN: "bars" | "pairs"
    self:addviews{
        -- the star in front of the name opens the favourite colours
        widgets.Label{view_id = 'name', frame = {t = 0, l = 0, h = 1,
            r = math.max(3 + #T('details_help'), #T('details_show_on_map')) + 2}, text = '', -- EN: "Help" | "Show on map"
            on_click = function()
                local x = self.subviews.name:getMousePos()
                if x and x <= 1 then self:pick_favourite() return end
                -- a double click on the name gives the animal a nickname
                local now = dfhack.getTickCount()
                if x and self.last_name_click and now - self.last_name_click < 500 then
                    self.last_name_click = nil
                    self:edit_nickname()
                else
                    self.last_name_click = now
                end
            end},
        -- help (?), top right
        widgets.HotkeyLabel{frame = {t = 0, r = 0, w = 3 + #T('details_help'), h = 1}, key = 'STRING_A063', -- EN: "Help"
            label = T('details_help'), -- EN: "Help"
            visible = function() return not self.passive end,
            on_activate = open_details_help},
        -- in the pair planner, in its place: show the animal on the map
        widgets.Label{frame = {t = 0, r = 0, w = #T('details_show_on_map'), h = 1}, -- EN: "Show on map"
            text = {{text = T('details_show_on_map'), pen = COLOR_LIGHTCYAN}}, -- EN: "Show on map"
            visible = function() return self.passive end,
            on_click = function() show_on_map(self.unit_id) end},
        -- pages: attributes, traits and character, switched by click, A or Ctrl+T / Ctrl+Y
        widgets.TabBar{frame = {t = 1, l = 0},
            labels = {T('details_tab_attributes'), T('details_tab_traits'), T('details_tab_character')},
            on_select = function(idx) self:set_page(idx) end,
            get_cur_page = function() return self.subviews.pages:getSelected() end},
        -- litter of the shown animal, right of the tabs; click the arrows or
        -- use the cursor keys
        widgets.Label{view_id = 'litter', frame = {t = 2, l = litter_x, r = 0, h = 1}, auto_height = false, text = '',
            on_click = function()
                local x = self.subviews.litter:getMousePos()
                if self.passive or not x or not self.litter_next_x then return end
                if x <= 1 then self:step_litter(-1)
                elseif x >= self.litter_next_x - 1 and x <= self.litter_next_x + 1 then self:step_litter(1) end
            end},
        -- above the buttons: what a better keeper would see (skill mode)
        widgets.Label{view_id = 'know_hint', frame = {b = 1, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
        widgets.Pages{view_id = 'pages', frame = {t = 4, l = 0, r = 0, b = 2}, subviews = {
            ClickLabel{view_id = 'table', frame = {t = 0, l = 0, r = 0, b = 0}, auto_height = false, text = '', token_clicks = true},
            ClickLabel{view_id = 'traits', frame = {t = 0, l = 0, r = 0, b = 0}, auto_height = false, text = '',
                on_click = function() self:click_traits() end},
            widgets.Label{view_id = 'character', frame = {t = 0, l = 0, r = 0, b = 0}, auto_height = false, text = ''},
        }},
        -- in the arena no animal has parents: the gene lab and the race are in their place
        widgets.HotkeyLabel{frame = {b = 0, l = 0, w = 3 + #T('lab_open'), h = 1}, key = 'CUSTOM_L', label = T('lab_open'), -- EN: "Gene lab" | "Gene lab"
            visible = function() return not self.passive and in_arena() end,
            on_activate = function() open_lab(df.unit.find(self.unit_id)) end},
        widgets.HotkeyLabel{frame = {b = 0, l = 5 + #T('lab_open'), w = 3 + #T('race_open'), h = 1}, key = 'CUSTOM_R', label = T('race_open'),
            visible = function() return not self.passive and in_arena() end,
            on_activate = function() open_race(df.unit.find(self.unit_id)) end},
        -- greyed out while the parent is unknown or no longer in the world
        widgets.HotkeyLabel{frame = place(#mother), key = 'CUSTOM_M', label = mother,
            enabled = function() return self:parent_of('mother') ~= nil end,
            visible = function() return not self.passive and not in_arena() end,
            on_activate = function() self:jump_to('mother') end},
        widgets.HotkeyLabel{frame = place(#father), key = 'CUSTOM_F', label = father,
            enabled = function() return self:parent_of('father') ~= nil end,
            visible = function() return not self.passive and not in_arena() end,
            on_activate = function() self:jump_to('father') end},
        widgets.HotkeyLabel{frame = place(#back), key = 'CUSTOM_B', label = back,
            enabled = function() return #self.history > 0 end,
            visible = function() return not self.passive end,
            on_activate = function() self:go_back() end},
        -- switches between gene bars and gene pairs; only when genes are shown
        widgets.CycleHotkeyLabel{frame = place(#genes + 1 + math.max(#bars, #pairs_)), key = 'CUSTOM_G',
            label = genes,
            options = {{label = bars, value = 'bars', pen = COLOR_YELLOW},
                       {label = pairs_, value = 'pairs', pen = COLOR_YELLOW}},
            initial_option = gene_view,
            visible = function() return details_show_genes end,
            on_change = function(view)
                set_gene_view(view)
                self:show_unit(self.unit_id)
            end},
        -- yellow favourite star on/off; Shift+V or a click on the star picks a colour
        widgets.HotkeyLabel{frame = place(#star), key = 'CUSTOM_V', label = star,
            visible = function() return not self.passive end,
            on_activate = function()
                set_favourite(self.unit_id, not favourite_of(self.unit_id) and FAV_COLORS[1] or nil)
                self:show_unit(self.unit_id)
            end},
        widgets.HotkeyLabel{frame = place(#settings), key = 'CUSTOM_S', label = settings,
            visible = function() return not self.passive end,
            on_activate = function()
                if details_screen then details_screen:dismiss() end
                open_settings()
            end},
    }
    self.subviews.pages:setSelected(details_page)
    self:show_unit(self.unit_id)
end

function DetailsWindow:pick_favourite()
    local id = self.unit_id
    open_favourite_picker(id, function() if self.unit_id == id then self:show_unit(id) end end)
end

-- Page 1 attributes, page 2 traits, page 3 character; remembered for the next window
function DetailsWindow:set_page(idx)
    details_page = idx
    self.subviews.pages:setSelected(idx)
    self:updateLayout()
end

function DetailsWindow:onInput(keys)
    -- in the pair planner two windows are open: keys belong to the planner
    if self.passive and not (keys._MOUSE_L or keys._MOUSE_R or keys._MOUSE_L_DOWN
        or keys._MOUSE_R_DOWN or keys.CONTEXT_SCROLL_UP or keys.CONTEXT_SCROLL_DOWN) then
        return false
    end
    if keys.CUSTOM_A then
        self:set_page(self.subviews.pages:getSelected() % 3 + 1)
        return true
    end
    if keys.CUSTOM_SHIFT_V then
        self:pick_favourite()
        return true
    end
    if keys.CUSTOM_P then
        open_pair_planner(self.unit_id)
        return true
    end
    if keys.CUSTOM_C then
        local u = df.unit.find(self.unit_id)
        if u then open_colour_catalogue(u) end
        return true
    end
    if keys.CUSTOM_T then
        open_pedigree(self.unit_id)
        return true
    end
    if keys.CUSTOM_O then
        local u = df.unit.find(self.unit_id)
        if u then open_offspring(u) end
        return true
    end
    if keys.CUSTOM_N then
        local id = self.unit_id
        edit_note(id, function() if self.unit_id == id then self:show_unit(id) end end)
        return true
    end
    if keys.KEYBOARD_CURSOR_LEFT or keys.KEYBOARD_CURSOR_RIGHT then
        self:step_litter(keys.KEYBOARD_CURSOR_LEFT and -1 or 1)
        return true
    end
    return DetailsWindow.super.onInput(self, keys)
end

-- Shift+B / Shift+G: mark the shown animal for butchering or gelding
-- (again: take the mark back)
function DetailsWindow:mark_animal(what)
    local u = df.unit.find(self.unit_id)
    if not u then return end
    if what == 'butcher' then
        u.flags2.slaughter = not u.flags2.slaughter
    elseif dfhack.units.isMale(u) and not dfhack.units.isGelded(u) then
        pcall(function() u.flags3.marked_for_gelding = not u.flags3.marked_for_gelding end)
    end
    self:show_unit(self.unit_id)
    if refresh_herdbook then refresh_herdbook() end
end

function DetailsWindow:show_know_hint()
    local hint = self.subviews.know_hint
    if not hint then return end
    local level = details_mode() == 'skill' and knowledge_level() or 2
    local key = level <= 0 and 'details_more_proficient' or level == 1 and 'details_more_expert' or nil
    hint:setText(key and {{text = T(key), pen = COLOR_YELLOW}} or '')
end

-- Name line: name, sex, ! and the reason. The short reason when the full one
-- does not fit (pair planner); if even that does not fit, the name is
-- shortened, never the warning.
function DetailsWindow:fit_heading()
    local h = self.heading
    if not h then return end
    local width = self.frame_body and self.frame_body.width or DETAILS_WIDTH
    self.heading_width = width
    local heading = {}
    for i, tok in ipairs(h.tokens) do heading[i] = {text = tok.text, pen = tok.pen} end
    if h.warning then
        table.insert(heading, {text = ' !', pen = function()
            return (dfhack.getTickCount() // 500) % 2 == 0 and COLOR_LIGHTRED or COLOR_DARKGREY
        end})
        local used = 0
        for _, tok in ipairs(heading) do used = used + #tok.text end
        local room = width - (math.max(3 + #T('details_help'), #T('details_show_on_map')) + 2) -- EN: "Help" | "Show on map"
        local reason = T(h.warning)
        if used + 1 + #reason > room and ENGLISH['hb_' .. h.warning] then reason = T('hb_' .. h.warning) end
        local over = used + 1 + #reason - room
        local name = heading[2].text
        if over > 0 and #name - over - 2 >= 8 then
            heading[2].text = name:sub(1, #name - over - 2) .. '..'
        end
        table.insert(heading, {text = ' ' .. reason, pen = COLOR_RED})
    end
    self.subviews.name:setText(heading)
end

-- the name line again once the real width is known or changed
function DetailsWindow:postUpdateLayout()
    if self.heading and self.frame_body and self.frame_body.width ~= self.heading_width then
        self:fit_heading()
    end
end

function DetailsWindow:show_unit(id)
    local u = df.unit.find(id)
    if not u then return end
    self.unit_id = id
    self:show_know_hint()
    -- name, then the sex symbol like the game shows it
    local star = favourite_of(id)
    local heading = {{text = FAV_GLYPH, pen = star or COLOR_DARKGREY},
        {text = ' ' .. dfhack.units.getReadableName(u), pen = COLOR_WHITE}}
    if dfhack.units.isMale(u) then
        table.insert(heading, {text = ' ' .. GLYPH.male, pen = COLOR_LIGHTCYAN})
    elseif dfhack.units.isFemale(u) then
        table.insert(heading, {text = ' ' .. GLYPH.female, pen = COLOR_LIGHTMAGENTA})
    end
    local ok_gelded, gelded = pcall(dfhack.units.isGelded, u)
    if ok_gelded and gelded then
        table.insert(heading, {text = T('unit_gelded'), pen = COLOR_GREY}) -- EN: "(gelded)"
    end
    -- breeding warning: a blinking ! and the reason (fitted to the width
    -- in fit_heading, also again once the window knows its size)
    local ok_warn, warning = pcall(breeding_warning, u)
    self.heading = {tokens = heading, warning = ok_warn and warning or nil}
    self:fit_heading()
    genes_created = false
    local width_before = DETAILS_WIDTH
    if self.compact then DETAILS_WIDTH, details_compact = COMPACT_WIDTH, true end
    local ok, text = pcall(details_text, u, self)
    self.subviews.table:setText(ok and text or {{text = T('error_prefix', tostring(text)), pen = COLOR_LIGHTRED}}) -- EN: "Error: %s"
    pcall(self.update_litter, self)
    local ok_traits, traits, actions, hover = pcall(traits_text, u)
    self.traits_actions = ok_traits and actions or {}
    self.subviews.traits.hover = ok_traits and hover or nil
    self.subviews.traits:setText(ok_traits and traits or {{text = T('error_prefix', tostring(traits)), pen = COLOR_LIGHTRED}}) -- EN: "Error: %s"
    local ok_char, char, char_created = pcall(character_text, u)
    if ok_char and char_created then genes_created = true end
    self.subviews.character:setText(ok_char and char or {{text = T('error_prefix', tostring(char)), pen = COLOR_LIGHTRED}}) -- EN: "Error: %s"
    DETAILS_WIDTH, details_compact = width_before, false
    if genes_created then persist() end
end

-- Nickname typed by the player (empty removes it); the game shows it in
-- quotes before the name, like the mod's own "G1 B3"
function DetailsWindow:edit_nickname()
    local id = self.unit_id
    local u = id and df.unit.find(id)
    if not u then return end
    -- Ctrl+R: a free name from the lists (again: another one), Ctrl+G: the
    -- generation code; both only fill the field, Enter confirms
    local last
    local extras = {
        {key = 'CUSTOM_CTRL_R', label = T('nick_random'), fill = function() -- EN: "Name from the list"
            local unit = df.unit.find(id)
            local ok, name = pcall(pick_list_name, unit, last)
            if ok and name then last = name return name end
        end},
    }
    local c = state.children[key(id)]
    if c and c.wurf and c.nr then
        table.insert(extras, {key = 'CUSTOM_CTRL_G', label = T('nick_generation'), -- EN: "Generation code"
            fill = function() return nickname(c.gen or generation_of(id), c.wurf, c.nr) end})
    end
    input_prompt(T('nick_title'), -- EN: "Nickname"
        {{text = T('nick_prompt'), pen = COLOR_GREY}}, nil, u.name.nickname, -- EN: "New nickname (empty = none):"
        function(text)
            local unit = df.unit.find(id)
            if not unit then return end
            -- typed text is CP437 already, like the game's own names
            text = (text or ''):match('^%s*(.-)%s*$')
            dfhack.units.setNickname(unit, text)
            -- a name from the lists is remembered like one the mod gave
            local rec = state.children[key(id)]
            if rec and text == last then
                rec.nick, rec.race = text, unit.race
                big_changed('children', key(id))
            end
            if self.unit_id == id then self:show_unit(id) end
        end, nil, 44, extras)
end

-- A click on a key hint of the traits page does what the key does
function DetailsWindow:click_traits()
    local label = self.subviews.traits
    local _, y = label:getMousePos()
    local action = y and self.traits_actions and self.traits_actions[y + (label.start_line_num or 1)]
    local u = action and self.unit_id and df.unit.find(self.unit_id)
    if not u or self.passive then return end
    if action == 'catalog' then open_colour_catalogue(u)
    elseif action == 'pair' then open_pair_planner(u.id)
    elseif action == 'tree' then open_pedigree(u.id)
    elseif action == 'offspring' then open_offspring(u)
    elseif action == 'note' then
        local id = u.id
        edit_note(id, function() if self.unit_id == id then self:show_unit(id) end end)
    end
end

-- No animal to show (pair planner without a partner): a message instead
function DetailsWindow:show_none(title, lines)
    self.unit_id = nil
    self.subviews.name:setText({{text = title, pen = COLOR_YELLOW}})
    self.subviews.litter:setText('')
    local text = {}
    for _, line in ipairs(lines) do
        append(text, wrapped(line, COMPACT_WIDTH, COLOR_GREY))
        table.insert(text, NEWLINE)
        table.insert(text, NEWLINE)
    end
    self.subviews.table:setText(text)
    self.subviews.traits:setText(text)
    self.subviews.character:setText(text)
end

-- Id of the shown animal's mother or father, if known and still in the world
function DetailsWindow:parent_of(which)
    local c = state.children[key(self.unit_id)]
    local parent_id = c and c[which]
    if parent_id and parent_id ~= -1 and df.unit.find(parent_id) then return parent_id end
end

-- Shows another animal: the game's unit sheet and the map follow if wanted
function DetailsWindow:switch_to(id, remember)
    if remember then table.insert(self.history, self.unit_id) end
    self:show_unit(id)
    if self.passive then return end
    if view_sheets.open and setting('sheet_follow', DEFAULTS.sheet_follow) then
        view_sheets.active_id = id
    end
    local u = df.unit.find(id)
    if u and u.pos.x >= 0 and setting('camera_follow', DEFAULTS.camera_follow) then
        -- moves only the camera; revealInDwarfmodeMap may close the open sheet
        local d = dfhack.gui.getDwarfmodeViewDims()
        local w, h = d.map_x2 - d.map_x1 + 1, d.map_y2 - d.map_y1 + 1
        local mx, my = dfhack.maps.getTileSize()
        df.global.window_x = math.max(0, math.min(u.pos.x - w // 2, mx - w))
        df.global.window_y = math.max(0, math.min(u.pos.y - h // 2, my - h))
        df.global.window_z = u.pos.z
    end
end

function DetailsWindow:jump_to(which)
    local parent_id = self:parent_of(which)
    if parent_id then self:switch_to(parent_id, true) end
end

-- Closes the mod's windows and shows the animal on the map, marked by the
-- game (from the pair planner, whose windows do not follow the map)
function show_on_map(id)
    local u = id and df.unit.find(id)
    if not u or u.pos.x < 0 then return end
    for _, screen in ipairs{pair_screen, pedigree_screen, herdbook_screen, details_screen} do
        if screen then pcall(function() screen:dismiss() end) end
    end
    pcall(dfhack.gui.revealInDwarfmodeMap, xyz2pos(u.pos.x, u.pos.y, u.pos.z), true, true)
end

-- Back to the animal shown before the last step (mother, father, litter)
function DetailsWindow:go_back()
    while #self.history > 0 do
        local id = table.remove(self.history)
        if df.unit.find(id) then
            self:switch_to(id, false)
            return
        end
    end
end

-- All recorded young of the shown animal's litter, ordered by their number:
-- list of {id, nr, here}; here = still alive in the fortress. Also the record.
function DetailsWindow:litter()
    -- opened from the herd book's animals tab: its list, while the animal is in it
    if self.browse then
        local list, inside = {}, false
        for _, id in ipairs(self.browse.ids) do
            local u = df.unit.find(id)
            table.insert(list, {id = id, here = u and dfhack.units.isActive(u) and not dfhack.units.isDead(u) or false})
            if id == self.unit_id then inside = true end
        end
        if inside then return list, nil, true end
    end
    local c = state.children[key(self.unit_id)]
    if not c or not c.wurf or not c.mother or c.mother == -1 then return nil end
    local list = {}
    for k, other in pairs(state.children) do
        if other.mother == c.mother and other.wurf == c.wurf then
            local u = df.unit.find(tonumber(k))
            table.insert(list, {id = tonumber(k), nr = other.nr or 0,
                here = u and dfhack.units.isActive(u) and not dfhack.units.isDead(u) or false})
        end
    end
    table.sort(list, function(a, b) return a.nr < b.nr or (a.nr == b.nr and a.id < b.id) end)
    return list, c
end

-- Next (step 1) or previous (step -1) sibling that is still there
function DetailsWindow:step_litter(step)
    if self.passive then return end
    local list = self:litter()
    if not list or #list < 2 then return end
    local at
    for i, entry in ipairs(list) do if entry.id == self.unit_id then at = i end end
    if not at then return end
    for n = 1, #list - 1 do
        local entry = list[(at - 1 + step * n) % #list + 1]
        if entry.here then
            self:switch_to(entry.id, true)
            return
        end
    end
end

-- The litter line right of the tabs: ◄ Litter B · 3/4 ►, missing young counted
function DetailsWindow:update_litter()
    local label = self.subviews.litter
    local list, c, browsing = self:litter()
    if not list then label:setText('') return end
    local at, gone = 0, 0
    for i, entry in ipairs(list) do
        if entry.id == self.unit_id then at = i end
        if not entry.here then gone = gone + 1 end
    end
    local u = df.unit.find(self.unit_id)
    -- egg layers: only the female caste has LAYS_EGGS, so look at all castes
    local eggs = false
    if u then
        for _, caste in ipairs(df.creature_raw.find(u.race).caste) do
            if caste.flags.LAYS_EGGS then eggs = true end
        end
    end
    local others = 0
    for _, entry in ipairs(list) do
        if entry.here and entry.id ~= self.unit_id then others = others + 1 end
    end
    local can_step = others > 0
    local arrow_pen = can_step and COLOR_LIGHTGREEN or COLOR_DARKGREY
    local middle = browsing and (' ' .. T('browse_nav', at, #list, self.browse.label) .. ' ') -- EN: "%d/%d %s"
        or ' ' .. T(eggs and 'clutch_nav' or 'litter_nav', c.wurf, GLYPH.dot, at, #list) .. ' '
    self.litter_next_x = 1 + #middle   -- column of the right arrow, for clicks
    local text = {
        {text = '\17', pen = arrow_pen},
        {text = middle, pen = COLOR_WHITE},
        {text = '\16', pen = arrow_pen},
    }
    -- in the pair planner the lists choose the animals: no arrows there (a
    -- litter step could put a female into the male's window)
    if self.passive then text = {{text = middle, pen = COLOR_WHITE}} end
    if gone > 0 then table.insert(text, {text = ' ' .. T('litter_gone', gone), pen = COLOR_GREY}) end -- EN: "(%d gone)"
    if not self.compact then table.insert(text, {text = '  ' .. T('litter_keys'), pen = COLOR_DARKGREY}) end -- EN: "Left/Right"
    label:setText(text)
end

-- defocusable = false: the window keeps the keyboard focus when the player
-- clicks outside it (the click still reaches the game). Otherwise the mouse
-- click on the overlay button that opens it can take the focus away, and Esc
-- would go to the game instead of closing the window.
DetailsScreen = defclass(DetailsScreen, gui.ZScreen)
DetailsScreen.ATTRS{focus_path = 'bloodlines/details', defocusable = false, unit_id = DEFAULT_NIL, browse = DEFAULT_NIL}

function DetailsScreen:init()
    self:addviews{DetailsWindow{unit_id = self.unit_id, browse = self.browse, frame_title = T('details_title'), -- EN: "Breeding details"
        frame = window_frame(82, 51, 46)}}
end

function DetailsScreen:onDismiss()
    details_screen = nil
end

-- Global, so that a later console command can close the open window
-- browse: {ids =, label =}: the arrows step through these animals (from the
-- herd book's animals tab) instead of the litter
function open_details(u, browse)
    if details_screen then details_screen:dismiss() end
    details_screen = DetailsScreen{unit_id = u.id, browse = browse}:show()
end

-- Button next to the portrait (only shown while the window is allowed)
DetailsButtonOverlay = defclass(DetailsButtonOverlay, overlay.OverlayWidget)
DetailsButtonOverlay.ATTRS{
    desc = T('overlay_details_button_desc'), -- EN: "Bloodlines: button on the unit sheet that ope..."
    default_pos = {x = -40, y = 10},
    default_enabled = true,
    version = 1,
    viewscreens = {'dwarfmode/ViewSheets/UNIT'},
    frame = {w = 46, h = 2},
    overlay_onupdate_max_freq_seconds = 0,
}

function DetailsButtonOverlay:init()
    self:addviews{
        widgets.Label{view_id = 'button', frame = {t = 0, l = 0},
            text = {{text = 'Ctrl+Shift+Z', pen = COLOR_LIGHTGREEN},
                {text = function() return T('button_details') end}, -- EN: ": Breeding details"
                {text = function() return knowledge_level() == 0 and T('button_basic') or '' end, pen = COLOR_GREY}}, -- EN: "(levels only)"
            on_click = function()
                local u = df.unit.find(view_sheets.active_id)
                if u then open_details(u) end
            end},
        -- the herd book at this animal's species, the animal selected
        widgets.Label{view_id = 'book', frame = {t = 1, l = 0},
            text = {{text = 'Ctrl+Shift+H', pen = COLOR_LIGHTGREEN},
                {text = function() return T('button_herdbook') end}}, -- EN: ": Herd book (this species)"
            on_click = function()
                local u = df.unit.find(view_sheets.active_id)
                if u then open_herdbook_at(u.race, u.id) end
            end},
    }
end

function DetailsButtonOverlay:onRenderBody(dc)
    local u = df.unit.find(view_sheets.active_id)
    self.subviews.button.visible = (details_mode() ~= 'off' and u and is_tracked(u)) and true or false
    self.subviews.book.visible = (u and state.enabled and is_tracked(u)) and true or false
    DetailsButtonOverlay.super.onRenderBody(self, dc)
end

-- right of the portrait, below the name
function DetailsButtonOverlay:overlay_onupdate()
    anchor_to_tabs(self, -5, 11)
end

-------------------------------------------------------------------------------
-- Nest box sheet: how long the clutch has been brooded and, with a skilled
-- keeper, how long it still takes. The egg's incubation counter only runs
-- while the mother sits on the clutch.

do
local INCUBATION_TICKS = 100800  -- brooded ticks until eggs hatch (measured, all species so far)
local TICKS_PER_DAY   = 1200
local DAYS_PER_MONTH  = 28

-- Row of the first line on the right part of the screen that contains text
local function find_text_row(text)
    local sw, sh = dfhack.screen.getWindowSize()
    for y = 2, sh - 2 do
        local line = {}
        for x = math.max(0, sw - 100), sw - 1 do
            local tile = dfhack.screen.readTile(x, y)
            line[#line + 1] = tile and tile.ch > 0 and tile.ch < 128 and string.char(tile.ch) or ' '
        end
        local s = table.concat(line):find(text, 1, true)
        if s then return y, math.max(0, sw - 100) + s - 1 end
    end
end

-- The clutch on a nest box: the egg item that was brooded longest
local function nest_box_clutch(b)
    local best
    for _, egg in ipairs(df.global.world.items.other[df.items_other_id.EGG]) do
        local x, y, z = dfhack.items.getPosition(egg)
        if x == b.x1 and y == b.y1 and z == b.z then
            if not best or egg.incubation_counter > best.incubation_counter then best = egg end
        end
    end
    return best
end

-- Text tokens for the nest box overlay, or nil
local nest_box_lines
-- under the clutch: a fort without a skilled keeper cannot tell fertile eggs,
-- so the mod does not forbid them; the player can
local function nest_box_text(b)
    local lines = nest_box_lines(b)
    local egg = lines and nest_box_clutch(b)
    if egg and not egg.flags.forbid and setting('protect_eggs', DEFAULTS.protect_eggs) and not eggs_protected() then
        table.insert(lines, {text = T('nest_cannot_tell'), pen = COLOR_YELLOW}) -- EN: "Your dwarves can't tell whether these eggs ar..."
    end
    -- claimed by an animal on another pasture: it cannot come here
    local u, zone = nest_claim_away(b)
    if u then
        lines = lines or {}
        local since = (state.nest_away or {})[key(b.id)]
        if egg and since then
            -- her eggs get cold: the hours left until the clutch is given up
            local hours = math.max(1, math.ceil((EGGS_COLD_TICKS - (now() - since)) / (TICKS_PER_DAY / 24)))
            table.insert(lines, {text = T('nest_mother_moved', short_animal_name(u), pasture_name(zone), hours), -- EN: "The mother, %s, was moved to %s. Bring her ba..."
                pen = COLOR_LIGHTRED})
        else
            table.insert(lines, {text = T('nest_claim_away', short_animal_name(u), pasture_name(zone)), pen = COLOR_YELLOW}) -- EN: "Claimed by %s on %s: she cannot reach this ne..."
        end
    end
    return lines
end

nest_box_lines = function(b)
    local egg = nest_box_clutch(b)
    if not egg then return nil end
    local knowledge = math.max(0, knowledge_level())
    local n = egg.stack_size
    if not egg.egg_flags.fertile then
        if knowledge < 1 then return {{text = T('nest_eggs', n)}} end -- EN: "Eggs: %d."
        local lines = {{text = T('nest_infertile', n), pen = COLOR_LIGHTRED}} -- EN: "Eggs infertile. Eggs: %d."
        local mother = b.claimed_by ~= -1 and b.claimed_by == egg.hatchling_mother_id and df.unit.find(b.claimed_by)
        if mother and mother.pos.x == b.x1 and mother.pos.y == b.y1 and mother.pos.z == b.z then
            -- she sits on them anyway, until they are taken away
            table.insert(lines, {text = T('nest_brooding_idle'), pen = COLOR_YELLOW}) -- EN: "She broods them, but they never hatch. Let yo..."
            if metabolism_on() and df.creature_raw.find(mother.race).caste[mother.caste].flags.GRAZER then
                local genes = trait_genes(mother, mother.id, 'meta')
                local met = genes and metabolism_of(genes)
                if met and mother.flags1.chained then
                    table.insert(lines, {text = T('nest_chained_fed'), pen = COLOR_LIGHTCYAN}) -- EN: "Chained: an animal caretaker feeds her when s..."
                elseif met then
                    local lasts = math.floor(mother.counters2.stored_fat / math.max(1, brood_drain(met)))
                    table.insert(lines, {text = knowledge >= 2 and T('nest_fat_lasts', day_count(lasts)) -- EN: "She lives off her fat; it lasts about %s."
                        or T('nest_fat'), pen = COLOR_LIGHTCYAN}) -- EN: "She lives off her fat."
                end
            end
        end
        return lines
    end
    local counter = egg.incubation_counter
    if counter <= 0 then return {{text = T('nest_eggs', n)}} end -- EN: "Eggs: %d."
    local days = counter // TICKS_PER_DAY
    local claimant = b.claimed_by ~= -1 and df.unit.find(b.claimed_by)
    if b.claimed_by ~= egg.hatchling_mother_id or not claimant or dfhack.units.isDead(claimant)
        or not dfhack.units.isActive(claimant) then
        return {{text = T('nest_abandoned', day_count(days), n), pen = COLOR_YELLOW}} -- EN: "Clutch abandoned (%s brooded). Eggs: %d."
    end
    local left = math.max(0, INCUBATION_TICKS - counter)
    local left_days = (left + TICKS_PER_DAY - 1) // TICKS_PER_DAY
    local lines
    if knowledge >= 2 then
        lines = {{text = T('nest_left_exact', day_count(days, true), day_count(left_days), n), pen = COLOR_LIGHTCYAN}} -- EN: "Brooding for %s, %s left. Eggs: %d."
    elseif knowledge == 1 then
        local months = math.floor(left_days / DAYS_PER_MONTH + 0.5)
        local k = months >= 2 and 'nest_left_months' or months == 1 and 'nest_left_month' or 'nest_left_soon'
        lines = {{text = T(k, day_count(days, true), months, n), pen = COLOR_LIGHTCYAN}}
    else
        lines = {{text = T('nest_brooding', day_count(days, true), n), pen = COLOR_LIGHTCYAN}} -- EN: "Brooding for %s. Eggs: %d."
    end
    -- the mother lives off her fat (as on the Traits page, same knowledge steps)
    local mother = df.unit.find(b.claimed_by)
    if mother and left > 0 and metabolism_on()
        and df.creature_raw.find(mother.race).caste[mother.caste].flags.GRAZER then   -- only grazers (see metabolism_day)
        local genes = trait_genes(mother, mother.id, 'meta')
        local met = genes and metabolism_of(genes)
        if met and mother.flags1.chained then
            table.insert(lines, {text = T('nest_chained_fed'), pen = COLOR_LIGHTCYAN}) -- EN: "Chained: an animal caretaker feeds her when s..."
        elseif met then
            local fat = mother.counters2.stored_fat
            local lasts = math.floor(fat / math.max(1, brood_drain(met)))
            if knowledge >= 2 then
                table.insert(lines, {text = T('nest_fat_lasts', day_count(lasts)), pen = COLOR_LIGHTCYAN}) -- EN: "She lives off her fat; it lasts about %s."
            elseif knowledge == 1 then
                table.insert(lines, {text = T('nest_fat'), pen = COLOR_LIGHTCYAN}) -- EN: "She lives off her fat."
            end
            local warn_key, warn_pen = brood_warning(mother, met, left_days, knowledge)
            if warn_key then table.insert(lines, {text = T(warn_key), pen = warn_pen}) end
        end
    end
    return lines
end

NestBoxOverlay = defclass(NestBoxOverlay, overlay.OverlayWidget)
NestBoxOverlay.ATTRS{
    desc = T('overlay_nest_box_desc'), -- EN: "Bloodlines: shows how long a clutch has been..."
    default_pos = {x = -50, y = 12},
    default_enabled = true,
    version = 1,
    viewscreens = {'dwarfmode/ViewSheets/BUILDING/NestBox'},
    frame = {w = 50, h = 2},
    overlay_onupdate_max_freq_seconds = 0,
}

function NestBoxOverlay:init()
    self:addviews{widgets.Label{view_id = 'lines', frame = {t = 0, l = 0, r = 0}, text = ''}}
end

-- An overlay made by an older version keeps its one-colour label (init does
-- not run again when the mod is reloaded): hide it, add the new one
function NestBoxOverlay:lines_view()
    if not self.subviews.lines then
        if self.subviews.info then self.subviews.info.visible = false end
        self:addviews{widgets.Label{view_id = 'lines', frame = {t = 0, l = 0, r = 0}, text = ''}}
    end
    return self.subviews.lines
end

-- several lines, each in its colour and wrapped to the width; the overlay
-- grows to fit them
function NestBoxOverlay:onRenderBody(dc)
    local b = dfhack.gui.getSelectedBuilding(true)
    local ok, lines = pcall(function()
        return b and b:getType() == df.building_type.NestBox and state.enabled and nest_box_text(b) or nil
    end)
    lines = ok and lines or {}
    local parts = {}
    for _, line in ipairs(lines) do table.insert(parts, line.text) end
    local key_ = table.concat(parts, '|')
    local view = self:lines_view()
    if key_ ~= self.lines_key then
        self.lines_key = key_
        local tokens, rows = {}, 0
        for i, line in ipairs(lines) do
            if i > 1 then table.insert(tokens, NEWLINE) end
            local w = wrapped(line.text, self.frame.w, line.pen)
            append(tokens, w)
            for _, tk in ipairs(w) do if tk == NEWLINE then rows = rows + 1 end end
            rows = rows + 1
        end
        view:setText(tokens)
        self.frame.h = math.max(2, rows)
        self:updateLayout(gui.ViewRect{rect = gui.get_interface_rect()})
    end
    NestBoxOverlay.super.onRenderBody(self, dc)
end

-- below "Nest box claimed by" and the claimant's name, after a blank line;
-- where that text would be when nobody claimed the box
function NestBoxOverlay:overlay_onupdate()
    if overlay_moved_by_user(self) then return end
    local y, x = find_text_row('claimed by')
    if y then y, x = y + 3, math.max(0, x - 9) else   -- 9 = #"Nest box "
        y, x = find_text_row('Nest Box')
        if y then y, x = y + 8, math.max(0, x - 6) end
    end
    if not y then return end
    if self.frame.t == y and self.frame.l == x then return end
    self.frame.t, self.frame.l, self.frame.r, self.frame.b = y, x, nil, nil
    self:updateLayout(gui.ViewRect{rect = gui.get_interface_rect()})
end
end -- nest box overlay

-- Button with a book next to the DFHack logo: opens the herd book. The
-- picture is the game's own book sprite (vanilla item graphics), read from
-- the game folder at runtime and cut into 8x12 tiles like DFHack's logo;
-- without it (or in text mode) a small box with "HB".
BOOK_PNG = '/data/vanilla/vanilla_items_graphics/graphics/images/item_scribe.png'
BOOK_TILE_ROW, BOOK_COLUMNS = 13, 16   -- book (0,5) of the 32x32 page = 8x12 tiles from row 13
function book_tiles()
    if book_tiles_loaded == nil then
        local ok, tiles = pcall(dfhack.textures.loadTileset, dfhack.getDFPath() .. BOOK_PNG, 8, 12, true)
        book_tiles_loaded = ok and tiles and #tiles >= (BOOK_TILE_ROW + 3) * BOOK_COLUMNS and tiles or false
    end
    return book_tiles_loaded or nil
end

HerdBookButton = defclass(HerdBookButton, overlay.OverlayWidget)
HerdBookButton.ATTRS{
    desc = T('overlay_herdbook_desc'), -- EN: "Bloodlines: book button next to the DFHack lo..."
    default_pos = {x = 10, y = 1},
    default_enabled = true,
    version = 1,
    viewscreens = {'dwarfmode'},
    frame = {w = 4, h = 3},
}

function HerdBookButton:init()
    local tiles = book_tiles()
    self:addviews{widgets.Label{
        text = widgets.makeButtonLabelText{
            chars = {{218, 196, 196, 191}, {179, 'H', 'B', 179}, {192, 196, 196, 217}},
            pens = COLOR_YELLOW,
            tileset = tiles,
            tileset_offset = BOOK_TILE_ROW * BOOK_COLUMNS + 1,          -- brown book
            tileset_stride = BOOK_COLUMNS,
            tileset_hover = tiles,
            tileset_hover_offset = BOOK_TILE_ROW * BOOK_COLUMNS + 4 + 1, -- grey book when the mouse is over it
            tileset_hover_stride = BOOK_COLUMNS,
        },
        on_click = function() if state.enabled then open_herdbook() end end,
    }}
end

-- yellow frame like DF's own buttons, behind the book: eight small 8x12
-- tiles made here (a 1-pixel line in the yellow of DF's button frames)
FRAME_YELLOW = 0xFF02BAF8   -- bytes R G B A in memory order (R = F8, G = BA, B = 02)
function frame_tiles()
    if frame_tiles_made ~= nil then return frame_tiles_made or nil end
    local function make(top, bottom, left, right)
        local pixels = {}
        for y = 0, 11 do
            for x = 0, 7 do
                local on = (top and y == 0) or (bottom and y == 11) or (left and x == 0) or (right and x == 7)
                pixels[#pixels + 1] = on and FRAME_YELLOW or 0
            end
        end
        local ok, handle = pcall(dfhack.textures.createTile, pixels, 8, 12, true)
        return ok and handle or nil
    end
    local t = {tl = make(true, false, true, false), t = make(true, false, false, false),
        tr = make(true, false, false, true), l = make(false, false, true, false), r = make(false, false, false, true),
        bl = make(false, true, true, false), b = make(false, true, false, false), br = make(false, true, false, true)}
    frame_tiles_made = t.tl and t or false
    return frame_tiles_made or nil
end

function HerdBookButton:render(dc)
    HerdBookButton.super.render(self, dc)   -- the book first, the frame behind it afterwards
    local body = self.frame_body
    if not body or not dfhack.screen.inGraphicsMode() or not book_tiles() then return end
    local t = frame_tiles()
    if not t then return end
    pcall(draw_button_frame, t, body)
end

-- This runs every frame of fortress mode, so it makes no tables: the ten
-- frame cells are listed once and written straight to the screen's lower
-- layer.
function draw_button_frame(t, body)
    local cells = t.cells
    if not cells then
        -- {handle, column, row}, clockwise from the top left. Made here and
        -- not in frame_tiles(): the tiles are kept for the whole session,
        -- also across a reload of the script by a newer version.
        cells = {{t.tl, 0, 0}, {t.t, 1, 0}, {t.t, 2, 0}, {t.tr, 3, 0}, {t.r, 3, 1},
            {t.br, 3, 2}, {t.b, 2, 2}, {t.b, 1, 2}, {t.bl, 0, 2}, {t.l, 0, 1}}
        t.cells = cells
    end
    local gps = df.global.gps
    local lower, dimx, dimy = gps.screentexpos_lower, gps.dimx, gps.dimy
    local texpos_of = dfhack.textures.getTexposByHandle
    for _, cell in ipairs(cells) do
        local x, y = body.x1 + cell[2], body.y1 + cell[3]
        if x >= 0 and x < dimx and y >= 0 and y < dimy and x <= body.x2 and y <= body.y2 then
            local texpos = texpos_of(cell[1])
            if texpos > 0 then lower[x * dimy + y] = texpos end
        end
    end
end

-- In the game's zone sheet of a pasture: opens the herd book's Programme tab
-- at this pasture
PastureProgrammeOverlay = defclass(PastureProgrammeOverlay, overlay.OverlayWidget)
PastureProgrammeOverlay.ATTRS{
    desc = T('overlay_pasture_desc'), -- EN: "Bloodlines: link in the pasture sheet to the..."
    default_pos = {x = 7, y = 17},
    default_enabled = true,
    version = 1,
    viewscreens = {'dwarfmode/Zone/Some/Pen'},
    frame = {w = 34, h = 1},
}

function PastureProgrammeOverlay:init()
    self:addviews{widgets.Label{frame = {t = 0, l = 0},
        text = {{text = function() return T('button_pasture_programme') end, pen = COLOR_LIGHTGREEN}}, -- EN: "Herd book: breeding programme"
        on_click = function()
            local zone = selected_pasture()
            if state.enabled and zone then open_herdbook_programme(zone) end
        end}}
end

OVERLAY_WIDGETS = {
    parents = ParentsOverlay,
    pasture_button = PastureProgrammeOverlay,
    hidden_colors = HiddenColorsOverlay,
    nest_box = NestBoxOverlay,
    details_button = DetailsButtonOverlay,
    herdbook_button = HerdBookButton,
}
