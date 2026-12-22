# Bloodlines developer tool.
# Adds/refreshes trailing comments with the English text after T('key') / TC('key') calls,
# or checks them (--check). Lines with more than two text calls or an unrelated
# trailing comment are left alone.
import glob, re, sys
MOD = 'bloodlines/scripts_modinstalled/'   # run from the repository root
SOURCES = [MOD + 'bloodlines.lua'] + [p for p in sorted(glob.glob(MOD + 'internal/bloodlines/*.lua')) if '/strings_' not in p]
strs = open(MOD + 'internal/bloodlines/strings_en.lua', encoding='utf-8').read()
EN = {}
for m in re.finditer(r"^\s+([a-zA-Z_0-9]+)\s*=\s*(['\"])(.*?)\2,\s*(--.*)?$", strs, re.M):
    EN[m.group(1)] = m.group(3).replace("\\'", "'")
def short(t):
    t = t.strip()
    return t if len(t) <= 48 else t[:45].rstrip() + '...'
CALL = re.compile(r"\bTC?\('([a-zA-Z_0-9]+)'")
MARK = ' -- EN: '
def process(path, check):
    src = open(path, encoding='utf-8').read().split('\n')
    out, bad = [], []
    for n, line in enumerate(src, 1):
        code = line.split(MARK)[0].rstrip()
        keys = [k for k in CALL.findall(code) if k in EN]
        want = None
        if 1 <= len(keys) <= 2 and '--' not in code:
            want = code + MARK + ' | '.join('"%s"' % short(EN[k]) for k in keys)
        if check:
            if MARK in line and line != want: bad.append(n)
            out.append(line)
        else:
            out.append(want or code if (want or MARK in line) else line)
    if check:
        if bad: print('%s: outdated EN comments on lines %s' % (path, bad))
        return not bad
    open(path, 'w', encoding='utf-8').write('\n'.join(out))
if __name__ == '__main__':
    check = '--check' in sys.argv
    results = [process(path, check) for path in SOURCES]
    if check:
        ok = all(results)
        if ok: print('comments ok (%d files)' % len(SOURCES))
        sys.exit(0 if ok else 1)
