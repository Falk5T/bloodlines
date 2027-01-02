# Changelog

All notable changes to Bloodlines. Every entry says whether existing saves are
affected.

## Unreleased

Existing saves work. Animals keep everything they had, except their character:
it is made up anew once, see below.

### Added
- **Character is inherited.** Dwarf Fortress gives every animal a personality
  like a dwarf's, but rolls it anew for each one, whatever the parents are like.
  Now five traits are passed on through gene pairs: courage, nerves,
  sociability, drive and grit. A bit more than half comes from the parents, the
  rest is chance. They are on the new Character page of the breeding details
  (words for everyone, numbers from a Proficient, genes from an Expert keeper).
  Courage and nerves matter most: in tests in the arena with fear switched on
  they decided whether an animal fled or fought. The other 40 facets of the
  personality are passed on as well; nothing is known that they do for animals,
  so they are only shown with the setting "All character facets"
  (off by default).
- **Animals have the nature of their species.** Hunters and meat eaters are
  mostly brave with strong nerves, prey is mostly timid and nervous, cattle,
  geese or elephants are in between. A brave horse is rare, about one in four
  is braver than average. This also goes for wild animals and those of traders
  and enemies; the setting "Nature of wild animals" (Character) switches that off.
- **Childhood and foster mothers.** A young animal learns courage, nerves and
  sociability from the mother it grows up with: a whole childhood on her pasture
  moves it half of the way to her, for better or worse, once it is grown up.
  This is not in the genes, so every generation has to grow up well again. If its
  mother is gone, it looks for her for a week, then takes a foster mother: a
  female of its kind on the same pasture that gave birth in the last half year.
  So the foal of a nervous champion can grow up with a calm mare. Mammals, birds,
  crocodiles and dinosaurs raise their young; turtles, snakes, fish and insects
  grow up alone. The Character page shows who raises a young animal and what it
  has learned.
- **Hair, feathers and scales are inherited.** Animals get a curl, length and
  density of their hair or feathers and a spacing, thickness and breadth of their
  scales, all passed on through gene pairs. The game describes them by itself
  ("Her long dense coat is curly"). Long hair is recessive, curly genes are rare
  outside of sheep, alpacas and llamas, and a rare gene makes scales small or
  leaves nearly none. There are no prime or defect genes here. The values are on
  the Traits page. This works in every world, existing ones included, and for
  animals of other mods: the game's creature files are not changed, the mod adds
  the values in memory. Without the mod the game simply drops them.
- **Wool from other animals.** Hair that is curly, dense and long keeps growing
  and can be shorn, spun and woven: dog wool. Once a species has given some, its
  hair is called wool in your fortress. How much depends on the size, one
  thread from a cat, about five from a dog, seven from a sheep. Breeding such a
  dog takes a while. Prime and defect pairs of the wool genes now also make the
  fleece of sheep, llamas and alpacas denser or thinner.
- New tab Character in the settings window.
- New setting "Hair, feathers, scales" on the tab Body (before: Size), on by
  default.
- **The rooster stands his ground.** In 23 species one sex is braver: roosters,
  silverbacks and male snowy owls, female hyenas much, stallions, ganders, male
  wolves, llamas, guineafowl and others a bit, and female eagles. Both sexes
  carry the same genes, only one shows more of them, so a hen passes her courage
  on to her sons. It comes when the animal is grown up.
- **Mothers defend their young.** A mother with young by her side is braver until
  they are grown up or gone, foster mothers too: cows, sows, grizzly bears,
  elephants, hens or geese much, most others a bit. Rabbits, hares and black
  bears are not, as in real life. The young do not learn this from her. The
  setting "Brave sexes, mothers" (Character) switches both off.
- In existing fortresses all animals get their character once by these rules,
  young ones from their parents.
- **Other mods can add rows to the Traits page of the breeding details.** For
  mod makers; how it works is in ARCHITECTURE.md. Without such a mod nothing
  changes.

## 1.5.1 – 2026-12-26

Real chance for every birth, and names for all animals of your breeding
programme. Existing saves work as before; nothing in them has to be repaired.
Within a game day, founders and bought animals without a nickname get one if
their species is ticked in the herd book.

### Changed
- **All animals of the breeding programme get a nickname, not only the young.**
  Tick a species in the herd book, and its founders, bought animals and earlier
  young without a nickname are named at once. Animals of a ticked species that
  you buy or tame later are named within a day. Before, they had to wait for
  "Name earlier young now" in the settings. Nicknames you gave stay, and an
  animal whose nickname you remove does not get it back by itself. This needs
  nicknames switched on (they are by default) and the name style "name list";
  with generation codes, founders and bought animals still get none, because
  they belong to no litter. Remember that DFHack's autobutcher never butchers
  animals with a nickname.

