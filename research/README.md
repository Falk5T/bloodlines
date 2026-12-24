# What attributes do for animals in Dwarf Fortress

Measured fights and races, Dwarf Fortress 53.18 with DFHack 53.18-r1, December 2026. By Falk5T, for the mod [Bloodlines](../README.md).

## Summary

Breeders in Dwarf Fortress can raise attributes far above the usual 1000. What does that buy? To find out, about 10,400 dog fights and 1,380 races were run in the object testing arena, with animals that differed in one thing only.

**In fights, higher values keep paying off, even beyond 2000.** A dog with 2700 in nine attributes won 93 % of its fights against a dog with 2000 in all of them.

**When running, it stops at about 2000.** Only Strength and Agility make an animal faster, and more than 2000 of them brings nothing measurable.

![Share of fights won per attribute](figures/fights.png)

- **Mass wins fights.** A dog 20 % larger won 89 % of its fights. Much of what Strength does comes from the muscle it adds.
- **Fat dogs win too:** 81 % against dogs of average fat. Thin dogs won only 16 %.
- **Recuperation and Disease resistance showed no effect in a fight.**
- **War training showed no effect either:** 53 % in 483 fights, which is within chance.

![Sprint times of nine species](figures/species.png)

- **Every species has its own speed.** Attributes only shift it. An average cheetah is as fast as the best-bred dog.
- **The best animals to breed for races are sheep, dralthas, dogs and pigs.** They gain the most, about 37 to 41 %. Horses and reindeer gain about 22 % and cheetahs hardly anything, probably because they already run close to the fastest pace possible.
- **Elk birds sprint well but collapse** after about 470 ticks. Horses, dogs and dralthas kept going for the full 1,200.
- **Horses, sheep and dralthas stroll.** Many herd animals carry the game's `MEANDERER` tag and keep stopping on the way. Without switching it off, horses needed about 1,500 to 1,900 ticks for a track they can run in 62.

## For breeders

| You want | Breed for | Not worth it |
|---|---|---|
| Fighters | Strength and size first, then Kinesthetic sense, Endurance, Spatial sense, Agility and Willpower. Go as high as you can. | Low body fat |
| Short races | Strength and Agility up to about 2000 | Anything above 2000, Willpower, the senses, size |
| Long races | The same, plus Endurance up to about 2000 | Willpower |

Recuperation and Disease resistance are not useless: they matter after a fight, for wounds and infections. This study did not measure that.

---

## How it was measured

**Place.** The object testing arena. Fights and species races used the flat map of 48 x 48 tiles, with walls added by script. Bloodlines was installed, but changes no animal in the arena by itself.

**Animals.** Placed as tame adult males. A script then set every value: all attributes 1000, fat 50 % of the maximum and the body size of the species, for the fights also the same age. Only the tested factor was changed. 1000 is the median of Strength and Agility for all nine species tested.

**Muscle mass.** Strength adds body mass in the game. Measured on seven dogs with a frame of 3,000 cm³, the mass is about

> 2091 + 0.784 x Strength + 0.000488 x fat (fat runs from 0 to 1,000,000)

The tests set the mass by this formula, scaled to the species, because the game itself only updates it now and then.

**Numbers.** Fights: share of wins without draws, with a 95 % Wilson range. Because 42 conditions were tested, "effect" below means that an exact test against 50 % stays under p = 0.05 after Holm's correction. Races: medians, because a few runs contain a pause of roughly 80 to 100 ticks. Ranges of the gains come from 10,000 bootstrap samples.

## Experiment 1: fights

10,406 fights, one dog against one dog, each pair in its own cell of 3 x 3 tiles. New dogs for every fight. The conditions came in random order, and so did the side on which the changed dog stood. A fight ended with a death. In about half of the fights both dogs were trained for war; the tables add both halves together. 258 fights (2.5 %) had no single winner and are left out. A first trial of 20 fights is not in the data.

### Attributes

Share of fights won by the dog with the higher value, with the 95 % range.

