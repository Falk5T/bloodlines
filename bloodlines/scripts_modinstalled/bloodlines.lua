-- bloodlines.lua – Bloodlines: Animal Breeding & Genetics (DFHack)
-- Vatererkennung + Vererbung aller Attribute ueber Genpaare
--@module = true
--@enable = true
--[====[
bloodlines
==========
Bloodlines - Animal Breeding & Genetics (version 1.0.2)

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
  bloodlines nicknames on|off|apply
                        nicknames like "G3 B4" (generation 3, litter B, 4th young);
                        apply = name young born earlier (default: on)
  bloodlines details off|skill|always
                        breeding details window; skill (default): exact values with a
                        Proficient animal trainer or caretaker, genes from Expert on
  enable bloodlines / disable bloodlines
                        switch the mod on or off for the current fortress
]====]

local utils = require('utils')
local gui = require('gui')
local widgets = require('gui.widgets')
local overlay = require('plugins.overlay')

local GLOBAL_KEY = 'bloodlines'
local VERSION = '1.0.2'

-------------------------------------------------------------------------
-- EINSTELLUNGEN
local NUR_TIERE    = true   -- false = auch Zwerge & andere intelligente Wesen
local STREUUNG     = 0.03   -- normale Abweichung vom Elternmittel (+-3 %)
local MUT_CHANCE   = 0.02   -- Chance pro Attribut auf grosse Mutation (2 %)
local MUT_MIN      = 0.10   -- grosse Mutation: mindestens 10 % ...
local MUT_MAX      = 0.25   -- ... hoechstens 25 % hoch oder runter
local GRENZE       = 'art'  -- 'art' = Spanne der Tierart aus den Raws, 'hart' = 0..5000
local VERERBUNG    = 'mendel' -- Standard fuer neue Festungen: 'mendel' (Genpaare) oder 'blend'
                              -- (Elternmittel); umschaltbar mit "zucht mode mendel|blend"
local GENPAARE     = 5      -- Mendel: Genpaare pro Attribut (alle stark = Maximum der Art)
local GEN_MUTATION = 0.005  -- Mendel: Chance pro Gen, bei der Weitergabe umzukippen
local INZUCHT      = 'off'  -- Standard: zusaetzlicher Abzug ueber den Inzuchtgrad aus dem
                            -- Stammbaum: 'off', 'mild' oder 'strong' ("zucht inbreeding ...")
local DEFEKTE      = true   -- Standard: rezessive Defekt-Gene ("zucht defects on|off", nur Mendel)
local SUPERGENE    = true   -- Standard: rezessive Prime-Gene ("zucht primegenes on|off", nur Mendel)
local SPITZNAMEN   = true   -- Standard: Nachwuchs bekommt Spitznamen wie "G3 B4"
                            -- (Generation 3, B-Wurf, 4. Jungtier; "zucht nicknames on|off")
local INZUCHT_FAKTOR = {mild = 0.4, strong = 0.8}  -- Abzug = Inzuchtgrad * Faktor (Geschwister: 25 %)
local FITNESS      = {'TOUGHNESS', 'RECUPERATION', 'DISEASE_RESISTANCE', 'ENDURANCE'}
local DEFEKT_ANTEIL  = 0.03  -- Gruender: Chance pro schwachem Gen, ein Defekt-Gen zu sein
local DEFEKT_MUTATION = 0.001 -- Chance pro Gen und Weitergabe, zum Defekt-Gen zu werden
local DEFEKT_STRAFE  = 0.35  -- ausgepraegter Defekt (beide Gene eines Paares defekt): -35 %
local SUPER_MUTATION = 0.0002 -- Chance pro Gen und Weitergabe, zum Super-Gen zu werden
local SUPER_TRAEGER  = 0.02   -- einzelnes Super-Gen: +2 % (kaum merkbar)
local SUPER_BONUS    = 0.35   -- ausgepraegt (beide Gene eines Paares super): +35 %,
                              -- darf ueber das Maximum der Art hinaus (bis 5000)
local DETAILS      = 'skill' -- Standard Detail-Fenster: 'off', 'skill' (je nach bestem Tiertrainer/
                            -- Tierpfleger der Festung) oder 'always' ("zucht details ...")
local WISSEN_WERTE = 5      -- ab Proficient: genaue Werte und Elternwerte
local WISSEN_GENE  = 8      -- ab Expert: zusaetzlich Gene (verdeckte Defekte/Prime-Gene)
local HISTFIG      = true   -- Festungs-Nachwuchs + Eltern werden historische Figuren
                            -- (Eltern erscheinen dann im normalen Reiter "Relations")
-------------------------------------------------------------------------

local POLL_TICKS = 25          -- wie oft geprueft wird (in Ticks)
local ADJ_RANGE = 2            -- Radius fuer Fallback "Maennchen daneben"

local function default_state()
    return {
        enabled = false,
        pregnancies = {},  -- [mutter_id] = {father=id, method='gene'|'nachbar'|'unbekannt', tick=n}
        children = {},     -- [kind_id]   = {mother=id, father=id, method=...}
        erb = {},          -- [unit_id]   = {p={STRENGTH=..}, m={FOCUS=..}}  Erbwerte
        traeger = {},      -- [unit_id]   = {[farb_modifier_index]=pattern_id}  bewiesene verdeckte Farben
        gen = {},          -- [unit_id]   = {p={STRENGTH='10110...'}, m={...}}  Mendel-Genotyp
        mode = nil,        -- 'mendel' | 'blend' (nil = Standard VERERBUNG)
        details = nil,     -- Detail-Fenster: 'off'|'skill'|'always' (nil = Standard DETAILS)
        inzucht = nil,     -- 'off'|'mild'|'strong' (nil = Standard INZUCHT)
        defekte = nil,     -- true/false (nil = Standard DEFEKTE)
        supergene = nil,   -- true/false (nil = Standard SUPERGENE)
        namen = nil,       -- true/false (nil = Standard SPITZNAMEN)
        wuerfe = {},       -- [race] = Anzahl Wuerfe/Gelege in dieser Festung (fuer A-, B-, C-Wurf)
        eggs = {},         -- [item_id]   = {mother=, father=, method=, race=, x=, y=, z=, n=, gone=tick|nil}
    }
end

state = state or default_state()
loaded_site = loaded_site  -- site_id der Festung, deren Stand geladen ist

function isEnabled()
    return state.enabled
end

zucht_version = zucht_version or 0

-- Kommazahlen nie speichern: DFHack schreibt sie mit dem Dezimaltrenner des
-- Systems (z. B. "0,25" auf deutschem Windows), und das gespeicherte JSON ist
-- danach nicht mehr lesbar. Ganzzahlige Floats werden zu Integern, alles andere
-- wird gerundet (gespeicherte Werte sind ohnehin ganzzahlig, siehe coi_e4).
local function nur_ganzzahlen(t, tiefe)
    if tiefe > 8 then return end
    for k, v in pairs(t) do
        local typ = type(v)
        if typ == 'table' then
            nur_ganzzahlen(v, tiefe + 1)
        elseif typ == 'number' and math.type(v) == 'float' then
            t[k] = math.tointeger(v) or math.floor(v + 0.5)
        end
    end
end

local function persist()
    zucht_version = zucht_version + 1
    nur_ganzzahlen(state, 0)
    dfhack.persistent.saveSiteData(GLOBAL_KEY, state)
end

-- gespeicherten Stand lesen; JSON mit Komma-Dezimalzahlen (aeltere Version auf
-- Systemen mit deutschem Zahlenformat) wird dabei repariert
local function lade_gespeichert()
    local ok, daten = pcall(dfhack.persistent.getSiteData, GLOBAL_KEY)
    if ok then return daten end
    local roh = dfhack.persistent.getSiteDataString and dfhack.persistent.getSiteDataString(GLOBAL_KEY)
    if roh then
        local ok2, repariert = pcall(require('json').decode, (roh:gsub('(%d),(%d)', '%1.%2')))
        if ok2 then
            dfhack.printerr('bloodlines: repaired saved data of this fortress')
            return repariert
        end
    end
    dfhack.printerr('bloodlines: could not read saved data: ' .. tostring(daten))
    return nil
end

-- Inzuchtgrad eines Jungtiers (gespeichert als Zehntausendstel)
local function coi_von(c)
    if not c then return nil end
    if c.coi_e4 then return c.coi_e4 / 10000 end
    return tonumber(c.coi)
end

local function now()
    return dfhack.world.ReadCurrentYear() * 403200 + dfhack.world.ReadCurrentTick()
end

local function key(id) return tostring(id) end

local function uname(u)
    if not u then return '?' end
    return ('%s (#%d)'):format(dfhack.units.getReadableName(u), u.id)
end

-- Tiere = alles, was nicht sprechen/lernen kann (keine Zwerge, Elfen, ...)
local function is_animal(u)
    local flags = u.enemy.caste_flags
    return not (flags.CAN_SPEAK or flags.CAN_LEARN)
end

local function passt_filter(u)
    return not NUR_TIERE or is_animal(u)
end

-------------------------------------------------------------------------
-- Attribute & Erbwerte

local PHYS, MENT = {}, {}
for i = df.physical_attribute_type._first_item, df.physical_attribute_type._last_item do
    table.insert(PHYS, df.physical_attribute_type[i])
end
-- Geistige Attribute nach Nutzen fuer Tiere sortiert: zuerst die, die im Kampf
-- wirken (Willpower, Kinesthetic/Spatial Sense) oder die Wahrnehmung (Focus),
-- danach die, die fuer Tiere nichts bewirken (erst bei Zwergen interessant)
local MENT_REIHENFOLGE = {'WILLPOWER', 'KINESTHETIC_SENSE', 'SPATIAL_SENSE', 'FOCUS',
    'PATIENCE', 'ANALYTICAL_ABILITY', 'CREATIVITY', 'INTUITION', 'MEMORY',
    'LINGUISTIC_ABILITY', 'MUSICALITY', 'EMPATHY', 'SOCIAL_AWARENESS'}
do
    local da = {}
    for i = df.mental_attribute_type._first_item, df.mental_attribute_type._last_item do
        da[df.mental_attribute_type[i]] = true
    end
    for _, a in ipairs(MENT_REIHENFOLGE) do
        if da[a] then table.insert(MENT, a); da[a] = nil end
    end
    for i = df.mental_attribute_type._first_item, df.mental_attribute_type._last_item do
        local a = df.mental_attribute_type[i]
        if da[a] then table.insert(MENT, a) end   -- falls DF neue Attribute bekommt
    end
end

local NAMEN = {
    STRENGTH='Strength', AGILITY='Agility', TOUGHNESS='Toughness',
    ENDURANCE='Endurance', RECUPERATION='Recuperation', DISEASE_RESISTANCE='Disease resistance',
    ANALYTICAL_ABILITY='Analytical ability', FOCUS='Focus', WILLPOWER='Willpower',
    CREATIVITY='Creativity', INTUITION='Intuition', PATIENCE='Patience',
    MEMORY='Memory', LINGUISTIC_ABILITY='Linguistic ability', SPATIAL_SENSE='Spatial sense',
    MUSICALITY='Musicality', KINESTHETIC_SENSE='Kinesthetic sense', EMPATHY='Empathy',
    SOCIAL_AWARENESS='Social awareness',
}

-- fuer Geburtsmeldungen: "A remarkably strong Puppy was born!"
local ADJEKTIV = {
    STRENGTH='strong', AGILITY='agile', TOUGHNESS='tough', ENDURANCE='hardy',
    RECUPERATION='resilient', DISEASE_RESISTANCE='healthy', ANALYTICAL_ABILITY='clever',
    FOCUS='focused', WILLPOWER='strong-willed', CREATIVITY='creative', INTUITION='intuitive',
    PATIENCE='patient', MEMORY='sharp', LINGUISTIC_ABILITY='eloquent', SPATIAL_SENSE='perceptive',
    MUSICALITY='musical', KINESTHETIC_SENSE='nimble', EMPATHY='empathetic',
    SOCIAL_AWARENESS='socially aware',
}

