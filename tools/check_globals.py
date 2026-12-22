#!/usr/bin/env python3
"""Finds misspelt names in the mod's code (run from the repository root).

The parts of the mod share their names as globals. Lua does not complain
about a global that does not exist; it is just nil until the line runs. This
reads the compiled code (luac -l) of all parts and reports
- globals that are read but never set (a typo, or a `local` of another file),
- globals that are set but never read (left-over functions),
- a name that is a global in one file and a top-level local in another.

Usage: check_globals.py [luac program]   (default: luac5.3)
"""
import glob, re, subprocess, sys
DIR = 'bloodlines/scripts_modinstalled/'
SOURCES = [DIR + 'bloodlines.lua'] + [p for p in sorted(glob.glob(DIR + 'internal/bloodlines/*.lua')) if '/strings_' not in p]
# from Lua and DFHack
KNOWN = set("""_G assert collectgarbage copyall defclass df dfhack dfhack_flags error getmetatable io ipairs
load loadfile math mkmodule next os package pairs pcall print printall qerror rawget rawset reqscript require
safecall select setmetatable string table tonumber tostring type utf8 xpcall xyz2pos pos2xyz same_xyz
DEFAULT_NIL NEWLINE""".split())
# read by DFHack, not by the mod
EXPORTED = {'OVERLAY_WIDGETS', 'isEnabled'}

luac = sys.argv[1] if len(sys.argv) > 1 else 'luac5.3'
sets, gets, sources = {}, {}, {}   # name -> first place; path -> text


def read_listing(path):
    out = subprocess.run([luac, '-l', '-p', path], capture_output=True)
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
                k = c if op == 'GETTABUP' else b
                q = re.match(r'_ENV "([^"]*)"', note)
                name = q.group(1) if k < 0 and q else reg.get(k)
                if name:
                    (gets if op == 'GETTABUP' else sets).setdefault(name, f'{path}:{lineno}')
            if op == 'GETTABUP':
                reg.pop(a, None)
        elif op == 'LOADK':
            q = re.match(r'"(.*)"$', note)
            reg[a] = q.group(1) if q else None
        elif not op.startswith(('SET', 'EQ', 'LT', 'LE', 'TEST', 'JMP', 'RETURN')):
            reg.pop(a, None)


for path in SOURCES:
    sources[path] = open(path, encoding='utf-8').read()
    read_listing(path)
if len(sets) < 100:
    sys.exit(f'only {len(sets)} globals found: the listing of {luac} was not understood')
bad = 0
for name, where in sorted(gets.items()):
    if name not in sets and name not in KNOWN and not name.startswith(('COLOR_', 'SC_')):
        print(f'{where}: {name} is read but never set')
        bad += 1
everything = '\n'.join(sources.values())
for name, where in sorted(sets.items()):
    # a name in quotes is called through a table of names (DAILY_STEPS)
    if name not in gets and name not in EXPORTED and "'%s'" % name not in everything:
        print(f'{where}: {name} is set but never read')
        bad += 1
for path, text in sources.items():
    for m in re.finditer(r'^local (?:function )?([\w, ]+?)\s*(?:=|\(|$|--)', text, re.M):
        for name in re.split(r'[,\s]+', m.group(1).strip()):
            if name in sets:
                print(f'{path}: {name} is a top-level local here, but also a global ({sets[name]})')
                bad += 1
print(f'globals ok: {len(sets)} set, {len(gets)} read in {len(SOURCES)} files' if not bad else f'{bad} problem(s)')
sys.exit(1 if bad else 0)