| Attribute | 2000 v 1000 | 2700 v 2000 | 5000 v 2000 |
|---|---|---|---|
| Strength, with its muscle mass | 93 % (89–96) | 92 % (88–95) | 96 % (92–97) |
| Strength without the muscle mass | 81 % (75–86) | 59 % (52–65) * | 86 % (82–90) |
| Kinesthetic sense | 85 % (80–89) | 64 % (58–70) | 94 % (90–97) |
| Endurance | 74 % (68–79) | 68 % (62–74) | 88 % (83–91) |
| Willpower | 73 % (68–79) | 61 % (54–67) | 81 % (75–86) |
| Spatial sense | 73 % (67–78) | 64 % (57–70) | 86 % (81–90) |
| Agility | 69 % (63–75) | 64 % (57–69) | 84 % (78–88) |
| Toughness | 63 % (57–69) | 57 % (50–63) * | 84 % (78–88) |
| Recuperation | 50 % (44–56) * | 49 % (43–56) * | 45 % (39–51) * |
| Disease resistance | 46 % (40–53) * | 47 % (41–53) * | 53 % (47–59) * |
| All nine together | 98 % (95–99) | 93 % (89–96) | 100 % (98–100) |

\* no effect shown. For Toughness and for Strength without muscle, the step from 2000 to 2700 is probably just too small for this number of fights, since 5000 has a clear effect.

In Bloodlines, 2700 is about what an animal reaches with prime gene pairs, and 5000 is the highest value the game allows.

### Everything else

| Comparison | Won by the first | 95 % range |
|---|---|---|
| Two equal dogs (control) | 54 % * | 48–60 |
| Size 1.2 against 1 | 89 % | 84–92 |
| Size 1.6 against 1 | 94 % | 91–97 |
| Size 0.59 against 1 | 10 % | 7–15 |
| Fat 100 % against 50 % | 81 % | 75–85 |
| Fat 5 % against 50 % | 16 % | 11–21 |
| Fat 100 % with the penalty of Bloodlines, against 50 % | 65 % | 59–71 |
| The ten other mental attributes at 5000 against 1000 | 57 % * | 50–63 |
| War dog against untrained dog | 53 % * | 48–57 |

- 0.59 and 1.6 are about the smallest and largest size Bloodlines can breed.
- Bloodlines makes very fat animals slower (Agility -30 %, Endurance -20 %). They still win more often than not.
- The fat test includes the mass that fat adds. It cannot tell whether the mass or the padding helps.

