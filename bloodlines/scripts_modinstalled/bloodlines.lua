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
  bloodlines uninstall  before removing the mod: takes the fat modifiers off the
                        attributes, gives hairless animals their hair back and
                        switches metabolism, wool and the mod off for this fortress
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
local VERSION = '1.4.1'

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
    pop_cap = 50,           -- adults per species: 50 is DF's own cap; above it the mod makes the conceptions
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

-- Read once per run of the script: the herd book asks for the star names
-- many times per refresh. Every change goes through this table, too.
config_cache = nil
local function read_config()
    if not config_cache then
        local ok, cfg = pcall(json.decode_file, CONFIG_FILE)
        config_cache = (ok and type(cfg) == 'table') and cfg or {}
    end
    return config_cache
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

-- Bump when the meaning of saved data changes; see migrate_state().
-- 2 (after 1.4.1): text is saved as UTF-8. The game's text (names, typed
--   notes) is CP437, one byte per character. Up to format 1 it was saved as
--   it is, and DFHack's save file writer, which expects UTF-8, replaced every
--   special character together with the character after it ("Nun\151r",
--   Nunur with a grave accent, came back as "Nun\215\178"). A text that
--   ended in a special character lost its closing quote, which made the
--   whole saved data of the fortress unreadable.
local SAVE_FORMAT = 2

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
-- has the real one: a founder's nickname (so the mod knows its own name
-- again) and the names of parents that are still on the map. Other damaged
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
    for _, rec in pairs(s.children or {}) do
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
BIG_TABLES = {gen = true, erb = true, children = true, merkmale = true}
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
local function persist()
    if save_blocked then return end
    persist_wanted = false
    data_version = data_version + 1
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

local function setting(field, default)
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

local function inheritance_mode() return setting('mode', DEFAULTS.mode) end
local function defects_on()       return setting('defekte', DEFAULTS.defects) end
local function prime_on()         return setting('supergene', DEFAULTS.prime) end
local function nicknames_on()     return nick_mode() ~= 'off' end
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
-- parent, with small chances of mutation. defects/prime: whether defect and
-- prime genes can appear (nil = the fortress settings; traits have their own).
-- rates: optional factors on the chances {flip, defect, prime} (section 7c)
local function cross(mother_genes, father_genes, defects, prime, rates)
    if defects == nil then defects = defects_on() end
    if prime == nil then prime = prime_on() end
    mother_genes, father_genes = mother_genes or random_genes(), father_genes or random_genes()
    local t = {}
    for i = 1, GENE_PAIRS do
        for _, parent in ipairs({mother_genes, father_genes}) do
            local pos = 2 * i - 1 + math.random(0, 1)
            local g = parent:sub(pos, pos)
            if math.random() < GENE_FLIP_CHANCE * (rates and rates.flip or 1) then
                g = is_strong(g) and WEAK or STRONG   -- a defect or prime gene can be lost this way
            end
            if defects and g ~= DEFECT and math.random() < DEFECT_MUTATION_CHANCE * (rates and rates.defect or 1) then g = DEFECT end
            if prime and g ~= PRIME and math.random() < PRIME_MUTATION_CHANCE * (rates and rates.prime or 1) then g = PRIME end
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

local function inherit_mendel(child, mother_genotype, father_genotype, rates)
    local g, e = {p = {}, m = {}}, {p = {}, m = {}}
    local function one(kind, a, obj)
        local r = att_range(child.race, child.caste, kind, a)
        local genes = cross(mother_genotype and mother_genotype[kind][a],
                            father_genotype and father_genotype[kind][a], nil, nil, rates)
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
-- 7b. Trait genes: size
--
-- Traits have GENE_PAIRS gene pairs of their own, saved in state.merkmale
-- ([unit id] = {size = '1010011010'}), apart from the attribute genotype.
-- Size acts equally on every size dimension of the species (height, length,
-- broadness; snakes and worms only have length). Strong and weak genes move
-- each dimension inside the species range (usually 90..110 %). In the size
-- genes a PRIME gene is a giant gene and a DEFECT gene a stunting gene:
-- expressed giant or stunting pairs compound (SIZE_STEPS) and may leave the
-- natural range, up to SIZE_CAP or down to SIZE_FLOOR of the species median.
-- The game's own genes (unit.appearance.genes) are never changed, because
-- the father detection compares them; the mod writes only the size values
-- (unit.appearance.body_modifiers) of a young animal at its birth.
-- Globals, not locals: the main chunk is at its local limit.

SIZE_DIMS = {HEIGHT = true, LENGTH = true, BROADNESS = true}
SIZE_STEPS = {0.04, 0.07, 0.10, 0.13, 0.16}   -- 1st .. 5th expressed giant or stunting pair
SIZE_CARRIER = 0.01            -- a single giant gene +1 %, a single stunting gene -1 % (per dimension)
SIZE_CAP = 3 ^ (1 / 3)         -- at most 3 times the average volume (about 144 % per dimension)
SIZE_FLOOR = (1 / 3) ^ (1 / 3) -- at least a third of it (about 69 % per dimension)
GIANT_STEP_FACTOR = 0.5        -- giant species (GIANT_*): half steps ...
GIANT_CAP = 1.5 ^ (1 / 3)      -- ... and at most 1.5 times the volume (about 114.5 %)
SIZE_JITTER = 2                -- non-heritable deviation per dimension (percent points), rolled at birth

function size_genes_on()
    return inheritance_mode() == 'mendel' and setting('groesse', DEFAULTS.size_genes) and true or false
end

function is_giant_species(race)
    local raw = df.creature_raw.find(race)
    return raw and raw.creature_id:find('^GIANT_') ~= nil or false
end

-- Whether giant and stunting genes appear and act in this species
function giants_act(race)
    if not setting('riesen', DEFAULTS.gigantism) then return false end
    return not is_giant_species(race) or setting('riesen_arten', DEFAULTS.giant_species) and true or false
end

-- Size dimensions of a caste: {{i = modifier index, r = its 7 range values}, ...}
function size_dims(race, caste)
    local dims = {}
    local c = df.creature_raw.find(race).caste[caste]
    for i, m in ipairs(c.body_appearance_modifiers) do
        if SIZE_DIMS[df.appearance_modifier_type[m.modifier.type]] then
            table.insert(dims, {i = i, r = m.modifier.ranges})
        end
    end
    return dims
end

-- Founder genes for a strong-weak balance (-10 .. 10). Weak genes may be
-- hidden defect genes, but never two in a pair: no animal may get an
-- expressed defect (stunting, later infertility or hairlessness) from the
-- update or from being bought.
function founder_trait_genes(balance, defects)
    local n = 2 * GENE_PAIRS
    local strong = math.max(0, math.min(n, math.floor((balance + n) / 2 + 0.5)))
    local t = {}
    for i = 1, n do t[i] = i <= strong and STRONG or WEAK end
    for i = 1, n do
        if t[i] == WEAK and defects and math.random() < FOUNDER_DEFECT_CHANCE then t[i] = DEFECT end
    end
    shuffle(t)
    for i = 1, n - 1, 2 do
        if t[i] == DEFECT and t[i + 1] == DEFECT then t[i + 1] = WEAK end
    end
    return table.concat(t)
end

