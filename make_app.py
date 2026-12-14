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


def pack(course_dir):
    c = json.load(open(os.path.join(course_dir, "course.json")))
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
