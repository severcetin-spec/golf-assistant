#!/usr/bin/env python3
"""Add a terrain grid to a course for the 3D view.

Usage: python3 elevation.py courses/<slug>   (updates courses/<slug>/terrain.json)

Elevation: open Terrarium tiles (AWS Open Data "Terrain Tiles", Mapzen;
in Europe mostly from EU-DEM / SRTM, about 10-30 m source resolution).
"""
import json, math, os, sys, io, base64, struct, urllib.request
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
TILE = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"
CACHE = os.path.join(HERE, "data", "tiles")
Z = 15
SPACING = 8.0  # metres between grid points


def tile_xy(lat, lon, z):
    n = 2 ** z
    x = (lon + 180) / 360 * n
    y = (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n
    return x, y


_tiles = {}


def tile(z, x, y):
    k = (z, x, y)
    if k not in _tiles:
        os.makedirs(CACHE, exist_ok=True)
        fn = os.path.join(CACHE, f"{z}-{x}-{y}.png")
        if not os.path.exists(fn):
            req = urllib.request.Request(TILE.format(z=z, x=x, y=y),
                                         headers={"User-Agent": "golf-assistant-prototype/0.1"})
            open(fn, "wb").write(urllib.request.urlopen(req, timeout=60).read())
        _tiles[k] = Image.open(fn).convert("RGB").load()
    return _tiles[k]


def height(lat, lon):
    fx, fy = tile_xy(lat, lon, Z)
    px, py = fx * 256 - 0.5, fy * 256 - 0.5
    x0, y0 = math.floor(px), math.floor(py)
    tx, ty = px - x0, py - y0

    def h(ix, iy):
        t = tile(Z, ix // 256, iy // 256)
        r, g, b = t[ix % 256, iy % 256]
        return r * 256 + g + b / 256 - 32768

    return ((h(x0, y0) * (1 - tx) + h(x0 + 1, y0) * tx) * (1 - ty) +
            (h(x0, y0 + 1) * (1 - tx) + h(x0 + 1, y0 + 1) * tx) * ty)


def main(course_dir):
    c = json.load(open(os.path.join(course_dir, "course.json")))
    pts = [p for f in c["features"] for p in f["pts"]]
    for h in c["holes"]:
        for t in h.get("tees") or []:
            pts.append(t["position"])
    if not pts:
        print("no features"); return
    lat0, lon0 = c["center"]
    k = math.cos(math.radians(lat0))
    R = 6371008.8
    xs = [math.radians(p[1] - lon0) * R * k for p in pts]
    ys = [math.radians(p[0] - lat0) * R for p in pts]
    x0, x1 = min(xs) - 80, max(xs) + 80
    y0, y1 = min(ys) - 80, max(ys) + 80
    nx, ny = int((x1 - x0) / SPACING) + 1, int((y1 - y0) / SPACING) + 1
    vals = []
    for j in range(ny):
        y = y0 + j * SPACING
        lat = lat0 + math.degrees(y / R)
        for i in range(nx):
            x = x0 + i * SPACING
            lon = lon0 + math.degrees(x / (R * k))
            vals.append(max(-32767, min(32767, round(height(lat, lon) * 10))))
    raw = struct.pack(f"<{len(vals)}h", *vals)
    out = {"x0": round(x0, 1), "y0": round(y0, 1), "step": SPACING, "nx": nx, "ny": ny,
           "unit": "decimetres, int16 little-endian, rows south to north",
           "h": base64.b64encode(raw).decode(),
           "source": "Terrain Tiles (Mapzen/AWS Open Data)"}
    json.dump(out, open(os.path.join(course_dir, "terrain.json"), "w"))
    print(f"{c['name']}: {nx}x{ny} grid, {min(vals)/10:.0f}-{max(vals)/10:.0f} m")


if __name__ == "__main__":
    for d in sys.argv[1:]:
        main(d)
