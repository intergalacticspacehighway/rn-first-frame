# Four-way final, probe v3, launches without Instruments. usage: analyze.py <output dir of run-final.sh> Times: ms from process start (kernel start time).
#   first frame = the app's first commit (inside UIKit's _firstCommitBlock)
#   content     = first commit with >= 90% of the final view count; for Exact (few UIViews) the image check decides
import json, random, statistics as st, sys
F = sys.argv[1]
def load(key, prefix):
    rows = {}
    for l in open(f'{F}/{key}-probe.jsonl'):
        r = json.loads(l)
        if r['label'].startswith(prefix) and r.get('commits'):
            rows[int(r['label'].rsplit('-', 1)[1])] = r
    return {i: r for i, r in rows.items() if i >= 2}  # first counted launch dropped
first = lambda r: next(c for c in r['commits'] if c[2] == 0)
def content(r, key, img_first):
    if key == 'exact' and img_first: return first(r)
    return next(c for c in r['commits'] if c[1] >= 0.9 * r['final'])
q = lambda v, f: sorted(v)[int(round(f * (len(v) - 1)))]
img = json.load(open(f'{F}/imgcheck.json'))
names = {'rn': 'RN + patch (earlywait)', 'exact': 'Exact', 'uikit': 'UIKit (Auto Layout)', 'uikitframes': 'UIKit (frames)', 'nitro': 'Nitro UI'}
rn_all = []; out = {}
for key in ['exact', 'uikit', 'uikitframes', 'nitro']:
    a = load(key, f'q-{key}-'); b = load('rn', f'q-rn{key}-')
    ca = {i: content(r, key, img.get(key)) [0] for i, r in a.items()}
    cb = {i: content(r, 'rn', True)[0] for i, r in b.items()}
    rn_all += list(cb.values())
    pairs = [cb[i] - ca[i] for i in sorted(set(ca) & set(cb))]
    random.seed(1)
    boot = sorted(st.median(random.choices(pairs, k=len(pairs))) for _ in range(5000))
    fa = [first(r)[0] for r in a.values()]
    out[key] = dict(n=len(a), first=st.median(fa), content=st.median(list(ca.values())), lo=min(ca.values()), hi=max(ca.values()),
        iqr=(q(list(ca.values()), .25), q(list(ca.values()), .75)), rn_same_block=st.median(list(cb.values())),
        diff=st.median(pairs), ci=(boot[124], boot[4874]), rn_wins=sum(d < 0 for d in pairs), npairs=len(pairs),
        thermal=sorted(set(r['thermal'] for r in a.values()) | set(r['thermal'] for r in b.values())),
        views=sorted(set(int(content(r, key, img.get(key))[1]) for r in a.values())), fviews=sorted(set(int(first(r)[1]) for r in a.values())))
for key, o in out.items():
    print(f"{names[key]:<22} n={o['n']:2d} first {o['first']:6.1f}  content {o['content']:6.1f} [IQR {o['iqr'][0]:.1f}-{o['iqr'][1]:.1f}, min {o['lo']:.1f}, max {o['hi']:.1f}]"
          f"  views first {o['fviews']} content {o['views']} | RN same block {o['rn_same_block']:6.1f}  RN-{key} {o['diff']:+.1f} CI [{o['ci'][0]:+.1f},{o['ci'][1]:+.1f}] RN faster {o['rn_wins']}/{o['npairs']}  thermal {o['thermal']}")
print(f"{names['rn']:<22} n={len(rn_all)} content median {st.median(rn_all):.1f} [IQR {q(rn_all,.25):.1f}-{q(rn_all,.75):.1f}, min {min(rn_all):.1f}, max {max(rn_all):.1f}]")
