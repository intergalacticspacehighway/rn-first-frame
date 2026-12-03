import json, sys, statistics as st
def summary(path, skip=1):
    rows = [json.loads(l) for l in open(path)][skip:]
    keys = ['probeLoaded', 'didFinishLaunching', 'firstFrame', 'content', 'firstToContent']
    vals = {k: [] for k in keys}; inFirst = 0; finals = []
    for r in rows:
        ev = r['events']; final = r['final']; finals.append(final)
        first = next((t for t, n in ev if n > 0), None)
        content = next((t for t, n in ev if n >= 0.9 * final), None)
        m = r['marks']
        vals['probeLoaded'].append(m.get('probeLoaded')); vals['didFinishLaunching'].append(m.get('didFinishLaunching'))
        vals['firstFrame'].append(first); vals['content'].append(content); vals['firstToContent'].append(content - first)
        inFirst += (content == first)
    label = rows[0]['label']
    med = lambda k: st.median(vals[k])
    print(f"{label:<22} n={len(rows):<3} views={st.median(finals):<5.0f} "
          + "  ".join(f"{k}={med(k):7.1f}" for k in keys)
          + f"  contentInFirstFrame={inFirst}/{len(rows)}  content[min..max]={min(vals['content']):.0f}..{max(vals['content']):.0f}")
for p in sys.argv[1:]: summary(p)
