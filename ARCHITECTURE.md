# Bloodlines – how it works

A guide for modders who want to read, fix or extend the code. Player
documentation is in the [README](README.md).

## Files

```
bloodlines/
  info.txt                                   mod metadata for Dwarf Fortress and the Workshop
  preview.png                                Workshop preview image
  scripts_modinstalled/
    bloodlines.lua                           starts the parts, then the console commands (section 20)
    internal/bloodlines/
      core.lua                               constants, texts, saved state, settings, attributes (1-5)
      genetics.lua                           inheritance of everything, population cap (6-7g)
      character.lua                          personality: nature of the species, inheritance (7h)
      childhood.lua                          what the young learn, foster mothers (7i)
      coat.lua                               hair, feathers, scales, wool of other animals (7j)
      brave.lua                              braver males or females, mothers defend their young (7k)
      records.lua                            fathers, pedigree, names, births, eggs (8-13)
      mainloop.lua                           main loop, map load, console output (14-15)
      overlays.lua                           UI helpers, overlays on the unit sheet (16-17)
      details.lua                            breeding details window (18)
      herdbook.lua                           herd book, pastures, pair planner (18b-18c)
      pedigree.lua                           pedigree window (18d)
      settings.lua                           settings window (19)
      lab.lua                                gene lab and templates, arena only (21)
      race.lua                               races, arena only (22)
      strings_<language>.lua                 all player-visible text
  bloodlines_names/                          name lists for nicknames
test/                                        unit tests that run outside the game
tools/                                       checks for texts, comments, names and version numbers
```

DFHack's script manager finds `bloodlines.lua` because the mod is installed
(Workshop or `mods` folder). `--@enable = true` makes it start automatically
in every fortress. `--@module = true` lets DFHack's overlay plugin load the
overlay classes from it. Files under `internal/` are helpers that do not show
up as commands.

The numbered sections run through all files; search for `-- 7.` to find
section 7. `bloodlines.lua` runs the parts in order **in its own environment**:
what one part defines as a global, all others see. A `local` at the top level
of a part is only for names that this file alone uses. Because Lua says nothing
about a misspelt global, `tools/check_globals.py` reads the compiled code and
reports names that are never set. Run it after every change.

DFHack runs `bloodlines.lua` again for every command, also while the game is
running. Globals written as `x = x or {}` keep their value then.

## The big picture

```
 every 25 ticks (section 14: scan)
   ├─ pregnancy over? → for each newborn: process_offspring (12)
   ├─ fertile eggs    → remember both parents per egg (13)
   └─ new hatchling?  → match it to its egg, then process_offspring (12)
 every 100 ticks, a walk over all units
   ├─ new pregnancy?  → find the father (8), remember him
   └─ wild animals and caravan goods are remembered for their origin (7c)
 once a game day, in three parts in separate scans (DAILY_STEPS)
   └─ metabolism, grass, hunger alarm, wool, warnings, sorting young

 process_offspring
   ├─ record parents, hidden colours (9), family links (10)
   ├─ attributes: Mendel (7) or blend (6)
   ├─ generation, litter, nickname (11)
   ├─ inbreeding coefficient and optional penalty (11)
   └─ birth announcement for remarkable or sickly young (12)
```

Everything the mod knows about a fortress is in the table `state`, saved with
the fortress after every change (section 3).

## How the father is found

When DF starts a pregnancy it copies the father's appearance genes into the
mother (`unit.pregnancy_genes`). The mod compares them with every living male
of the species whose caste matches `unit.pregnancy_caste` (the father's caste;
pregnancies made by DFHack tools may carry the mother's own caste, then any
caste is accepted). The one with identical genes is the father. If several
males have identical genes, the closest of them is taken and the method is
recorded as `gene_multi`. If none matches (the father died or left in the same
moment), the closest male within two tiles is used and the method is recorded
as `nachbar` (nearby).

The game overwrites `pregnancy_genes` when a pregnant mother is covered again.
While a pregnancy runs, the mod checks that the genes still belong to the
recorded father and searches again if not.

Egg layers work differently: a fertile egg item stores `mothers_genes` and
`fathers_genes`. The mod records each egg with its parents and position. When
an egg vanishes (it hatched), it stays on record for a while, and a hatchling
that appears within two tiles is matched to it.

## The genetics (Mendel mode)

Each attribute has 5 gene pairs, stored as a 10-character string:

| Character | Meaning |
|---|---|
| `1` | strong gene |
| `0` | weak gene |
| `d` | defect gene (counts as weak) |
| `s` | prime gene (counts as strong) |

```
value = species median + effect × (strong genes − weak genes)
effect = (species max − species median) / 10
```

So all 10 genes strong gives the species maximum. On top of that:

- each pair of two `d` genes: × (1 − 0.35)
- each pair of two `s` genes: × (1 + 0.35), may exceed the species maximum
- each single `s` gene: × (1 + 0.02)

