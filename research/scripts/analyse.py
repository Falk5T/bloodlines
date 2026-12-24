#!/usr/bin/env python3
"""Works out every table and figure of the study from the files in data/.

Run it from the research folder: python3 scripts/analyse.py
Needs matplotlib for the figures; the tables only need Python.
"""
import collections, csv, math, random, statistics as st, sys

random.seed(20261223)
SPECIES = ['CHEETAH', 'REINDEER', 'HORSE', 'DOG', 'WATER_BUFFALO', 'ELK_BIRD', 'DRALTHA', 'SHEEP', 'PIG']
NAME = {s: s.replace('_', ' ').capitalize() for s in SPECIES}


def read(name):
    with open('data/' + name, encoding='utf-8') as f:
        return list(csv.DictReader(f))


def wilson(k, n, z=1.96):
    p, d = k / n, 1 + z * z / n
    mid, half = (p + z * z / (2 * n)) / d, z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return 100 * (mid - half), 100 * (mid + half)


def binom_p(k, n):
    """Exact two-sided test against 50 %."""
    k = max(k, n - k)
    return min(1.0, 2 * sum(math.comb(n, i) for i in range(k, n + 1)) / 2 ** n)


def fights():
    rows, out = collections.defaultdict(list), {}
    for r in read('fights.csv'):
        rows[r['condition']].append(r)
    for c, l in rows.items():
        a, b = (sum(r['winner'] == w for r in l) for w in ('first', 'second'))
        half = []
        for t in ('normal', 'war'):
            x, y = (sum(r['winner'] == w and r['training'] == t for r in l) for w in ('first', 'second'))
            half.append((x, y))
        out[c] = dict(a=a, b=b, none=len(l) - a - b, win=100 * a / (a + b), ci=wilson(a, a + b), p=binom_p(a, a + b), half=half,
                      ticks=st.median(int(r['ticks']) for r in l if r['winner'] in ('first', 'second')))
    # Holm's correction for the number of conditions
    worst = 0
    for i, c in enumerate(sorted(out, key=lambda c: out[c]['p'])):
        worst = max(worst, min(1.0, out[c]['p'] * (len(out) - i)))
        out[c]['holm'] = worst
    return out


def races():
    g = collections.defaultdict(list)
    for r in read('races_42_tiles.csv'):
        g[r['species'], r['condition'], r['gait']].append(int(r['ticks']))
    return g


def boot(slow, fast, n=10000):
    """95 % bootstrap range of how much faster the second group is, from the medians."""
    v = sorted(st.median(random.choices(slow, k=len(slow))) / st.median(random.choices(fast, k=len(fast))) - 1 for _ in range(n))
    return 100 * v[int(.025 * n)], 100 * v[int(.975 * n)]


def tables():
    f = fights()
    print('FIGHTS', sum(v['a'] + v['b'] + v['none'] for v in f.values()), 'without a winner', sum(v['none'] for v in f.values()))
    for c in sorted(f):
        v = f[c]
        print('%-44s %3d:%-3d none %2d  %5.1f %%  (%.0f-%.0f)  Holm p %.3g  normal %d:%d war %d:%d  ticks %d' % (
            c, v['a'], v['b'], v['none'], v['win'], *v['ci'], v['holm'], *v['half'][0], *v['half'][1], v['ticks']))
    g = races()
    print('\nRACES over 42 tiles', sum(map(len, g.values())))
    for gait in ('sprint', 'normal'):
        for s in SPECIES:
            lo, b, h = (g[s, c, gait] for c in ('Str+Agi 100', 'base', 'Str+Agi 2000'))
            m = [st.median(x) for x in (lo, b, h)]
            print('%-7s %-14s 100: %5.1f  1000: %5.1f  2000: %5.1f  saved %5.1f  faster %3.0f %% (%.0f to %.0f)  ticks per tile %.2f -> %.2f' % (
                gait, s, *m, m[1] - m[2], 100 * (m[1] / m[2] - 1), *boot(b, h), m[1] / 42, m[2] / 42))
    print()
    for (s, c) in sorted({k[:2] for k in g}):
        print('%-14s %-22s sprint %5.1f (%d-%d)  normal %5.1f (%d-%d)' % (s, c, *[x for t in ('sprint', 'normal') for x in (st.median(g[s, c, t]), min(g[s, c, t]), max(g[s, c, t]))]))
    d = collections.defaultdict(list)
    for r in read('races_1200_ticks.csv'):
        d[r['species'], r['condition']].append(r)
    print('\nLONG SPRINTS', sum(map(len, d.values())))
    for k in sorted(d):
        l = d[k]
        t, w = [int(r['tiles']) for r in l], [int(r['first_on_ground']) for r in l if r['first_on_ground']]
        print('%-9s %-22s n %2d  tiles %4.0f (%d-%d)  exhaustion %4.0f  on the ground %d, median tick %s' % (
            *k, len(l), st.mean(t), min(t), max(t), st.mean(int(r['exhaustion']) for r in l), len(w), st.median(w) if w else '-'))


