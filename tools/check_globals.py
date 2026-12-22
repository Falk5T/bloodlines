#!/usr/bin/env python3
"""Finds misspelt names in the mod's code (run from the repository root).

Many functions of the mod are globals, because the main chunk of a Lua file
can only have 200 local variables. Lua does not complain about a global that
does not exist; it is just nil until the line runs. This reads the compiled
code (luac -l) and reports globals that are read but never set, and globals
that are set but never read (left-over functions).

Usage: check_globals.py [luac program]   (default: luac5.3)
"""
import re, subprocess, sys
SRC = 'bloodlines/scripts_modinstalled/bloodlines.lua'
# from Lua and DFHack
KNOWN = set("""_G assert collectgarbage copyall defclass df dfhack dfhack_flags error getmetatable io ipairs
load loadfile math mkmodule next os package pairs pcall print printall qerror rawget rawset reqscript require
safecall select setmetatable string table tonumber tostring type utf8 xpcall xyz2pos pos2xyz same_xyz
DEFAULT_NIL NEWLINE""".split())
# read by DFHack, not by the mod
EXPORTED = {'OVERLAY_WIDGETS', 'isEnabled'}

luac = sys.argv[1] if len(sys.argv) > 1 else 'luac5.3'
sets, gets = {}, {}
out = subprocess.run([luac, '-l', '-p', SRC], capture_output=True)
if out.returncode:
    sys.exit(out.stderr.decode(errors='replace'))
reg = {}   # register -> text constant loaded into it (names beyond the 256th constant)
for line in out.stdout.decode(errors='replace').splitlines():
    if re.match(r'(main|function) <', line):
        reg = {}
        continue
    m = re.match(r'\s+\d+\s+\[(\d+)\]\s+(\w+)\s+(-?\d+)(?:\s+(-?\d+))?(?:\s+(-?\d+))?\s*(?:;\s*(.*))?$', line)
    if not m:
        continue
    lineno, op, a, b, c, note = m.groups()
    a, b, c, note = int(a), int(b or 0), int(c or 0), note or ''
    if op in ('GETTABUP', 'SETTABUP'):
        if note.startswith('_ENV'):
            k = c if op == 'GETTABUP' else (b if b is not None else 0)
            if op == 'SETTABUP':
                k = b
            q = re.match(r'_ENV "([^"]*)"', note)
            name = q.group(1) if k < 0 and q else reg.get(k)
            if name:
                (gets if op == 'GETTABUP' else sets).setdefault(name, lineno)
        if op == 'GETTABUP':
            reg.pop(a, None)
    elif op == 'LOADK':
        q = re.match(r'"(.*)"$', note)
        reg[a] = q.group(1) if q else None
    elif not op.startswith(('SET', 'EQ', 'LT', 'LE', 'TEST', 'JMP', 'RETURN')):
        reg.pop(a, None)
if len(sets) < 100:
    sys.exit(f'only {len(sets)} globals found: the listing of {luac} was not understood')
bad = 0
for name, lineno in sorted(gets.items()):
    if name not in sets and name not in KNOWN and not name.startswith(('COLOR_', 'SC_')):
        print(f'{SRC}:{lineno}: {name} is read but never set')
        bad += 1
source = open(SRC, encoding='utf-8').read()
for name, lineno in sorted(sets.items()):
    # a name in quotes is called through a table of names (DAILY_STEPS)
    if name not in gets and name not in EXPORTED and "'%s'" % name not in source:
        print(f'{SRC}:{lineno}: {name} is set but never read')
        bad += 1
print(f'globals ok: {len(sets)} set, {len(gets)} read' if not bad else f'{bad} problem(s)')
sys.exit(1 if bad else 0)