### Fixed
- **The same random numbers after every start of the game.** Inheritance,
  mutations, litter and clutch sizes, the chance to mate and the names from the
  lists all depend on random numbers. The mod took them from a source that
  nobody gave a starting value, so after every start of Dwarf Fortress it drew
  the same series again: the first births of a session could turn out the same
  way each time, also after loading a save again. The chances themselves were
  right over a longer time. Now every start draws different numbers. Measured
  on Windows; other systems were probably affected too.
- **Broken frames in the herd book after loading a second save.** Without a
  restart of the game in between, the frames and bars behind the rows of the
  herd book's lists could show wrong pieces of graphics, with lines across the
  text. The mod had kept the numbers of the pictures from the first save.

## 1.5.0 – 2026-12-24

Grazers bred for Recuperation no longer lose the fat their genes give them,
and the object testing arena becomes a place to try out what breeding is worth:
a gene lab and races. Existing saves work as before.

### Added
- **Gene lab in the object testing arena:** the breeding details window has a
  button "Gene lab" there (key l). Set every gene of an animal to weak, strong,
  prime or defect by clicking it, for the attributes, the size and the
  metabolism, and set its fat. The animal changes at once, so you can see what
  a breeding line would be worth in a fight. Only in the arena; the animals are
  not saved.
- **Templates for the gene lab:** a list of ready-made sets of genes (giant,
  tank, sprinter and more) that fit every species. Apply one to an animal or to
  all of its species, save an animal as a new template, change, rename and
  remove them. The list is kept for the next arena in
  `dfhack-config/bloodlines/lab_templates.json`.
- **Races in the object testing arena:** button "Race" in the breeding details
  window (key r), or `bloodlines race`. Choose up to eight animals, lay a
  course by clicking points on the map (or take a straight track or a round
  course with one key), once or for up to 99 laps, and start. The animals really run, so
  Strength, Agility, Endurance and the species decide. The window shows the
  order while they run, with the camera on the leader or on the animal you
  choose in the list, then the times, the gaps, the speed, the best time of
  every animal on this course and its time for every point or lap. If the
  course is too long for a sprint, the window marks the runners that will get
  slow (yellow) or fall down from exhaustion (red). Key m closes the other
  windows and shrinks this one to the essentials. During a race the
  animals do not attack each other, and herd animals do not stop to stroll;
  afterwards they stand where they were.

### Fixed
- **Error in the object testing arena:** the mod tried to save there, which is
  not possible, printed an error and switched itself off. The breeding details
  window now works in the arena and shows everything; nothing is saved, and
  the mod changes no animal there by itself.
- **Grazers bred for Recuperation were thin and counted as underfed.** The game
  burns the fat of grazers, faster the higher their Recuperation is, and the
  mod could not keep up. Such animals lost up to a quarter of the
  Recuperation and Disease resistance they were bred for, and slow metabolism
  genes hardly made a grazer fat. A grazer that has enough to eat now keeps
  its fat up to its natural level; what it has above that goes faster with
  high Recuperation. Existing animals put the missing fat back on over the
  next months, and the penalties fade.

## 1.4.2 – 2026-12-22

Fixes names with special characters and removes most of the stutter. Existing
saves are converted when they load.

