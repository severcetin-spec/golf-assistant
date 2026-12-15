#!/bin/sh
# Rebuilds the web app (index.html) and the copy inside the iPhone app from app_template.html and the course files.
# The course order is the order of the course list in the app.
set -e
cd "$(dirname "$0")"
python3 make_app.py index.html \
  courses/saint-donat courses/auron-mountain-golf courses/golf-de-barbaroux courses/golf-de-beauvallon courses/golf-de-biot \
  courses/golf-de-gassin courses/golf-de-la-grande-bastide courses/golf-de-la-sainte-baume courses/golf-de-la-vanade \
  courses/golf-de-roquebrune courses/golf-de-sainte-maxime courses/golf-de-valcros courses/golf-de-valescure \
  courses/golf-de-valgarde courses/golf-dopio-valbonne courses/golf-esterel-latitude courses/golf-fregate-provence \
  courses/golf-grasse-country-club-claux-amic courses/golf-roches-d-azur courses/le-provencal-golf \
  courses/old-course-cannes-golf-links courses/riviera-golf-club courses/saint-endreol courses/terre-blanche-chateau \
  courses/terre-blanche-riou courses/valberg-golf-club courses/victoria-golf-club courses/vidauban-golf-club \
  courses/royal-mougins-golf courses/golf-country-club-cannes-mougins courses/golf-de-la-tour-d-opio \
  courses/monte-carlo-golf-club courses/golf-country-club-de-nice courses/golf-club-de-menton courses/domaine-de-taulane \
  courses/st-andrews-old
cp index.html apple/GolfPhone/web/index.html
