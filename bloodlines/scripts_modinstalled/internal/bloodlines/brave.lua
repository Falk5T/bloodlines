-- Bloodlines: braver males or females, mothers defend their young (section 7k)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 7k. Brave sexes and mothers
--
-- Two bonuses on courage and nerves, on top of what an animal is:
--   * In some species one sex is braver: the rooster stands his ground while
--     the hens run. Both sexes carry the same genes, only one shows more of
--     them. (Different genes for the sexes would be gone after one generation,
--     since sons and daughters get genes of both parents.) It comes when the
--     animal is grown up.
--   * A mother with young by her side defends them, until they are grown up or
--     gone. Foster mothers too.
-- Neither is in the genes, and the young do not learn it from their mother
-- (childhood.lua takes it off her values).
--
-- state.mut[unit id] = {g = points added for the sex, m = for a mother}, each
-- {bravery, stress vulnerability, anxiety}: what really arrived (0..100 is the
-- limit), so that it can be taken back exactly. Wild animals get their character
-- anew at every load, so only the bonus of wild mothers is noted for them.

BONUS_MUCH, BONUS_BIT = 15, 8
local FACETS_OF = {{'BRAVERY', 1}, {'STRESS_VULNERABILITY', -1}, {'ANXIETY_PROPENSITY', -1}}

