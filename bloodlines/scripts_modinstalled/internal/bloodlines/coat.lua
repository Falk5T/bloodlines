-- Bloodlines: hair, feathers and scales, wool of other animals (section 7j)
--
-- A part of bloodlines.lua, run by it in the same environment (see "Parts"
-- there). A name used by several parts is a global; `local` at the top level
-- is only for names this file alone uses.

-------------------------------------------------------------------------------
-- 7j. Coat
--
-- People have such values in the raws of the game: curl, length and density of
-- hair, and the game describes them ("Her long dense coat is curly"). Animals
-- have none. So the mod gives them to a species in memory, the same entries the
-- raws would make, as soon as it sees the first animal of it (make_coat). The
-- raws themselves are not changed: this works in every world, and without the
-- mod the game just drops the values when it loads the save. It would also mix
-- them with much chance; here they come from gene pairs.
--
-- Genes: letters 0 and 1, two for each pair, no prime or defect genes.
--   merkmale[id].coat (hair or feathers, 22 letters): 1-2 curl (1 = curly,
--     neither dominant), 3-6 how strong it curls; 7-8 length (1 = long,
--     recessive), 9-12 how long; 13-22 density
--   merkmale[id].scales (32 letters): 1-10 set (1 = close), 11-20 thickness,
--     21-30 breadth, 31-32 scaleless (one = small scales, two = nearly none)
-- Animals from outside have theirs worked out from the genes the game gave
-- them: always the same for the same animal, so nothing has to be saved. Saved
-- are those of the young born here and of parents.
--
-- A coat that is curly, dense and long grows like wool and can be shorn: "dog
-- wool". All animals with hair can be shorn at a length of 300, which other coats
-- never reach. Once a species has given wool in this fortress, its hair is called
-- wool and can be woven like yarn (state.wollarten).
-- state.vlies = {[unit id] = true} whose wool has begun to grow
-- state.vlies_stueck = {[item id] = {race, n = threads left, m = bare parts}}

COAT_LETTERS, SCALE_LETTERS = 22, 32
local CURL, LENGTH, DENSE, SET, THICK, BROAD, BARE = 1, 7, 13, 1, 11, 21, 31
COAT_MUTATION = 0.002     -- chance per gene to flip when passed on
COAT_FULL = 300           -- length at which wool can be shorn
MOST_THREADS = 10         -- threads of one fleece at most

function coat_on()
    return inheritance_mode() == 'mendel' and setting('fell', DEFAULTS.coat) and true or false
end

