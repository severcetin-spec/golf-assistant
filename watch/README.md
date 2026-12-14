# Golf Watch (native Apple Watch app, first version)

Standalone watchOS app (no iPhone app needed): GPS distance to the front, centre
and back of the green, club suggestion, next hazard, automatic course and hole
detection, Digital Crown to change hole, score with Stableford points, and shot
marking that learns your club distances. Course data: `GolfWatch/courses.json`
(built by `make_watch_data.py` from the same OpenStreetMap data as the phone app).

Build on a Mac with Xcode 16 or later:

    brew install xcodegen      # once
    cd watch && xcodegen generate
    open GolfWatch.xcodeproj   # pick an Apple Watch simulator, press Run

Simulated position: Features > Location > Custom Location in the Simulator, or
`xcrun simctl location <watch-sim> set 43.1495,5.7279` (Golf Frégate Provence).
