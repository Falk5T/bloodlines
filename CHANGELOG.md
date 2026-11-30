# Changelog

All notable changes to Bloodlines. Every entry says whether existing saves are
affected.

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
