# Bloodlines – Animal Breeding & Genetics for Dwarf Fortress

*A DFHack mod that turns animal husbandry into real selective breeding.*

In vanilla Dwarf Fortress a newborn animal gets random attributes, and the game
forgets who its father was. **[Bloodlines](https://falk5t.github.io/bloodlines/)** records every mating, passes
attributes, size, metabolism, wool and fertility on from both parents through
gene pairs, and lets you breed stronger, tougher and braver animals generation
by generation. A herd book keeps track of every animal, pair and pedigree.
Watch out for hidden defects along the way.

After you install it you play through the normal game interface. Three hotkeys
cover everything (**Ctrl+Shift+Z** details, **Ctrl+Shift+H** herd book,
**Ctrl+Shift+B** settings), and the DFHack console is optional.

> **Honest note: this mod is vibe-coded.** I described what I wanted, made the
> design decisions and tested everything in game. The code, the texts and the
> presentation page were written by an AI assistant (Claude). It works in my
> tests, but expect rough edges, and please report bugs in the issues.

![Pedigree of a foal](screenshots/v130/03_pedigree.jpg)

---

## Features

### Every father is known
- At each new pregnancy the mod finds the father by matching the genes DF
  stores in the pregnancy. In testing this found the right father for every
  natural mating.
- A wild or stray male that covers one of your animals is recorded as the
  father too.
- Egg layers work as well. Each egg remembers both parents, and the chick that
  hatches is matched to its egg. Nest boxes are needed as in vanilla.

### All 19 attributes are inherited
- That covers all 6 physical attributes (Strength, Agility, Toughness,
  Endurance, Recuperation, Disease resistance) and all 13 mental ones.
- **Mendel mode** (default): every attribute has 5 gene pairs. A young animal
  gets one gene of each pair from each parent, plus a small non-heritable
  spread of ±3 %. Variety stays in the herd, and with enough generations you
  can breed up to the species maximum.
- **Blend mode**: the young animal gets the parents' average plus small
  mutations. It is simpler, but herds become uniform over time.
- Founders (animals you start with, buy or tame) get genes that match their
  current values.

### Defect genes and prime genes (Mendel mode, both optional)
- **Defect genes** are rare and recessive. One copy does nothing. Two in the
  same pair lower the attribute by 35 %. Inbreeding makes them surface much
  more often.
- **Prime genes** are very rare mutations. A carrier gets a barely noticeable
  +2 %. Two in a pair give +35 %, which can go beyond the species maximum.
- A young animal with a newly expressed prime pair is announced at birth, for
  example *"A remarkably strong Puppy was born!"*. One with a newly expressed
  defect is announced as *"A sickly Puppy was born."*. Identical messages are
  combined, so a big litter doesn't flood your log.

### Size, metabolism, wool and fertility (Mendel mode)
Each of these traits rests on 5 gene pairs too, with its own prime and defect
genes. Every part can be switched off in the settings (Body and Traits tabs).
- **Size:** height, length and broadness together. Very rare giant genes take an
  animal beyond the natural range (+4, +7, +10, +13, +16 % per dimension for
  each expressed pair, at most 3 times the volume); stunting genes do the
  opposite. Giant species get half steps and can be left out.
- **Metabolism and fat:** a fast or slow metabolism sets an animal's natural
  fat level, and its fat drifts there day by day. Lean animals are a little
  quicker (Agility up to +6 %), fat ones clearly slower (-30 %). Grazers eat by
  metabolism and size. Brooding grazers live off their fat on the nest.
- **Wool:** how fast it grows and how much a shearing gives. Two defect pairs
  leave an animal hairless.
- **Fertility:** litter and clutch size, decided by the mother's genes (a dog
  with five prime pairs has 16 pups). **Two defect pairs make an animal
  infertile**, male or female.
