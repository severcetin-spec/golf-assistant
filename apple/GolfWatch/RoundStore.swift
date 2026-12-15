import Foundation
import CoreLocation
import WatchKit

struct HoleScore: Codable { var strokes: Int; var putts: Int; var shots: [Shot] = [] }
struct Shot: Codable { var club: Int; var lat: Double; var lon: Double }
struct Round: Codable { var id = UUID(); var course: String; var date = Date(); var scores: [Int: HoleScore] = [:]; var done: Bool? = nil }

@MainActor
final class RoundStore: ObservableObject {
    @Published var course: Course?
    @Published var holeIndex = 0 {
        didSet { if oldValue != holeIndex { WKInterfaceDevice.current().play(.click); sendToPhone() } }
    }
    @Published var round: Round?
    @Published var handicap: Double = UserDefaults.standard.object(forKey: "handicap") as? Double ?? 18 {
        didSet { UserDefaults.standard.set(handicap, forKey: "handicap") }
    }
    @Published var history: [Round] = []
    /// Club distances from the iPhone app (the player's own or learned from shots there).
    @Published var phoneClubs: [Double]? = UserDefaults.standard.array(forKey: "phoneClubs") as? [Double] {
        didSet { UserDefaults.standard.set(phoneClubs, forKey: "phoneClubs") }
    }
    private var autoPicked = false

    init() {
        load()
        WatchLink.shared.onContext = { [weak self] hi, clubs in
            guard let self else { return }
            if let hi { self.handicap = hi }
            if let clubs, clubs.count == Clubs.names.count { self.phoneClubs = clubs }
        }
        WatchLink.shared.activate()
    }

    var hole: Hole? { guard let c = course, c.holes.indices.contains(holeIndex) else { return nil }; return c.holes[holeIndex] }

    func choose(_ c: Course) {
        course = c; holeIndex = 0
        round = history.last(where: { $0.course == c.name && Calendar.current.isDateInToday($0.date) && $0.done != true }) ?? Round(course: c.name)
    }

    /// Ends the round: saves it, sends it to the iPhone and goes back to the course list.
    func finishRound() {
        guard round != nil else { return }
        round?.done = true
        save(); sendToPhone()
        round = nil; course = nil; holeIndex = 0
    }

    /// First GPS fix: open the course and the hole the player is on. Later: move to the next hole on its tee.
    func update(with loc: CLLocation) {
        if !autoPicked {
            autoPicked = true
            if let near = CourseData.all.min(by: { $0.location.distance(from: loc) < $1.location.distance(from: loc) }),
               near.location.distance(from: loc) < 2500 {
                if course?.name != near.name { choose(near) }
                // the course list may still be open: pick the hole after the course view is shown
                if let i = near.holes.indices.min(by: { distToHole(near.holes[$0], loc) < distToHole(near.holes[$1], loc) }),
                   distToHole(near.holes[i], loc) < 120 { holeIndex = i }
            }
        } else if let c = course, holeIndex + 1 < c.holes.count,
                  Hole.loc(c.holes[holeIndex + 1].tee).distance(from: loc) < 25 {
            holeIndex += 1
            WKInterfaceDevice.current().play(.notification)
        }
    }
    private func distToHole(_ h: Hole, _ l: CLLocation) -> Double {
        min(Hole.loc(h.tee).distance(from: l), Hole.loc(h.c).distance(from: l), midDistance(h, l))
    }
    /// Closest distance to the hole's line of play (follows doglegs), sampled every few metres.
    private func midDistance(_ h: Hole, _ l: CLLocation) -> Double {
        let pts = (h.l?.count ?? 0) > 1 ? h.l! : [h.tee, h.c]
        var best = Double.infinity
        for i in 0..<(pts.count - 1) {
            let a = pts[i], b = pts[i + 1]
            for k in 0...20 { let t = Double(k) / 20
                best = min(best, CLLocation(latitude: a[0] + (b[0] - a[0]) * t, longitude: a[1] + (b[1] - a[1]) * t).distance(from: l)) }
        }
        return best
    }