-- interne Methoden-Kennungen (bleiben im Spielstand) -> Anzeige
local METHODE = {gene = 'genes', nachbar = 'nearby', unbekannt = 'unknown'}
local function meth(m) return METHODE[m] or tostring(m) end

local function soul_of(u)
    return u.status.current_soul
end

-- Spanne der Art: 7 Werte (min .. median(index 3) .. max)
local function att_range(race, caste, kind, att)
    local c = df.creature_raw.find(race).caste[caste]
    if kind == 'p' then return c.attributes.phys_att_range[att] end
    return c.attributes.ment_att_range[att]
end

-- aktuelle Werte als Erbwert-Schnappschuss
local function snapshot(u)
    local e = {p = {}, m = {}}
    for _, a in ipairs(PHYS) do e.p[a] = u.body.physical_attrs[a].value end
    local soul = soul_of(u)
    if soul then
        for _, a in ipairs(MENT) do e.m[a] = soul.mental_attrs[a].value end
    end
    return e
end

-- Erbwert eines Tieres; Gruender-Tiere bekommen beim ersten Mal ihre aktuellen Werte
local function get_erb(u)
    local k = key(u.id)
    if not state.erb[k] then state.erb[k] = snapshot(u) end
    return state.erb[k]
end

-- "Durchschnitts-Elternteil" der Art, falls der Vater unbekannt ist
local function median_erb(race, caste)
    local e = {p = {}, m = {}}
    for _, a in ipairs(PHYS) do e.p[a] = att_range(race, caste, 'p', a)[3] end
    for _, a in ipairs(MENT) do e.m[a] = att_range(race, caste, 'm', a)[3] end
    return e
end

local function vererbe_wert(wm, wv, range)
    local basis = ((wm or range[3]) + (wv or range[3])) / 2
    local wert
    if math.random() < MUT_CHANCE then
        local staerke = MUT_MIN + math.random() * (MUT_MAX - MUT_MIN)
        local richtung = math.random() < 0.5 and -1 or 1
        wert = basis * (1 + richtung * staerke)
    else
        -- Dreiecksverteilung: Werte nahe am Elternmittel sind am haeufigsten
        wert = basis * (1 + (math.random() + math.random() - 1) * STREUUNG)
    end
    local lo, hi = 0, 5000
    if GRENZE == 'art' then lo, hi = range[0], range[6] end
    return math.floor(math.max(lo, math.min(hi, wert)) + 0.5)
end

-- schreibt Wert + passende Obergrenze (Formel wie DF: start + max(start, median))
local function setze_attr(obj, wert, median)
    obj.value = wert
    obj.max_value = math.min(5000, wert + math.max(wert, median))
end

local function vererbe(kind, em, ev)
    local e = {p = {}, m = {}}
    for _, a in ipairs(PHYS) do
        local r = att_range(kind.race, kind.caste, 'p', a)
        e.p[a] = vererbe_wert(em.p[a], ev.p[a], r)
        setze_attr(kind.body.physical_attrs[a], e.p[a], r[3])
    end
    local soul = soul_of(kind)
    if soul then
        for _, a in ipairs(MENT) do
            local r = att_range(kind.race, kind.caste, 'm', a)
            e.m[a] = vererbe_wert(em.m[a], ev.m[a], r)
            setze_attr(soul.mental_attrs[a], e.m[a], r[3])
        end
    end
    state.erb[key(kind.id)] = e
end

-------------------------------------------------------------------------
-- Mendel-Vererbung: jedes Attribut haengt an GENPAARE Genpaaren. Jedes Gen
-- ist "stark" (1) oder "schwach" (0). Wert = Median + Effekt * (stark - schwach),
-- alle Gene stark = Maximum der Art. Das Jungtier bekommt pro Genpaar zufaellig
-- je ein Gen von Mutter und Vater; Gene vermischen sich nicht.

local function modus()
    return state.mode or VERERBUNG
end

-- Schalter der Festung (nil = Standard aus den Einstellungen)
local function defekte_an()
    if state.defekte == nil then return DEFEKTE end
    return state.defekte
end
local function supergene_an()
    if state.supergene == nil then return SUPERGENE end
    return state.supergene
end

local function gen_effekt(r)
    return (r[6] - r[3]) / (2 * GENPAARE)
end

local function wert_aus_gen(g, r)
    local s = 0
    for i = 1, #g do
        local c = g:sub(i, i)
        s = s + ((c == '1' or c == 's') and 1 or -1)
    end
    return r[3] + gen_effekt(r) * s
end

local function mische(t)
    for i = #t, 2, -1 do
        local j = math.random(i)
        t[i], t[j] = t[j], t[i]
    end
    return t
end

-- Genotyp, der zu einem vorhandenen Wert passt (fuer Gruender und Umstellung)
local function gen_aus_wert(wert, r)
    local n = 2 * GENPAARE
    local k = math.floor(((wert - r[3]) / gen_effekt(r) + n) / 2 + 0.5)
    k = math.max(0, math.min(n, k))
    local t = {}
    for i = 1, n do t[i] = i <= k and '1' or '0' end
    for i = 1, n do
        if t[i] == '0' and defekte_an() and math.random() < DEFEKT_ANTEIL then t[i] = 'd' end
    end
    return table.concat(mische(t))
end

local function zufalls_gen()
    local t = {}
    for i = 1, 2 * GENPAARE do
        t[i] = math.random() < 0.5 and '1'
            or ((defekte_an() and math.random() < DEFEKT_ANTEIL) and 'd' or '0')
    end
    return table.concat(t)
end

local function gen_gueltig(g)
    return g and g.p and type(g.p.STRENGTH) == 'string' and #g.p.STRENGTH == 2 * GENPAARE
end

-- Genotyp eines Tieres; fehlt er, wird er aus dem Erbwert abgeleitet
local function get_gen(u, id, race, caste)
    if not id or id == -1 then return nil end
    local k = key(id)
    if gen_gueltig(state.gen[k]) then return state.gen[k] end
    local e = (u and get_erb(u)) or state.erb[k]
    if not e then return nil end
    local g = {p = {}, m = {}}
    for _, a in ipairs(PHYS) do
        local r = att_range(race, caste, 'p', a)
        g.p[a] = gen_aus_wert(e.p[a] or r[3], r)
    end
    for _, a in ipairs(MENT) do
        local r = att_range(race, caste, 'm', a)
        g.m[a] = gen_aus_wert(e.m[a] or r[3], r)
    end
    state.gen[k] = g
    return g
end

local function kreuze(gm, gv)
    gm, gv = gm or zufalls_gen(), gv or zufalls_gen()
    local t = {}
    for i = 1, GENPAARE do
        for _, eltern in ipairs({gm, gv}) do
            local pos = 2 * i - 1 + math.random(0, 1)
            local a = eltern:sub(pos, pos)
            if math.random() < GEN_MUTATION then
                a = (a == '1' or a == 's') and '0' or '1'   -- auch Defekt/Super kann verloren gehen
            end
            if defekte_an() and a ~= 'd' and math.random() < DEFEKT_MUTATION then a = 'd' end
            if supergene_an() and a ~= 's' and math.random() < SUPER_MUTATION then a = 's' end
            table.insert(t, a)
        end
    end
    return table.concat(t)
end

-- ausgepraegte Defekte: Genpaare, bei denen beide Gene defekt sind
local function defekte(gs)
    local n = 0
    for i = 1, #gs - 1, 2 do
        if gs:sub(i, i) == 'd' and gs:sub(i + 1, i + 1) == 'd' then n = n + 1 end
    end
    return n
end

-- ausgepraegte Super-Gene (beide Gene eines Paares super) und einzelne Traeger-Gene
local function super(gs)
    local paare, einzeln = 0, 0
    for i = 1, #gs - 1, 2 do
        local a, b = gs:sub(i, i), gs:sub(i + 1, i + 1)
        if a == 's' and b == 's' then paare = paare + 1
        elseif a == 's' or b == 's' then einzeln = einzeln + 1 end
    end
    return paare, einzeln
end

local function inzucht_modus()
    local m = state.inzucht or INZUCHT
    if m == 'defects' then m = 'off' end   -- alter Spielstand: Defekte laufen jetzt separat
    return m
end

-- Detail-Fenster: 'off' | 'skill' | 'always' (alte Spielstaende: true = always)
local function details_modus()
    local d = state.details
    if d == true then return 'always' end
    if d == 'off' or d == 'skill' or d == 'always' then return d end
    return DETAILS   -- nil oder altes false (war nie bewusst gewaehlt)
end

local STUFEN_NAMEN = {[0] = 'Dabbling', 'Novice', 'Adequate', 'Competent', 'Skilled',
    'Proficient', 'Talented', 'Adept', 'Expert', 'Professional', 'Accomplished', 'Great',
    'Master', 'High Master', 'Grand Master'}
local function skill_name(lvl)
    if not lvl or lvl < 0 then return 'none' end
    return STUFEN_NAMEN[lvl] or 'Legendary'
end

-- bester lebender Tiertrainer/Tierpfleger der Festung (Ergebnis 2 s zwischengespeichert)
local pfleger_cache
local function bester_pfleger()
    local jetzt = dfhack.getTickCount()
    if pfleger_cache and jetzt - pfleger_cache.zeit < 2000 then return pfleger_cache end
    local best = {zeit = jetzt, lvl = -1}
    local skills = {{df.job_skill.ANIMALTRAIN, 'animal trainer'}, {df.job_skill.ANIMALCARE, 'animal caretaker'}}
    for _, u in ipairs(df.global.world.units.active) do
        if dfhack.units.isCitizen(u) and dfhack.units.isAlive(u) then
            for _, sk in ipairs(skills) do
                local ok, lvl = pcall(dfhack.units.getNominalSkill, u, sk[1], true)
                if ok and lvl and lvl > 0 and lvl > best.lvl then
                    -- nur Vor- und Nachname (ohne Spitzname und Beruf), damit die Zeile passt
                    local n = dfhack.units.getReadableName(u):gsub(',.*$', ''):gsub(' "[^"]*"', '')
                    best.lvl, best.name, best.beruf = lvl, n, sk[2]
                end
            end
        end
    end
    pfleger_cache = best
    return best
end

-- Was darf das Detail-Fenster zeigen? -1 = abgeschaltet, 0 = nichts, 1 = Werte, 2 = Werte + Gene
local function wissen_stufe()
    local m = details_modus()
    if m == 'off' then return -1 end
    if m == 'always' then return 2 end
    local b = bester_pfleger()
    if b.lvl >= WISSEN_GENE then return 2 end
    if b.lvl >= WISSEN_WERTE then return 1 end
    return 0
end

local function pfleger_text()
    local b = bester_pfleger()
    if b.lvl < 1 then return 'No animal trainer or caretaker in the fortress yet' end
    return ('Best: %s, %s %s'):format(b.name, skill_name(b.lvl), b.beruf)
end

-- Text an Leerzeichen auf Zeilen von hoechstens `breite` Zeichen umbrechen
-- (als Label-Text mit Zeilenumbruechen, alles in einer Farbe)
local function umbrochen(text, breite, pen)
    local t, zeile = {}, ''
    for wort in text:gmatch('%S+') do
        if zeile ~= '' and #zeile + 1 + #wort > breite then
            table.insert(t, {text = zeile, pen = pen}) table.insert(t, NEWLINE)
            zeile = wort
        else
            zeile = zeile == '' and wort or (zeile .. ' ' .. wort)
        end
    end
    table.insert(t, {text = zeile, pen = pen})
    return t