A young animal gets, for every pair, one random gene from its mother and one
from its father, then small mutation chances apply (`GENE_FLIP_CHANCE`,
`DEFECT_MUTATION_CHANCE`, `PRIME_MUTATION_CHANCE`). The value it is born with
gets a non-heritable spread of ±3 %, so siblings differ a little.

Founders (animals that were there before, bought or tamed) get a genotype that
matches their current value (`genes_for_value`), with a few random defect
genes among the weak ones.

Blend mode is simpler: the young animal's value is the parents' average plus
noise and a rare large mutation. All tunable numbers are in section 1.

### Hair, feathers and scales
Animals have no such values in the game's raws, people do. The mod is script only,
so `make_coat(race)` adds the entries in memory that
`TISSUE_LAYER_APPEARANCE_MODIFIER` and `SHEARABLE_TISSUE_LAYER` would make
(`bp_appearance`, `shearable_tissue_layer` of each caste), when the first animal of a
species is looked at, and brings `appearance.bp_modifiers` of all its units to the
new length. The raws of a world are read anew at every load, so this is done once per
load; without the mod the game cuts the saved lists back by itself. The new entries
use gene 0 of the game, which is never read for them, so the animals' own genes keep
their length and father detection is not touched.

`write_coat` writes the values from the mod's gene strings. Animals from outside get
theirs from the genes the game gave them (`coat_from_text`), always the same for the
same animal; saved are only young born here and parents.

Hair of animals without wool is a piece of hair for the game, too thin to spin.
`watch_fleeces` makes shorn pieces of a woolly animal large enough and leaves hair on
as many body parts as there are threads to be. The hair material of that species gets
the flag for yarn and the name "wool" in memory (`state.wollarten`); the items stay
ordinary hair, so nothing breaks without the mod.

## Inbreeding

The coefficient of inbreeding is computed from the recorded pedigree with
Wright's path method (`kinship`, section 11). Animals without recorded parents
count as unrelated. Full siblings give 25 %, half siblings 12.5 %. The optional
penalty lowers four fitness attributes by coefficient × 0.4 (mild) or × 0.8
(strong).

## Saved data

The state is stored as JSON under the key `bloodlines` with
`dfhack.persistent.saveSiteDataString`. `encode_state()` builds the text. The
JSON of each animal's record in the big tables (`BIG_TABLES`) is kept between
saves. A new or replaced record is noticed; one changed in place needs
`big_changed(name, id)`.

**The field names never change.** Older and newer versions of the mod read the
same data, and a player can go back to an older version. Several names are
German because the mod started out in German:

| Field | Meaning |
|---|---|
| `format` | save format version (`SAVE_FORMAT`) |
| `enabled` | mod is on in this fortress |
| `pregnancies[mother_id]` | `father`, `method`, `tick` of a running pregnancy |
| `children[child_id]` | `mother`, `father`, `method`, `mname`/`fname` (parents' names at birth), `gen` (generation), `wurf`/`nr` (litter letter and number), `coi_e4` (inbreeding coefficient × 10000), `penalty` (percent taken off the fitness attributes at birth, since 1.2.0) |
| `erb[unit_id]` | heritable values: `p` (physical) and `m` (mental), by attribute |
| `gen[unit_id]` | Mendel genotype: `p` and `m`, a gene string per attribute |
| `traeger[unit_id]` | hidden colours proven by offspring: colour modifier index → pattern id |
| `wuerfe[race]` | number of litters of this species so far |
| `eggs[item_id]` | fertile eggs: parents, `race`, position, `n` (stack size), `gone`, `offen` (hatched but not yet matched), `wurf_b`/`wurf_n` |
| `mode`, `details`, `inzucht`, `defekte`, `supergene`, `namen`, `show_mental`, `relations` | fortress settings: inheritance mode, details window, inbreeding penalty, defect genes, prime genes, nicknames, mental attributes in the details window, historical figures for the Relations tab. `nil` = default |
| `merkmale[unit_id]` | gene strings of the traits: `size`, `meta`, `wool`, `fert` and the character (`courage`, `nerves`, `social`, `drive`, `grit`), `coat` (22 letters) and `scales` (32 letters, see `coat.lua`) |
| `wesen_rest[unit_id]` | facets without genes of an animal that has mated, one character each (`keep_character`) |
| `kindheit[unit_id]` | childhood of a young animal: bonded mother, days, sums of what it saw; once grown up only the result (see `childhood.lua`) |
| `geworfen[unit_id]` | day of her last birth, half a year long |
| `mut[unit_id]` | points of bravery, stress vulnerability and anxiety added for the sex (`g`) and for a mother with young (`m`), to take them back (`brave.lua`) |
| `mut_extra` | setting: both bonuses |
| `vlies[unit_id]` | length of the wool of an animal that is no wool animal; the game forgets it when it loads |
| `vlies_stueck[item_id]` | shorn piece of such wool: `race`, `n` threads left, `m` bare parts |
| `wollarten[creature id]` | species that have given wool in this fortress |
| `fell` | setting: hair, feathers and scales are inherited |
| `wesen`, `wesen_wild`, `show_facets` | settings: inherited character, nature of wild animals, all facets on the Character page |
| `hinweis`, `hf_nachgeholt` | one-time actions done: welcome message, family links for older young |

`method` is `gene`, `gene_multi` (several males with these genes, since 1.2.2), `nachbar` (nearby) or `unbekannt` (unknown).

Rules when changing the saved data:

1. Only add fields, never rename or remove them.
2. If the meaning of data changes, increase `SAVE_FORMAT` and convert old data
   in `migrate_state()`. Each step there must be safe to run twice.
3. Store whole numbers only. DFHack writes fractions with the system's decimal
   separator, and `0,25` is not valid JSON. `persist()` rounds as a safety net.
   Text is the game's CP437 in memory and UTF-8 in the save (format 2, see
   `SAVE_FORMAT`): `fast_json()` converts when writing, `text_from_save()`
   when loading. Never hand CP437 text to a JSON file as it is: DFHack's save
   writer damages every special character and can make the data unreadable.
