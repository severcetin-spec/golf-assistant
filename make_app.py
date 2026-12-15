#!/usr/bin/env python3
"""Pack course.json files into the single-file prototype page.

Usage: python3 make_app.py app.html courses/saint-donat courses/st-andrews-old ...
"""
import json, math, sys, os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import osm_golf as og

HERE = os.path.dirname(os.path.abspath(__file__))


def r6(p):
    return [round(p[0], 6), round(p[1], 6)]


def env_xy(course_dir, P):
    """Surroundings for the 3D view as flat [x, y, x, y, ...] lists in whole metres."""
    fn = os.path.join(course_dir, "env.json")
    if not os.path.exists(fn):
        return None
    e = json.load(open(fn))
    flat = lambda pts: [round(v) for p in pts for v in P.xy(*p)]
    out = {k: [flat(l) for l in e[k]] for k in ("woods", "rows", "paths", "buildings")}
    out["trees"] = flat(e["trees"])
    return out


SCORECARDS = json.load(open(os.path.join(HERE, "data", "scorecards_golfpass.json"))) \
    if os.path.exists(os.path.join(HERE, "data", "scorecards_golfpass.json")) else {}


def fill_scorecard(c):
    """Fill pars, stroke indexes and tee ratings the map data lacks (never overrides it)."""
    sc = SCORECARDS.get(c["name"])
    if not sc:
        return
    for h in c["holes"]:
        i = h["number"] - 1
        if sc.get("par") and i < len(sc["par"]) and not h.get("par"):
            h["par"] = sc["par"][i]
        if sc.get("si") and i < len(sc["si"]) and not h.get("stroke_index"):
            h["stroke_index"] = sc["si"][i]
    if not c.get("tee_sets") and sc.get("tees"):
        par = sum(h.get("par") or 0 for h in c["holes"])
        c["tee_sets"] = [{"name": n, "course_rating": cr, "slope": sl, "par": par} for n, cr, sl in sc["tees"]]
        c["note"] = (c.get("note") or "") + " Pars, stroke indexes and tee slopes from the GolfPass scorecard; check them against the club's card."


def add_blank_holes(c):
    """Courses whose holes are not in the map data still get 18 empty holes, so the
    player can set each green up on the course ("I'm on this green") or on the map."""
    if c["holes"]:
        return
    c["holes"] = [{"number": n, "par": None, "stroke_index": None, "green": None, "tees": []} for n in range(1, 19)]
    c["round_options"] = ["18 holes", "Front 9", "Back 9"]
    c["note"] = ((c.get("note") or "") + " The holes of this course are not in the map data yet: set each green up by"
                 " standing on it and tapping \"I'm on this green\". If it is a 9-hole course, choose Front 9.").strip()


def pack(course_dir):
    c = json.load(open(os.path.join(course_dir, "course.json")))
    add_blank_holes(c)
    fill_scorecard(c)
    P = og.Proj(*c["center"])
    hazards = [f for f in c["features"] if f["type"] in
               ("bunker", "water_hazard", "lateral_water_hazard", "water")]
    holes = []
    for h in c["holes"]:
        o = {"n": h["number"], "par": h["par"], "si": h["stroke_index"]}
        if h.get("scorecard_lengths_m"):
            o["sc"] = h["scorecard_lengths_m"]
        if h["green"]:
            g = h["green"]
            o["green"] = {"f": r6(g["front"]), "c": r6(g["center"]), "b": r6(g["back"])}
            o["tees"] = [{"name": t["name"], "pos": r6(t["position"]), "len": t["length_m"]} for t in h["tees"]]
            o["line"] = [r6(p) for p in h["line_of_play"]]
            line = [P.xy(*p) for p in h["line_of_play"]]
            o["hz"] = []
            for f in hazards:
                pts = [P.xy(*p) for p in f["pts"]]
                if og.dist_point_line(og.centroid(pts), line) < 35:
                    o["hz"].append({"type": "bunker" if f["type"] == "bunker" else "water", "pts": f["pts"]})
        holes.append(o)
    return {
        "name": c["name"],
        "center": c["center"],
        "round_options": c["round_options"],
        "tee_sets": c.get("tee_sets", []),
        "holes": holes,
        "features": c["features"],
        "free_greens": [{"center": r6(g["center"]), "outline": [r6(p) for p in g["outline"]]}
                        for g in c.get("unassigned_greens", [])] if any(not h["green"] for h in c["holes"]) else [],
        "license": "Map data © OpenStreetMap contributors (ODbL)",
        "note": c.get("note", ""),
        "env": env_xy(course_dir, P),
        "terrain": json.load(open(os.path.join(course_dir, "terrain.json")))
                   if os.path.exists(os.path.join(course_dir, "terrain.json")) else None,
    }


if __name__ == "__main__":
    out = sys.argv[1]
    courses = [pack(d) for d in sys.argv[2:]]
    tpl = open(os.path.join(HERE, "app_template.html")).read()
    html = tpl.replace("/*__COURSES__*/[]", json.dumps(courses, separators=(",", ":")))
    open(out, "w").write(html)
    print(f"wrote {out} ({len(html)//1024} KB, {len(courses)} courses)")
