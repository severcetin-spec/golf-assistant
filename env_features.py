#!/usr/bin/env python3
"""Add the surroundings of a course for the 3D view: woods, single trees,
tree rows, cart paths and buildings, from OpenStreetMap (main API, tiles).

Usage: python3 env_features.py courses/<slug>   (writes courses/<slug>/env.json)

The area fetched is the course's terrain box (terrain.json), so run
elevation.py first. Coordinates are [lat, lon], simplified to about 2 m.
"""
import json, math, os, sys
from osm_golf import map_tile

R = 6371008.8


def simplify(pts, tol, xy):
    """Douglas-Peucker on [lat, lon] points, tolerance in metres."""
    if len(pts) < 3:
        return pts
    q = [xy(p) for p in pts]
    keep = [False] * len(pts); keep[0] = keep[-1] = True
    stack = [(0, len(pts) - 1)]
    while stack:
        a, b = stack.pop()
        ax, ay = q[a]; bx, by = q[b]; dx, dy = bx - ax, by - ay; L = math.hypot(dx, dy) or 1e-9
        best, bi = 0, None
        for i in range(a + 1, b):
            d = abs(dy * (q[i][0] - ax) - dx * (q[i][1] - ay)) / L
            if d > best:
                best, bi = d, i
        if bi is not None and best > tol:
            keep[bi] = True; stack += [(a, bi), (bi, b)]
    return [p for p, k in zip(pts, keep) if k]


def stitch(ways):
    """Join way node lists end to end into closed rings."""
    ways = [list(w) for w in ways if len(w) > 1]
    rings = []
    while ways:
        ring = ways.pop(0)
        changed = True
        while ring[0] != ring[-1] and changed:
            changed = False
            for i, w in enumerate(ways):
                if w[0] == ring[-1]:
                    ring += w[1:]
                elif w[-1] == ring[-1]:
                    ring += w[::-1][1:]
                elif w[-1] == ring[0]:
                    ring = w[:-1] + ring
                elif w[0] == ring[0]:
                    ring = w[::-1][:-1] + ring
                else:
                    continue
                ways.pop(i); changed = True; break
        if ring[0] == ring[-1] and len(ring) > 3:
            rings.append(ring)
    return rings


def is_wood(t):
    return t.get("natural") in ("wood", "scrub") or t.get("landuse") == "forest"


def main(course_dir):
    c = json.load(open(os.path.join(course_dir, "course.json")))
    tp = os.path.join(course_dir, "terrain.json")
    if not os.path.exists(tp):
        print("no terrain.json, run elevation.py first"); return
    t = json.load(open(tp))
    lat0, lon0 = c["center"]; k = math.cos(math.radians(lat0))
    ll = lambda x, y: (lat0 + math.degrees(y / R), lon0 + math.degrees(x / (R * k)))
    xy = lambda p: (math.radians(p[1] - lon0) * R * k, math.radians(p[0] - lat0) * R)
    s, w = ll(t["x0"], t["y0"]); n, e = ll(t["x0"] + t["nx"] * t["step"], t["y0"] + t["ny"] * t["step"])
    nodes, ways, rels = {}, {}, {}
    step = 0.008
    lat = s
    while lat < n:
        lon = w
        while lon < e:
            for el in map_tile(lon, lat, min(lon + step, e), min(lat + step, n)):
                {"node": nodes, "way": ways, "relation": rels}[el["type"]][el["id"]] = el
            lon += step
        lat += step

    def geo(wy):
        return [(round(nodes[i]["lat"], 6), round(nodes[i]["lon"], 6)) for i in wy["nodes"] if i in nodes]

    inbox = lambda p: s <= p[0] <= n and w <= p[1] <= e
    out = {"woods": [], "trees": [], "rows": [], "paths": [], "buildings": [],
           "source": "OpenStreetMap contributors (ODbL)"}
    used = set()
    for r in rels.values():
        tg = r.get("tags", {})
        if tg.get("type") == "multipolygon" and is_wood(tg):
            outers = [ways[m["ref"]]["nodes"] for m in r["members"]
                      if m["type"] == "way" and m.get("role") == "outer" and m["ref"] in ways]
            for ring in stitch(outers):
                if all(i in nodes for i in ring):
                    out["woods"].append(simplify(geo({"nodes": ring}), 3, xy))
            used |= {m["ref"] for m in r["members"] if m["type"] == "way"}
    for wy in ways.values():
        tg = wy.get("tags", {})
        g = geo(wy)
        if len(g) < 2 or not any(inbox(p) for p in g):
            continue
        closed = wy["nodes"][0] == wy["nodes"][-1]
        if is_wood(tg) and closed and wy["id"] not in used and len(g) == len(wy["nodes"]):
            out["woods"].append(simplify(g, 3, xy))
        elif tg.get("natural") == "tree_row":
            out["rows"].append(simplify(g, 2, xy))
        elif tg.get("golf") in ("cartpath", "path") or tg.get("highway") in ("path", "footway", "service", "track"):
            out["paths"].append(simplify(g, 2, xy))
        elif "building" in tg and closed:
            out["buildings"].append(simplify(g, 1, xy))
    for nd in nodes.values():
        if nd.get("tags", {}).get("natural") == "tree" and inbox((nd["lat"], nd["lon"])):
            out["trees"].append((round(nd["lat"], 6), round(nd["lon"], 6)))
    json.dump(out, open(os.path.join(course_dir, "env.json"), "w"), separators=(",", ":"))
    print(f"{c['name']}: {len(out['woods'])} woods, {len(out['trees'])} trees, {len(out['rows'])} rows, "
          f"{len(out['paths'])} paths, {len(out['buildings'])} buildings")


if __name__ == "__main__":
    main(sys.argv[1])