- **Hair, feathers and scales** (only in worlds made with Bloodlines in their
  mod list, see [Installation](#installation)): curl, length and density, or
  spacing, thickness and breadth. The game's description of the animal follows.
  Curly, dense and long hair grows like wool and can be shorn, also from a dog.
- **Fresh blood:** young of bought or wild-caught parents get prime and giant
  genes more often, as long as the parents are not related. Where a mother
  conceives matters too: some breeders swear by the deep.
- No animal changes size, becomes infertile or hairless through the update.

![Traits page](screenshots/v130/02_breeding_details_traits.jpg)

### The herd book
Press **Ctrl+Shift+H**, or click the book next to the DFHack logo.
- **Species:** breeding females and males, young, animals against the cap,
  whether a pair is possible.
- **Animals:** sort by attributes or traits (best first, using only what your
  keepers know), filter by sex, age and star. Opening an animal from here lets
  you step through the whole list in the details window, so you can mark the
  weak ones for butchering (**Shift+B**) one after another.
- **Stars:** favourites in 14 colours; name them yourself (e.g. green = AGI).
  Stars and notes stay after an animal dies or is sold.
- **Pairs** and the **pair planner** (**p**): females left, males right, ranked
  by the inbreeding of their young. **w** puts a pair on a free breeding box.
- **Colours:** the colour catalogue of a species, with rarity, who shows a
  colour and who carries it hidden.
- **Offspring** and **pedigree** (**t** in the details window): all litters of
  an animal and its ancestors three generations deep; an ancestor who appears
  more than once gets its own colour.
- **Programme:** mark pastures as male, female or breeding pastures; **o** sorts
  a species onto them, **a** separates young automatically before they grow up.
  Warnings for pastures that touch, pastures without grass and hungry grazers,
  and how long a pasture's grass will last.

![Herd book, Animals tab](screenshots/v130/05_herd_book_animals.jpg)

### More animals per species
The game stops breeding a species at 50 animals. Raise the cap to 100, 200, 500
or 1000 in the settings, for all species or for one (click its *All/cap* in the
herd book). More animals cost FPS; how much depends on your processor.

### Dwarf Fortress bugs fixed or worked around
- Brooding elk birds and other grazing egg layers starved on the nest.
- Dwarves hauled fertile eggs out of the nest box (*Protect fertile eggs*, on by
  default).
- Hens claimed nest boxes on other pastures that they could never reach (DF bug
  8668); such claims are released.
- A male covering a pregnant animal again restarted her pregnancy.

### Inbreeding
- The inbreeding coefficient is calculated from the recorded pedigree (Wright's
  method). Full siblings give 25 %.
- An optional extra penalty (*mild* / *strong*) lowers Toughness, Recuperation,
  Disease resistance and Endurance according to that coefficient.

### Family trees in the vanilla UI
- Animals bred in your fortress become historical figures. The game's own
  **Relations** tab then shows mother, father, grandparents and siblings, and
  the relations show up in Legends.
- DFHack has no official function for this yet, so the mod creates these
  records itself. It has been tested over many save/load cycles. If a future
  DF update causes problems there, turn off *Relations tab* (**r**) in the
  settings. Breeding, genes and the mod's own family data don't depend on it.
- If an animal proves to carry a hidden coat colour (an offspring shows the
  recessive colour), its **Overview** tab says so.

### Automatic nicknames (breeding programme by default)
- Young animals of fortress-owned parents get a nickname: a **name from the
  name lists** (default) or a generation code such as **`G3 B4`** (generation
  3, litter B of this species, 4th young; eggs from one clutch count as one
  litter). Choose in the settings' **Names**
  tab, for all species or per species; see "Making a name pack" for your own
  lists. Only species ticked for the breeding programme in the herd
  book get nicknames; the setting also offers all animals or none.
- Nicknames you set yourself are never overwritten.
- Founders and bought animals get a name from the lists too (no generation
  code: they belong to no litter): at once when you tick their species in the
  herd book, and within a day when they arrive later. An animal whose nickname
  you remove does not get it back by itself.
- One click (**a**) names young animals born before the feature was switched
  on, and gives removed nicknames back.
- **Note:** DFHack's autobutcher never butchers named or nicknamed animals.
  If you use autobutcher, set nicknames to none. *Remove the mod's nicknames*
  (**x** in the settings) takes the mod's nicknames off again; your own
  nicknames stay. **a** brings them back.

### Breeding details: knowledge your fortress has to earn
Press **Ctrl+Shift+Z** on an animal's sheet, or click the button next to its
portrait. What you see depends on the best animal trainer **or** animal
caretaker among your living citizens:

| Best skill in the fortress | What the window shows |
|---|---|
| below Proficient | parents, generation, litter, inbreeding, and rough levels (*below avg*, *above avg*, ...) for the animal and both parents, the same tiers as the game's own description |
| **Proficient** | exact attribute values, plus both parents' values |
| **Expert** | heritable values and the genes, including hidden defects and prime genes. Press **g** to switch between gene bars and the gene pairs in their real order |

If that dwarf dies or leaves, the knowledge goes with them. You can also set
the window to *Always* (no skill needed) or *Off*, and hide the mental
attributes if you only care about the physical ones.

### Gene lab and races in the object testing arena
What would a breeding line be worth? Place animals in the game's object testing
arena, select one and open the breeding details. Nothing there is saved, and
fortresses are not affected.
- **Gene lab** (**l**): click the genes of an animal and it changes at once,
  attributes, size, metabolism and fat. Ready-made templates fit every species,
  and you can save your own.
- **Races** (**r**): up to eight animals on a course you click on the map, or a
  straight track or round course with one key. They really run, so Strength,
  Agility, Endurance and the species decide. With lap times, best times and a
  warning when the course is too long for a sprint.

| | |
|---|---|
| ![Gene lab](screenshots/v150/01_gene_lab.jpg) | ![Result of a race](screenshots/v150/03_race_result.jpg) |
| *Gene lab: every gene can be clicked* | *Result of a race over three laps* |

![Race in the arena](screenshots/v150/02_race.jpg)

What attributes, size and fat really do in fights and races was measured there:
see [research](research/README.md).

### One settings window
Press **Ctrl+Shift+B** anywhere in fortress mode. Seven tabs (General, Genes,
Body, Traits, Character, Names, Display); each option has a short explanation and is saved
with the fortress.

![Settings window](docs/img/11_settings_traits.jpg)

---

## Screenshots

| | |
|---|---|
| ![Attributes](screenshots/v130/01_breeding_details_attributes.jpg) | ![Pair planner](screenshots/v130/07_pair_planner.jpg) |
| *Expert keeper: one prime pair (gold), a single prime gene and a hidden defect (red)* | *Pair planner: both details side by side* |
| ![Breeding programme](screenshots/v130/06_breeding_programme.jpg) | ![Colour catalogue](screenshots/v130/09_colour_catalogue.jpg) |
| *Programme tab: pastures, roles and the grass estimate* | *Colour catalogue of the donkeys, very rare colours in purple* |
| ![Species](screenshots/v130/04_herd_book_species.jpg) | ![Offspring](screenshots/v130/10_offspring.jpg) |
| *Species tab: who can breed, animals against the cap* | *Offspring: all litters of an animal* |
| ![Family tree](screenshots/closeups/06_relations_family_tree_closeup.png) | ![Birth announcements](screenshots/07_birth_announcements.png) |
| *Vanilla Relations tab: parents, grandfather, half-siblings* | *Birth announcements* |

All screenshots are in [`screenshots/v130/`](screenshots/v130/). A presentation page is in [`docs/index.html`](docs/index.html).

> The screenshots come from a test fortress. Some test animals were given
> boosted genes on purpose to show every feature at once. Expressed prime
> genes are very rare in normal play.

---

## Installation

**Requirements:** Dwarf Fortress (Steam, itch.io or Classic) with **DFHack**. Tested with
DF 53.18 and DFHack 53.18-r1.

**Steam Workshop:** subscribe to the mod. DFHack picks up the script from the
subscribed mod in every world, existing saves included. You don't need to add
it to a world at world generation, with one exception: **hair, feathers and
scales** need new creature data, which the game only takes from mods that were
in the mod list when the world was created. If you want them, tick Bloodlines
there and keep the mod installed as long as you play that world.

**Manual install (itch.io, Classic):** download the zip from [DFFD](https://dffd.bay12games.com/file.php?id=17945) and copy the `bloodlines` folder into the `mods` folder of your
DF user data. On Windows that is `%AppData%\Bay 12 Games\Dwarf Fortress\mods`.

Then load a fortress. A green message tells you that Bloodlines is active, and
it switches itself on in every fortress. Press **Ctrl+Shift+B** for the
settings. Each fortress can switch it off there.

Animals that are already in an existing fortress are treated as founders.
Saves from Bloodlines 1.0 on are upgraded automatically.

---

## Tips for breeding

- Keep the best animals and cull the rest: open a species on the herd book's
  Animals tab, sort it by attributes, step through it in the details window
  and mark the weak ones for butchering with **Shift+B**.
- Keep male and female pastures a tile apart, or they mate across the border.
- It pays to bring fresh blood into your breeding.
- Train an animal caretaker or trainer early. At Proficient you see the numbers,
  at Expert the genes.
- Inbreeding can fix a rare prime gene in your line, but it also brings hidden
  defects to the surface.
- For war dogs, select for Strength and size first, then Kinesthetic sense,
  Endurance, Spatial sense, Willpower, Agility and Toughness. Don't breed them
  thin: heavier dogs win more fights, though fat ones run slower
  ([measured](research/README.md) in the arena). The details window lists
  the mental attributes in order of usefulness for animals. The lower ones
  have no known effect on animals.
- In a fight, three mental attributes count. Willpower reduces the effects of
  pain and exhaustion, and with Willpower and Endurance both above 1750 an
  animal no longer collapses from exhaustion. Kinesthetic sense and Spatial
  sense feed into the combat skills. Mental attributes are hidden by default;
  switch them on with **t** in the settings window.
- With 5 gene pairs, breeding a top dog from a single average pair takes about
  6 generations, roughly 9–12 in-game years.

---

## Console commands (optional)

Everything is in the settings window. For console users:

```
bloodlines                                status
bloodlines settings                       open the settings window
bloodlines herdbook                       open the herd book
bloodlines mode mendel|blend              inheritance mode
bloodlines defects on|off                 defect genes
bloodlines primegenes on|off              prime genes
bloodlines inbreeding off|mild|strong     extra inbreeding penalty
bloodlines nicknames all|programme|off|apply|prune|remove
                                          programme = only species in the breeding
                                          programme (default); apply = name earlier
                                          young now or give removed nicknames back,
                                          prune = remove them outside the programme,
                                          remove = remove all of the mod's nicknames
bloodlines details off|skill|always       breeding details window
bloodlines mental on|off                  mental attributes in the details window
bloodlines relations on|off               parents and young on the Relations tab
bloodlines eggs on|off                    forbid newly laid fertile eggs (default on)
bloodlines window                         breeding details of the selected animal
bloodlines info                           parents and values in the console
bloodlines list                           running pregnancies and their fathers
bloodlines race                           race window (object testing arena only)
bloodlines language [code]                language of the mod's texts
bloodlines uninstall                      take the mod's effects back before removing it
enable bloodlines / disable bloodlines    switch it on or off for this fortress
```

---

## Limitations

- Only animals are affected. Dwarves and other intelligent creatures are left
  alone for now.
- Horn length is not inherited. Coat and eye colours follow DF's own genetics
  (the colour catalogue shows them).
- Aquatic egg layers cannot breed: the game has them lay under water, where no
  nest box works.
- Young of wild animals breeding among themselves are tracked for inheritance
  but get no nickname.
- Animals born before the mod was enabled have no recorded parents.

## Making a name pack
Nicknames can come from name lists instead of generation codes (settings,
**Names** tab). Bloodlines brings its own lists; you can add more:
- **For yourself:** put text files into `dfhack-config/bloodlines/names/` in
  your Dwarf Fortress folder. They survive mod updates.
- **As a Workshop mod:** make a mod with a folder `bloodlines_names/` (an
  `info.txt` is all it needs besides the lists). Bloodlines finds every
  installed or active mod with that folder, also in existing worlds.

One file per species, named by its creature ID from the raws (`DOG.txt`,
`HORSE.txt`, `BIRD_CHICKEN.txt` …), and `ALL.txt` for every species. Anything
after a dot names the list, so one species can have several:
`HORSE.racehorses.txt`, `ALL.dwarven.txt`, `ALL.elven.txt`. Every file can be
switched on or off in the Names tab.

```
# Names for dogs
[male]
Bruno
Rex
[female]
Bella
[any]
Scout
```

A complete example is in [`namepacks/`](namepacks/): the name pack
"Legends of the Japanese Turf" as it is published on the Workshop.

Lines before the first section count as `[any]`; `#` starts a comment. Names
longer than 20 characters or with letters the game's font lacks are left out
(the Names tab says how many). All files switched on are merged, duplicates
removed. A species uses its own lists first, then the `ALL` lists; when every
name is taken, a name gets a number ("Bella II"). Besides the files, the Names
tab offers the legends of your world: first names of your civilisation's gods,
rulers and victorious generals, of heroes with many kills and of the world's
great beasts. After changing a file, press **r** (Reload
lists) in the Names tab. Note: DFHack's autobutcher never butchers named
animals.

## Translating

Included: English and German. Switch in the settings window (**l**) or with
`bloodlines language <code>`.

All texts of the mod are in one file:
[`strings_en.lua`](bloodlines/scripts_modinstalled/internal/bloodlines/strings_en.lua).
To translate, copy it to `strings_<code>.lua` (for example `strings_fr.lua`) in
the same folder, translate the texts on the right and keep the keys on the
left. The comments at the top of the file explain the rules. Missing texts
fall back to English, so a partial translation already works.

Dwarf Fortress draws text with the CP437 character set: Latin accents and
umlauts work, Cyrillic, Greek, Japanese or Chinese cannot be shown in game.

Translations are very welcome as a pull request or in an issue.

## Contributing

Bug reports, ideas and pull requests are welcome in the
[issues](https://github.com/Falk5T/bloodlines/issues).

- [ARCHITECTURE.md](ARCHITECTURE.md) explains how the mod works, the saved
  data format and the rules for changing it.
- [CHANGELOG.md](CHANGELOG.md) lists what changed in each version.
- [research](research/README.md) shows what attributes, size and fat do in fights
  and races, measured in the arena, with all data and scripts.
- Code and comments are in English; player-visible text goes into
  `strings_en.lua`.

## Uninstalling

1. In each fortress that used Bloodlines, type `bloodlines uninstall` in the
   DFHack console. It takes the fat modifiers off the animals' attributes,
   gives hairless animals their hair back and switches the mod off for this
   fortress. (Optional: `bloodlines nicknames remove` takes the mod's
   nicknames off.)
2. Save the game.
3. Unsubscribe or delete the mod folder.

Without step 1 the fat modifiers stay in the attributes for good, and
hairless animals stay hairless. Animals keep their size and bred attributes
either way, and the historical figures created for them stay in the world.

## License

MIT – see [LICENSE](LICENSE).
