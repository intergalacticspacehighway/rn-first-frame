# usage: imgcheck.py <output dir of run-final.sh>. For each app: % of pixels that differ between each commit image and the final image. Writes imgcheck.json:
# key -> true when commit 1 already matches the final screen (< 1% differs).
import sys, json, numpy as np
from PIL import Image
F = sys.argv[1]; res = {}
for key in ['rn', 'exact', 'uikit', 'uikitframes', 'nitro']:
    try: fin = np.asarray(Image.open(f'{F}/img/{key}-final.png').convert('RGB')).astype(int)
    except FileNotFoundError: print(key, 'no final image'); continue
    line = []
    for k in (1, 2, 3):
        try: a = np.asarray(Image.open(f'{F}/img/{key}-commit{k}.png').convert('RGB')).astype(int)
        except FileNotFoundError: continue
        d = (np.abs(a - fin).sum(axis=2) > 30).mean() * 100; line.append(f'commit{k} {d:5.1f}%')
        if k == 1: res[key] = bool(d < 1)
    print(f'{key:12s}', '  '.join(line))
json.dump(res, open(f'{F}/imgcheck.json', 'w'))