4. If saved data cannot be read, `read_saved_state()` keeps a copy under
   `bloodlines_unreadable` before anything is written.

## Text and translations

No player-visible text is written directly in the code. It calls
`T('key')` for text on the game screen and `TC('key')` for console output; the
texts are in `internal/bloodlines/strings_<language>.lua`.

- Missing keys fall back to English, so a translation can be partial.
- Texts are format strings. If a language needs a different word order, it
  numbers the placeholders: `'%2$s ... %1$s'`.
- `T()` converts UTF-8 to CP437, the character set DF draws with. Accents and
  umlauts work; non-Latin scripts cannot be shown in game.
- Sentences are complete templates (for example `birth_remarkable`), never
  glued together from fragments, because word order differs between languages.
- Numbers with decimals go through `decimal()`, never `%.1f`: `string.format`
  follows the system locale and would print `25,0` on German Windows. The
  decimal point is part of the translation (`decimal_point`).
- Technical error messages (`dfhack.printerr`) stay in English in the code, so
  that bug reports look the same in every language.
- Player preferences that are not tied to a fortress (the language and the
  gene view of the details window, `gene_view`) are stored for all fortresses
  in `dfhack-config/bloodlines.json`.
- Calls with one or two texts carry the English text as a comment
  (`-- EN: "Defect genes"`), so the code reads without opening the strings file.
  `tools/en_comments.py` writes these comments; `tools/en_comments.py --check`
  reports comments that no longer match `strings_en.lua`.

## User interface

- **Overlays** (section 17) add the parents to the Relations tab, proven hidden
  colours to the Overview tab and a button next to the portrait. They anchor
  themselves to the unit sheet's "Overview" tab, found by reading the screen,
  because the layout depends on the window size. If a player moves an overlay
  in DFHack's settings, that position wins.
- **Details window** (section 18): `details_text()` builds the whole content as
  label tokens. What it shows depends on `knowledge_level()`, which looks at the
  best animal trainer or caretaker of the fortress.
- **Rows of other mods:** a mod can add rows to the body table of the Traits
  page (also in the pair planner). It puts a function into `trait_sources`:
  `reqscript('bloodlines').trait_sources.my_mod = function(unit) return
  {{label = 'Feed', now = '80%', word = 'well fed', pen = COLOR_GREEN}} end`.
  The texts are shown as they are; `now` appears from a Proficient keeper on.
  Inherited traits can add `gen = '80%'` and `genes = '1001'` (two letters for
  each pair, 1 = strong) for the columns only an Expert sees.
- **Settings window** (section 19): one row per setting with wrapped help text.
- Windows open below the unit sheet's tabs when a sheet is open, because DF
  draws the portrait over DFHack windows.

## Testing a change

Outside the game, from the repository root (Lua 5.3, the version DFHack uses):

```
lua5.3 test/run.lua                 unit tests with stand-ins for DFHack
python3 tools/check_globals.py      misspelt or unused names
python3 tools/check_strings.py      text keys defined twice or only in a translation
python3 tools/en_comments.py --check
python3 tools/check_version.py      the same version everywhere
```

The tests cover the logic (genetics, inbreeding, saving, texts, main loop), not
the windows. In the game, before a release:

1. Keep a copy of a test save that has data from the previous version.
2. Load it with the new version and compare fathers, genes, litters and
   inbreeding before and after; save, reload and compare again.
3. Breed a litter and hatch eggs; open all windows at a few screen sizes.
4. Never test in a fortress you care about.

## Contributing

Bug reports and pull requests are welcome. Please keep the code in English,
put new player-visible text into `strings_en.lua`, and add an entry to
[CHANGELOG.md](CHANGELOG.md).
