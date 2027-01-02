-- Bloodlines: character of the animals (section 7h)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 7h. Character
--
-- Every animal of the game has a personality of 50 facets (0..100, 50 is
-- average), like a dwarf. The game rolls them anew for every animal: neither
-- the parents nor the species matter. Here they are inherited to a bit more
-- than half (as the personality of animals in real life), the rest is chance.
--
-- Ten facets make up five traits the player sees. Each trait has GENE_PAIRS
-- gene pairs of its own (state.merkmale[id].courage ...), without defect and
-- prime genes. The other facets have no known effect on animals; they are
-- passed on without genes, as the average of the parents plus chance.
--
-- With fear switched on in the arena (measured 2026-12-31), Bravery and Stress
-- vulnerability decide whether an animal flees or fights. So hunters tend to
-- be born with courage and strong nerves and prey without: the share of the
-- good genes in animals that were not bred here (nature_share).

-- {facet, 1 or -1}: -1 = a high facet means a low trait
CHARACTER = {
    {id = 'courage', facets = {{'BRAVERY', 1}}},
    {id = 'nerves', facets = {{'STRESS_VULNERABILITY', -1}, {'ANXIETY_PROPENSITY', -1}}},
    {id = 'social', facets = {{'GREGARIOUSNESS', 1}}},
    {id = 'drive', facets = {{'ACTIVITY_LEVEL', 1}, {'EXCITEMENT_SEEKING', 1}, {'IMMODERATION', 1}}},
    {id = 'grit', facets = {{'PERSEVERANCE', 1}, {'AMBITION', 1}, {'CONFIDENCE', 1}}},
}
CHARACTER_STEP = 6           -- a strong gene +6, a weak gene -6 around 50 (all strong: 80)
CHARACTER_SPREAD = 8.5       -- not heritable: chance at birth (normal deviation), leaves about 55 % to the genes
local FACET_SPREAD = 5       -- facets of the same trait differ a little
FACET_HERITABILITY = 0.55    -- facets without genes: share of the parents' average ...
local REST_SPREAD = 11       -- ... and the chance on top (keeps the variety of the game)
NATURE_TIMID, NATURE_BRAVE = 0.35, 0.65   -- share of the good courage and nerves genes in prey and hunters

function character_on()
    return inheritance_mode() == 'mendel' and setting('wesen', DEFAULTS.character) and true or false
end

-- Facets of the personality in the game's order: all, and those without genes
FACETS, REST_FACETS = {}, {}
do
    local used = {}
    for _, trait in ipairs(CHARACTER) do for _, f in ipairs(trait.facets) do used[f[1]] = true end end
    local e = df.personality_facet_type
    for i = 0, e._last_item do   -- the enum begins with NONE = -1
        if e[i] then
            table.insert(FACETS, e[i])
            if not used[e[i]] then table.insert(REST_FACETS, e[i]) end
        end
    end
end

-- Hunter, prey or in between ---------------------------------------------------
-- The raws tell most of it: meat eaters are hunters, harmless and grazing
-- animals are prey. The lists correct the raws where they do not fit: hippos
-- and wild boars attack, cattle, geese and elephants stand their ground.
-- Giant forms go by their normal form.
local function set_of(text) local s = {} for w in text:gmatch('%S+') do s[w] = true end return s end
local HUNTERS = set_of[[
    CENOZOIC_ENTELODON CENOZOIC_RHINOCEROS_WOOLLY CUTTLEFISH DAMSELFLY DRAGONFLY FISH_BARRACUDA_GREAT
    FISH_BLUEFISH FISH_COELACANTH FISH_CONGER_EEL FISH_GAR_LONGNOSE FISH_GROUPER_GIANT FISH_MARLIN FISH_PIKE
    FISH_SWORDFISH FISH_TIGERFISH FISH_TUNA_BLUEFIN GREEN_DEVOURER GRIFFON HIPPO LEOPARD_SEAL MANTIS MINK ORCA
    RHINOCEROS SHARK_ANGEL SHARK_NURSE SHARK_REEF_WHITETIP SHARK_SPINY_DOGFISH SHARK_WOBBEGONG_SPOTTED SQUID
    TRIASSIC_EORAPTOR WEASEL WILD_BOAR]]
