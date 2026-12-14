#!/usr/bin/env python3
"""Golf course importer: OpenStreetMap -> course data model (prototype).

Usage:
  python3 osm_golf.py find-api <south> <west> <north> <east>  # same, via main OSM API
  python3 osm_golf.py find  <south> <west> <north> <east>      # list courses in a box
  python3 osm_golf.py fetch <way|relation> <osm_id> <out.osm.json>      # via Overpass
  python3 osm_golf.py fetch-api <way|relation> <osm_id> <out.osm.json>  # via main OSM API
  python3 osm_golf.py build <in.osm.json> <out_dir> [scorecard.json]  # course.json + watch.json

Data (c) OpenStreetMap contributors, ODbL 1.0.
No third-party packages: geometry is done on a local flat projection
(metres east/north of the course centre), accurate to well under 1 m
over the size of a golf course.
"""
import json, math, sys, urllib.parse, urllib.request, os, re

OVERPASS = "https://overpass-api.de/api/interpreter"
R = 6371008.8  # mean Earth radius, metres
YD = 1.0936133


# ---------------------------------------------------------------- download
def overpass(query):
    data = urllib.parse.urlencode({"data": query}).encode()
    req = urllib.request.Request(OVERPASS, data=data,
                                 headers={"User-Agent": "golf-assistant-prototype/0.1"})
    with urllib.request.urlopen(req, timeout=180) as r:
        return json.load(r)


def find(s, w, n, e):
    q = f"""[out:json][timeout:60];
(way["leisure"="golf_course"]({s},{w},{n},{e});
 relation["leisure"="golf_course"]({s},{w},{n},{e}););
out tags center;"""
    for el in overpass(q)["elements"]:
        t = el.get("tags", {})
        c = el.get("center", {})
        print(el["type"], el["id"], t.get("name"), t.get("golf:holes", ""),
              c.get("lat"), c.get("lon"))


def fetch(kind, osm_id, out):
    q = f"""[out:json][timeout:120];
{kind}({osm_id});out tags geom;
{kind}({osm_id});map_to_area->.a;
(way["golf"](area.a); node["golf"](area.a);
 way["natural"="water"](area.a); way["leisure"="golf_course"](area.a););
out tags geom;"""
    d = overpass(q)
    with open(out, "w") as f:
        json.dump(d, f)
    print(f"saved {len(d['elements'])} elements to {out}")


OSM_API = "https://api.openstreetmap.org/api/0.6"