### Fixed
- **Names with special characters were damaged in the saved data.** Text of
  the game (an animal's name like "Nunùr", a note you typed) was saved in the
  game's own character set, and the save file turned every special character
  and the letter after it into one wrong sign. A parent that had left the map
  showed a broken name, and the mod no longer recognised a founder's name as
  its own (so "new names" and "remove nicknames" skipped that animal). A text
  that *ended* in a special character could make the whole Bloodlines data of
  a fortress unreadable at the next load. Text is now saved as UTF-8. Names
  already damaged are put right when the fortress loads, wherever the animal
  is still on the map; names of animals that are gone stay as they are.
  Older versions of the mod can still read the data, but show such names with
  wrong characters.

### Changed
- **Less stutter.** The mod's data is saved much faster: only the animals
  that changed are written anew, and once per event instead of once per
  young. Measured in a large fortress (1,300 units, 930 recorded young): a
  birth froze the game for about 400 ms before and for at most 44 ms now (a
  litter of three). The daily update runs in three small parts instead of
  one. The mod's share of the running game fell from 2.7 % to 0.8 %. The herd
  book draws about twice as fast.
- New pregnancies are noticed within 100 ticks instead of 25. Births and
  hatchings are still seen within 25 ticks.
- The position of a birth announcement follows its animal five times a
  second instead of every other frame, and not at all while the game is
  paused.
- For modders: the code is split into nine files under
  `internal/bloodlines/`, and the unit tests are in the repository.

## 1.4.1 – 2026-12-21

Small fixes for 1.4.0. Saves are not affected.

### Fixed
- The settings window and `bloodlines status` showed version 1.3.0.
- Names tab: the heading above the list and the line of the world legends
  were cut off.

## 1.4.0 – 2026-12-21

Real names for your animals. Existing saves are compatible; the nickname
style switches to name lists (see Changed).

### Added
- **Name lists for nicknames:** animals can now get real names instead of
  generation codes like "G3 B4". Bloodlines brings two lists for every species
  (real dwarven names from the game's language, and old Germanic and Nordic
  ones) plus legendary racehorses for horses and famous breeding dogs for dogs.
  Each species uses its own list first, then the ones for all species; when
  every name is taken, a name gets a number ("Bella II"). Names stay unique
  within a species, so pedigrees stay readable. With name lists, founders and
  animals brought in get a name too.
- **Legends of your world as names:** the first names of the figures your
  civilisation knows - its gods, its rulers past and present (monarchs too),
  the generals who won its battles, heroes with many kills, and the
  megabeasts, titans, forgotten beasts and demons of the world. One more list
  in the Names tab, made fresh for every world.
- **Your own names and name packs:** put text files into
  `dfhack-config/bloodlines/names/` (they survive updates), or subscribe to a
  name pack: any mod with a `bloodlines_names/` folder is found by itself. File
  names are the creature IDs (`DOG.txt`, `ALL.txt`, `HORSE.racehorses.txt` …) with `[male]`,
  `[female]` and `[any]` sections. See "Making a name pack" in the README.
- **New settings tab "Names":** nicknames, the name style (name list or
  generation code), the loaded lists with their sources and the number of names
  per species. Enter on a species gives it its own style. "Reload lists" picks
  up changed files without restarting.
- **Nickname dialog:** Ctrl+R (or a click) puts in a free name from the list,
  again for another one; Ctrl+G the generation code. Enter confirms.
- **Switch name lists on and off:** the Names tab lists every file with a box
  in front. Enter or a click switches it off for this fortress, so you
  can, say, leave out the racehorse names and only use a Workshop name pack.
- **New names for a species:** in the Names tab, put the arrow on a species
  or its list and press e. The names the mod gave are picked again from the
  lists that are switched on; names you gave yourself stay.
- **When a species' names run out:** a new setting picks between the list for
  all species (default) or the species' own names again with a number
  ("Bella II"). Species without a list of their own always use the list for all
  species.
- **Mothers on infertile eggs:** a hen that sits on her own infertile clutch
  never stops by herself. The details window and the nest box now say so and
  tell you to let your dwarves collect the eggs. Meanwhile a grazing mother
  lives off her fat as on a fertile clutch, and a skilled keeper sees how long
  it lasts. She does not go wild while she broods, as on a fertile clutch.
### Changed
- The name style for nicknames is "name list" by default, also in existing
  fortresses; animals named so far keep their names. Switch back to generation
  codes in the Names tab. "Remove the mod's nicknames" and "Name earlier young
  now" work with list names too and give back exactly the same name.

### Fixed
- **Chained brooding mothers are fed:** a grazing mother chained next to her
  nest box no longer lives off her fat. She gets hungry, and a dwarf with the
  Animal Caretaker labor feeds her from the food stockpiles, as the game does
  for chained animals. Before, the mod kept her from getting hungry, so no
  feeding job ever came. The brooding warnings say "on the way to the chain"
  where the risk of leaving the clutch lies.
- **Offspring list:** a yellow arrow marks the selected row, so Up/Down and o
  (young of the selected animal) show what they act on. A click on the arrow
  column only moves the arrow instead of opening the animal.

## 1.3.0 – 2026-12-18

### Changed
- **One animal in several pairs:** the pairs tab shows its name in yellow
  with "2 pairs", and says "he is with another pair" when that is why a pair
  is apart. Putting such a pair on a pasture warns that the animal leaves
  its other partner, and a male in two pairs gets his breeding box offered
  first, so both females can share him (his other female stays there).
  Animals that stand with their partner of a saved pair are never sorted
  away, also not by the automatic sorting of young.
- **Historical figures are now made by the game itself:** bred animals and
  their parents get their historical figure (for the Relations tab) through
  Dwarf Fortress's own function instead of the mod's hand-built copy, which
  is safer. Figures created by earlier versions stay as they are and keep
  working. Thanks to rome of oxtrot for pointing out the function.
- **Egg protection needs a keeper who can tell fertile eggs apart:** with
  skill-based details (the default) fertile eggs are only forbidden once the
  fort has a Proficient animal caretaker or trainer. With details always on
  or off it works as before.
- **Herd book** is a bit wider (100 columns) for the new Programme tab.
- **Settings in five tabs:** General, Genes, Size, Traits, Display. The
  details window and colour catalogue settings (who sees the genes) moved to
  Genes, the size settings got their own tab, so every tab fits the window
  again and it opens below the unit sheet's tabs as before. The herd book
  opens the settings with **Ctrl+S**.
- **Saving is much faster:** the mod now keeps the saved text of the genes,
  heritable values and young between saves and rebuilds it only when one of
  them changes (births, new animals). In a fortress with about 500 animals a
  save took 160 ms and now takes about 10 ms; it happens once a game day
  now (metabolism, wool), so the short stutter is gone. The saved data is a
  quarter smaller (no indentation) and in exactly the same format: older
  versions read it. When the game is paused, everything is written once in
  full as a safety net. Existing saves: nothing to do.
- Saved data of dead animals is cleaned up daily (fat modifiers, wool
  growth). A fortress saved by a newer version of the mod prints a warning
  and keeps the data it does not know.
- **Clearer birth announcements for weak young:** physical defects (and
  inbreeding) still make a young *sickly*, mental defects now make it *dull*
  (DE *geistig schwach*). The announcement names the weak attributes, e.g.
  "A dull Smilodon cub was born (poor spatial sense)." Mental defects are only
  announced while mental attributes are shown.

### Added
- **Breeding programme:** tick species in the herd book (Species tab, **z**
  or a click on `[ ]`). A new herd book tab, **Programme**, lists every
  pasture with its tiles, grass tiles and animals. Mark pastures as **male**,
  **female** or **breeding** pastures (keys m, f, b; several species can
  share them, and there can be any number of each); Enter shows a pasture on
  the map. **o** puts the chosen species onto the pastures of its sex:
  first the ones marked for the species, then ones where it already stands,
  then empty ones; a pasture of other species only when nothing else is
  left. Among equal ones each animal goes where it takes the smallest share
  (grazers by grass, others by room, counting every animal's size). Animals
  the mod placed on a pasture that fits worse (e.g. young smilodons with the
  dogs) move to a better one when sorting again. The mod only moves animals without a
  pasture and ones it placed itself; for animals you placed it asks first.
  Breeding pastures, cages, chains and pets are never touched. **O** moves
  all of the species' animals out of the breeding boxes onto the pastures
  of their sex (pairs and young too; brooding mothers stay). **a** sorts
  the species' young a week before they grow up (off by default). Grazers
  on a pasture without grass show a red warning. A column shows which
  species a pasture is for (marked, else the species most of its animals
  belong to). The selected row has a blue background (arrow keys or click);
  **c** shows the pasture on the map, **r** names it by role and species ("Male Dog Pasture 1", "Dog Breeding Box 2"), **R** or
  a double click renames it. **Ctrl+M** shrinks the herd book to a small
  window with only the pastures that have a role and one row for the pasture
  picked with the zone tool, so pastures can be marked one after another
  while looking around the fort.
- **Breeding programme, more help:** ticking a species asks whether its young
  should be separated automatically before they grow up (yes / no / don't
  ask again); yes opens the Programme tab and, without male and female
  pastures for the species, says how to mark them. Options **p** (leave
  animals you placed, on by default) and **h** (hunting and war animals too,
  off). The status line says which animals stay and why (placed by you, in
  breeding boxes, caged, pets, hunting/war). Male and female pastures of one
  species that touch, or lie only one free tile apart, get a red **(!)** and a
  warning (animals mate across the border).
- **Animals tab:** column heads are clickable to sort (again: reverse), a sex
  column, an Attributes head (physical attributes, with mental ones shown also
  Willpower, Kinesthetic and Spatial sense, each against the species median)
  and a Traits head (size times known fertility); both sort best first, show
  no number and open the details window on their page. They use only what
  the keepers know: with levels only they sort by the levels. A new sort order
  starts at the top of the list. The details window opened from there steps through this
  list ("2/84 Dogs") instead of the litter.
- **Details window:** Shift+B marks the animal for butchering, Shift+G a male
  for gelding (in place of the rules line, which is gone).
- **Shortcuts:** the unit sheet gets "Herd book (this species)" under the
  details button; the game's pasture sheet gets a link to the herd book's
  breeding programme at that pasture.
- **Hints:** the details window says in yellow when a Proficient or Expert
  keeper would see more; a nest box with eggs the fort cannot tell apart
  suggests forbidding them to keep them from the kitchen.
- **Free breeding box:** putting a pair on a pasture (pairs tab and pair
  planner, **w**) with no pasture selected offers the nearest breeding
  box without adults of the species (same level first; its own species
  first, then unmarked, then one marked for another species, which it names;
  empty ones first, other species may share it), else the smallest empty
  pasture (not a male or female pasture), then pastures with only other
  species, then ones that also hold young of the species (warns when
  automatic sorting is off for it); the dialog counts the pastures
  that could take them, **n** steps to the next, **c** moves the camera
  there (from the pairs tab the herd book shrinks to the pair meanwhile);
  warnings (no grass for grazers, a pasture larger than 9 tiles) are
  yellow. Only adults of the pair's species leave the pasture (red warning);
  young and other species stay (other species in yellow). For egg layers it
  counts the nest boxes on the pasture against the laying females there:
  "Nest box available", not enough (yellow, how many to build) or none
  (red). The pairs tab says "no nest box" / "too few nest boxes" for an egg
  laying pair on one pasture. Breeding pastures remember the species they were
  marked or first used for.
- **Nicknames for the breeding programme:** the nickname setting is now
  *all animals*, *breeding programme* (default) or *none*. A fortress that
  had nicknames on keeps them for all animals. In the settings **x** removes
  the mod's nicknames of species outside the programme (console:
  `bloodlines nicknames prune`), **X** all of them.
- **Daughters' litters:** a male's fertility row shows the litters of his
  daughters (an observation, no skill needed; numbers from Proficient).
- **Brooding** (with metabolism on): a grazing mother sitting on her fertile
  clutch lives off her fat, like a brooding emu (other animals never eat in
  the game and keep their fat). Over the 84 days she uses up about
  three quarters of her natural fat level (faster with a fast metabolism),
  and a grazer's hunger stays low while she has fat. Elk birds no longer
  starve on the nest (the game's bug 4637). The Traits page shows how many
  days are left and how long her fat lasts. When it runs out first it warns
  in yellow (she will go hungry) or red (she would starve before the eggs
  hatch: once her fat is gone, hunger grows as usual and the game lets her
  die at 100,000); chain her next to the nest box so a caretaker feeds her,
  though she may leave her clutch when moved. An Expert keeper sees the same
  warning already while she is fertilized and has not laid yet, when
  chaining her is still safe. A chained mother gets no warning. The nest
  box sheet shows the same below the brooding time.
- **Animals per species** (setting in the General tab, key **a**): the game
  stops breeding a species at 50 animals, and its young count too (the wiki
  says adults only; our logs show otherwise). Raise the cap to 100, 200, 500 or
  1000 and Bloodlines makes the matings above 50 itself: a free, interested,
  fertile female and male standing side by side may mate, as in the game
  (the game's rule of no pregnancy while young are over 75 % of the herd
  stays). The father is found by his genes like for any other pregnancy.
  Off by default. At 90 % of the cap in force an announcement says so, once
  per species and cap. The herd book counts young and adults against the
  cap, and the `!` "species limit reached" follows the setting.
- **Herd book help** (`?` at the top right): what every tab shows and its
  keys, what the colours in the Pairs tab mean, and the usual pitfalls
  (a pair is a plan, not a fence; the pasture button needs a selected
  pasture; nest boxes and protected eggs). Coloured like the herd book.
  The help of the details window is laid out the same way now: one point
  per line, keys in green, and every gene mark shown in its own colour
  next to its explanation.
- **Pairs tab:** the third line says who the father is: green
  "fertilized"/"pregnant" when it is the male of the pair, red "... by
  another male" when it is not, cyan when the father is not known. Where the
  two are (same pasture, others on it) is always shown now, also during a
  pregnancy, and the lines sit beside the picture.
- **`bloodlines uninstall`**: run it before removing the mod. It takes the
  fat modifiers off the animals' attributes, gives hairless animals their hair
  back and switches metabolism, wool and the mod off for this fortress. The
  README's "Uninstalling" section explains the steps.
- **Size genetics** (Traits tab of the settings, key **g**, on by default, Mendel
  inheritance only): height, length and broadness are inherited through 5 gene
  pairs, like the attributes. Siblings still differ a little (±2 % per
  dimension, not inherited). Animals from before the update get genes that fit
  their current size; no animal changes size through the update.
- **Gigantism and stunting** (key **h**, on by default): very rare giant and
  stunting genes inside the size genes, as rare as prime genes. An expressed
  pair takes the size beyond the natural range; several pairs add up (+4, +7,
  +10, +13, +16 % per dimension), to at most 3 times the volume or down to a
  third. Giant species (giant grizzly bear and the like) get half steps and at
  most 1.5 times their volume, and can be left out (key **v**). With an Expert
  keeper the traits page shows the size genes and the heritable size.
- **Metabolism and fat** (Traits tab, key **f**, on by default, Mendel
  inheritance only): 5 gene pairs of fast and slow genes give a metabolism of
  80-120 % (prime pair: faster and eats a fifth less, stays agile when fat;
  defect pair: slower and fatter, eats a fifth more). Each day the animal's
  fat moves slowly towards its natural fat level (gaining only on days it
  ate).
  Lean animals are a little quicker (Agility up to +6 %, Endurance +4 %), fat
  ones clearly slower (-30 %, -20 %). Far below its natural fat level an animal
  is underfed: Recuperation and Disease resistance up to -25 %, Toughness
  -10 %. Grazers eat by metabolism and body size, so
  giant animals eat more (never past the game's 8 grass units a day); below
  its natural fat level an animal eats up to 1.7 times as much and gains faster
  until it is back (prime genes damp that: an efficient metabolism craves
  less), far above it, it eats down to half and loses faster (defect genes
  damp that: it keeps eating too much and loses slowly). Young
  start with about their mother's fat. Existing animals get genes close to
  normal. Switching the setting off takes the modifiers back. On the Traits page the
  Fat row shows a scale from 0 to 100 % fat: two white blocks mark the
  natural fat level, a light blue block the fat now once it is 5 points or
  more away.
- **Wool genes** (Traits tab, key **s**, on by default, Mendel inheritance
  only): sheep, llamas, alpacas and other shearable animals inherit how fast
  their wool grows (average genes: vanilla, every 300 days; all strong 240,
  all weak 375 days) and how much a shearing gives. A prime pair grows wool
  1.2 times as fast and adds wool to every shearing (+2, +3, +4, +5, +6 per
  pair; normal 7), so five pairs mean shearing about every 100 days and 27
  wool. A defect pair halves the growth; two defect pairs make the animal
  hairless (its wool is gone and never grows back while the genes say so).
  No animal becomes hairless through the update.
- **Fertility genes** (Traits tab, key **y**, on by default, Mendel inheritance
  only): litter and clutch size are inherited. Only the mother's genes decide
  how many young she has; fathers pass the genes on. Average genes give the
  vanilla range (a dog 1 to 3), strong genes push to its top, weak ones to its
  bottom. Prime pairs add young in growing steps (a dog with five prime pairs
  has 16 pups; egg layers at most 2.5 times their usual maximum). Livestock
  that almost always has single young gets twins more often with strong genes,
  and the first prime pair lifts the limit. One defect pair: smaller litters.
  **Two defect pairs: infertile**, male or female; such a mating ends at once
  and shows as "mated, not pregnant". Infertility is shown with the `!` once
  the keeper can know it (Proficient after a failed mating, Expert from the
  genes). No animal becomes infertile through the update. The Traits page
  shows fertility for young too; for males it shows what their daughters
  would have (egg layers: the clutch size).
- **Fresh blood, wildness and depth** (always on, no setting): young of a bought
  parent get prime and giant genes 1.5 times as often, young of a wild-caught
  parent 3 times as often, if the parents are not related. The bonus fades
  over that parent's first five litters (wild-caught: x3, x3, x3, x2, x1.5;
  bought: x1.5, x1.5, x1.5, x1.25, x1.125), then the blood counts as part of
  the herd. In a savage biome
  giant genes appear twice as often. The deeper a mother conceives, the more
  mutations of every kind her young get (flips, defect and prime genes): first
  cavern layer x1.25, second x1.5, third and magma sea x2, underworld x6. The
  mod learns an animal's origin by watching it: seen wild or as caravan goods,
  later tame and the fortress's. The traits page shows the origin (bought,
  wild-caught, founder).
- **Brooding time on the nest box sheet:** how many days the clutch has been
  brooded and how many eggs it has. With a Proficient keeper also roughly how
  long until hatching and whether the eggs are infertile; with an Expert keeper
  (or the details window set to *always*) the exact days left. An abandoned
  clutch is shown as such. Eggs hatch after 84 brooded days.
- **Protect fertile eggs** (key **o** in the settings, or
  `bloodlines eggs on|off`, on by default): newly laid fertile eggs are
  forbidden, so dwarves leave them in the nest box instead of hauling them to a
  food stockpile. Infertile eggs stay free for the kitchen. Allowing a clutch
  again by hand is respected. When the mother of a clutch dies or leaves the
  map (e.g. a trained animal that goes wild), nobody broods the eggs any
  more: the mod allows them again and says so in an announcement. The nest
  box then shows the clutch as abandoned.
- **Brooding mothers stay:** sorting (o, O and automatic) leaves a mother with
  fertile eggs in a nest box she claimed where she is ("brooding" in the
  status line).
- **Young grazers without grass** (born in a breeding box without grass, or
  without a pasture) are sorted onto the pastures of their sex once they
  start to get hungry (after about one to two weeks, so they can still be
  watched in the breeding box) when automatic sorting is on, not only a week
  before they grow up.
- **Cap per species:** a click on a species' **All/cap** in the herd book (or
  **k**) asks how high its cap should be: default (the setting "Animals per
  species", normally the game's 50), 100, 200, 500 or 1000. A species with its own cap shows it in
  white. Raising it brings a reminder to watch the FPS. So the dogs can go up
  to 100 while every other species stays at 50.
- **Hunger alarm** (settings, General tab, key **h**): grazers going hungry,
  e.g. a pair in a small breeding box, get an announcement once a day per
  pasture (which animals, which pasture, how many grass tiles; a click jumps
  to the first animal), and again when they starve. An animal stuck outside
  its pasture (up a tree, a level below, beside it) gets its own line saying
  where. By default the game pauses at the second announcement (about three
  weeks before the animal dies), so animals do not starve while nobody
  watches; it can be set to announcements only or off.
- **How long the grass lasts:** the Programme tab shows under the table, for
  the selected pasture with grazers, how long its grass will probably last or
  that it grows back as fast as it is eaten. The mod measures the grass of
  such pastures once a day and estimates from the trend of the last two
  weeks; before that it guesses from the grazers' need, so a small box with
  too little grass is flagged at once. How exact it is depends on the best
  animal caretaker or trainer: without skill "running short" or "probably
  enough", from Proficient in seasons, from Expert in days (with details
  always on: days). No effect on existing saves; the measurements start the
  day after loading.
