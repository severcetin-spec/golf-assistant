import Foundation

/// A saved round, read from the web app's archive (same data as "My games" in the Play tab).
struct GolfRound: Identifiable, Hashable {
    struct HoleResult: Hashable { let n: Int; let strokes: Int; let putts: Int; let par: Int?; let strokesReceived: Int? }
    let id: Int
    let course: String
    let date: String
    let round: String
    let tee: String?
    let done: Bool
    let fromWatch: Bool
    let differential: Double?
    let holes: [HoleResult]

    var strokes: Int { holes.reduce(0) { $0 + $1.strokes } }
    var par: Int { holes.reduce(0) { $0 + ($1.par ?? 0) } }
    var putts: Int { holes.reduce(0) { $0 + $1.putts } }
    var toPar: Int { strokes - par }
    var toParText: String { toPar == 0 ? "E" : (toPar > 0 ? "+\(toPar)" : "\(toPar)") }
    /// Stableford points, when the handicap strokes per hole are known.
    var stableford: Int? {
        let known = holes.filter { $0.par != nil && $0.strokesReceived != nil }
        guard !known.isEmpty else { return nil }
        return known.reduce(0) { $0 + max(0, 2 + $1.par! + $1.strokesReceived! - $1.strokes) }
    }

    init?(_ o: [String: Any]) {
        guard let id = (o["id"] as? NSNumber)?.intValue, let course = o["course"] as? String else { return nil }
        self.id = id; self.course = course
        date = o["date"] as? String ?? ""
        round = o["round"] as? String ?? ""
        tee = o["tee"] as? String
        done = o["done"] as? Bool ?? false
        fromWatch = (o["source"] as? String) == "watch"
        differential = (o["diff"] as? NSNumber)?.doubleValue
        let hs = o["holes"] as? [String: Any] ?? [:]
        holes = hs.compactMap { k, v -> HoleResult? in
            guard let n = Int(k), let e = v as? [String: Any], (e["saved"] as? Bool) == true,
                  let s = (e["strokes"] as? NSNumber)?.intValue else { return nil }
            return HoleResult(n: n, strokes: s, putts: (e["putts"] as? NSNumber)?.intValue ?? 0,
                              par: (e["par"] as? NSNumber)?.intValue, strokesReceived: (e["st"] as? NSNumber)?.intValue)
        }.sorted { $0.n < $1.n }
    }

    static func all(from vault: DataVault) -> [GolfRound] {
        let list = vault.json("rounds") as? [[String: Any]] ?? []
        return list.compactMap(GolfRound.init).filter { !$0.holes.isEmpty }.sorted { $0.id > $1.id }
    }

    /// Plain-text scorecard for sharing.
    var shareText: String {
        var t = "\(course), \(date)\n\(strokes) (\(toParText))"
        if let p = stableford { t += " · \(p) Stableford" }
        t += "\n" + holes.map { "\($0.n): \($0.strokes)" }.joined(separator: "  ")
        return t + "\nGolf Assistant AI"
    }
}
