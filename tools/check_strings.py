#!/usr/bin/env python3
"""Bloodlines developer tool. Fails if a strings file defines the same key twice (the later one wins
silently in Lua, which broke the pairs tab on 2026-12-16)."""
import re, sys
MOD = 'bloodlines/scripts_modinstalled/internal/bloodlines/'   # run from the repository root
bad = 0
for name in ('strings_en.lua', 'strings_de.lua'):
    seen = {}
    for i, line in enumerate(open(MOD + name, encoding='utf-8'), 1):
        m = re.match(r'\s+([A-Za-z_][A-Za-z_0-9]*)\s*=', line)
        if m:
            if m.group(1) in seen:
                print(f'{name}:{i}: {m.group(1)} already at line {seen[m.group(1)]}')
                bad += 1
            else:
                seen[m.group(1)] = i
print('strings ok' if not bad else f'{bad} duplicate keys')
sys.exit(1 if bad else 0)
