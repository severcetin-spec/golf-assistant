import Foundation
import WatchConnectivity

/// iPhone side of the Apple Watch link. Receives rounds played on the watch and
/// sends the player's handicap and club distances to the watch.
final class PhoneLink: NSObject, WCSessionDelegate {
    static let shared = PhoneLink()
    /// Called on the main queue with a round from the watch (JSON text in the web app's round format).
    var onCard: ((String) -> Void)?
    private(set) var watchInstalled = false

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func sendContext(handicap: Double, clubs: [Double]) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isWatchAppInstalled else { return }
        try? WCSession.default.updateApplicationContext(["handicap": handicap, "clubs": clubs])
    }

    func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        watchInstalled = s.isWatchAppInstalled
    }
    func sessionDidBecomeInactive(_ s: WCSession) {}
    func sessionDidDeactivate(_ s: WCSession) { s.activate() }   // the player switched to another watch
    func sessionWatchStateDidChange(_ s: WCSession) { watchInstalled = s.isWatchAppInstalled }

    func session(_ s: WCSession, didReceiveUserInfo info: [String: Any] = [:]) {
        guard let d = info["card"] as? Data, let text = String(data: d, encoding: .utf8) else { return }
        DispatchQueue.main.async { self.onCard?(text) }
    }
}