INK, SOFT, GRID = '#191919', '#666666', '#e4e4e4'


def figures():
    import matplotlib
    matplotlib.use('Agg')
    import matplotlib.pyplot as plt
    plt.rcParams.update({'font.family': 'DejaVu Sans', 'font.size': 11, 'text.color': INK, 'axes.labelcolor': SOFT, 'xtick.color': SOFT, 'ytick.color': INK,
                         'axes.edgecolor': GRID, 'axes.grid': True, 'grid.color': GRID, 'grid.linewidth': 1, 'axes.axisbelow': True})

    def start(w, h, title, sub):
        fig, ax = plt.subplots(figsize=(w, h), dpi=160)
        for s in ('top', 'right', 'left', 'bottom'):
            ax.spines[s].set_visible(False)
        ax.tick_params(length=0)
        fig.text(.02, .975, title, fontsize=14, fontweight='bold', va='top')
        fig.text(.02, .975 - .36 / h, sub, fontsize=10.5, color=SOFT, va='top')
        return fig, ax

    # 1: fights
    f = fights()
    rows = [('Strength, with its muscle mass', 'Strength'), ('Kinesthetic sense',) * 2, ('Endurance',) * 2, ('Spatial sense',) * 2, ('Willpower',) * 2,
            ('Agility',) * 2, ('Toughness',) * 2, ('Recuperation',) * 2, ('Disease resistance',) * 2, ('All nine together', 'All nine')]
    fig, ax = start(9, 6.4, 'Values above 2000 still win fights', 'Share of fights won by the better dog, with 95 % range. 50 % = no effect.')
    for i, (lab, key) in enumerate(rows):
        for dy, col, c in ((-.15, '#257de0', key + ' 2000 v 1000'), (.15, '#f47230', key + ' 2700 v 2000')):
            v = f[c]
            ax.plot(v['ci'], [i + dy] * 2, color=col, lw=2, solid_capstyle='round')
            ax.plot(v['win'], i + dy, 'o', ms=9, color=col, mec='white', mew=1.5)
    ax.axvline(50, color=SOFT, lw=1.5, dashes=(6, 4), zorder=1)
    ax.set_yticks(range(len(rows)), [r[0] for r in rows]); ax.invert_yaxis(); ax.grid(axis='y', visible=False)
    ax.set_xlim(35, 101); ax.set_xticks(range(40, 101, 10), ['%d %%' % x for x in range(40, 101, 10)])
    ax.plot([], [], 'o', ms=9, color='#257de0', label='2000 against 1000'); ax.plot([], [], 'o', ms=9, color='#f47230', label='2700 against 2000')
    ax.legend(loc='lower center', bbox_to_anchor=(.5, -.16), ncol=2, frameon=False)
    fig.subplots_adjust(left=.29, right=.97, top=.86, bottom=.12); fig.savefig('figures/fights.png'); plt.close(fig)

    # 2: species
    g = races()
    fig, ax = start(9, 5.6, 'Every species has its own speed', 'Sprint over 42 tiles, median ticks of 10 runs. Further left = faster.')
    cols = {'Str+Agi 100': '#84b9f3', 'base': '#338ced', 'Str+Agi 2000': '#0e3d7e'}
    for i, s in enumerate(SPECIES):
        m = {c: st.median(g[s, c, 'sprint']) for c in cols}
        ax.plot([min(m.values()), max(m.values())], [i, i], color='#d0d0d0', lw=2, zorder=1)
        for c, col in cols.items():
            ax.plot(m[c], i, 'o', ms=10, color=col, mec='white', mew=1.5)
    ax.set_yticks(range(len(SPECIES)), [NAME[s] for s in SPECIES]); ax.invert_yaxis(); ax.grid(axis='y', visible=False)
    ax.set_xlim(0, 300); ax.set_xlabel('ticks')
    for c, lab in (('Str+Agi 2000', 'Strength and Agility 2000'), ('base', '1000 (average)'), ('Str+Agi 100', '100')):
        ax.plot([], [], 'o', ms=10, color=cols[c], label=lab)
    ax.legend(loc='lower center', bbox_to_anchor=(.45, -.27), ncol=3, frameon=False)
    fig.subplots_adjust(left=.17, right=.97, top=.85, bottom=.18); fig.savefig('figures/species.png'); plt.close(fig)

    # 3: what breeding gains
    gain = []
    for s in SPECIES:
        b, h = g[s, 'base', 'sprint'], g[s, 'Str+Agi 2000', 'sprint']
        gain.append((100 * (st.median(b) / st.median(h) - 1), boot(b, h), NAME[s]))
    gain.sort(reverse=True)
    fig, ax = start(9, 5, 'What breeding for speed gains', 'How much faster a sprint gets with Strength and Agility 2000 instead of 1000, with 95 % range.')
    ax.barh(range(len(gain)), [x[0] for x in gain], height=.5, color='#257de0')
    for i, (v, ci, n) in enumerate(gain):
        ax.plot(ci, [i, i], color=INK, lw=1.5, solid_capstyle='round')
        ax.text(max(ci[1], v) + 1, i, '%.0f %%' % v, va='center')
    ax.set_yticks(range(len(gain)), [x[2] for x in gain]); ax.invert_yaxis(); ax.grid(axis='y', visible=False)
    ax.set_xlim(0, 56); ax.set_xticks(range(0, 51, 10), ['%d %%' % x for x in range(0, 51, 10)])
    fig.subplots_adjust(left=.17, right=.97, top=.84, bottom=.08); fig.savefig('figures/gain.png'); plt.close(fig)

    # 4: mass
    fig, ax = start(9, 4.8, 'Light for its frame means faster', 'Sprint time compared to the same species at its usual mass, attributes 1000. Lower = faster.')
    for s, col in (('DOG', '#257de0'), ('HORSE', '#f47230')):
        base, pts = st.median(g[s, 'base', 'sprint']), [(1.04, 100)]
        for r in (.3, .5, .7, .85, 1.2, 1.5, 2, 3):
            pts.append((r, 100 * st.median(g[s, 'mass x%g' % r, 'sprint']) / base))
        pts.sort()
        ax.plot(*zip(*pts), '-o', color=col, lw=2, ms=8, mec='white', mew=1.5, label=NAME[s])
    ax.axhline(100, color=SOFT, lw=1.5, dashes=(6, 4), zorder=1)
    ax.set_xlabel('body mass, times the frame (usual: 1.04)'); ax.set_ylim(80, 115); ax.set_yticks(range(80, 116, 5), ['%d %%' % y for y in range(80, 116, 5)])
    ax.legend(loc='lower right', frameon=False)
    fig.subplots_adjust(left=.09, right=.97, top=.83, bottom=.12); fig.savefig('figures/mass.png'); plt.close(fig)


tables()
if '--tables' not in sys.argv:
    figures()
