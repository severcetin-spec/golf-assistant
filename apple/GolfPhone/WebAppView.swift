import SwiftUI
import WebKit
import CoreLocation

/// The course screen: the golf assistant web app (bundled index.html), which the
/// app model keeps alive while the player moves between tabs.
struct WebAppView: UIViewRepresentable {
    let model: AppModel
    func makeUIView(context: Context) -> WKWebView { model.web }
    func updateUIView(_ v: WKWebView, context: Context) {}
}

/// Owns the web view and everything native around it: GPS, the data backup,
/// the Apple Watch link, the AI coach and the share sheet.
@MainActor
final class AppModel: NSObject, ObservableObject {
    @Published var rounds: [GolfRound] = []
    @Published var handicap: Double = 18
    let web: WKWebView
    private let vault = DataVault.shared
    private let geo = GeoBridge()
    private var pageReady = false
    private var pendingCards: [String] = UserDefaults.standard.stringArray(forKey: "pendingWatchCards") ?? [] {
        didSet { UserDefaults.standard.set(pendingCards, forKey: "pendingWatchCards") }
    }

    /// The language the web app should use: the app's language from iOS settings.
    nonisolated static var language: String { Bundle.main.preferredLocalizations.first?.hasPrefix("fr") == true ? "fr" : "en" }

    override init() {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        web = WKWebView(frame: .zero, configuration: cfg)
        super.init()
        let ucc = cfg.userContentController
        // restore anything the web view's own storage lost, before the page reads it
        ucc.addUserScript(WKUserScript(source: vault.restoreScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        ucc.addUserScript(WKUserScript(source: "window.__golfNative=true;window.__golfLang='\(Self.language)';" + GeoBridge.script,
                                       injectionTime: .atDocumentStart, forMainFrameOnly: true))
        for name in ["golfGeo", "golfStore", "golfReady", "golfWatchCtx", "golfAI", "golfShareRound"] {
            ucc.add(WeakHandler(self), name: name)
        }
        geo.web = web
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.06, green: 0.10, blue: 0.08, alpha: 1)
        web.scrollView.contentInsetAdjustmentBehavior = .never
        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "web") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        vault.onChange = { [weak self] in Task { @MainActor in self?.refresh() } }
        PhoneLink.shared.onCard = { [weak self] card in Task { @MainActor in self?.receiveWatchCard(card) } }
        PhoneLink.shared.activate()
        refresh()
    }

    func refresh() {
        rounds = GolfRound.all(from: vault)
        if let hi = vault.json("hi") as? NSNumber { handicap = hi.doubleValue }
    }

    // MARK: calls into the web app
    private func js(_ code: String) { web.evaluateJavaScript(code) }
    private func jsArg(_ v: Any) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: [v]), let s = String(data: d, encoding: .utf8) else { return "null" }
        return String(s.dropFirst().dropLast())
    }
    func setHandicap(_ v: Double) { handicap = v; js("window.__golfSetHI && window.__golfSetHI(\(v))") }
    /// From onboarding: handicap and the player's usual driver carry in metres.
    func setup(handicap: Double, driver: Double) {
        self.handicap = handicap
        js("window.__golfSetup && window.__golfSetup({hi:\(handicap),driver:\(driver)})")
    }
    func deleteRound(_ id: Int) { js("window.__golfDeleteRound && window.__golfDeleteRound(\(id))") }

    private func receiveWatchCard(_ card: String) {
        if pageReady { js("window.__golfWatchCard && window.__golfWatchCard(\(card))") } else { pendingCards.append(card) }
    }

    // MARK: share
    func share(_ round: GolfRound) {
        var items: [Any] = [round.shareText]
        if let img = ScorecardImage.render(round) { items.insert(img, at: 0) }
        present(UIActivityViewController(activityItems: items, applicationActivities: nil))
    }
    func shareArchive() {
        guard let url = vault.exportFile() else { return }
        present(UIActivityViewController(activityItems: [url], applicationActivities: nil))
    }
    private func present(_ vc: UIViewController) {
        guard let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { return }
        var top = root; while let p = top.presentedViewController { top = p }
        vc.popoverPresentationController?.sourceView = top.view
        top.present(vc, animated: true)
    }

    // MARK: messages from the web app
    fileprivate func handle(_ name: String, _ body: Any) {
        switch name {
        case "golfGeo":
            if let cmd = body as? String { geo.command(cmd) }
        case "golfStore":
            guard let o = body as? [String: Any], let k = o["k"] as? String else { return }
            vault.set(k, o["v"] as? String)
        case "golfReady":
            pageReady = true
            let cards = pendingCards; pendingCards = []
            cards.forEach { js("window.__golfWatchCard && window.__golfWatchCard(\($0))") }
        case "golfWatchCtx":
            guard let o = body as? [String: Any], let hi = (o["handicap"] as? NSNumber)?.doubleValue,
                  let clubs = (o["clubs"] as? [NSNumber])?.map({ $0.doubleValue }) else { return }
            handicap = hi
            PhoneLink.shared.sendContext(handicap: hi, clubs: clubs)
        case "golfAI":
            guard let o = body as? [String: Any], let id = o["id"] as? String, let prompt = o["prompt"] as? String else { return }
            Task {
                let r = await AICoach.ask(prompt, tier: o["tier"] as? String)
                switch r {
                case .success(let text): self.js("window.__golfAIReply && window.__golfAIReply(\(self.jsArg(id)),\(self.jsArg(text)),null)")
                case .failure(let e): self.js("window.__golfAIReply && window.__golfAIReply(\(self.jsArg(id)),null,\(self.jsArg(e.message)))")
                }
            }
        case "golfShareRound":
            guard let id = (body as? NSNumber)?.intValue else { return }
            refresh()
            if let r = rounds.first(where: { $0.id == id }) { share(r) }
        default: break
        }
    }

    /// Avoids a retain cycle between the web view's content controller and the model.
    private final class WeakHandler: NSObject, WKScriptMessageHandler {
        weak var model: AppModel?
        init(_ m: AppModel) { model = m }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
            let name = m.name, body = m.body
            MainActor.assumeIsolated { model?.handle(name, body) }
        }
    }
}

/// GPS for the page: Core Location fixes handed to a small navigator.geolocation
/// replacement, because a local page has no web geolocation.
final class GeoBridge: NSObject, CLLocationManagerDelegate {
    static let script = """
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
    weak var web: WKWebView?
    private let lm = CLLocationManager()
    override init() { super.init(); lm.delegate = self; lm.desiredAccuracy = kCLLocationAccuracyBest; lm.distanceFilter = 2; lm.activityType = .fitness }

    func command(_ cmd: String) {
        if cmd == "start" {
            UIApplication.shared.isIdleTimerDisabled = true   // keep the screen on during a round
            // On a fresh install, wait for the welcome screens: the third one explains GPS and asks.
            // locationManagerDidChangeAuthorization starts updates once the user answers there.
            if lm.authorizationStatus == .notDetermined {
                if UserDefaults.standard.bool(forKey: "onboarded") { lm.requestWhenInUseAuthorization() }
            } else { lm.startUpdatingLocation() }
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
        case .authorizedWhenInUse, .authorizedAlways: if UIApplication.shared.isIdleTimerDisabled { m.startUpdatingLocation() }
        default: break
        }
    }
}