- **Brooding mothers do not go wild:** trained animals that are not domestic
  (elk birds, smilodons ...) slowly forget their training and go wild in the
  end. A mother sitting on her clutch for 84 days could not be trained
  meanwhile, so the mod holds her training where it was while she broods.
- **Settings in tabs:** General, Genes, Traits and Display, switched by click
  or Ctrl+T / Ctrl+Y. The window is much shorter.
- **Traits page in the details window** (tab, or key **a**): colours per body
  zone, size, fat, wool length, interest in the opposite sex and pregnancy.
  Words for everyone; numbers, due dates and hidden colours seen in offspring
  with a Proficient keeper; hidden colours straight from the genes with an
  Expert. Size, metabolism, fat and wool form a table like the attributes
  (Now, Herit., Genes, Level), with the same gene view (bars or pairs, key
  **g**). A help window (**?**, top right) explains the columns, the genes and
  every trait with its numbers. The attribute column "Gen." is now "Herit.".
- **Colours and body zones translated** (German: all 136 game colours); colours
  with several shades say whether they are striped, spotted or mottled.
- **Click on a birth announcement** (key **j** in the settings, on by
  default): jumps to the young animal, wherever it has wandered by then. The
  game's own zoom only goes to the place of birth.
- The details window's buttons are shorter (*Mother*, *Father*) to make room
  for the star.
