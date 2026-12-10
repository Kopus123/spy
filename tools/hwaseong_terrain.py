"""Builds spy/missions/fortress/hwaseong.json: the land at Hwaseong (Suwon), a quarter of real size.

Sources (not in the repo; download them to a folder and pass it):
  dem.tif   Copernicus GLO-30 DEM tile N37 E127 (copernicus-dem-30m on AWS open data)
  osm.json  Overpass: waterways + Hwaseong's city_wall ways in 37.268,127.000,37.298,127.035 (out geom)

  python tools/hwaseong_terrain.py <folder>

The DEM is a surface model of today's city, so buildings are smoothed away (grey opening, then a blur).
The wall outline is only used to choose the area; it isn't drawn (the player builds the walls).
Output: heights on a 2 m grid (game metres, quarter scale), a ground type per cell
(f firm, m mud, r rock, b brush), the stream as polylines.
"""
import json, math, sys
import numpy as np, tifffile
from scipy import ndimage

SRC = sys.argv[1]
SCALE = 0.25            # a quarter of real size
STEP = 2.0              # game metres between height samples
MARGIN = 160.0          # real metres of land kept round the old wall

dem = tifffile.imread(f"{SRC}/dem.tif").astype(np.float64)   # 3600 x 3600, 1 arc-second, N38→N37, E127→E128
N = dem.shape[0]
osm = json.load(open(f"{SRC}/osm.json", encoding="utf8"))
walls = [e["geometry"] for e in osm["elements"] if e["tags"].get("barrier") == "city_wall"]
river = [e["geometry"] for e in osm["elements"] if e["tags"].get("name") == "수원천"]

lat0 = sum(p["lat"] for w in walls for p in w) / sum(len(w) for w in walls)
lon0 = sum(p["lon"] for w in walls for p in w) / sum(len(w) for w in walls)
M_LAT = 111_320.0
M_LON = 111_320.0 * math.cos(math.radians(lat0))

def to_m(lat, lon):   # real metres from the middle: x east, z south (Godot's +z)
    return (lon - lon0) * M_LON, (lat0 - lat) * M_LAT

pts = np.array([to_m(p["lat"], p["lon"]) for w in walls for p in w])
x0, z0 = pts.min(0) - MARGIN
x1, z1 = pts.max(0) + MARGIN

def dem_at(x, z):   # bilinear, real metres → real height
    lat = lat0 - z / M_LAT; lon = lon0 + x / M_LON
    r = (38.0 - lat) * (N - 1); c = (lon - 127.0) * (N - 1)
    r0 = np.floor(r).astype(int); c0 = np.floor(c).astype(int); fr = r - r0; fc = c - c0
    return (dem[r0, c0] * (1 - fr) * (1 - fc) + dem[r0 + 1, c0] * fr * (1 - fc) + dem[r0, c0 + 1] * (1 - fr) * fc + dem[r0 + 1, c0 + 1] * fr * fc)

# the city off: opening at about 120 m removes blocks of buildings, then smooth
r_lo = int((38.0 - (lat0 - (z1 + 300) / M_LAT)) * (N - 1)); r_hi = int((38.0 - (lat0 - (z0 - 300) / M_LAT)) * (N - 1))
c_lo = int(((lon0 + (x0 - 300) / M_LON) - 127.0) * (N - 1)); c_hi = int(((lon0 + (x1 + 300) / M_LON) - 127.0) * (N - 1))
win = dem[r_hi:r_lo, c_lo:c_hi]
win = ndimage.grey_opening(win, size=(5, 5))
win = ndimage.gaussian_filter(win, 1.2)
dem[r_hi:r_lo, c_lo:c_hi] = win

W = int((x1 - x0) * SCALE / STEP) + 1
H = int((z1 - z0) * SCALE / STEP) + 1
gx = np.arange(W) * STEP; gz = np.arange(H) * STEP          # game metres
XX, ZZ = np.meshgrid(gx / SCALE + x0, gz / SCALE + z0)        # real metres
h_real = dem_at(XX, ZZ)
base = np.percentile(h_real, 2)
h = (h_real - base) * SCALE

