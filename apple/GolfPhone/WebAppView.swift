import SwiftUI
import WebKit
import CoreLocation

/// The golf assistant web app (bundled index.html) in a native shell.
/// GPS comes from Core Location and is handed to the page through a small
/// navigator.geolocation bridge, because a local page has no web geolocation.
struct WebAppView: UIViewRepresentable {
    func makeCoordinator() -> Bridge { Bridge() }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()   // keeps rounds, scorecards and settings between launches
        let js = """
        (function(){
          const watchers = {}; let next = 1, last = null;
          window.__golfFix = function(p){ last = p; for (const k in watchers) try { watchers[k].ok(p); } catch(e){} };
          window.__golfErr = function(code, msg){ for (const k in watchers) try { watchers[k].err && watchers[k].err({code, message: msg}); } catch(e){} };
          const geo = {
            watchPosition(ok, err){ const id = next++; watchers[id] = {ok, err}; window.webkit.messageHandlers.golfGeo.postMessage('start'); if (last) setTimeout(() => ok(last), 0); return id; },
            clearWatch(id){ delete watchers[id]; if (!Object.keys(watchers).length) window.webkit.messageHandlers.golfGeo.postMessage('stop'); },
            getCurrentPosition(ok, err){ const id = geo.watchPosition(p => { geo.clearWatch(id); ok(p); }, e => { geo.clearWatch(id); err && err(e); }); }
          };
          Object.defineProperty(navigator, 'geolocation', { value: geo, configurable: true });
        })();
        """
        cfg.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        cfg.userContentController.add(context.coordinator, name: "golfGeo")
        let web = WKWebView(frame: .zero, configuration: cfg)
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.06, green: 0.10, blue: 0.08, alpha: 1)
        web.scrollView.contentInsetAdjustmentBehavior = .never
        context.coordinator.web = web
        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "web") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return web
    }
    func updateUIView(_ v: WKWebView, context: Context) {}

    final class Bridge: NSObject, WKScriptMessageHandler, CLLocationManagerDelegate {
        weak var web: WKWebView?
        private let lm = CLLocationManager()
        override init() { super.init(); lm.delegate = self; lm.desiredAccuracy = kCLLocationAccuracyBest; lm.distanceFilter = 2; lm.activityType = .fitness }

        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
            guard let cmd = m.body as? String else { return }
            if cmd == "start" {
                UIApplication.shared.isIdleTimerDisabled = true   // keep the screen on during a round
                lm.requestWhenInUseAuthorization(); lm.startUpdatingLocation()
                if let l = lm.location { send(l) }   // give the page a fix right away
            } else if cmd == "stop" {
                UIApplication.shared.isIdleTimerDisabled = false
                lm.stopUpdatingLocation()
            }
        }
        func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
            guard let l = locs.last else { return }
            send(l)
        }
        private func send(_ l: CLLocation) {
            guard l.horizontalAccuracy >= 0 else { return }
            let js = String(format: "window.__golfFix && window.__golfFix({coords:{latitude:%.7f,longitude:%.7f,accuracy:%.1f,heading:%@,speed:%@,altitude:%.1f},timestamp:%.0f})",
                            l.coordinate.latitude, l.coordinate.longitude, l.horizontalAccuracy,
                            l.course >= 0 ? String(format: "%.0f", l.course) : "null",
                            l.speed >= 0 ? String(format: "%.1f", l.speed) : "null",
                            l.altitude, l.timestamp.timeIntervalSince1970 * 1000)
            web?.evaluateJavaScript(js)
        }
        func locationManager(_ m: CLLocationManager, didFailWithError e: Error) {
            if (e as? CLError)?.code == .locationUnknown { return }   // temporary, Core Location keeps trying
            web?.evaluateJavaScript("window.__golfErr && window.__golfErr(2, 'No GPS signal')")
        }
        func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
            switch m.authorizationStatus {
            case .denied, .restricted: web?.evaluateJavaScript("window.__golfErr && window.__golfErr(1, 'Location permission is off')")
            case .authorizedWhenInUse, .authorizedAlways: m.startUpdatingLocation()
            default: break
            }
        }
    }
}