end

-- vererbbarer Wert aus den Genen, inkl. Defekt- und Super-Gene
local function gen_wert_voll(gs, r)
    local w = wert_aus_gen(gs, r)
    local hi = (GRENZE == 'art') and r[6] or 5000
    if defekte_an() then w = w * (1 - DEFEKT_STRAFE) ^ defekte(gs) end
    if supergene_an() then
        local paare, einzeln = super(gs)
        w = w * (1 + SUPER_BONUS) ^ paare * (1 + SUPER_TRAEGER) ^ einzeln
        if paare > 0 then hi = 5000 end
    end
    local lo = (GRENZE == 'art') and r[0] or 0
    return math.max(lo, math.min(hi, w)), hi
end

local function vererbe_mendel(kind, gm, gv)
    local g, e = {p = {}, m = {}}, {p = {}, m = {}}
    local function eins(art, a, obj)
        local r = att_range(kind.race, kind.caste, art, a)
        local cg = kreuze(gm and gm[art][a], gv and gv[art][a])
        g[art][a] = cg
        local basis, hi = gen_wert_voll(cg, r)
        e[art][a] = math.floor(basis + 0.5)
        -- kleine, nicht erbliche Abweichung: Geschwister mit gleichen Genen
        -- sind nicht exakt gleich
        local wert = basis * (1 + (math.random() + math.random() - 1) * STREUUNG)
        local lo = (GRENZE == 'art') and r[0] or 0
        setze_attr(obj, math.floor(math.max(lo, math.min(hi, wert)) + 0.5), r[3])
    end
    for _, a in ipairs(PHYS) do eins('p', a, kind.body.physical_attrs[a]) end
    local soul = soul_of(kind)
    if soul then
        for _, a in ipairs(MENT) do eins('m', a, soul.mental_attrs[a]) end
    end
    state.gen[key(kind.id)] = g
    state.erb[key(kind.id)] = e   -- damit ein spaeterer Wechsel auf 'blend' passt
end

-- Vergleicht zwei unit_genes-Strukturen Byte fuer Byte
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

local function dist(a, b)
    if a.pos.z ~= b.pos.z then return math.huge end
    return math.max(math.abs(a.pos.x - b.pos.x), math.abs(a.pos.y - b.pos.y))
end

-- Sucht den Vater zu einer frisch schwangeren Mutter
local function find_father(mother)
    local gene_matches, nearby = {}, {}
    for _, u in ipairs(df.global.world.units.active) do
        if u ~= mother and u.race == mother.race and dfhack.units.isMale(u)
            and not dfhack.units.isDead(u) then
            if genes_equal(mother.pregnancy_genes, u.appearance.genes) then
                table.insert(gene_matches, u)
            elseif dist(u, mother) <= ADJ_RANGE then
                table.insert(nearby, u)
            end
        end
    end
    local function closest(list)
        table.sort(list, function(a, b) return dist(a, mother) < dist(b, mother) end)
        return list[1]
    end
    if #gene_matches > 0 then return closest(gene_matches), 'gene' end
    if #nearby > 0 then return closest(nearby), 'nachbar' end
    return nil, 'unbekannt'
end

-------------------------------------------------------------------------
-- Zuchtbuch: ein Elternteil gilt als Traeger einer verdeckten Farbe, sobald
-- ein Junges genau diese Farbe zeigt, der Elternteil selbst aber nicht.

local function caste_of(u)
    return df.creature_raw.find(u.race).caste[u.caste]
end

local function zuchtbuch_update(kind, eltern)
    local kc = caste_of(kind)
    for _, p in ipairs(eltern) do
        local pc = caste_of(p)
        local g = p.appearance.genes.colors
        for i, kcm in ipairs(kc.color_modifiers) do
            local pcm = pc.color_modifiers[i]
            if pcm and pcm.part == kcm.part
                and pcm.genetic_model == df.genetic_model_type.DOMINANT_LESS
                and pcm.genetic_index + 1 < #g then
                local a, b = g[pcm.genetic_index], g[pcm.genetic_index + 1]
                local shown = p.appearance.colors[i]
                local hidden = (a == shown) and b or a
                local kind_pat = kcm.pattern_index[kind.appearance.colors[i]]
                local hidden_pat = pcm.pattern_index[hidden]
                if a ~= b and hidden ~= shown and kind_pat and kind_pat == hidden_pat then
                    local k = key(p.id)
                    state.traeger = state.traeger or {}
                    state.traeger[k] = state.traeger[k] or {}
                    state.traeger[k][tostring(i)] = hidden_pat
                end
            end
        end
    end
end

-------------------------------------------------------------------------
-- Historische Figuren: damit das Spiel selbst Eltern/Kinder im Reiter
-- "Relations" anzeigt (Aufbau wie bei DF-eigenen Tier-Figuren).

-- Vorlage fuer den Aufenthaltsort: ein Buerger der Festung mit histfig
local function wohnort_vorlage()
    for _, u in ipairs(dfhack.units.getCitizens(true)) do
        local hf = df.historical_figure.find(u.hist_figure_id)
        if hf and hf.info and hf.info.whereabouts then return hf.info.whereabouts end
    end
end

-- Speicher-Chunk fuer den Nemesis-Eintrag (wie DFHack modtools/create-unit)
local function chunk_zuteilen(nem)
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

-- legt historische Figur + Nemesis-Eintrag fuer ein Tier an
local function erzeuge_histfig(u)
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
    local vorlage = wohnort_vorlage()
    if vorlage then hf.info.whereabouts:assign(vorlage) end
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
    nem.flags:resize(32)

    -- erst jetzt, wenn alles aufgebaut ist, IDs vergeben und einhaengen
    hf.id = df.global.hist_figure_next_id
    df.global.hist_figure_next_id = hf.id + 1
    hf.family_head_id = hf.id
    nem.id = df.global.nemesis_next_id
    df.global.nemesis_next_id = nem.id + 1
    nem.pool_id = nem.id
    chunk_zuteilen(nem)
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
    local ok, hf = pcall(erzeuge_histfig, u)
    if not ok then
        dfhack.printerr('bloodlines: could not create historical figure: ' .. tostring(hf))
        return nil
    end
    return hf
end

local function add_hf_link(hf, cls, target_id)
    for _, l in ipairs(hf.histfig_links) do
        if cls:is_instance(l) and l.target_hf == target_id then return end
    end
    local l = cls:new()
    l.target_hf = target_id
    l.link_strength = 100
    hf.histfig_links:insert('#', l)
end

local function link_family(kind, mutter, vater)
    if not HISTFIG then return end
    local hk = ensure_histfig(kind)
    if not hk then return end
    for _, pv in ipairs({{mutter, df.histfig_hf_link_motherst}, {vater, df.histfig_hf_link_fatherst}}) do
        local p, cls = pv[1], pv[2]
        if p then
            local hp = ensure_histfig(p)
            if hp then
                add_hf_link(hk, cls, hp.id)
                add_hf_link(hp, df.histfig_hf_link_childst, hk.id)
            end
        end
    end
end

-- nur Tiere der eigenen Festung (Mutter gehoert zur Festung)
local function ist_festungszucht(mutter)
    return mutter and dfhack.units.isFortControlled(mutter)
end

-- nachtraeglich fuer bereits erfassten Nachwuchs (einmal pro Festung)
local function histfig_nachholen()
    if not HISTFIG or state.hf_nachgeholt then return end
    for cid, c in pairs(state.children) do
        local k = df.unit.find(tonumber(cid))
        local m = df.unit.find(c.mother)
        if k and ist_festungszucht(m) and not dfhack.units.isDead(k) then
            link_family(k, m, c.father ~= -1 and df.unit.find(c.father) or nil)
        end
    end
    state.hf_nachgeholt = true
end

local function on_new_pregnancy(mother)
    local father, method = find_father(mother)
    get_erb(mother)
    if father then get_erb(father) end  -- Erbwert sichern, falls der Vater spaeter stirbt/geht
    state.pregnancies[key(mother.id)] = {
        father = father and father.id or -1,
        method = method,
        tick = now(),
    }
    if method ~= 'gene' then
        dfhack.printerr(('bloodlines: father of %s determined only by %s: %s'):format(
            uname(mother), meth(method), father and uname(father) or 'none found'))
    end
end

-------------------------------------------------------------------------
-- Generation und Wurf-Buchstabe fuer Spitznamen ("G3 B4")

local function namen_an()
    if state.namen == nil then return SPITZNAMEN end
    return state.namen
end

-- 1 -> A, 26 -> Z, 27 -> AA, ...
local function wurf_buchstabe(n)
    local t = ''
    while n > 0 do
        local r = (n - 1) % 26
        t = string.char(65 + r) .. t
        n = (n - 1 - r) // 26
    end
    return t
end

local function neuer_wurf(race)
    state.wuerfe = state.wuerfe or {}
    local k = key(race)
    state.wuerfe[k] = (state.wuerfe[k] or 0) + 1
    return wurf_buchstabe(state.wuerfe[k])
end

-- Gruender = 0, Jungtiere = hoehere Elterngeneration + 1
local function generation_von(id, tiefe)
    tiefe = tiefe or 0
    if not id or id == -1 or tiefe > 60 then return 0 end
    local c = state.children[key(id)]
    if not c then return 0 end
    if not c.gen then
        c.gen = 1 + math.max(generation_von(c.mother, tiefe + 1), generation_von(c.father, tiefe + 1))
    end
    return c.gen
end

-- Nachtraeglich: Wuerfe fuer bereits erfassten Nachwuchs ohne Wurf-Eintrag
-- bestimmen (gleiche Mutter, Geburt nah beieinander) und Spitznamen vergeben.
-- Wuerfe bekommen in Geburtsreihenfolge die naechsten freien Buchstaben.
local JAHR_TICKS = 403200
local WURF_ABSTAND = 3600   -- Ticks (3 Tage): Geschwister eines Wurfs/Geleges
local function namen_nachholen()
    local kand = {}
    for cid, c in pairs(state.children) do
        local u = df.unit.find(tonumber(cid))
        if u and not c.wurf and dfhack.units.isFortControlled(u) then
            table.insert(kand, {u = u, c = c, mutter = c.mother or -1,
                t = u.birth_year * JAHR_TICKS + u.birth_time})
        end
    end
    table.sort(kand, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return a.u.id < b.u.id
    end)
    local offen = {}   -- [Mutter] = {b, n, t} des zuletzt begonnenen Wurfs
    local benannt, wuerfe = 0, 0
    for _, k in ipairs(kand) do
        local u, c = k.u, k.c
        local w = k.mutter ~= -1 and offen[k.mutter]
        if not w or w.race ~= u.race or k.t - w.t > WURF_ABSTAND then
            w = {b = neuer_wurf(u.race), n = 0, t = k.t, race = u.race}
            if k.mutter ~= -1 then offen[k.mutter] = w end
            wuerfe = wuerfe + 1
        end
        w.n = w.n + 1
        c.gen = c.gen or generation_von(tonumber(u.id))
        c.wurf, c.nr = w.b, w.n
        if not dfhack.units.isDead(u) and (u.name.nickname or '') == '' then
            dfhack.units.setNickname(u, ('G%d %s%d'):format(c.gen, w.b, w.n))
            benannt = benannt + 1
        end
    end
    return benannt, wuerfe
end

-------------------------------------------------------------------------
-- Inzuchtgrad nach Wright aus dem erfassten Stammbaum. Unbekannte Eltern
-- (Gruender, Zukaeufe) gelten als nicht verwandt. Hoehere Einheiten-ID = juenger.

local function eltern_von(id)
    local c = state.children[key(id)]
    if c then return c.mother or -1, c.father or -1 end
    return -1, -1
end

