#!/usr/bin/env python3
"""The version must be the same in bloodlines.lua, info.txt and the changelog
(run from the repository root). 1.4.0 was released with 1.3.0 in the settings
window because only info.txt had been changed."""
import re, sys
lua = open('bloodlines/scripts_modinstalled/bloodlines.lua', encoding='utf-8').read()
info = open('bloodlines/info.txt', encoding='utf-8').read()
log = open('CHANGELOG.md', encoding='utf-8').read()
version = re.search(r"^(?:local )?VERSION = '([^']+)'", lua, re.M).group(1)
found = {
    'info.txt DISPLAYED_VERSION': re.search(r'\[DISPLAYED_VERSION:([^\]]+)\]', info).group(1),
    'info.txt NUMERIC_VERSION': '.'.join(re.search(r'\[NUMERIC_VERSION:(\d+)\]', info).group(1)),
    'info.txt STEAM_CHANGELOG': re.search(r'\[STEAM_CHANGELOG:(\S+)', info).group(1),
    'newest release in CHANGELOG.md': re.search(r'^## (\d[\d.]*)', log, re.M).group(1),
}
bad = {k: v for k, v in found.items() if v != version}
for k, v in bad.items():
    print(f'{k} is {v}, but VERSION in bloodlines.lua is {version}')
print('version ok: ' + version if not bad else 'versions differ')
sys.exit(1 if bad else 0)
