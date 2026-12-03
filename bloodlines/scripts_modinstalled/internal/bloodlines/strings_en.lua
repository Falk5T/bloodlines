-- Bloodlines: English text (the reference language).
--@module = true
--[[
Every text a player can see in the game or in the output of a command lives in
this file. The code only refers to the keys on the left.

How to translate
----------------
1. Copy this file to strings_<code>.lua in the same folder, e.g. strings_de.lua.
2. Set LANGUAGE_NAME below and translate the right-hand side of each line.
   Keep the keys on the left unchanged.
3. Switch the language in game with:  bloodlines language <code>

Rules for the texts
-------------------
* Every text is a Lua format string. Placeholders like %s (text) and %d (number)
  must stay. A literal percent sign is written as %%.
* If your language needs the placeholders in a different order, number all of
  them in that text: '%2$s ... %1$s' (1 = first value, 2 = second, ...).
* Keys you leave out fall back to English, so a translation can be partial.
* Dwarf Fortress draws text with the CP437 character set. Latin letters with
  accents and umlauts work (save the file as UTF-8), but Cyrillic, Greek,
  Japanese or Chinese characters cannot be shown in game.
* Texts marked "max N" sit in fixed-width columns or buttons. Longer texts are
  cut off there.
* Game terms (attribute names, skill levels) are the names Dwarf Fortress uses.
  Translate them only if the game itself shows them translated to the player.
]]

LANGUAGE_NAME = 'English'