**About war dogs.** The wiki says that war dogs [do more damage](https://dwarffortresswiki.org/index.php/Dog), and marks the same claim about [war animals](https://dwarffortresswiki.org/index.php/War_animal) as in need of verification. This test found no advantage. But the dogs were made war dogs by script, by setting the profession the game uses for them. Dogs trained by an animal trainer in a fortress were not tested.

## Experiment 2: speed of the species

1,220 runs over 42 tiles in a straight line. Every animal ran alone in its own walled lane, so that nothing could distract it. Each condition was run 10 times as a sprint and 10 times at the normal gait. `MEANDERER` was switched off for these runs. The times with it in the summary come from trial runs that are not in the data.

### Sprint

Median ticks for 42 tiles. Fewer is faster.

| Species | 100 | 1000 | 2000 | Gain from 1000 to 2000 | 95 % range |
|---|---|---|---|---|---|
| Cheetah | 61.5 | 53 | 49.5 | 7 % | 3–15 |
| Reindeer | 79.5 | 61 | 50 | 22 % | 13–26 |
| Horse | 77 | 62 | 50.5 | 23 % | 16–29 |
| Dog | 93.5 | 74.5 | 54 | 38 % | 31–44 |
| Water buffalo | 115 | 91 | 68 | 34 % | 29–38 |
| Elk bird | 169 | 134.5 | 100 | 34 % | 31–39 |
| Draltha | 169.5 | 137 | 99 | 38 % | 32–44 |
| Sheep | 198 | 156 | 111 | 41 % | 37–41 |
| Pig | 279.5 | 221.5 | 161.5 | 37 % | 33–49 |

The columns 100, 1000 and 2000 are the values of both Strength and Agility.

![Gain per species](figures/gain.png)

**Which species is the most interesting to race?** Sheep gain the most in percent. But the ranges of sheep, draltha, dog and pig overlap, so there is no clear winner among the four. Counted in ticks the pig gains the most, 60 ticks over 42 tiles, simply because it is the slowest. Dogs combine a large gain with real speed.

**Why do fast species gain less?** At the normal gait they do not: there all species except the elk bird gain 33 to 39 %. In the sprint, the fastest animals all end up at about 1.2 ticks per tile. That looks like a limit close to one tile per tick, plus the time to get up to speed. This is an interpretation, not something the test proves.

**More than 2000.** Dog, horse, elk bird and draltha were also tested at 2700: 55, 51.5, 102.5 and 100.5 ticks. That is no faster than at 2000.

### Normal gait

| Species | 100 | 1000 | 2000 |
|---|---|---|---|
| Cheetah | 146 | 118 | 85 |
| Horse | 184.5 | 147.5 | 111 |
| Reindeer | 183.5 | 148.5 | 106.5 |
| Dog | 220 | 175.5 | 126.5 |
| Water buffalo | 273 | 213.5 | 158.5 |
| Draltha | 345 | 276 | 202.5 |
| Sheep | 358 | 283 | 208 |
| Elk bird | 378 | 378 | 378 |
| Pig | 548 | 441 | 319 |

Elk birds always walk at the same speed. Their normal gait has no link to Strength or Agility in the game's data, only their faster gaits do.

### Where the differences come from

The game's data gives every species its own gaits ([data/gaits.csv](data/gaits.csv)). The lower the number, the faster the gait: the sprint of a cheetah is 100, of a horse 125, of a dog 149, of elk bird and draltha 293, of a pig 488. The measured order follows these numbers.

The sprint of an elk bird also costs ten times as much energy as that of the horse, dog and draltha (50 instead of 5).

### Mass

![Sprint time by body mass](figures/mass.png)

Only the mass was changed here, all attributes stayed at 1000. Median ticks, sprint / normal gait:

| Mass, times the frame | Dog | Horse |
|---|---|---|
| 0.3 | 62.5 / 149 | 53 / 123 |
| 0.5 | 62.5 / 149.5 | 52.5 / 122.5 |
| 0.7 | 69.5 / 161.5 | 56.5 / 137 |
| 0.85 | 72 / 170 | 59.5 / 140.5 |
| 1.04 (usual) | 74.5 / 175.5 | 62 / 147.5 |
| 1.2 | 76.5 / 178 | 64 / 148.5 |
| 1.5 | 78 / 183.5 | 63 / 153.5 |
| 2 | 81 / 186 | 68 / 160 |
| 3 | 82.5 / 192 | 67.5 / 160.5 |

- **An animal that is light for its frame is faster**, by about 15 % at half its usual mass. Less than that brings nothing more.
- **Size itself does not matter.** A horse with the size of a dog needed 64 ticks, a normal one 62. A dog with the size of a horse needed 73.5, a normal one 74.5.
- **Breeding cannot use this.** By the formula above, an animal without any fat or Strength still has 0.7 times its frame, and the missing Strength costs more than the low mass gains. No fat or full fat instead of 50 % changed the sprint by about 3 % at most, and at Strength and Agility 2000 it made no difference.

## Experiment 3: long sprints

160 runs, sprinting back and forth for 1,200 ticks, 10 runs per condition. Mean tiles covered.

| Species | average | Endurance 100 | Endurance 2000 | Strength, Agility and Endurance 2000 |
|---|---|---|---|---|
| Horse | 746 | 487 | 804 | 966 |
| Dog | 636 | 417 | 669 | 877 |
| Draltha | 345 | 248 | 366 | 500 |
| Elk bird | 155 | 108 | 216 | 217 |

- With Endurance 2000 horses, dogs and dralthas hardly tire at all: exhaustion stayed near 10, against more than 2,000 on average animals.
- With Endurance 100 every animal collapsed, horses, dogs and dralthas after about 960 ticks.
- Elk birds collapsed in every run. With Endurance 2000 they lasted about 690 instead of 470 ticks. With high Strength and Agility on top they were faster but dropped sooner, and covered the same distance.
- Some of the other animals were on the ground for a moment as well. Their distance shows that they went on.

## Experiment 4: every attribute, running

An earlier test with a single dog on 46 tiles of the larger default arena, 3 to 24 runs per condition. **Only the averages were kept**, so there is no data file. Differences under about 5 % are noise here.

| Changed | Sprint | Normal gait |
|---|---|---|
| nothing | 78 | 189 |
| Strength 100 / 2000 / 5000 | 86 / 66 / 66 | 215 / 164 / 163 |
| Agility 100 / 2000 / 5000 | 88 / 68 / 64 | 219 / 160 / 162 |
| both 100 / 2000 / 5000 | 103 / 56 / 55 | 248 / 133 / 132 |
| Strength 2000 / 5000 with the muscle mass it adds | 67 / 75 | 166 / 176 |
| each of the 17 other attributes at 100 and at 5000 | 73 to 81 | 188 to 191 |

- Strength and Agility help about equally, and they add up.
- With its muscle mass, a Strength of 5000 is slower than 2000.
- Willpower did not help in long sprints either: between 100 and 5000 the distance changed by 4 % or less.

## Limits

- **Fights:** one against one, dogs only, without skills or armor. Groups, other opponents and wounds that heal or get infected may give other results.
- **Races:** 10 runs per condition. Differences under about 5 % should not be trusted.
- **"2000" is not a sharp border.** Only 1000, 2000, 2700 and 5000 were compared here; the first dog also ran with 1500 and 3000.
- **Fights without a winner:** seven fights ended with both dogs dead, the others were stopped. A round ended after 1,200 ticks (3,000 in the first few rounds), or from 700 ticks on when six or fewer pairs were left. Pillars that belong to the arena stood in a few cells and probably separated some of the pairs.
- **Body mass did not always stay as set.** In 165 of the 1,220 short runs the game recalculated it during the run. Leaving those out changes no median by more than 2 %. In the long sprints this happened in most runs, so there the mass varies between animals.
- Tame animals in a fortress were not raced. `MEANDERER` belongs to the species, so switching it off affects all animals of that species until it is switched back on.

## Data and scripts

| File | Content |
|---|---|
| [data/fights.csv](data/fights.csv) | one line per fight: condition, war training of both dogs, winner, duration, wounds and remaining blood in % |
| [data/races_42_tiles.csv](data/races_42_tiles.csv) | one line per run of experiment 2 |
| [data/races_1200_ticks.csv](data/races_1200_ticks.csv) | one line per run of experiment 3 |
| [data/gaits.csv](data/gaits.csv) | gaits of the nine species as the game loads them |
| [scripts/bl_fight.lua](scripts/bl_fight.lua) | runs the fights |
| [scripts/bl_race2.lua](scripts/bl_race2.lua) | runs experiments 2 and 3 |
| [scripts/bl_race_lab.lua](scripts/bl_race_lab.lua) | runs experiment 4 |
| [scripts/analyse.py](scripts/analyse.py) | works out all tables and figures of experiments 1 to 3 from the data |

In `fights.csv`, "first" is the dog named first in the condition. In the condition "war dog v dog" only the first dog was trained, although the column says "normal".

**To repeat it:** copy the Lua scripts into `dfhack-config/scripts`, open the object testing arena with the flat map of 48 x 48 tiles, and run `bl_fight 200`, `bl_race2 short 10` or `bl_race2 long 10` in the DFHack console. The results land in the Dwarf Fortress folder; their conditions have shorter names than in the files here. The scripts place animals by simulated mouse clicks, whose positions fit a window of 2548 x 1584 pixels. They also rebuild the arena, so use a fresh one.
