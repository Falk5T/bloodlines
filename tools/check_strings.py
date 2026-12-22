#!/usr/bin/env python3
"""Checks the text files (run from the repository root).

- A key defined twice: Lua silently keeps the later one, which once broke the
  pairs tab.
- A key only a translation has: a typo, or a text English no longer uses.
  (color_* and part_* are words of the game itself; English has no keys for
  them.)
"""
import glob, re, sys
DIR = 'bloodlines/scripts_modinstalled/internal/bloodlines/'
bad = 0
keys = {}
for path in sorted(glob.glob(DIR + 'strings_*.lua')):
    name = path[len(DIR):]
    seen = keys[name] = {}
    for i, line in enumerate(open(path, encoding='utf-8'), 1):
        m = re.match(r'\s+([A-Za-z_][A-Za-z_0-9]*)\s*=', line)
        if not m:
            continue
        if m.group(1) in seen:
            print(f'{name}:{i}: {m.group(1)} already at line {seen[m.group(1)]}')
            bad += 1
        else:
            seen[m.group(1)] = i
for name, seen in keys.items():
    for k in sorted(set(seen) - set(keys['strings_en.lua'])):
        if k.startswith(('color_', 'part_')):
            continue
        print(f'{name}:{seen[k]}: {k} is not in strings_en.lua')
        bad += 1
print('strings ok' if not bad else f'{bad} problem(s)')
sys.exit(1 if bad else 0)
