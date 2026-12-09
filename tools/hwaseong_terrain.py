"""Builds spy/data/hwaseong.json: the land at Hwaseong (Suwon), a quarter of real size.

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

# the stream, in game metres
lines = []
for g in river:
    lines.append([((to_m(p["lat"], p["lon"])[0] - x0) * SCALE, (to_m(p["lat"], p["lon"])[1] - z0) * SCALE) for p in g])

def dist_to_lines(px, pz):
    best = np.full(px.shape, 1e9)
    for l in lines:
        for (ax, az), (bx, bz) in zip(l, l[1:]):
            dx, dz = bx - ax, bz - az; L = dx * dx + dz * dz or 1e-9
            t = np.clip(((px - ax) * dx + (pz - az) * dz) / L, 0, 1)
            best = np.minimum(best, np.hypot(px - (ax + t * dx), pz - (az + t * dz)))
    return best

GX, GZ = np.meshgrid(gx, gz)
d = dist_to_lines(GX, GZ)
# the stream bed: follow the valley floor, a channel 6 m wide and about 1 m down
floor = ndimage.minimum_filter(h, size=9)
bed = np.where(d < 14, floor, h)
h = np.where(d < 14, h * np.clip((d - 3) / 11, 0, 1) + bed * (1 - np.clip((d - 3) / 11, 0, 1)), h)
h = h - np.clip(1.0 - d / 3.0, 0, 1) * 1.0
water = [[round(x, 2), round(z, 2)] for l in lines for (x, z) in l]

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

out = {
    "_about": "Hwaseong's land, a quarter of real size: heights (decimetres) on a %g m grid, row by row from the north-west corner; ground per cell (f firm, m mud, r rock, b brush); the stream (수원천) as points in game metres. Made by tools/hwaseong_terrain.py from the Copernicus GLO-30 DEM and OpenStreetMap." % STEP,
    "step": STEP, "w": W, "h": H, "scale": SCALE,
    "heights": [int(round(v * 10)) for v in h.flatten()],
    "ground": ["".join(r) for r in ground],
    "stream": [[[round(x, 2), round(z, 2)] for (x, z) in l] for l in lines],
    "hill": [round(float(GX.flatten()[h.argmax()]), 1), round(float(GZ.flatten()[h.argmax()]), 1)],
}
json.dump(out, open("spy/data/hwaseong.json", "w", encoding="utf8"), ensure_ascii=False, separators=(",", ":"))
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