-- The braver sex (the game's numbers: 0 female, 1 male) and by how much. Giant
-- forms go by their normal form. Sources: claude/bloodlines-character.md
local FEMALE, MALE = 0, 1
local SEX_BONUS = {
    BIRD_CHICKEN = {MALE, BONUS_MUCH}, GORILLA = {MALE, BONUS_MUCH}, BIRD_OWL_SNOWY = {MALE, BONUS_MUCH},
    HYENA = {FEMALE, BONUS_MUCH}, BIRD_EAGLE = {FEMALE, BONUS_BIT},
    HORSE = {MALE, BONUS_BIT}, UNICORN = {MALE, BONUS_BIT}, LLAMA = {MALE, BONUS_BIT}, ALPACA = {MALE, BONUS_BIT},
    MUSKOX = {MALE, BONUS_BIT}, BIRD_GOOSE = {MALE, BONUS_BIT}, BIRD_SWAN = {MALE, BONUS_BIT},
    BIRD_GUINEAFOWL = {MALE, BONUS_BIT}, BIRD_OSTRICH = {MALE, BONUS_BIT}, WOLF = {MALE, BONUS_BIT},
    WOLF_ICE = {MALE, BONUS_BIT}, MONGOOSE = {MALE, BONUS_BIT}, CHIMPANZEE = {MALE, BONUS_BIT},
    MANDRILL = {MALE, BONUS_BIT}, CAPUCHIN = {MALE, BONUS_BIT}, SPIDER_MONKEY = {MALE, BONUS_BIT},
    MACAQUE_RHESUS = {MALE, BONUS_BIT}, GRAY_LANGUR = {MALE, BONUS_BIT},
}
-- Mothers known to attack for their young get much, those that leave them alone
-- or climb a tree with them nothing; all others that raise young a bit
local MOTHER_BONUS = {RABBIT = 0, HARE = 0, BEAR_BLACK = 0}
for id in ([[BEAR_GRIZZLY COW YAK WATER_BUFFALO MUSKOX MOOSE ELEPHANT RHINOCEROS HIPPO PIG WILD_BOAR WARTHOG
    ALLIGATOR CROCODILE_SALTWATER CROCODILE_CAVE BIRD_CHICKEN BIRD_TURKEY BIRD_GOOSE BIRD_SWAN
    CENOZOIC_MAMMOTH_WOOLLY CENOZOIC_MAMMOTH_PYGMY CENOZOIC_RHINOCEROS_WOOLLY]]):gmatch('%S+') do
    MOTHER_BONUS[id] = BONUS_MUCH
end
-- other names of the same bird
local SAME = {SNOWY_OWL = 'BIRD_OWL_SNOWY'}

function bonus_on()
    return character_on() and setting('mut_extra', DEFAULTS.bonus) and true or false
end

bonus_cache = bonus_cache or {}   -- [race] = {sex, sex bonus, mother bonus}; emptied on map unload
local function bonus_of(race)
    local b = bonus_cache[race]
    if not b then
        local id = normal_form(df.creature_raw.find(race).creature_id)
        id = SAME[id] or id
        local s = SEX_BONUS[id] or SEX_BONUS['BIRD_' .. id]
        local m = MOTHER_BONUS[id] or MOTHER_BONUS['BIRD_' .. id] or BONUS_BIT
        b = {s and s[1] or -1, s and s[2] or 0, m}
        bonus_cache[race] = b
    end
    return b
end
-- sex (0, 1 or -1 = none) and points
function sex_bonus_of(race) local b = bonus_of(race) return b[1], b[2] end
function mother_bonus_of(race) return raises_young(race) and bonus_of(race)[3] or 0 end

local function traits_of(u)
    local soul = soul_of(u)
    return soul and soul.personality.traits
end

-- Adds points to courage and nerves; returns what really arrived
local function give(u, by)
    local p = traits_of(u)
    if not p then return nil end
    local d = {}
    for i, f in ipairs(FACETS_OF) do
        local at = df.personality_facet_type[f[1]]
        local old = p[at]
        p[at] = math.max(0, math.min(100, old + f[2] * by))
        d[i] = p[at] - old
    end
    return d
end
local function take(u, d)
    local p = u and traits_of(u)
    if not p or not d then return end
    for i, f in ipairs(FACETS_OF) do
        local at = df.personality_facet_type[f[1]]
        p[at] = math.max(0, math.min(100, p[at] - (d[i] or 0)))
    end
end

local function note(id, what, d)
    state.mut = state.mut or {}
    local k = key(id)
    local r = state.mut[k] or {}
    r[what] = d
    state.mut[k] = (r.g or r.m) and r or nil
end

-- The character of the animal was just written anew: nothing of a bonus is in it
-- any more. Grown-ups get that of their sex. save: note it (the fort's animals
-- and parents); wild ones are written anew at every load anyway
function bonus_fresh(u, save)
    if state.mut then state.mut[key(u.id)] = nil end
    if not bonus_on() then return end
    local sex, by = sex_bonus_of(u.race)
    if by == 0 or u.sex ~= sex or not dfhack.units.isAdult(u) then return end
    local d = give(u, by)
    if save and d then note(u.id, 'g', d) end
end

-- Daily, for a grown-up animal of the fort: the bonus of its sex, once
function sex_bonus_seen(u)
    local sex, by = sex_bonus_of(u.race)
    if by == 0 or u.sex ~= sex then return end
    local r = (state.mut or {})[key(u.id)]
    if not (r and r.g) then note(u.id, 'g', give(u, by)) end
end

-- Daily. with_young: [unit id] = true for all mothers with young by their side
function mother_bonus_daily(with_young)
    state.mut = state.mut or {}
    for id in pairs(with_young) do
        local r = state.mut[key(id)]
        if not (r and r.m) then
            local u = df.unit.find(id)
            local by = u and mother_bonus_of(u.race) or 0
            if by > 0 then note(id, 'm', give(u, by)) end
        end
    end
    local gone = {}
    for k, r in pairs(state.mut) do
        local id = tonumber(k)
        local u = df.unit.find(id)
        if not u or dfhack.units.isDead(u) then gone[k] = true
        elseif r.m and not with_young[id] then
            take(u, r.m)
            r.m = nil
            if not r.g then gone[k] = true end
        end
    end
    for k in pairs(gone) do state.mut[k] = nil end
end

-- Switched off (or the mod is removed): everything back
function bonus_restore()
    for k, r in pairs(state.mut or {}) do
        local u = df.unit.find(tonumber(k))
        if u and not dfhack.units.isDead(u) then take(u, r.g) take(u, r.m) end
    end
    state.mut = {}
end

-- How much of a trait is only bonus (0 for other traits)
function bonus_in(u, trait)
    local r = (state.mut or {})[key(u.id)]
    if not r or trait ~= 'courage' and trait ~= 'nerves' then return 0 end
    local g, m = r.g or {0, 0, 0}, r.m or {0, 0, 0}
    return trait == 'courage' and g[1] + m[1] or -(g[2] + g[3] + m[2] + m[3]) / 2
end

function forget_bonus() bonus_cache = {} end

-- Lines for the Character page: {text, pen}
function bonus_lines(u, knowledge)
    local out = {}
    if not bonus_on() then return out end
    local function line(text, by, pen)
        table.insert(out, {text = text .. (knowledge >= 1 and ' (+' .. by .. ')' or ''), pen = pen})
    end
    local sex, by = sex_bonus_of(u.race)
    if by > 0 and (u.sex == 0 or u.sex == 1) then
        local who = sex == 1 and 'male' or 'female'
        if u.sex ~= sex then table.insert(out, {text = T('char_bonus_other_' .. who), pen = COLOR_GREY})
        elseif dfhack.units.isAdult(u) then line(T('char_bonus_' .. who), by, COLOR_LIGHTGREEN)
        else line(T('char_bonus_young_' .. who), by, COLOR_GREY) end
    end
    local r = (state.mut or {})[key(u.id)]
    if r and r.m then line(T('char_bonus_mother'), mother_bonus_of(u.race), COLOR_LIGHTGREEN) end -- EN: "She has young with her and defends them: more..."
    return out
end