STRINGS = {
    ---------------------------------------------------------------------------
    -- Attributes (names as shown by Dwarf Fortress)
    attr_STRENGTH = 'Strength',
    attr_AGILITY = 'Agility',
    attr_TOUGHNESS = 'Toughness',
    attr_ENDURANCE = 'Endurance',
    attr_RECUPERATION = 'Recuperation',
    attr_DISEASE_RESISTANCE = 'Disease resistance',
    attr_ANALYTICAL_ABILITY = 'Analytical ability',
    attr_FOCUS = 'Focus',
    attr_WILLPOWER = 'Willpower',
    attr_CREATIVITY = 'Creativity',
    attr_INTUITION = 'Intuition',
    attr_PATIENCE = 'Patience',
    attr_MEMORY = 'Memory',
    attr_LINGUISTIC_ABILITY = 'Linguistic ability',
    attr_SPATIAL_SENSE = 'Spatial sense',
    attr_MUSICALITY = 'Musicality',
    attr_KINESTHETIC_SENSE = 'Kinesthetic sense',
    attr_EMPATHY = 'Empathy',
    attr_SOCIAL_AWARENESS = 'Social awareness',

    -- Adjective for an outstanding attribute, used in birth announcements
    adj_STRENGTH = 'strong',
    adj_AGILITY = 'agile',
    adj_TOUGHNESS = 'tough',
    adj_ENDURANCE = 'hardy',
    adj_RECUPERATION = 'resilient',
    adj_DISEASE_RESISTANCE = 'healthy',
    adj_ANALYTICAL_ABILITY = 'clever',
    adj_FOCUS = 'focused',
    adj_WILLPOWER = 'strong-willed',
    adj_CREATIVITY = 'creative',
    adj_INTUITION = 'intuitive',
    adj_PATIENCE = 'patient',
    adj_MEMORY = 'sharp',
    adj_LINGUISTIC_ABILITY = 'eloquent',
    adj_SPATIAL_SENSE = 'perceptive',
    adj_MUSICALITY = 'musical',
    adj_KINESTHETIC_SENSE = 'nimble',
    adj_EMPATHY = 'empathetic',
    adj_SOCIAL_AWARENESS = 'socially aware',

    -- Attribute level compared to the species median (max 11)
    level_terrible = 'terrible',
    level_very_low = 'very low',
    level_low = 'low',
    level_below_avg = 'below avg',
    level_average = 'average',
    level_above_avg = 'above avg',
    level_high = 'high',
    level_very_high = 'very high',
    level_superb = 'superb',
    level_exceptional = 'EXCEPTIONAL',   -- above the species maximum
    level_defect = 'DEFECT',             -- an expressed defect gene

    -- Skill levels (names as shown by Dwarf Fortress)
    skill_none = 'none',
    skill_level_0 = 'Dabbling',
    skill_level_1 = 'Novice',
    skill_level_2 = 'Adequate',
    skill_level_3 = 'Competent',
    skill_level_4 = 'Skilled',
    skill_level_5 = 'Proficient',
    skill_level_6 = 'Talented',
    skill_level_7 = 'Adept',
    skill_level_8 = 'Expert',
    skill_level_9 = 'Professional',
    skill_level_10 = 'Accomplished',
    skill_level_11 = 'Great',
    skill_level_12 = 'Master',
    skill_level_13 = 'High Master',
    skill_level_14 = 'Grand Master',
    skill_legendary = 'Legendary',

    role_trainer = 'animal trainer',
    role_caretaker = 'animal caretaker',

    -- How the father of a pregnancy was found
    method_gene = 'genes',
    method_gene_multi = 'genes, several males match',
    method_nearby = 'nearby',
    method_unknown = 'unknown',

    ---------------------------------------------------------------------------
    -- Announcements (shown in the game's announcement log)
    announce_active = 'Bloodlines (animal breeding) is active. Ctrl+Shift+B: settings. Ctrl+Shift+Z on an animal: breeding details.',
    -- 1st value: one or two adjectives (see traits_*), 2nd value: name of the young animal
    birth_remarkable = 'A remarkably %s %s was born!',
    birth_remarkable_sickly = 'A remarkably %s but sickly %s was born!',
    birth_exceptional = 'An exceptionally %s %s was born!',
    birth_exceptional_sickly = 'An exceptionally %s but sickly %s was born!',
    birth_sickly = 'A sickly %s was born.',
    traits_two = '%s and %s',
    traits_more = '%s, %s and more',
    -- the same announcement several times in a row (one litter)
    announce_repeat = '%s (x%d)',

    ---------------------------------------------------------------------------
    -- Number format
    decimal_point = '.',   -- e.g. ',' for German

    ---------------------------------------------------------------------------
    -- Shared words
    unknown = 'unknown',
    founder = 'founder',
    on = 'On',
    off = 'Off',
    on_lower = 'on',
    off_lower = 'off',
    unit_gone = ' (gone)',              -- the game no longer keeps the animal
    unit_dead = ' (deceased)',
    unit_left = ' (left the fort)',     -- alive, but not on the map: sold, traded, released...
    unit_gelded = ' (gelded)',
    error_prefix = 'Error: %s',
    keeper_none = 'No animal trainer or caretaker in the fortress yet',
    -- name, skill level, role (animal trainer / animal caretaker)
    keeper_best = 'Best: %s, %s %s',

    ---------------------------------------------------------------------------
    -- Unit sheet, Relations tab (animals the game shows no relations for)
    relations_heading = '-- Breeding --',
    label_mother = 'Mother: ',
    label_father = 'Father: ',
    label_offspring = 'Offspring: ',

    -- Unit sheet, Overview tab: colours an animal carries but does not show
    hidden_heading = 'Carries hidden:',
    hidden_more = '  +%d more',

    -- Button next to the portrait
    button_details = ': Breeding details',
    button_basic = ' (levels only)',   -- shown while nobody can see exact values

    -- Descriptions in DFHack's overlay list
    overlay_parents_desc = 'Bloodlines: shows recorded parents on the Relations tab of animals the game shows no relations for.',
    overlay_hidden_colors_desc = 'Bloodlines: shows proven hidden colors on the Overview tab of animals.',
    overlay_details_button_desc = 'Bloodlines: button on the unit sheet that opens the breeding details window.',

    ---------------------------------------------------------------------------
    -- Breeding details window (Ctrl+Shift+Z)
    details_title = 'Breeding details',
    -- buttons of the details window, side by side in one line: the texts of
    -- all five (with the longer of bars/pairs) together max 48
    details_show_mother = 'Show mother',
    details_show_father = 'Show father',
    details_back = 'Back',
    details_settings = 'Settings',
    details_genes = 'Genes',
    details_genes_bars = 'bars',
    details_genes_pairs = 'pairs',
    -- last legend line, with the symbols in between; each view max 76 in total
    legend_view_bars = 'Bars:',
    legend_view_pairs = 'Pairs:',
    legend_good_pair = 'good pair',
    legend_good_single = 'good gene without a pair',
    legend_good = 'good gene',
    legend_weak = 'weak gene',
    -- the next two are full lines below the legend, max 76 each
    legend_sides = 'Bred animals: left gene came from the mother, right gene from the father.',
    legend_inheritance = 'Inheritance: each parent passes on one of its two genes per pair, 50/50.',
    details_parents_father = '   Father: ',
    -- %s = 'founder' or 'G3', litter text, number of offspring, inheritance mode
    details_summary = 'Generation: %s    Offspring: %d    Inheritance: %s',
    -- inheritance mode and inbreeding penalty inside the texts above
    mode_name_mendel = 'mendel',
    mode_name_blend = 'blend',
    penalty_name_off = 'off',
    penalty_name_mild = 'mild',
    penalty_name_strong = 'strong',
    details_generation = 'G%d',
    details_litter = ', litter %s, no. %d',
    details_inbreeding = 'Inbreeding: %s%%',                     -- %s = number like 12.5
    details_inbreeding_penalty = ' (fitness -%d%%, not inherited)',
    details_inbreeding_unknown = 'Inbreeding: unknown (no recorded parents)',
    -- inbreeding penalty mode, defect genes on/off, prime genes on/off
    details_rules = 'Rules: inbreeding penalty %s, defect genes %s, prime genes %s',
    details_locked = 'Levels only, as the game describes the animal: nobody in the fortress can judge it more closely yet.',
    -- skill level for values, skill level for genes
    details_locked_need = 'Exact values need a %s animal trainer or animal caretaker, the genes an %s one.',
    -- column headers (max: Attribute 18, Now 5, Gen. 6, Genes 10, Level 10, Mother 6, Father 6;
    -- without values Level and Mother may have 12)
    col_attribute = 'Attribute',
    col_now = 'Now',
    col_genetic = 'Gen.',
    col_genes = 'Genes',
    col_level = 'Level',
    col_mother = 'Mother',
    col_father = 'Father',
    group_physical = 'Physical',
    group_mental = 'Mental',
    details_hidden_colors = 'Carries hidden: ',
    details_note_values = 'Now = current value (training, age and mood count too).',
    details_note_need_genes = 'Reading the genes needs an %s animal trainer or caretaker.',
    details_note_genes = 'Gen. = heritable value, Now = current value (training/age/mood count too).',
    -- each legend line follows a coloured gene symbol
    legend_defect_carrier = ' = defect gene: harmless alone, but possibly passed on to offspring.',
    legend_defect_expressed = ' = defect pair: attribute -%d%%, shows DEFECT under Level.',
    legend_prime_carrier = ' = prime gene: barely noticeable (+%d%%), possibly passed on to offspring.',
    legend_prime_expressed = ' = prime pair: attribute +%d%%, may pass the species limit (EXCEPTIONAL).',

    ---------------------------------------------------------------------------
    -- Settings window (Ctrl+Shift+B). Option labels with "(default)": max 45 characters.
    set_default = '(default)',   -- after the option a new fortress starts with
    settings_title = 'Breeding settings',
    set_mod = 'Bloodlines',
    set_mod_help = 'Records the father of every pregnancy and passes attributes on to the young. Off: animals breed as in the unmodded game.',
    set_mode = 'Inheritance',
    set_mode_mendel = 'Mendel',
    set_mode_blend = 'Blend',
    set_mode_help = "Mendel: gene pairs, variety is kept, breeding goals can be reached. Blend: young get the parents' average, herds become uniform.",
    set_defects = 'Defect genes',
    set_defects_help = 'Rare hidden genes. Two in a pair lower the attribute by %d %%. Inbreeding makes them show up much more often. (Mendel only)',
    set_prime = 'Prime genes',
    set_prime_help = 'Very rare hidden genes. Carriers +%d %%, two in a pair +%d %%, even above the species maximum; such births are announced. (Mendel only)',
    set_inbreeding = 'Inbreeding penalty',
    set_inbreeding_mild = 'Mild',
    set_inbreeding_strong = 'Strong',
    set_inbreeding_help = 'Extra penalty on top of the genes: lowers Toughness, Recuperation, Disease resistance and Endurance by the inbreeding coefficient.',
    set_nicknames = 'Nicknames',
    set_nicknames_help = 'Young of fortress animals get a nickname like "G3 B4": generation 3, litter B, 4th young. Your own nicknames stay. Note: autobutcher never butchers named animals.',
    set_nicknames_apply = 'Name earlier young now',
    set_nicknames_done = '%d litter(s) found, %d young named.',
    set_nicknames_none = 'No unnamed young found.',
    set_nicknames_remove = "Remove the mod's nicknames",
    set_nicknames_removed = '%d nickname(s) removed.',
    set_details = 'Details window',
    set_details_skill = 'Skilled keeper',
    set_details_always = 'Always',
    -- skill level for values, skill level for genes
    set_details_help = 'Exact values of an animal (Ctrl+Shift+Z on its sheet). Skilled keeper: values from a %s animal trainer or caretaker, genes from %s.',
    -- best keeper text, then what the window shows
    set_details_keeper = '%s: %s.',
    knows_genes = 'values and genes',
    knows_values = 'values',
    knows_levels = 'levels only',
    knows_off = 'window off',
    set_mental = 'Mental attributes',
    set_mental_help = 'Willpower, focus etc. in the window and announcements. Always inherited.',
    set_relations = 'Relations tab',
    set_relations_help = "Parents and young on the game's Relations tab. Turn off if it shows wrong family links.",
    set_language = 'Language',   -- max 12
    set_stats = 'Tracked pregnancies: %d    Recorded young: %d',
    set_footer = 'Bloodlines %s, saved per fortress.  ',
    set_footer_key = 'Ctrl+Shift+B',
    set_footer_end = ' opens this window.',

    ---------------------------------------------------------------------------
    -- Console commands
    cmd_need_fort = 'bloodlines needs a loaded fortress.',
    cmd_select_animal = 'Please select an animal first.',
    cmd_enabled = 'bloodlines enabled.',
    cmd_disabled = 'bloodlines disabled.',
    -- status: version, enabled/disabled, mode, penalty, defects, prime genes
    cmd_status = 'Bloodlines %s is %s. Inheritance: %s, pedigree penalty: %s, defect genes: %s, prime genes: %s',
    cmd_status_enabled = 'enabled',
    cmd_status_disabled = 'disabled',
    cmd_status2 = '  Nicknames: %s. Tracked pregnancies: %d, recorded offspring: %d',

    info_mother = '  Mother: %s',
    info_father = '  Father: %s  [%s]',
    info_no_parents = '  No parentage recorded (born before tracking or brought in).',
    info_pregnant = '  Pregnant by: %s  [%s]',
    info_mode = '  Inheritance mode: %s',
    info_header = '  Attribute              Genetic  current  genes   (species: min/median/max)',
    info_no_values = '  No genetic values recorded yet. Current values:',
    list_none = 'No tracked pregnancies.',

    details_set = 'bloodlines: breeding details window set to %s.',
    details_state = 'bloodlines: breeding details window is %s. %s.',
    details_usage = 'Usage: bloodlines details [off|skill|always]',
    window_disabled = 'The breeding details window is disabled for this fortress. Enable it with: bloodlines details skill',
    inbreeding_set = 'bloodlines: pedigree inbreeding penalty set to %s.',
    inbreeding_state = 'bloodlines: pedigree inbreeding penalty is %s.',
    inbreeding_usage = 'Usage: bloodlines inbreeding [off|mild|strong]',
    mental_set = 'bloodlines: mental attributes in the details window %s.',
    mental_state = 'bloodlines: mental attributes in the details window are %s.',
    mental_usage = 'Usage: bloodlines mental [on|off]',
    relations_set = 'bloodlines: Relations tab links %s.',
    relations_state = 'bloodlines: Relations tab links are %s.',
    relations_usage = 'Usage: bloodlines relations [on|off]',
    nicknames_set = 'bloodlines: automatic nicknames %s.',
    nicknames_applied = 'bloodlines: %d earlier litter(s) reconstructed, %d young nicknamed.',
    nicknames_state = 'bloodlines: automatic nicknames are %s.',
    nicknames_removed = 'bloodlines: %d nickname(s) removed.',
    nicknames_usage = 'Usage: bloodlines nicknames [on|off|apply|remove]',
    gene_defects = 'defect genes',
    gene_prime = 'prime genes',
    genes_set = 'bloodlines: %s %s.',
    genes_mendel_only = '  Note: this only works with "bloodlines mode mendel".',
    genes_state = 'bloodlines: %s are %s.',
    genes_usage = 'Usage: bloodlines %s [on|off]',
    mode_set = 'bloodlines: inheritance mode set to %s.',
    mode_state = 'bloodlines: inheritance mode is %s.',
    mode_usage = 'Usage: bloodlines mode [mendel|blend]',
    language_set = 'bloodlines: language set to %s.',
    language_state = 'bloodlines: language is %s. Available: %s',
    language_unknown = 'No translation "%s" found. Available: %s',
}
