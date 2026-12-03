# Changelog

All notable changes to Bloodlines. Every entry says whether existing saves are
affected.

## 1.2.4 – 2026-12-03

**Existing saves:** fully compatible.

### Changed
- **Removing nicknames can be undone:** *Name earlier young now* (key **a**,
  or `bloodlines nicknames apply`) now also gives young their nickname back
  after *Remove the mod's nicknames*. Litter and number are kept, so each
  animal gets exactly its old nickname. Nicknames you gave yourself are never
  changed.

## 1.2.3 – 2026-12-03

**Existing saves:** fully compatible. Nicknames given so far stay until you
remove them.

### Changed
- **Nicknames are off by default.** DFHack's autobutcher never butchers named
  or nicknamed animals, so with nicknames on, bred young were safe from it.
  Fortresses that never changed this setting no longer name new young after
  the update; switch nicknames on with **n** if you want them. The setting's
  help text now mentions autobutcher. Thanks to Order on the Workshop for the
  report.

### Added
- **Remove the mod's nicknames** (key **x** in the settings window, or
  `bloodlines nicknames remove`): takes the nicknames like "G3 B4" off the
  recorded young, so autobutcher can take them again. Nicknames you gave
  yourself stay.

## 1.2.2 – 2026-12-02

**Existing saves:** fully compatible. Older versions show the new father
method as `gene_multi`.

### Added
- **Relations tab** setting (key **r**, or `bloodlines relations on|off`, on
  by default): turns off registering bred animals as historical figures for
  the game's Relations tab. DFHack has no official function for this, so the
  mod builds these records itself; the setting is there in case a future DF
  update causes problems with it.

### Changed
- **More reliable father detection** (suggestions by rome of oxtrot):
  - Only males whose caste matches the one the game stored at mating are
    considered.
  - If several males have exactly the same genes, the closest of them is
    taken as before, but the father is marked *genes, several males match*
    instead of being shown as a sure match.
  - If a pregnant mother is covered again, the game replaces the father's
    genes. The mod now notices this and records the new father.

### Fixed
- Animal names in console output (`bloodlines info`, `bloodlines list`,
  warnings) now go through `dfhack.df2console`, as DFHack requires. Names with
  accents could show garbled characters where the console uses UTF-8 (on
  Windows nothing changes).

## 1.2.1 – 2026-12-01

**Existing saves:** not affected once they have been saved and reloaded.
Please update anyway.

### Fixed
- The historical figures created for the family tree were given a wrong
  internal memory slot (`pool_id`). If the game recycled such a record in the
  same session, it could free or overwrite the wrong object and corrupt
  memory. The value is not stored in the save, so a save and reload cleared
  it. Thanks to rome of oxtrot for spotting this.

## 1.2.0 – 2026-12-01

**Existing saves:** fully compatible. New settings are saved with the
fortress; older versions ignore them.

### Added
- **German translation**, and a **language choice** in the settings window:
  **l** opens a list of all languages, each with its own key (or
  `bloodlines language de|en`). The language applies to all fortresses.
  Attribute names and skill levels stay English, as the game shows them.
- **Mental attributes are optional** in the breeding details window (setting
  *Mental attributes*, key **t**, or `bloodlines mental on|off`). They are
  **off by default**: for animals they hardly matter in the game, and the
  window gets much shorter. Birth announcements then only mention physical
  traits. Mental attributes are inherited either way. *Fortresses that never
  changed this setting will no longer show them after the update; switch
  them on with t if you want them.*
- **Gene pairs view.** Press **g** in the breeding details window to switch
  between the gene bars and the gene pairs in their real order, with the gene
  from the mother on the left and the one from the father on the right. This
  shows which genes a parent passes on for sure and whether two carriers have
  their defect or prime genes in the same pair. The choice is remembered for
  all fortresses.
- **Back button** in the breeding details window: after *Show mother* or
  *Show father*, **b** returns to the animal shown before, step by step.
- **Where the parents are.** Parents that died are marked *(deceased)*,
  parents that are alive but no longer on the map (sold, traded, released)
  *(left the fort)*, in the details window and on the Relations tab. Show
  mother/father are greyed out when there is no parent to show.

### Fixed
- The breeding details window showed an inbreeding penalty (*fitness −20%*)
  based on the current setting, also for animals born while the penalty was
  off. It now shows the penalty that was actually applied at birth. Young
  recorded before this version show none, because it was not recorded then.

### Changed
- The gene bars now tell pairs from single genes: good gene pairs are shown
  as squares, good genes whose partner is weak follow as dashes. Before,
  two good genes from different pairs looked like a pair.
- Expressed defect and prime pairs are shown as two red or yellow squares
  instead of one wide block, in line with all other genes.
- The legend and the texts of the breeding details window were reworded to
  be easier to understand. A new line explains that each parent passes on
  one of its two genes per pair at random (50/50).

## 1.1.0 – 2026-11-30

**Existing saves:** fully compatible. Your fortresses keep all fathers, genes,
litters and settings. Version 1.0.2 can still read data written by 1.1.0, so
you can go back if something goes wrong.

### Added
- **Levels without a skilled keeper.** The breeding details window now also
  shows rough levels (*below avg*, *above avg*, ...) for the animal and both
  parents when nobody in the fortress is a Proficient animal trainer or
  caretaker. These are the same tiers the game uses in its own description of
  the animal ("agile", "rarely sick"), so nothing is given away. Exact values
  still need a Proficient keeper, genes an Expert one.
- **Translations.** Every text of the mod now lives in one file per language
  (`scripts_modinstalled/internal/bloodlines/strings_en.lua`). Switch with
  `bloodlines language <code>`. Only English is included so far; see
  "Translating" in the README if you want to help.
- **Safer loading.** If the saved data of a fortress cannot be read, a copy is
  kept before anything is written, instead of being overwritten.
- The saved data now records its format version, so future updates can convert
  it reliably.

### Changed
- The code was cleaned up and is now entirely in English, with a developer
  guide in `ARCHITECTURE.md`. The behaviour in game is unchanged.
- The overlays have new names in DFHack's overlay list: `bloodlines.parents`,
  `bloodlines.hidden_colors` and `bloodlines.details_button`. If you had moved
  or switched off one of them, it is back in its default place.
- Help texts in the settings window and the gene legend in the details window
  wrap automatically.

### Fixed
- After opening the breeding details window with the mouse, Esc no longer
  closed it and opened the game's options menu instead. The settings window
  had the same problem after clicking outside of it.
- The inbreeding percentage in the details window used the system's decimal
  separator (for example "25,0%" on German Windows). It now always uses the
  decimal point of the chosen language.
- `bloodlines info` showed "?" for parents who are gone instead of their names,
  and did not count prime genes as strong.

### Removed
- Old command spellings from the development versions: `bloodlines liste`,
  `bloodlines supergenes` and `bloodlines inbreeding defects`. Use `list`,
  `primegenes` and `defects`.

## 1.0.2 – 2026-11-28

**Existing saves:** fortresses whose Bloodlines data had become unreadable are
repaired automatically when loaded.

### Fixed
- On systems with a decimal comma (for example German Windows) the saved data
  could become unreadable. Numbers are now always saved as whole numbers.
- Founders show their genes in the details window right away, not only after
  their first mating.

## 1.0.1 – 2026-11-28

### Added
- The breeding details window shows the sex of the animal (and "gelded").

## 1.0.0 – 2026-11-28

First release.
