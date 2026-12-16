# Bloodlines – Animal Breeding & Genetics for Dwarf Fortress

*A DFHack mod that turns animal husbandry into real selective breeding.*

In vanilla Dwarf Fortress a newborn animal gets random attributes, and the game
forgets who its father was. **[Bloodlines](https://falk5t.github.io/bloodlines/)** records every mating, passes
attributes on from both parents through gene pairs, and lets you breed
stronger, tougher and braver animals generation by generation. Watch out for
hidden defects along the way.

After you install it you play through the normal game interface. Two hotkeys
cover everything, and the DFHack console is optional.

> **Honest note: this mod is vibe-coded.** I described what I wanted, made the
> design decisions and tested everything in game. The code, the texts and the
> presentation page were written by an AI assistant (Claude). It works in my
> tests, but expect rough edges, and please report bugs in the issues.

![Breeding details window](screenshots/closeups/01_breeding_details_genes_closeup.png)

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
- Young animals of fortress-owned parents get a nickname such as **`G3 B4`**:
  generation 3, litter B of this species, 4th young. Eggs from one clutch
  count as one litter.
- By default only species you ticked for your breeding programme in the herd
  book get nicknames; the setting also offers all animals or none.
- Nicknames you set yourself are never overwritten.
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

### One settings window
Press **Ctrl+Shift+B** anywhere in fortress mode. Each option has a short
explanation and is saved with the fortress.

![Settings window](screenshots/closeups/04_settings_window_closeup.png)

---

## Screenshots

| | |
|---|---|
| ![Genes visible with an Expert keeper](screenshots/closeups/01_breeding_details_genes_closeup.png) | ![Gene pairs view](screenshots/closeups/08_breeding_details_pairs_closeup.png) |
| *Expert keeper, gene bars: good pairs as squares, single good genes as dashes, an expressed prime pair (gold)* | *The same animal with **g**: the gene pairs in their real order* |
| ![Values only with a Proficient keeper](screenshots/closeups/02_breeding_details_values_only_closeup.png) | ![Language choice](screenshots/closeups/09_language_choice_closeup.png) |
| *Proficient: exact values, no genes* | *Settings with the language choice (**l**)* |
| ![Levels only](screenshots/closeups/03_breeding_details_locked_closeup.png) | ![Family tree](screenshots/closeups/06_relations_family_tree_closeup.png) |
| *No skilled keeper yet: rough levels only* | *Vanilla Relations tab: parents, grandfather, half-siblings* |
| ![Nicknames](screenshots/closeups/05_nicknames_pet_list_closeup.png) | ![Birth announcements](screenshots/07_birth_announcements.png) |
| *Nicknames in the pet list* | *Birth announcements* |

Full 4K screenshots are in [`screenshots/`](screenshots/). A presentation page is in [`docs/index.html`](docs/index.html).

> The screenshots come from a test fortress. Some test animals were given
> boosted genes on purpose to show every feature at once. Expressed prime
> genes are very rare in normal play.

---

## Installation

**Requirements:** Dwarf Fortress (Steam, itch.io or Classic) with **DFHack**. Tested with
DF 53.17 and DFHack 53.17-r1.

**Steam Workshop:** subscribe to the mod. DFHack picks up the script from the
subscribed mod in every world, existing saves included. You don't need to add
it to a world at world generation.

**Manual install (itch.io, Classic):** download the zip from [DFFD](https://dffd.bay12games.com/file.php?id=17945) and copy the `bloodlines` folder into the `mods` folder of your
DF user data. On Windows that is `%AppData%\Bay 12 Games\Dwarf Fortress\mods`.

Then load a fortress. A green message tells you that Bloodlines is active, and
it switches itself on in every fortress. Press **Ctrl+Shift+B** for the
settings. Each fortress can switch it off there.

Animals that are already in an existing fortress are treated as founders.

---

## Tips for breeding

- Keep the best animals and cull the rest. The nickname tells you the
  generation and litter at a glance.
- Train an animal caretaker or trainer early. At Proficient you see the numbers,
  at Expert the genes.
- Inbreeding can fix a rare prime gene in your line, but it also brings hidden
  defects to the surface.
- For war dogs, select for Strength, Toughness, Agility, Endurance and
  **Willpower**, then Kinesthetic and Spatial sense. The details window lists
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
bloodlines language [code]                language of the mod's texts
bloodlines uninstall                      take the mod's effects back before removing it
enable bloodlines / disable bloodlines    switch it on or off for this fortress
```

---

## Limitations

- Only animals are affected. Dwarves and other intelligent creatures are left
  alone for now.
- Body size and horn length are not inherited yet. Coat and eye colours follow
  DF's own genetics.
- Young of wild animals breeding among themselves are tracked for inheritance
  but get no nickname.
- Animals born before the mod was enabled have no recorded parents.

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
