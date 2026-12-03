# One 1080x1350 video for X: the two launches side by side with a ms timer, then an end card with the medians.
# usage: compose_tweet.py out.mp4 <left.mov> <left_start_s> <left_ms> <right.mov> <right_start_s> <right_ms> \
#                         <left_median_ms> <right_median_ms> <n_per_app>
import subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

out = sys.argv[1]
L = dict(path=sys.argv[2], start=float(sys.argv[3]), ms=float(sys.argv[4]), title='Nitro UI')
R = dict(path=sys.argv[5], start=float(sys.argv[6]), ms=float(sys.argv[7]), title='React Native + patch')
MED_L, MED_R, N = float(sys.argv[8]), float(sys.argv[9]), int(sys.argv[10])

W, HT, FPS = 1080, 1350, 60
PH = 980                       # phone clip height
PRE, POST = 0.30, 1.20         # real time: seconds before / after the animation start
SLOW_FROM, SLOW_TO, SLOW = -0.05, 0.60, 4
HOLD, CARD = 1.0, 3.5
BG, WHITE, GREY, DIM = (12, 12, 14), (255, 255, 255), (165, 165, 170), (110, 110, 115)
NITRO_C, RN_C = (255, 170, 90), (97, 218, 251)
font = lambda size, bold=False: ImageFont.truetype('/System/Library/Fonts/SFNS.ttf', size)

def load(c):
    t0 = max(0.0, c['start'] - PRE)
    sw, sh = (int(x) for x in subprocess.run(['ffprobe', '-v', 'error', '-select_streams', 'v:0', '-show_entries',
              'stream=width,height', '-of', 'csv=p=0', c['path']], capture_output=True, text=True, check=True).stdout.strip().split(','))
    w = round(sw * PH / sh / 2) * 2
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-ss', f'{t0:.3f}', '-i', c['path'], '-t', f'{PRE + POST + 0.1:.3f}',
                          '-vf', f'fps={FPS},scale={w}:{PH}', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'],
                         capture_output=True, check=True).stdout
    n = len(raw) // (w * PH * 3)
    c['frames'] = np.frombuffer(raw[: n * w * PH * 3], np.uint8).reshape(n, PH, w, 3)
    c['off'] = c['start'] - t0
    c['w'] = w

for c in (L, R):
    load(c)
w = L['w']
GAP = 40
X0 = (W - 2 * w - GAP) // 2
TOP = 150

def frame_at(c, t):
    i = int(round((t + c['off']) * FPS))
    return c['frames'][max(0, min(i, len(c['frames']) - 1))]

def centered(d, y, text, f, fill, x0=0, width=W):
    tw = d.textlength(text, font=f)
    d.text((x0 + (width - tw) / 2, y), text, font=f, fill=fill)

def launch_frame(t, caption):
    img = Image.new('RGB', (W, HT), BG)
    d = ImageDraw.Draw(img)
    centered(d, 26, 'App launch: first screen with content', font(44), WHITE)
    centered(d, 88, 'iPhone 15 Pro Max · Release builds · same app in both', font(26), GREY)
    for k, c in enumerate((L, R)):
        x = X0 + k * (w + GAP)
        img.paste(Image.fromarray(frame_at(c, t)), (x, TOP))
        color = NITRO_C if k == 0 else RN_C
        centered(d, TOP + PH + 14, c['title'], font(30), color, x, w)
    centered(d, TOP + PH + 60, f'{t * 1000:+.0f} ms', font(52), WHITE)
    centered(d, TOP + PH + 124, caption + '  ·  time from the start of the launch animation', font(22), DIM)
    return np.asarray(img).tobytes()

def end_card():
    img = Image.new('RGB', (W, HT), BG)
    d = ImageDraw.Draw(img)
    centered(d, 150, 'Time to first screen with content', font(52), WHITE)
    centered(d, 220, f'median of {N} warm launches each', font(30), GREY)
    rows = [('Nitro UI', MED_L, NITRO_C), ('React Native + patch', MED_R, RN_C)]
    y = 400
    longest = max(MED_L, MED_R)
    for title, ms, color in rows:
        centered(d, y, title, font(40), color)
        centered(d, y + 58, f'{ms:.0f} ms', font(110), WHITE)
        bar = int(800 * ms / longest)
        d.rounded_rectangle(((W - 800) / 2, y + 200, (W - 800) / 2 + bar, y + 226), radius=13, fill=color)
        y += 300
    diff = MED_L - MED_R
    centered(d, y + 10, f'React Native: {diff:.0f} ms faster ({diff / MED_L * 100:.0f}%)', font(36), WHITE)
    centered(d, y + 60, 'Both show the full screen in their first frame.', font(26), GREY)
    centered(d, HT - 150, 'Measured from process start to the first committed frame (an in-app probe).', font(22), DIM)
    centered(d, HT - 115, 'Same screen in both apps. iPhone 15 Pro Max, Release builds.', font(22), DIM)
    return np.asarray(img).tobytes()

enc = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{HT}',
                        '-r', str(FPS), '-i', '-', '-c:v', 'libx264', '-profile:v', 'high', '-pix_fmt', 'yuv420p',
                        '-crf', '18', '-movflags', '+faststart', out], stdin=subprocess.PIPE)
for j in range(int((PRE + POST) * FPS)):
    enc.stdin.write(launch_frame(j / FPS - PRE, 'real time'))
for j in range(int((SLOW_TO - SLOW_FROM) * FPS)):
    f = launch_frame(SLOW_FROM + j / FPS, f'{SLOW}x slower')
    for _ in range(SLOW):
        enc.stdin.write(f)
last = launch_frame(POST, 'final screen')
for _ in range(int(HOLD * FPS)):
    enc.stdin.write(last)
card = end_card()
for _ in range(int(CARD * FPS)):
    enc.stdin.write(card)
enc.stdin.close()
enc.wait()
print('wrote', out)