# the stream, in game metres: OSM has it in pieces; chain them end to end into one line, north to south
pieces = [[((to_m(p["lat"], p["lon"])[0] - x0) * SCALE, (to_m(p["lat"], p["lon"])[1] - z0) * SCALE) for p in g] for g in river]
line = pieces.pop(0)
while pieces:
    best = None
    for i, pc in enumerate(pieces):
        for rev in (False, True):
            q = pc[::-1] if rev else pc
            for at_end in (True, False):
                a = line[-1] if at_end else line[0]; b = q[0] if at_end else q[-1]
                dd = math.hypot(a[0] - b[0], a[1] - b[1])
                if best is None or dd < best[0]: best = (dd, i, rev, at_end)
    dd, i, rev, at_end = best
    q = pieces.pop(i); q = q[::-1] if rev else q
    line = line + q[1:] if at_end else q[:-1] + line
if line[0][1] > line[-1][1]: line = line[::-1]   # north (small z) first: it flows south
# densify to a point every 2 m, then keep what's on the site (plus a little past each edge)
dense = []
for (ax, az), (bx, bz) in zip(line, line[1:]):
    n = max(1, int(math.hypot(bx - ax, bz - az) / 2.0))
    for k in range(n): dense.append((ax + (bx - ax) * k / n, az + (bz - az) * k / n))
dense.append(line[-1])
Wm = (W - 1) * STEP; Hm = (H - 1) * STEP
dense = [p for p in dense if -10 <= p[0] <= Wm + 10 and -10 <= p[1] <= Hm + 10]

def h_at(x, z):
    fx = min(max(x / STEP, 0), W - 1.001); fz = min(max(z / STEP, 0), H - 1.001); c = int(fx); r = int(fz); tx = fx - c; tz = fz - r
    return (h[r, c] * (1 - tx) + h[r, c + 1] * tx) * (1 - tz) + (h[r + 1, c] * (1 - tx) + h[r + 1, c + 1] * tx) * tz

# the water level: the valley floor under the line, smoothed, and never rising downstream
floor = ndimage.minimum_filter(h, size=7)
wl = np.array([min(floor[min(max(int(z / STEP), 0), H - 1), min(max(int(x / STEP), 0), W - 1)], h_at(x, z)) for x, z in dense])
wl = ndimage.gaussian_filter1d(wl, 6)
wl = np.minimum.accumulate(wl)

# carve: a flat bed 0.5 m under the water within 3.5 m of the line, banks easing back to the land by 11 m
GX, GZ = np.meshgrid(gx, gz)
d = np.full(h.shape, 1e9); lvl = np.zeros(h.shape)
for k in range(len(dense) - 1):
    (ax, az), (bx, bz) = dense[k], dense[k + 1]
    dx, dz = bx - ax, bz - az; L = dx * dx + dz * dz or 1e-9
    t = np.clip(((GX - ax) * dx + (GZ - az) * dz) / L, 0, 1)
    dk = np.hypot(GX - (ax + t * dx), GZ - (az + t * dz))
    closer = dk < d
    d = np.where(closer, dk, d); lvl = np.where(closer, wl[k] + (wl[k + 1] - wl[k]) * t, lvl)
bed = lvl - 0.5
ease = np.clip((d - 3.5) / 7.5, 0, 1); ease = ease * ease * (3 - 2 * ease)
h = np.where(d < 11, np.minimum(h, bed + (np.maximum(h, lvl + 0.4) - bed) * ease), h)
lines = [dense]
water_y = [round(float(v) - 0.08, 2) for v in wl]