- **Browse a litter or clutch** in the details window: `◄ Litter B · 3/4 ►`
  right of the tabs, click the arrows or use Left/Right. Young that died or
  left are skipped and counted. **b** goes back across litter steps too.
- **Favourites:** a star in front of the name in the details window. **v**
  (button *Star*) sets or removes a yellow favourite star; a click on the star
  (or **Shift+V**) picks one of 14 colours, e.g. green for "Agility" and red for
  "Strength". Stars are saved per fortress and stay after death or sale.
- **Unit sheet follows** (key **u**) and **Camera follows** (key **c**), both on
  by default: when the details window switches to another animal (mother,
  father, back, litter), the game's unit sheet shows it too, and the map
  centres on it.
- **Herd book** (Ctrl+Shift+H, or the book button next to the DFHack logo): tabs *Species* (breeding females and males,
  young, adults against the limit of 50, whether a pair is possible), *Animals*
  (of one species or, from a star, of all; filters for sex, age and star,
  Shift + the filter key sets it back to all),
  *Stars* (rename the star colours, e.g. green = AGI; the names apply in every
  fortress) and *Pairs*. Species pictures and row backgrounds as in the game's
  creature lists. Species that cannot breed (mules) are left out.
- **Colour catalogue** (herd book tab *Colours*, or **c** on the Traits page):
  the colours per body part with a swatch in the real colour and how many of
  the fort's animals show it or carry it hidden. With an Expert keeper: every
  colour the species can have and how often it shows in a random animal (with
  a rarity word); below that only the colours present in the fort. Setting
  *Colour catalogue* (Traits tab, key **k**): *Skilled keeper* (default) or
  *Always*. **Enter** lists the
  animals that show or carry the colour (carriers last, marked). Sexes with different colours (peafowl) are
  switched with **x**.
