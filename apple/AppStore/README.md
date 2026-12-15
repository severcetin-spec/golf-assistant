# App Store submission kit

## Before submitting
1. Privacy policy URL: https://golf-coach.maxmarine.workers.dev/privacy (the coach Worker serves `docs/privacy.html`; redeploy the Worker after editing it). Put it in App Store Connect (App Privacy > Privacy Policy URL); the app's Settings already links to it.
2. App Privacy answers ("nutrition label"):
   - Data used to track you: none.
   - Data linked to you: none.
   - Data not linked to you: **Usage data > Other usage data** only if the AI coach server is switched on (golf statistics sent for tips). Location and Health data are not collected (they never leave the device).
3. Screenshots: 6.9" and 6.5" iPhone, plus Apple Watch. Take them in the simulator: Play tab on a mapped hole with distances, My games, the round review with coach tips, onboarding page 1, and the watch distance screen.
4. Age rating: 4+. Category: Sports (secondary: Health & Fitness).
5. Paste the review notes below into App Review Information > Notes.

## Review notes (paste into App Store Connect)
Golf Assistant AI is a golf GPS rangefinder and coach for iPhone and Apple Watch.

Native features: Core Location distances to the front, middle and back of the green; a native onboarding, round history (My games) and settings; a native Apple Watch app with its own GPS, Digital Crown hole navigation, scoring and shot marking; a golf workout session (HealthKit) during the round; Watch Connectivity to send rounds from the watch to the iPhone; iCloud key-value storage backup of rounds; scorecard images rendered natively and shared with the share sheet. The hole maps, 3D view and coach screens are drawn with web technology inside the app; all of the app's code and course data are bundled, nothing is loaded from a website.

How to test without being on a golf course: on the Play tab, pick any course (for example "Golf de Barbaroux") and tap anywhere on the hole map to set your position: distances, the suggested club and hazards update. Enter a score with + and −, tap "Save hole & get tips", then "Finish round & review". The round appears in My games, where the Share button creates the scorecard image.

Location is used only while the app is open. Health: the watch saves the round as a golf workout. No account or login is needed.

## Listing text
See `listing-en.md` and `listing-fr.md`.