-- How often the genes are among animals from outside: {curly, long, dense}. A
-- curly gene is rare, one animal in ten carries one; wool animals have it often.
local RARE = 0.05
local ANY_COAT = {RARE, 0.2, 0.5}
local COATS = {
    DOG = {RARE, 0.45, 0.5}, CAT = {RARE, 0.4, 0.5}, HORSE = {RARE, 0.25, 0.45}, DONKEY = {RARE, 0.35, 0.5},
    MULE = {RARE, 0.3, 0.45}, COW = {RARE, 0.3, 0.45}, PIG = {RARE, 0.25, 0.2}, GOAT = {RARE, 0.45, 0.45},
    SHEEP = {0.7, 0, 0.65}, LLAMA = {0.35, 0, 0.55}, ALPACA = {0.75, 0, 0.7}, RABBIT = {RARE, 0.35, 0.65},
    CAVY = {RARE, 0.4, 0.5}, YAK = {RARE, 0.85, 0.75}, WATER_BUFFALO = {RARE, 0.2, 0.15},
    REINDEER = {RARE, 0.4, 0.8}, MUSKOX = {RARE, 0.9, 0.8}, CENOZOIC_MAMMOTH_WOOLLY = {0.3, 0, 0.75},
    CENOZOIC_RHINOCEROS_WOOLLY = {0.3, 0, 0.75}, YETI = {RARE, 0.9, 0.75}, SASQUATCH = {RARE, 0.85, 0.6},
    ORANGUTAN = {RARE, 0.9, 0.35}, SLOTH = {RARE, 0.85, 0.5}, BEAR_SLOTH = {RARE, 0.85, 0.5},
    SLOTH_BEAR = {RARE, 0.85, 0.5}, BEAR_POLAR = {RARE, 0.3, 0.8}, CHINCHILLA = {RARE, 0.2, 0.9},
    SEA_OTTER = {RARE, 0.1, 0.9}, WOLF_ICE = {RARE, 0.4, 0.8}, CAMEL_2_HUMP = {RARE, 0.6, 0.6},
    GOAT_MOUNTAIN = {RARE, 0.7, 0.75}, WARTHOG = {RARE, 0.2, 0.1}, WILD_BOAR = {RARE, 0.2, 0.3},
    ARMADILLO = {RARE, 0.1, 0.1}, PANGOLIN = {RARE, 0.1, 0.1}, AARDVARK = {RARE, 0.1, 0.15},
    TAPIR = {RARE, 0.1, 0.25},
    -- feathers: water birds and birds of the cold dense, show birds long
    BIRD_CHICKEN = {RARE, 0.35, 0.5}, BIRD_DUCK = {RARE, 0.15, 0.75}, BIRD_GOOSE = {RARE, 0.15, 0.8},
    BIRD_SWAN = {RARE, 0.2, 0.8}, BIRD_LOON = {RARE, 0.1, 0.8}, BIRD_PUFFIN = {RARE, 0.1, 0.8},
    BIRD_ALBATROSS = {RARE, 0.2, 0.75}, BIRD_PEAFOWL_BLUE = {RARE, 0.8, 0.5}, BIRD_OSTRICH = {RARE, 0.6, 0.35},
    BIRD_EMU = {RARE, 0.6, 0.4}, BIRD_CASSOWARY = {RARE, 0.6, 0.4}, BIRD_OWL_SNOWY = {RARE, 0.3, 0.85},
    BIRD_PENGUIN = {RARE, 0, 0.9}, BIRD_PENGUIN_LITTLE = {RARE, 0, 0.9}, BIRD_PENGUIN_EMPEROR = {RARE, 0, 0.95},
    BIRD_PENGUIN_GIANT = {RARE, 0, 0.9}, BIRD_VULTURE = {RARE, 0.2, 0.3},
}
-- scales: {close, thick, broad}
local BARE_SHARE = 0.02   -- the scaleless gene
local ANY_SCALES, SNAKE, FISH, TANK, ARMOUR =
    {0.5, 0.5, 0.5}, {0.75, 0.3, 0.4}, {0.75, 0.35, 0.5}, {0.4, 0.8, 0.7}, {0.6, 0.95, 0.8}
local SCALES = {
    ALLIGATOR = TANK, CROCODILE_SALTWATER = TANK, CROCODILE_CAVE = TANK, DESERT_TORTOISE = TANK, TORTOISE = TANK,
    SNAPPING_TURTLE = TANK, ALLIGATOR_SNAPPING_TURTLE = TANK, PANGOLIN = ARMOUR, DRAGON = ARMOUR, CAVE_DRAGON = TANK,
    HYDRA = TANK, CRETACEOUS_ANKYLOSAURUS = ARMOUR, CRETACEOUS_NODOSAURUS = ARMOUR, CRETACEOUS_ARCHELON = TANK,
    FISH_STURGEON = ARMOUR, FISH_GAR_LONGNOSE = ARMOUR, FISH_COELACANTH = ARMOUR, HELMET_SNAKE = TANK,
    SEA_SERPENT = {0.75, 0.6, 0.6},
    ADDER = SNAKE, KINGSNAKE = SNAKE, RATTLESNAKE = SNAKE, COPPERHEAD_SNAKE = SNAKE, ANACONDA = SNAKE,
    KING_COBRA = SNAKE, BLACK_MAMBA = SNAKE, BUSHMASTER = SNAKE, PYTHON = SNAKE, CENOZOIC_TITANOBOA = SNAKE,
}
-- the lists name a bird with or without the BIRD_ in front
local function share_of(list, id)
    id = normal_form(id)
    return list[id] or list['BIRD_' .. id]
end

-- Making the values -------------------------------------------------------------

-- {type, ranges the game draws from (never used, the genes decide), limits of its
-- words, importance in the description}
local EVEN, WORDS = {50, 70, 90, 100, 110, 130, 150}, {55, 70, 90, 110, 130, 145}
local OF_HAIR = {{'CURLY', {0, 20, 35, 50, 80, 130, 200}, {10, 50, 85, 95, 150, 190}, 700}, {'DENSE', EVEN, WORDS, 500},
    {'LENGTH', {20, 40, 50, 60, 100, 180, 280}, {25, 50, 75, 130, 180, 250}, 600}}