local BETWEEN = set_of[[
    AARDVARK ALBATROSS ANOLE ARMADILLO AYE-AYE BEAVER BIRD_ALBATROSS BIRD_CASSOWARY BIRD_GOOSE BIRD_HORNBILL
    BIRD_KEA BIRD_LOON BIRD_RAVEN BIRD_STORK_WHITE BIRD_SWALLOW_CAVE BIRD_SWAN BIRD_TURKEY BLUEJAY BONOBO BUGBAT
    CAMEL_1_HUMP CAMEL_2_HUMP CARBONIFEROUS_ARTHROPLEURA CASSOWARY CENOZOIC_DEINOTHERIUM CENOZOIC_GLYPTODON
    CENOZOIC_MAMMOTH_PYGMY CENOZOIC_MAMMOTH_WOOLLY CENOZOIC_MEGACEROPS CENOZOIC_MEGATHERIUM
    CENOZOIC_PARACERATHERIUM CENOZOIC_PLATYBELODON CHAMELEON CHIMPANZEE COATI COW CRETACEOUS_AMARGASAURUS
    CRETACEOUS_ANKYLOSAURUS CRETACEOUS_ARCHELON CRETACEOUS_COLEPIOCEPHALE CRETACEOUS_KOSMOCERATOPS
    CRETACEOUS_MONONYKUS CRETACEOUS_NODOSAURUS CRETACEOUS_NOTHRONYCHUS CRETACEOUS_OVIRAPTOR
    CRETACEOUS_PACHYCEPHALOSAURUS CRETACEOUS_SINOPTERUS CRETACEOUS_SUZHOUSAURUS CRETACEOUS_THERIZINOSAURUS
    CRETACEOUS_TRICERATOPS CROW DESERT_TORTOISE DEVONIAN_HIBBERTOPTERUS_PEACHI
    DEVONIAN_HIBBERTOPTERUS_SCOULERI DONKEY ECHIDNA ELEPHANT ELEPHANT_SEAL FISH_RAY_MANTA FISH_STINGRAY
    FISH_STURGEON GIBBON_BILOU GIBBON_BLACK_CRESTED GIBBON_BLACK_HANDED GIBBON_GRAY GIBBON_PILEATED GIBBON_SIAMANG
    GIBBON_SILVERY GIBBON_WHITE_BROWED GIBBON_WHITE_HANDED GIRAFFE GOAT GORILLA GRASSHOPPER HEDGEHOG HORNBILL
    JURASSIC_BRACHIOSAURUS JURASSIC_BRONTOSAURUS JURASSIC_DIPLODOCUS JURASSIC_EUROPASAURUS JURASSIC_KENTROSAURUS
    JURASSIC_RHAMPHORHYNCHUS JURASSIC_STEGOSAURUS KANGAROO KEA LEOPARD_GECKO LIZARD LLAMA LOON LOUSE MAGPIE
    MOON_SNAIL MOOSE MOSQUITO MOTH MULE MUSKOX NARWHAL OPOSSUM ORANGUTAN ORDOVICIAN_AEGIROCASSIS PANDA PANGOLIN
    PERMIAN_DIPLOCAULUS PIG PLATYPUS POND_TURTLE PORCUPINE RAVEN RUTHERER SHARK_BASKING SHARK_WHALE SKINK SKUNK
    SPIDER_MONKEY SWAN TERMITE THRIPS TICK TOAD TORTOISE TRIASSIC_DREPANOSAURUS TRIASSIC_GERROTHORAX
    TRIASSIC_PSEPHODERMA UNICORN WALRUS WARTHOG WATER_BUFFALO WHITE_STORK WOMBAT YAK]]
