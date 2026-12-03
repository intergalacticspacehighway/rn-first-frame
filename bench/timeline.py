import sys, xml.etree.ElementTree as ET, re
root = ET.parse(sys.argv[1]).getroot()
ids = {}
for e in root.iter():
    if e.get('id'): ids[e.get('id')] = e
R = lambda e: ids[e.get('ref')] if e is not None and e.get('ref') else e
rows = []
for row in root.iter('row'):
    t = R(row.find('sample-time')); th = R(row.find('thread'))
    bt = row.find('tagged-backtrace'); bt = R(bt) if bt is not None else None
    if t is None or th is None or bt is None: continue
    frames = [R(f).get('name') or '?' for f in bt.findall('frame')]
    rows.append((int(t.text), th.get('fmt'), frames))
rows.sort(); t0 = rows[0][0]
want = sys.argv[2]; lo, hi = float(sys.argv[3]), float(sys.argv[4])
KEY = re.compile(r'facebook::react|RCT|hermes|yoga|UIManager|Surface|SceneDelegate|AppDelegate|CA::|UIView|UIScene|UIApplication|CoreText|TextKit|NSLayoutManager|NSAttributed|Hermes|BenchProbe|Swift')
def short(s): return re.sub(r'\(.*', '', s)[:70]
for t, th, fr in rows:
    ms = (t - t0) / 1e6
    if want not in th or ms < lo or ms > hi: continue
    keys = [short(f) for f in fr if KEY.search(f)]
    # leaf, then up to 4 interesting frames from leaf side
    print(f'{ms:6.1f} | {short(fr[0]):<40} | ' + ' < '.join(keys[:4]))
