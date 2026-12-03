"""Builds Squint's two example images from a CC0 portrait photo.
Source: "Joerie Orlov, kop" (1986), Rob Croes / Anefo, Nationaal Archief, CC0.
https://commons.wikimedia.org/wiki/File:Joerie_Orlov_,_kop,_Bestanddeelnr_933-8226_(headshot).jpg
Usage: python3 make_photo_examples.py orlov.jpg OUTDIR
Writes example-reference.jpg (600x450 photo) and example-drawing.jpg (a beginner's pencil study of it,
photographed at a slight angle on a desk)."""
import sys, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as ndi

src, out = sys.argv[1], sys.argv[2]
rng = np.random.default_rng(7)
a = np.asarray(Image.open(src).convert('L')).astype(np.float64) / 255.0

# ---- reference: crop off the white wall strip, pad the sides with the wall tone to reach 4:3 ----
a = a[300:1723, 0:1598]
h, w = a.shape
W2 = int(round(h * 4 / 3))
padL = (W2 - w) // 2 + 40
canvas = np.empty((h, W2))
wall_l = ndi.gaussian_filter(np.median(a[:, :40], axis=1), 25)       # wall tone along the left edge
wall_r = ndi.gaussian_filter(np.median(a[:, -40:], axis=1), 25)
canvas[:, :padL] = wall_l[:, None]
canvas[:, padL + w:] = wall_r[:, None]
canvas[:, padL:padL + w] = a
# feather the seams so the padding reads as more wall
for side, col in ((0, padL), (1, padL + w)):
    k = 60
    for i in range(k):
        t = (i + 1) / (k + 1)
        if side == 0:
            c = col + i; canvas[:, c] = canvas[:, c] * t + wall_l * (1 - t)
        else:
            c = col - 1 - i; canvas[:, c] = canvas[:, c] * t + wall_r * (1 - t)
grain = ndi.gaussian_filter(rng.normal(0, 0.035, canvas.shape), 1.2)
canvas[:, :padL] += grain[:, :padL]; canvas[:, padL + w:] += grain[:, padL + w:]
ref = np.asarray(Image.fromarray((canvas.clip(0, 1) * 255).astype(np.uint8)).resize((600, 450), Image.LANCZOS)).astype(float) / 255
V = ref
Image.fromarray(np.stack([V * 262, V * 252, V * 238], -1).clip(0, 255).astype(np.uint8)).save(os.path.join(out, 'example-reference.jpg'), quality=88)

# ---- a beginner's pencil study: outlines first, timid shading, no real darks, wall left blank ----
Vs = ndi.gaussian_filter(V, 1.6)
wall = np.median(np.concatenate([Vs[:, :25].ravel(), Vs[:, -25:].ravel()]))
tex = ndi.uniform_filter(np.abs(V - ndi.gaussian_filter(V, 2)), 9)          # hair and skin texture
fig = (np.abs(Vs - wall) > 0.07) | (tex > 0.03)
fig = ndi.binary_closing(fig, iterations=6); fig = ndi.binary_fill_holes(fig)
fig = ndi.binary_opening(fig, iterations=4)
fig[:, 535:] = False   # right edge: wall seam, not the figure
lab, n = ndi.label(fig); sizes = ndi.sum(fig, lab, range(1, n + 1))
fig = lab == (1 + int(np.argmax(sizes)))
fig = ndi.gaussian_filter(fig.astype(float), 2.5)