local OF_SCALES = {{'CLOSE_SET', EVEN, WORDS, 700}, {'THICKNESS', EVEN, WORDS, 600}, {'BROADNESS', EVEN, WORDS, 500},
    {'DENSE', {100, 100, 100, 100, 100, 100, 100}, WORDS, 900}}
local COVERS = {{layer = 'HAIR', noun = 'coat', list = OF_HAIR}, {layer = 'FEATHER', noun = 'feathers', plural = 1, list = OF_HAIR},
    {layer = 'SCALE', noun = 'scales', plural = 1, list = OF_SCALES}}

local function values_of(caste, noun)
    for _, m in ipairs(caste.bp_appearance.modifiers) do
        if m.modifier.noun == noun and df.appearance_modifier_type[m.modifier.type] ~= 'LENGTH' then return true end
    end
    return false
end

-- All layers of hair (feathers, scales) of a caste as {body part, layer}, in the game's order
local function layers_of(caste, name)
    local l, parts = {}, caste.body_info.body_parts
    for i = #parts - 1, 0, -1 do
        for j, layer in ipairs(parts[i].layers) do if layer.layer_name == name then table.insert(l, {i, j}) end end
    end
    return l
end

local function make_values(caste, cover, l, noun)
    local looks = caste.bp_appearance
    for _, d in ipairs(cover.list) do
        if noun ~= 'wool' or d[1] ~= 'LENGTH' then   -- real wool has its length already
            local m = df.bp_appearance_modifier:new()
            local x = m.modifier
            x.type = df.appearance_modifier_type[d[1]]
            for i = 0, 6 do x.ranges[i] = d[2][i + 1] end
            for i = 0, 5 do x.desc_range[i] = d[3][i + 1] end
            x.growth_rate, x.growth_interval, x.growth_start, x.growth_end = 0, 3, 0, -1
            x.growth_min, x.growth_max = 0, 10000
            x.importance, x.noun, x.noun_property = d[4], noun, cover.plural or 0
            -- no gene of its own: the animals' genes stay as the game knows them
            x.genetic_model, x.genetic_index = 0, 0
            local n, first = #looks.modifiers, #looks.modifier_idx
            m.id = n
            for _, p in ipairs(l) do
                m.body_parts:insert('#', p[1])
                m.tissue_layer:insert('#', p[2])
                looks.modifier_idx:insert('#', n)
                looks.part_idx:insert('#', p[1])
                looks.layer_idx:insert('#', p[2])
            end
            looks.modifiers:insert('#', m)
            if noun == 'coat' and d[1] == 'LENGTH' and #caste.shearable_tissue_layer == 0 then
                local s = df.shearable_tissue_layerst:new()
                s.type, s.length = x.type, COAT_FULL
                for i, p in ipairs(l) do
                    s.part_idx:insert('#', p[1])
                    s.layer_idx:insert('#', p[2])
                    s.bp_modifiers_idx:insert('#', first + i - 1)
                end
                caste.shearable_tissue_layer:insert('#', s)
            end
        end
    end
end

-- As many values as the species has now; 100 until the genes are written
local function right_length(u)
    local a = u.appearance.bp_modifiers
    local want = #df.creature_raw.find(u.race).caste[u.caste].bp_appearance.modifier_idx
    while #a < want do a:insert('#', 100) end
    while #a > want do a:erase(#a - 1) end
end

local VERMIN = {'VERMIN_EATER', 'VERMIN_GROUNDER', 'VERMIN_ROTTER', 'VERMIN_SOIL', 'VERMIN_SOIL_COLONY', 'VERMIN_FISH'}
coat_made = coat_made or {}   -- [race] = true: this world's species the mod gave values to; emptied on map unload
function make_coat(race)
    local raw = df.creature_raw.find(race)
    local flags = raw.caste[0].flags
    if flags.CAN_LEARN or flags.CAN_SPEAK or #raw.caste < 2 then return end
    for _, v in ipairs(VERMIN) do if raw.flags[v] then return end end
    local made = false
    for _, caste in ipairs(raw.caste) do
        local wool = false
        for _, m in ipairs(caste.bp_appearance.modifiers) do wool = wool or m.modifier.noun == 'wool' end
        for _, cover in ipairs(COVERS) do
            local noun = cover.noun == 'coat' and wool and 'wool' or cover.noun
            if not values_of(caste, noun) then
                local l = layers_of(caste, cover.layer)
                if #l > 0 then make_values(caste, cover, l, noun) made = true end
            end
        end
    end
    if not made then return end
    coat_made[race] = true
    for _, u in ipairs(df.global.world.units.all) do if u.race == race then right_length(u) end end