- **Pedigree** (**t** in the details window): the animal, its parents,
  grandparents and great-grandparents side by side, each with star, main
  colour, sex, generation and litter. An ancestor that appears more than once
  gets its own colour, so inbreeding loops show at a glance. The animal itself
  with its portrait (once the game has shown its unit sheet; else the species
  picture), birth date, age and kills (if any). Under every animal the one thing that stands
  out: an expressed prime pair (Expert), else its best attribute (physical
  first, Willpower only if it beats them, mental ones only when shown), else a
  large size, a lot of fat or a rare colour. A smaller tree sits in the middle of the
  window; at the right edge the arrow keys move on to older generations. Arrows or click select, Enter (or a
  second click) shows that ancestor's pedigree, **o** its details, **b** goes
  back (all keys also clickable).
- **Offspring** (herd book tab, or **o** in the details window and on the
  Animals tab): all recorded young of an animal by litter, with birth date
  and the other parent of each litter, so half siblings from different
  partners show at a glance. For an animal without young it opens its
  mother's list with the animal selected (its siblings). **o** on a young
  shows its own young, **b** goes back, Enter opens its details.
- **Nickname:** a double click on the animal's name in the details window
  gives it a nickname (empty removes it).
- The key hints on the Traits page (**c**, **n**, **p**, **t**) can be clicked.
- **Colour swatches** on the Traits page: a small box in the real colour next
  to every colour and hidden colour.