# ground: rock on steep or high hillside, mud low by the water, brush in patches, firm the rest
gyz, gyx = np.gradient(h, STEP)
slope = np.hypot(gyx, gyz)
rng = np.random.default_rng(1794)
noise = ndimage.gaussian_filter(rng.random(h.shape), 4); noise = (noise - noise.min()) / (noise.max() - noise.min())
low = h < np.percentile(h, 35)
ground = np.full(h.shape, "f")
ground[(noise > 0.62) & (h < np.percentile(h, 85))] = "b"
ground[(slope > 0.16) | (h > np.percentile(h, 93))] = "r"
ground[(slope > 0.1) & (h > np.percentile(h, 80)) & (noise > 0.45)] = "r"
ground[(d < 26) & low | (d < 14)] = "m"   # (last: the stream's own banks are mud, however steep)

# the King's four gates: roughly where the real ones stand, snapped onto the real wall line (it isn't drawn: the player builds the walls)
GATE_LL = [("north", "장안문", "Janganmun, the north gate", 37.2890, 127.0150, 1.5), ("south", "팔달문", "Paldalmun, the south gate", 37.2773, 127.0167, 1.2),
           ("west", "화서문", "Hwaseomun, the west gate", 37.2873, 127.0108, 1.0), ("east", "창룡문", "Changnyongmun, the east gate", 37.2873, 127.0237, 1.0)]
wall_pts = [((to_m(p["lat"], p["lon"])[0] - x0) * SCALE, (to_m(p["lat"], p["lon"])[1] - z0) * SCALE) for w in walls for p in w]
GATES = []
for key, ko, en, la, lo, size in GATE_LL:
    gx_, gz_ = (to_m(la, lo)[0] - x0) * SCALE, (to_m(la, lo)[1] - z0) * SCALE
    sx, sz = min(wall_pts, key=lambda p: (p[0] - gx_) ** 2 + (p[1] - gz_) ** 2)
    GATES.append({"key": key, "ko": ko, "en": en, "x": round(sx, 1), "z": round(sz, 1), "size": size})
print("gates:", [(g["ko"], g["x"], g["z"]) for g in GATES])
out = {
    "_about": "Hwaseong's land, a quarter of real size: heights (decimetres) on a %g m grid, row by row from the north-west corner; ground per cell (f firm, m mud, r rock, b brush); the stream (수원천) as points in game metres. Made by tools/hwaseong_terrain.py from the Copernicus GLO-30 DEM and OpenStreetMap." % STEP,
    "step": STEP, "w": W, "h": H, "scale": SCALE,
    "heights": [int(round(v * 10)) for v in h.flatten()],
    "ground": ["".join(r) for r in ground],
    "stream": [[[round(x, 2), round(z, 2), y] for (x, z), y in zip(dense, water_y)]],   # x, z, the water's height there
    "hill": [round(float(GX.flatten()[h.argmax()]), 1), round(float(GZ.flatten()[h.argmax()]), 1)],
    "gates": GATES,
}
json.dump(out, open("spy/missions/fortress/hwaseong.json", "w", encoding="utf8"), ensure_ascii=False, separators=(",", ":"))
print(f"{W} x {H} samples = {W*STEP:.0f} x {H*STEP:.0f} m (real {x1-x0:.0f} x {z1-z0:.0f} m); heights 0..{h.max():.1f} m; hill at {out['hill']}")
print({k: int((ground == k).sum()) for k in "fmrb"})
# a quick look
from PIL import Image
col = {"f": (150, 140, 90), "m": (80, 60, 40), "r": (140, 140, 140), "b": (60, 100, 50)}
img = np.zeros(h.shape + (3,), np.uint8)
for k, c in col.items(): img[ground == k] = c
shade = np.clip(0.6 + (gyx - gyz) * 2.0, 0.3, 1.3)[..., None]
img = np.clip(img * shade, 0, 255).astype(np.uint8)
img[d < 3] = (60, 110, 170)
Image.fromarray(img).resize((W * 3, H * 3), Image.NEAREST).save(f"{SRC}/preview.png")