    // MARK: scoring
    func score(for h: Hole) -> HoleScore { round?.scores[h.n] ?? HoleScore(strokes: h.par, putts: 2) }
    func setScore(_ s: HoleScore, for h: Hole) { round?.scores[h.n] = s; save() }
    func markShot(club: Int, at loc: CLLocation) {
        guard let h = hole else { return }
        var s = score(for: h); s.shots.append(Shot(club: club, lat: loc.coordinate.latitude, lon: loc.coordinate.longitude))
        setScore(s, for: h); WKInterfaceDevice.current().play(.success)
    }
    var strokesReceived: (Hole) -> Int? {
        { h in
            guard let c = self.course, let t = c.tees.first, let slope = t.slope, let par = t.par, let si = h.si else { return nil }
            let ch = Int((self.handicap * slope / 113 + ((t.cr ?? Double(par)) - Double(par))).rounded())
            return ch / 18 + (si <= ch % 18 ? 1 : 0)
        }
    }
    func stableford(_ h: Hole) -> Int? {
        guard round?.scores[h.n] != nil, let st = strokesReceived(h) else { return nil }
        return max(0, 2 + h.par + st - score(for: h).strokes)
    }

    /// Club table: defaults for the handicap, replaced by the player's measured shots (3 or more per club).
    var clubTable: [Double] {
        var t = phoneClubs ?? Clubs.defaults(handicap: handicap)
        var by: [Int: [Double]] = [:]
        for r in history + (round.map { [$0] } ?? []) {
            for (_, s) in r.scores where s.shots.count > 1 {
                for i in 0..<(s.shots.count - 1) {
                    let a = CLLocation(latitude: s.shots[i].lat, longitude: s.shots[i].lon)
                    let b = CLLocation(latitude: s.shots[i + 1].lat, longitude: s.shots[i + 1].lon)
                    let d = a.distance(from: b); if d > 15 { by[s.shots[i].club, default: []].append(d) }
                }
            }
        }
        for (c, v) in by where v.count >= 3 { let s = v.sorted(); t[c] = s[s.count / 2] }
        return t
    }

    // MARK: persistence
    private var url: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("rounds.json") }
    func save() {
        guard let r = round else { return }
        history.removeAll { $0.id == r.id }; history.append(r)
        if let d = try? JSONEncoder().encode(history) { try? d.write(to: url) }
    }
    // MARK: iPhone sync
    /// Sends the current round to the iPhone app, in the iPhone app's own round format.
    func sendToPhone() {
        guard let r = round ?? history.last, !r.scores.isEmpty else { return }
        WatchLink.shared.send(card: webCard(r))
    }
    func webCard(_ r: Round) -> [String: Any] {
        let c = CourseData.all.first { $0.name == r.course }
        let tee = c?.tees.first
        var holes: [String: Any] = [:]
        for (n, s) in r.scores {
            let h = c?.holes.first { $0.n == n }
            var e: [String: Any] = ["strokes": s.strokes, "putts": s.putts, "pen": 0, "sand": 0, "saved": true,
                                    "shots": s.shots.map { ["c": $0.club, "ll": [$0.lat, $0.lon]] as [String: Any] }]
            if let h {
                e["par"] = h.par
                if let si = h.si { e["si"] = si }
                if let st = strokesReceived(h) { e["st"] = st }
            }
            holes[String(n)] = e
        }
        let f = DateFormatter(); f.dateStyle = .short; f.timeStyle = .none
        var card: [String: Any] = ["id": Int(r.date.timeIntervalSince1970 * 1000), "watchId": r.id.uuidString, "source": "watch",
                                   "course": r.course, "round": "18 holes", "hi": handicap, "date": f.string(from: r.date),
                                   "holes": holes, "done": r.done == true]
        if let tee { card["tee"] = tee.name; if let cr = tee.cr { card["cr"] = cr }; if let sl = tee.slope { card["slope"] = sl } }
        return card
    }

    private func load() {
        if let d = try? Data(contentsOf: url), let h = try? JSONDecoder().decode([Round].self, from: d) { history = h }
    }
}