- **Notes:** **n** in the details window writes a short note on an animal,
  shown on the Traits page and in the herd book; kept after death or sale.
- **Pair planner** (**p** in the details window or in the herd book): females
  on the left, males on the right, each with a slim details window (heritable
  values and genes only). The males are sorted by the inbreeding of the young
  with the selected female, relatives are named (**l** keeps their order
  while you step through the females). **Enter** saves the pair,
  **w** puts both on the pasture selected in the game (other animals leave it
  after a warning).
- **Breeding warning:** a blinking `!` next to the sex symbol when an animal
  will not breed: no interest in the opposite sex, or its species has reached
  the game's limit of 50 animals (young included), or young make up more
  than 75 % of the herd.

### Dwarf Fortress bugs fixed or worked around
- **Nest boxes claimed from another pasture** (the game's bug 8668): hens on a
  pasture claim nest boxes outside it, which they can never reach, so no
  other hen can use them (one peahen held three). Such claims are released
  once the hen stands on her own pasture (not while she still walks around,
  e.g. assigned but not yet led there).
  The game also broods a clutch by the claim alone, even with the mother
  moved away: now a mother moved to another pasture has a day to come back
  (the nest box sheet says so in red, with the hours left); then the eggs
  are cold, the claim is released and the eggs are allowed again for the
  kitchen (with an announcement).
- **Covering a pregnant animal again restarted her pregnancy:** when a male
  mates again with a female that is already pregnant, the game sets her
  pregnancy back to the full six months and makes him the father. With the
  male staying near her, the birth could be put off again and again. The mod
  now undoes this right away: the pregnancy goes on where it was and the
  first father stays the father.
- **Brooding elk birds starved on the nest** (the game's bug 4637): with
  metabolism on, a brooding mother lives off her fat, see "Brooding" above.
- **Dwarves hauled fertile eggs out of the nest box** into food stockpiles,
  so they never hatched: newly laid fertile eggs are forbidden, see "Protect
  fertile eggs" above.

### Fixed
- Young whose father had left the map before the birth or hatching (e.g. a
  trained animal gone wild) were recorded without a father. The mod now
  takes the father the game itself keeps, also for young recorded before.
- **Pair planner:** clicking an animal in the lists only selects it (it saved
  a pair before). Saving asks first: Enter or a click on "save" saves, n
  saves with a note, Esc or a right click closes without saving.
  The key hints at the bottom of the planner and of the question can be
  clicked, and the planner says when the selected two are a saved pair
  already; the hints light up under the mouse. "Show on map" at the top
  right of both animals closes the mod's windows and shows the animal on the
  map, marked by the game. Putting a pair on a pasture
  from the planner always asks first (also when the pasture is empty) and
  saves the pair only then. Egg layers show "fertilized" instead of
  "pregnant".
- Young from a clutch that got larger after the mod first saw it were not all
  recorded (only as many as the clutch had at first).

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