end

-- The hair of a species that has given wool in this fortress: wool by name, and
-- a loom takes it. Only in memory as well; the items are of ordinary hair
local SOLID = {'Solid', 'Powder', 'Paste', 'Pressed'}
local function call_wool(k)
    local hair = not k.own_wool and k.hair and dfhack.matinfo.decode(k.hair, k.race)
    if not hair or hair.material.flags.YARN then return end
    hair.material.flags.YARN = true
    for _, st in ipairs(SOLID) do
        hair.material.state_name[st], hair.material.state_adj[st] = T('coat_wool_name'), T('coat_wool_name') -- EN: "wool" | "wool"
    end
end

-- What a species has: soft = 'coat', 'wool' or 'feathers' (the noun of its
-- values), hard = scales, wool = its length is that of real wool, fleece = the
-- material of the wool it can grow, hair = that of its hair. false = nothing
coat_kinds = coat_kinds or {}   -- [race]; emptied on map unload
function coat_kind(race)
    if coat_kinds[race] ~= nil then return coat_kinds[race] end
    if coat_on() then
        local ok, err = pcall(make_coat, race)
        if not ok then dfhack.printerr('bloodlines: coat values failed: ' .. tostring(err)) end
    end
    local raw = df.creature_raw.find(race)
    local caste, k = raw.caste[0], {id = raw.creature_id, race = race, at = {}}
    local TYPE = df.appearance_modifier_type
    for _, m in ipairs(caste.bp_appearance.modifiers) do
        local noun, t = m.modifier.noun, TYPE[m.modifier.type]
        if noun == 'scales' and t == 'CLOSE_SET' then k.hard = true
        elseif t == 'CURLY' and (noun == 'coat' or noun == 'wool' or noun == 'feathers') then k.soft = noun end
    end
    k.wool = k.soft == 'wool'
    if k.soft == 'coat' and #caste.shearable_tissue_layer > 0 then
        local own = dfhack.matinfo.find('CREATURE:' .. k.id .. ':BLOODLINES_WOOL')   -- from another mod's raws
        local hair = dfhack.matinfo.find('CREATURE:' .. k.id .. ':HAIR')
        if hair then k.fleece, k.hair, k.own_wool = own and own.type or hair.type, hair.type, own and true or false end
    end
    coat_kinds[race] = not (caste.flags.CAN_LEARN or caste.flags.CAN_SPEAK) and (k.soft or k.hard) and k or false
    if coat_kinds[race] and (state.wollarten or {})[k.id] then call_wool(k) end
    return coat_kinds[race]
end

-- Genes --------------------------------------------------------------------------

-- The game's own genes of an animal as text
local function print_of(g)
    local t = {}
    for i = 0, #g.appearance - 1 do t[#t + 1] = g.appearance[i] end
    for i = 0, #g.colors - 1 do t[#t + 1] = g.colors[i] end
    return table.concat(t, ',')
end

