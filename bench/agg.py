import sys, xml.etree.ElementTree as ET, re, collections
def load(path):
    root = ET.parse(path).getroot(); ids = {}
    for e in root.iter():
        if e.get('id'): ids[e.get('id')] = e
    R = lambda e: ids[e.get('ref')] if e is not None and e.get('ref') else e
    out = []
    for row in root.iter('row'):
        th = R(row.find('thread')); bt = row.find('tagged-backtrace')
        if th is None or bt is None: continue
        out.append((th.get('fmt'), [R(f).get('name') or '?' for f in R(bt).findall('frame')]))
    return out
anchor = sys.argv[1]; depth = int(sys.argv[2]); files = sys.argv[3:]
c = collections.Counter(); total = 0
for f in files:
    for th, fr in load(f):
        if 'Main Thread' not in th: continue
        if not any(anchor in x for x in fr): continue
        total += 1
        # frames from root side below the anchor
        idx = max(i for i, x in enumerate(fr) if anchor in x)
        below = [re.sub(r'\(.*', '', x)[:80] for x in reversed(fr[:idx])]
        key = ' > '.join(below[:depth]) if below else '(self)'
        c[key] += 1
print(f'{total} samples under {anchor}')
for k, v in c.most_common(25): print(f'{v:4d}  {k}')
