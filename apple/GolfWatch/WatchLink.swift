import Foundation
import WatchConnectivity

/// Watch side of the iPhone link. Sends each round to the iPhone (queued, so it
/// arrives even if the phone is out of range for a while) and receives the
/// player's handicap and club distances from the iPhone app.
final class WatchLink: NSObject, WCSessionDelegate {
    static let shared = WatchLink()
    /// Called on the main queue with the handicap and club table sent by the iPhone.
    var onContext: ((Double?, [Double]?) -> Void)?

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// `card` is the round in the iPhone app's own format (see RoundStore.webCard).
    func send(card: [String: Any]) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              let data = try? JSONSerialization.data(withJSONObject: card) else { return }
        // drop older queued copies of the same round so only the latest one travels
        let id = card["watchId"] as? String
        for t in WCSession.default.outstandingUserInfoTransfers where (t.userInfo["watchId"] as? String) == id { t.cancel() }
        WCSession.default.transferUserInfo(["card": data, "watchId": id ?? ""])
    }

    func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        if state == .activated { apply(s.receivedApplicationContext) }
    }
    func session(_ s: WCSession, didReceiveApplicationContext ctx: [String: Any]) { apply(ctx) }

    private func apply(_ ctx: [String: Any]) {
        guard !ctx.isEmpty else { return }
        let hi = ctx["handicap"] as? Double
        let clubs = (ctx["clubs"] as? [NSNumber])?.map { $0.doubleValue }
        DispatchQueue.main.async { self.onContext?(hi, clubs) }
    }
}
