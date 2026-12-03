# Per traced launch (Animation Hitches + probe v3). Times are ms from the start of launch (first life-cycle phase).
#   firstFrame: end of Apple's "Initial Frame Rendering" phase (the app's first commit).
#   content:    end of the commit with >= 90% of the final views. If it is the first commit, it is firstFrame.
#               Otherwise the probe's commit time is mapped to the trace clock (probe first commit = end of the
#               initial frame), and the content is the end of the last app update that ends at or before it.
import json, sys, xml.etree.ElementTree as ET, subprocess
def rows(trace, schema):
    xml = subprocess.run(['xcrun', 'xctrace', 'export', '--input', trace, '--xpath',
                          f'/trace-toc/run[@number="1"]/data/table[@schema="{schema}"]'], capture_output=True, text=True).stdout
    root = ET.fromstring(xml); ids = {}
    for e in root.iter():
        if e.get('id'): ids[e.get('id')] = e
    R = lambda e: ids[e.get('ref')] if e is not None and e.get('ref') else e
    cols = [c.find('mnemonic').text for c in root.iter('col')]
    return [{c: (R(v).get('fmt') or '', R(v).text) for c, v in zip(cols, row)} for row in root.iter('row')]
ms = lambda d, k: int(d[k][1]) / 1e6
trace, app, probe_file, label = sys.argv[1:5]
lc = rows(trace, 'life-cycle-period')
t0 = ms(lc[0], 'start')
ifr = [d for d in lc if 'Initial Frame Rendering' in d['period'][0]][0]
ifr_end = ms(ifr, 'start') + ms(ifr, 'duration')
probe = [json.loads(l) for l in open(probe_file) if json.loads(l)['label'] == label][-1]
commits = probe['commits']
first = next(c for c in commits if c[2] == 0)
content = next(c for c in commits if c[1] >= 0.9 * probe['final'])
offset = first[0] - ifr_end
out = {'label': label, 'app': app, 'firstFrame': round(ifr_end - t0, 2), 'firstViews': int(first[1]),
       'contentViews': int(content[1]), 'final': probe['final'], 'thermal': probe['thermal'],
       'probeFirstFromProcStart': first[0]}
if content is first:
    out['content'] = out['firstFrame']; out['gap'] = 0
else:
    mapped = content[0] - offset
    ends = sorted(ms(d, 'start') + ms(d, 'duration') for d in rows(trace, 'hitches-updates'))
    end = max(e for e in ends if e <= mapped + 0.5)
    out['content'] = round(end - t0, 2)
    out['gap'] = round(mapped - end, 2)  # update link fires ~2.5-2.8 ms after the update ends
print(json.dumps(out))
