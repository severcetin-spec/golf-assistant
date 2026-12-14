#!/usr/bin/env python3
"""Course data for the native Apple Watch app: one compact JSON with every
course's holes (par, stroke index, tee, green front/centre/back, hazards).

Usage: python3 make_watch_data.py out.json courses/<slug> [...]
"""
import json, os, sys
import make_app

def course(d):
    c = make_app.pack(d)
    holes = []
    for h in c["holes"]:
        if not h.get("green"):
            continue
        g = h["green"]
        holes.append({"n": h["n"], "par": h.get("par") or 4, "si": h.get("si"),
                      "tee": h["tees"][0]["pos"] if h.get("tees") else h["line"][0],
                      "f": g["f"], "c": g["c"], "b": g["b"], "l": h.get("line") or [],
                      "hz": [{"t": z["type"], "p": [round(sum(p[0] for p in z["pts"]) / len(z["pts"]), 6),
                                                    round(sum(p[1] for p in z["pts"]) / len(z["pts"]), 6)]} for z in h.get("hz", [])][:6]})
    return {"name": c["name"], "center": c["center"], "holes": holes,
            "tees": [{"name": t["name"], "cr": t.get("course_rating"), "slope": t.get("slope"), "par": t.get("par")} for t in c.get("tee_sets", [])]}

if __name__ == "__main__":
    out = [course(d) for d in sys.argv[2:]]
    out = [c for c in out if c["holes"]]
    json.dump({"license": "Map data © OpenStreetMap contributors (ODbL)", "courses": out}, open(sys.argv[1], "w"), separators=(",", ":"))
    print(f"{len(out)} courses, {sum(len(c['holes']) for c in out)} holes, {os.path.getsize(sys.argv[1]) // 1024} KB")