-- Genes of an animal from outside, {coat, scales}; text: the game's genes
function coat_from_text(race, text)
    local k, s = coat_kind(race), race + 7
    for i = 1, #text do s = (s * 31 + text:byte(i)) % 2147483647 end
    local function draw(p) s = (s * 48271) % 2147483647 return s / 2147483647 < p and STRONG or WEAK end
    for _ = 1, 5 do draw(0) end
    local out = {}
    if k.soft then
        local p, t = share_of(COATS, k.id) or ANY_COAT, {}
        for i = 1, COAT_LETTERS do
            t[i] = draw(i <= 2 and p[1] or i >= DENSE and p[3] or (i == LENGTH or i == LENGTH + 1) and p[2] or 0.5)
        end
        out.coat = table.concat(t)
    end
    if k.hard then
        local p, t = share_of(SCALES, k.id) or k.id:find('^FISH_') and FISH or ANY_SCALES, {}
        for i = 1, SCALE_LETTERS do t[i] = draw(i >= BARE and BARE_SHARE or p[(i - 1) // 10 + 1]) end
        out.scales = table.concat(t)
    end
    return out
end

local function saved_coat(id, k)
    local m = (state.merkmale or {})[key(id)]
    if not m then return nil end
    if k.soft and (type(m.coat) ~= 'string' or #m.coat ~= COAT_LETTERS) then return nil end
    if k.hard and (type(m.scales) ~= 'string' or #m.scales ~= SCALE_LETTERS) then return nil end
    return m
end

-- {coat = genes, scales = genes} of an animal, nil for species without values.
-- u may be nil for an animal that is gone: then only what was saved
function coat_genes(u, id, race)
    local k = coat_kind(u and u.race or race)
    if not k then return nil end
    return saved_coat(u and u.id or id, k) or u and coat_from_text(u.race, print_of(u.appearance.genes)) or nil
end

local function save_coat(id, g)
    local k = key(id)
    state.merkmale[k] = state.merkmale[k] or {}
    state.merkmale[k].coat, state.merkmale[k].scales = g.coat, g.scales
    big_changed('merkmale', k)
end

-- At the mating: the genes of a parent, in case it is gone when the young are born
function keep_coat(u)
    if not coat_on() then return end
    local k = coat_kind(u.race)
    if k and not saved_coat(u.id, k) then save_coat(u.id, coat_genes(u)) end
end

function cross_coat(a, b, rates)
    local t, chance = {}, COAT_MUTATION * (rates and rates.flip or 1)
    for i = 1, #a, 2 do
        for n, parent in ipairs{a, b} do
            local j = i + roll(0, 1)
            local g = parent:sub(j, j)
            if roll() < chance then g = g == STRONG and WEAK or STRONG end
            t[i + n - 1] = g
        end
    end
    return table.concat(t)
end

local function count(g, from, to) local _, n = g:sub(from, to):gsub(STRONG, '') return n end

-- Hair and feathers in the game's values: curl 0..200, density 50..150, length 20..290
function coat_values(g)
    local c, m = count(g, CURL, CURL + 1), count(g, CURL + 2, CURL + 5) - 2
    local l, k = count(g, LENGTH, LENGTH + 1), count(g, LENGTH + 2, LENGTH + 5) - 2
    return {CURLY = c == 0 and 40 + 18 * m or c == 1 and 120 + 12 * m or 172 + 10 * m,
        LENGTH = l == 2 and 215 + 35 * k or 60 + 19 * k,
        DENSE = 50 + 10 * count(g, DENSE, COAT_LETTERS)}
end

-- Scales: 50..150 each; DENSE only says whether there are any
function scale_values(g)
    local bare = count(g, BARE, SCALE_LETTERS)
    return {CLOSE_SET = 50 + 10 * count(g, SET, SET + 9), THICKNESS = 50 + 10 * count(g, THICK, THICK + 9),
        BROADNESS = math.max(10, 50 + 10 * count(g, BROAD, BROAD + 9) - (bare == 1 and 40 or 0)),
        DENSE = bare == 2 and 50 or 100}
end

-- A coat like wool: curly, quite dense and two long genes
function is_woolly(coat)
    if not coat then return false end
    local v = coat_values(coat)
    return v.CURLY >= 150 and v.DENSE >= 130 and count(coat, LENGTH, LENGTH + 1) == 2
end

-- Real wool: the prime and defect pairs of the wool genes make the fleece denser or thinner
local function dense_by_wool(u, v)
    local t = (state.merkmale or {})[key(u.id)]
    if not (t and t.wool and wool_on()) then return v end
    local w = wool_of(t.wool)
    return w.hairless and 0 or math.max(20, v + 15 * w.prime - (w.defect > 0 and 30 or 0))
end

-- Into the animal ----------------------------------------------------------------

-- Where the values of a caste stand in the animal's list: {{position, 'soft' or 'hard', type}, ...}
local function places(k, u)
    if k.at[u.caste] then return k.at[u.caste] end
    local looks, what, l = df.creature_raw.find(u.race).caste[u.caste].bp_appearance, {}, {}
    for i, m in ipairs(looks.modifiers) do
        local noun, t = m.modifier.noun, df.appearance_modifier_type[m.modifier.type]
        what[i] = noun == 'scales' and {'hard', t}
            or noun == k.soft and (t ~= 'LENGTH' or not k.wool) and {'soft', t} or false
    end
    for i, n in ipairs(looks.modifier_idx) do
        if what[n] then table.insert(l, {i, what[n][1], what[n][2]}) end
    end
    k.at[u.caste] = l
    return l
end

-- Writes the values; the description of the game follows. True if the state changed
function write_coat(u)
    local k = coat_kind(u.race)
    local a, l, g = u.appearance.bp_modifiers, places(k, u), coat_genes(u)
    if coat_made[u.race] and l[1] and l[#l][1] >= #a then right_length(u) end
    if not g or #l == 0 or l[#l][1] >= #a then return false end
    local changed = false
    local v = {soft = g.coat and coat_values(g.coat), hard = g.scales and scale_values(g.scales)}
    if k.wool then v.soft.DENSE = dense_by_wool(u, v.soft.DENSE) end
    if k.fleece and is_woolly(g.coat) then
        -- its length is that of the wool from now on, which grows and is shorn. The
        -- game forgets it when it loads the save, so the state keeps it
        state.vlies = state.vlies or {}
        local now_long = state.vlies[key(u.id)]
        if type(now_long) == 'number' then v.soft.LENGTH = now_long
        else state.vlies[key(u.id)] = v.soft.LENGTH changed = true end
    end
    for _, p in ipairs(l) do
        local n = v[p[2]] and v[p[2]][p[3]]
        if n and a[p[1]] ~= n then a[p[1]] = n end
    end
    return changed
end

-- Every full scan asks this for every animal; done once since the fortress was loaded
coat_known = coat_known or {}
function coat_seen(u)
    if coat_known[u.id] then return false end
    if not coat_on() then return false end
    if not coat_kind(u.race) then coat_known[u.id] = true return false end
    local changed = false
    if not saved_coat(u.id, coat_kind(u.race)) then
        -- just born: its parents decide, as soon as the birth is recorded
        if u.relationship_ids.Mother ~= -1 and dfhack.units.getAge(u, true) < 0.1 and not state.children[key(u.id)] then return false end
        -- bred here before coats were inherited: made up for once, the parents first
        local c = state.children[key(u.id)]
        if c and (c.mother ~= -1 or c.father ~= -1) then
            coat_known[u.id] = true
            for _, id in ipairs{c.mother or -1, c.father or -1} do
                local p = id ~= -1 and not coat_known[id] and df.unit.find(id)
                if p then coat_seen(p) end
            end
            inherit_coat(u, df.unit.find(c.mother or -1), c.mother, df.unit.find(c.father or -1), c.father)
            return true
        end
    end
    if write_coat(u) then changed = true end
    coat_known[u.id] = true
    return changed
end

function inherit_coat(child, mother, mother_id, father, father_id, rates)
    local k = coat_on() and coat_kind(child.race)
    if not k then return end
    local function genes_of(u, id)
        if u and u.race ~= child.race then u = nil end
        return coat_genes(u, id, child.race)
    end
    local text = print_of(child.appearance.genes)
    local a = genes_of(mother, mother_id) or coat_from_text(child.race, text .. 'm')
    local b = genes_of(father, father_id) or coat_from_text(child.race, text .. 'f')
    local g = {}
    if k.soft then g.coat = cross_coat(a.coat, b.coat, rates) end
    if k.hard then g.scales = cross_coat(a.scales, b.scales, rates) end
    save_coat(child.id, g)
    write_coat(child)
    coat_known[child.id] = true
end

-- Wool of other animals ------------------------------------------------------------

local function wool_places(u)
    local l = {}
    for _, p in ipairs(places(coat_kind(u.race), u)) do
        if p[2] == 'soft' and p[3] == 'LENGTH' then table.insert(l, p[1]) end
    end
    return l
end
function wool_length(u) local l = wool_places(u) return l[1] and u.appearance.bp_modifiers[l[1]] or 0 end

-- Daily: such wool grows by 1, extremely dense one every fourth day by 2. The
-- density of real wool follows the wool genes
function coat_daily()
    if not coat_on() then return end
    local day = now() // TICKS_PER_DAY_SCAN
    for _, u in ipairs(df.global.world.units.active) do
        local k = is_tracked(u) and not dfhack.units.isDead(u) and coat_kind(u.race)
        if k and k.wool then write_coat(u)
        elseif k and k.fleece then
            local g = coat_genes(u)
            if is_woolly(g.coat) then
                if not (state.vlies or {})[key(u.id)] then write_coat(u) end
                local n = day % 4 == 0 and coat_values(g.coat).DENSE >= 145 and 2 or 1
                local a = u.appearance.bp_modifiers
                for _, i in ipairs(wool_places(u)) do a[i] = math.min(COAT_FULL, a[i] + n) end
                state.vlies[key(u.id)] = wool_length(u)
            end
        end
    end
    for id in pairs(state.vlies or {}) do
        if not df.unit.find(tonumber(id)) then state.vlies[id] = nil end
    end
end

-- Threads from one fleece: a sheep of normal size gives 7, others by their size
-- (cat 1, dog 5), extremely dense wool 1.4 times as many
function fleece_threads(size, dense)
    return math.max(1, math.min(MOST_THREADS, math.floor(7 * (size / 5000) ^ 0.8 * (dense and 1.4 or 1) + 0.4)))
end

-- The game makes one thread from the hair of each part of the body that has
-- enough of it, and is done when all are bare. A piece of hair is far too thin
-- for that. So the mod makes it large enough and leaves the hair only on as
-- many parts as there are to be threads, the largest ones.
local FLEECE_SIZE = 160000
local function parts_of(it) return it.body.components.body_part_status end
local function bare_parts(it)
    local n = 0
    for _, p in ipairs(parts_of(it)) do if p.missing then n = n + 1 end end
    return n
end
local function leave_hair(it, k, n)
    local raw, status, list = df.creature_raw.find(it.race), parts_of(it), {}
    for i, p in ipairs(raw.caste[it.caste].body_info.body_parts) do
        if not status[i].missing then
            local hair = false
            for _, l in ipairs(p.layers) do if raw.tissue[l.tissue_id].mat_type == k.hair then hair = true end end
            if hair then table.insert(list, {i = i, size = p.relsize}) else status[i].missing = true end
        end
    end
    table.sort(list, function(a, b) if a.size ~= b.size then return a.size > b.size end return a.i < b.i end)
    for j = n + 1, #list do status[list[j].i].missing = true end
    return math.min(n, #list)
end

-- Every full scan: new pieces of hair of woolly animals (shorn or butchered)
-- become fleeces, and threads spun from them become wool: only a thread
-- carries a material that can be changed. Returns true if the state changed
coat_item_next = coat_item_next   -- first item id not looked at yet
function watch_fleeces()
    local last, changed = df.global.item_next_id, false
    if not coat_item_next or coat_item_next > last then coat_item_next = last end
    if not coat_on() then coat_item_next = last return false end
    state.vlies_stueck = state.vlies_stueck or {}
    local spun = {}   -- [race] = threads made since the last look
    for id, w in pairs(state.vlies_stueck) do
        local it = df.item.find(tonumber(id))
        local m = it and bare_parts(it) or w.m + w.n   -- used up: the rest was spun
        if m > w.m then
            spun[w.race] = (spun[w.race] or 0) + m - w.m
            w.n, w.m, changed = w.n - m + w.m, m, true
        end
        if not it then state.vlies_stueck[id] = nil changed = true end
    end
    for id = coat_item_next, last - 1 do
        local it = df.item.find(id)
        if it and it._type == df.item_threadst and (spun[it.mat_index] or 0) > 0 then
            local k = coat_kind(it.mat_index)
            if k and it.mat_type == k.hair and k.own_wool then
                it.mat_type = k.fleece
                it:calculateWeight()
                spun[it.mat_index] = spun[it.mat_index] - 1
            end
        elseif it and it._type == df.item_corpsepiecest and it.unit_id ~= -1 then
            local u = df.unit.find(it.unit_id)
            local k, t, z = u and coat_kind(u.race), it.largest_tissue, it.body.size_info
            if k and k.fleece and t.mat_type == k.hair and t.mat_index == u.race and is_woolly(coat_genes(u).coat) then
                local n = leave_hair(it, k, fleece_threads(z.size_base, coat_values(coat_genes(u).coat).DENSE >= 145))
                local f = math.max(1, FLEECE_SIZE / math.max(1, z.size_cur))
                for name, e in pairs{size = 1, area = 2 / 3, length = 1 / 3} do
                    for _, x in ipairs{'_cur', '_base'} do z[name .. x] = math.floor(z[name .. x] * f ^ e) end
                end
                state.vlies = state.vlies or {}
                state.vlies[key(u.id)], changed = wool_length(u), true   -- shorn
                if n > 0 then
                    state.wollarten = state.wollarten or {}
                    state.wollarten[k.id] = true
                    call_wool(k)
                    it.corpse_flags.hair_wool, it.material_amount.HairWool = true, n
                    it:calculateWeight()
                    state.vlies_stueck[key(id)] = {race = u.race, n = n, m = bare_parts(it)}
                    changed = true
                end
            end
        end
    end
    coat_item_next = last
    return changed
end

-- Switched off: values the game has no word for, so its descriptions are as
-- without the mod. Wool that grows on other animals stops. What the species got
-- stays in memory until the game is loaded again
local PLAIN = {CURLY = 90}
function coat_off()
    for _, u in ipairs(df.global.world.units.all) do
        local k = coat_made[u.race] and coat_kinds[u.race]
        if k then
            right_length(u)
            for _, p in ipairs(places(k, u)) do u.appearance.bp_modifiers[p[1]] = PLAIN[p[3]] or 100 end
        end
    end
    state.vlies = {}
    coat_kinds, coat_known = {}, {}
end

function forget_coats()
    coat_kinds, coat_known, coat_made, coat_item_next = {}, {}, {}, nil
end

-- Rows on the Traits page ------------------------------------------------------------
-- The same steps as the game's words
local STEPS = {CURLY = {10, 85, 95, 150, 190}, LENGTH = {25, 50, 75, 130, 180, 250}, DENSE = {55, 70, 90, 110, 130, 145},
    CLOSE_SET = {55, 70, 90, 110, 130, 145}, THICKNESS = {55, 70, 90, 110, 130, 145}, BROADNESS = {55, 70, 90, 110, 130, 145}}
function coat_word(what, v)
    local n = 1
    for i, limit in ipairs(STEPS[what]) do if v >= limit then n = i + 1 end end
    return T('coat_' .. what .. '_' .. n)
end

-- {label key, now, gen, genes, word} for each row; empty without values or when off
function coat_rows(u)
    local rows = {}
    local k = coat_on() and coat_kind(u.race)
    if not k then return rows end
    if in_arena() then pcall(coat_seen, u) end   -- no main loop there
    local g = coat_genes(u)
    local function row(label, what, v, genes, from, to, now)
        table.insert(rows, {label = label, now = (now or v[what]) .. '%', gen = v[what] .. '%', genes = genes:sub(from, to),
            word = coat_word(what, now or v[what])})
    end
    if g.coat then
        local v, n = coat_values(g.coat), k.soft == 'feathers' and 'feather' or 'hair'
        local woolly = k.fleece and is_woolly(g.coat)
        row('traits_' .. n .. '_curl', 'CURLY', v, g.coat, CURL, CURL + 5)
        if not k.wool then
            row('traits_' .. n .. '_length', 'LENGTH', v, g.coat, LENGTH, LENGTH + 5, woolly and wool_length(u) or nil)
        end
        row('traits_' .. n .. '_density', 'DENSE', v, g.coat, DENSE, COAT_LETTERS, k.wool and dense_by_wool(u, v.DENSE) or nil)
        if woolly then
            local x = wool_length(u)
            table.insert(rows, {label = 'traits_fleece', now = math.min(100, x * 100 // COAT_FULL) .. '%', word = T(x >= COAT_FULL and 'wool_ready' or 'fleece_growing'),
                pen = x >= COAT_FULL and COLOR_LIGHTGREEN or COLOR_WHITE})
        end
    end
    if g.scales then
        local v, bare = scale_values(g.scales), count(g.scales, BARE, SCALE_LETTERS)
        row('traits_scale_set', 'CLOSE_SET', v, g.scales, SET, SET + 9)
        row('traits_scale_thickness', 'THICKNESS', v, g.scales, THICK, THICK + 9)
        row('traits_scale_breadth', 'BROADNESS', v, g.scales, BROAD, BROAD + 9)
        table.insert(rows, {label = 'traits_scaleless', genes = g.scales:sub(BARE, SCALE_LETTERS), word = T('scaleless_' .. bare)})
    end
    return rows
end
