# Golf Assistant: iPhone + Apple Watch apps

- `GolfPhone`: native iPhone app. It shows the golf assistant web app (`GolfPhone/web/index.html`,
  a copy of the repo's index.html) and passes the iPhone's GPS to it. Data such as rounds and scorecards stays on the phone.
- `GolfWatch`: native Apple Watch app (works on its own too): GPS distances, auto hole, crown, score, Stableford, shot marking.

Build:

    brew install xcodegen          # once
    cd apple && xcodegen generate
    open GolfAssistant.xcodeproj

TestFlight: set your team (Signing & Capabilities, or DEVELOPMENT_TEAM in project.yml), change APP_ID_PREFIX if
the bundle ID is taken, create the app in App Store Connect with that bundle ID, then Product > Archive >
Distribute App > App Store Connect > Upload. After processing, add testers in App Store Connect > TestFlight.

After changing the web app, copy the new index.html into GolfPhone/web/ before archiving.