def api_get(path):
    req = urllib.request.Request(OSM_API + path,
                                 headers={"User-Agent": "golf-assistant-prototype/0.1"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.load(r)


def find_api(s, w, n, e, step=0.01):
    """List golf courses in a small box using the main OSM API (tile scan)."""
    import time
    s, w, n, e = map(float, (s, w, n, e))
    found = {}
    lat = s
    while lat < n:
        lon = w
        while lon < e:
            d = api_get(f"/map.json?bbox={lon:.5f},{lat:.5f},{min(lon+step,e):.5f},{min(lat+step,n):.5f}")
            holes = 0
            for el in d["elements"]:
                t = el.get("tags", {})
                if t.get("leisure") == "golf_course":
                    found[(el["type"], el["id"])] = t.get("name")
                if t.get("golf") == "hole":
                    holes += 1
            if holes:
                print(f"  tile {lat:.3f},{lon:.3f}: {holes} hole lines")
            time.sleep(1)
            lon += step
        lat += step
    for (k, i), name in found.items():
        print(k, i, name)


def map_tile(w, s, e, n, depth=0):
    """One /map call; split the box in four when it holds too many nodes."""
    import time, urllib.error
    try:
        d = api_get(f"/map.json?bbox={w:.5f},{s:.5f},{e:.5f},{n:.5f}")
        time.sleep(1)
        return d["elements"]
    except urllib.error.HTTPError as err:
        if err.code != 400 or depth > 3:
            raise
        mx, my = (w + e) / 2, (s + n) / 2
        out = []
        for a, b, c, d_ in ((w, s, mx, my), (mx, s, e, my), (w, my, mx, n), (mx, my, e, n)):
            out += map_tile(a, b, c, d_, depth + 1)
        return out


def fetch_api(kind, osm_id, out, step=0.01):
    """Same output as `fetch`, built from the main OSM API (no Overpass).

    Downloads the course outline, then the map in small tiles over its
    bounding box, and keeps the golf features inside the course."""
    import time
    full = api_get(f"/{kind}/{osm_id}/full.json")["elements"]
    nodes = {e["id"]: (e["lat"], e["lon"]) for e in full if e["type"] == "node"}
    ways = {e["id"]: e for e in full if e["type"] == "way"}
    course = next(e for e in full if e["type"] == kind and e["id"] == int(osm_id))
    if kind == "way":
        rings = [[nodes[n] for n in course["nodes"]]]
    else:
        rings = [[nodes[n] for n in ways[m["ref"]]["nodes"]]
                 for m in course["members"] if m["type"] == "way" and m.get("role") == "outer"]
    pts = [p for r in rings for p in r]
    s, n = min(p[0] for p in pts) - 0.001, max(p[0] for p in pts) + 0.001
    w, e_ = min(p[1] for p in pts) - 0.001, max(p[1] for p in pts) + 0.001
    allnodes, allways, allrels = {}, {}, {}
    lat = s
    while lat < n:
        lon = w
        while lon < e_:
            for el in map_tile(lon, lat, min(lon + step, e_), min(lat + step, n)):
                if el["type"] == "node":
                    allnodes[el["id"]] = el
                elif el["type"] == "way":
                    allways[el["id"]] = el
                elif el["type"] == "relation":
                    allrels[el["id"]] = el
            lon += step
        lat += step
    # golf areas drawn as multipolygons: give each outer ring the relation's tags
    for rel in allrels.values():
        t = rel.get("tags", {})
        if t.get("type") != "multipolygon" or not (t.get("golf") or t.get("natural") == "water"):
            continue
        for m in rel.get("members", []):
            if m["type"] == "way" and m.get("role") == "outer" and m["ref"] in allways:
                wy = dict(allways[m["ref"]])
                wy["tags"] = {k: v for k, v in t.items() if k != "type"}
                allways[-m["ref"]] = wy
    lat0 = sum(p[0] for p in pts) / len(pts); lon0 = sum(p[1] for p in pts) / len(pts)
    P = Proj(lat0, lon0)
    polys = [[P.xy(*p) for p in r] for r in rings]

    def inside(latlon):
        q = P.xy(*latlon)
        return any(point_in_poly(q, pl) or dist_point_poly(q, pl) < 30 for pl in polys)

    elements = [{"type": kind, "id": course["id"], "tags": course.get("tags", {}),
                 "geometry": [{"lat": p[0], "lon": p[1]} for p in rings[0]]}]
    for wy in allways.values():
        t = wy.get("tags", {})
        if not (t.get("golf") or t.get("natural") == "water"):
            continue
        geo = [allnodes[i] for i in wy["nodes"] if i in allnodes]
        if len(geo) < 2:
            continue
        mid = (sum(g["lat"] for g in geo) / len(geo), sum(g["lon"] for g in geo) / len(geo))
        if inside(mid):
            elements.append({"type": "way", "id": wy["id"], "tags": t,
                             "geometry": [{"lat": g["lat"], "lon": g["lon"]} for g in geo]})
    for nd in allnodes.values():
        t = nd.get("tags", {})
        if t.get("golf") and inside((nd["lat"], nd["lon"])):
            elements.append({"type": "node", "id": nd["id"], "tags": t,
                             "lat": nd["lat"], "lon": nd["lon"]})
    with open(out, "w") as f:
        json.dump({"elements": elements}, f)
    print(f"saved {len(elements)} elements to {out}")


# ---------------------------------------------------------------- geometry
class Proj:
    """Flat local projection around a reference point (metres)."""
    def __init__(self, lat0, lon0):
        self.lat0, self.lon0 = lat0, lon0
        self.k = math.cos(math.radians(lat0))

    def xy(self, lat, lon):
        return (math.radians(lon - self.lon0) * R * self.k,
                math.radians(lat - self.lat0) * R)

    def ll(self, x, y):
        return (round(self.lat0 + math.degrees(y / R), 7),
                round(self.lon0 + math.degrees(x / (R * self.k)), 7))


def haversine(lat1, lon1, lat2, lon2):
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = p2 - p1, math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * R * math.asin(math.sqrt(a))


def centroid(pts):
    """Area centroid of a polygon (list of (x, y)); falls back to the mean."""
    a = cx = cy = 0.0
    n = len(pts)
    for i in range(n):
        x0, y0 = pts[i]
        x1, y1 = pts[(i + 1) % n]
        c = x0 * y1 - x1 * y0
        a += c; cx += (x0 + x1) * c; cy += (y0 + y1) * c
    if abs(a) < 1e-9:
        return (sum(p[0] for p in pts) / n, sum(p[1] for p in pts) / n)
    return (cx / (3 * a), cy / (3 * a))


def point_in_poly(p, pts):
    x, y = p
    inside = False
    n = len(pts)
    for i in range(n):
        x0, y0 = pts[i]; x1, y1 = pts[(i + 1) % n]
        if (y0 > y) != (y1 > y) and x < (x1 - x0) * (y - y0) / (y1 - y0) + x0:
            inside = not inside
    return inside


def dist_point_seg(p, a, b):
    px, py = p; ax, ay = a; bx, by = b
    dx, dy = bx - ax, by - ay
    L = dx * dx + dy * dy
    t = 0 if L == 0 else max(0, min(1, ((px - ax) * dx + (py - ay) * dy) / L))
    return math.hypot(px - ax - t * dx, py - ay - t * dy)


def dist_point_poly(p, pts):
    if point_in_poly(p, pts):
        return 0.0
    return min(dist_point_seg(p, pts[i], pts[(i + 1) % len(pts)]) for i in range(len(pts)))


def dist_point_line(p, line):
    return min(dist_point_seg(p, line[i], line[i + 1]) for i in range(len(line) - 1))


def ray_hits(origin, d, pts):
    """Parameters t where origin + t*d crosses the polygon edges."""
    ox, oy = origin; dx, dy = d
    ts = []
    n = len(pts)
    for i in range(n):
        ax, ay = pts[i]; bx, by = pts[(i + 1) % n]
        ex, ey = bx - ax, by - ay
        den = dx * ey - dy * ex
        if abs(den) < 1e-12:
            continue
        t = ((ax - ox) * ey - (ay - oy) * ex) / den
        u = ((ax - ox) * dy - (ay - oy) * dx) / den
        if 0 <= u <= 1:
            ts.append(t)
    return ts


def green_points(green, approach_from, aim=None):
    """Front, centre and back of a green along the line of play.

    The line runs from `approach_from` (a point on the fairway, or the tee)
    through the green's centroid; front/back are where it crosses the edge."""
    c = aim or centroid(green)
    dx, dy = c[0] - approach_from[0], c[1] - approach_from[1]
    L = math.hypot(dx, dy) or 1.0
    d = (dx / L, dy / L)
    ts = ray_hits(c, d, green)
    neg = [t for t in ts if t < 0]
    pos = [t for t in ts if t > 0]
    if not neg or not pos:
        return c, c, c
    tf, tb = max(neg), min(pos)
    front = (c[0] + tf * d[0], c[1] + tf * d[1])
    back = (c[0] + tb * d[0], c[1] + tb * d[1])
    return front, c, back


# ---------------------------------------------------------------- build
def hole_group(tags):
    """Course name inside a hole's name ("Terre Blanche Riou 15" -> "Riou")."""
    n = re.sub(r"[\s\-#]*\d+\s*$", "", tags.get("name", "")).strip()
    return n.split()[-1] if n else None


def hole_groups(src):
    els = json.load(open(src))["elements"]
    cnt = {}
    for e in els:
        t = e.get("tags", {})
        if t.get("golf") == "hole":
            g = hole_group(t)
            cnt[g] = cnt.get(g, 0) + 1
    big = [g for g, n in cnt.items() if g and n >= 6]
    return big if len(big) > 1 else [None]


def as_int(v):
    if v is None:
        return None
    m = re.match(r"\s*(\d+)", str(v))
    return int(m.group(1)) if m else None


def build(src, out_dir, scorecard=None, group=None):
    els = json.load(open(src))["elements"]
    course = next((e for e in els if e.get("tags", {}).get("leisure") == "golf_course"), None)
    allpts = [(g["lat"], g["lon"]) for e in els for g in e.get("geometry", []) if g]
    lat0 = sum(p[0] for p in allpts) / len(allpts)
    lon0 = sum(p[1] for p in allpts) / len(allpts)
    P = Proj(lat0, lon0)

    def geom(e):
        if e["type"] == "node":
            return [P.xy(e["lat"], e["lon"])]
        return [P.xy(g["lat"], g["lon"]) for g in e.get("geometry", []) if g]

    holes, greens, tees, pins, hazards = [], [], [], [], []
    for e in els:
        t = e.get("tags", {})
        g = t.get("golf")
        if e["type"] == "relation":
            continue
        if g == "hole":
            holes.append((e, geom(e)))
        elif g == "green":
            greens.append((e, geom(e)))
        elif g == "tee":
            tees.append((e, geom(e)))
        elif g == "pin":
            pins.append((e, geom(e)[0]))
        elif g in ("bunker", "water_hazard", "lateral_water_hazard", "penalty_area") \
                or t.get("natural") == "water":
            kind = "bunker" if g == "bunker" else "water"
            hazards.append((kind, geom(e)))

    ctags = course["tags"] if course else {}
    if course and course.get("rings"):
        course_polys = [[P.xy(a, b) for a, b in r] for r in course["rings"]]
    elif course and len(geom(course)) > 2:
        course_polys = [geom(course)]
    else:
        course_polys = []

    def mostly_inside(line):
        if not course_polys:
            return True
        ins = sum(1 for q in line if any(point_in_poly(q, pl) or dist_point_poly(q, pl) < 5
                                         for pl in course_polys))
        return ins >= 0.8 * len(line)

    out_holes = []
    for e, line in holes:
        t = e["tags"]
        if group is not None and hole_group(t) != group:
            continue
        num = as_int(t.get("ref"))
        if num is None or len(line) < 2 or not mostly_inside(line):
            continue
        tee_end, green_end = line[0], line[-1]
        # green: polygon containing the end of the hole line, else nearest
        cand = sorted(range(len(greens)), key=lambda i: dist_point_poly(green_end, greens[i][1]))
        gi = cand[0] if cand and dist_point_poly(green_end, greens[cand[0]][1]) < 40 else None
        approach = line[-2]
        if gi is not None:
            outline = greens[gi][1]
            # Mappers end the hole line on the target (needed for double
            # greens); use it as the centre when it lies on the green.
            aim = green_end if point_in_poly(green_end, outline) else None
            front, center, back = green_points(outline, approach, aim)
        else:
            front = center = back = green_end
            outline = None
        pin = next((p for _, p in pins if outline and point_in_poly(p, outline)
                    and math.dist(p, center) < 25), None)
        # tees: close to the start of the hole line and pointing at this green
        hole_len = sum(math.dist(line[i], line[i + 1]) for i in range(len(line) - 1))
        dir_line = math.atan2(line[1][1] - tee_end[1], line[1][0] - tee_end[0])
        hole_tees = []
        for te, tg in tees:
            c = centroid(tg) if len(tg) > 2 else tg[0]
            d0 = dist_point_poly(tee_end, tg) if len(tg) > 2 else math.dist(tee_end, tg[0])
            if d0 > 60:
                continue
            # the tee must sit behind/near the line start, not on another hole
            if dist_point_line(c, line) > 25 and d0 > 15:
                continue
            tt = te.get("tags", {})
            hole_tees.append({
                "name": tt.get("tee") or tt.get("colour") or tt.get("name"),
                "position": P.ll(*c),
                "length_m": round(math.dist(c, line[1]) + hole_len - math.dist(tee_end, line[1])
                                  if len(line) > 2 else math.dist(c, center)),
            })
        hole_tees.sort(key=lambda x: -x["length_m"])
        if not hole_tees:
            hole_tees.append({"name": None, "position": P.ll(*tee_end), "length_m": round(hole_len)})
        # hazards close to the line of play, with distance from the tee
        hz = []
        for kind, hg in hazards:
            if len(hg) < 3:
                continue
            c = centroid(hg)
            if dist_point_line(c, line) < 35:
                ds = [math.dist(tee_end, q) for q in hg]
                hz.append({"type": kind, "center": P.ll(*c),
                           "from_tee_m": [round(min(ds)), round(max(ds))]})
        hz.sort(key=lambda z: z["from_tee_m"][0])
        out_holes.append({
            "number": num,
            "par": as_int(t.get("par")),
            "stroke_index": as_int(t.get("handicap")),
            "length_m_osm": as_int(t.get("dist")),
            "line_of_play": [P.ll(*p) for p in line],
            "green": {
                "front": P.ll(*front), "center": P.ll(*center), "back": P.ll(*back),
                "depth_m": round(math.dist(front, back), 1),
                "outline": [P.ll(*p) for p in outline] if outline else None,
            },
            "pin": P.ll(*pin) if pin else None,
            "tees": hole_tees,
            "hazards": hz,
            "source": {"osm_way": e["id"]},
        })
    out_holes.sort(key=lambda h: h["number"])
    # keep one entry per hole number (first wins) and note duplicates
    seen, dedup, dupes = set(), [], []
    for h in out_holes:
        if h["number"] in seen:
            dupes.append(h["number"]); continue
        seen.add(h["number"]); dedup.append(h)
    out_holes = dedup

    # ---- merge an optional scorecard (par, stroke index, tee sets)
    tee_sets, note = [], ""
    if scorecard:
        sc = json.load(open(scorecard))
        note = sc.get("note", "")
        by_no = {h["number"]: h for h in out_holes}
        for sh in sc["holes"]:
            h = by_no.get(sh["number"])
            if h is None:
                h = {"number": sh["number"], "par": None, "stroke_index": None,
                     "length_m_osm": None, "line_of_play": None,
                     "green": None, "pin": None, "tees": [], "hazards": [],
                     "source": {"osm_way": None}}
                by_no[sh["number"]] = h
            h["par"] = sh.get("par") or h["par"]
            h["stroke_index"] = sh.get("stroke_index") or h["stroke_index"]
        out_holes = [by_no[k] for k in sorted(by_no)]
        for ts in sc.get("tee_sets", []):
            tee_sets.append({k: ts[k] for k in ("name", "course_rating", "slope", "par") if k in ts})
            for h, L in zip(out_holes, ts.get("lengths_m", [])):
                h.setdefault("scorecard_lengths_m", {})[ts["name"]] = L

    # ---- some holes missing from the map: add empty ones to set up in the app
    if out_holes and not scorecard:
        top = 18 if max(h["number"] for h in out_holes) > 9 or len(out_holes) > 9 else 9
        have = {h["number"] for h in out_holes}
        out_holes += [{"number": i, "par": None, "stroke_index": None, "length_m_osm": None,
                       "line_of_play": None, "green": None, "pin": None, "tees": [], "hazards": [],
                       "source": {"osm_way": None}} for i in range(1, top + 1) if i not in have]
        out_holes.sort(key=lambda h: h["number"])

    # ---- no hole lines and no scorecard: make empty holes so the app can be set up
    if not out_holes:
        ngreens = sum(1 for e in els if e.get("tags", {}).get("golf") == "green")
        nh = as_int(ctags.get("golf:holes")) or (18 if ngreens >= 14 else 9 if ngreens >= 9 else 0)
        out_holes = [{"number": i, "par": None, "stroke_index": None, "length_m_osm": None,
                      "line_of_play": None, "green": None, "pin": None, "tees": [], "hazards": [],
                      "source": {"osm_way": None}} for i in range(1, nh + 1)]

    # ---- map features for drawing, and greens not tied to any hole yet
    used = set()
    for h in out_holes:
        if h["green"] and h["green"]["outline"]:
            used.add(tuple(h["green"]["outline"][0]))
    features, free_greens = [], []
    for e in els:
        t = e.get("tags", {})
        kind = t.get("golf") or ("water" if t.get("natural") == "water" else None)
        if kind not in ("green", "tee", "fairway", "bunker", "water_hazard",
                        "lateral_water_hazard", "water", "rough", "driving_range") \
                or "geometry" not in e:
            continue
        g = [P.ll(*q) for q in geom(e)]
        features.append({"type": kind, "pts": [[round(x, 6), round(y, 6)] for x, y in g]})
        if kind == "green" and tuple(g[0]) not in used:
            free_greens.append({"osm_way": e["id"], "center": P.ll(*centroid(geom(e))),
                                "outline": g})

    n = len(out_holes)
    loops = []
    if n >= 18:
        loops = [{"name": "Front 9", "holes": list(range(1, 10))},
                 {"name": "Back 9", "holes": list(range(10, 19))}]
    elif n >= 9:
        loops = [{"name": "9 holes", "holes": list(range(1, 10))}]

    name = ctags.get("name") or "Unnamed course"
    if group:
        name = f"{name} – {group}"
    mapped = [h for h in out_holes if h["green"]]
    data = {
        "schema": "golf-course/0.1",
        "name": name,
        "osm": {"type": course["type"], "id": course["id"]} if course else None,
        "center": P.ll(0, 0),
        "website": ctags.get("website"),
        "holes_count": n,
        "par_total": sum(h["par"] or 0 for h in out_holes) or None,
        "loops": loops,
        "round_options": (["18 holes", "Front 9", "Back 9"] if n >= 18 else
                          ["9 holes"] if n >= 9 else []),
        "tee_sets": tee_sets,
        "note": note,
        "holes": out_holes,
        "unassigned_greens": free_greens,
        "features": features,
        "quality": {
            "holes_with_par": sum(1 for h in out_holes if h["par"]),
            "holes_with_stroke_index": sum(1 for h in out_holes if h["stroke_index"]),
            "holes_with_green": len(mapped),
            "duplicate_hole_numbers": dupes,
        },
        "license": "Data (c) OpenStreetMap contributors, ODbL 1.0",
    }
    watch = {
        "schema": "golf-course-watch/0.1",
        "name": name,
        "round_options": data["round_options"],
        "holes": [{
            "n": h["number"], "par": h["par"], "si": h["stroke_index"],
            "f": h["green"]["front"], "c": h["green"]["center"], "b": h["green"]["back"],
            "tee": h["tees"][0]["position"] if h["tees"] else None,
            "hz": [[z["type"][0], z["center"]] for z in h["hazards"]][:4],
        } if h["green"] else {"n": h["number"], "par": h["par"], "si": h["stroke_index"]}
            for h in out_holes],
    }
    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, "course.json"), "w") as f:
        json.dump(data, f, indent=1)
    with open(os.path.join(out_dir, "watch.json"), "w") as f:
        json.dump(watch, f, separators=(",", ":"))
    print(f"{name}: {n} holes, quality {data['quality']}")
    return data


def distances(course, hole_no, lat, lon):
    h = next(h for h in course["holes"] if h["number"] == hole_no)
    g = h["green"]
    return {k: round(haversine(lat, lon, *g[k])) for k in ("front", "center", "back")}


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "find":
        find(*sys.argv[2:6])
    elif cmd == "fetch":
        fetch(sys.argv[2], sys.argv[3], sys.argv[4])
    elif cmd == "find-api":
        find_api(*sys.argv[2:6])
    elif cmd == "fetch-api":
        fetch_api(sys.argv[2], sys.argv[3], sys.argv[4])
    elif cmd == "build":
        build(sys.argv[2], sys.argv[3], sys.argv[4] if len(sys.argv) > 4 else None)
    else:
        print(__doc__)
