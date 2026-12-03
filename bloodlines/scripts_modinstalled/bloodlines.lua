-- bloodlines.lua - Bloodlines: Animal Breeding & Genetics (DFHack)
-- Records the father of every pregnancy and passes attributes on through gene pairs.
--@module = true
--@enable = true
--[====[
bloodlines
==========
Bloodlines - Animal Breeding & Genetics (version 1.1.0)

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
  bloodlines nicknames on|off|apply|remove
                        nicknames like "G3 B4" (generation 3, litter B, 4th young);
                        apply = name young born earlier, remove = remove the
                        nicknames the mod gave (default: off; DFHack's autobutcher
                        never butchers named animals)
  bloodlines details off|skill|always
                        breeding details window; skill (default): exact values with a
                        Proficient animal trainer or caretaker, genes from Expert on
  bloodlines mental on|off
                        mental attributes in the breeding details window (default: off)
  bloodlines relations on|off
                        show parents and young on the game's Relations tab (default: on)
  bloodlines language [code]
                        language of the mod's texts (default: en); without a code,
                        lists the available translations
  enable bloodlines / disable bloodlines
                        switch the mod on or off for the current fortress
]====]

--[[
Developer notes
---------------
This file is the whole mod. ARCHITECTURE.md in the repository explains the
design, the saved data format and how the pieces fit together.

Sections, in order:
   1. Tunable constants
   2. Text and translations           (all visible text: internal/bloodlines/strings_*.lua)
   3. Saved state                     (load, save, migrate old data)
   4. Fortress settings
   5. Attributes and species ranges
   6. Blend inheritance
   7. Mendel inheritance              (genes, crossing, defect and prime genes)
   8. Father detection
   9. Hidden colour carriers
  10. Historical figures              (family links in the game's Relations tab)
  11. Pedigree                        (generations, litters, nicknames, inbreeding)
  12. Offspring and birth announcements
  13. Eggs and hatchlings
  14. Main loop, keybindings, map load
  15. Console output                  (bloodlines info / list)
  16. UI helpers
  17. Overlays on the unit sheet
  18. Breeding details window         (Ctrl+Shift+Z)
  19. Settings window                 (Ctrl+Shift+B)
  20. Command line

Conventions:
  * Code, comments and identifiers are English.
  * Text a player reads goes through T() (game screen) or TC() (console) and
    lives in the strings files. Technical error messages for bug reports stay
    in English in the code.
  * The field names of the saved state never change (see section 3), so older
    and newer versions of the mod can read each other's data.
]]

local gui = require('gui')
local json = require('json')
local overlay = require('plugins.overlay')
local utils = require('utils')
local widgets = require('gui.widgets')

local GLOBAL_KEY = 'bloodlines'   -- key of the saved data in each fortress
local VERSION = '1.2.4'

-------------------------------------------------------------------------------
-- 1. Tunable constants

-- Which creatures are tracked: true = animals only, false = also dwarves and
-- other intelligent creatures.
local ANIMALS_ONLY = true

-- Value limits: 'species' = the range of the species from the raws,
-- 'absolute' = DF's absolute range 0..5000.
local LIMIT = 'species'

-- Defaults for new fortresses (each can be changed per fortress in game).
local DEFAULTS = {
    mode       = 'mendel',  -- 'mendel' (gene pairs) or 'blend' (parents' average)
    details    = 'skill',   -- details window: 'off', 'skill' or 'always'
    inbreeding = 'off',     -- pedigree penalty: 'off', 'mild' or 'strong'
    defects    = true,      -- recessive defect genes (Mendel only)
    prime      = true,      -- recessive prime genes (Mendel only)
    nicknames  = false,     -- nicknames like "G3 B4" (named animals are safe from autobutcher)
    mental     = false,     -- mental attributes in the details window (and birth announcements)
    relations  = true,      -- register bred animals as historical figures (Relations tab)
}

-- Blend inheritance
local SPREAD          = 0.03   -- normal deviation from the parents' average (+-3 %)
local MUTATION_CHANCE = 0.02   -- chance per attribute of a large mutation (2 %)
local MUTATION_MIN    = 0.10   -- a large mutation changes the value by at least 10 % ...
local MUTATION_MAX    = 0.25   -- ... and at most 25 %, up or down

-- Mendel inheritance
local GENE_PAIRS             = 5       -- gene pairs per attribute (all strong = species maximum)
local GENE_FLIP_CHANCE       = 0.005   -- chance per gene to flip strong/weak when passed on
local FOUNDER_DEFECT_CHANCE  = 0.03    -- founders: chance per weak gene to be a defect gene
local DEFECT_MUTATION_CHANCE = 0.001   -- chance per gene and generation to become a defect gene
local DEFECT_PENALTY         = 0.35    -- expressed defect (both genes of a pair): -35 %
local PRIME_MUTATION_CHANCE  = 0.0002  -- chance per gene and generation to become a prime gene
local PRIME_CARRIER_BONUS    = 0.02    -- a single prime gene: +2 % (barely noticeable)
local PRIME_BONUS            = 0.35    -- expressed prime gene (both genes of a pair): +35 %,
                                       -- may exceed the species maximum (up to 5000)

-- Pedigree inbreeding penalty: fitness attributes lose
-- inbreeding coefficient * factor (full siblings have a coefficient of 25 %).
local INBREEDING_FACTOR = {mild = 0.4, strong = 0.8}
local FITNESS = {'TOUGHNESS', 'RECUPERATION', 'DISEASE_RESISTANCE', 'ENDURANCE'}
local SICKLY_COI = 0.125   -- from this coefficient on, a penalised young is announced as sickly

-- Details window: skill levels of the best animal trainer or caretaker
local SKILL_FOR_VALUES = 5   -- Proficient: exact values and the parents' values
local SKILL_FOR_GENES  = 8   -- Expert: also the genes (hidden defect and prime genes)

-- Fortress-bred animals and their parents become historical figures, so the
-- game's own Relations tab shows their family. DFHack has no official function
-- for this, so the mod builds the records itself (see link_family). false
-- turns it off completely; players can also turn it off per fortress.
local CREATE_HISTFIGS = true

-- Timing and distances
local POLL_TICKS      = 25       -- how often the main loop runs (game ticks)
local NEARBY_RANGE    = 2        -- fallback father search: males within this many tiles
local TICKS_PER_YEAR  = 403200
local LITTER_WINDOW   = 3600     -- young born this close together (3 days) form one litter
local EGG_RANGE       = 2        -- a hatchling must appear this close to its egg (tiles)
local EGG_GRACE_TICKS = 3000     -- how long a vanished egg can still be matched to a hatchling

-- Gene alphabet used in the saved genotype strings
local STRONG, WEAK, DEFECT, PRIME = '1', '0', 'd', 's'

-- CP437 glyphs drawn in the details window
local GLYPH = {
    square = '\254',   -- small square: single gene (pair view), gene of a pair (bar view)
    bar    = '-',      -- dash at mid height: single gene (bar view)
    dot    = '\250',   -- dot: weak gene
    male   = string.char(11),
    female = string.char(12),
}

-------------------------------------------------------------------------------
-- 2. Text and translations
--
-- Texts come from internal/bloodlines/strings_<language>.lua. English is the
-- reference; missing keys in a translation fall back to it. The chosen
-- language is stored for all fortresses in dfhack-config/bloodlines.json.

local CONFIG_FILE = 'dfhack-config/bloodlines.json'
local STRINGS_PREFIX = 'internal/bloodlines/strings_'

local function load_strings(code)
    local ok, mod = pcall(reqscript, STRINGS_PREFIX .. code)
    if ok and type(mod.STRINGS) == 'table' then return mod.STRINGS, mod.LANGUAGE_NAME end
end

local ENGLISH = load_strings('en')
if not ENGLISH then error('bloodlines: ' .. STRINGS_PREFIX .. 'en.lua is missing or broken') end

local active_strings, active_language = ENGLISH, 'en'

local function read_config()
    local ok, cfg = pcall(json.decode_file, CONFIG_FILE)
    return (ok and type(cfg) == 'table') and cfg or {}
end

-- Language codes of all strings_*.lua files next to strings_en.lua
local function available_languages()
    local codes = {}
    local path = dfhack.findScript(STRINGS_PREFIX .. 'en')
    local dir = path and path:match('^(.*)[/\\]')
    local ok, files = pcall(dfhack.filesystem.listdir, dir or '')
    if ok and files then
        for _, f in ipairs(files) do
            local code = f:match('^strings_(.+)%.lua$')
            if code then table.insert(codes, code) end
        end
    end
    table.sort(codes)
    return codes
end

-- Returns true if the language exists. save = also remember it for later games.
local function set_language(code, save)
    local strings = code == 'en' and ENGLISH or load_strings(code)
    if not strings then return false end
    active_strings, active_language = strings, code
    if save then
        local cfg = read_config()
        cfg.language = code
        pcall(json.encode_file, cfg, CONFIG_FILE)
    end
    return true
end

set_language(read_config().language or 'en', false)

-- How the details window shows genes: 'bars' (sorted, like a bar) or 'pairs'
-- (the gene pairs in their real order). A player preference like the
-- language, stored in the same file.
local gene_view = read_config().gene_view == 'pairs' and 'pairs' or 'bars'

local function set_gene_view(view)
    gene_view = view
    local cfg = read_config()
    cfg.gene_view = view
    pcall(json.encode_file, cfg, CONFIG_FILE)
end

local function lookup(key)
    return active_strings[key] or ENGLISH[key] or ('<' .. key .. '>')
end

-- Like string.format, plus numbered placeholders ('%2$s ... %1$s') so that
-- translations can change the word order.
local function format_text(s, ...)
    if s:find('%%%d%$') then
        local args, ordered = table.pack(...), {}
        s = s:gsub('%%(%d)%$', function(n)
            table.insert(ordered, args[tonumber(n)])
            return '%'
        end)
        return s:format(table.unpack(ordered, 1, #ordered))
    end
    return s:format(...)
end

-- The game draws CP437; translations are written in UTF-8. Names coming from
-- the game are already CP437, so only the template is converted.
local to_cp437 = dfhack.utf2df or function(s) return s end
-- The DFHack console expects UTF-8: names read from the game go through this
-- before they are printed.
local to_console = dfhack.df2console or function(s) return s end

-- Text for the game screen
local function T(key, ...)
    return format_text(to_cp437(lookup(key)), ...)
end

-- Text for the DFHack console
local function TC(key, ...)
    return format_text(lookup(key), ...)
end

-- A number with a fixed count of decimals and the language's decimal point.
-- (string.format('%.1f') would use the system's locale, e.g. a comma on German Windows.)
local function decimal(x, digits)
    local scale = math.tointeger(10 ^ digits)
    local n = math.floor(math.abs(x) * scale + 0.5)
    local text = tostring(n // scale)
    if digits > 0 then
        text = text .. T('decimal_point') .. ('%0' .. digits .. 'd'):format(n % scale) -- EN: "."
    end
    return (x < 0 and '-' or '') .. text
end

-------------------------------------------------------------------------------
-- 3. Saved state
--
-- Everything the mod knows about a fortress lives in `state` and is saved
-- with the fortress under GLOBAL_KEY. The field names are part of the save
-- format and must never be renamed: older versions read the same data.
-- Several names are German because the mod started out in German.

local SAVE_FORMAT = 1   -- bump when the meaning of saved data changes; see migrate_state()

local function default_state()
    return {
        format = SAVE_FORMAT,
        enabled = false,
        -- [mother_id] = {father = unit_id or -1, method = 'gene'|'nachbar'|'unbekannt', tick = n}
        --   method: found by genes / by a nearby male / not found
        pregnancies = {},
        -- [child_id] = {mother, father, method, mname, fname, gen, wurf, nr, coi_e4, penalty}
        --   mname/fname: parents' names at birth, gen: generation, wurf/nr: litter
        --   letter and number in the litter, coi_e4: inbreeding coefficient * 10000,
        --   penalty: percent taken off the fitness attributes at birth (since 1.2.0)
        children = {},
        -- erb: [unit_id] = {p = {STRENGTH = n, ...}, m = {FOCUS = n, ...}}
        --   heritable values (p = physical, m = mental)
        erb = {},
        -- traeger: [unit_id] = {[colour_modifier_index] = pattern_id}
        --   hidden colours an animal has been proven to carry
        traeger = {},
        -- gen: [unit_id] = {p = {STRENGTH = '1010011010', ...}, m = {...}}
        --   Mendel genotype, two characters per gene pair (see STRONG, WEAK, DEFECT, PRIME)
        gen = {},
        -- Fortress settings; nil = use DEFAULTS from section 1
        mode = nil,        -- 'mendel' | 'blend'
        details = nil,     -- 'off' | 'skill' | 'always'
        inzucht = nil,     -- inbreeding penalty: 'off' | 'mild' | 'strong'
        defekte = nil,     -- defect genes: true | false
        supergene = nil,   -- prime genes: true | false
        namen = nil,       -- nicknames: true | false
        show_mental = nil, -- mental attributes in the details window: true | false
        relations = nil,   -- historical figures for the Relations tab: true | false
        -- wuerfe: [race] = number of litters/clutches so far (litter letters A, B, C, ...)
        wuerfe = {},
        -- [item_id] = {mother, father, method, race, x, y, z, n, gone, offen, offen_tick,
        --              wurf_b, wurf_n}
        --   fertile eggs: n = eggs in the stack, gone = tick the egg vanished,
        --   offen = eggs hatched but not yet matched, wurf_b/wurf_n = litter letter and count
        eggs = {},
        -- hinweis: the "Bloodlines is active" message was shown
        -- hf_nachgeholt: existing young were linked as historical figures
    }
end

-- Globals (not local) survive when DFHack runs the script again, e.g. for a
-- console command while the game keeps running.
state = state or default_state()
loaded_site = loaded_site     -- site id of the fortress whose state is loaded
data_version = data_version or 0   -- bumped on every save; overlays redraw when it changes
save_blocked = save_blocked   -- true if the saved data could not be read or backed up

function isEnabled()
    return state.enabled
end

-- Add fields that older saves (or a running older version) do not have yet
local function fill_missing_fields(s)
    for k, v in pairs(default_state()) do
        if s[k] == nil then s[k] = v end
    end
end

-- Convert data written by older versions. Runs on every load; each step only
-- touches data in the old form, so running it twice changes nothing.
local function migrate_state(s)
    -- Format 0 (versions up to 1.0.2):
    -- inbreeding coefficient was saved as a decimal number
    for _, c in pairs(s.children or {}) do
        if c.coi and not c.coi_e4 then
            c.coi_e4 = math.floor((tonumber(c.coi) or 0) * 10000 + 0.5)
            c.coi = nil
        end
    end
    -- development versions: 'defects' was an inbreeding mode
    if s.inzucht == 'defects' then s.inzucht = 'off' end
    -- development versions: the details window was on/off
    if s.details == true then s.details = 'always'
    elseif s.details == false then s.details = nil end

    s.format = SAVE_FORMAT
end

-- Never save fractional numbers: DFHack writes them with the system's decimal
-- separator (e.g. "0,25" on German Windows), which makes the saved JSON
-- unreadable. All stored values are whole numbers anyway (see coi_e4).
local function round_floats(t, depth)
    if depth > 8 then return end
    for k, v in pairs(t) do
        if type(v) == 'table' then
            round_floats(v, depth + 1)
        elseif type(v) == 'number' and math.type(v) == 'float' then
            t[k] = math.tointeger(v) or math.floor(v + 0.5)
        end
    end
end

local function persist()
    if save_blocked then return end
    data_version = data_version + 1
    round_floats(state, 0)
    dfhack.persistent.saveSiteData(GLOBAL_KEY, state)
end

local BACKUP_KEY = GLOBAL_KEY .. '_unreadable'

-- Reads the saved state of the current fortress.
-- Returns the data (nil for a fortress without data) and, if something went
-- wrong, 'backed_up' or 'unreadable'.
local function read_saved_state()
    local ok, data = pcall(dfhack.persistent.getSiteData, GLOBAL_KEY)
    if ok then return data end
    local raw = dfhack.persistent.getSiteDataString and dfhack.persistent.getSiteDataString(GLOBAL_KEY)
    if raw then
        -- 1.0.0 and 1.0.1 wrote decimal commas on some systems: repair them
        local ok2, repaired = pcall(json.decode, (raw:gsub('(%d),(%d)', '%1.%2')))
        if ok2 and type(repaired) == 'table' then
            dfhack.printerr('bloodlines: repaired saved data of this fortress')
            return repaired
        end
        -- keep an untouched copy before the fresh state is saved over it
        if dfhack.persistent.saveSiteDataString
            and pcall(dfhack.persistent.saveSiteDataString, BACKUP_KEY, raw) then
            dfhack.printerr(('bloodlines: could not read saved data (%s). A copy was kept under "%s"; starting fresh.')
                :format(tostring(data), BACKUP_KEY))
            return nil, 'backed_up'
        end
    end
    dfhack.printerr(('bloodlines: could not read saved data (%s) and could not keep a copy. ' ..
        'Bloodlines stays off for this fortress so that nothing is overwritten.'):format(tostring(data)))
    return nil, 'unreadable'
end

-------------------------------------------------------------------------------
-- 4. Fortress settings (stored in `state`; nil means "use the default")

local function setting(field, default)
    local v = state[field]
    if v == nil then return default end
    return v
end

local function inheritance_mode() return setting('mode', DEFAULTS.mode) end
local function defects_on()       return setting('defekte', DEFAULTS.defects) end
local function prime_on()         return setting('supergene', DEFAULTS.prime) end
local function nicknames_on()     return setting('namen', DEFAULTS.nicknames) end
local function mental_shown()     return setting('show_mental', DEFAULTS.mental) end
local function inbreeding_mode()  return setting('inzucht', DEFAULTS.inbreeding) end
local function histfigs_on()      return CREATE_HISTFIGS and setting('relations', DEFAULTS.relations) end

local function details_mode()
    local d = state.details
    if d == 'off' or d == 'skill' or d == 'always' then return d end
    return DEFAULTS.details
end

local function on_off(v) return v and TC('on_lower') or TC('off_lower') end -- EN: "on" | "off"

local function count_records()
    local pregnancies, children = 0, 0
    for _ in pairs(state.pregnancies) do pregnancies = pregnancies + 1 end
    for _ in pairs(state.children) do children = children + 1 end
    return pregnancies, children
end

-------------------------------------------------------------------------------
-- Small shared helpers

local function now()
    return dfhack.world.ReadCurrentYear() * TICKS_PER_YEAR + dfhack.world.ReadCurrentTick()
end

-- State tables are keyed by strings (JSON objects have string keys)
local function key(id) return tostring(id) end

local function unit_label(u)
    if not u then return '?' end
    return to_console(('%s (#%d)'):format(dfhack.units.getReadableName(u), u.id))
end

-- Animals = everything that can neither speak nor learn (no dwarves, elves, ...)
local function is_animal(u)
    local flags = u.enemy.caste_flags
    return not (flags.CAN_SPEAK or flags.CAN_LEARN)
end

local function is_tracked(u)
    return not ANIMALS_ONLY or is_animal(u)
end

-- method stored in the save -> text key
-- gene_multi: the genes matched several males, the closest of them was taken
local METHOD_KEYS = {gene = 'method_gene', gene_multi = 'method_gene_multi',
    nachbar = 'method_nearby', unbekannt = 'method_unknown'}
local function by_genes(m) return m == 'gene' or m == 'gene_multi' end
local function method_text(m) return METHOD_KEYS[m] and TC(METHOD_KEYS[m]) or tostring(m) end

-------------------------------------------------------------------------------
-- 5. Attributes and species ranges

local PHYSICAL, MENTAL = {}, {}
for i = df.physical_attribute_type._first_item, df.physical_attribute_type._last_item do
    table.insert(PHYSICAL, df.physical_attribute_type[i])
end

-- Mental attributes sorted by how much they matter for animals: first those
-- that work in combat (Willpower, Kinesthetic/Spatial sense) or perception
-- (Focus), then those that do nothing for animals.
local MENTAL_ORDER = {'WILLPOWER', 'KINESTHETIC_SENSE', 'SPATIAL_SENSE', 'FOCUS',
    'PATIENCE', 'ANALYTICAL_ABILITY', 'CREATIVITY', 'INTUITION', 'MEMORY',
    'LINGUISTIC_ABILITY', 'MUSICALITY', 'EMPATHY', 'SOCIAL_AWARENESS'}
do
    local exists = {}
    for i = df.mental_attribute_type._first_item, df.mental_attribute_type._last_item do
        exists[df.mental_attribute_type[i]] = true
    end
    for _, a in ipairs(MENTAL_ORDER) do
        if exists[a] then table.insert(MENTAL, a); exists[a] = nil end
    end
    -- attributes a future DF version might add go last
    for i = df.mental_attribute_type._first_item, df.mental_attribute_type._last_item do
        local a = df.mental_attribute_type[i]
        if exists[a] then table.insert(MENTAL, a) end
    end
end

-- Display name of an attribute; console = for console output
local function attr_name(a, console)
    local k = 'attr_' .. a
    if not ENGLISH[k] then return a end
    return console and TC(k) or T(k)
end

local function soul_of(u)
    return u.status.current_soul
end

-- Attribute range of the species: 7 values, [0] = min, [3] = median, [6] = max.
-- kind: 'p' = physical, 'm' = mental
local function att_range(race, caste, kind, att)
    local c = df.creature_raw.find(race).caste[caste]
    if kind == 'p' then return c.attributes.phys_att_range[att] end
    return c.attributes.ment_att_range[att]
end

-- Lowest and highest allowed value for a range (see LIMIT)
local function value_bounds(r)
    if LIMIT == 'species' then return r[0], r[6] end
    return 0, 5000
end

-- Attribute object of a unit: has .value and .max_value
local function attribute_of(u, kind, a)
    if kind == 'p' then return u.body.physical_attrs[a] end
    local soul = soul_of(u)
    return soul and soul.mental_attrs[a]
end

-- Writes a value and the matching maximum (same formula as DF:
-- start + max(start, median))
local function set_attribute(obj, value, median)
    obj.value = value
    obj.max_value = math.min(5000, value + math.max(value, median))
end

-- Triangular noise: values close to the base are the most likely
local function with_spread(base)
    return base * (1 + (math.random() + math.random() - 1) * SPREAD)
end

-------------------------------------------------------------------------------
-- 6. Blend inheritance: young get the parents' average plus noise
--
-- Heritable values (state.erb) are what an animal passes on. Founders get
-- their current values the first time they are needed.

local function snapshot_values(u)
    local e = {p = {}, m = {}}
    for _, a in ipairs(PHYSICAL) do e.p[a] = u.body.physical_attrs[a].value end
    local soul = soul_of(u)
    if soul then
        for _, a in ipairs(MENTAL) do e.m[a] = soul.mental_attrs[a].value end
    end
    return e
end

local function heritable_values(u)
    local k = key(u.id)
    if not state.erb[k] then state.erb[k] = snapshot_values(u) end
    return state.erb[k]
end

-- An "average parent" of the species, used when a parent is unknown
local function species_median_values(race, caste)
    local e = {p = {}, m = {}}
    for _, a in ipairs(PHYSICAL) do e.p[a] = att_range(race, caste, 'p', a)[3] end
    for _, a in ipairs(MENTAL) do e.m[a] = att_range(race, caste, 'm', a)[3] end
    return e
end

local function blend_value(mother_value, father_value, r)
    local base = ((mother_value or r[3]) + (father_value or r[3])) / 2
    local value
    if math.random() < MUTATION_CHANCE then
        local size = MUTATION_MIN + math.random() * (MUTATION_MAX - MUTATION_MIN)
        local direction = math.random() < 0.5 and -1 or 1
        value = base * (1 + direction * size)
    else
        value = with_spread(base)
    end
    local lo, hi = value_bounds(r)
    return math.floor(math.max(lo, math.min(hi, value)) + 0.5)
end

local function inherit_blend(child, mother_values, father_values)
    local e = {p = {}, m = {}}
    for _, a in ipairs(PHYSICAL) do
        local r = att_range(child.race, child.caste, 'p', a)
        e.p[a] = blend_value(mother_values.p[a], father_values.p[a], r)
        set_attribute(child.body.physical_attrs[a], e.p[a], r[3])
    end
    local soul = soul_of(child)
    if soul then
        for _, a in ipairs(MENTAL) do
            local r = att_range(child.race, child.caste, 'm', a)
            e.m[a] = blend_value(mother_values.m[a], father_values.m[a], r)
            set_attribute(soul.mental_attrs[a], e.m[a], r[3])
        end
    end
    state.erb[key(child.id)] = e
end

-------------------------------------------------------------------------------
-- 7. Mendel inheritance
--
-- Each attribute depends on GENE_PAIRS gene pairs. A gene is strong (STRONG
-- or PRIME) or weak (WEAK or DEFECT). value = median + effect * (strong - weak),
-- so all genes strong = species maximum. A young animal gets, for every pair,
-- one random gene from its mother and one from its father; genes never blend.
-- Two DEFECT genes in a pair cost DEFECT_PENALTY, two PRIME genes in a pair
-- give PRIME_BONUS.

local function gene_effect(r)
    return (r[6] - r[3]) / (2 * GENE_PAIRS)
end

local function is_strong(g) return g == STRONG or g == PRIME end

local function value_from_genes(genes, r)
    local balance = 0
    for i = 1, #genes do
        balance = balance + (is_strong(genes:sub(i, i)) and 1 or -1)
    end
    return r[3] + gene_effect(r) * balance
end

local function shuffle(t)
    for i = #t, 2, -1 do
        local j = math.random(i)
        t[i], t[j] = t[j], t[i]
    end
    return t
end

-- A genotype that produces a given value (for founders and mode switches)
local function genes_for_value(value, r)
    local n = 2 * GENE_PAIRS
    local strong = math.floor(((value - r[3]) / gene_effect(r) + n) / 2 + 0.5)
    strong = math.max(0, math.min(n, strong))
    local t = {}
    for i = 1, n do t[i] = i <= strong and STRONG or WEAK end
    for i = 1, n do
        if t[i] == WEAK and defects_on() and math.random() < FOUNDER_DEFECT_CHANCE then t[i] = DEFECT end
    end
    return table.concat(shuffle(t))
end

local function random_genes()
    local t = {}
    for i = 1, 2 * GENE_PAIRS do
        t[i] = math.random() < 0.5 and STRONG
            or ((defects_on() and math.random() < FOUNDER_DEFECT_CHANCE) and DEFECT or WEAK)
    end
    return table.concat(t)
end

local function genotype_valid(g)
    return g and g.p and type(g.p.STRENGTH) == 'string' and #g.p.STRENGTH == 2 * GENE_PAIRS
end

-- Genotype of an animal. If it has none yet (founder), it is derived from the
-- heritable values. u may be nil for an animal that is gone.
local function get_genotype(u, id, race, caste)
    if not id or id == -1 then return nil end
    local k = key(id)
    if genotype_valid(state.gen[k]) then return state.gen[k] end
    local e = (u and heritable_values(u)) or state.erb[k]
    if not e then return nil end
    local g = {p = {}, m = {}}
    for _, a in ipairs(PHYSICAL) do
        local r = att_range(race, caste, 'p', a)
        g.p[a] = genes_for_value(e.p[a] or r[3], r)
    end
    for _, a in ipairs(MENTAL) do
        local r = att_range(race, caste, 'm', a)
        g.m[a] = genes_for_value(e.m[a] or r[3], r)
    end
    state.gen[k] = g
    return g
end

-- Genes of one attribute for a young animal: one gene of each pair from each
-- parent, with small chances of mutation
local function cross(mother_genes, father_genes)
    mother_genes, father_genes = mother_genes or random_genes(), father_genes or random_genes()
    local t = {}
    for i = 1, GENE_PAIRS do
        for _, parent in ipairs({mother_genes, father_genes}) do
            local pos = 2 * i - 1 + math.random(0, 1)
            local g = parent:sub(pos, pos)
            if math.random() < GENE_FLIP_CHANCE then
                g = is_strong(g) and WEAK or STRONG   -- a defect or prime gene can be lost this way
            end
            if defects_on() and g ~= DEFECT and math.random() < DEFECT_MUTATION_CHANCE then g = DEFECT end
            if prime_on() and g ~= PRIME and math.random() < PRIME_MUTATION_CHANCE then g = PRIME end
            table.insert(t, g)
        end
    end
    return table.concat(t)
end

-- Number of expressed defects: pairs where both genes are defect genes
local function expressed_defects(genes)
    local n = 0
    for i = 1, #genes - 1, 2 do
        if genes:sub(i, i) == DEFECT and genes:sub(i + 1, i + 1) == DEFECT then n = n + 1 end
    end
    return n
end

-- Prime genes: expressed pairs (both genes prime) and single carrier genes
local function prime_counts(genes)
    local pairs_, single = 0, 0
    for i = 1, #genes - 1, 2 do
        local a, b = genes:sub(i, i), genes:sub(i + 1, i + 1)
        if a == PRIME and b == PRIME then pairs_ = pairs_ + 1
        elseif a == PRIME or b == PRIME then single = single + 1 end
    end
    return pairs_, single
end

-- Heritable value from the genes, including defect and prime genes.
-- Returns the value and the upper limit that applies to it.
local function genetic_value(genes, r)
    local v = value_from_genes(genes, r)
    local lo, hi = value_bounds(r)
    if defects_on() then v = v * (1 - DEFECT_PENALTY) ^ expressed_defects(genes) end
    if prime_on() then
        local expressed, single = prime_counts(genes)
        v = v * (1 + PRIME_BONUS) ^ expressed * (1 + PRIME_CARRIER_BONUS) ^ single
        if expressed > 0 then hi = 5000 end
    end
    return math.max(lo, math.min(hi, v)), hi
end

local function inherit_mendel(child, mother_genotype, father_genotype)
    local g, e = {p = {}, m = {}}, {p = {}, m = {}}
    local function one(kind, a, obj)
        local r = att_range(child.race, child.caste, kind, a)
        local genes = cross(mother_genotype and mother_genotype[kind][a],
                            father_genotype and father_genotype[kind][a])
        g[kind][a] = genes
        local base, hi = genetic_value(genes, r)
        e[kind][a] = math.floor(base + 0.5)
        -- small non-heritable deviation, so siblings with equal genes differ a little
        local lo = value_bounds(r)
        set_attribute(obj, math.floor(math.max(lo, math.min(hi, with_spread(base))) + 0.5), r[3])
    end
    for _, a in ipairs(PHYSICAL) do one('p', a, child.body.physical_attrs[a]) end
    local soul = soul_of(child)
    if soul then
        for _, a in ipairs(MENTAL) do one('m', a, soul.mental_attrs[a]) end
    end
    state.gen[key(child.id)] = g
    state.erb[key(child.id)] = e   -- so that switching to blend mode later still works
end

-------------------------------------------------------------------------------
-- 8. Father detection
--
-- When a pregnancy starts, DF copies the father's appearance genes into the
-- mother (pregnancy_genes). The male with exactly these genes is the father.
-- If none matches, the closest male nearby is assumed.

local function genes_equal(a, b)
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

local function caste_of(u)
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

    local function ensure_histfig(u)
        if u.hist_figure_id ~= -1 then
            return df.historical_figure.find(u.hist_figure_id)
        end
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
local function backfill_histfigs()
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

local function on_new_pregnancy(mother)
    local father, method = find_father(mother)
    heritable_values(mother)
    if father then heritable_values(father) end   -- keep his values in case he dies or leaves
    state.pregnancies[key(mother.id)] = {
        father = father and father.id or -1,
        method = method,
        tick = now(),
    }
    if method ~= 'gene' then
        dfhack.printerr(('bloodlines: father of %s determined only by %s: %s'):format(
            unit_label(mother), method, father and unit_label(father) or 'none found'))
    end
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

local function nickname(generation, letter, number)
    return ('G%d %s%d'):format(generation, letter, number)
end

-- Founders = 0, young = higher parent generation + 1
local function generation_of(id, depth)
    depth = depth or 0
    if not id or id == -1 or depth > 60 then return 0 end
    local c = state.children[key(id)]
    if not c then return 0 end
    if not c.gen then
        c.gen = 1 + math.max(generation_of(c.mother, depth + 1), generation_of(c.father, depth + 1))
    end
    return c.gen
end

-- For young recorded without a litter (born before nicknames existed or while
-- they were off): rebuild litters (same mother, born close together), give
-- them the next free letters in birth order and set nicknames. Young that
-- already have a litter but no nickname (e.g. after remove_nicknames) get
-- their nickname back. Returns the number of young named and of litters found.
local function backfill_nicknames()
    local candidates = {}
    for child_id, c in pairs(state.children) do
        local u = df.unit.find(tonumber(child_id))
        if u and not c.wurf and dfhack.units.isFortControlled(u) then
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
        if not dfhack.units.isDead(u) and (u.name.nickname or '') == '' then
            dfhack.units.setNickname(u, nickname(c.gen, litter.letter, litter.n))
            named = named + 1
        end
    end
    for child_id, c in pairs(state.children) do
        local u = df.unit.find(tonumber(child_id))
        if u and c.wurf and c.nr and dfhack.units.isFortControlled(u) and not dfhack.units.isDead(u)
            and (u.name.nickname or '') == '' then
            c.gen = c.gen or generation_of(tonumber(child_id))
            dfhack.units.setNickname(u, nickname(c.gen, c.wurf, c.nr))
            named = named + 1
        end
    end
    return named, litters
end

-- Removes the nicknames the mod gave (pattern "G3 B4") from recorded young, so
-- that DFHack's autobutcher, which skips named animals, can take them again.
-- Nicknames the player gave stay. Returns the number of young changed.
local function remove_nicknames()
    local removed = 0
    for child_id, c in pairs(state.children) do
        local u = df.unit.find(tonumber(child_id))
        local nick = u and u.name.nickname or ''
        if nick ~= '' and not dfhack.units.isDead(u)
            and ((c.gen and c.wurf and c.nr and nick == nickname(c.gen, c.wurf, c.nr))
                 or nick:match('^G%d+ %u+%d+$')) then
            dfhack.units.setNickname(u, '')
            removed = removed + 1
        end
    end
    return removed
end

-- Inbreeding coefficient after Wright, from the recorded pedigree. Unknown
-- parents (founders, animals brought in) count as unrelated. A higher unit
-- id means a younger animal.

local function parents_of(id)
    local c = state.children[key(id)]
    if c then return c.mother or -1, c.father or -1 end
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

local function inbreeding_coefficient(mother_id, father_id)
    kinship_cache = {}
    return kinship(mother_id, father_id, 0)
end

-- Inbreeding coefficient of a young animal (saved as 1/10000)
local function coi_of(c)
    if not c then return nil end
    if c.coi_e4 then return c.coi_e4 / 10000 end
    return tonumber(c.coi)
end

-------------------------------------------------------------------------------
-- 12. Offspring and birth announcements

-- Announcements collected during one scan; identical ones are combined
local pending_announcements = {}

-- Text for an outstanding or sickly young animal, or nil.
-- remarkable: list of {a = attribute, above_max = bool, weight = n}
local function birth_text(name, remarkable, sickly)
    if #remarkable == 0 then
        return sickly and T('birth_sickly', name) or nil -- EN: "A sickly %s was born."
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
    if sickly then k = k .. '_sickly' end
    return T(k, traits, name)
end

-- Everything that happens to a new young animal (birth or hatching).
-- litter = {letter, n} for fortress animals, nil otherwise.
local function process_offspring(u, mother_id, father_id, method, litter)
    local mother = mother_id ~= -1 and df.unit.find(mother_id) or nil
    local father = father_id ~= -1 and df.unit.find(father_id) or nil
    local record = {mother = mother_id, father = father_id, method = method,
        mname = mother and dfhack.units.getReadableName(mother) or nil,
        fname = father and dfhack.units.getReadableName(father) or nil}
    state.children[key(u.id)] = record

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
        local mother_genotype = get_genotype(mother, mother_id, (mother or u).race, (mother or u).caste)
        local father_genotype = get_genotype(father, father_id, (father or u).race, (father or u).caste)
        inherit_mendel(u, mother_genotype, father_genotype)
    else
        local median = species_median_values(u.race, u.caste)
        local mother_values = (mother and heritable_values(mother)) or state.erb[key(mother_id)] or median
        local father_values = (father and heritable_values(father)) or state.erb[key(father_id)] or median
        inherit_blend(u, mother_values, father_values)
    end

    -- generation, litter and nickname
    record.gen = 1 + math.max(generation_of(mother_id), generation_of(father_id))
    if litter then
        record.wurf, record.nr = litter.letter, litter.n
        if nicknames_on() and (u.name.nickname or '') == '' then
            dfhack.units.setNickname(u, nickname(record.gen, litter.letter, litter.n))
        end
    end

    -- inbreeding
    local coi = inbreeding_coefficient(mother_id, father_id)
    record.coi_e4 = math.floor(coi * 10000 + 0.5)
    local factor = INBREEDING_FACTOR[inbreeding_mode()]
    local sickly = false
    record.penalty = 0   -- percent taken off the fitness attributes at birth
    if factor and coi > 0 then
        record.penalty = math.floor(coi * factor * 100 + 0.5)
        local keep = 1 - coi * factor
        for _, a in ipairs(FITNESS) do
            local obj = u.body.physical_attrs[a]
            obj.value = math.floor(obj.value * keep + 0.5)
            obj.max_value = math.floor(obj.max_value * keep + 0.5)
        end
        sickly = coi >= SICKLY_COI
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
                        sickly = true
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
    if dfhack.units.isFortControlled(u) then
        local text = birth_text(dfhack.units.getReadableName(u), remarkable, sickly)
        if text then table.insert(pending_announcements, text) end
    end
end

-- Shows the collected announcements; identical ones become "... (x3)"
local function flush_announcements()
    if #pending_announcements == 0 then return end
    local count, order = {}, {}
    for _, t in ipairs(pending_announcements) do
        if not count[t] then table.insert(order, t) end
        count[t] = (count[t] or 0) + 1
    end
    for _, t in ipairs(order) do
        dfhack.gui.showAnnouncement(count[t] > 1 and T('announce_repeat', t, count[t]) or t, COLOR_YELLOW) -- EN: "%s (x%d)"
    end
    pending_announcements = {}
end

-- A pregnancy ended: process all newborn young of this mother
local function on_birth(mother_id, preg)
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
            process_offspring(u, mother_id, preg.father, preg.method, position)
        end
    end
end

-------------------------------------------------------------------------------
-- 13. Eggs and hatchlings
--
-- A fertile egg stores the genes of both parents. When it hatches the egg
-- vanishes; a hatchling is matched to the egg that disappeared next to it.

local scan_eggs, scan_hatchlings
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
                        state.eggs[k] = {mother = mother and mother.id or -1, father = father and father.id or -1,
                            method = (mother or father) and 'gene' or 'unbekannt', race = egg.race,
                            x = x, y = y, z = z, n = egg.stack_size}
                        changed = true
                    end
                elseif x then
                    if rec.x ~= x or rec.y ~= y or rec.z ~= z then
                        rec.x, rec.y, rec.z = x, y, z
                        changed = true
                    end
                    if egg.stack_size < rec.n then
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
                    process_offspring(u, rec.mother, rec.father, rec.method, position)
                    if rec.gone and rec.offen <= 0 then state.eggs[best] = nil end
                    changed = true
                end
            end
        end
        return changed
    end
end

-------------------------------------------------------------------------------
-- 14. Main loop, keybindings, map load

local function scan()
    local changed = false
    -- a newer script version loaded into a running game may need new fields
    if state.format ~= SAVE_FORMAT then migrate_state(state) end
    fill_missing_fields(state)
    if histfigs_on() and not state.hf_nachgeholt then
        local ok, err = pcall(backfill_histfigs)
        if not ok then dfhack.printerr('bloodlines: histfig backfill failed: ' .. tostring(err)) end
        state.hf_nachgeholt = true
        changed = true
    end
    -- new pregnancies
    local pregnant = {}
    for _, u in ipairs(df.global.world.units.active) do
        if u.pregnancy_timer > 0 and u.pregnancy_genes and is_tracked(u)
            and not dfhack.units.isDead(u) then
            pregnant[key(u.id)] = true
            local preg = state.pregnancies[key(u.id)]
            if not preg then
                on_new_pregnancy(u)
                changed = true
            elseif by_genes(preg.method) then
                -- the game overwrites the genes if the mother is covered again:
                -- if they no longer belong to the recorded father, search again
                local father = df.unit.find(preg.father)
                if father and not genes_equal(u.pregnancy_genes, father.appearance.genes) then
                    on_new_pregnancy(u)
                    changed = true
                end
            end
        end
    end
    -- pregnancies that ended: birth (or the mother died or left)
    for mother_id, preg in pairs(state.pregnancies) do
        if not pregnant[mother_id] then
            on_birth(tonumber(mother_id), preg)
            state.pregnancies[mother_id] = nil
            changed = true
        end
    end
    local ok, eggs_changed = pcall(scan_eggs)
    if not ok then dfhack.printerr('bloodlines: egg scan failed: ' .. tostring(eggs_changed))
    elseif eggs_changed then changed = true end
    local ok2, hatchlings_changed = pcall(scan_hatchlings)
    if not ok2 then dfhack.printerr('bloodlines: hatchling scan failed: ' .. tostring(hatchlings_changed))
    elseif hatchlings_changed then changed = true end
    pcall(flush_announcements)
    if changed then persist() end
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

local function start_loop()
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
local function set_details_key(on)
    set_keybinding('Ctrl-Shift-Z@dwarfmode/ViewSheets/UNIT', 'bloodlines window', on)
end

-- Ctrl+Shift+B anywhere in fortress mode: settings window
local function set_settings_key(on)
    set_keybinding('Ctrl-Shift-B@dwarfmode', 'bloodlines settings', on)
end

-- Loads the saved state of the current fortress
local function load_state()
    state = default_state()
    local saved, problem = read_saved_state()
    save_blocked = (problem == 'unreadable')
    if saved then
        utils.assign(state, saved)
        migrate_state(state)
    else
        state.enabled = not save_blocked   -- new fortress: the mod runs by itself
    end
    fill_missing_fields(state)
    loaded_site = df.global.plotinfo.site_id
    data_version = data_version + 1
    set_details_key(details_mode() ~= 'off')
    set_settings_key(true)
end

dfhack.onStateChange[GLOBAL_KEY] = function(sc)
    if sc == SC_MAP_UNLOADED then
        state.enabled = false
        loaded_site = nil
        set_details_key(false)
        set_settings_key(false)
        return
    end
    if sc ~= SC_MAP_LOADED or df.global.gamemode ~= df.game_mode.DWARF then return end
    load_state()
    start_loop()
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

local function show_info()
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

local function show_list()
    local n = 0
    for mother_id, p in pairs(state.pregnancies) do
        n = n + 1
        print(('%s  <-  %s  [%s]'):format(unit_label(df.unit.find(tonumber(mother_id))),
            parent_label(p.father), method_text(p.method)))
    end
    if n == 0 then print(TC('list_none')) end -- EN: "No tracked pregnancies."
end

-------------------------------------------------------------------------------
-- 16. UI helpers

local view_sheets = df.global.game.main_interface.view_sheets

local function on_off_screen(v) return v and T('on_lower') or T('off_lower') end -- EN: "on" | "off"

local function skill_name(level, console)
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
local function knowledge_level()
    local mode = details_mode()
    if mode == 'off' then return -1 end
    if mode == 'always' then return 2 end
    local best = best_keeper()
    if best.level >= SKILL_FOR_GENES then return 2 end
    if best.level >= SKILL_FOR_VALUES then return 1 end
    return 0
end

local function keeper_text(console)
    local tr = console and TC or T
    local best = best_keeper()
    if best.level < 1 then return tr('keeper_none') end
    return tr('keeper_best', best.name, skill_name(best.level, console), tr(best.role))
end

-- Splits text at spaces into lines of at most `width` characters. The first
-- line can be shorter (first_width) when something already stands before it.
-- Leading spaces of the text are kept.
local function wrap_lines(text, width, first_width)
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
local function wrapped(text, width, pen, indent, first_width)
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

local function append(t, tokens)
    for _, x in ipairs(tokens) do table.insert(t, x) end
end

local function pad(t, n) t = tostring(t) return #t >= n and t:sub(1, n) or t .. (' '):rep(n - #t) end
local function rpad(t, n) t = tostring(t) return #t >= n and t or (' '):rep(n - #t) .. t end

-- Descriptive level like the game uses: steps of 250 around the species median
local LEVEL_KEYS = {
    [-4] = 'level_terrible', [-3] = 'level_very_low', [-2] = 'level_low', [-1] = 'level_below_avg',
    [0] = 'level_average', [1] = 'level_above_avg', [2] = 'level_high', [3] = 'level_very_high',
    [4] = 'level_superb',
}
local function level_of(value, median)
    local d = value - median
    if math.abs(d) < 250 then return 0 end
    local steps = math.min(4, math.floor(math.abs(d) / 250))
    return d > 0 and steps or -steps
end

local function value_color(value, median)
    local level = level_of(value, median)
    if level > 0 then return COLOR_LIGHTGREEN elseif level < 0 then return COLOR_LIGHTRED end
    return COLOR_WHITE
end

-- Name of a colour pattern ("brown", "black/white", eye colours by iris)
local function color_name(pattern_id)
    local pattern = df.descriptor_pattern.find(pattern_id)
    if not pattern then return '?' end
    -- eye patterns consist of sclera/pupil/iris: only the iris counts
    if pattern.id:find('^IRIS_EYE') and #pattern.colors > 0 then
        local c = df.descriptor_color.find(pattern.colors[#pattern.colors - 1])
        if c then return c.name end
    end
    local names = {}
    for _, color_id in ipairs(pattern.colors) do
        local c = df.descriptor_color.find(color_id)
        if c then table.insert(names, c.name) end
    end
    return #names > 0 and table.concat(names, '/') or pattern.id
end

-- Hidden colours an animal is proven to carry: list of {part, color}
local function hidden_color_rows(u)
    local rows = {}
    local carried = u and (state.traeger or {})[key(u.id)]
    if not carried then return rows end
    local caste = caste_of(u)
    for index, pattern in pairs(carried) do
        local mod = caste.color_modifiers[tonumber(index)]
        table.insert(rows, {part = mod and mod.part or '?', color = color_name(pattern)})
    end
    table.sort(rows, function(a, b) return a.part < b.part end)
    return rows
end

local function offspring_count(id)
    local n = 0
    for _, c in pairs(state.children) do
        if c.mother == id or c.father == id then n = n + 1 end
    end
    return n
end

-- Screen row of the unit sheet's tabs, remembered for window placement
local last_tab_y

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
local function window_frame(w, wanted_h, min_h)
    local _, sh = dfhack.screen.getWindowSize()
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

local function overlay_moved_by_user(self)
    local config = overlay.get_state().config[self.name]
    return config and config.pos and
        (config.pos.x ~= self.default_pos.x or config.pos.y ~= self.default_pos.y)
end

-- Moves the overlay to (tab row + dy, tab column + dx); rescans after resizing
local function anchor_to_tabs(self, dy, dx)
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
local function parent_text(label_key, parent_id, saved_name)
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

local DETAILS_WIDTH = 76   -- text width inside the window

-- All text of the details window as label tokens
local function details_text(u)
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
    if c.wurf then generation = generation .. T('details_litter', c.wurf, c.nr or 0) end -- EN: ", litter %s, no. %d"
    add(T('details_summary', generation, offspring_count(u.id), T('mode_name_' .. inheritance_mode())), COLOR_GREY) -- EN: "Generation: %s    Offspring: %d    Inheritanc..."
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
    add(T('details_rules', T('penalty_name_' .. penalty_mode), on_off_screen(defects_on()), on_off_screen(prime_on())), COLOR_GREY) -- EN: "Rules: inbreeding penalty %s, defect genes %s..."
    nl() nl()

    -- attribute table. knowledge: 0 = levels only (as the game describes the
    -- animal), 1 = exact values, 2 = values and genes
    local knowledge = knowledge_level()
    local show_values = knowledge >= 1
    local show_genes = knowledge >= 2
    details_show_genes = show_genes
    local gene_width = gene_view == 'pairs' and 3 * GENE_PAIRS or 2 * GENE_PAIRS + 1
    if show_genes then
        add(pad(T('col_attribute'), 19) .. rpad(T('col_now'), 6) .. rpad(T('col_genetic'), 7) .. '  '
            .. pad(T('col_genes'), gene_width) .. pad(T('col_level'), 11) -- EN: "Genes" | "Level"
            .. rpad(T('col_mother'), 7) .. rpad(T('col_father'), 7), COLOR_YELLOW) -- EN: "Mother" | "Father"
    elseif show_values then
        add(pad(T('col_attribute'), 19) .. rpad(T('col_now'), 6) .. '  ' .. pad(T('col_level'), 13)
            .. rpad(T('col_mother'), 7) .. rpad(T('col_father'), 7), COLOR_YELLOW) -- EN: "Mother" | "Father"
    else
        add(pad(T('col_attribute'), 20) .. pad(T('col_level'), 13) -- EN: "Attribute" | "Level"
            .. pad(T('col_mother'), 13) .. T('col_father'), COLOR_YELLOW) -- EN: "Mother" | "Father"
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
                    for _, v in ipairs({mother_value, father_value}) do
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
                    add(rpad(obj.value, 6), value_color(obj.value, r[3]))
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
                    if defect_pairs > 0 and obj.value <= r[6] then
                        add(pad(T('level_defect'), level_width), COLOR_RED) -- EN: "DEFECT"
                    else
                        local text, color = level_text(obj.value, r)
                        add(pad(text, level_width), color)
                    end
                    add(rpad(mother_value or '-', 7), mother_value and value_color(mother_value, r[3]) or COLOR_DARKGREY)
                    add(rpad(father_value or '-', 7), father_value and value_color(father_value, r[3]) or COLOR_DARKGREY)
                end
                nl()
            end
        end
    end
    group('group_physical', 'p', PHYSICAL)
    if soul_of(u) and mental_shown() then group('group_mental', 'm', MENTAL) end

    local rows = hidden_color_rows(u)
    if #rows > 0 then
        nl() add(T('details_hidden_colors'), COLOR_YELLOW) -- EN: "Carries hidden:"
        for i, row in ipairs(rows) do
            add((i > 1 and ', ' or '') .. row.part .. ' ') add(row.color, COLOR_LIGHTGREEN)
        end
        nl()
    end
    nl()

    -- notes and legend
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
    add(T('details_note_genes'), COLOR_DARKGREY) -- EN: "Gen. = heritable value, Now = current value (..."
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

local open_settings   -- defined in section 19
local open_language_picker   -- defined in section 19

DetailsWindow = defclass(DetailsWindow, widgets.Window)
DetailsWindow.ATTRS{
    resizable = true,
    unit_id = DEFAULT_NIL,
}

function DetailsWindow:init()
    self.history = {}   -- animals shown before, for the Back button
    -- the buttons sit side by side in the bottom line, each as wide as its
    -- text (key + ': ' + label), so translations may use longer words
    local x = 0
    -- the width matters: without it a button reaches to the right edge, and a
    -- click on a greyed-out button further right would land on it
    local function place(text_width)
        local frame = {b = 0, l = x, w = 3 + text_width}
        x = x + 3 + text_width + 3
        return frame
    end
    local mother, father = T('details_show_mother'), T('details_show_father') -- EN: "Show mother" | "Show father"
    local back, settings = T('details_back'), T('details_settings') -- EN: "Back" | "Settings"
    local genes = T('details_genes') -- EN: "Genes"
    local bars, pairs_ = T('details_genes_bars'), T('details_genes_pairs') -- EN: "bars" | "pairs"
    self:addviews{
        widgets.Label{view_id = 'name', frame = {t = 0, l = 0}, text = ''},
        widgets.Label{view_id = 'table', frame = {t = 2, l = 0, r = 0, b = 2}, auto_height = false, text = ''},
        -- greyed out while the parent is unknown or no longer in the world
        widgets.HotkeyLabel{frame = place(#mother), key = 'CUSTOM_M', label = mother,
            enabled = function() return self:parent_of('mother') ~= nil end,
            on_activate = function() self:jump_to('mother') end},
        widgets.HotkeyLabel{frame = place(#father), key = 'CUSTOM_F', label = father,
            enabled = function() return self:parent_of('father') ~= nil end,
            on_activate = function() self:jump_to('father') end},
        widgets.HotkeyLabel{frame = place(#back), key = 'CUSTOM_B', label = back,
            enabled = function() return #self.history > 0 end,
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
        widgets.HotkeyLabel{frame = place(#settings), key = 'CUSTOM_S', label = settings,
            on_activate = function()
                if details_screen then details_screen:dismiss() end
                open_settings()
            end},
    }
    self:show_unit(self.unit_id)
end

function DetailsWindow:show_unit(id)
    local u = df.unit.find(id)
    if not u then return end
    self.unit_id = id
    -- name, then the sex symbol like the game shows it
    local heading = {{text = dfhack.units.getReadableName(u), pen = COLOR_WHITE}}
    if dfhack.units.isMale(u) then
        table.insert(heading, {text = ' ' .. GLYPH.male, pen = COLOR_LIGHTCYAN})
    elseif dfhack.units.isFemale(u) then
        table.insert(heading, {text = ' ' .. GLYPH.female, pen = COLOR_LIGHTMAGENTA})
    end
    local ok_gelded, gelded = pcall(dfhack.units.isGelded, u)
    if ok_gelded and gelded then
        table.insert(heading, {text = T('unit_gelded'), pen = COLOR_GREY}) -- EN: "(gelded)"
    end
    self.subviews.name:setText(heading)
    genes_created = false
    local ok, text = pcall(details_text, u)
    self.subviews.table:setText(ok and text or {{text = T('error_prefix', tostring(text)), pen = COLOR_LIGHTRED}}) -- EN: "Error: %s"
    if genes_created then persist() end
end

-- Id of the shown animal's mother or father, if known and still in the world
function DetailsWindow:parent_of(which)
    local c = state.children[key(self.unit_id)]
    local parent_id = c and c[which]
    if parent_id and parent_id ~= -1 and df.unit.find(parent_id) then return parent_id end
end

function DetailsWindow:jump_to(which)
    local parent_id = self:parent_of(which)
    if parent_id then
        table.insert(self.history, self.unit_id)
        self:show_unit(parent_id)
        if view_sheets.open then view_sheets.active_id = parent_id end
    end
end

-- Back to the animal shown before the last "Show mother/father"
function DetailsWindow:go_back()
    while #self.history > 0 do
        local id = table.remove(self.history)
        if df.unit.find(id) then
            self:show_unit(id)
            if view_sheets.open then view_sheets.active_id = id end
            return
        end
    end
end

-- defocusable = false: the window keeps the keyboard focus when the player
-- clicks outside it (the click still reaches the game). Otherwise the mouse
-- click on the overlay button that opens it can take the focus away, and Esc
-- would go to the game instead of closing the window.
DetailsScreen = defclass(DetailsScreen, gui.ZScreen)
DetailsScreen.ATTRS{focus_path = 'bloodlines/details', defocusable = false, unit_id = DEFAULT_NIL}

function DetailsScreen:init()
    self:addviews{DetailsWindow{unit_id = self.unit_id, frame_title = T('details_title'), -- EN: "Breeding details"
        frame = window_frame(82, 49, 44)}}
end

function DetailsScreen:onDismiss()
    details_screen = nil
end

-- Global, so that a later console command can close the open window
local function open_details(u)
    if details_screen then details_screen:dismiss() end
    details_screen = DetailsScreen{unit_id = u.id}:show()
end

-- Button next to the portrait (only shown while the window is allowed)
DetailsButtonOverlay = defclass(DetailsButtonOverlay, overlay.OverlayWidget)
DetailsButtonOverlay.ATTRS{
    desc = T('overlay_details_button_desc'), -- EN: "Bloodlines: button on the unit sheet that ope..."
    default_pos = {x = -40, y = 10},
    default_enabled = true,
    version = 1,
    viewscreens = {'dwarfmode/ViewSheets/UNIT'},
    frame = {w = 46, h = 1},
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
    }
end

function DetailsButtonOverlay:onRenderBody(dc)
    local u = df.unit.find(view_sheets.active_id)
    self.subviews.button.visible = (details_mode() ~= 'off' and u and is_tracked(u)) and true or false
    DetailsButtonOverlay.super.onRenderBody(self, dc)
end

-- right of the portrait, below the name
function DetailsButtonOverlay:overlay_onupdate()
    anchor_to_tabs(self, -5, 11)
end

OVERLAY_WIDGETS = {
    parents = ParentsOverlay,
    hidden_colors = HiddenColorsOverlay,
    details_button = DetailsButtonOverlay,
}

-------------------------------------------------------------------------------
-- 19. Settings window (Ctrl+Shift+B)

local function set_setting(field, value)
    state[field] = value
    if field == 'details' then set_details_key(value ~= 'off') end
    if field == 'enabled' and value then start_loop() end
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
    local views = {}
    local row = 0
    -- a setting with its help text below
    local function entry(widget, help)
        widget.frame = {t = row, l = 0}
        table.insert(views, widget)
        local lines = wrap_lines(help, HELP_WIDTH)
        table.insert(views, widgets.Label{frame = {t = row + 1, l = 4}, text = wrapped(help, HELP_WIDTH, COLOR_GREY)})
        row = row + #lines + 2
    end
    -- the value a new fortress starts with, marked "(default)" in the options
    local defaults = {enabled = true, mode = DEFAULTS.mode, defekte = DEFAULTS.defects,
        supergene = DEFAULTS.prime, inzucht = DEFAULTS.inbreeding, namen = DEFAULTS.nicknames,
        show_mental = DEFAULTS.mental, relations = DEFAULTS.relations, details = DEFAULTS.details}
    local default_mark = ' ' .. T('set_default') -- EN: "(default)"
    -- after: optional function to run after the setting changed
    local function cycle(hotkey, label_key, options, initial, field, after)
        local marked = {}
        for i, o in ipairs(options) do
            marked[i] = {label = o.label .. (o.value == defaults[field] and default_mark or ''),
                value = o.value, pen = o.pen}
        end
        return widgets.CycleHotkeyLabel{key = hotkey, label = T(label_key), label_width = 22,
            options = marked, initial_option = initial,
            on_change = function(v)
                set_setting(field, v)
                if after then after() end
            end}
    end

    entry(cycle('CUSTOM_E', 'set_mod', on_off_options, state.enabled and true or false, 'enabled'),
        T('set_mod_help')) -- EN: "Records the father of every pregnancy and pas..."
    entry(cycle('CUSTOM_M', 'set_mode',
            {{label = T('set_mode_mendel'), value = 'mendel', pen = COLOR_YELLOW}, -- EN: "Mendel"
             {label = T('set_mode_blend'), value = 'blend', pen = COLOR_YELLOW}}, -- EN: "Blend"
            inheritance_mode(), 'mode'),
        T('set_mode_help')) -- EN: "Mendel: gene pairs, variety is kept, breeding..."
    entry(cycle('CUSTOM_D', 'set_defects', on_off_options, defects_on() and true or false, 'defekte'),
        T('set_defects_help', math.floor(DEFECT_PENALTY * 100 + 0.5))) -- EN: "Rare hidden genes. Two in a pair lower the at..."
    entry(cycle('CUSTOM_P', 'set_prime', on_off_options, prime_on() and true or false, 'supergene'),
        T('set_prime_help', math.floor(PRIME_CARRIER_BONUS * 100 + 0.5), math.floor(PRIME_BONUS * 100 + 0.5))) -- EN: "Very rare hidden genes. Carriers +%d %%, two..."
    entry(cycle('CUSTOM_I', 'set_inbreeding',
            {{label = T('off'), value = 'off', pen = COLOR_LIGHTGREEN}, -- EN: "Off"
             {label = T('set_inbreeding_mild'), value = 'mild', pen = COLOR_YELLOW}, -- EN: "Mild"
             {label = T('set_inbreeding_strong'), value = 'strong', pen = COLOR_LIGHTRED}}, -- EN: "Strong"
            inbreeding_mode(), 'inzucht'),
        T('set_inbreeding_help')) -- EN: "Extra penalty on top of the genes: lowers Tou..."
    entry(cycle('CUSTOM_N', 'set_nicknames', on_off_options, nicknames_on() and true or false, 'namen'),
        T('set_nicknames_help')) -- EN: "Young of fortress animals get a nickname like..."
    -- button in the blank line after the nickname help; its result goes into
    -- the blank line below, which separates it from the next setting
    table.insert(views, widgets.HotkeyLabel{frame = {t = row - 1, l = 4}, key = 'CUSTOM_A',
        label = T('set_nicknames_apply'), -- EN: "Name earlier young now"
        on_activate = function() self:apply_nicknames() end})
    local apply_width = 3 + #T('set_nicknames_apply') -- EN: "Name earlier young now"
    table.insert(views, widgets.HotkeyLabel{frame = {t = row - 1, l = 4 + apply_width + 3}, key = 'CUSTOM_X',
        label = T('set_nicknames_remove'), -- EN: "Remove the mod's nicknames"
        on_activate = function() self:clear_nicknames() end})
    table.insert(views, widgets.Label{view_id = 'nickname_result', frame = {t = row, l = 4, r = 0, h = 1},
        auto_height = false, text = ''})
    row = row + 1
    entry(cycle('CUSTOM_T', 'set_mental', on_off_options, mental_shown() and true or false, 'show_mental'),
        T('set_mental_help')) -- EN: "Willpower, focus etc. in the window and annou..."
    entry(cycle('CUSTOM_R', 'set_relations', on_off_options,
            setting('relations', DEFAULTS.relations) and true or false, 'relations'),
        T('set_relations_help')) -- EN: "Parents and young on the game's Relations tab..."
    local details = cycle('CUSTOM_W', 'set_details',
        {{label = T('off'), value = 'off', pen = COLOR_LIGHTRED}, -- EN: "Off"
         {label = T('set_details_skill'), value = 'skill', pen = COLOR_LIGHTGREEN}, -- EN: "Skilled keeper"
         {label = T('set_details_always'), value = 'always', pen = COLOR_YELLOW}}, -- EN: "Always"
        details_mode(), 'details', function() self:update_info() end)
    entry(details, T('set_details_help', skill_name(SKILL_FOR_VALUES), skill_name(SKILL_FOR_GENES))) -- EN: "Exact values of an animal (Ctrl+Shift+Z on it..."
    -- best keeper in the blank line after the help; a second line in case the
    -- text wraps, which otherwise stays the blank line before the statistics
    table.insert(views, widgets.Label{view_id = 'keeper', frame = {t = row - 1, l = 4, r = 0, h = 2},
        auto_height = false, text = ''})
    row = row + 1
    -- statistics on the left (room for 4- and 5-digit numbers), language from
    -- a fixed column, so that longer language names have room to the right
    table.insert(views, widgets.Label{view_id = 'stats', frame = {t = row, l = 0, w = 48, h = 1}, text = ''})
    -- language of the mod's texts, right of the statistics: opens a small
    -- window with all languages
    local language_label = T('set_language') -- EN: "Language"
    local _, language_name = load_strings(active_language)
    language_name = to_cp437(language_name or active_language)
    table.insert(views, widgets.Label{frame = {t = row, l = 50, w = 3 + #language_label + 1 + #language_name},
        text = {{key = 'CUSTOM_L', key_sep = ': ', text = language_label .. ' ', on_activate = open_language_picker},
                {text = language_name, pen = COLOR_YELLOW}},
        on_click = open_language_picker})
    table.insert(views, widgets.Label{frame = {b = 0, l = 0}, text = {
        {text = T('set_footer', VERSION), pen = COLOR_GREY}, -- EN: "Bloodlines %s, saved per fortress."
        {text = T('set_footer_key'), pen = COLOR_LIGHTGREEN}, -- EN: "Ctrl+Shift+B"
        {text = T('set_footer_end'), pen = COLOR_GREY}}}) -- EN: "opens this window."
    self:addviews(views)
    self:update_info()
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

function SettingsWindow:clear_nicknames()
    local ok, removed = pcall(remove_nicknames)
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
        result:setText({{text = named > 0 and T('set_nicknames_done', litters, named) -- EN: "%d litter(s) found, %d young named."
            or T('set_nicknames_none'), pen = COLOR_LIGHTCYAN}}) -- EN: "No unnamed young found."
    else
        result:setText({{text = T('error_prefix', tostring(named)), pen = COLOR_LIGHTRED}}) -- EN: "Error: %s"
    end
end

SettingsScreen = defclass(SettingsScreen, gui.ZScreen)
SettingsScreen.ATTRS{focus_path = 'bloodlines/settings', defocusable = false}   -- see DetailsScreen

function SettingsScreen:init()
    self:addviews{SettingsWindow{frame_title = T('settings_title'), frame = window_frame(80, 46, 40)}} -- EN: "Breeding settings"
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
        table.insert(views, widgets.HotkeyLabel{frame = {t = i - 1, l = 0},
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

-------------------------------------------------------------------------------
-- 20. Command line

if dfhack_flags.module then return end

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
    if not was_enabled then print(TC('cmd_enabled')) end -- EN: "bloodlines enabled."
elseif cmd == 'disable' then
    state.enabled = false
    persist()
    print(TC('cmd_disabled')) -- EN: "bloodlines disabled."
elseif cmd == 'info' then
    show_info()
elseif cmd == 'list' then
    show_list()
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
elseif cmd == 'nicknames' then
    local value = args[2]
    if value == 'on' or value == 'off' then
        state.namen = (value == 'on')
        persist()
        print(TC('nicknames_set', value)) -- EN: "bloodlines: automatic nicknames %s."
    elseif value == 'apply' then
        local named, litters = backfill_nicknames()
        persist()
        print(TC('nicknames_applied', litters, named)) -- EN: "bloodlines: %d earlier litter(s) reconstructe..."
    elseif value == 'remove' then
        print(TC('nicknames_removed', remove_nicknames())) -- EN: "bloodlines: %d nickname(s) removed."
    elseif value == nil then
        print(TC('nicknames_state', on_off(nicknames_on()))) -- EN: "bloodlines: automatic nicknames are %s."
    else
        qerror(TC('nicknames_usage')) -- EN: "Usage: bloodlines nicknames [on|off|apply|rem..."
    end
else
    local pregnancies, children = count_records()
    print(TC('cmd_status', VERSION, -- EN: "Bloodlines %s is %s. Inheritance: %s, pedigre..."
        state.enabled and TC('cmd_status_enabled') or TC('cmd_status_disabled'), -- EN: "enabled" | "disabled"
        inheritance_mode(), inbreeding_mode(), on_off(defects_on()), on_off(prime_on())))
    print(TC('cmd_status2', on_off(nicknames_on()), pregnancies, children)) -- EN: "Nicknames: %s. Tracked pregnancies: %d, recor..."
end
