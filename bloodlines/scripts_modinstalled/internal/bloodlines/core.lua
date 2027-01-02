-- Bloodlines: constants, texts and translations, saved state, settings, attributes (sections 1-5)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 1. Tunable constants

-- Which creatures are tracked: true = animals only, false = also dwarves and
-- other intelligent creatures.
local ANIMALS_ONLY = true

-- Value limits: 'species' = the range of the species from the raws,
-- 'absolute' = DF's absolute range 0..5000.
local LIMIT = 'species'

-- Defaults for new fortresses (each can be changed per fortress in game).
DEFAULTS = {
    mode       = 'mendel',  -- 'mendel' (gene pairs) or 'blend' (parents' average)
    details    = 'skill',   -- details window: 'off', 'skill' or 'always'
    inbreeding = 'off',     -- pedigree penalty: 'off', 'mild' or 'strong'
    defects    = true,      -- recessive defect genes (Mendel only)
    prime      = true,      -- recessive prime genes (Mendel only)
    nicknames  = false,     -- old on/off setting, read when nick_mode is unset
    nick_mode  = 'programme', -- nicknames like "G3 B4": 'all', 'programme' (species in the breeding programme) or 'off'
    name_style = 'list',    -- nicknames from the name lists ('list') or generation codes like "G3 B4" ('gen')
    name_fallback = 'all',  -- a species' own names used up: 'all' (the list for all species) or 'species' (numbered own names)
    mental     = false,     -- mental attributes in the details window (and birth announcements)
    relations  = true,      -- register bred animals as historical figures (Relations tab)
    protect_eggs = true,    -- forbid newly laid fertile eggs (dwarves haul them away otherwise)
    announce_follow = true, -- a click on a birth announcement jumps to where the animal is now
    hunger_alarm = 'pause', -- grazers going hungry: 'off', 'on' (announcements) or 'pause' (and pause once one starves)
    sheet_follow = true,    -- the game's unit sheet shows the animal the details window switched to
    camera_follow = true,   -- the map centres on the animal the details window switched to
    catalog    = 'skill',   -- colour catalogue: all colours and rarity 'skill' (Expert keeper) or 'always'
    size_genes = true,      -- size is inherited through gene pairs (Mendel only)
    gigantism  = true,      -- giant and stunting genes in the size genes
    giant_species = true,   -- gigantism also for giant species (GIANT_*), with half steps
    metabolism = true,      -- heritable metabolism: fat target, food need, fat modifies Agility/Endurance
    wool = true,            -- heritable wool growth and yield; two defect pairs make an animal hairless
    fertility = true,       -- heritable litter and clutch size; two defect pairs make an animal infertile
    coat = true,            -- hair, feathers and scales are inherited (Mendel only)
    character = true,       -- the character is inherited (five traits with gene pairs, Mendel only)
    bonus = true,           -- braver males or females in some species, mothers with young are braver
    character_wild = true,  -- animals that are not the fort's get the nature of their species: hunters brave, prey timid
    all_facets = false,     -- every facet of the personality on the Character page
    pop_cap = 50,           -- adults per species: 50 is DF's own cap; above it the mod makes the conceptions
}

-- Blend inheritance
local SPREAD          = 0.03   -- normal deviation from the parents' average (+-3 %)
MUTATION_CHANCE = 0.02   -- chance per attribute of a large mutation (2 %)
MUTATION_MIN    = 0.10   -- a large mutation changes the value by at least 10 % ...
MUTATION_MAX    = 0.25   -- ... and at most 25 %, up or down

-- Mendel inheritance
GENE_PAIRS             = 5       -- gene pairs per attribute (all strong = species maximum)
GENE_FLIP_CHANCE       = 0.005   -- chance per gene to flip strong/weak when passed on
FOUNDER_DEFECT_CHANCE  = 0.03    -- founders: chance per weak gene to be a defect gene
DEFECT_MUTATION_CHANCE = 0.001   -- chance per gene and generation to become a defect gene
DEFECT_PENALTY         = 0.35    -- expressed defect (both genes of a pair): -35 %
PRIME_MUTATION_CHANCE  = 0.0002  -- chance per gene and generation to become a prime gene
PRIME_CARRIER_BONUS    = 0.02    -- a single prime gene: +2 % (barely noticeable)
PRIME_BONUS            = 0.35    -- expressed prime gene (both genes of a pair): +35 %,
                                       -- may exceed the species maximum (up to 5000)

-- Pedigree inbreeding penalty: fitness attributes lose
-- inbreeding coefficient * factor (full siblings have a coefficient of 25 %).
INBREEDING_FACTOR = {mild = 0.4, strong = 0.8}
FITNESS = {'TOUGHNESS', 'RECUPERATION', 'DISEASE_RESISTANCE', 'ENDURANCE'}
SICKLY_COI = 0.125   -- from this coefficient on, a penalised young is announced as sickly

-- Details window: skill levels of the best animal trainer or caretaker
SKILL_FOR_VALUES = 5   -- Proficient: exact values and the parents' values
SKILL_FOR_GENES  = 8   -- Expert: also the genes (hidden defect and prime genes)

-- Fortress-bred animals and their parents become historical figures, so the
-- game's own Relations tab shows their family. DFHack has no official function
-- for this, so the mod builds the records itself (see link_family). false
-- turns it off completely; players can also turn it off per fortress.
local CREATE_HISTFIGS = true

-- Timing and distances
POLL_TICKS      = 25       -- how often the main loop runs (game ticks)
NEARBY_RANGE    = 2        -- fallback father search: males within this many tiles
TICKS_PER_YEAR  = 403200
LITTER_WINDOW   = 3600     -- young born this close together (3 days) form one litter
EGG_RANGE       = 2        -- a hatchling must appear this close to its egg (tiles)
EGG_GRACE_TICKS = 3000     -- how long a vanished egg can still be matched to a hatchling

-- Gene alphabet used in the saved genotype strings
STRONG, WEAK, DEFECT, PRIME = '1', '0', 'd', 's'

-- CP437 glyphs drawn in the details window
GLYPH = {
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

CONFIG_FILE = 'dfhack-config/bloodlines.json'
local STRINGS_PREFIX = 'internal/bloodlines/strings_'

function load_strings(code)
    local ok, mod = pcall(reqscript, STRINGS_PREFIX .. code)
    if ok and type(mod.STRINGS) == 'table' then return mod.STRINGS, mod.LANGUAGE_NAME end
end

ENGLISH = load_strings('en')
if not ENGLISH then error('bloodlines: ' .. STRINGS_PREFIX .. 'en.lua is missing or broken') end

active_strings, active_language = ENGLISH, 'en'

-- Read once per run of the script: the herd book asks for the star names
-- many times per refresh. Every change goes through this table, too.
config_cache = nil
function read_config()
    if not config_cache then
        local ok, cfg = pcall(json.decode_file, CONFIG_FILE)
        config_cache = (ok and type(cfg) == 'table') and cfg or {}
    end
    return config_cache
end

-- Language codes of all strings_*.lua files next to strings_en.lua
function available_languages()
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
function set_language(code, save)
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
gene_view = read_config().gene_view == 'pairs' and 'pairs' or 'bars'

function set_gene_view(view)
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
to_cp437 = dfhack.utf2df or function(s) return s end
-- The DFHack console expects UTF-8: names read from the game go through this
-- before they are printed.
to_console = dfhack.df2console or function(s) return s end

-- Text for the game screen
function T(key, ...)
    return format_text(to_cp437(lookup(key)), ...)
end

-- Text for the DFHack console
function TC(key, ...)
    return format_text(lookup(key), ...)
end

-- A number with a fixed count of decimals and the language's decimal point.
-- (string.format('%.1f') would use the system's locale, e.g. a comma on German Windows.)
function decimal(x, digits)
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

-- Bump when the meaning of saved data changes; see migrate_state().
-- 2 (after 1.4.1): text is saved as UTF-8. The game's text (names, typed
--   notes) is CP437, one byte per character. Up to format 1 it was saved as
--   it is, and DFHack's save file writer, which expects UTF-8, replaced every
--   special character together with the character after it ("Nun\151r",
--   Nunur with a grave accent, came back as "Nun\215\178"). A text that
--   ended in a special character lost its closing quote, which made the
--   whole saved data of the fortress unreadable.
SAVE_FORMAT = 2

function default_state()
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
        namen = nil,       -- nicknames of versions up to 1.2: true | false (read when nick_mode is nil)
        nick_mode = nil,   -- nicknames: 'all' | 'programme' | 'off'
        -- programme: [creature_id] = true for species in the breeding programme
        -- pasture_species: [zone id] = {[creature_id] = true}: species a pasture was marked for
        -- pasture_roles: [zone id] = 'm' | 'f' | 'b' (male, female, breeding pasture)
        -- auto_sort: [creature_id] = true: young are put on the sex pastures at birth
        -- cap_arten: [creature_id] = own cap of a species (nil: the setting obergrenze)
        -- nest_away: [nest box id] = tick the brooding mother was first seen on another pasture
        -- grass_hist: [zone id] = daily grass measurements of a pasture with grazers (section 19)
        -- wild_hold: [unit_id] = RevertWildTimer held while she broods (section 7d)
        -- mod_pasture: [unit id] = zone id the mod put the animal on (others are never moved)
        show_mental = nil, -- mental attributes in the details window: true | false
        relations = nil,   -- historical figures for the Relations tab: true | false
        protect_eggs = nil, -- forbid newly laid fertile eggs: true | false
        announce_follow = nil, -- birth announcements jump to where the animal is now: true | false
        hunger_alarm = nil, -- grazers going hungry: 'off' | 'on' | 'pause'
        -- hunger_warned: [unit_id] = 1 hungry / 2 starving, announced (section 12)
        sheet_follow = nil,  -- unit sheet follows the details window: true | false
        camera_follow = nil, -- map centres on the animal of the details window: true | false
        catalog = nil,     -- colour catalogue shows every colour and rarity: 'skill' | 'always'
        groesse = nil,     -- size genetics: true | false
        riesen = nil,      -- giant and stunting genes: true | false
        riesen_arten = nil, -- gigantism in giant species: true | false
        stoffwechsel = nil, -- metabolism and fat: true | false
        -- fett_mod: [unit_id] = {a, e, r, d, t} percent the fat currently adds to
        --   Agility, Endurance, Recuperation, Disease resistance, Toughness (see
        --   FAT_ATTRS; taken back when the setting is switched off)
        fett_mod = {},
        -- meta_tag: game day of the last daily update
        -- day_step: next part of it to run (see DAILY_STEPS), nil = all done
        wolle = nil,       -- wool genes: true | false
        -- wolle_acc: [unit_id] = wool growth carried over (thousandths of a length unit)
        wolle_acc = {},
        -- kahl: [unit_id] = true while the mod keeps the animal hairless
        kahl = {},
        fruchtbar = nil,   -- fertility genes: true | false
        wesen = nil,       -- inherited character: true | false
        wesen_wild = nil,  -- nature of the species for wild animals: true | false
        mut_extra = nil,   -- braver sexes and mothers: true | false
        -- mut: [unit_id] = {g, m} points of courage and nerves added for the sex and for a mother (section 7k)
        mut = {},
        show_facets = nil, -- all facets on the Character page: true | false
        -- wesen_rest: [unit_id] = facets without genes of an animal that has mated (see keep_character)
        wesen_rest = {},
        fell = nil,        -- inherited hair, feathers and scales: true | false
        -- vlies: [unit_id] = length of the wool of an animal that is no wool animal (section 7j)
        vlies = {},
        -- wollarten: [creature id] = true, species whose hair is called wool here
        wollarten = {},
        -- vlies_stueck: [item_id] = {race, n = threads left, m = bare parts} shorn pieces of such wool
        vlies_stueck = {},
        -- kindheit: [unit_id] = childhood of a young animal, and what came of it (section 7i)
        kindheit = {},
        -- geworfen: [unit_id] = day of her last birth (possible foster mothers)
        geworfen = {},
        -- fehl: [unit_id] = {n = failed matings, p = last partner, t = tick}
        --   conceptions the mod ended because a parent is infertile
        fehl = {},
        -- merkmale: [unit_id] = {size = '1010011010'} genes of the traits, same
        --   alphabet as `gen` (in the size genes PRIME = giant, DEFECT = stunting gene)
        merkmale = {},
        -- herkunft: [unit_id] = 'wild' | 'gekauft' (wild-caught / bought), set once
        herkunft = {},
        -- gesehen: [unit_id] = 'w' (seen wild) | 'h' (seen as caravan goods),
        --   animals watched for their origin until they are tame and the fort's
        gesehen = {},
        -- frisch: [unit_id] = {n = litters that got the fresh blood bonus, w = last litter key}
        frisch = {},
        -- meldungen: {{r = report id, u = unit id}, ...} newest last: birth
        --   announcements linked to their animal (see section 12)
        meldungen = {},
        -- favoriten: [unit_id] = star colour (1..15, a COLOR_ value), see section 18
        favoriten = {},
        -- notizen: [unit_id] = short note typed by the player (CP437)
        notizen = {},
        -- paare: {{w = female id, m = male id}, ...} breeding pairs planned by the player
        paare = {},
        -- paare_weg: removed pairs {w, m, pos} for undo, newest last (max. 10)
        paare_weg = {},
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
function fill_missing_fields(s)
    for k, v in pairs(default_state()) do
        if s[k] == nil then s[k] = v end
    end
end

-- Convert data written by older versions. Runs on every load; each step only
-- touches data in the old form, so running it twice changes nothing.
function migrate_state(s)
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
    -- development builds of 1.3.0 saved the wool growth carried over as
    -- `wolle`, which is the wool setting now (wolle_acc holds the growth)
    if type(s.wolle) == 'table' then s.wolle = nil end

    -- format 1 saved CP437 text as it is and got it back damaged
    if (tonumber(s.format) or 0) < 2 then pcall(heal_damaged_names, s) end

    -- data from a newer version keeps its format number (see load_state)
    if not (tonumber(s.format) and s.format > SAVE_FORMAT) then s.format = SAVE_FORMAT end
end

-- What the save did to a CP437 text up to format 1: a byte from 128 on was
-- read as the start of a two-byte UTF-8 character, together with the byte
-- after it. Returns nil for a text it would have broken altogether.
function damaged_by_save(text)
    if not text:find('[\128-\255]') then return text end
    local out, i = {}, 1
    while i <= #text do
        local b = text:byte(i)
        if b < 128 then
            out[#out + 1] = string.char(b)
            i = i + 1
        else
            local nxt = text:byte(i + 1)
            if b >= 0xE0 or not nxt then return nil end
            local cp = ((b & 0x1F) << 6) | (nxt & 0x3F)
            out[#out + 1] = utf8.char(cp < 0x80 and 0xFFFD or cp)
            i = i + 2
        end
    end
    return table.concat(out)
end

-- Format 1 -> 2: names the save damaged are put right where the game still
-- has the real one: the nickname of a founder or a young (so the mod knows
-- its own name again) and the names of parents that are still on the map. Other damaged
-- text (parents that are gone, notes) cannot be restored.
function heal_damaged_names(s)
    local healed = 0
    local function real_text(saved, now_text)
        if type(saved) ~= 'string' or not saved:find('[\128-\255]') or type(now_text) ~= 'string' then return nil end
        if now_text ~= saved and damaged_by_save(now_text) == saved then return now_text end
    end
    for id, rec in pairs(s.founder_nicks or {}) do
        local u = df.unit.find(tonumber(id))
        local real = u and real_text(rec.nick, u.name.nickname)
        if real then rec.nick, healed = real, healed + 1 end
    end
    for id, rec in pairs(s.children or {}) do
        -- the young's own name from the lists
        local own = type(rec.nick) == 'string' and rec.nick:find('[\128-\255]') and df.unit.find(tonumber(id))
        local own_name = own and real_text(rec.nick, own.name.nickname)
        if own_name then rec.nick, healed = own_name, healed + 1 end
        for field, parent in pairs({mname = rec.mother, fname = rec.father}) do
            local saved = rec[field]
            if type(saved) == 'string' and saved:find('[\128-\255]') then
                local u = parent and parent ~= -1 and df.unit.find(parent)
                local real = u and real_text(saved, dfhack.units.getReadableName(u))
                if real then rec[field], healed = real, healed + 1 end
            end
        end
    end
    if healed > 0 then big_changed('children') end
    return healed
end

-- Text read from a save of format 2 on is UTF-8: back to the game's CP437
function text_from_save(t, depth)
    depth = depth or 1
    if depth > 12 or not dfhack.utf2df then return end
    for k, v in pairs(t) do
        if type(v) == 'table' then
            text_from_save(v, depth + 1)
        elseif type(v) == 'string' and v:find('[\128-\255]') then
            t[k] = dfhack.utf2df(v)
        end
    end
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

-- Saving. The saved text is plain JSON, the same that saveSiteData would
-- write, so every version reads it. DFHack's general JSON encoder needed
-- 270 ms for a fortress with 1,000 animals (1.3 MB), and the mod saves after
-- every birth and once a game day: a visible stutter. Two things keep a save
-- short:
-- - fast_json() below writes the shapes the state really has (tables with
--   text keys, lists, text, whole numbers, true/false) and leaves anything
--   else to DFHack's encoder (returns nil).
-- - The genes, heritable values, trait genes and young make up nearly all
--   of the data. Their JSON is kept per animal between saves. A new or
--   replaced record is noticed by itself; a record changed in place needs
--   big_changed(name, id), or big_changed(name) for the whole table.
-- (Globals: the main chunk is at Lua's limit of local variables.)
BIG_TABLES = {gen = true, erb = true, children = true, merkmale = true, kindheit = true}
big_json = {}   -- [name] = {ref = the table, refs = {[id] = record encoded}, texts = {[id] = '"id":JSON'}, n = records, text = all of it}
function big_changed(name, id)
    if not name then
        big_json = {}
    elseif not id then
        big_json[name] = nil
    elseif big_json[name] then
        big_json[name].refs[id] = nil
        big_json[name].text = nil
    end
end

-- JSON of a big table. Whether a record was added, replaced or removed is
-- seen by comparing the records themselves, which costs far less than
-- encoding them.
function big_text(name, t)
    local c = big_json[name]
    if not c or c.ref ~= t then
        c = {ref = t, refs = {}, texts = {}, n = 0}
        big_json[name] = c
    end
    local refs, texts = c.refs, c.texts
    local n, fresh = 0, false
    for id, rec in pairs(t) do
        n = n + 1
        if refs[id] ~= rec then
            refs[id], texts[id] = rec, json_of(tostring(id)) .. ':' .. json_of(rec)
            fresh = true
        end
    end
    if c.text and not fresh and n == c.n then return c.text end
    local parts, i = {}, 0
    for id in pairs(t) do
        i = i + 1
        parts[i] = texts[id]
    end
    -- records that are gone from the table
    for id in pairs(refs) do
        if t[id] == nil then refs[id], texts[id] = nil, nil end
    end
    c.n = n
    c.text = n == 0 and '[]' or '{' .. table.concat(parts, ',') .. '}'
    return c.text
end

-- JSON text of a value, or nil if it holds something this encoder leaves to
-- DFHack's (a fraction, a list with gaps, a table with mixed or number keys)
do
    local find, gsub, format, byte, mtype = string.find, string.gsub, string.format, string.byte, math.type
    local function escape(c) return format('\\u%04x', byte(c)) end
    -- control characters, quote and backslash are escaped; text with special
    -- characters is written as UTF-8 (see SAVE_FORMAT 2). The classes list
    -- the bytes themselves: %c depends on the system's language settings.
    local function text_of(s)
        if find(s, '[\0-\31\127"\\\128-\255]') then
            if dfhack.df2utf and find(s, '[\128-\255]') then s = dfhack.df2utf(s) end
            s = gsub(s, '[\0-\31\127"\\]', escape)
        end
        return '"' .. s .. '"'
    end
    local put
    function put(v, out, n, depth)
        local t = type(v)
        if t == 'string' then
            out[n + 1] = text_of(v)
            return n + 1
        elseif t == 'number' then
            if mtype(v) ~= 'integer' then return nil end
            out[n + 1] = format('%d', v)
            return n + 1
        elseif t == 'boolean' then
            out[n + 1] = v and 'true' or 'false'
            return n + 1
        elseif t ~= 'table' or depth > 12 then
            return nil
        end
        local len = #v
        if len > 0 then
            local count = 0
            for _ in pairs(v) do count = count + 1 end
            if count ~= len then return nil end
            out[n + 1] = '['
            n = n + 1
            for i = 1, len do
                if i > 1 then out[n + 1] = ','; n = n + 1 end
                n = put(v[i], out, n, depth + 1)
                if not n then return nil end
            end
            out[n + 1] = ']'
            return n + 1
        end
        if next(v) == nil then
            out[n + 1] = '[]'   -- as DFHack's encoder writes an empty table
            return n + 1
        end
        out[n + 1] = '{'
        n = n + 1
        local first = true
        for k, x in pairs(v) do
            if type(k) ~= 'string' then return nil end
            out[n + 1] = first and (text_of(k) .. ':') or (',' .. text_of(k) .. ':')
            n = n + 1
            first = false
            n = put(x, out, n, depth + 1)
            if not n then return nil end
        end
        out[n + 1] = '}'
        return n + 1
    end
    function fast_json(v)
        local out = {}
        local n = put(v, out, 0, 1)
        return n and table.concat(out, '', 1, n) or nil
    end
end

-- JSON of one value of the state: the fast encoder, else DFHack's (which
-- cannot write fractions safely, so they are rounded first)
function json_of(v)
    local text = fast_json(v)
    if text then return text end
    if type(v) == 'table' then
        round_floats(v, 1)
    elseif math.type(v) == 'float' then
        v = math.tointeger(v) or math.floor(v + 0.5)
    end
    -- usually it was only a fraction, and the fast encoder takes it now
    return fast_json(v) or json.encode(v, {pretty = false})
end

function encode_state()
    local parts = {}
    for k, v in pairs(state) do
        local text
        if BIG_TABLES[k] and type(v) == 'table' then
            text = big_text(k, v)
        else
            if math.type(v) == 'float' then
                v = math.tointeger(v) or math.floor(v + 0.5)
                state[k] = v
            end
            text = json_of(v)
        end
        parts[#parts + 1] = json_of(tostring(k)) .. ':' .. text
    end
    return '{' .. table.concat(parts, ',') .. '}'
end

-- persist_wanted: something changed that the next save of the main loop
-- must write (see request_persist)
persist_wanted = false
function persist()
    if save_blocked then return end
    persist_wanted = false
    data_version = data_version + 1
    if in_arena() then return end   -- no site to save to: the arena keeps its data in memory
    if dfhack.persistent.saveSiteDataString then
        dfhack.persistent.saveSiteDataString(GLOBAL_KEY, encode_state())
    else
        round_floats(state, 0)
        dfhack.persistent.saveSiteData(GLOBAL_KEY, state)
    end
end

-- For changes made in the middle of a scan of the main loop: the scan saves
-- once at its end instead of once per young animal (a birth saved up to
-- three times, each with all genes encoded anew)
function request_persist()
    persist_wanted = true
end

local BACKUP_KEY = GLOBAL_KEY .. '_unreadable'

-- Reads the saved state of the current fortress.
-- Returns the data (nil for a fortress without data) and, if something went
-- wrong, 'backed_up' or 'unreadable'.
function read_saved_state()
    if in_arena() then return nil end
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

-- "1 day" / "3 days"; dative: the German form after "seit" and "in"
-- ("seit 3 Tagen"), otherwise "noch 3 Tage"
function day_count(n, dative)
    if n == 1 then return T(dative and 'day_one_dat' or 'day_one') end
    return T(dative and 'days_dat' or 'days_n', n)
end

-- animals per species from which no animal conceives (see section 7g):
-- the species' own cap (herd book, click on All/cap), else the setting
function species_cap(race)
    local own = race and species_cap_own(race)
    return own or tonumber(state.obergrenze) or DEFAULTS.pop_cap
end

-- the species' own cap, or nil when it follows the setting
function species_cap_own(race)
    local t = race_token(race)
    return t and tonumber((state.cap_arten or {})[t]) or nil
end

function set_species_cap(race, cap)
    local t = race_token(race)
    if not t then return end
    state.cap_arten = state.cap_arten or {}
    state.cap_arten[t] = cap
end

function setting(field, default)
    local v = state[field]
    if v == nil then return default end
    return v
end

-- Automatic nicknames: 'all', 'programme' or 'off'. Versions up to 1.2 had
-- an on/off switch (namen); a fort that set it keeps its choice.
function nick_mode()
    local m = state.nick_mode
    if m == 'all' or m == 'programme' or m == 'off' then return m end
    if state.namen == true then return 'all' elseif state.namen == false then return 'off' end
    return DEFAULTS.nick_mode
end

-- Breeding programme: the species the player marked in the herd book
function race_token(race)
    local cr = df.global.world.raws.creatures.all[race]
    return cr and cr.creature_id
end

function in_programme(race)
    local t = race_token(race)
    return t ~= nil and (state.programme or {})[t] == true
end

function set_programme(race, on)
    local t = race_token(race)
    if not t then return end
    state.programme = state.programme or {}
    state.programme[t] = on or nil
end

-- Does a young of this species get an automatic nickname?
function nicknames_for(race)
    local m = nick_mode()
    return m == 'all' or (m == 'programme' and in_programme(race))
end

function inheritance_mode() return setting('mode', DEFAULTS.mode) end
function defects_on()       return setting('defekte', DEFAULTS.defects) end
function prime_on()         return setting('supergene', DEFAULTS.prime) end
local function nicknames_on()     return nick_mode() ~= 'off' end
function mental_shown()     return setting('show_mental', DEFAULTS.mental) end
function inbreeding_mode()  return setting('inzucht', DEFAULTS.inbreeding) end
function histfigs_on()      return CREATE_HISTFIGS and setting('relations', DEFAULTS.relations) end

function details_mode()
    if in_arena() then return 'always' end   -- no keepers there, and it is a laboratory
    local d = state.details
    if d == 'off' or d == 'skill' or d == 'always' then return d end
    return DEFAULTS.details
end

function on_off(v) return v and TC('on_lower') or TC('off_lower') end -- EN: "on" | "off"

function count_records()
    local pregnancies, children = 0, 0
    for _ in pairs(state.pregnancies) do pregnancies = pregnancies + 1 end
    for _ in pairs(state.children) do children = children + 1 end
    return pregnancies, children
end

-------------------------------------------------------------------------------
-- Small shared helpers

function now()
    return dfhack.world.ReadCurrentYear() * TICKS_PER_YEAR + dfhack.world.ReadCurrentTick()
end

-- The object testing arena is fortress mode to the game (gamemode DWARF), but
-- without a site: nothing can be saved there.
function in_arena()
    return dfhack.world ~= nil and dfhack.world.isArena ~= nil and dfhack.world.isArena()
end

-- State tables are keyed by strings (JSON objects have string keys)
function key(id) return tostring(id) end

function unit_label(u)
    if not u then return '?' end
    return to_console(('%s (#%d)'):format(dfhack.units.getReadableName(u), u.id))
end

-- Animals = everything that can neither speak nor learn (no dwarves, elves, ...)
local function is_animal(u)
    local flags = u.enemy.caste_flags
    return not (flags.CAN_SPEAK or flags.CAN_LEARN)
end

function is_tracked(u)
    return not ANIMALS_ONLY or is_animal(u)
end

-- method stored in the save -> text key
-- gene_multi: the genes matched several males, the closest of them was taken
local METHOD_KEYS = {gene = 'method_gene', gene_multi = 'method_gene_multi',
    nachbar = 'method_nearby', unbekannt = 'method_unknown'}
function by_genes(m) return m == 'gene' or m == 'gene_multi' end
function method_text(m) return METHOD_KEYS[m] and TC(METHOD_KEYS[m]) or tostring(m) end

-------------------------------------------------------------------------------
-- 5. Attributes and species ranges

PHYSICAL, MENTAL = {}, {}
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
function attr_name(a, console)
    local k = 'attr_' .. a
    if not ENGLISH[k] then return a end
    return console and TC(k) or T(k)
end

function soul_of(u)
    return u.status.current_soul
end

-- Attribute range of the species: 7 values, [0] = min, [3] = median, [6] = max.
-- kind: 'p' = physical, 'm' = mental
function att_range(race, caste, kind, att)
    local c = df.creature_raw.find(race).caste[caste]
    if kind == 'p' then return c.attributes.phys_att_range[att] end
    return c.attributes.ment_att_range[att]
end

-- Lowest and highest allowed value for a range (see LIMIT)
function value_bounds(r)
    if LIMIT == 'species' then return r[0], r[6] end
    return 0, 5000
end

-- Attribute object of a unit: has .value and .max_value
function attribute_of(u, kind, a)
    if kind == 'p' then return u.body.physical_attrs[a] end
    local soul = soul_of(u)
    return soul and soul.mental_attrs[a]
end

-- Writes a value and the matching maximum (same formula as DF:
-- start + max(start, median))
function set_attribute(obj, value, median)
    obj.value = value
    obj.max_value = math.min(5000, value + math.max(value, median))
end

-- Random numbers, used like math.random: roll() is a number from 0 up to but
-- not including 1, roll(n) a whole number from 1 to n, roll(a, b) from a to b.
-- Never math.random: nobody gives it a starting value, so after every start of
-- the game it repeats the same sequence, and with it the same inheritance.
local dice = nil
function roll(a, b)
    dice = dice or dfhack.random.new()   -- starts from the clock
    if not a then return dice:drandom() end
    if not b then a, b = 1, a end
    return a + dice:random(b - a + 1)
end

-- Triangular noise: values close to the base are the most likely
function with_spread(base)
    return base * (1 + (roll() + roll() - 1) * SPREAD)
end