local verwandt_cache
local function verwandtschaft(a, b, tiefe)
    if not a or not b or a == -1 or b == -1 or tiefe > 16 then return 0 end
    local k = a < b and (a .. ':' .. b) or (b .. ':' .. a)
    if verwandt_cache[k] then return verwandt_cache[k] end
    local r
    if a == b then
        local m, f = eltern_von(a)
        r = 0.5 * (1 + verwandtschaft(m, f, tiefe + 1))
    else
        local x, y = a, b
        if x < y then x, y = y, x end     -- x ist das juengere Tier
        local m, f = eltern_von(x)
        r = 0.5 * (verwandtschaft(m, y, tiefe + 1) + verwandtschaft(f, y, tiefe + 1))
    end
    verwandt_cache[k] = r
    return r
end

local function inzuchtgrad(mutter, vater)
    verwandt_cache = {}
    return verwandtschaft(mutter, vater, 0)
end

-- gemeinsame Verarbeitung fuer jedes neue Jungtier (Geburt oder Schlupf)
local function verarbeite_nachwuchs(u, mother_id, father_id, method, wurf)
    local m_u = mother_id ~= -1 and df.unit.find(mother_id) or nil
    local f_u = father_id ~= -1 and df.unit.find(father_id) or nil
    state.children[key(u.id)] = {mother = mother_id, father = father_id, method = method,
        mname = m_u and dfhack.units.getReadableName(m_u) or nil,
        fname = f_u and dfhack.units.getReadableName(f_u) or nil}
    local eltern = {}
    if m_u then table.insert(eltern, m_u) end
    if f_u then table.insert(eltern, f_u) end
    pcall(zuchtbuch_update, u, eltern)
    if ist_festungszucht(m_u) or dfhack.units.isFortControlled(u) then
        local ok, err = pcall(link_family, u, m_u, f_u)
        if not ok then dfhack.printerr('bloodlines: histfig link failed: ' .. tostring(err)) end
    end
    if mother_id ~= -1 and u.relationship_ids.Mother == -1 then
        u.relationship_ids.Mother = mother_id
    end
    if father_id ~= -1 and u.relationship_ids.Father == -1 then
        u.relationship_ids.Father = father_id
    end
    if modus() == 'mendel' then
        local gm = get_gen(m_u, mother_id, (m_u or u).race, (m_u or u).caste)
        local gv = get_gen(f_u, father_id, (f_u or u).race, (f_u or u).caste)
        vererbe_mendel(u, gm, gv)
    else
        local em = (m_u and get_erb(m_u)) or state.erb[key(mother_id)] or median_erb(u.race, u.caste)
        local ev = (f_u and get_erb(f_u)) or state.erb[key(father_id)] or median_erb(u.race, u.caste)
        vererbe(u, em, ev)
    end
    -- Generation, Wurf und Spitzname
    local ck = state.children[key(u.id)]
    ck.gen = 1 + math.max(generation_von(mother_id), generation_von(father_id))
    if wurf then
        ck.wurf, ck.nr = wurf.b, wurf.n
        if namen_an() and (u.name.nickname or '') == '' then
            dfhack.units.setNickname(u, ('G%d %s%d'):format(ck.gen, wurf.b, wurf.n))
        end
    end
    -- Inzucht
    local coi = inzuchtgrad(mother_id, father_id)
    state.children[key(u.id)].coi_e4 = math.floor(coi * 10000 + 0.5)
    local im = inzucht_modus()
    local kraenklich = false
    if INZUCHT_FAKTOR[im] and coi > 0 then
        local fak = 1 - coi * INZUCHT_FAKTOR[im]
        for _, a in ipairs(FITNESS) do
            local obj = u.body.physical_attrs[a]
            obj.value = math.floor(obj.value * fak + 0.5)
            obj.max_value = math.floor(obj.max_value * fak + 0.5)
        end
        kraenklich = coi >= 0.125
    end
    -- Auffaelligkeiten fuer die Geburtsmeldung. Gemeldet wird nur, was nicht schon
    -- bei beiden Eltern ausgepraegt war: gefestigte Linien bleiben still.
    local besonders = {}
    if modus() == 'mendel' then
        local g = state.gen[key(u.id)]
        local gm, gv = state.gen[key(mother_id)], state.gen[key(father_id)]
        local function bei_beiden(art, a, fn)
            local x, y = gm and gm[art] and gm[art][a], gv and gv[art] and gv[art][a]
            return x and y and fn(x) > 0 and fn(y) > 0
        end
        local function pruefe(art, liste, attrs)
            for _, a in ipairs(liste) do
                local gs = g and g[art] and g[art][a]
                if gs then
                    if defekte_an() and defekte(gs) > 0 and not bei_beiden(art, a, defekte) then
                        kraenklich = true
                    end
                    if supergene_an() and super(gs) > 0 and not bei_beiden(art, a, super) then
                        local r = att_range(u.race, u.caste, art, a)
                        table.insert(besonders, {a = a, ueber = attrs[a].value > r[6],
                            gewicht = (attrs[a].value - r[3]) / math.max(1, r[6] - r[3])})
                    end
                end
            end
        end
        pruefe('p', PHYS, u.body.physical_attrs)
        local soul = soul_of(u)
        if soul then pruefe('m', MENT, soul.mental_attrs) end
    end
    if dfhack.units.isFortControlled(u) and (#besonders > 0 or kraenklich) then
        local name = dfhack.units.getReadableName(u)
        local text
        if #besonders > 0 then
            -- wichtigste zuerst: ueber dem Art-Limit, dann nach Hoehe des Werts
            table.sort(besonders, function(x, y)
                if x.ueber ~= y.ueber then return x.ueber end
                return x.gewicht > y.gewicht
            end)
            local woerter = {}
            for i = 1, math.min(2, #besonders) do
                table.insert(woerter, ADJEKTIV[besonders[i].a] or besonders[i].a:lower())
            end
            local merkmale = table.concat(woerter, ' and ')
            if #besonders > 2 then merkmale = woerter[1] .. ', ' .. woerter[2] .. ' and more' end
            text = ('%s %s%s %s was born!'):format(
                besonders[1].ueber and 'An exceptionally' or 'A remarkably', merkmale,
                kraenklich and ' but sickly' or '', name)
        else
            text = ('A sickly %s was born.'):format(name)
        end
        -- gesammelt und am Ende des Durchlaufs gebuendelt gemeldet (Wurf/Gelege)
        zucht_meldungen = zucht_meldungen or {}
        table.insert(zucht_meldungen, text)
    end
end

-- gleiche Meldungen eines Durchlaufs zusammenfassen: "... was born! (x3)"
local function meldungen_ausgeben()
    if not zucht_meldungen or #zucht_meldungen == 0 then return end
    local anzahl, reihenfolge = {}, {}
    for _, t in ipairs(zucht_meldungen) do
        if not anzahl[t] then table.insert(reihenfolge, t) end
        anzahl[t] = (anzahl[t] or 0) + 1
    end
    for _, t in ipairs(reihenfolge) do
        dfhack.gui.showAnnouncement(anzahl[t] > 1 and ('%s (x%d)'):format(t, anzahl[t]) or t,
            COLOR_YELLOW)
    end
    zucht_meldungen = {}
end

local function on_birth(mother_id, preg)
    local wurf
    for _, u in ipairs(df.global.world.units.active) do
        if u.relationship_ids.Mother == mother_id and not state.children[key(u.id)]
            and dfhack.units.getAge(u, true) < 0.1 then
            local w
            if dfhack.units.isFortControlled(u) then
                wurf = wurf or {b = neuer_wurf(u.race), n = 0}
                wurf.n = wurf.n + 1
                w = {b = wurf.b, n = wurf.n}
            end
            verarbeite_nachwuchs(u, mother_id, preg.father, preg.method, w)
        end
    end
end

-------------------------------------------------------------------------
-- Eierleger: Eltern stehen im Ei (Erbgut von Mutter und Vater). Beim Schlupf
-- verschwindet das Ei; Kueken werden dem Ei an derselben Stelle zugeordnet.

local EGG_RANGE = 2        -- Kueken muss so nah am Ei schlupfen (Felder)
local EGG_GNADENFRIST = 3000  -- Ticks, die ein verschwundenes Ei noch zugeordnet werden kann

-- Art legt Eier? (das Flag steht nur bei der weiblichen Kaste)
local eierleger_cache = {}
local function legt_eier(u)
    local r = eierleger_cache[u.race]
    if r == nil then
        r = false
        for _, c in ipairs(df.creature_raw.find(u.race).caste) do
            if c.flags.LAYS_EGGS then r = true break end
        end
        eierleger_cache[u.race] = r
    end
    return r
end

-- Einheit derselben Art mit exakt diesem Erbgut finden
local function finde_nach_genen(race, genes, maennlich)
    if not genes then return nil end
    for _, u in ipairs(df.global.world.units.active) do
        if u.race == race and not dfhack.units.isDead(u)
            and (maennlich and dfhack.units.isMale(u) or (not maennlich and dfhack.units.isFemale(u)))
            and genes_equal(genes, u.appearance.genes) then
            return u
        end
    end
end

local function egg_pos(e)
    local x, y, z = dfhack.items.getPosition(e)
    return x, y, z
end

local function eier_scannen()
    local changed = false
    local gesehen = {}
    local eier = df.global.world.items.other[df.items_other_id.EGG]
    for _, e in ipairs(eier) do
        if e.egg_flags.fertile then
            local k = key(e.id)
            gesehen[k] = true
            local rec = state.eggs[k]
            local x, y, z = egg_pos(e)
            if not rec then
                local m = finde_nach_genen(e.race, e.mothers_genes, false)
                local v = finde_nach_genen(e.race, e.fathers_genes, true)
                if not m and e.mother_hf ~= -1 then
                    local hf = df.historical_figure.find(e.mother_hf)
                    m = hf and df.unit.find(hf.unit_id) or nil
                end
                if not v and e.father_hf ~= -1 then
                    local hf = df.historical_figure.find(e.father_hf)
                    v = hf and df.unit.find(hf.unit_id) or nil
                end
                if not m or passt_filter(m) then
                    if m then get_erb(m) end
                    if v then get_erb(v) end
                    state.eggs[k] = {mother = m and m.id or -1, father = v and v.id or -1,
                        method = (m or v) and 'gene' or 'unbekannt', race = e.race,
                        x = x, y = y, z = z, n = e.stack_size}
                    changed = true
                end
            elseif x then
                if rec.x ~= x or rec.y ~= y or rec.z ~= z then
                    rec.x, rec.y, rec.z = x, y, z
                    changed = true
                end
                if e.stack_size < rec.n then
                    rec.offen = (rec.offen or 0) + (rec.n - e.stack_size)  -- teilweise geschluepft/entnommen
                    rec.offen_tick = now()
                    rec.n = e.stack_size
                    changed = true
                end
            end
        end
    end
    -- verschwundene Eier: kurz aufheben, damit Kueken noch zugeordnet werden koennen
    for k, rec in pairs(state.eggs) do
        if not gesehen[k] and not rec.gone then
            rec.gone = now()
            rec.offen = (rec.offen or 0) + rec.n
            rec.n = 0
            changed = true
        end
        local seit = rec.gone or rec.offen_tick
        if seit and now() - seit > EGG_GNADENFRIST then
            if rec.gone then state.eggs[k] = nil else rec.offen, rec.offen_tick = nil, nil end
            changed = true
        end
    end
    return changed
end

local function kueken_scannen()
    local changed = false
    for _, u in ipairs(df.global.world.units.active) do
        if not state.children[key(u.id)] and dfhack.units.getAge(u, true) < 0.05
            and legt_eier(u) and passt_filter(u) and not dfhack.units.isDead(u) then
            -- naechstes Ei derselben Art, aus dem gerade etwas geschluepft ist
            local bester, best_d
            for k, rec in pairs(state.eggs) do
                if rec.race == u.race and (rec.offen or 0) > 0 and rec.z == u.pos.z then
                    local d = math.max(math.abs(rec.x - u.pos.x), math.abs(rec.y - u.pos.y))
                    if d <= EGG_RANGE and (not best_d or d < best_d) then bester, best_d = k, d end
                end
            end
            if bester then
                local rec = state.eggs[bester]
                rec.offen = rec.offen - 1
                local w
                if dfhack.units.isFortControlled(u) then
                    rec.wurf_b = rec.wurf_b or neuer_wurf(u.race)   -- ein Gelege = ein Wurf
                    rec.wurf_n = (rec.wurf_n or 0) + 1
                    w = {b = rec.wurf_b, n = rec.wurf_n}
                end
                verarbeite_nachwuchs(u, rec.mother, rec.father, rec.method, w)
                if rec.gone and rec.offen <= 0 then state.eggs[bester] = nil end
                changed = true
            end
        end
    end
    return changed
end

local function scan()
    local changed = false
    -- Bereiche, die nach einem Skript-Update im laufenden Spiel fehlen, anlegen
    for k, v in pairs(default_state()) do
        if state[k] == nil then state[k] = v end
    end
    if HISTFIG and not state.hf_nachgeholt then
        local ok, err = pcall(histfig_nachholen)
        if not ok then dfhack.printerr('bloodlines: histfig backfill failed: ' .. tostring(err)) end
        state.hf_nachgeholt = true
        changed = true
    end
    local seen = {}
    for _, u in ipairs(df.global.world.units.active) do
        if u.pregnancy_timer > 0 and u.pregnancy_genes and passt_filter(u)
            and not dfhack.units.isDead(u) then
            seen[key(u.id)] = true
            if not state.pregnancies[key(u.id)] then
                on_new_pregnancy(u)
                changed = true
            end
        end
    end
    -- Schwangerschaften, die nicht mehr laufen: Geburt (oder Mutter tot/weg)
    for mid, preg in pairs(state.pregnancies) do
        if not seen[mid] then
            on_birth(tonumber(mid), preg)
            state.pregnancies[mid] = nil
            changed = true
        end
    end
    local ok, ei_changed = pcall(eier_scannen)
    if not ok then dfhack.printerr('bloodlines: egg scan failed: ' .. tostring(ei_changed))
    elseif ei_changed then changed = true end
    local ok2, k_changed = pcall(kueken_scannen)
    if not ok2 then dfhack.printerr('bloodlines: hatchling scan failed: ' .. tostring(k_changed))
    elseif k_changed then changed = true end
    pcall(meldungen_ausgeben)
    if changed then persist() end
end

loop_gen = loop_gen or 0

local function loop(gen)
    if gen ~= loop_gen then return end  -- veraltete Schleife beenden
    if not state.enabled or not dfhack.isMapLoaded() then return end
    local ok, err = pcall(scan)
    if not ok then
        dfhack.printerr('bloodlines: error while scanning, pausing: ' .. tostring(err))
        state.enabled = false
        return
    end
    dfhack.timeout(POLL_TICKS, 'ticks', function() loop(gen) end)
end

local function start_loop()
    loop_gen = loop_gen + 1
    loop(loop_gen)
end

local TASTE = 'Ctrl-Shift-Z@dwarfmode/ViewSheets/UNIT'
local TASTE_EINST = 'Ctrl-Shift-B@dwarfmode'

local function einst_taste(an)
    dfhack.run_command_silent('keybinding', 'clear', TASTE_EINST)
    if an then
        dfhack.run_command_silent('keybinding', 'add', TASTE_EINST, 'bloodlines settings')
    end
end

-- Tastenkuerzel fuer das Zucht-Fenster an- oder abmelden
local function details_taste(an)
    dfhack.run_command_silent('keybinding', 'clear', TASTE)
    if an then
        dfhack.run_command_silent('keybinding', 'add', TASTE, 'bloodlines window')
    end
end

-- gespeicherten Stand der aktuellen Festung laden
local function load_state()
    state = default_state()
    local gespeichert = lade_gespeichert()
    if gespeichert then
        utils.assign(state, gespeichert)
        -- alte Kommazahl-Inzuchtgrade ins neue Format
        for _, c in pairs(state.children or {}) do
            if c.coi and not c.coi_e4 then
                c.coi_e4 = math.floor((tonumber(c.coi) or 0) * 10000 + 0.5)
                c.coi = nil
            end
        end
    else
        state.enabled = true   -- neue Festung: der Mod laeuft von selbst
    end
    -- Bereiche, die in aelteren Spielstaenden noch fehlen, neu anlegen
    for k, v in pairs(default_state()) do
        if state[k] == nil then state[k] = v end
    end
    loaded_site = df.global.plotinfo.site_id
    zucht_version = (zucht_version or 0) + 1
    details_taste(details_modus() ~= 'off')
    einst_taste(true)
end

dfhack.onStateChange[GLOBAL_KEY] = function(sc)
    if sc == SC_MAP_UNLOADED then
        state.enabled = false
        loaded_site = nil
        details_taste(false)
        einst_taste(false)
        return
    end
    if sc ~= SC_MAP_LOADED or df.global.gamemode ~= df.game_mode.DWARF then return end
    load_state()
    start_loop()
    if state.enabled and not state.hinweis then   -- einmal pro Festung: wo die Einstellungen sind
        state.hinweis = true
        persist()
        dfhack.gui.showAnnouncement('Bloodlines (animal breeding) is active. Ctrl+Shift+B: settings. Ctrl+Shift+Z on an animal: breeding details.',
            COLOR_LIGHTGREEN)
    end
end

---------------------------------------------------------------------------
-- Befehle

local function show_info()
    local u = dfhack.gui.getSelectedUnit(true)
    if not u then qerror('Please select an animal first.') end
    print(uname(u))
    local c = state.children[key(u.id)]
    if c then
        print(('  Mother: %s'):format(uname(df.unit.find(c.mother)) or c.mother))
        print(('  Father: %s  [%s]'):format(
            c.father ~= -1 and uname(df.unit.find(c.father)) or 'unknown', meth(c.method)))
    else
        print('  No parentage recorded (born before tracking or brought in).')
    end
    local p = state.pregnancies[key(u.id)]
    if p then
        print(('  Pregnant by: %s  [%s]'):format(
            p.father ~= -1 and uname(df.unit.find(p.father)) or 'unknown', meth(p.method)))
    end
    local e = state.erb[key(u.id)]
    local g = state.gen[key(u.id)]
    print(('  Inheritance mode: %s'):format(modus()))
    print(e and '  Attribute              Genetic  current  genes   (species: min/median/max)'
            or '  No genetic values recorded yet. Current values:')
    local function zeile(kind, a, obj)
        local r = att_range(u.race, u.caste, kind, a)
        local ew = e and e[kind][a]
        local gs = g and g[kind] and g[kind][a]
        local gtxt = '-'
        if gs then
            local n = 0
            for i = 1, #gs do if gs:sub(i, i) == '1' then n = n + 1 end end
            gtxt = ('%d/%d'):format(n, #gs)
        end
        print(('  %-22s %7s  %7d  %6s  (%d/%d/%d)'):format(NAMEN[a] or a,
            ew and tostring(ew) or '-', obj.value, gtxt, r[0], r[3], r[6]))
    end
    for _, a in ipairs(PHYS) do zeile('p', a, u.body.physical_attrs[a]) end
    local soul = soul_of(u)
    if soul then
        for _, a in ipairs(MENT) do zeile('m', a, soul.mental_attrs[a]) end
    end
end

local function show_list()
    local n = 0
    for mid, p in pairs(state.pregnancies) do
        n = n + 1
        print(('%s  <-  %s  [%s]'):format(uname(df.unit.find(tonumber(mid))),
            p.father ~= -1 and uname(df.unit.find(p.father)) or 'unknown', meth(p.method)))
    end
    if n == 0 then print('No tracked pregnancies.') end
end

-------------------------------------------------------------------------
-- Overlay: Abstammung im Tierfenster (Reiter "Relations")

local view_sheets = df.global.game.main_interface.view_sheets

local function farbname(pattern_id)
    local pat = df.descriptor_pattern.find(pattern_id)
    if not pat then return '?' end
    -- Augen-Muster bestehen aus Lederhaut/Pupille/Iris: nur die Iris zaehlt
    if pat.id:find('^IRIS_EYE') and #pat.colors > 0 then
        local c = df.descriptor_color.find(pat.colors[#pat.colors - 1])
        if c then return c.name end
    end
    local names = {}
    for _, cid in ipairs(pat.colors) do
        local c = df.descriptor_color.find(cid)
        if c then table.insert(names, c.name) end
    end
    return #names > 0 and table.concat(names, '/') or pat.id
end

local function find_overview_tab()
    local sw, sh = dfhack.screen.getWindowSize()
    for y = 4, math.min(sh - 2, 25) do
        local line = {}
        for x = sw - 100, sw - 1 do
            local tile = dfhack.screen.readTile(x, y)
            line[#line+1] = tile and tile.ch > 0 and tile.ch < 128 and string.char(tile.ch) or ' '
        end
        local s = table.concat(line):find('Overview')
        if s then
            letzte_tab_y = y   -- fuer die Fensterposition merken
            return y, sw - 101 + s
        end
    end
end

local function eltern_text(label, pid, fallback)
    if not pid or pid == -1 then
        return {{text = label}, {text = 'unknown', pen = COLOR_DARKGREY}}
    end
    local u = df.unit.find(pid)
    local name = u and dfhack.units.getReadableName(u) or fallback or 'unknown'
    local zusatz = ''
    if not u then zusatz = ' (gone)'
    elseif dfhack.units.isDead(u) then zusatz = ' (dead)' end
    return {{text = label}, {text = name, pen = u and COLOR_LIGHTCYAN or COLOR_GREY},
            {text = zusatz, pen = COLOR_GREY}}
end

-- zeigt das Spiel selbst Verwandte an? (Tier ist historische Figur mit Links)
local function spiel_zeigt_verwandte(u)
    local hf = u and df.historical_figure.find(u.hist_figure_id)
    return hf and #hf.histfig_links > 0
end

local function nachwuchs_zahl(id)
    local n = 0
    for _, k in pairs(state.children) do
        if k.mother == id or k.father == id then n = n + 1 end
    end
    return n
end

local function verdeckt_zeilen(u)
    local zeilen = {}
    local t = u and (state.traeger or {})[key(u.id)]
    if not t then return zeilen end
    local kc = caste_of(u)
    for idx, pat in pairs(t) do
        local cm = kc.color_modifiers[tonumber(idx)]
        table.insert(zeilen, {part = cm and cm.part or '?', farbe = farbname(pat)})
    end
    table.sort(zeilen, function(a, b) return a.part < b.part end)
    return zeilen
end

local function overlay_aus_config(self)
    local config = overlay.get_state().config[self.name]
    return config and config.pos and
        (config.pos.x ~= self.default_pos.x or config.pos.y ~= self.default_pos.y)
end

-------------------------------------------------------------------------
-- Reiter "Relations": nur fuer Tiere, bei denen das Spiel nichts anzeigt

AbstammungOverlay = defclass(AbstammungOverlay, overlay.OverlayWidget)
AbstammungOverlay.ATTRS{
    desc = 'Breeding mod: shows recorded parents on the Relations tab of animals the game shows no relations for.',
    default_pos = {x = -60, y = 20},
    default_enabled = true,
    version = 2,
    viewscreens = {'dwarfmode/ViewSheets/UNIT/Relations'},
    frame = {w = 56, h = 5},
    overlay_onupdate_max_freq_seconds = 0,
}

function AbstammungOverlay:init()
    self:addviews{
        widgets.Label{view_id = 'kopf', frame = {t = 0, l = 0}, text = {{text = '-- Breeding --', pen = COLOR_YELLOW}}},
        widgets.Label{view_id = 'mutter', frame = {t = 1, l = 0}, text = '',
            on_click = function() self:oeffne('mother') end},
        widgets.Label{view_id = 'vater', frame = {t = 2, l = 0}, text = '',
            on_click = function() self:oeffne('father') end},
        widgets.Label{view_id = 'rest', frame = {t = 3, l = 0}, text = ''},
    }
end

function AbstammungOverlay:oeffne(welcher)
    local c = state.children[key(view_sheets.active_id)]
    local pid = c and c[welcher]
    if pid and pid ~= -1 and df.unit.find(pid) then
        view_sheets.active_id = pid
    end
end

function AbstammungOverlay:aktualisiere(id)
    local u = df.unit.find(id)
    local zeigen = u and passt_filter(u) and not spiel_zeigt_verwandte(u)
    for _, v in pairs(self.subviews) do v.visible = zeigen and true or false end
    if not zeigen then return end
    local c = state.children[key(id)] or {}
    self.subviews.mutter:setText(eltern_text('Mother: ', c.mother, c.mname))
    self.subviews.vater:setText(eltern_text('Father: ', c.father, c.fname))
    self.subviews.rest:setText({{text = 'Offspring: '}, {text = tostring(nachwuchs_zahl(id)), pen = COLOR_WHITE}})
end

function AbstammungOverlay:onRenderBody(dc)
    local id = view_sheets.active_id
    local k = tostring(id) .. ':' .. tostring(zucht_version)
    if k ~= self.last_key then
        self.last_key = k
        local ok = pcall(self.aktualisiere, self, id)
        if not ok then for _, v in pairs(self.subviews) do v.visible = false end end
    end
    AbstammungOverlay.super.onRenderBody(self, dc)
end

-- direkt unter "No relationships"
function AbstammungOverlay:overlay_onupdate()
    if overlay_aus_config(self) then return end
    local sw, sh = dfhack.screen.getWindowSize()
    local scan_key = sw * 100000 + sh
    if scan_key == self.scan_key and self.anchored then return end
    self.scan_key = scan_key
    local y, x = find_overview_tab()
    if not y then self.anchored = false return end
    self.frame.t, self.frame.r, self.frame.l, self.frame.b = y + 5, nil, x - 1, nil
    self.anchored = true
    self:updateLayout(gui.ViewRect{rect = gui.get_interface_rect()})
end

-------------------------------------------------------------------------
-- Reiter "Overview": Nachwuchs und Zuchtbuch im (bei Tieren leeren) dritten Feld

ZuchtbuchOverlay = defclass(ZuchtbuchOverlay, overlay.OverlayWidget)
ZuchtbuchOverlay.ATTRS{
    desc = 'Breeding mod: shows proven hidden colors on the Overview tab of animals.',
    default_pos = {x = -60, y = 30},
    default_enabled = true,
    version = 2,
    viewscreens = {'dwarfmode/ViewSheets/UNIT/Overview'},
    frame = {w = 58, h = 6},
    overlay_onupdate_max_freq_seconds = 0,
}

function ZuchtbuchOverlay:init()
    self:addviews{
        widgets.Label{view_id = 'links', frame = {t = 0, l = 0, w = 26, h = 6}, auto_height = false, text = ''},
        widgets.Label{view_id = 'rechts', frame = {t = 0, l = 31, w = 26, h = 6}, auto_height = false, text = ''},
    }
end

local function farb_zeile(z)
    return {{text = ' ' .. z.part .. ': '}, {text = z.farbe, pen = COLOR_LIGHTGREEN}}
end

function ZuchtbuchOverlay:aktualisiere(id)
    local u = df.unit.find(id)
    local zeilen = (u and passt_filter(u)) and verdeckt_zeilen(u) or {}
    local zeigen = #zeilen > 0
    for _, v in pairs(self.subviews) do v.visible = zeigen end
    if not zeigen then return end
    -- links: Ueberschrift + 5 Farben, rechts: bis zu 6 weitere
    local links = {{text = 'Carries hidden:', pen = COLOR_YELLOW}}
    local rechts = {}
    for i, z in ipairs(zeilen) do
        if i <= 5 then
            table.insert(links, NEWLINE)
            for _, tok in ipairs(farb_zeile(z)) do table.insert(links, tok) end
        elseif i <= 10 or #zeilen == 11 then
            if #rechts > 0 then table.insert(rechts, NEWLINE) end
            for _, tok in ipairs(farb_zeile(z)) do table.insert(rechts, tok) end
        else
            table.insert(rechts, NEWLINE)
            table.insert(rechts, {text = ('  +%d more'):format(#zeilen - 10), pen = COLOR_GREY})
            break
        end
    end
    self.subviews.links:setText(links)
    self.subviews.rechts:setText(rechts)
end

function ZuchtbuchOverlay:onRenderBody(dc)
    local id = view_sheets.active_id
    local k = tostring(id) .. ':' .. tostring(zucht_version)
    if k ~= self.last_key then
        self.last_key = k
        local ok = pcall(self.aktualisiere, self, id)
        if not ok then for _, v in pairs(self.subviews) do v.visible = false end end
    end
    ZuchtbuchOverlay.super.onRenderBody(self, dc)
end

-- drittes Feld der Uebersicht: 15 Zeilen unter dem Reiter "Overview"
function ZuchtbuchOverlay:overlay_onupdate()
    if overlay_aus_config(self) then return end
    local sw, sh = dfhack.screen.getWindowSize()
    local scan_key = sw * 100000 + sh
    if scan_key == self.scan_key and self.anchored then return end
    self.scan_key = scan_key
    local y, x = find_overview_tab()
    if not y then self.anchored = false return end
    self.frame.t, self.frame.r, self.frame.l, self.frame.b = y + 16, nil, x - 2, nil
    self.anchored = true
    self:updateLayout(gui.ViewRect{rect = gui.get_interface_rect()})
end

-------------------------------------------------------------------------
-- Zucht-Fenster: genaue Werte, Gene und Elternvergleich (nur mit "zucht details on")

local STUFEN = {
    [-4] = 'terrible', [-3] = 'very low', [-2] = 'low', [-1] = 'below avg', [0] = 'average',
    [1] = 'above avg', [2] = 'high', [3] = 'very high', [4] = 'superb',
}

-- Beschreibungsstufe wie im Spiel: 250 Punkte breit, um den Median der Art
local function stufe(wert, median)
    local d = wert - median
    if math.abs(d) < 250 then return 0 end
    local t = math.min(4, math.floor(math.abs(d) / 250))
    return d > 0 and t or -t
end

-- Gene fuer die Anzeige, ohne etwas zu speichern
local function anzeige_gen(u, art, a)
    local g = state.gen[key(u.id)]
    if not gen_gueltig(g) and modus() == 'mendel' and not dfhack.units.isDead(u) then
        -- Gruender (gekauft, gezaehmt, schon vor der Mod da): Gene aus den
        -- jetzigen Werten ableiten, wie es sonst erst bei der ersten Paarung passiert
        g = get_gen(u, u.id, u.race, u.caste)
        if g then gene_neu = true end
    end
    if gen_gueltig(g) and g[art] and g[art][a] then return g[art][a], true end
    return nil, false
end

local function attr_obj(u, art, a)
    if art == 'p' then return u.body.physical_attrs[a] end
    local soul = soul_of(u)
    return soul and soul.mental_attrs[a]
end

local function eltern_wert(pid, art, a)
    if not pid or pid == -1 then return nil end
    local p = df.unit.find(pid)
    local obj = p and attr_obj(p, art, a)
    if obj then return obj.value end
    local e = state.erb[key(pid)]
    return e and e[art] and e[art][a]
end

local function pad(t, n) t = tostring(t) return #t >= n and t:sub(1, n) or t .. (' '):rep(n - #t) end
local function rpad(t, n) t = tostring(t) return #t >= n and t or (' '):rep(n - #t) .. t end

local function farbe_fuer(wert, median)
    local st = stufe(wert, median)
    if st > 0 then return COLOR_LIGHTGREEN elseif st < 0 then return COLOR_LIGHTRED end
    return COLOR_WHITE
end

local function fenster_text(u)
    local c = state.children[key(u.id)] or {}
    local t = {}
    local function add(text, pen) table.insert(t, {text = text, pen = pen}) end
    local function nl() table.insert(t, NEWLINE) end

    add('Mother: ') add(c.mother and c.mother ~= -1 and (c.mname or ('#' .. c.mother)) or 'unknown', COLOR_LIGHTCYAN)
    add('   Father: ') add(c.father and c.father ~= -1 and (c.fname or ('#' .. c.father)) or 'unknown', COLOR_LIGHTCYAN)
    nl()
    local gtxt = c.mother and ('G%d'):format(generation_von(u.id)) or 'founder'
    if c.wurf then gtxt = gtxt .. (', litter %s, no. %d'):format(c.wurf, c.nr or 0) end
    add(('Generation: %s    Offspring: %d    Inheritance: %s'):format(gtxt, nachwuchs_zahl(u.id),
        modus()), COLOR_GREY)
    nl()
    local im = inzucht_modus()
    local coi = coi_von(c)
    if coi then
        local txt = ('Inbreeding: %.1f%%'):format(coi * 100)
        if INZUCHT_FAKTOR[im] and coi > 0 then
            txt = txt .. (' (fitness -%.0f%%, not inherited)'):format(coi * INZUCHT_FAKTOR[im] * 100)
        end
        add(txt, coi >= 0.125 and COLOR_YELLOW or COLOR_GREY)
    else
        add('Inbreeding: unknown (no recorded parents)', COLOR_DARKGREY)
    end
    nl()
    add(('Rules: inbreeding penalty %s, defect genes %s, prime genes %s'):format(im,
        defekte_an() and 'on' or 'off', supergene_an() and 'on' or 'off'), COLOR_GREY)
    nl() nl()
    local ws = wissen_stufe()
    if ws < 1 then
        add('Nobody in the fortress can judge this animal closely enough yet.', COLOR_WHITE) nl() nl()
        add(('Exact values need a %s animal trainer or animal caretaker,'):format(
            skill_name(WISSEN_WERTE)), COLOR_GREY) nl()
        add(('the genes an %s one.'):format(skill_name(WISSEN_GENE)), COLOR_GREY) nl() nl()
        for _, x in ipairs(umbrochen(pfleger_text() .. '.', 76, COLOR_LIGHTCYAN)) do table.insert(t, x) end
        return t
    end
    local gene = ws >= 2
    if gene then
        add(pad('Attribute', 19) .. rpad('Now', 6) .. rpad('Gen.', 7) .. '  ' .. pad('Genes', 11)
            .. pad('Level', 11) .. rpad('Mother', 7) .. rpad('Father', 7), COLOR_YELLOW)
    else
        add(pad('Attribute', 19) .. rpad('Now', 6) .. '  ' .. pad('Level', 13)
            .. rpad('Mother', 7) .. rpad('Father', 7), COLOR_YELLOW)
    end
    nl()

    local function block(titel, art, liste)
        add(titel, COLOR_GREY) nl()
        for _, a in ipairs(liste) do
            local obj = attr_obj(u, art, a)
            if obj then
                local r = att_range(u.race, u.caste, art, a)
                local e = state.erb[key(u.id)]
                local ew = e and e[art] and e[art][a]
                local gs = anzeige_gen(u, art, a)
                -- im Mendel-Modus zaehlt, was die Gene ergeben
                if gs and modus() == 'mendel' then ew = math.floor(gen_wert_voll(gs, r) + 0.5) end
                add(pad(' ' .. (NAMEN[a] or a), 19))
                add(rpad(obj.value, 6), farbe_fuer(obj.value, r[3]))
                if gene then add(rpad(ew or '-', 7), ew and farbe_fuer(ew, r[3]) or COLOR_DARKGREY) end
                add('  ')
                local defekt, superp = 0, 0
                if not gene then
                    -- ohne Gen-Kenntnis keine Gen-Spalten
                elseif gs then
                    local stark = select(2, gs:gsub('1', ''))
                    local nd = defekte_an() and select(2, gs:gsub('d', '')) or 0
                    local ns = supergene_an() and select(2, gs:gsub('s', '')) or 0
                    if not supergene_an() then stark = stark + select(2, gs:gsub('s', '')) end
                    defekt = defekte_an() and defekte(gs) or 0
                    superp = supergene_an() and super(gs) or 0
                    -- voller Block = Gen eines ausgepraegten Paares, kleines Quadrat = einzelnes Gen
                    add(('\219'):rep(2 * superp), COLOR_YELLOW)
                    add(('\254'):rep(ns - 2 * superp), COLOR_BROWN)
                    add(('\254'):rep(stark), COLOR_LIGHTGREEN)
                    add(('\254'):rep(nd - 2 * defekt), COLOR_RED)
                    add(('\219'):rep(2 * defekt), COLOR_RED)
                    add(('\250'):rep(#gs - stark - nd - ns), COLOR_DARKGREY)
                    add((' '):rep(math.max(1, 11 - #gs)))
                else
                    add(pad('-', 11), COLOR_DARKGREY)
                end
                local st = stufe(obj.value, r[3])
                local lb = gene and 11 or 13
                if obj.value > r[6] then
                    add(pad('EXCEPTIONAL', lb), COLOR_YELLOW)
                elseif defekt > 0 then
                    add(pad('DEFECT', lb), COLOR_RED)
                else
                    add(pad(STUFEN[st], lb), farbe_fuer(obj.value, r[3]))
                end
                local mw, vw = eltern_wert(c.mother, art, a), eltern_wert(c.father, art, a)
                add(rpad(mw or '-', 7), mw and farbe_fuer(mw, r[3]) or COLOR_DARKGREY)
                add(rpad(vw or '-', 7), vw and farbe_fuer(vw, r[3]) or COLOR_DARKGREY)
                nl()
            end
        end
    end
    block('Physical', 'p', PHYS)
    if soul_of(u) then block('Mental', 'm', MENT) end

    local zeilen = verdeckt_zeilen(u)
    if #zeilen > 0 then
        nl() add('Carries hidden: ', COLOR_YELLOW)
        for i, z in ipairs(zeilen) do
            add((i > 1 and ', ' or '') .. z.part .. ' ') add(z.farbe, COLOR_LIGHTGREEN)
        end
        nl()
    end
    nl()
    if not gene then
        add('Now = current value (training, age and mood count too).', COLOR_DARKGREY) nl()
        add(('Reading the genes needs an %s animal trainer or caretaker.'):format(
            skill_name(WISSEN_GENE)), COLOR_DARKGREY) nl()
        for _, x in ipairs(umbrochen(pfleger_text() .. '.', 76, COLOR_DARKGREY)) do table.insert(t, x) end
        return t
    end
    add('Gen. = heritable value, Now = current value (training/age/mood count too).', COLOR_DARKGREY)
    local pz = function(x) return math.floor(x * 100 + 0.5) end
    if defekte_an() then
        nl()
        add('\254', COLOR_RED)
        add(' = hidden defect gene: harmless while the other gene of its pair is', COLOR_DARKGREY) nl()
        add('    healthy, but passed on to offspring. ', COLOR_DARKGREY) add('\219', COLOR_RED)
        add(' = expressed: both genes of a', COLOR_DARKGREY) nl()
        add(('    pair are defective, attribute -%d%%, shows DEFECT under Level.'):format(
            pz(DEFEKT_STRAFE)), COLOR_DARKGREY)
    end
    if supergene_an() then
        nl()
        add('\254', COLOR_BROWN)
        add((' = prime gene: barely noticeable alone (+%d%%), passed on to'):format(
            pz(SUPER_TRAEGER)), COLOR_DARKGREY) nl()
        add('    offspring. ', COLOR_DARKGREY) add('\219', COLOR_YELLOW)
        add(' = expressed: both genes of a pair are prime genes,', COLOR_DARKGREY) nl()
        add(('    attribute +%d%%, may exceed the species limit (then EXCEPTIONAL).'):format(
            pz(SUPER_BONUS)), COLOR_DARKGREY)
    end
    return t
end

local oeffne_einstellungen   -- weiter unten definiert

-- Fensterrahmen: ist ein Tierblatt offen, unter dessen Reitern (DF zeichnet
-- Portraet und Reiter-Grafiken ueber DFHack-Fenster); sonst mittig
local function fenster_rahmen(w, h_wunsch, h_min)
    local _, sh = dfhack.screen.getWindowSize()
    if view_sheets.open and not letzte_tab_y then pcall(find_overview_tab) end
    if view_sheets.open and letzte_tab_y then
        local t = letzte_tab_y + 2
        local h = math.min(h_wunsch, sh - t - 1)
        if h >= h_min then return {w = w, h = h, t = t} end
    end
    return {w = w, h = math.min(h_wunsch, sh - 2)}
end

ZuchtFenster = defclass(ZuchtFenster, widgets.Window)
ZuchtFenster.ATTRS{
    frame_title = 'Breeding details',
    frame = {w = 82, h = 49, t = 14},   -- waagrecht mittig, unter dem Portraet
    resizable = true,
    unit_id = DEFAULT_NIL,
}

function ZuchtFenster:init()
    self:addviews{
        widgets.Label{view_id = 'name', frame = {t = 0, l = 0}, text = ''},
        widgets.Label{view_id = 'tabelle', frame = {t = 2, l = 0, r = 0, b = 2}, auto_height = false, text = ''},
        widgets.HotkeyLabel{frame = {b = 0, l = 0}, key = 'CUSTOM_M', label = 'Show mother',
            on_activate = function() self:springe('mother') end},
        widgets.HotkeyLabel{frame = {b = 0, l = 22}, key = 'CUSTOM_F', label = 'Show father',
            on_activate = function() self:springe('father') end},
        widgets.HotkeyLabel{frame = {b = 0, l = 44}, key = 'CUSTOM_S', label = 'Settings',
            on_activate = function()
                if zucht_fenster then zucht_fenster:dismiss() end
                oeffne_einstellungen()
            end},
    }
    self:zeige(self.unit_id)
end

function ZuchtFenster:zeige(id)
    local u = df.unit.find(id)
    if not u then return end
    self.unit_id = id
    -- Name, dahinter das Geschlecht wie im Spiel (CP437: 11 = maennlich, 12 = weiblich)
    local kopf = {{text = dfhack.units.getReadableName(u), pen = COLOR_WHITE}}
    if dfhack.units.isMale(u) then
        table.insert(kopf, {text = ' ' .. string.char(11), pen = COLOR_LIGHTCYAN})
    elseif dfhack.units.isFemale(u) then
        table.insert(kopf, {text = ' ' .. string.char(12), pen = COLOR_LIGHTMAGENTA})
    end
    local ok_g, gelded = pcall(dfhack.units.isGelded, u)
    if ok_g and gelded then
        table.insert(kopf, {text = ' (gelded)', pen = COLOR_GREY})
    end
    self.subviews.name:setText(kopf)
    gene_neu = false
    local ok, t = pcall(fenster_text, u)
    self.subviews.tabelle:setText(ok and t or {{text = 'Error: ' .. tostring(t), pen = COLOR_LIGHTRED}})
    if gene_neu then persist() end
end

function ZuchtFenster:springe(welcher)
    local c = state.children[key(self.unit_id)]
    local pid = c and c[welcher]
    if pid and pid ~= -1 and df.unit.find(pid) then
        self:zeige(pid)
        if view_sheets.open then view_sheets.active_id = pid end
    end
end

ZuchtScreen = defclass(ZuchtScreen, gui.ZScreen)
ZuchtScreen.ATTRS{focus_path = 'bloodlines/details', unit_id = DEFAULT_NIL}

function ZuchtScreen:init()
    self:addviews{ZuchtFenster{unit_id = self.unit_id, frame = fenster_rahmen(82, 49, 44)}}
end

function ZuchtScreen:onDismiss()
    zucht_fenster = nil
end

local function oeffne_fenster(u)
    if zucht_fenster then zucht_fenster:dismiss() end
    zucht_fenster = ZuchtScreen{unit_id = u.id}:show()
end

-------------------------------------------------------------------------
-- Einstellungsfenster (Ctrl+Shift+B oder "zucht settings")

local function setze(feld, wert)
    state[feld] = wert
    if feld == 'details' then details_taste(wert ~= 'off') end
    if feld == 'enabled' and wert then start_loop() end
    persist()
end

local function grau(zeilen)
    local t = {}
    for i, z in ipairs(zeilen) do
        if i > 1 then table.insert(t, NEWLINE) end
        table.insert(t, {text = z, pen = COLOR_GREY})
    end
    return t
end

local AN_AUS = {{label = 'On', value = true, pen = COLOR_LIGHTGREEN},
                {label = 'Off', value = false, pen = COLOR_LIGHTRED}}

local function an_aus(v) return v and true or false end

EinstellFenster = defclass(EinstellFenster, widgets.Window)
EinstellFenster.ATTRS{
    frame_title = 'Breeding settings',
    frame = {w = 80, h = 40},
    resizable = true,
}

function EinstellFenster:init()
    local zeilen = {}
    local t = 0
    local function eintrag(widget, text)
        widget.frame = {t = t, l = 0}
        table.insert(zeilen, widget)
        table.insert(zeilen, widgets.Label{frame = {t = t + 1, l = 4}, text = grau(text)})
        t = t + #text + 2
    end
    eintrag(widgets.CycleHotkeyLabel{key = 'CUSTOM_E', label = 'Bloodlines', label_width = 22,
        options = AN_AUS, initial_option = an_aus(state.enabled),
        on_change = function(v) setze('enabled', v) end},
        {'Records the father of every pregnancy and passes attributes on to the',
         'young. Off: animals breed as in the unmodded game.'})
    eintrag(widgets.CycleHotkeyLabel{key = 'CUSTOM_M', label = 'Inheritance', label_width = 22,
        options = {{label = 'Mendel', value = 'mendel', pen = COLOR_YELLOW},
                   {label = 'Blend', value = 'blend', pen = COLOR_YELLOW}},
        initial_option = modus(),
        on_change = function(v) setze('mode', v) end},
        {'Mendel: gene pairs, variety is kept, breeding goals can be reached.',
         'Blend: young get the parents\' average, herds become uniform.'})
    eintrag(widgets.CycleHotkeyLabel{key = 'CUSTOM_D', label = 'Defect genes', label_width = 22,
        options = AN_AUS, initial_option = an_aus(defekte_an()),
        on_change = function(v) setze('defekte', v) end},
        {'Rare hidden genes. Two in a pair lower the attribute by 35 %.',
         'Inbreeding makes them show up much more often. (Mendel only)'})
    eintrag(widgets.CycleHotkeyLabel{key = 'CUSTOM_P', label = 'Prime genes', label_width = 22,
        options = AN_AUS, initial_option = an_aus(supergene_an()),
        on_change = function(v) setze('supergene', v) end},
        {'Very rare hidden genes. Carriers +2 %, two in a pair +35 %, even above',
         'the species maximum; such births are announced. (Mendel only)'})
    eintrag(widgets.CycleHotkeyLabel{key = 'CUSTOM_I', label = 'Inbreeding penalty', label_width = 22,
        options = {{label = 'Off', value = 'off', pen = COLOR_LIGHTGREEN},
                   {label = 'Mild', value = 'mild', pen = COLOR_YELLOW},
                   {label = 'Strong', value = 'strong', pen = COLOR_LIGHTRED}},
        initial_option = inzucht_modus(),
        on_change = function(v) setze('inzucht', v) end},
        {'Extra penalty on top of the genes: lowers Toughness, Recuperation,',
         'Disease resistance and Endurance by the inbreeding coefficient.'})
    eintrag(widgets.CycleHotkeyLabel{key = 'CUSTOM_N', label = 'Nicknames', label_width = 22,
        options = AN_AUS, initial_option = an_aus(namen_an()),
        on_change = function(v) setze('namen', v) end},
        {'Young of fortress animals get a nickname like "G3 B4": generation 3,',
         'litter B of this species, 4th young. Your own nicknames stay.'})
    table.insert(zeilen, widgets.HotkeyLabel{frame = {t = t - 1, l = 4}, key = 'CUSTOM_A',
        label = 'Name earlier young now',
        on_activate = function() self:namen_holen() end})
    table.insert(zeilen, widgets.Label{view_id = 'ergebnis', frame = {t = t, l = 4, r = 0, h = 1}, auto_height = false, text = ''})
    t = t + 2
    eintrag(widgets.CycleHotkeyLabel{key = 'CUSTOM_W', label = 'Details window', label_width = 22,
        options = {{label = 'Off', value = 'off', pen = COLOR_LIGHTRED},
                   {label = 'Skilled keeper', value = 'skill', pen = COLOR_LIGHTGREEN},
                   {label = 'Always', value = 'always', pen = COLOR_YELLOW}},
        initial_option = details_modus(),
        on_change = function(v) setze('details', v) self:statistik() end},
        {'Exact values of an animal (Ctrl+Shift+Z on its sheet). Skilled keeper:',
         ('values from a %s animal trainer or caretaker, genes from %s.'):format(
            skill_name(WISSEN_WERTE), skill_name(WISSEN_GENE))})
    table.insert(zeilen, widgets.Label{view_id = 'pfleger', frame = {t = t - 1, l = 4, r = 0, h = 2},
        auto_height = false, text = ''})
    t = t + 2
    table.insert(zeilen, widgets.Label{view_id = 'statistik', frame = {t = t, l = 0, r = 0, h = 1}, text = ''})
    table.insert(zeilen, widgets.Label{frame = {b = 0, l = 0}, text = {
        {text = 'Bloodlines ' .. VERSION .. ', saved per fortress.  ', pen = COLOR_GREY},
        {text = 'Ctrl+Shift+B', pen = COLOR_LIGHTGREEN}, {text = ' opens this window.', pen = COLOR_GREY}}})
    self:addviews(zeilen)
    self:statistik()
end

function EinstellFenster:statistik()
    local np, nc = 0, 0
    for _ in pairs(state.pregnancies) do np = np + 1 end
    for _ in pairs(state.children) do nc = nc + 1 end
    self.subviews.statistik:setText({{text = ('Tracked pregnancies: %d    Recorded young: %d'):format(np, nc),
        pen = COLOR_WHITE}})
    local ws = wissen_stufe()
    local was = ws >= 2 and 'values and genes' or ws == 1 and 'values' or ws == 0 and 'nothing yet' or 'window off'
    self.subviews.pfleger:setText(umbrochen(details_modus() == 'skill'
        and (pfleger_text() .. ': ' .. was .. '.') or '', 72, COLOR_LIGHTCYAN))
end

function EinstellFenster:namen_holen()
    local ok, n, w = pcall(namen_nachholen)
    if ok then
        persist()
        self.subviews.ergebnis:setText({{text = n > 0
            and ('%d litter(s) found, %d young named.'):format(w, n)
            or 'No unnamed young found.', pen = COLOR_LIGHTCYAN}})
    else
        self.subviews.ergebnis:setText({{text = 'Error: ' .. tostring(n), pen = COLOR_LIGHTRED}})
    end
end

EinstellScreen = defclass(EinstellScreen, gui.ZScreen)
EinstellScreen.ATTRS{focus_path = 'bloodlines/settings'}

function EinstellScreen:init()
    self:addviews{EinstellFenster{frame = fenster_rahmen(80, 40, 40)}}
end

function EinstellScreen:onDismiss()
    zucht_einstellungen = nil
end

oeffne_einstellungen = function()
    if zucht_einstellungen then zucht_einstellungen:dismiss() end
    zucht_einstellungen = EinstellScreen{}:show()
end

-- kleiner Knopf im Tierfenster (nur sichtbar, wenn das Fenster erlaubt ist)
DetailsKnopf = defclass(DetailsKnopf, overlay.OverlayWidget)
DetailsKnopf.ATTRS{
    desc = 'Breeding mod: button on the unit sheet that opens the breeding details window (if enabled).',
    default_pos = {x = -40, y = 10},
    default_enabled = true,
    version = 1,
    viewscreens = {'dwarfmode/ViewSheets/UNIT'},
    frame = {w = 41, h = 1},
    overlay_onupdate_max_freq_seconds = 0,
}

function DetailsKnopf:init()
    self:addviews{
        widgets.Label{view_id = 'knopf', frame = {t = 0, l = 0},
            text = {{text = 'Ctrl+Shift+Z', pen = COLOR_LIGHTGREEN}, ': Breeding details',
                {text = function() return wissen_stufe() == 0 and ' (locked)' or '' end, pen = COLOR_GREY}},
            on_click = function()
                local u = df.unit.find(view_sheets.active_id)
                if u then oeffne_fenster(u) end
            end},
    }
end

function DetailsKnopf:onRenderBody(dc)
    local u = df.unit.find(view_sheets.active_id)
    self.subviews.knopf.visible = (details_modus() ~= 'off' and u and passt_filter(u)) and true or false
    DetailsKnopf.super.onRenderBody(self, dc)
end

-- rechts neben dem Portraet, unter dem Namen
function DetailsKnopf:overlay_onupdate()
    if overlay_aus_config(self) then return end
    local sw, sh = dfhack.screen.getWindowSize()
    local scan_key = sw * 100000 + sh
    if scan_key == self.scan_key and self.anchored then return end
    self.scan_key = scan_key
    local y, x = find_overview_tab()
    if not y then self.anchored = false return end
    self.frame.t, self.frame.r, self.frame.l, self.frame.b = y - 5, nil, x + 11, nil
    self.anchored = true
    self:updateLayout(gui.ViewRect{rect = gui.get_interface_rect()})
end

OVERLAY_WIDGETS = {abstammung = AbstammungOverlay, zuchtbuch = ZuchtbuchOverlay, knopf = DetailsKnopf}

if dfhack_flags.module then return end

local args = {...}
if dfhack_flags.enable then
    args = {dfhack_flags.enable_state and 'enable' or 'disable'}
end

if df.global.gamemode ~= df.game_mode.DWARF or not dfhack.isMapLoaded() then
    -- Autostart im Abenteuermodus/Hauptmenue: still ignorieren
    if args[1] == 'enable' or args[1] == 'disable' then return end
    qerror('bloodlines needs a loaded fortress.')
end

-- Beim ersten Aufruf nach dem Laden erst den gespeicherten Stand holen,
-- damit er nicht mit einem leeren ueberschrieben wird
if loaded_site ~= df.global.plotinfo.site_id then
    load_state()
end

local cmd = args[1]
if cmd == 'enable' then
    local war_aktiv = state.enabled
    state.enabled = true
    persist()
    start_loop()  -- alte Schleife wird per loop_gen automatisch beendet
    if not war_aktiv then print('bloodlines enabled.') end
elseif cmd == 'disable' then
    state.enabled = false
    persist()
    print('bloodlines disabled.')
elseif cmd == 'info' then
    show_info()
elseif cmd == 'details' then
    local m = args[2]
    if m == 'on' then m = 'always' end
    if m == 'off' or m == 'skill' or m == 'always' then
        state.details = m
        persist()
        details_taste(m ~= 'off')
        print(('bloodlines: breeding details window set to %s.'):format(m))
    elseif m == nil then
        print(('bloodlines: breeding details window is %s. %s.'):format(details_modus(), pfleger_text()))
    else
        qerror('Usage: bloodlines details [off|skill|always]')
    end
elseif cmd == 'window' then
    if details_modus() == 'off' then
        qerror('The breeding details window is disabled for this fortress. Enable it with: bloodlines details skill')
    end
    local u = dfhack.gui.getSelectedUnit(true)
    if not u then qerror('Please select an animal first.') end
    oeffne_fenster(u)
elseif cmd == 'inbreeding' then
    local m = args[2]
    if m == 'off' or m == 'mild' or m == 'strong' then
        state.inzucht = m
        persist()
        print(('bloodlines: pedigree inbreeding penalty set to %s.'):format(m))
    elseif m == 'defects' then   -- alte Schreibweise
        state.inzucht, state.defekte = 'off', true
        persist()
        print('bloodlines: pedigree penalty off, defect genes on.')
    elseif m == nil then
        print(('bloodlines: pedigree inbreeding penalty is %s.'):format(inzucht_modus()))
    else
        qerror('Usage: bloodlines inbreeding [off|mild|strong]')
    end
elseif cmd == 'nicknames' then
    local m = args[2]
    if m == 'on' or m == 'off' then
        state.namen = (m == 'on')
        persist()
        print(('bloodlines: automatic nicknames %s.'):format(m))
    elseif m == 'apply' then
        local n, w = namen_nachholen()
        persist()
        print(('bloodlines: %d earlier litter(s) reconstructed, %d young nicknamed.'):format(w, n))
    elseif m == nil then
        print(('bloodlines: automatic nicknames are %s.'):format(namen_an() and 'on' or 'off'))
    else
        qerror('Usage: bloodlines nicknames [on|off|apply]')
    end
elseif cmd == 'defects' or cmd == 'primegenes' or cmd == 'supergenes' then
    if cmd == 'supergenes' then cmd = 'primegenes' end   -- alte Schreibweise
    local feld = (cmd == 'defects') and 'defekte' or 'supergene'
    local name = (cmd == 'defects') and 'defect genes' or 'prime genes'
    local m = args[2]
    if m == 'on' or m == 'off' then
        state[feld] = (m == 'on')
        persist()
        print(('bloodlines: %s %s.'):format(name, m))
        if m == 'on' and modus() ~= 'mendel' then
            print('  Note: this only works with "bloodlines mode mendel".')
        end
    elseif m == nil then
        local an = (cmd == 'defects') and defekte_an() or supergene_an()
        print(('bloodlines: %s are %s.'):format(name, an and 'on' or 'off'))
    else
        qerror(('Usage: bloodlines %s [on|off]'):format(cmd))
    end
elseif cmd == 'mode' then
    local m = args[2]
    if m == 'mendel' or m == 'blend' then
        state.mode = m
        persist()
        print(('bloodlines: inheritance mode set to %s.'):format(m))
    elseif m == nil then
        print(('bloodlines: inheritance mode is %s.'):format(modus()))
    else
        qerror('Usage: bloodlines mode [mendel|blend]')
    end
elseif cmd == 'settings' then
    oeffne_einstellungen()
elseif cmd == 'list' or cmd == 'liste' then
    show_list()
else
    local np, nc = 0, 0
    for _ in pairs(state.pregnancies) do np = np + 1 end
    for _ in pairs(state.children) do nc = nc + 1 end
    print(('Bloodlines ' .. VERSION .. ' is %s. Inheritance: %s, pedigree penalty: %s, defect genes: %s, prime genes: %s')
        :format(state.enabled and 'enabled' or 'disabled', modus(), inzucht_modus(),
            defekte_an() and 'on' or 'off', supergene_an() and 'on' or 'off'))
    print(('  Nicknames: %s. Tracked pregnancies: %d, recorded offspring: %d'):format(
        namen_an() and 'on' or 'off', np, nc))
end