PW, PH = 560, 420
s = 600 / PW
yy, xx = np.mgrid[0:PH, 0:PW]
X = np.clip((xx * s).astype(int), 0, 599); Y = np.clip((yy * s).astype(int), 0, 449)
Vo = ndi.gaussian_filter(V, 3.0)[Y, X]; F = fig[Y, X]
hatch = 0.55 + 0.45 * np.sin((xx + yy) * 0.95)
# timid: tones follow the photo, but lighter overall and the darkest darks stop one shade short.
# (Squint reads pencil darkness relative to the white paper, so 0.7 darkness = its darkest shade.)
lo, hi = np.percentile(Vo, 2), np.percentile(Vo, 98)
t = np.clip((Vo - lo) / (hi - lo), 0, 1)
t = np.maximum(t, 0.30) ** 0.88
K = float(os.environ.get('SQ_K', '0.8'))
dark = K * (1 - t) * (0.85 + 0.15 * hatch)
# the background wash stops short of the paper edges, the way people leave a margin
edge = np.minimum.reduce([xx, PW - 1 - xx, yy, PH - 1 - yy]).astype(float)
wobble = 10 * np.sin(xx * 0.05) + 8 * np.sin(yy * 0.07 + 1.3)
fade = np.clip((edge + wobble - 22) / 30, 0, 1)
figfade = np.clip((PH - 1 - yy + wobble - 12) / 26, 0, 1)    # the jacket trails off before the bottom edge
dark = dark * np.maximum(F * figfade, fade)
paper = 0.94 + rng.uniform(-0.015, 0.015, (PH, PW))
img = paper * (1 - dark)
# outlines: edges of the smoothed photo, thinned to the strongest
E = ndi.gaussian_filter(V, 2.2)
gm = np.hypot(ndi.sobel(E, 0), ndi.sobel(E, 1))
# pencil lines: difference-of-Gaussians picks out the thin dark features (eyes, creases, mouth, nostrils)
dog = ndi.gaussian_filter(V, 1.4) - ndi.gaussian_filter(V, 2.6)
line = np.clip((-dog - 0.018) / 0.03, 0, 1) * (fig > 0.6)
line = ndi.gaussian_filter(line, 0.6)[Y, X]
Fb = F > 0.5
contour = (Fb & ~ndi.binary_erosion(Fb, iterations=2)).astype(float)
contour[-4:, :] = 0; contour[:4, :] = 0   # the paper edge isn't an outline
contour = ndi.gaussian_filter(contour, 0.7) * figfade * np.clip((yy - 14) / 10, 0, 1)   # no outline along the paper edge
ink = np.clip(np.maximum(line * 0.85, contour * 0.9), 0, 1)
img = img * (1 - 0.48 * ink)
pil = Image.fromarray((np.stack([img * 255, img * 252, img * 246], -1)).clip(0, 255).astype(np.uint8))
pil = pil.filter(ImageFilter.GaussianBlur(0.5))

base = np.ones((675, 900, 3)) * np.array([108, 94, 80], float)
for _ in range(120):
    yv = int(rng.uniform(0, 675)); hgt = int(rng.uniform(1, 4))
    col = np.array([rng.uniform(60, 100), rng.uniform(50, 80), 40])
    base[yv:yv + hgt] = base[yv:yv + hgt] * 0.92 + col * 0.08
desk = Image.fromarray(base.clip(0, 255).astype(np.uint8))
sh = Image.new('L', (PW + 80, PH + 80), 0); ImageDraw.Draw(sh).rectangle([40, 46, 40 + PW, 46 + PH], fill=110)
sh = sh.filter(ImageFilter.GaussianBlur(12)).rotate(3.4, resample=Image.BICUBIC)
desk.paste((40, 32, 26), (452 - sh.width // 2, 342 - sh.height // 2), sh)
rot = pil.convert('RGBA').rotate(3.4, resample=Image.BICUBIC, expand=True)
desk.paste(rot, (452 - rot.width // 2, 342 - rot.height // 2), rot)
grad = np.linspace(0, 1, 900)[None, :] * 0.5 + np.linspace(0, 1, 675)[:, None] * 0.5
arr = np.asarray(desk).astype(float) * (1.04 - 0.14 * grad[..., None])
Image.fromarray(arr.clip(0, 255).astype(np.uint8)).save(os.path.join(out, 'example-drawing.jpg'), quality=86)
pil.save(os.path.join(out, '_paper.png'))