-- Size genes that fit the animal's current size
function size_genes_from_unit(u)
    local dims = size_dims(u.race, u.caste)
    if #dims == 0 then return nil end
    local sum = 0
    for _, d in ipairs(dims) do
        local v = u.appearance.body_modifiers[d.i] or d.r[3]
        sum = sum + (v - d.r[3]) / math.max(0.001, gene_effect(d.r))
    end
    return founder_trait_genes(sum / #dims, giants_act(u.race))
end

TRAIT_FROM_UNIT = {size = size_genes_from_unit}

-- Genes of a trait. Animals without saved genes (founders, animals from
-- before the update) get genes that fit what they are now. Returns the genes
-- and true if they were just created (the caller saves them).
function trait_genes(u, id, trait)
    if not id or id == -1 then return nil end
    state.merkmale = state.merkmale or {}
    local k = key(id)
    local saved = state.merkmale[k]
    if saved and type(saved[trait]) == 'string' and #saved[trait] == 2 * GENE_PAIRS then
        return saved[trait], false
    end
    local genes = u and TRAIT_FROM_UNIT[trait](u)
    if not genes then return nil end
    state.merkmale[k] = saved or {}
    state.merkmale[k][trait] = genes
    big_changed('merkmale', k)
    return genes, true
end

-- Factor of the giant and stunting genes, the number of expressed giant and
-- stunting pairs, and the single giant and stunting genes
function size_multiplier(genes, race)
    local giant, giant_single = prime_counts(genes)
    local stunt, stunt_single = expressed_defects(genes), 0
    for i = 1, #genes - 1, 2 do
        if (genes:sub(i, i) == DEFECT) ~= (genes:sub(i + 1, i + 1) == DEFECT) then
            stunt_single = stunt_single + 1
        end
    end
    if not giants_act(race) then return 1, 0, 0, 0, 0 end
    local step = is_giant_species(race) and GIANT_STEP_FACTOR or 1
    local m = 1
    for n = 1, math.min(giant, #SIZE_STEPS) do m = m * (1 + SIZE_STEPS[n] * step) end
    for n = 1, math.min(stunt, #SIZE_STEPS) do m = m * (1 - SIZE_STEPS[n] * step) end
    m = m * (1 + SIZE_CARRIER) ^ giant_single * (1 - SIZE_CARRIER) ^ stunt_single
    return m, giant, stunt, giant_single, stunt_single
end

-- Value of one size dimension (percent) from the genes; jitter in percent points
function size_value(genes, r, race, jitter)
    local m, giant, stunt = size_multiplier(genes, race)
    local v = value_from_genes(genes, r) * m + (jitter or 0)
    local lo = stunt > 0 and r[3] * SIZE_FLOOR or r[0]
    local hi = giant > 0 and r[3] * (is_giant_species(race) and GIANT_CAP or SIZE_CAP) or r[6]
    return math.floor(math.max(lo, math.min(hi, v)) + 0.5)
end

-- Heritable volume factor (no jitter): product of all dimensions / medians
function size_volume(genes, race, caste)
    local f = 1
    for _, d in ipairs(size_dims(race, caste)) do
        f = f * size_value(genes, d.r, race) / d.r[3]
    end
    return f
end

-- Size genes and size of a young animal, at its birth
function inherit_size(child, mother, mother_id, father, father_id, rates)
    if not size_genes_on() then return end
    local dims = size_dims(child.race, child.caste)
    if #dims == 0 then return end
    local giants = giants_act(child.race)
    local mg = trait_genes(mother, mother_id, 'size') or founder_trait_genes(0, giants)
    local fg = trait_genes(father, father_id, 'size') or founder_trait_genes(0, giants)
    local genes = cross(mg, fg, giants, giants, rates and {flip = rates.flip, defect = rates.defect, prime = rates.giant})
    local k = key(child.id)
    state.merkmale[k] = state.merkmale[k] or {}
    state.merkmale[k].size = genes
    big_changed('merkmale', k)
    for _, d in ipairs(dims) do
        local jitter = (math.random() + math.random() - 1) * SIZE_JITTER
        child.appearance.body_modifiers[d.i] = size_value(genes, d.r, child.race, jitter)
    end
end

-------------------------------------------------------------------------------
-- 7c. Fresh blood, wildness and depth: hidden mutation bonuses
--
-- No settings, no display of the bonus itself (decided 2026-12-05/12):
-- - Fresh blood: young of a bought (x1.5) or wild-caught (x3) parent get
--   prime-like genes (prime, giant) more often, only if the parents are not
--   related (inbreeding 0), fading over the parent's first 5 litters
--   (FRESH_FADE). Purely positive: defect and flip rates unchanged.
-- - Wildness: in a savage biome giant genes appear twice as often.
-- - Depth: the deeper the mother was when she conceived, the more of every
--   kind of mutation (flips, defects, prime-like genes) her young get.
-- Origin is learnt by watching: an animal seen wild or as a caravan's goods
-- and later tame and owned by the fortress was wild-caught or bought. It is
-- set once and never changed. Globals: the main chunk is at its local limit.

ORIGIN_BONUS = {wild = 3, gekauft = 1.5}
-- the bonus fades with the parent's litters (user 2026-12-13): litters 1-3
-- full, 4th half the extra, 5th a quarter, then none (wild x3, x3, x3, x2,
-- x1.5; bought x1.5, x1.5, x1.5, x1.25, x1.125). Only litters that got the
-- bonus count (a related partner uses none up).
FRESH_FADE = {1, 1, 1, 0.5, 0.25}
SAVAGE_GIANT_BONUS = 2      -- giant genes in a savage biome
SAVAGE_FROM = 66            -- DF's savagery 0..100; from 66 the biome counts as savage
TICKS_PER_DAY_SCAN = 1200   -- the main loop forgets gone animals once a day
last_prune_day = last_prune_day
FULL_SCAN_TICKS = 100       -- how often the main loop looks at every unit (see scan)
last_full_scan = -1
last_full_save = nil        -- game day of the last full rebuild of the saved text
-- by the layer the mother was in at conception (map feature start_depth);
-- surface and anything above the first cavern layer: 1
DEPTH_FACTORS = {[0] = 1.25, [1] = 1.5, [2] = 2, [3] = 2, [4] = 6}   -- caverns 1..3, magma sea, underworld

-- Top z of each underground layer on the current map, from the map blocks
-- (once per map; tiles between two layers count as the layer above them)
layer_tops_cache = layer_tops_cache or {}
function layer_tops()
    local map = df.global.world.map
    local id = tostring(loaded_site) .. ':' .. map.z_count .. ':' .. #map.map_blocks
    if layer_tops_cache.id == id then return layer_tops_cache.tops end
    local tops = {}
    for _, b in ipairs(map.map_blocks) do
        if b.global_feature >= 0 then
            local fi = dfhack.maps.getGlobalInitFeature(b.global_feature)
            local d = fi and fi.start_depth
            if d and d >= 0 and (not tops[d] or b.map_pos.z > tops[d]) then tops[d] = b.map_pos.z end
        end
    end
    layer_tops_cache = {id = id, tops = tops}
    return tops
end

-- Underground layer at a position: -1 surface (or above the caverns),
-- 0..2 cavern layers, 3 magma sea, 4 underworld
function layer_at(pos)
    if not pos or pos.z < 0 then return -1 end
    local b = dfhack.maps.getTileBlock(pos)
    if b and b.global_feature >= 0 then
        local fi = dfhack.maps.getGlobalInitFeature(b.global_feature)
        if fi and fi.start_depth >= 0 then return fi.start_depth end
    end
    local layer = -1
    for d, top in pairs(layer_tops()) do
        if pos.z <= top and d > layer then layer = d end
    end
    return layer
end

-- Savagery (0..100) of the biome at a position
function savagery_at(pos)
    local ok, v = pcall(function()
        local x, y = dfhack.maps.getTileBiomeRgn(pos)
        return dfhack.maps.getRegionBiome(x, y).savagery
    end)
    return ok and v or 0
end

-- Watches one animal for its origin; returns true if the state changed.
-- seen: 'w' = seen wild, 'h' = seen as goods of a caravan
function watch_origin(u)
    local k = key(u.id)
    if state.herkunft[k] then return false end
    local fort = dfhack.units.isFortControlled(u)
    local seen = state.gesehen[k]
    if fort then
        if seen and dfhack.units.isTame(u) then
            state.herkunft[k] = seen == 'w' and 'wild' or 'gekauft'
            state.gesehen[k] = nil
            return true
        end
        return false
    end
    if seen then return false end
    if u.civ_id == -1 and not dfhack.units.isTame(u) then
        state.gesehen[k] = 'w'
        return true
    elseif u.flags1.forest or u.flags1.merchant then
        state.gesehen[k] = 'h'
        return true
    end
    return false
end

-- Forgets watched animals that are gone (dead, left the map); once a day
function prune_seen()
    local changed = false
    for k in pairs(state.gesehen) do
        local u = df.unit.find(tonumber(k))
        if not u or dfhack.units.isDead(u) or not dfhack.units.isActive(u) then
            state.gesehen[k] = nil
            changed = true
        end
    end
    -- fat modifiers, wool growth and hairless marks of dead animals (animals
    -- that only left the map keep theirs: they may come back)
    for _, name in ipairs{'fett_mod', 'wolle_acc', 'kahl', 'mod_pasture'} do
        for k in pairs(state[name] or {}) do
            local u = df.unit.find(tonumber(k))
            if not u or dfhack.units.isDead(u) then
                state[name][k] = nil
                changed = true
            end
        end
    end
    -- roles of pastures that were removed
    for k in pairs(state.pasture_roles or {}) do
        if not df.building.find(tonumber(k)) then
            state.pasture_roles[k] = nil
            changed = true
        end
    end
    for k in pairs(state.pasture_species or {}) do
        if not (state.pasture_roles or {})[k] then state.pasture_species[k] = nil changed = true end
    end
    return changed
end

-- Fresh blood factor of one parent for a litter. state.frisch[id] =
-- {n = litters that got the bonus, w = key of the last one}; the young of
-- one litter share the same litter key, so a litter counts once.
function fresh_factor(id, litter_key)
    local origin = id and id ~= -1 and state.herkunft[key(id)]
    local base = ORIGIN_BONUS[origin]
    if not base then return 1 end
    state.frisch = state.frisch or {}
    local rec = state.frisch[key(id)] or {n = 0}
    if not litter_key or rec.w ~= litter_key then
        rec = {n = rec.n + 1, w = litter_key}
        state.frisch[key(id)] = rec
    end
    local fade = FRESH_FADE[rec.n]
    if not fade then return 1 end
    return 1 + (base - 1) * fade
end

-- Mutation factors for one young: {flip, defect, prime, giant}.
-- coi: inbreeding of the litter; layer: where the mother conceived (nil =
-- surface); litter_key: the same for all young of one litter or clutch
function mutation_rates(u, mother_id, father_id, coi, layer, litter_key)
    local depth = DEPTH_FACTORS[layer or -1] or 1
    local fresh = 1
    if coi == 0 then
        for _, id in ipairs({mother_id, father_id}) do
            fresh = math.max(fresh, fresh_factor(id, litter_key))
        end
    end
    local savage = savagery_at(u.pos) >= SAVAGE_FROM and SAVAGE_GIANT_BONUS or 1
    return {flip = depth, defect = depth, prime = depth * fresh, giant = depth * fresh * savage}
end

-------------------------------------------------------------------------------
-- 7d. Metabolism and fat
--
-- Metabolism has GENE_PAIRS gene pairs of its own (state.merkmale[id].meta);
-- a strong gene is a fast one, a weak gene a slow one. M = 100 + 2 * (fast -
-- slow), so 80 .. 120 %; an expressed prime pair x1.05, a defect pair x0.88.
-- Once a day the mod moves each fortress animal's fat a little towards its
-- fat target, lets grazers eat more or less (food need from metabolism and
-- body size) and turns the fat into an Agility and Endurance modifier around
-- a neutral point: lean animals are quicker, fat ones slower. Vanilla has no
-- fat target, and fat changes no attribute. The game's fat maximum
-- (1,000,000) stays. Decided 2026-12-04 (roadmap phase 4) and 2026-12-12
-- (food need also by size). Globals: the main chunk is at its local limit.

META_STEP = 2                   -- each fast gene +2 %, each slow gene -2 %
META_PRIME, META_DEFECT = 1.05, 0.88   -- expressed prime / defect pair
FAT_MAX = 1000000               -- the game's maximum
FAT_TARGET_MID = 500000         -- fat target of M = 100
FAT_PER_SLOW, FAT_PER_FAST = 12500, 7500   -- per % below / above 100
FAT_TARGET_CAP = 900000
FAT_STEP_PER_DAY = 1500         -- normal to fat (+250,000) takes about half a year
FOOD_PRIME, FOOD_DEFECT, FOOD_CARRIER = 0.80, 1.20, 0.02   -- food need per pair / single gene
FOOD_MIN, FOOD_MAX = 0.5, 1.6   -- limits of the metabolism part of the food need
FOOD_SIZE_EXPONENT = 0.75       -- a larger body eats more: (volume factor) ^ 0.75
-- Appetite (user 2026-12-13): below its fat target an animal eats more and
-- gains faster until it is back (x1.7 at CATCH_UP_FAT or less, linear to x1
-- at the target); prime genes damp that extra (an efficient metabolism
-- craves less: per expressed pair and per single prime gene). Far above
-- the target it eats less and loses faster (x0.5 at HOLD_BACK_FAT or more);
-- defect genes damp that (it keeps eating too much and loses slowly).
CATCH_UP_MAX, CATCH_UP_FAT = 1.7, 50000
CATCH_UP_PRIME_PAIR, CATCH_UP_PRIME_GENE = 0.7, 0.9   -- the extra is multiplied by these
HOLD_BACK_MIN, HOLD_BACK_FAT = 0.5, 950000
HOLD_BACK_DEFECT_PAIR, HOLD_BACK_DEFECT_GENE = 0.7, 0.9   -- eating less and losing fat, multiplied by these
GRAZE_UNITS_MAX = 8             -- grass units per day, the game's own ceiling
HUNGER_SAFE = 20000             -- extra hunger only below this (far from starving)
NEUTRAL_PRIME, NEUTRAL_DEFECT = 150000, 80000   -- neutral point per prime / defect pair
NEUTRAL_MIN, NEUTRAL_MAX = 300000, 800000
LEAN_RANGE = 250000             -- this far below the neutral point gives the full bonus
-- lean: a slight bonus; fat: a clear malus (user 2026-12-13)
LEAN_AGILITY, LEAN_ENDURANCE = 0.06, 0.04
FAT_AGILITY, FAT_ENDURANCE = 0.30, 0.20
-- underfed: far below its own fat target an animal heals worse, gets ill
-- more easily and is a little less tough (user 2026-12-13). No penalty
-- down to STARVE_GRACE below the target, the full one at no fat at all.
STARVE_GRACE = 0.25
STARVE_RECUPERATION, STARVE_DISEASE, STARVE_TOUGHNESS = 0.25, 0.25, 0.10
-- attributes the fat changes, with their short keys in state.fett_mod
FAT_ATTRS = {a = 'AGILITY', e = 'ENDURANCE', r = 'RECUPERATION', d = 'DISEASE_RESISTANCE', t = 'TOUGHNESS'}

function metabolism_on()
    return inheritance_mode() == 'mendel' and setting('stoffwechsel', DEFAULTS.metabolism) and true or false
end

-- Counts in a trait genotype: strong genes, expressed prime and defect pairs,
-- single prime and defect genes
function gene_counts(genes)
    local strong = 0
    for i = 1, #genes do if is_strong(genes:sub(i, i)) then strong = strong + 1 end end
    local prime, prime_single = prime_counts(genes)
    local defect, defect_single = expressed_defects(genes), 0
    for i = 1, #genes - 1, 2 do
        if (genes:sub(i, i) == DEFECT) ~= (genes:sub(i + 1, i + 1) == DEFECT) then
            defect_single = defect_single + 1
        end
    end
    if not prime_on() then prime, prime_single = 0, 0 end
    if not defects_on() then defect, defect_single = 0, 0 end
    return strong, prime, defect, prime_single, defect_single
end

-- Metabolism (percent) and everything that follows from it
function metabolism_of(genes)
    local strong, prime, defect, prime_single, defect_single = gene_counts(genes)
    local m = (100 + META_STEP * (2 * strong - #genes)) * META_PRIME ^ prime * META_DEFECT ^ defect
    local target = m < 100 and FAT_TARGET_MID + (100 - m) * FAT_PER_SLOW
        or FAT_TARGET_MID - (m - 100) * FAT_PER_FAST
    target = math.max(0, math.min(FAT_TARGET_CAP, target))
    local food = m / 100 * FOOD_PRIME ^ prime * FOOD_DEFECT ^ defect
        * (1 - FOOD_CARRIER) ^ prime_single * (1 + FOOD_CARRIER) ^ defect_single
    food = math.max(FOOD_MIN, math.min(FOOD_MAX, food))
    local neutral = FAT_TARGET_MID + NEUTRAL_PRIME * prime - NEUTRAL_DEFECT * defect
    neutral = math.max(NEUTRAL_MIN, math.min(NEUTRAL_MAX, neutral))
    return {m = m, target = target, food = food, neutral = neutral, prime = prime, defect = defect,
        prime_single = prime_single, defect_single = defect_single}
end

-- Attribute modifiers (whole percent, keys as in FAT_ATTRS) of a fat value:
-- Agility and Endurance around the neutral point, and the underfed penalty
-- below the fat target
function fat_effect(fat, neutral, target)
    local function pct(x) return x >= 0 and math.floor(x * 100 + 0.5) or -math.floor(-x * 100 + 0.5) end
    local r = {a = 0, e = 0, r = 0, d = 0, t = 0}
    if fat <= neutral then
        local s = math.sqrt(math.min(1, (neutral - fat) / LEAN_RANGE))
        r.a, r.e = pct(LEAN_AGILITY * s), pct(LEAN_ENDURANCE * s)
    else
        local s = math.sqrt(math.min(1, (fat - neutral) / (FAT_MAX - neutral)))
        r.a, r.e = pct(-FAT_AGILITY * s), pct(-FAT_ENDURANCE * s)
    end
    local limit = (target or 0) * (1 - STARVE_GRACE)
    if limit > 0 and fat < limit then
        local p = (limit - fat) / limit
        r.r, r.d, r.t = pct(-STARVE_RECUPERATION * p), pct(-STARVE_DISEASE * p), pct(-STARVE_TOUGHNESS * p)
    end
    return r
end

-- Founders and animals from before the update: metabolism close to 100 %,
-- with a slight tendency towards their current fat
function meta_genes_from_unit(u)
    local fat = u.counters2.stored_fat or FAT_TARGET_MID
    local balance = math.max(-2, math.min(2, (FAT_TARGET_MID - fat) / 125000))
    return founder_trait_genes(balance, defects_on())
end
TRAIT_FROM_UNIT.meta = meta_genes_from_unit

-- Actual volume factor of an animal (product of its size dimensions / medians)
function volume_factor(u)
    local f = 1
    for _, d in ipairs(size_dims(u.race, u.caste)) do
        f = f * (u.appearance.body_modifiers[d.i] or d.r[3]) / d.r[3]
    end
    return f
end

-- Appetite from the distance to the fat target: the food factor (x1 at the
-- target) and the factor on the daily fat step. met: from metabolism_of
-- (its prime genes damp the catching up); nil = no damping.
function appetite(fat, target, met)
    if fat < target and target > CATCH_UP_FAT then
        local d = math.min(1, (target - fat) / (target - CATCH_UP_FAT))
        local extra = (CATCH_UP_MAX - 1) * d
        if met then
            extra = extra * CATCH_UP_PRIME_PAIR ^ met.prime * CATCH_UP_PRIME_GENE ^ met.prime_single
        end
        return 1 + extra, 1 + extra
    elseif fat > target then
        local d = target < HOLD_BACK_FAT and math.min(1, (fat - target) / (HOLD_BACK_FAT - target)) or 1
        local damp = met and HOLD_BACK_DEFECT_PAIR ^ met.defect * HOLD_BACK_DEFECT_GENE ^ met.defect_single or 1
        return 1 - (1 - HOLD_BACK_MIN) * d * damp, (1 + (CATCH_UP_MAX - 1) * d) * damp
    end
    return 1, 1
end

-- Food need of a grazer as a factor (1 = vanilla): metabolism, body size and
-- appetite (more below the fat target, less far above it)
function food_need(u, met)
    return met.food * volume_factor(u) ^ FOOD_SIZE_EXPONENT
        * (appetite(u.counters2.stored_fat, met.target, met))
end

-- Metabolism genes of a young animal, at its birth; mammals start with
-- about their mother's fat
function inherit_metabolism(child, mother, mother_id, father, father_id, rates)
    if not metabolism_on() then return end
    local mg = trait_genes(mother, mother_id, 'meta') or founder_trait_genes(0, defects_on())
    local fg = trait_genes(father, father_id, 'meta') or founder_trait_genes(0, defects_on())
    local k = key(child.id)
    state.merkmale[k] = state.merkmale[k] or {}
    state.merkmale[k].meta = cross(mg, fg, nil, nil, rates)
    big_changed('merkmale', k)
    local caste = df.creature_raw.find(child.race).caste[child.caste]
    if mother and not caste.flags.LAYS_EGGS then
        local f = mother.counters2.stored_fat * (1 + (math.random() * 2 - 1) * 0.05)
        child.counters2.stored_fat = math.floor(math.max(0, math.min(FAT_MAX, f)))
    end
end

-- Writes an attribute change of `from` -> `to` percent, keeping training and
-- age changes (the value is scaled, not replaced)
function scale_attribute(obj, from, to)
    local f = (100 + to) / (100 + from)
    obj.value = math.max(0, math.min(5000, math.floor(obj.value * f + 0.5)))
    obj.max_value = math.max(obj.value, math.min(5000, math.floor(obj.max_value * f + 0.5)))
end

-- One day of metabolism for one fortress animal. state.fett_mod[id] =
-- {a, e} percent applied to Agility / Endurance so far.
-- Brooding: a mother sitting on her fertile clutch lives off her fat, as
-- brooding birds do (a male emu fasts through its 8 weeks of incubation).
-- Over a whole incubation she uses up BROOD_FAT_SHARE of her natural fat
-- level, faster with a fast metabolism. A grazer's hunger then grows only at
-- BROOD_HUNGER of the normal rate and stays below HUNGER_SAFE, so elk birds
-- no longer starve on the nest (the game's bug 4637); once her fat is gone it
-- grows as usual.
BROOD_TICKS = 100800        -- brooded ticks until the eggs hatch (measured)
BROOD_FAT_SHARE = 0.75
BROOD_HUNGER = 0.1
BROOD_THIN = 0.25           -- below this share of her natural fat level she looks very thin

-- fat a brooding mother uses per day
function brood_drain(met)
    return met.target * BROOD_FAT_SHARE / (BROOD_TICKS / TICKS_PER_DAY_SCAN) * (met.m or 100) / 100
end

-- The warning for a brooding grazer, as text key and pen, or nil. Once her
-- fat is gone her hunger grows by a day's worth each day; at STARVE_DEATH
-- the game burns stored fat, and with none left she dies (DF wiki, Food).
-- Yellow: her fat runs out but she lasts until the eggs hatch; red: she dies
-- first. Without a skilled keeper only a very thin mother stands out.
STARVE_DEATH = 100000
function brood_warning(u, met, left_days, knowledge)
    local caste = df.creature_raw.find(u.race).caste[u.caste]
    if not caste.flags.GRAZER then return nil end
    -- chained: she gets hungry and an animal caretaker feeds her (DF feeds
    -- chained animals from the stockpiles at about 50,000 hunger), so her fat
    -- is not used up and there is nothing to warn about
    if u.flags1.chained then return nil end
    local fat = u.counters2.stored_fat
    if knowledge < 1 then
        if fat < BROOD_THIN * met.target then return 'meta_brooding_thin', COLOR_YELLOW end
        return nil
    end
    local lasts = math.floor(fat / math.max(1, brood_drain(met)))
    if lasts >= left_days then return nil end
    -- hunger when the fat is gone: kept low until then, else what it is now
    local hunger = fat > 0 and HUNGER_SAFE or u.counters2.hunger_timer
    local holds = lasts + math.max(0, STARVE_DEATH - hunger) // TICKS_PER_DAY_SCAN
    if holds >= left_days then return 'meta_brooding_chain', COLOR_YELLOW end
    return 'meta_brooding_starve', COLOR_LIGHTRED
end

-- Before she lays: an Expert sees whether a fertilized grazer's fat would
-- last through a whole brooding, while chaining her is still safe (moved
-- while brooding, she may leave her clutch). Same two steps as above.
function lay_warning(u, met, knowledge)
    if knowledge < 2 or u.pregnancy_timer <= 0 or not dfhack.units.isFemale(u) then return nil end
    local caste = df.creature_raw.find(u.race).caste[u.caste]
    if not caste.flags.LAYS_EGGS then return nil end
    local key_, pen = brood_warning(u, met, (BROOD_TICKS + TICKS_PER_DAY_SCAN - 1) // TICKS_PER_DAY_SCAN, knowledge)
    if key_ == 'meta_brooding_chain' then return 'meta_lay_hungry', pen end
    if key_ == 'meta_brooding_starve' then return 'meta_lay_starve', pen end
    return key_, pen   -- chained: the caretaker note
end

-- mother id -> brooded ticks still to go, for every mother sitting on her
-- fertile clutch in a nest box she claimed. Second result: mother id -> true
-- for mothers sitting on their own infertile clutch (it never hatches, so
-- she sits until the eggs are taken away)
function brooding_mothers()
    local out, idle = {}, {}
    local boxes = {}
    for _, b in ipairs(df.global.world.buildings.other.NEST_BOX) do
        if b.claimed_by and b.claimed_by >= 0 then boxes[b.x1 .. ',' .. b.y1 .. ',' .. b.z] = b end
    end
    if not next(boxes) then return out, idle end
    for _, egg in ipairs(df.global.world.items.other.EGG) do
        local x, y, z = dfhack.items.getPosition(egg)
        local b = x and boxes[x .. ',' .. y .. ',' .. z]
        if b and egg.hatchling_mother_id == b.claimed_by then
            local mother = df.unit.find(b.claimed_by)
            if mother and mother.pos.x == x and mother.pos.y == y and mother.pos.z == z then
                if egg.egg_flags.fertile then
                    local left = math.max(0, BROOD_TICKS - egg.incubation_counter)
                    if not out[mother.id] or left < out[mother.id] then out[mother.id] = left end
                else
                    idle[mother.id] = true
                end
            end
        end
    end
    for id in pairs(out) do idle[id] = nil end   -- a fertile egg in the box: real brooding
    return out, idle
end

function metabolism_day(u, brood_left)
    local genes = trait_genes(u, u.id, 'meta')
    if not genes then return end
    local met = metabolism_of(genes)
    local caste = df.creature_raw.find(u.race).caste[u.caste]
    local grazer = caste.flags.GRAZER
    local c = u.counters2
    -- grazers eat more or less: hunger grows by a day's worth, scaled
    local fed = true
    -- a chained mother is fed by a caretaker once she gets hungry, so she
    -- eats real food instead of living off her fat
    local brooding = brood_left and brood_left > 0 and not u.flags1.chained
    if grazer and brooding and c.stored_fat > 0 then
        -- living off her fat on the nest: hunger grows only a little, and a
        -- mother already starving when she started is no longer starving
        c.hunger_timer = math.min(HUNGER_SAFE,
            math.max(0, c.hunger_timer - math.floor((1 - BROOD_HUNGER) * TICKS_PER_DAY_SCAN)))
        fed = false
    elseif grazer then
        fed = c.hunger_timer < HUNGER_SAFE
        local need = food_need(u, met)
        local per_unit = math.max(1, caste.misc.grazer or 0)
        local extra = math.floor((need - 1) * TICKS_PER_DAY_SCAN)
        extra = math.min(extra, GRAZE_UNITS_MAX * per_unit - TICKS_PER_DAY_SCAN)
        if extra > 0 then
            if c.hunger_timer + extra < HUNGER_SAFE then c.hunger_timer = c.hunger_timer + extra end
        elseif extra < 0 then
            c.hunger_timer = math.max(0, c.hunger_timer + extra)
        end
    end
    -- fat towards the target: up only on days the animal ate
    local fat = c.stored_fat
    local _, step_factor = appetite(fat, met.target, met)
    local step = FAT_STEP_PER_DAY * step_factor
    -- only grazers live off their fat on the nest: other animals never eat in
    -- the game, so they cannot starve there, and draining them only made them
    -- underfed (found 2026-12-16 on a brooding T-rex with fat 0)
    if brooding and grazer then
        c.stored_fat = math.max(0, math.floor(fat - brood_drain(met)))
    elseif fat < met.target and fed then
        c.stored_fat = math.floor(math.min(met.target, fat + step))
    elseif fat > met.target then
        c.stored_fat = math.floor(math.max(met.target, fat - step))
    end
    -- attribute modifiers: straight from today's fat, no slow ramp (user
    -- 2026-12-13: the fat itself already changes slowly)
    local want = fat_effect(c.stored_fat, met.neutral, met.target)
    state.fett_mod = state.fett_mod or {}
    local k = key(u.id)
    local had = state.fett_mod[k] or {}
    local new, any = {}, false
    for short, attr in pairs(FAT_ATTRS) do
        local old_ = had[short] or 0
        local w = want[short] or 0
        local v = w
        if v ~= old_ then scale_attribute(u.body.physical_attrs[attr], old_, v) end
        if v ~= 0 then new[short], any = v, true end
    end
    state.fett_mod[k] = any and new or nil
end

-- Setting switched off: take the Agility and Endurance modifiers back
function metabolism_restore()
    for k, had in pairs(state.fett_mod or {}) do
        local u = df.unit.find(tonumber(k))
        if u and not dfhack.units.isDead(u) then
            for short, attr in pairs(FAT_ATTRS) do
                if (had[short] or 0) ~= 0 then scale_attribute(u.body.physical_attrs[attr], had[short], 0) end
            end
        end
    end
    state.fett_mod = {}
end

-- A trained animal that is not domestic forgets its training over time:
-- its RevertWildTimer counts down, at 0 it drops a level, and a semi-wild
-- one goes wild and leaves the map. A mother sitting on her clutch for 84
-- days cannot be trained meanwhile, so the mod holds her timer where it was
-- when she started brooding (a trainer can still raise it). Also on an
-- infertile clutch: she cannot tell her eggs apart either. Found
-- 2026-12-18: nine elk birds went wild, one of them off her eggs.
function hold_wild_while_brooding()
    local ok_b, brood, idle = pcall(brooding_mothers)
    if not ok_b then brood = {} end
    for id in pairs(ok_b and idle or {}) do brood[id] = BROOD_TICKS end
    state.wild_hold = state.wild_hold or {}
    local changed = false
    for id, left in pairs(brood) do
        local u = df.unit.find(id)
        if u and left > 0 then
            for _, m in ipairs(u.status.misc_traits) do
                if m.id == df.misc_trait_type.RevertWildTimer then
                    local k = key(id)
                    local hold = state.wild_hold[k]
                    if not hold or m.value > hold then
                        state.wild_hold[k] = m.value   -- started brooding, or trained meanwhile
                        changed = true
                    elseif m.value < hold then
                        m.value = hold
                    end
                end
            end
        end
    end
    for k in pairs(state.wild_hold) do
        if not brood[tonumber(k)] then
            state.wild_hold[k] = nil
            changed = true
        end
    end
    return changed
end

-- Once a day for all fortress animals
function metabolism_all()
    if not metabolism_on() then
        if next(state.fett_mod or {}) then metabolism_restore() return true end
        return false
    end
    local ok_b, brood, idle = pcall(brooding_mothers)
    if not ok_b then brood = {} end
    idle = ok_b and idle or {}
    for _, u in ipairs(df.global.world.units.active) do
        if dfhack.units.isFortControlled(u) and is_tracked(u) and not dfhack.units.isCitizen(u)
            and dfhack.units.isActive(u) and not dfhack.units.isDead(u) then
            -- on an infertile clutch she sits like on a fertile one and lives
            -- off her fat the same way, until the eggs are taken away
            local ok, err = pcall(metabolism_day, u, brood[u.id] or (idle[u.id] and BROOD_TICKS))
            if not ok then dfhack.printerr('bloodlines: metabolism failed: ' .. tostring(err)) return true end
        end
    end
    return true
end

-------------------------------------------------------------------------------
-- 7e. Wool
--
-- Animals with a shearable layer (sheep, llama, alpaca, ...) have GENE_PAIRS
-- wool gene pairs (state.merkmale[id].wool). Average genes grow wool like
-- vanilla (+1 a day, shorn at 300); strong genes faster, weak ones slower.
-- An expressed prime pair: 1.2 times as fast and more wool per shearing
-- (the shorn item gets WOOL_YIELD more); a defect pair halves the growth;
-- two defect pairs make the animal hairless: its hair layers are marked as
-- gone and the length is kept at 0, so it is never shorn (tested 2026-12-11:
-- no wound, no pain, DF describes the wool as gone). Decided 2026-12-05/13.
-- The mod adds or holds back length once a day; DF itself adds 1 a day.

WOOL_FAST, WOOL_SLOW = 0.025, 0.02   -- per strong-weak step: all strong x1.25, all weak x0.8
WOOL_PRIME, WOOL_PRIME_GENE = 1.2, 1.02
WOOL_DEFECT = 0.5
WOOL_YIELD = {2, 3, 4, 5, 6}          -- more wool per shearing for the 1st .. 5th prime pair (normal: 7)

function wool_on()
    return inheritance_mode() == 'mendel' and setting('wolle', DEFAULTS.wool) and true or false
end

-- The shearable layer of a caste (the first one), or nil
function wool_layer(race, caste)
    local c = df.creature_raw.find(race).caste[caste]
    for _, layer in ipairs(c.shearable_tissue_layer) do return layer end
end

-- Growth factor (1 = vanilla), extra wool per shearing, whether hairless
function wool_of(genes)
    local strong, prime, defect, prime_single = gene_counts(genes)
    local b = 2 * strong - #genes
    local rate = b >= 0 and 1 + WOOL_FAST * b or 1 + WOOL_SLOW * b
    rate = rate * WOOL_PRIME ^ prime * WOOL_PRIME_GENE ^ prime_single
    if defect >= 1 then rate = rate * WOOL_DEFECT end
    local extra = 0
    for n = 1, math.min(prime, #WOOL_YIELD) do extra = extra + WOOL_YIELD[n] end
    return {rate = rate, extra = extra, hairless = defect >= 2, prime = prime, defect = defect}
end

-- Founders and animals from before the update: average genes, never an
-- expressed defect pair (so none becomes hairless or slow through the update)
TRAIT_FROM_UNIT.wool = function(u)
    if not wool_layer(u.race, u.caste) then return nil end
    return founder_trait_genes(0, defects_on())
end

function inherit_wool(child, mother, mother_id, father, father_id, rates)
    if not wool_on() or not wool_layer(child.race, child.caste) then return end
    local mg = trait_genes(mother, mother_id, 'wool') or founder_trait_genes(0, defects_on())
    local fg = trait_genes(father, father_id, 'wool') or founder_trait_genes(0, defects_on())
    local k = key(child.id)
    state.merkmale[k] = state.merkmale[k] or {}
    state.merkmale[k].wool = cross(mg, fg, nil, nil, rates)
    big_changed('merkmale', k)
end

-- Body layer indices of the hair tissue (the wool), for hairless animals
function hair_layers(u)
    local cr = df.creature_raw.find(u.race)
    local hair = -1
    for i, t in ipairs(cr.tissue) do if t.id == 'HAIR' then hair = i end end
    local list, li = {}, 0
    for _, part in ipairs(cr.caste[u.caste].body_info.body_parts) do
        for _, layer in ipairs(part.layers) do
            if layer.tissue_id == hair then table.insert(list, li) end
            li = li + 1
        end
    end
    return list
end

function set_hairless(u, on)
    for _, l in ipairs(hair_layers(u)) do
        local st = u.body.components.layer_status[l]
        if st then st.gone = on end
    end
end

-- One day of wool for one animal. state.wolle_acc[id] = growth carried over, in
-- thousandths of a length unit; state.kahl[id] = true while hairless
function wool_day(u)
    local layer = wool_layer(u.race, u.caste)
    if not layer then return end
    local genes = trait_genes(u, u.id, 'wool')
    if not genes then return end
    local w = wool_of(genes)
    local k = key(u.id)
    local mods = u.appearance.bp_modifiers
    if w.hairless then
        for _, idx in ipairs(layer.bp_modifiers_idx) do mods[idx] = 0 end
        set_hairless(u, true)
        state.kahl[k] = true
        return
    elseif state.kahl[k] then
        set_hairless(u, false)
        state.kahl[k] = nil
    end
    state.wolle_acc = state.wolle_acc or {}
    local acc = (state.wolle_acc[k] or 0) + math.floor((w.rate - 1) * 1000 + 0.5)
    local whole = acc >= 0 and acc // 1000 or -((-acc) // 1000)
    if whole ~= 0 then
        for _, idx in ipairs(layer.bp_modifiers_idx) do
            local v = mods[idx]
            if v then mods[idx] = math.max(0, math.min(layer.length, v + whole)) end
        end
    end
    acc = acc - whole * 1000
    state.wolle_acc[k] = acc ~= 0 and acc or nil
end

-- Once a day for all fortress animals with wool
function wool_all()
    if not wool_on() then
        if next(state.kahl or {}) then wool_restore() end
        return
    end
    state.kahl = state.kahl or {}
    for _, u in ipairs(df.global.world.units.active) do
        if dfhack.units.isFortControlled(u) and is_tracked(u) and not dfhack.units.isCitizen(u)
            and dfhack.units.isActive(u) and not dfhack.units.isDead(u) then
            local ok, err = pcall(wool_day, u)
            if not ok then dfhack.printerr('bloodlines: wool failed: ' .. tostring(err)) return end
        end
    end
end

-- Setting switched off: hairless animals get their wool layers back
function wool_restore()
    for k in pairs(state.kahl or {}) do
        local u = df.unit.find(tonumber(k))
        if u and not dfhack.units.isDead(u) then set_hairless(u, false) end
    end
    state.kahl = {}
end

-- "bloodlines uninstall": takes back what the mod keeps applied to living
-- animals, so that nothing stays behind when the mod is removed, and switches
-- metabolism, wool and the mod off. Sizes, bred attributes and the fat itself
-- are ordinary game values and stay. Returns the number of animals whose fat
-- modifiers and hair were given back.
function uninstall_effects()
    pcall(restore_old_birth_slots, true)
    local fat, hair = 0, 0
    for _ in pairs(state.fett_mod or {}) do fat = fat + 1 end
    for _ in pairs(state.kahl or {}) do hair = hair + 1 end
    metabolism_restore()
    wool_restore()
    state.stoffwechsel = false
    state.wolle = false
    state.enabled = false
    return fat, hair
end

-- Denser fleece: new shorn wool items of animals with prime pairs get more
-- wool. Watches the items made since the last scan (item ids only grow).
wool_item_next = wool_item_next
function watch_shorn_wool()
    local next_id = df.global.item_next_id
    if not wool_item_next or wool_item_next > next_id then wool_item_next = next_id return false end
    local changed = false
    for id = wool_item_next, next_id - 1 do
        local it = df.item.find(id)
        if it and it._type == df.item_corpsepiecest and it.corpse_flags.hair_wool and it.unit_id ~= -1 then
            local genes = state.merkmale[key(it.unit_id)] and state.merkmale[key(it.unit_id)].wool
            local extra = genes and wool_on() and wool_of(genes).extra or 0
            if extra > 0 then
                it.material_amount.HairWool = it.material_amount.HairWool + extra
                it.material_amount.Yarn = it.material_amount.Yarn + extra
                changed = true
            end
        end
    end
    wool_item_next = next_id
    return changed
end

-------------------------------------------------------------------------------
-- 7f. Fertility: litter and clutch size, infertility
--
-- GENE_PAIRS fertility gene pairs (state.merkmale[id].fert). Only the
-- mother's genes decide the size of her litter or clutch; fathers carry them.
-- Average genes give the vanilla range and spread; strong genes move the
-- result to the top of the range, weak ones to the bottom. Prime pairs add
-- young in compounding steps (FERT_STEPS, in units of the range's average);
-- egg layers at most CLUTCH_CAP times the vanilla maximum. Species with
-- MULTIPLE_LITTER_RARE (most livestock) have single young: strong genes make
-- twins likelier, the first prime pair lifts the limit. One defect pair:
-- smaller litters; two: infertile, male or female (roadmap phase 6, decided
-- 2026-12-04). Live births: the caste's litter size is set to the rolled
-- number just before one mother gives birth and restored right after, one
-- birth per caste at a time (DF reads it at birth; caste values are not
-- saved). Infertile: the pregnancy is ended silently right after conception
-- (egg layers then lay infertile eggs, as without a male).

FERT_STEPS = {0.15, 0.35, 0.75, 1.65, 3.60}   -- 1st .. 5th prime pair, times the average
FERT_PRIME_GENE = 0.05     -- a single prime gene
FERT_DEFECT_PAIR = 0.30    -- one defect pair: this much less (times the average)
CLUTCH_CAP = 2.5
TWIN_BASE = 1 / 500        -- vanilla twin chance of MULTIPLE_LITTER_RARE species

function fertility_on()
    return inheritance_mode() == 'mendel' and setting('fruchtbar', DEFAULTS.fertility) and true or false
end

function fertility_of(genes)
    local strong, prime, defect, prime_single = gene_counts(genes)
    return {s = strong, prime = prime, defect = defect, prime_single = prime_single,
        infertile = defect >= 2}
end

TRAIT_FROM_UNIT.fert = function(u) return founder_trait_genes(0, defects_on()) end

-- Range of a mother's litters or clutches: lo, hi, MULTIPLE_LITTER_RARE, eggs.
-- For a male the values of a female caste of his species (what his daughters
-- would have): egg layers keep the clutch size only on the female caste.
function offspring_range(race, caste)
    local castes = df.creature_raw.find(race).caste
    local c = castes[caste]
    if c.sex ~= 0 then
        for _, other in ipairs(castes) do
            if other.sex == 0 then c = other break end
        end
    end
    if c.flags.LAYS_EGGS then return c.misc.clutch_size_min, c.misc.clutch_size_max, false, true end
    return c.misc.litter_size_min, c.misc.litter_size_max, c.flags.MULTIPLE_LITTER_RARE and true or false, false
end

-- "pregnant", or "fertilized" for a female that lays eggs
function preg_word(u)
    local c = df.creature_raw.find(u.race).caste[u.caste]
    return T(c.flags.LAYS_EGGS and 'preg_eggs' or 'preg_yes')
end

-- Extra young from prime and defect genes (times the average)
function fert_extra(f)
    local x = 0
    for n = 1, math.min(f.prime, #FERT_STEPS) do x = x + FERT_STEPS[n] end
    x = x + FERT_PRIME_GENE * f.prime_single
    if f.defect == 1 then x = x - FERT_DEFECT_PAIR end
    return x
end

-- Strong-weak range: lowest and highest base roll for s strong genes
function fert_bounds(s, lo, hi)
    local l = lo + (hi - lo) * math.max(0, (s - 5) / 5)
    local h = hi - (hi - lo) * math.max(0, (5 - s) / 5)
    return l, h
end

-- A litter or clutch size for a mother (0 = infertile). rnd: random source
function roll_offspring(f, lo, hi, rare, eggs, rnd)
    rnd = rnd or math.random
    if f.infertile then return 0 end
    if rare and f.prime == 0 then
        local s = f.s
        local p = s <= 5 and TWIN_BASE * s / 5 or TWIN_BASE + (1 - TWIN_BASE) * ((s - 5) / 5) ^ 2
        return rnd() < p and 2 or 1
    end
    local l, h = fert_bounds(f.s, lo, hi)
    local base = math.floor(l + rnd() * (h + 1 - l))   -- evenly in [l, h + 1)
    local extra = fert_extra(f) * (lo + hi) / 2
    local whole = math.floor(extra)
    local n = base + whole + (rnd() < extra - whole and 1 or 0)
    n = math.max(1, n)
    if eggs then n = math.min(n, math.floor(hi * CLUTCH_CAP)) end
    return n
end

-- Expected litter or clutch size (for the display), 0 if infertile
function expected_offspring(f, lo, hi, rare, eggs)
    if f.infertile then return 0 end
    if rare and f.prime == 0 then
        local s = f.s
        return 1 + (s <= 5 and TWIN_BASE * s / 5 or TWIN_BASE + (1 - TWIN_BASE) * ((s - 5) / 5) ^ 2)
    end
    local l, h = fert_bounds(f.s, lo, hi)
    local e = math.max(1, (l + h) / 2 + fert_extra(f) * (lo + hi) / 2)
    if eggs then e = math.min(e, math.floor(hi * CLUTCH_CAP)) end
    return e
end

function inherit_fertility(child, mother, mother_id, father, father_id, rates)
    if not fertility_on() then return end
    local mg = trait_genes(mother, mother_id, 'fert') or founder_trait_genes(0, defects_on())
    local fg = trait_genes(father, father_id, 'fert') or founder_trait_genes(0, defects_on())
    local k = key(child.id)
    state.merkmale[k] = state.merkmale[k] or {}
    state.merkmale[k].fert = cross(mg, fg, nil, nil, rates)
    big_changed('merkmale', k)
end

-- Whether an animal is infertile by its genes (only with saved genes: an
-- animal without them has average ones)
function is_infertile(id)
    if not fertility_on() or not id or id == -1 then return false end
    local m = state.merkmale[key(id)]
    return m and m.fert and fertility_of(m.fert).infertile or false
end

-- A conception with an infertile parent: end it silently and remember the
-- failed mating for both. Returns true if it was ended.
function check_infertile_mating(mother, father_id)
    if not is_infertile(mother.id) and not is_infertile(father_id) then return false end
    mother.pregnancy_timer = 0
    state.fehl = state.fehl or {}
    local t = now()
    for _, pair in ipairs({{mother.id, father_id}, {father_id, mother.id}}) do
        if pair[1] and pair[1] ~= -1 then
            local rec = state.fehl[key(pair[1])] or {n = 0}
            state.fehl[key(pair[1])] = {n = rec.n + 1, p = pair[2] or -1, t = t}
        end
    end
    return true
end

-- Live births: a birth due soon gets its litter size. birth_slots: caste ->
-- saved caste values while a birth of that caste is set up (one at a time)
birth_slots = birth_slots or {}

function restore_birth_slot(k)
    local slot = birth_slots[k]
    if not slot then return end
    slot.misc.litter_size_min, slot.misc.litter_size_max = slot.min, slot.max
    slot.flags.MULTIPLE_LITTER_RARE = slot.rare
    birth_slots[k] = nil
end

function prepare_birth(u)
    local c = df.creature_raw.find(u.race).caste[u.caste]
    if c.flags.LAYS_EGGS then return end
    local k = u.race .. ':' .. u.caste
    if birth_slots[k] then
        -- another mother of this caste gives birth now: wait for the next scan
        if u.pregnancy_timer < POLL_TICKS then u.pregnancy_timer = POLL_TICKS + 5 end
        return
    end
    local genes = trait_genes(u, u.id, 'fert')
    if not genes then return end
    local lo, hi, rare = offspring_range(u.race, u.caste)
    local n = roll_offspring(fertility_of(genes), lo, hi, rare, false)
    if n < 1 then return end
    birth_slots[k] = {misc = c.misc, flags = c.flags, min = c.misc.litter_size_min,
        max = c.misc.litter_size_max, rare = c.flags.MULTIPLE_LITTER_RARE, tick = now()}
    c.misc.litter_size_min, c.misc.litter_size_max = n, n
    c.flags.MULTIPLE_LITTER_RARE = false
    u.pregnancy_timer = 1   -- born on the next tick, with this litter size
    dfhack.timeout(3, 'ticks', function() restore_birth_slot(k) end)
end

-- Safety: slots older than a few ticks (timeout lost, e.g. map unloaded)
function restore_old_birth_slots(force)
    for k, slot in pairs(birth_slots) do
        if force or now() - slot.tick > 10 then restore_birth_slot(k) end
    end
end

-- Litters (or clutches) of a mother so far: smallest, largest, sum, count
function litter_stats(id)
    local sizes = {}
    for _, c in pairs(state.children) do
        if c.mother == id and c.wurf then sizes[c.wurf] = (sizes[c.wurf] or 0) + 1 end
    end
    local lo, hi, sum, n = 0, 0, 0, 0
    for _, v in pairs(sizes) do
        lo = n == 0 and v or math.min(lo, v)
        hi = math.max(hi, v)
        sum, n = sum + v, n + 1
    end
    return lo, hi, sum, n
end

-- For a male: the litters and clutches of his daughters (same returns as
-- litter_stats). A daughter is a young of his that became a mother herself.
function daughter_litter_stats(id)
    local daughters = {}
    for k, c in pairs(state.children) do
        if c.father == id then daughters[tonumber(k)] = true end
    end
    local sizes = {}
    for _, c in pairs(state.children) do
        if c.wurf and daughters[c.mother] then
            local lk = c.mother .. ':' .. c.wurf
            sizes[lk] = (sizes[lk] or 0) + 1
        end
    end
    local lo, hi, sum, n = 0, 0, 0, 0
    for _, v in pairs(sizes) do
        lo = n == 0 and v or math.min(lo, v)
        hi = math.max(hi, v)
        sum, n = sum + v, n + 1
    end
    return lo, hi, sum, n
end

-- A newly laid fertile clutch gets its size from the mother's genes
function size_clutch(egg, mother)
    if not fertility_on() or not mother then return end
    local genes = trait_genes(mother, mother.id, 'fert')
    if not genes then return end
    local lo, hi = offspring_range(mother.race, mother.caste)
    local n = roll_offspring(fertility_of(genes), lo, hi, false, true)
    if n >= 1 then egg.stack_size = n end
end

-- Fat scale for the traits page: cells from 0 to FAT_MAX, two white blocks
-- at the natural fat level, one light blue block at the fat now once it is
-- FAT_NOW_OFF or more away from it. Sets fat_now_shown for the legend.
FAT_NOW_OFF = 50000   -- 5 % of the scale: half a cell of ten
function fat_scale_tokens(fat, target, cells)
    local at = math.floor(target / FAT_MAX * cells + 0.5)   -- centre of the two blocks
    local first = math.max(0, math.min(cells - 2, at - 1))
    local pens = {}
    for i = 0, cells - 1 do pens[i] = (i == first or i == first + 1) and COLOR_WHITE or COLOR_GREY end
    if math.abs(fat - target) >= FAT_NOW_OFF then
        local c = math.max(0, math.min(cells - 1, math.floor(fat / FAT_MAX * cells)))
        pens[c] = COLOR_LIGHTBLUE
        fat_now_shown = true
    end
    local tokens = {}
    for i = 0, cells - 1 do
        local glyph = (i == first or i == first + 1 or pens[i] == COLOR_LIGHTBLUE) and GLYPH.square or GLYPH.bar
        local last = tokens[#tokens]
        if last and last.pen == pens[i] and last.glyph == glyph then
            last.text = last.text .. glyph
        else
            table.insert(tokens, {text = glyph, pen = pens[i], glyph = glyph})
        end
    end
    return tokens
end

-------------------------------------------------------------------------------
-- 7g. Population cap above the game's 50 animals (young included)
--
-- The game starts no pregnancy once a species has 50 fort animals. With
-- a higher cap (setting "Animals per species") the mod lets such a species
-- breed on: when an eligible female and male stand next to each other (the
-- game's rule too: adjacent tiles, the female not in a cage), a
-- check every MATE_CHECK_TICKS starts a pregnancy with chance MATE_CHANCE,
-- the way DFHack's catsplosion does, with the male's genes. The father
-- detection then finds him as for any other pregnancy. The game's other rule
-- stays: no pregnancy while young make up more than 75 % of the herd.
-- (Globals: the main chunk is at Lua's limit of local variables.)

-- The game's 50 counts every fort animal of the species, young included
-- (logger 2026-12-16: smilodons with 32 adults + 24 young and chickens with
-- 19 + 39 never conceived despite long contact; the wiki says adults only).
GAME_CAP = 50
MATE_CHECK_TICKS = 100
MATE_CHANCE = 0.02           -- per check while the two stand side by side (12 checks a
                             -- day): about one conception per 5,000 ticks together, as
                             -- logged for the game's own matings in region18 (2026-12-16:
                             -- 54 conceptions in 276,000 ticks, 95 % range 3,900-6,800)
MOD_GESTATION = 201600       -- 168 days, as the game's own animal pregnancies
YOUNG_LIMIT = 0.75
CAP_WARN_SHARE = 0.9         -- warn at 90 % of the cap in force
last_mate_check = -1

-- fort animals by species: adults, young, adult females and males
function count_herds()
    local herds = {}
    for _, u in ipairs(df.global.world.units.active) do
        if is_tracked(u) and not dfhack.units.isDead(u) and dfhack.units.isActive(u)
                and dfhack.units.isFortControlled(u) and not dfhack.units.isCitizen(u) then
            local h = herds[u.race]
            if not h then
                h = {adults = 0, young = 0, females = {}, males = {}}
                herds[u.race] = h
            end
            if dfhack.units.isAdult(u) then
                h.adults = h.adults + 1
                if dfhack.units.isFemale(u) then table.insert(h.females, u)
                elseif dfhack.units.isMale(u) then table.insert(h.males, u) end
            else
                h.young = h.young + 1
            end
        end
    end
    return herds
end

-- an adult that may mate: not gelded, interested, not infertile. As in the
-- game (DF wiki, Breed): a caged female does not get pregnant, a caged male
-- still mates with a female that stands next to his cage; chains do not stop
-- either of them.
function mate_eligible(u)
    if u.flags1.caged and dfhack.units.isFemale(u) then return false end
    local ok, gelded = pcall(dfhack.units.isGelded, u)
    if ok and gelded then return false end
    if animal_interested and animal_interested(u) == false then return false end
    if is_infertile(u.id) then return false end
    return true
end

-- makes male m the father of female f's pregnancy (genes, caste, spouse)
function set_pregnancy_father(f, m)
    local genes = f.pregnancy_genes
    if not genes then
        genes = df.unit_genes:new()
        f.pregnancy_genes = genes
    end
    -- copied value by value: assign() on these arrays keeps zeros (tested)
    for _, field in ipairs{'appearance', 'colors'} do
        local from, to = m.appearance.genes[field], genes[field]
        if #to ~= #from then to:resize(#from) end
        for i = 0, #from - 1 do to[i] = from[i] end
    end
    f.pregnancy_caste = m.caste
    f.pregnancy_spouse = m.hist_figure_id   -- the game keeps the father as historical figure
end

-- starts a pregnancy of female f by male m
function mod_conceive(f, m)
    set_pregnancy_father(f, m)
    f.pregnancy_timer = MOD_GESTATION
end

-- Game bug: a male that covers an already pregnant female restarts her
-- pregnancy (the timer jumps back to about 200,000 ticks) and overwrites the
-- father's genes; with the male staying near her the birth may never come
-- (seen 2026-12-16: draltha 265 reset four times in 30 days). Undone at the
-- next scan: the timer goes on where it was and the first father stays.
-- Returns true if a reset was undone.
function undo_remating(u, preg)
    local t = u.pregnancy_timer
    if preg.timer and t >= 150000 and t > preg.timer + 1000 then
        local elapsed = math.max(0, now() - (preg.seen or now()))
        u.pregnancy_timer = math.max(POLL_TICKS + 5, preg.timer - elapsed)
        local father = preg.father and preg.father ~= -1 and df.unit.find(preg.father)
        if father then set_pregnancy_father(u, father) end
        preg.remated = (preg.remated or 0) + 1
        preg.timer, preg.seen = u.pregnancy_timer, now()
        return true
    end
    preg.timer, preg.seen = t, now()
    return false
end

-- the matings above the game's cap; true if a pregnancy was started
function mod_matings()
    local any = species_cap() > GAME_CAP
    for _, v in pairs(state.cap_arten or {}) do if tonumber(v) and tonumber(v) > GAME_CAP then any = true end end
    if not any then return false end
    local t = now()
    if t >= last_mate_check and t - last_mate_check < MATE_CHECK_TICKS then return false end
    last_mate_check = t
    local started = false
    for race, h in pairs(count_herds()) do
        local cap = species_cap(race)
        if h.adults + h.young >= GAME_CAP and h.adults + h.young < cap and #h.females > 0 and #h.males > 0
                and h.young <= YOUNG_LIMIT * (h.adults + h.young) then
            local at = {}
            for _, m in ipairs(h.males) do
                if mate_eligible(m) then at[m.pos.x .. ',' .. m.pos.y .. ',' .. m.pos.z] = m end
            end
            for _, f in ipairs(h.females) do
                if f.pregnancy_timer == 0 and mate_eligible(f) then
                    local partner
                    for dx = -1, 1 do
                        for dy = -1, 1 do
                            partner = partner or at[(f.pos.x + dx) .. ',' .. (f.pos.y + dy) .. ',' .. f.pos.z]
                        end
                    end
                    if partner and math.random() < MATE_CHANCE then
                        mod_conceive(f, partner)
                        started = true
                    end
                end
            end
        end
    end
    return started
end

-- Once a day: a warning when a species reaches 90 % of the cap in force,
-- once per species and cap value (state.grenze_gewarnt[race] = cap)
function cap_warnings()
    local warned = state.grenze_gewarnt or {}
    state.grenze_gewarnt = warned
    local changed = false
    for race, h in pairs(count_herds()) do
        local cap = species_cap(race)
        local k = key(race)
        if h.adults + h.young >= CAP_WARN_SHARE * cap and (warned[k] or 0) < cap then
            warned[k] = cap
            changed = true
            local cr = df.creature_raw.find(race)
            local name = cr and cr.name[1] or '?'
            name = name:sub(1, 1):upper() .. name:sub(2)
            dfhack.gui.showAnnouncement(T(cap <= GAME_CAP and 'cap_warn_game' or 'cap_warn_mod', name, h.adults + h.young, cap, cap),
                COLOR_YELLOW)
        end
    end
    return changed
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

    -- Fallback only (see create_histfig_native).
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

    -- DF's own way (unit::create_nemesis: important, inplay, just_born), as
    -- rome of oxtrot (DFHack team) advised on 2026-12-15. Returns nil if
    -- this DFHack has no such method; the own Lua code is the fallback then.
    local function create_histfig_native(u)
        local ok_m, method = pcall(function() return u.create_nemesis end)
        if not ok_m or not method then return nil end
        local nem = u:create_nemesis(0, 1, false)
        if nem and nem.figure then return nem.figure end
        if u.hist_figure_id ~= -1 then return df.historical_figure.find(u.hist_figure_id) end
    end

    local function ensure_histfig(u)
        if u.hist_figure_id ~= -1 then
            return df.historical_figure.find(u.hist_figure_id)
        end
        local ok_n, native = pcall(create_histfig_native, u)
        if ok_n and native then return native end
        if not ok_n then
            dfhack.printerr('bloodlines: create_nemesis failed, using own code: ' .. tostring(native))
        end
        -- a failed call may still have made the figure
        if u.hist_figure_id ~= -1 then return df.historical_figure.find(u.hist_figure_id) end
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
    local ok, layer = pcall(layer_at, mother.pos)
    state.pregnancies[key(mother.id)] = {
        father = father and father.id or -1,
        method = method,
        tick = now(),
        tiefe = ok and layer >= 0 and layer or nil,   -- underground layer at conception
    }
    if method ~= 'gene' then
        dfhack.printerr(('bloodlines: father of %s determined only by %s: %s'):format(
            unit_label(mother), method, father and unit_label(father) or 'none found'))
    end
    -- an infertile parent: the mod ends the conception at once (section 7f)
    local ok_f, ended = pcall(check_infertile_mating, mother, father and father.id or -1)
    if ok_f and ended then state.pregnancies[key(mother.id)] = nil end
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

-- The nickname the mod gives a young: a name from the lists (kept in its
-- record, so a removed name comes back the same) or its generation code
function auto_nickname(u, c)
    c.race = c.race or u.race
    if name_style(u.race) == 'list' then
        if c.nick then return c.nick end
        local ok, name = pcall(pick_list_name, u)
        if ok and name then
            c.nick = name
            return name
        end
    end
    return nickname(c.gen or 1, c.wurf or '?', c.nr or 0)
end

-- Founders = 0, young = higher parent generation + 1
local function generation_of(id, depth)
    depth = depth or 0
    if not id or id == -1 or depth > 60 then return 0 end
    local c = state.children[key(id)]
    if not c then return 0 end
    if not c.gen then
        c.gen = 1 + math.max(generation_of(c.mother, depth + 1), generation_of(c.father, depth + 1))
        big_changed('children', key(id))
    end
    return c.gen
end

-------------------------------------------------------------------------------
-- Name lists: real names for nicknames instead of "G3 B4"
--
-- Text files named by the creature ID from the raws (DOG.txt, SHEEP.txt,
-- BIRD_CHICKEN.txt ...) or ALL for every species; anything after a dot is a
-- name for the list (HORSE.racehorses.txt, ALL.dwarven.txt). Inside: sections
-- [male], [female] and [any] (lines before the first section count as
-- [any]), one name per line, # starts a comment. Found in:
--   1. dfhack-config/bloodlines/names/ (the player's own, survives updates)
--   2. every installed or active mod with a folder bloodlines_names/
--      (name packs on the Workshop; Bloodlines brings its own lists there)
-- Besides, the legends of the world: names of the gods, rulers and beasts the
-- fortress's civilisation knows. Every file can be switched off in the
-- settings; the rest is merged. A species uses its own names first, then the
-- ones for every species; when every name is taken, a used name gets a
-- number: "Bella II".
NAMES_SUBDIR = 'bloodlines_names'
PLAYER_NAMES_DIR = 'dfhack-config/bloodlines/names'
NAME_MAX_LEN = 20
NAME_SECTIONS = {male = true, female = true, any = true}

NAME_CACHE = nil   -- the merged lists, built on first use (see name_lists)

-- one file into lists[ID] = {male = {...}, female = {...}, any = {...}};
-- seen[ID][section][name] avoids duplicates; returns names added, skipped
function read_name_file(path, species, lists, seen)
    local f = io.open(path, 'rb')
    if not f then return 0, 0 end
    local text = f:read('*a') or ''
    f:close()
    text = text:gsub('^\239\187\191', '')   -- UTF-8 byte order mark
    local added, skipped, section = 0, 0, 'any'
    lists[species] = lists[species] or {male = {}, female = {}, any = {}}
    seen[species] = seen[species] or {male = {}, female = {}, any = {}}
    for line in (text .. '\n'):gmatch('([^\n]*)\n') do
        line = line:gsub('#.*$', ''):match('^%s*(.-)%s*$')
        local head = line:match('^%[(%a+)%]$')
        if head then
            section = NAME_SECTIONS[head:lower()] and head:lower() or 'any'
        elseif line ~= '' then
            -- the game's character set: names with letters it lacks are left out
            local ok, name = pcall(dfhack.utf2df, line)
            if ok and name and #name <= NAME_MAX_LEN and not (name:find('?', 1, true) and not line:find('?', 1, true)) then
                if not seen[species][section][name] then
                    seen[species][section][name] = true
                    table.insert(lists[species][section], name)
                    added = added + 1
                end
            else
                skipped = skipped + 1
            end
        end
    end
    return added, skipped
end

-- all .txt files of one folder: a source entry for the settings tab with
-- one entry per file {id, key, lists = {male, female, any}, names, skipped}
function read_name_dir(dir, label)
    local source = {label = label, path = dir, files = {}, names = 0, skipped = 0}
    local files = dfhack.filesystem.listdir(dir) or {}
    table.sort(files)
    for _, file in ipairs(files) do
        local stem = file:match('^(.+)%.[tT][xX][tT]$')
        if stem then
            local id, tag = stem:match('^([^%.]+)%.(.+)$')
            id = (id or stem):upper()
            local lists, seen = {}, {}
            local added, skipped = read_name_file(dir .. '/' .. file, id, lists, seen)
            table.insert(source.files, {id = id, tag = tag, key = label .. ':' .. stem:upper(),
                lists = lists[id], names = added, skipped = skipped})
            source.names = source.names + added
            source.skipped = source.skipped + skipped
        end
    end
    return source
end

-- first letter upper case, in the game's character set
function capitalize_df(name)
    local ok, first = pcall(dfhack.upperCp437, name:sub(1, 1))
    return (ok and first or name:sub(1, 1):upper()) .. name:sub(2)
end

-- The legends of this world as a name source: first names of the figures
-- the fortress's civilisation knows of -
--   gods: the gods of the civilisation
--   rulers: everyone who held an office in it or in the fortress (monarchs too)
--   generals: who led the winning side of a battle the civilisation fought
--   heroes: who killed many (LEGEND_NOTABLE notable kills or LEGEND_KILLS in all)
--   beasts: megabeasts, titans, forgotten beasts and demons
-- Read once per loaded world (the cache is dropped on unload); only the
-- figures and the battles are walked, not the whole history.
LEGEND_NOTABLE = 3
LEGEND_KILLS = 10
function read_world_names()
    local source = {label = 'world', files = {}, names = 0, skipped = 0, kinds = {}}
    local list = {male = {}, female = {}, any = {}}
    local seen, taken, count = {}, {}, 0
    local function add(hf, kind)
        if not hf or taken[hf.id] then return end
        local name = hf.name.first_name or ''
        if name == '' or #name > NAME_MAX_LEN then return end
        taken[hf.id] = true
        name = capitalize_df(name)
        local section = hf.sex == 1 and 'male' or hf.sex == 0 and 'female' or 'any'
        if seen[section .. ':' .. name] then return end
        seen[section .. ':' .. name] = true
        table.insert(list[section], name)
        source.kinds[kind] = (source.kinds[kind] or 0) + 1
        count = count + 1
    end
    local ok = pcall(function()
        local civ, group = df.global.plotinfo.civ_id, df.global.plotinfo.group_id
        local ent = df.historical_entity.find(civ)
        if ent then
            for _, id in ipairs(ent.relations.deities) do add(df.historical_figure.find(id), 'gods') end
        end
        local POS, FORMER = df.histfig_entity_link_type.POSITION, df.histfig_entity_link_type.FORMER_POSITION
        local beast_flags = {'HAS_ANY_MEGABEAST', 'HAS_ANY_TITAN', 'HAS_ANY_FEATURE_BEAST', 'HAS_ANY_DEMON'}
        local beast_race = {}
        local function is_beast(race)
            if race < 0 then return false end
            if beast_race[race] == nil then
                local cr = df.creature_raw.find(race)
                local beast = false
                for _, f in ipairs(beast_flags) do
                    local ok2, v = pcall(function() return cr.flags[f] end)
                    if ok2 and v then beast = true break end
                end
                beast_race[race] = beast
            end
            return beast_race[race]
        end
        local function kills(hf)
            local k = hf.info and hf.info.kills
            if not k then return 0, 0 end
            local total = #k.events
            for _, n in ipairs(k.killed_count) do total = total + n end
            return #k.events, total
        end
        for _, hf in ipairs(df.global.world.history.figures) do
            local ruler = false
            for _, link in ipairs(hf.entity_links) do
                if link.entity_id == civ or (group ~= -1 and link.entity_id == group) then
                    local t = link:getType()
                    if t == POS or t == FORMER then ruler = true break end
                end
            end
            if ruler then
                add(hf, 'rulers')
            elseif is_beast(hf.race) then
                add(hf, 'beasts')
            else
                local notable, total = kills(hf)
                if notable >= LEGEND_NOTABLE or total >= LEGEND_KILLS then add(hf, 'heroes') end
            end
        end
        -- generals who won a battle of the civilisation: the side that lost
        -- the smaller share of its fighters won
        local BATTLE = df.history_event_collection_type.BATTLE
        local WAR_EVENTS = {[df.history_event_type.WAR_ATTACKED_SITE] = true,
            [df.history_event_type.WAR_FIELD_BATTLE] = true}
        local function losses(counts, deaths)
            local c, d = 0, 0
            for i = 0, #counts - 1 do c, d = c + counts[i], d + (deaths[i] or 0) end
            return c > 0 and d / c or 1
        end
        for _, col in ipairs(df.global.world.history.event_collections.all) do
            if col:getType() == BATTLE then
                for _, ev_id in ipairs(col.events) do
                    local ev = df.history_event.find(ev_id)
                    if ev and WAR_EVENTS[ev:getType()] and (ev.attacker_civ == civ or ev.defender_civ == civ) then
                        local att = losses(col.attacker_squad_counts, col.attacker_squad_deaths)
                        local def = losses(col.defender_squad_counts, col.defender_squad_deaths)
                        local winner = att < def and ev.attacker_general_hf or def < att and ev.defender_general_hf or -1
                        if winner ~= -1 then add(df.historical_figure.find(winner), 'generals') end
                        break
                    end
                end
            end
        end
    end)
    if ok or count > 0 then
        table.insert(source.files, {id = 'ALL', tag = 'legends', key = 'world:ALL.LEGENDS',
            lists = list, names = count, skipped = 0})
        source.names = count
    end
    return source
end

-- Is a list file switched off in the Names tab? (per fortress)
function name_file_off(file_key)
    return (state.names_off or {})[file_key] == true
end

function set_name_file_off(file_key, off)
    state.names_off = state.names_off or {}
    state.names_off[file_key] = off or nil
end

-- The merged name lists of every file that is switched on:
-- {lists = {[ID] = {male, female, any}}, sources = {...}}. The files are read
-- once (reload: read them again); merging again is cheap.
function name_lists(reload)
    if not NAME_CACHE or reload then
        local sources = {}
        if not dfhack.filesystem.isdir(PLAYER_NAMES_DIR) then
            pcall(dfhack.filesystem.mkdir_recursive, PLAYER_NAMES_DIR)
        end
        table.insert(sources, read_name_dir(PLAYER_NAMES_DIR, 'player'))
        local ok, mod_paths = pcall(function()
            return require('script-manager').get_mod_paths(NAMES_SUBDIR)
        end)
        for _, mp in ipairs(ok and mod_paths or {}) do
            table.insert(sources, read_name_dir(mp.path, mp.id))
        end
        local ok2, world = pcall(read_world_names)
        if ok2 and world then table.insert(sources, world) end
        NAME_CACHE = {sources = sources}
    end
    local lists, seen = {}, {}
    for _, src in ipairs(NAME_CACHE.sources) do
        for _, file in ipairs(src.files) do
            if not name_file_off(file.key) and file.lists then
                local into = lists[file.id] or {male = {}, female = {}, any = {}}
                local have = seen[file.id] or {male = {}, female = {}, any = {}}
                lists[file.id], seen[file.id] = into, have
                for section in pairs(NAME_SECTIONS) do
                    for _, name in ipairs(file.lists[section] or {}) do
                        if not have[section][name] then
                            have[section][name] = true
                            table.insert(into[section], name)
                        end
                    end
                end
            end
        end
    end
    NAME_CACHE.lists = lists
    return NAME_CACHE
end

function forget_name_lists() NAME_CACHE = nil end

-- 'list' (names from the lists) or 'gen' (generation codes) for a species:
-- its own choice in the settings, else the fortress-wide one
function name_style(race)
    local t = race and race_token(race)
    local own = t and (state.name_style_sp or {})[t]
    if own == 'list' or own == 'gen' then return own end
    local v = state.name_style
    if v == 'list' or v == 'gen' then return v end
    return DEFAULTS.name_style
end

function set_species_name_style(race, style)
    local t = race_token(race)
    if not t then return end
    state.name_style_sp = state.name_style_sp or {}
    state.name_style_sp[t] = style
end

-- when a species' own names are used up: 'all' (the list for all species,
-- then numbers) or 'species' (only its own names, numbered)
function name_fallback()
    local v = state.name_fallback
    if v == 'all' or v == 'species' then return v end
    return DEFAULTS.name_fallback
end

ROMAN = {'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI', 'XII', 'XIII', 'XIV', 'XV', 'XVI', 'XVII', 'XVIII', 'XIX', 'XX'}

-- Nicknames taken in a species: of every animal of it on the map, alive or
-- dead, and the names the mod gave to its recorded young
function names_in_use(race)
    local used = {}
    for _, u in ipairs(df.global.world.units.all) do
        if u.race == race and (u.name.nickname or '') ~= '' then used[u.name.nickname] = true end
    end
    for _, c in pairs(state.children) do
        if c.nick and c.race == race then used[c.nick] = true end
    end
    for _, rec in pairs(state.founder_nicks or {}) do
        if rec.nick and rec.race == race then used[rec.nick] = true end
    end
    return used
end

-- the free names of one list section set: own sex first, then [any]
function free_names(entry, sex, used, out)
    if not entry then return out end
    for _, section in ipairs({sex, 'any'}) do
        for _, name in ipairs(section and entry[section] or {}) do
            if not used[name] and not out.seen[name] then
                out.seen[name] = true
                table.insert(out, name)
            end
        end
    end
    return out
end

-- A random free name for a unit, or nil when no list has any name for it.
-- skip: a name not to give again (the dialog's "another name")
function pick_list_name(u, skip, used)
    local token = race_token(u.race)
    local lists = name_lists().lists
    local sex = dfhack.units.isFemale(u) and 'female' or dfhack.units.isMale(u) and 'male' or nil
    used = used or names_in_use(u.race)
    if skip then used[skip] = true end
    local own = token and lists[token]
    local own_names = free_names(own, sex, {}, {seen = {}})
    -- 'species': a species with its own list only uses that one and numbers
    -- its names when they run out; 'all': the list for all species first
    local species_only = name_fallback() == 'species' and #own_names > 0
    local pool = free_names(own, sex, used, {seen = {}})
    if #pool == 0 and not species_only then pool = free_names(lists.ALL, sex, used, {seen = {}}) end
    if #pool > 0 then return pool[math.random(#pool)] end
    -- every name is taken: a used one with a number, "Bella II"
    local all = own_names
    if not species_only then free_names(lists.ALL, sex, {}, all) end
    if #all == 0 then return nil end
    for _ = 1, 20 do
        local base = all[math.random(#all)]
        for _, numeral in ipairs(ROMAN) do
            local name = base .. ' ' .. numeral
            if #name <= NAME_MAX_LEN + 6 and not used[name] then return name end
        end
    end
    return nil
end

-- For young recorded without a litter (born before nicknames existed or while
-- they were off): rebuild litters (same mother, born close together), give
-- them the next free letters in birth order and set nicknames. Young that
-- already have a litter but no nickname (e.g. after remove_nicknames) get
-- their nickname back. Returns the number of young named and of litters found.
-- Founders and animals brought in have no litter, so no generation code; with
-- name lists they get a name too. state.founder_nicks[id] = {nick, race}
-- remembers it, so that removing and giving again brings the same name.
-- race: only this species
function name_founders(race)
    state.founder_nicks = state.founder_nicks or {}
    local named = 0
    for _, u in ipairs(df.global.world.units.active) do
        if (not race or u.race == race) and dfhack.units.isFortControlled(u) and dfhack.units.isAnimal(u) and not dfhack.units.isCitizen(u)
            and not dfhack.units.isDead(u) and not state.children[key(u.id)]
            and (u.name.nickname or '') == '' and nicknames_for(u.race) and name_style(u.race) == 'list' then
            local rec = state.founder_nicks[key(u.id)]
            local name = rec and rec.nick
            if not name then
                local ok, picked = pcall(pick_list_name, u)
                name = ok and picked or nil
            end
            if name then
                state.founder_nicks[key(u.id)] = {nick = name, race = u.race}
                dfhack.units.setNickname(u, name)
                named = named + 1
            end
        end
    end
    return named
end

local function backfill_nicknames()
    big_changed('children')   -- litters and generations are written below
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
        if not dfhack.units.isDead(u) and (u.name.nickname or '') == '' and nicknames_for(u.race) then
            dfhack.units.setNickname(u, auto_nickname(u, c))
            named = named + 1
        end
    end
    for child_id, c in pairs(state.children) do
        local u = df.unit.find(tonumber(child_id))
        if u and c.wurf and c.nr and dfhack.units.isFortControlled(u) and not dfhack.units.isDead(u)
            and (u.name.nickname or '') == '' and nicknames_for(u.race) then
            c.gen = c.gen or generation_of(tonumber(child_id))
            dfhack.units.setNickname(u, auto_nickname(u, c))
            named = named + 1
        end
    end
    named = named + name_founders()
    return named, litters
end

-- Removes the nicknames the mod gave (pattern "G3 B4") from recorded young, so
-- that DFHack's autobutcher, which skips named animals, can take them again.
-- Nicknames the player gave stay. Returns the number of young changed.
-- outside_only: only animals whose species is not in the breeding programme
local function remove_nicknames(outside_only)
    local removed = 0
    for child_id, c in pairs(state.children) do
        local u = df.unit.find(tonumber(child_id))
        local nick = u and u.name.nickname or ''
        if nick ~= '' and not dfhack.units.isDead(u) and not (outside_only and in_programme(u.race))
            and ((c.gen and c.wurf and c.nr and nick == nickname(c.gen, c.wurf, c.nr))
                 or (c.nick and nick == c.nick) or nick:match('^G%d+ %u+%d+$')) then
            dfhack.units.setNickname(u, '')
            removed = removed + 1
        end
    end
    for id, rec in pairs(state.founder_nicks or {}) do
        local u = df.unit.find(tonumber(id))
        if not u or dfhack.units.isDead(u) then
            state.founder_nicks[id] = nil
        elseif rec.nick and u.name.nickname == rec.nick and not (outside_only and in_programme(u.race)) then
            dfhack.units.setNickname(u, '')
            removed = removed + 1
        end
    end
    return removed
end

-- New names for one species from the lists as they are now (e.g. after
-- switching lists in the Names tab): the names the mod gave - list names and
-- generation codes - are dropped and picked again; names the player gave
-- stay, and so do the names of dead animals (pedigrees keep them). Returns
-- the number of animals named.
function rename_species(race)
    big_changed('children')
    state.founder_nicks = state.founder_nicks or {}
    local young = {}
    for child_id, c in pairs(state.children) do
        local u = df.unit.find(tonumber(child_id))
        if u and u.race == race and not dfhack.units.isDead(u) and dfhack.units.isFortControlled(u) then
            local nick = u.name.nickname or ''
            if nick == '' or (c.nick and nick == c.nick) or nick:match('^G%d+ %u+%d+$')
                or (c.gen and c.wurf and c.nr and nick == nickname(c.gen, c.wurf, c.nr)) then
                c.nick = nil
                dfhack.units.setNickname(u, '')
                table.insert(young, {u = u, c = c})
            end
        end
    end
    for id, rec in pairs(state.founder_nicks) do
        local u = df.unit.find(tonumber(id))
        if u and u.race == race and not dfhack.units.isDead(u) then
            if rec.nick and u.name.nickname == rec.nick then dfhack.units.setNickname(u, '') end
            state.founder_nicks[id] = nil
        end
    end
    if not nicknames_for(race) then return 0 end
    local named = 0
    for _, y in ipairs(young) do
        dfhack.units.setNickname(y.u, auto_nickname(y.u, y.c))
        named = named + 1
    end
    return named + name_founders(race)
end

-- Inbreeding coefficient after Wright, from the recorded pedigree. Unknown
-- parents (founders, animals brought in) count as unrelated. A higher unit
-- id means a younger animal.

local function parents_of(id)
    local c = state.children[key(id)]
    if c then return c.mother or -1, c.father or -1 end
    -- not recorded by the mod (e.g. born before it ran): the game's own
    -- parent links, often only the mother
    local ok, u = pcall(function() return df.unit.find(id) end)
    if ok and u then
        local rel = u.relationship_ids
        return rel.Mother or -1, rel.Father or -1
    end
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

-- Text for an outstanding or weak young animal, or nil.
-- remarkable: list of {a = attribute, above_max = bool, weight = n}
-- poor: {physical = {attributes}, mental = {attributes}, inbred = bool};
-- physical defects and inbreeding make the young "sickly", mental defects "dull"
local function birth_text(name, remarkable, poor)
    local sickly = #poor.physical > 0 or poor.inbred
    local dull = #poor.mental > 0
    local condition, reasons
    if sickly or dull then
        condition = (sickly and dull) and T('cond_both') -- EN: "sickly and dull"
            or sickly and T('cond_sickly') or T('cond_dull') -- EN: "sickly" | "dull"
        local names = {}
        for _, a in ipairs(poor.physical) do table.insert(names, T('attr_' .. a):lower()) end
        for _, a in ipairs(poor.mental) do table.insert(names, T('attr_' .. a):lower()) end
        local list
        if #names == 1 then list = names[1]
        elseif #names == 2 then list = names[1] .. ', ' .. names[2]
        elseif #names > 2 then list = T('reasons_more', names[1] .. ', ' .. names[2]) end -- EN: "%s and more"
        local parts = {}
        if list then table.insert(parts, T('reason_poor', list)) end -- EN: "poor %s"
        if poor.inbred then table.insert(parts, T('reason_inbred')) end -- EN: "inbred"
        reasons = table.concat(parts, ', ')
    end
    if #remarkable == 0 then
        return condition and T('birth_poor', condition, name, reasons) or nil -- EN: "A %s %s was born (%s)."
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
    if condition then return T(k .. '_poor', traits, condition, name, reasons) end
    return T(k, traits, name)
end

-- Everything that happens to a new young animal (birth or hatching).
-- litter = {letter, n} for fortress animals, nil otherwise.
-- layer: underground layer the mother conceived in (section 7c), nil = surface
-- litter_key: the same for all young of one litter or clutch (section 7c)
-- Name of a parent no longer on the map, from its historical figure, or nil
function parent_name_from_histfig(unit_id)
    if not unit_id or unit_id == -1 then return nil end
    for _, hf in ipairs(df.global.world.history.figures) do
        if hf.unit_id == unit_id then
            local ok, name = pcall(dfhack.translation.translateName, hf.name, false)
            local cr = df.creature_raw.find(hf.race)
            local species = cr and cr.name[0] or ''
            if ok and name and name ~= '' then return name .. ', ' .. species end
            return species ~= '' and species or nil
        end
    end
end

-- Recorded young without a father whose father the game knows: the father
-- is filled in (once per load; the genes stay as they were inherited)
function backfill_parents()
    local n = 0
    for k, rec in pairs(state.children or {}) do
        if rec.father == -1 then
            local u = df.unit.find(tonumber(k))
            local f = u and u.relationship_ids.Father or -1
            if f ~= -1 then
                rec.father = f
                local fu = df.unit.find(f)
                rec.fname = fu and dfhack.units.getReadableName(fu) or parent_name_from_histfig(f)
                n = n + 1
            end
        end
    end
    if n > 0 then big_changed('children') end
    return n
end

local function process_offspring(u, mother_id, father_id, method, litter, layer, litter_key)
    -- the game keeps the parents too, also a father who has left the map
    -- since (found 2026-12-18: elk bird hatchlings of a father gone wild)
    if father_id == -1 then father_id = u.relationship_ids.Father end
    if mother_id == -1 then mother_id = u.relationship_ids.Mother end
    local mother = mother_id ~= -1 and df.unit.find(mother_id) or nil
    local father = father_id ~= -1 and df.unit.find(father_id) or nil
    local record = {mother = mother_id, father = father_id, method = method, race = u.race,
        mname = mother and dfhack.units.getReadableName(mother) or parent_name_from_histfig(mother_id),
        fname = father and dfhack.units.getReadableName(father) or parent_name_from_histfig(father_id)}
    state.children[key(u.id)] = record   -- filled in below, before the next save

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
        local ok_r, rates = pcall(mutation_rates, u, mother_id, father_id,
            inbreeding_coefficient(mother_id, father_id), layer, litter_key)
        if not ok_r then rates = nil end
        local mother_genotype = get_genotype(mother, mother_id, (mother or u).race, (mother or u).caste)
        local father_genotype = get_genotype(father, father_id, (father or u).race, (father or u).caste)
        inherit_mendel(u, mother_genotype, father_genotype, rates)
        local ok, err = pcall(inherit_size, u, mother, mother_id, father, father_id, rates)
        if not ok then dfhack.printerr('bloodlines: size inheritance failed: ' .. tostring(err)) end
        ok, err = pcall(inherit_metabolism, u, mother, mother_id, father, father_id, rates)
        if not ok then dfhack.printerr('bloodlines: metabolism inheritance failed: ' .. tostring(err)) end
        ok, err = pcall(inherit_wool, u, mother, mother_id, father, father_id, rates)
        if not ok then dfhack.printerr('bloodlines: wool inheritance failed: ' .. tostring(err)) end
        ok, err = pcall(inherit_fertility, u, mother, mother_id, father, father_id, rates)
        if not ok then dfhack.printerr('bloodlines: fertility inheritance failed: ' .. tostring(err)) end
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
        if nicknames_for(u.race) and (u.name.nickname or '') == '' then
            dfhack.units.setNickname(u, auto_nickname(u, record))
        end
    end

    -- inbreeding
    local coi = inbreeding_coefficient(mother_id, father_id)
    record.coi_e4 = math.floor(coi * 10000 + 0.5)
    local factor = INBREEDING_FACTOR[inbreeding_mode()]
    local poor = {physical = {}, mental = {}, inbred = false}
    record.penalty = 0   -- percent taken off the fitness attributes at birth
    if factor and coi > 0 then
        record.penalty = math.floor(coi * factor * 100 + 0.5)
        local keep = 1 - coi * factor
        for _, a in ipairs(FITNESS) do
            local obj = u.body.physical_attrs[a]
            obj.value = math.floor(obj.value * keep + 0.5)
            obj.max_value = math.floor(obj.max_value * keep + 0.5)
        end
        poor.inbred = coi >= SICKLY_COI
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
                        table.insert(kind == 'p' and poor.physical or poor.mental, a)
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
    big_changed('children', key(u.id))   -- the record is complete now
    if dfhack.units.isFortControlled(u) then
        local text = birth_text(dfhack.units.getReadableName(u), remarkable, poor)
        if text then table.insert(pending_announcements, {text = text, unit = u.id}) end
        pcall(link_game_birth, u)
    end
end

-- Birth announcements linked to their animal. DF's own zoom goes to a fixed
-- position, which an animal has long left by the time the player clicks. The
-- mod keeps moving the position of its announcements to where the animal is
-- now, so a click on one jumps to the animal. The links are saved, so this
-- works after loading too. (The mod does not open the unit sheet itself:
-- setting the sheet's fields from outside crashed the game once.)
announce_watch_generation = announce_watch_generation or 0   -- global: see loop_generation
local flush_announcements
do
    local MAX_LINKED = 40        -- newest announcements kept up to date
    local WATCH_FRAMES = 10      -- how often the positions are updated: an animal moves a
                                 -- tile or two in that time, the click still lands on it

    local function linked()
        state.meldungen = state.meldungen or {}
        return state.meldungen
    end

    local function watch(generation)
        if generation ~= announce_watch_generation or not dfhack.isMapLoaded() then return end
        local links = linked()
        -- nothing moves while the game is paused
        for i = df.global.pause_state and 0 or #links, 1, -1 do
            local r = df.report.find(links[i].r)
            local u = df.unit.find(links[i].u)
            if not r or not u or dfhack.units.isDead(u) or not dfhack.units.isActive(u) then
                table.remove(links, i)
            else
                local pos = u.pos
                local x = pos.x
                if x >= 0 then
                    local rpos = r.pos
                    rpos.x, rpos.y, rpos.z = x, pos.y, pos.z
                end
            end
        end
        if #links == 0 or not state.enabled or not setting('announce_follow', DEFAULTS.announce_follow) then return end
        dfhack.timeout(WATCH_FRAMES, 'frames', function() watch(generation) end)
    end

    -- (Re)starts the watch; an older one, also of an earlier run, ends.
    -- Global like announce_watch_generation (the local limit of the main chunk).
    function start_announce_watch()
        announce_watch_generation = announce_watch_generation + 1
        watch(announce_watch_generation)
    end

    -- The game's own birth announcement ("... has given birth to ...",
    -- "... have hatched") points at the place of birth. It is linked to the
    -- first young found there, so a click on it jumps to the young too (no
    -- extra announcement). Matched by type, time (last two days) and place.
    function link_game_birth(u)
        if not setting('announce_follow', DEFAULTS.announce_follow) or u.pos.x < 0 then return end
        local links = linked()
        local taken = {}
        for _, l in ipairs(links) do taken[l.r] = true end
        local rs = df.global.world.status.reports
        local year, tick = df.global.cur_year, df.global.cur_year_tick
        for i = #rs - 1, math.max(0, #rs - 60), -1 do
            local r = rs[i]
            if r.type == df.announcement_type.BIRTH_ANIMAL and not taken[r.id]
                and r.year == year and r.time <= tick and tick - r.time <= 2400
                and r.pos.z == u.pos.z and math.abs(r.pos.x - u.pos.x) <= 3 and math.abs(r.pos.y - u.pos.y) <= 3 then
                table.insert(links, {r = r.id, u = u.id})
                if #links > MAX_LINKED then table.remove(links, 1) end
                request_persist()
                start_announce_watch()
                return true
            end
        end
    end

    -- Shows an announcement about an animal; linked to it if the setting is on
    local function announce(text, unit_id)
        local u = unit_id and df.unit.find(unit_id)
        if u and u.pos.x >= 0 and setting('announce_follow', DEFAULTS.announce_follow) then
            local flags = df.announcement_flags:new()
            flags.D_DISPLAY = true
            flags.ALERT = true
            local ok, index = pcall(dfhack.gui.makeAnnouncement, df.announcement_type.REACHED_PEAK,
                flags, u.pos, text, COLOR_YELLOW, true)
            flags:delete()
            if ok and index and index >= 0 then
                local r = df.global.world.status.reports[index]
                r.zoom_type = df.report_zoom_type.Generic
                local links = linked()
                table.insert(links, {r = r.id, u = unit_id})
                if #links > MAX_LINKED then table.remove(links, 1) end
                request_persist()
                start_announce_watch()
                return
            end
        end
        dfhack.gui.showAnnouncement(text, COLOR_YELLOW)
    end

    -- Shows the collected announcements; identical ones become "... (x3)"
    function flush_announcements()
        if #pending_announcements == 0 then return end
        local count, order, unit = {}, {}, {}
        for _, a in ipairs(pending_announcements) do
            if not count[a.text] then
                table.insert(order, a.text)
                unit[a.text] = a.unit
            end
            count[a.text] = (count[a.text] or 0) + 1
        end
        for _, t in ipairs(order) do
            announce(count[t] > 1 and T('announce_repeat', t, count[t]) or t, unit[t]) -- EN: "%s (x%d)"
        end
        pending_announcements = {}
    end
end

-- Grazers going hungry (the game only says it once they starve, in the
-- DFHack panel). A grazer on a pasture with too little grass, like a pair
-- in a two-tile breeding box, starves within a few weeks while nobody
-- watches (2026-12: the user's draltha pair). Once a day: one announcement
-- per pasture when an animal gets hungry, another when it starves; with
-- 'pause' the game pauses at the second one.
HUNGER_WARN, HUNGER_STARVE, HUNGER_CALM = 50000, 75000, 40000

-- "G1 A1 (draltha)", or the species alone without a nickname
function short_animal_name(u)
    local cr = df.creature_raw.find(u.race)
    local species = cr and cr.name[0] or '?'
    local nick = u.name.nickname
    return nick ~= '' and nick .. ' (' .. species .. ')' or species
end

-- Is an animal away from its pasture? Returns the level difference
-- (0 = beside it on the same level), nil when it stands on the pasture.
function off_pasture(u, zone)
    if not zone or u.pos.x < 0 then return nil end
    if u.pos.z == zone.z and dfhack.buildings.containsTile(zone, u.pos.x, u.pos.y) then return nil end
    return u.pos.z - zone.z
end
function hunger_alarm_daily()
    local mode = setting('hunger_alarm', DEFAULTS.hunger_alarm)
    if mode == 'off' then return false end
    state.hunger_warned = state.hunger_warned or {}
    local warned, changed = state.hunger_warned, false
    local groups, order = {}, {}
    local seen = {}
    for _, u in ipairs(df.global.world.units.active) do
        if dfhack.units.isFortControlled(u) and dfhack.units.isAnimal(u) and not dfhack.units.isCitizen(u)
            and dfhack.units.isActive(u) and not dfhack.units.isDead(u) and is_grazer(u) then
            local k = key(u.id)
            seen[k] = true
            local hunger = u.counters2.hunger_timer
            local level = hunger >= HUNGER_STARVE and 2 or hunger >= HUNGER_WARN and 1 or 0
            if level == 0 and warned[k] and hunger < HUNGER_CALM then
                warned[k] = nil
                changed = true
            elseif level > (warned[k] or 0) then
                warned[k] = level
                changed = true
                local zone = pasture_of(u)
                local away = zone and off_pasture(u, df.building.find(zone))
                local g = away and ('away' .. u.id) or zone or -1   -- a stuck animal gets its own line
                if not groups[g] then groups[g] = {zone = zone, units = {}, level = 0, away = away} table.insert(order, g) end
                table.insert(groups[g].units, u)
                groups[g].level = math.max(groups[g].level, level)
            end
        end
    end
    for k in pairs(warned) do
        if not seen[k] then warned[k] = nil changed = true end
    end
    for _, g in ipairs(order) do
        local grp = groups[g]
        local names = {}
        for i, u in ipairs(grp.units) do
            if i > 3 then break end
            table.insert(names, short_animal_name(u))
        end
        local who = table.concat(names, ', ')
        if #grp.units > 3 then who = T('reasons_more', who) end -- EN: "%s and more"
        local zone = grp.zone and df.building.find(grp.zone)
        local text
        if grp.away then
            -- grass enough, but it cannot get there (up a tree, walled in ...)
            local dz = grp.away
            local how = dz > 0 and T('hunger_levels_up', dz) or dz < 0 and T('hunger_levels_down', -dz) -- EN: "%d level(s) above it" | "%d level(s) below it"
                or T('hunger_beside') -- EN: "beside it"
            text = T(grp.level == 2 and 'hunger_stuck_starving' or 'hunger_stuck_hungry', who, pasture_name(zone), how)
        else
            local where = zone and T('hunger_on', pasture_name(zone), pasture_stats(zone).grass) -- EN: "on %s (%d grass tiles)"
                or T('hunger_no_pasture') -- EN: "without a pasture"
            text = T(grp.level == 2 and 'hunger_starving' or 'hunger_hungry', who, where)
        end
        table.insert(pending_announcements, {text = text, unit = grp.units[1].id})
    end
    if #order > 0 then
        pcall(flush_announcements)   -- now, before the game pauses
        -- pause only for starving animals: the last chance, about three weeks
        -- before they die (hungry ones only get the announcement)
        local starving = false
        for _, g in ipairs(order) do if groups[g].level == 2 then starving = true end end
        if starving and mode == 'pause' then df.global.pause_state = true end
    end
    return changed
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
            process_offspring(u, mother_id, preg.father, preg.method, position, preg.tiefe,
                'b' .. mother_id .. ':' .. tostring(preg.tick))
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

    -- True if the mother of a clutch is dead or no longer on the map
    function clutch_orphaned(egg, rec)
        local id = egg.hatchling_mother_id
        if id == -1 then id = rec.mother or -1 end
        if id == -1 then return false end   -- unknown mother: cannot tell
        local u = df.unit.find(id)
        return not u or dfhack.units.isDead(u) or not dfhack.units.isActive(u)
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
                        local preg = mother and state.pregnancies[key(mother.id)]
                        pcall(size_clutch, egg, mother)   -- clutch size from the mother's genes
                        state.eggs[k] = {mother = mother and mother.id or -1, father = father and father.id or -1,
                            method = (mother or father) and 'gene' or 'unbekannt', race = egg.race,
                            x = x, y = y, z = z, n = egg.stack_size,
                            tiefe = preg and preg.tiefe}   -- layer at fertilization
                        -- only once, when the clutch is first seen: a player who
                        -- allows it again decides for himself
                        if eggs_protected() then egg.flags.forbid = true end
                        changed = true
                    end
                elseif x then
                    -- a clutch whose mother is gone (dead, gone wild and left
                    -- the map ...) is never brooded again: the protection
                    -- ends, so the eggs can go to the kitchen
                    if egg.flags.forbid and not rec.freed and clutch_orphaned(egg, rec) then
                        rec.freed = true
                        egg.flags.forbid = false
                        local cr = df.creature_raw.find(egg.race)
                        table.insert(pending_announcements, {text = T('announce_clutch_freed', -- EN: "A clutch of %d %s eggs has lost its mother. T..."
                            egg.stack_size, cr and cr.name[0] or '?')})
                        changed = true
                    end
                    if rec.x ~= x or rec.y ~= y or rec.z ~= z then
                        rec.x, rec.y, rec.z = x, y, z
                        changed = true
                    end
                    if egg.stack_size > rec.n then
                        -- the clutch got larger after it was first seen
                        rec.n = egg.stack_size
                        changed = true
                    elseif egg.stack_size < rec.n then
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
        -- a hatchling is only ever matched to a recorded clutch with eggs
        -- that hatched and are not matched yet; without one, the walk over
        -- all units (a millisecond per scan in a large fortress) finds nothing
        local open = false
        for _, rec in pairs(state.eggs) do
            if (rec.offen or 0) > 0 then open = true break end
        end
        if not open then return false end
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
                    process_offspring(u, rec.mother, rec.father, rec.method, position, rec.tiefe, 'e' .. best)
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

-- The daily update, in parts that run in separate scans, so that no single
-- frame carries all of it. Each part saves what it changed. The next part is
-- saved as well (state.day_step): a game saved and loaded in between goes on
-- with it, and none runs twice. {function, what failed (for the console)}
DAILY_STEPS = {
    {{'metabolism_all', 'metabolism'}},
    {{'hold_wild_while_brooding', 'holding training'}, {'grass_daily', 'grass measurement'}, {'hunger_alarm_daily', 'hunger alarm'}},
    {{'wool_all', 'wool'}, {'cap_warnings', 'cap warning'}, {'auto_sort_daily', 'sorting young'}},
}
function run_daily_step()
    for _, part in ipairs(DAILY_STEPS[state.day_step] or {}) do
        local ok, err = pcall(_ENV[part[1]])
        if not ok then dfhack.printerr(('bloodlines: %s failed: %s'):format(part[2], tostring(err))) end
    end
    state.day_step = state.day_step < #DAILY_STEPS and state.day_step + 1 or nil
end

-- One look at a recorded pregnancy that is still running; true if the state
-- changed. full: also compare the genes with the recorded father's.
function watch_pregnancy(u, preg, full)
    local changed = false
    -- a birth due soon gets its litter size from the mother's genes
    if u.pregnancy_timer <= 2 * POLL_TICKS and fertility_on() then
        local ok_b, err_b = pcall(prepare_birth, u)
        if not ok_b then dfhack.printerr('bloodlines: litter size failed: ' .. tostring(err_b)) end
    end
    local ok_r, undone = pcall(undo_remating, u, preg)
    if not ok_r then dfhack.printerr('bloodlines: remating fix failed: ' .. tostring(undone))
    elseif undone then changed = true end
    if full and by_genes(preg.method) then
        -- the game overwrites the genes if the mother is covered again:
        -- if they no longer belong to the recorded father, search again
        local father = df.unit.find(preg.father)
        if father and not genes_equal(u.pregnancy_genes, father.appearance.genes) then
            on_new_pregnancy(u)
            changed = true
        end
    end
    return changed
end

-- Runs every POLL_TICKS. Most scans only look at the recorded pregnancies
-- and the eggs, where a birth or a hatching must be seen quickly. The walk
-- over all units (new pregnancies, origin of animals) is a full scan, every
-- FULL_SCAN_TICKS: a pregnancy lasts half a year, and its father is found by
-- his genes, so it does not matter that it is noticed a little later.
local function scan()
    local changed = false
    -- a newer script version loaded into a running game may need new fields
    if (tonumber(state.format) or 0) < SAVE_FORMAT then migrate_state(state) end
    fill_missing_fields(state)
    if histfigs_on() and not state.hf_nachgeholt then
        local ok, err = pcall(backfill_histfigs)
        if not ok then dfhack.printerr('bloodlines: histfig backfill failed: ' .. tostring(err)) end
        state.hf_nachgeholt = true
        changed = true
    end
    pcall(restore_old_birth_slots)
    local t_scan = now()
    local full = not (t_scan >= last_full_scan and t_scan - last_full_scan < FULL_SCAN_TICKS)
    local ended = {}   -- [mother_id] = pregnancy that ended: birth (or the mother died or left)
    if full then
        last_full_scan = t_scan
        local pregnant = {}
        for _, u in ipairs(df.global.world.units.active) do
            if is_tracked(u) and not dfhack.units.isDead(u) then
                local ok_o, seen_changed = pcall(watch_origin, u)
                if ok_o and seen_changed then changed = true end
                if u.pregnancy_timer > 0 and u.pregnancy_genes then
                    local k = key(u.id)
                    pregnant[k] = true
                    local preg = state.pregnancies[k]
                    if preg then
                        if watch_pregnancy(u, preg, true) then changed = true end
                    else
                        on_new_pregnancy(u)
                        changed = true
                    end
                end
            end
        end
        for id, preg in pairs(state.pregnancies) do
            if not pregnant[id] then ended[id] = preg end
        end
    else
        for id, preg in pairs(state.pregnancies) do
            local u = df.unit.find(tonumber(id))
            if u and u.pregnancy_timer > 0 and u.pregnancy_genes and not dfhack.units.isDead(u) then
                if watch_pregnancy(u, preg, false) then changed = true end
            else
                ended[id] = preg
            end
        end
    end
    for id, preg in pairs(ended) do
        on_birth(tonumber(id), preg)
        state.pregnancies[id] = nil
        changed = true
    end
    local day = t_scan // TICKS_PER_DAY_SCAN
    if day ~= last_prune_day then
        last_prune_day = day
        if prune_seen() then changed = true end
    end
    -- the daily update once per game day (the day is saved, so loading a
    -- save does not run an extra day)
    if state.meta_tag ~= day then
        state.meta_tag, state.day_step = day, 1
        changed = true
    end
    if not full then   -- the walks over all units take turns
        if state.day_step then
            run_daily_step()
            changed = true
        end
        local ok_m, mated = pcall(mod_matings)
        if not ok_m then dfhack.printerr('bloodlines: mating above the cap failed: ' .. tostring(mated))
        elseif mated then changed = true end
    end
    local ok_r, claims_changed = pcall(release_stale_claims)
    if not ok_r then dfhack.printerr('bloodlines: nest box claims failed: ' .. tostring(claims_changed))
    elseif claims_changed then changed = true end
    local ok_w, shorn = pcall(watch_shorn_wool)
    if not ok_w then dfhack.printerr('bloodlines: wool watch failed: ' .. tostring(shorn)) end
    local ok, eggs_changed = pcall(scan_eggs)
    if not ok then dfhack.printerr('bloodlines: egg scan failed: ' .. tostring(eggs_changed))
    elseif eggs_changed then changed = true end
    local ok2, hatchlings_changed = pcall(scan_hatchlings)
    if not ok2 then dfhack.printerr('bloodlines: hatchling scan failed: ' .. tostring(hatchlings_changed))
    elseif hatchlings_changed then changed = true end
    pcall(flush_announcements)
    if changed or persist_wanted then persist() end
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
    set_keybinding('Ctrl-Shift-H@dwarfmode', 'bloodlines herdbook', on)   -- herd book, same lifetime
end

-- Loads the saved state of the current fortress
local function load_state()
    state = default_state()
    big_changed()
    local saved, problem = read_saved_state()
    save_blocked = (problem == 'unreadable')
    if saved then
        if (tonumber(saved.format) or 0) >= 2 then text_from_save(saved) end
        utils.assign(state, saved)
        if tonumber(state.format) and state.format > SAVE_FORMAT then
            dfhack.printerr(('bloodlines: this fortress was saved by a newer version of Bloodlines (data format %d, ' ..
                'this version knows %d). Unknown data is kept, but please update the mod.'):format(state.format, SAVE_FORMAT))
        end
        migrate_state(state)
    else
        state.enabled = not save_blocked   -- new fortress: the mod runs by itself
    end
    fill_missing_fields(state)
    pcall(backfill_parents)
    loaded_site = df.global.plotinfo.site_id
    data_version = data_version + 1
    set_details_key(details_mode() ~= 'off')
    set_settings_key(true)
end

dfhack.onStateChange[GLOBAL_KEY] = function(sc)
    if sc == SC_MAP_UNLOADED then
        pcall(restore_old_birth_slots, true)   -- never leave a changed litter size behind
        -- creature pictures get new texpos values when the next world loads
        -- (other mods, other graphics); the mod's own tiles are reserved and stay
        species_texpos_cache = {}
        forget_name_lists()
        state.enabled = false
        loaded_site = nil
        set_details_key(false)
        set_settings_key(false)
        return
    end
    if sc == SC_PAUSED then
        -- safety net: at the first pause of a game day the whole saved text is
        -- rebuilt, in case a change to the big tables was not marked (see
        -- big_changed); players pause all the time, so not at every pause
        if state.enabled and loaded_site and not save_blocked then
            local day = now() // TICKS_PER_DAY_SCAN
            if day ~= last_full_save then
                last_full_save = day
                big_changed()
            end
            persist()
        end
        return
    end
    if sc ~= SC_MAP_LOADED or df.global.gamemode ~= df.game_mode.DWARF then return end
    load_state()
    start_loop()
    pcall(start_announce_watch)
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

-- Fertile eggs are only forbidden when the fort can tell them apart: in the
-- skill mode a keeper at Proficient or better is needed.
function eggs_protected()
    if not setting('protect_eggs', DEFAULTS.protect_eggs) then return false end
    return details_mode() ~= 'skill' or knowledge_level() >= 1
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
local raw_word, color_name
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

local function offspring_count(id)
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
local function window_frame(w, wanted_h, min_h)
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
local details_page = 1   -- page the details window opens with (1 attributes, 2 traits)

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
local traits_text, breeding_warning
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
        local function label(key_) add(pad(' ' .. T(key_), 19)) end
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
        for _, layer in ipairs(caste.shearable_tissue_layer) do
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
HELP_PARTS = {'columns', 'knowledge', 'genes', 'size', 'meta', 'fat', 'wool', 'fertility', 'colours'}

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

local open_settings   -- defined in section 19
local open_language_picker   -- defined in section 19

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
        -- pages: attributes and traits, switched by click, A or Ctrl+T / Ctrl+Y
        widgets.TabBar{frame = {t = 1, l = 0},
            labels = {T('details_tab_attributes'), T('details_tab_traits')}, -- EN: "Attributes" | "Traits"
            on_select = function(idx) self:set_page(idx) end,
            get_cur_page = function() return self.subviews.pages:getSelected() end},
        -- litter of the shown animal, right of the tabs; click the arrows or
        -- use the cursor keys
        widgets.Label{view_id = 'litter', frame = {t = 2, l = 33, r = 0, h = 1}, auto_height = false, text = '',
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
        }},
        -- greyed out while the parent is unknown or no longer in the world
        widgets.HotkeyLabel{frame = place(#mother), key = 'CUSTOM_M', label = mother,
            enabled = function() return self:parent_of('mother') ~= nil end,
            visible = function() return not self.passive end,
            on_activate = function() self:jump_to('mother') end},
        widgets.HotkeyLabel{frame = place(#father), key = 'CUSTOM_F', label = father,
            enabled = function() return self:parent_of('father') ~= nil end,
            visible = function() return not self.passive end,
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

-- Page 1 attributes, page 2 traits; remembered for the next window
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
        self:set_page(self.subviews.pages:getSelected() == 1 and 2 or 1)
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
local function open_details(u, browse)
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

-------------------------------------------------------------------------------
-- 19. Settings window (Ctrl+Shift+B)

local function set_setting(field, value)
    state[field] = value
    if field == 'details' then set_details_key(value ~= 'off') end
    if field == 'enabled' and value then start_loop() end
    if (field == 'enabled' or field == 'announce_follow') and value then pcall(start_announce_watch) end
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
        obergrenze = DEFAULTS.pop_cap, name_style = DEFAULTS.name_style, name_fallback = DEFAULTS.name_fallback}
    -- label column as wide as the longest label in the chosen language
    local label_w = 0
    for _, k in ipairs({'set_mod', 'set_mode', 'set_eggs', 'set_hunger', 'set_pop_cap', 'set_defects', 'set_prime', 'set_inbreeding',
            'set_details', 'set_catalog', 'set_nicknames', 'set_mental', 'set_relations', 'set_announce',
            'set_sheet_follow', 'set_camera_follow', 'set_name_style', 'set_name_fallback', 'set_size', 'set_giants', 'set_giant_species', 'set_metabolism', 'set_wool', 'set_fertility'}) do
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

    -- Size: size genes, gigantism and stunting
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
    local pages = {general, genes, size, traits, names, display}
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
            labels = {T('set_tab_general'), T('set_tab_genes'), T('set_tab_size'), T('set_tab_traits'), T('set_tab_names'), T('set_tab_display')},
            on_select = function(idx) self.subviews.pages:setSelected(idx); self:updateLayout() end,
            get_cur_page = function() return self.subviews.pages:getSelected() end},
        widgets.Pages{view_id = 'pages', frame = {t = 3, l = 0, r = 0, b = 2}, subviews = page_panels},
        widgets.Label{frame = {b = 0, l = 0}, text = {
            {text = T('set_footer', VERSION), pen = COLOR_GREY}, -- EN: "Bloodlines %s, saved per fortress."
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
