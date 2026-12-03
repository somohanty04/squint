"""Renders the built-in example: a portrait lit from the upper left (example-reference.jpg) and a
beginner pencil study of it photographed on a desk (example-drawing.jpg). Run: python3 tools/make_examples.py out.png
Copy both JPEGs into ipad/Squint/Resources and re-embed them in index.html."""
import numpy as np, sys
from PIL import Image
W, H = 600, 450
y, x = np.mgrid[0:H, 0:W].astype(np.float64)
CX, CY, RX, RY = 300, 195, 92, 122

def g(px, py, sx, sy, h):
    return h * np.exp(-(((x - px) / sx) ** 2 + ((y - py) / sy) ** 2))

def sm(a, b, t):
    t = np.clip((t - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

# --- height field (pixels) ---
v = (y - CY) / RY
u = (x - CX) / RX * (1 + 0.28 * np.clip(v, 0, 1) ** 1.5)
rr = u * u + v * v
head = np.where(rr < 1, np.sqrt(np.clip(1 - rr, 0, 1)) * RX * 0.9, -1e9)
bumps = (g(300, 200, 9, 26, 16) + g(300, 226, 13, 9, 10)            # nose bridge + tip
         - g(266, 182, 19, 11, 9) - g(334, 182, 19, 11, 9)           # eye sockets
         + g(264, 163, 24, 6, 4) + g(336, 163, 24, 6, 4)             # brows
         + g(252, 218, 22, 18, 4) + g(348, 218, 22, 18, 4)           # cheekbones
         + g(300, 251, 19, 5, 4) + g(300, 263, 17, 6, 5) - g(300, 257, 21, 2, 3)  # lips
         + g(300, 296, 22, 13, 5) + g(266, 183, 10, 6, 5) + g(334, 183, 10, 6, 5))  # chin, eyeballs
head = head + np.where(rr < 1, bumps * sm(1.0, 0.75, np.sqrt(rr)), 0)
# hair: bigger ellipsoid over the top and sides
hu, hv = (x - CX) / (RX + 12), (y - (CY - 6)) / (RY + 10)
hr = hu * hu + hv * hv
hairline = CY - RY * 0.50 + 0.0042 * (x - CX) ** 2 + 6 * np.cos((x - CX) * 0.05)
hair_reg = (hr < 1) & (y < np.minimum(hairline, CY - 5 + 0 * x)) | ((hr < 1) & (np.abs(x - CX) > RX * 0.93) & (y < CY - 5))
hairz = np.sqrt(np.clip(1 - hr, 0, 1)) * (RX + 12) * 0.9 + 1.5 * np.sin((x - CX) * 0.22 + 0.4 * np.sin(y * 0.05))
ears = np.full_like(x, -1e9)
for ex in (CX - RX + 4, CX + RX - 4):
    eu, ev = (x - ex) / 13, (y - (CY + 8)) / 24
    er = eu * eu + ev * ev
    ears = np.maximum(ears, np.where(er < 1, np.sqrt(np.clip(1 - er, 0, 1)) * 10 + 8, -1e9))
# neck + shoulders
nx = (x - CX) / 50
neck = np.where((np.abs(nx) < 1) & (y > CY + 60) & (y < 420), np.sqrt(np.clip(1 - nx * nx, 0, 1)) * 50 - 25, -1e9)
su, sv = (x - CX) / 250, (y - 478) / 118
sr = su * su + sv * sv
should = np.where(sr < 1, np.sqrt(np.clip(1 - sr, 0, 1)) * 60 - 30, -1e9)
Z = np.maximum.reduce([head, ears, np.where(hair_reg, hairz, -1e9), neck, should])
obj = Z > -1e8
Zs = np.where(obj, Z, 0)
Zc = np.where(hair_reg & (rr < 1), np.maximum(head, 0), Z)  # hair doesn't cast a ledge shadow onto the forehead

# --- shading ---
L = np.array([-0.55, -0.62, 0.56]); L = L / np.linalg.norm(L)
gx = np.zeros_like(Zs); gy = np.zeros_like(Zs)
gx[:, 1:-1] = (Zs[:, 2:] - Zs[:, :-2]) / 2; gy[1:-1, :] = (Zs[2:, :] - Zs[:-2, :]) / 2
ok = obj & np.roll(obj, 1, 1) & np.roll(obj, -1, 1) & np.roll(obj, 1, 0) & np.roll(obj, -1, 0)
gx = np.where(ok, gx, 0); gy = np.where(ok, gy, 0)
n = np.stack([-gx, -gy, np.ones_like(gx)]); n /= np.linalg.norm(n, axis=0)
diff = np.clip(n[0] * L[0] + n[1] * L[1] + n[2] * L[2], 0, 1)
# cast shadows: march toward the light over the height field
lit = np.ones_like(diff)
for t in range(3, 90, 3):
    px = np.clip((x + L[0] * t).astype(int), 0, W - 1); py = np.clip((y + L[1] * t).astype(int), 0, H - 1)
    lit = np.where(np.where(obj[py, px], Zc[py, px], -1e9) > Zs + L[2] * t + 1.5, 0, lit)
# albedo
alb = np.full_like(diff, 0.84)
alb = np.where(hair_reg & (Z == np.where(hair_reg, hairz, -1e9)), 0.3, alb)
for ex in (266, 334):
    eye = ((x - ex) / 15) ** 2 + ((y - 184) / (6.5 - 0.012 * (x - ex) ** 2).clip(0.5)) ** 2 < 1
    alb = np.where(eye, 0.9, alb)
    alb = np.where(eye & ((x - ex) ** 2 + (y - 184) ** 2 < 42), 0.3, alb)
    alb = np.where(eye & ((x - ex) ** 2 + (y - 184) ** 2 < 9), 0.08, alb)
    lid = np.abs((y - 184) + (6.5 - 0.012 * (x - ex) ** 2)) < 1.6
    alb = np.where(lid & (np.abs(x - ex) < 15), 0.25, alb)
    alb = np.where(((x - ex) / 23) ** 2 + ((y - 163 + 0.006 * (x - ex) ** 2 + 0.03 * (x - ex) * (-1 if ex > 300 else 1)) / 2.8) ** 2 < 1, 0.28, alb)  # eyebrows
alb = np.where(((x - 300) / 20) ** 2 + ((y - 257) / 8) ** 2 < 1, 0.62, alb)
light = 0.07 + 0.88 * diff * (0.25 + 0.75 * lit)
face = alb * light + 0.04 * np.clip(n[1], 0, 1) * (1 - diff)
# background wall with the head's shadow to the lower right
bg = 0.88 - 0.07 * (y / H) + 0.05 * (1 - x / W)
sx_, sy_ = (x - (CX + 55)) / (RX + 20), (y - (CY + 45)) / (RY + 15)
bg *= 0.80 + 0.20 * sm(0.6, 1.25, sx_ * sx_ + sy_ * sy_)
V = np.where(obj, face, bg)
np.save(sys.argv[1] + '.npy', V)
im = np.stack([V * 262, V * 252, V * 238], -1).clip(0, 255).astype(np.uint8)
Image.fromarray(im).save(sys.argv[1])

# ---------- exports ----------
rng = np.random.default_rng(7)
ref = (V + rng.uniform(-0.0075, 0.0075, V.shape)).clip(0, 1)
Image.fromarray(np.stack([ref * 262, ref * 252, ref * 238], -1).clip(0, 255).astype(np.uint8)).save('example-reference.jpg', quality=88)

# A beginner's pencil study: outlines first, shading too timid, no true darks, background mostly untouched.
from PIL import ImageDraw, ImageFilter
PW, PH = 560, 420
s = W / PW
yy, xx = np.mgrid[0:PH, 0:PW]
X = np.clip((xx * s).astype(int), 0, W - 1); Y = np.clip((yy * s).astype(int), 0, H - 1)
Vo, Ob, Hr = V[Y, X], obj[Y, X], hair_reg[Y, X]
hatch = 0.55 + 0.45 * np.sin((xx + yy) * 0.95)
dark = np.where(Ob, 0.42 * (1 - Vo) ** 1.25 * (0.7 + 0.3 * hatch), 0.05 * (1 - smv) if (smv := 0) else 0.0)
dark = np.where(Ob & Hr, 0.36 * (0.75 + 0.25 * np.sin(xx * 0.7 + yy * 0.15)), dark)   # hair: one flat mid tone
edge = Ob ^ np.roll(Ob, 1, 0) | Ob ^ np.roll(Ob, 1, 1)
paper = 0.94 + rng.uniform(-0.015, 0.015, (PH, PW))
img = paper * (1 - dark)
pil = Image.fromarray((np.stack([img * 255, img * 252, img * 246], -1)).clip(0, 255).astype(np.uint8))
d = ImageDraw.Draw(pil)
ln = (110, 104, 98)
# contour and feature lines, the way beginners draw them
ey, ex_ = np.nonzero(edge); 
for a, b in zip(ex_, ey): d.point((int(a), int(b)), fill=ln)
k = 1 / s
for ex in (266, 334):
    d.arc([ (ex - 15) * k, (184 - 7) * k, (ex + 15) * k, (184 + 7) * k ], 180, 360, fill=ln, width=2)
    d.arc([ (ex - 15) * k, (184 - 4) * k, (ex + 15) * k, (184 + 5) * k ], 0, 180, fill=ln, width=1)
    d.ellipse([ (ex - 5) * k, (184 - 5) * k, (ex + 5) * k, (184 + 5) * k ], fill=(120, 114, 108))
    d.arc([ (ex - 23) * k, (158) * k, (ex + 23) * k, (172) * k ], 190, 350, fill=ln, width=3)
d.line([ (300 * k, 178 * k), (296 * k, 224 * k), (306 * k, 230 * k) ], fill=ln, width=1)
d.line([ (281 * k, 257 * k), (300 * k, 259 * k), (319 * k, 257 * k) ], fill=ln, width=2)
pil.save('_paper.png')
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
Image.fromarray(arr.clip(0, 255).astype(np.uint8)).save('example-drawing.jpg', quality=86)
