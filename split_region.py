#!/usr/bin/env python3
"""Split one Overpass region download into one OSM file per golf course.

Usage: python3 split_region.py region.json out_dir
Writes out_dir/<slug>.osm.json (same format `osm_golf.py build` reads)
and out_dir/index.json (name, OSM id, centre, counts).
"""
import json, os, re, sys, unicodedata

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import osm_golf as og


def slug(s):
    s = unicodedata.normalize("NFKD", s).encode("ascii", "ignore").decode()
    return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")[:60]


def join_rings(segs):
    """Join way segments (lists of (lat, lon)) into closed rings."""
    segs = [list(s) for s in segs if len(s) > 1]
    rings = []
    while segs:
        ring = segs.pop(0)
        changed = True
        while ring[0] != ring[-1] and changed:
            changed = False
            for i, s in enumerate(segs):
                if s[0] == ring[-1]:
                    ring += s[1:]
                elif s[-1] == ring[-1]:
                    ring += s[::-1][1:]
                elif s[-1] == ring[0]:
                    ring = s[:-1] + ring
                elif s[0] == ring[0]:
                    ring = s[::-1][:-1] + ring
                else:
                    continue
                segs.pop(i); changed = True
                break
        if len(ring) > 3:
            rings.append(ring)
    return rings


def pts_of(geom):
    return [(g["lat"], g["lon"]) for g in geom if g]


def main(src, out_dir):
    els = json.load(open(src))["elements"]
    courses, feats = [], []
    for e in els:
        t = e.get("tags", {})
        if t.get("leisure") == "golf_course":
            if e["type"] == "way":
                rings = [pts_of(e.get("geometry", []))]
            elif e["type"] == "relation":
                rings = join_rings([pts_of(m.get("geometry", [])) for m in e.get("members", [])
                                    if m["type"] == "way" and m.get("role", "outer") in ("outer", "")])
            else:
                continue
            if rings and rings[0]:
                courses.append((e, rings))
            continue
        if e["type"] == "way" and (t.get("golf") or t.get("natural") == "water"):
            feats.append({"type": "way", "id": e["id"], "tags": t, "geometry": e.get("geometry", [])})
        elif e["type"] == "relation" and t.get("type") == "multipolygon" \
                and (t.get("golf") or t.get("natural") == "water"):
            rt = {k: v for k, v in t.items() if k != "type"}
            for ring in join_rings([pts_of(m.get("geometry", [])) for m in e.get("members", [])
                                    if m["type"] == "way" and m.get("role") == "outer"]):
                feats.append({"type": "way", "id": -e["id"], "tags": rt,
                              "geometry": [{"lat": a, "lon": b} for a, b in ring]})
        elif e["type"] == "node" and t.get("golf"):
            feats.append({"type": "node", "id": e["id"], "tags": t, "lat": e["lat"], "lon": e["lon"]})

    os.makedirs(out_dir, exist_ok=True)
    index, used = [], set()
    for c, rings in courses:
        t = c.get("tags", {})
        allp = [p for r in rings for p in r]
        lat0 = sum(p[0] for p in allp) / len(allp); lon0 = sum(p[1] for p in allp) / len(allp)
        P = og.Proj(lat0, lon0)
        polys = [[P.xy(*p) for p in r] for r in rings]
        lats = [p[0] for p in allp]; lons = [p[1] for p in allp]
        bb = (min(lats) - 0.003, max(lats) + 0.003, min(lons) - 0.004, max(lons) + 0.004)

        def inside(lat, lon):
            if not (bb[0] <= lat <= bb[1] and bb[2] <= lon <= bb[3]):
                return False
            q = P.xy(lat, lon)
            return any(og.point_in_poly(q, pl) or og.dist_point_poly(q, pl) < 30 for pl in polys)

        out = [{"type": c["type"], "id": c["id"], "tags": t,
                "geometry": [{"lat": a, "lon": b} for a, b in max(rings, key=len)],
                "rings": [[[a, b] for a, b in r] for r in rings]}]
        counts = {}
        for f in feats:
            if f["type"] == "node":
                ok = inside(f["lat"], f["lon"])
            else:
                g = f["geometry"]
                if not g:
                    continue
                ok = inside(sum(x["lat"] for x in g) / len(g), sum(x["lon"] for x in g) / len(g))
            if ok:
                out.append(f)
                k = f["tags"].get("golf") or "water"
                counts[k] = counts.get(k, 0) + 1
        name = t.get("name") or f"golf-{c['type']}-{c['id']}"
        s = slug(name)
        while s in used:
            s += "-2"
        used.add(s)
        json.dump({"elements": out}, open(os.path.join(out_dir, s + ".osm.json"), "w"))
        index.append({"slug": s, "name": t.get("name"), "osm": [c["type"], c["id"]],
                      "center": [round(lat0, 6), round(lon0, 6)], "holes_tag": t.get("golf:holes"),
                      "counts": counts})
    index.sort(key=lambda x: (x["name"] or "~"))
    json.dump(index, open(os.path.join(out_dir, "index.json"), "w"), indent=1)
    for x in index:
        print(f'{x["slug"]:45} holes={x["counts"].get("hole",0):2} greens={x["counts"].get("green",0):2} tees={x["counts"].get("tee",0):2}')
    print(len(index), "courses")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
