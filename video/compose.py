# Side-by-side launch video: two iPhone screen recordings, aligned on the start of iOS's launch animation.
# usage: compose.py out.mp4 <left.mov> <left_start_s> <left_title> <left_note> <right.mov> <right_start_s> <right_title> <right_note>
# <start_s>: time of the launch animation's first frame in that recording (from screenrec's CSV).
import subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

out = sys.argv[1]
clips = [sys.argv[2:6], sys.argv[6:10]]
FPS = 60
H = 900                                       # height of each phone clip, in pixels
PRE, POST = 0.30, 1.20                        # real-time part: seconds before / after the animation start
SLOW_FROM, SLOW_TO, SLOW = -0.05, 0.60, 4     # slow-motion part: window around the start, and factor
HOLD = 1.5                                    # final still, seconds

def frames(path, start):
    """Frames from start-PRE to start+POST at a constant FPS, scaled to height H."""
    t0 = max(0.0, start - PRE)
    cmd = ['ffmpeg', '-v', 'error', '-ss', f'{t0:.3f}', '-i', path, '-t', f'{PRE + POST + 0.1:.3f}',
           '-vf', f'fps={FPS},scale=-2:{H}', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-']
    raw = subprocess.run(cmd, capture_output=True, check=True).stdout
    probe = subprocess.run(['ffprobe', '-v', 'error', '-select_streams', 'v:0', '-show_entries', 'stream=width,height',
                            '-of', 'csv=p=0', path], capture_output=True, text=True, check=True).stdout
    sw, sh = (int(x) for x in probe.strip().split(','))
    w = round(sw * H / sh / 2) * 2
    n = len(raw) // (w * H * 3)
    arr = np.frombuffer(raw[: n * w * H * 3], np.uint8).reshape(n, H, w, 3)
    return arr, start - t0  # frames, and where the animation start is inside them (seconds)

data = [frames(c[0], float(c[1])) for c in clips]
w = data[0][0].shape[2]
GAP, TOP, BOTTOM, SIDE = 60, 150, 136, 40
W = SIDE * 2 + w * 2 + GAP
HT = TOP + H + BOTTOM
font = lambda size: ImageFont.truetype('/System/Library/Fonts/SFNS.ttf', size)
f_title, f_note, f_big, f_small, f_foot = font(40), font(26), font(32), font(22), font(15)

def clip_frame(k, t):
    arr, off = data[k]
    i = int(round((t + off) * FPS))
    return arr[max(0, min(i, len(arr) - 1))]

def compose(t, caption):
    img = Image.new('RGB', (W, HT), (16, 16, 18))
    d = ImageDraw.Draw(img)
    for k in range(2):
        x = SIDE + k * (w + GAP)
        img.paste(Image.fromarray(clip_frame(k, t)), (x, TOP))
        title, note = clips[k][2], clips[k][3]
        tw = d.textlength(title, font=f_title)
        d.text((x + (w - tw) / 2, 28), title, font=f_title, fill=(255, 255, 255))
        nw = d.textlength(note, font=f_note)
        d.text((x + (w - nw) / 2, 92), note, font=f_note, fill=(170, 200, 255))
    timer = f'{t * 1000:+.0f} ms from the start of the launch animation'
    tw = d.textlength(timer, font=f_big)
    d.text(((W - tw) / 2, TOP + H + 22), timer, font=f_big, fill=(255, 255, 255))
    cw = d.textlength(caption, font=f_small)
    d.text(((W - cw) / 2, TOP + H + 66), caption, font=f_small, fill=(160, 160, 160))
    fn = 'Probe: ms from process start to the first committed frame (full screen in both). iPhone 15 Pro Max, Release builds.'
    fw = d.textlength(fn, font=f_foot)
    d.text(((W - fw) / 2, TOP + H + 98), fn, font=f_foot, fill=(120, 120, 120))
    return np.ascontiguousarray(np.asarray(img)).tobytes()

enc = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{HT}',
                        '-r', str(FPS), '-i', '-', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20',
                        '-movflags', '+faststart', out], stdin=subprocess.PIPE)
# 1. Real time.
for j in range(int((PRE + POST) * FPS)):
    enc.stdin.write(compose(j / FPS - PRE, 'real time'))
# 2. The same launch, slower.
for j in range(int((SLOW_TO - SLOW_FROM) * FPS)):
    frame = compose(SLOW_FROM + j / FPS, f'{SLOW}x slower')
    for _ in range(SLOW):
        enc.stdin.write(frame)
# 3. Final still.
last = compose(POST, 'final screen')
for _ in range(int(HOLD * FPS)):
    enc.stdin.write(last)
enc.stdin.close()
enc.wait()
print('wrote', out, f'{W}x{HT}')