local PREY = set_of[[CHIPMUNK IGUANA SQUIRREL_GRAY SQUIRREL_RED]]

-- 'GIANT_TIGER', 'TOAD_GIANT_CAVE' (kept), 'PANDA, GIGANTIC' -> the normal form
function normal_form(id)
    id = id:gsub('^GIANT[_ ]', ''):gsub('^GIGANTIC ', '')
    if id ~= 'FISH_GROUPER_GIANT' then id = id:gsub('_GIANT$', ''):gsub(', GIANT$', ''):gsub(', GIGANTIC$', '') end
    return (id:gsub(' ', '_'))
end

nature_cache = nature_cache or {}   -- [race] = 'hunter' | 'between' | 'prey'; emptied on map unload
function nature_of(race)
    if nature_cache[race] then return nature_cache[race] end
    local raw = df.creature_raw.find(race)
    local id, flags = normal_form(raw.creature_id), raw.caste[0].flags
    local n = HUNTERS[id] and 'hunter' or BETWEEN[id] and 'between' or PREY[id] and 'prey'
        or (flags.LARGE_PREDATOR or flags.CARNIVORE or flags.BONECARN) and 'hunter'
        or flags.CURIOUS_BEAST and 'between'
        or (flags.BENIGN or flags.GRAZER or raw.caste[0].misc.grazer > 0) and 'prey' or 'between'
    nature_cache[race] = n
    return n
end

-- Share of the strong genes of a trait in animals of this species from outside
function nature_share(race, trait)
    if trait ~= 'courage' and trait ~= 'nerves' then return 0.5 end
    local n = nature_of(race)
    return n == 'hunter' and NATURE_BRAVE or n == 'prey' and NATURE_TIMID or 0.5
end

