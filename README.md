# Golf assistant: free prototype (OpenStreetMap)

Live page: https://claude.ai/artifact/8Ufq4M1WUhbXscufAnoUkU

## Files
- `osm_golf.py`: importer. Downloads a course from OpenStreetMap and builds `course.json` (full, for iPhone) and `watch.json` (points only, for Apple Watch).
- `make_app.py` + `app_template.html`: packs course files into the one-page prototype `golf-assistant-prototype.html`.
- `data/`: raw OSM downloads and the Saint-Donat scorecard.
- `courses/`: built course files.

## Rebuild
```
python3 osm_golf.py find-api 43.60 6.93 43.66 7.00                 # list courses in a box
python3 osm_golf.py fetch-api way 30657111 data/saint-donat.osm.json
python3 osm_golf.py build data/saint-donat.osm.json courses/saint-donat data/saint-donat.scorecard.json
python3 make_app.py golf-assistant-prototype.html courses/saint-donat courses/st-andrews-old
```
The Overpass service (overpass-api.de and mirrors) failed from this environment in Dec 2026, so `*-api` commands use the main OSM API in small tiles. Keep use light (it is a shared, volunteer-run service).

## Region (Alpes-Maritimes + Var)
Raw data came from one Overpass query run on the Mac (osm/region.json there); in the cloud each course was fetched with `fetch-api` into `data/region/`. Course list with completeness: `courses/region_index.json`.
Not in the app (fewer than 9 greens mapped in OSM): Royal Mougins, Cannes-Mougins, Monte-Carlo, Nice, Menton, Tour d'Opio, Domaine de Taulane.
Courses with missing holes get empty holes that the player links by tapping the green once.

## Other features
- Score entry per hole, round card, built-in coach rules; AI coach via the artifact `sample` capability (falls back to built-in rules elsewhere).
- 3D view: `elevation.py` samples open Terrain Tiles (AWS, s3.amazonaws.com) into `courses/<slug>/terrain.json`; the page draws it with three.js r128 from cdnjs.

## Courses
| Course | OSM | Holes from OSM | Notes |
|---|---|---|---|
| Golf Country Club de Saint-Donat (Grasse / Mouans-Sartoux) | way 30657111 | 0 of 18 | Greens and tees are mapped, but no hole lines, so the app asks you to tap each hole's green once. Par, stroke index, tee lengths, rating and slope come from the GolfPass scorecard. |
| Old Course, St Andrews | way 1019045811 | 18 of 18 | Fully mapped with hole lines. Stroke index only on 5 holes. |

## Known limits
- Front/back of the green are measured along the line of play; on huge double greens (St Andrews) the "green" depth is large.
- 9-hole handicap uses half the 18-hole course handicap (approximation of the World Handicap System rule).
- Club distances are rough defaults scaled by handicap; players should enter their own.
- GPS does not work inside the claude.ai viewer; it works when the HTML file is opened directly in a browser on the phone.

Map data © OpenStreetMap contributors, ODbL 1.0.