-- Dice -------------------------------------------------------------------------
-- An animal from outside gets a character that follows from itself (its number
-- and its birth), always the same one. So nothing has to be saved for wild
-- animals, and writing it twice changes nothing.
function own_dice(u, salt)
    local h = 5381
    for c in ('%d:%d:%d:%s'):format(u.id, u.birth_year, u.birth_time, salt or ''):gmatch('.') do
        h = (h * 33 + c:byte()) % 281474976710656
    end
    local function step() h = (h * 25214903917 + 11) % 281474976710656 end
    for _ = 1, 4 do step() end
    return function() step() return (h // 65536) / 4294967296 end
end

-- normal distribution around 0 with deviation 1
function gauss(dice)
    return math.sqrt(-2 * math.log(1 - dice())) * math.cos(2 * math.pi * dice())
end

-- Values -----------------------------------------------------------------------

local function clamp(v) return math.max(0, math.min(100, math.floor(v + 0.5))) end

local function personality_of(u)
    local soul = soul_of(u)
    return soul and soul.personality.traits
end

-- What the genes of a trait give, before chance: 20 .. 80
function character_value(genes)
    local strong = 0
    for i = 1, #genes do if is_strong(genes:sub(i, i)) then strong = strong + 1 end end
    return 50 + CHARACTER_STEP * (strong - #genes / 2)
end

-- The trait as the animal shows it now (from the facets of the game)
function character_now(u, trait)
    local p = personality_of(u)
    if not p then return nil end
    local sum = 0
    for _, f in ipairs(trait.facets) do
        local v = p[df.personality_facet_type[f[1]]]
        sum = sum + (f[2] > 0 and v or 100 - v)
    end
    return math.floor(sum / #trait.facets + 0.5)
end

-- Writes a trait into its facets; they differ a little around the same average
local function write_trait(p, trait, value, dice)
    local n, d, mean = #trait.facets, {}, 0
    for i = 1, n do d[i] = n > 1 and FACET_SPREAD * gauss(dice) or 0 mean = mean + d[i] / n end
    for i, f in ipairs(trait.facets) do
        local v = value + d[i] - mean
        p[df.personality_facet_type[f[1]]] = clamp(f[2] > 0 and v or 100 - v)
    end
end

local function outside_genes(u, trait, salt)
    local dice, share, t = own_dice(u, trait .. (salt or '')), nature_share(u.race, trait), {}
    for i = 1, 2 * GENE_PAIRS do t[i] = dice() < share and STRONG or WEAK end
    return table.concat(t)
end
for _, trait in ipairs(CHARACTER) do
    TRAIT_FROM_UNIT[trait.id] = function(u) return outside_genes(u, trait.id) end
end

-- Gives an animal from outside the character of its species. save: also keep
-- its genes (the fortress's animals and parents); not needed for wild ones
function give_nature(u, save)
    local p = personality_of(u)
    if not p then return false end
    for _, trait in ipairs(CHARACTER) do
        local genes = save and trait_genes(u, u.id, trait.id) or outside_genes(u, trait.id)
        local dice = own_dice(u, trait.id .. '+')
        write_trait(p, trait, character_value(genes) + CHARACTER_SPREAD * gauss(dice), dice)
    end
    bonus_fresh(u, save)
    return true
end

-- Every full scan asks this for every animal. known: what was done with it
-- since the fortress was loaded ('f' the fort's, genes saved; 'w' wild)
character_known = character_known or {}
function character_seen(u)
    local k = u.id
    local fort = dfhack.units.isFortControlled(u)
    if character_known[k] == (fort and 'f' or 'w') then return false end
    if not character_on() then return false end
    local saved = (state.merkmale or {})[key(k)]
    if saved and saved.courage then character_known[k] = fort and 'f' or 'w' return false end
    -- just born: its parents decide, as soon as the birth is recorded
    if u.relationship_ids.Mother ~= -1 and dfhack.units.getAge(u, true) < 0.1 then return false end
    -- bred here before the character was inherited: made up for once, so that
    -- families fit together; the parents come first
    local c = state.children[key(k)]
    if c and (c.mother ~= -1 or c.father ~= -1) then
        character_known[k] = fort and 'f' or 'w'
        local parents = {}
        for i, id in ipairs{c.mother or -1, c.father or -1} do
            parents[i] = id ~= -1 and df.unit.find(id) or nil
            if parents[i] and not character_known[id] then character_seen(parents[i]) end
        end
        inherit_character(u, parents[1], c.mother, parents[2], c.father)
        return true
    end
    if not fort and not setting('wesen_wild', DEFAULTS.character_wild) then return false end
    if not give_nature(u, fort) then return false end
    character_known[k] = fort and 'f' or 'w'
    return fort   -- only the fort's animals change the saved data
end

function forget_character()
    character_known, nature_cache = {}, {}
end

-- Facets without genes: the values of a parent, kept from the mating on in
-- case the parent is gone when the young are born. [unit id] = one character
-- for each of REST_FACETS (steps of 2), without " and \ for the saved JSON
local function pack(p)
    local t = {}
    for i, f in ipairs(REST_FACETS) do t[i] = string.char(35 + p[df.personality_facet_type[f]] // 2) end
    return table.concat(t)
end
local function unpack_rest(s)
    if type(s) ~= 'string' or #s ~= #REST_FACETS then return nil end
    local t = {}
    for i, f in ipairs(REST_FACETS) do t[f] = (s:byte(i) - 35) * 2 end
    return t
end

-- At the mating (and when a clutch is first seen): the character of a parent
function keep_character(u)
    local p = character_on() and personality_of(u)
    if not p then return end
    -- a parent the mod has not looked at yet gets its nature first
    local saved = (state.merkmale or {})[key(u.id)]
    if not (saved and saved.courage) then
        local fort = dfhack.units.isFortControlled(u)
        if fort or setting('wesen_wild', DEFAULTS.character_wild) then give_nature(u, true)
        else for _, trait in ipairs(CHARACTER) do trait_genes(u, u.id, trait.id) end end
        character_known[u.id] = fort and 'f' or 'w'
    end
    state.wesen_rest = state.wesen_rest or {}
    state.wesen_rest[key(u.id)] = pack(p)
end

-- [facet] = value of a parent, from the living animal or from the mating
function rest_of_parent(id)
    local u = id and id ~= -1 and df.unit.find(id)
    local p = u and personality_of(u)
    if p then
        local t = {}
        for _, f in ipairs(REST_FACETS) do t[f] = p[df.personality_facet_type[f]] end
        return t
    end
    return unpack_rest((state.wesen_rest or {})[key(id)])
end

-- What the parents pass on of a facet without genes (nil: a parent is unknown)
function rest_expected(a, b, f)
    if not a or not b then return nil end
    return 50 + FACET_HERITABILITY * ((a[f] + b[f]) / 2 - 50)
end

-- A young animal gets its character from both parents
function inherit_character(child, mother, mother_id, father, father_id, rates)
    local p = character_on() and personality_of(child)
    if not p then return end
    local dice = function() return roll() end
    local k = key(child.id)
    state.merkmale[k] = state.merkmale[k] or {}
    for _, trait in ipairs(CHARACTER) do
        local mg = trait_genes(mother, mother_id, trait.id) or outside_genes(child, trait.id, 'mother')
        local fg = trait_genes(father, father_id, trait.id) or outside_genes(child, trait.id, 'father')
        local genes = cross(mg, fg, false, false, rates)
        state.merkmale[k][trait.id] = genes
        write_trait(p, trait, character_value(genes) + CHARACTER_SPREAD * gauss(dice), dice)
    end
    big_changed('merkmale', k)
    bonus_fresh(child, true)
    character_known[child.id] = dfhack.units.isFortControlled(child) and 'f' or 'w'
    -- an unknown parent counts as average
    local a, b = rest_of_parent(mother_id), rest_of_parent(father_id)
    for _, f in ipairs(REST_FACETS) do
        local mean = ((a and a[f] or 50) + (b and b[f] or 50)) / 2
        p[df.personality_facet_type[f]] = clamp(50 + FACET_HERITABILITY * (mean - 50) + REST_SPREAD * gauss(dice))
    end
end

-- 1 .. 5 for the words of a trait; 3 is average (40 to 60, as in the game)
function character_level(v)
    return v < 25 and 1 or v < 40 and 2 or v <= 60 and 3 or v <= 75 and 4 or 5
end

-- Character page of the details window --------------------------------------------
-- Words for everyone, numbers from Proficient, genes from Expert, like the
-- Traits page. Returns the label tokens.
CHARACTER_PENS = {COLOR_LIGHTRED, COLOR_YELLOW, COLOR_WHITE, COLOR_LIGHTGREEN, COLOR_LIGHTGREEN}

function character_text(u)
    local t = {}
    local function add(text, pen) table.insert(t, {text = text, pen = pen}) end
    local function nl() table.insert(t, NEWLINE) end
    local p, knowledge = personality_of(u), knowledge_level()
    if not p then add(T('char_none'), COLOR_GREY) return t end -- EN: "This animal has no personality."
    -- no main loop in the arena: the animal gets its nature when it is looked at
    if in_arena() and character_on() and not ((state.merkmale or {})[key(u.id)] or {}).courage then give_nature(u, true) end
    local created = false
    local show_now, show_gen = knowledge >= 1 and not details_compact, knowledge >= 2 and character_on()
    local gene_w = gene_view == 'pairs' and 3 * GENE_PAIRS or 2 * GENE_PAIRS + 1

    add(pad(T('char_head'), 19), COLOR_YELLOW) -- EN: "Character"
    if show_now then add(rpad(T('col_now'), 6), COLOR_YELLOW) end -- EN: "Now"
    if show_gen then add(rpad(T('col_genetic'), 7) .. '  ' .. pad(T('col_genes'), gene_w), COLOR_YELLOW) -- EN: "Herit." | "Genes"
    elseif show_now then add('  ') end
    add(T('col_level'), COLOR_YELLOW) -- EN: "Level"
    nl()
    for _, trait in ipairs(CHARACTER) do
        local v = character_now(u, trait)
        local level = character_level(v)
        add(pad(' ' .. T('char_' .. trait.id), 19))
        if show_now then add(rpad(tostring(v), 6), COLOR_WHITE) end
        if show_gen then
            local genes, new = trait_genes(u, u.id, trait.id)
            created = created or new
            local tokens, w = trait_gene_tokens(genes, false)
            add(rpad(tostring(math.floor(character_value(genes) + 0.5)), 7), COLOR_WHITE)
            add('  ')
            append(t, tokens)
            add((' '):rep(math.max(0, gene_w - w)))
        elseif show_now then add('  ') end
        add(T('char_' .. trait.id .. '_' .. level), CHARACTER_PENS[level])
        nl()
    end
    nl()
    local width = details_compact and COMPACT_WIDTH or DETAILS_WIDTH
    if character_on() then
        append(t, wrapped(T('char_nature_' .. nature_of(u.race)), width, COLOR_LIGHTCYAN)) nl()
        for _, l in ipairs(bonus_lines(u, knowledge)) do append(t, wrapped(l.text, width, l.pen)) nl() end
    end
    append(t, wrapped(T('char_effect'), width, COLOR_GREY)) nl() -- EN: "Courage and strong nerves decide whether an a..."

    local rows = childhood_rows(u, knowledge)
    if rows and #rows > 0 then
        nl()
        add(T('child_head'), COLOR_YELLOW) nl() -- EN: "Childhood"
        for _, r in ipairs(rows) do
            add(pad(' ' .. T(r.label), 19), COLOR_GREY)
            append(t, wrapped(r.text, width, r.pen, 19, width - 19))
            nl()
        end
    end

    -- all other facets, two columns; "Herit." is what the parents passed on
    if setting('show_facets', DEFAULTS.all_facets) and not details_compact then
        nl()
        add(T('char_facets'), COLOR_YELLOW) nl() -- EN: "All other facets (no effect on animals known)"
        local c = state.children[key(u.id)] or {}
        local a, b = nil, nil
        if knowledge >= 2 and character_on() then a, b = rest_of_parent(c.mother), rest_of_parent(c.father) end
        local function cell(f)
            local v = p[df.personality_facet_type[f]]
            add(pad(' ' .. T('facet_' .. f), 24))
            if knowledge < 1 then
                add(pad(T(v < 40 and 'facet_low' or v > 60 and 'facet_high' or 'facet_mid'), 14), COLOR_GREY)
            else
                add(rpad(tostring(v), 4), v < 40 and COLOR_LIGHTCYAN or v > 60 and COLOR_LIGHTGREEN or COLOR_WHITE)
                local e = rest_expected(a, b, f)
                add(rpad(e and '(' .. math.floor(e + 0.5) .. ')' or '', 6), COLOR_GREY)
                add('    ')
            end
        end
        local half = (#REST_FACETS + 1) // 2
        for i = 1, half do
            cell(REST_FACETS[i])
            if REST_FACETS[half + i] then cell(REST_FACETS[half + i]) end
            nl()
        end
        if a and b then append(t, wrapped(T('char_facets_note'), width, COLOR_GREY)) nl() end -- EN: "In brackets: what the parents passed on, befo..."
    end
    if knowledge < 1 then
        nl()
        append(t, wrapped(T('char_locked', skill_name(SKILL_FOR_VALUES)), width, COLOR_DARKGREY)) -- EN: "Numbers: from the skill level %s on (animal t..."
    elseif knowledge < 2 then
        nl()
        append(t, wrapped(T('char_need_genes', skill_name(SKILL_FOR_GENES)), width, COLOR_DARKGREY)) -- EN: "Genes: from the skill level %s on (animal tra..."
    end
    return t, created
end
