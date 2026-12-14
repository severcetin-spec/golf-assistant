import Foundation
import CoreLocation
import WatchKit

struct HoleScore: Codable { var strokes: Int; var putts: Int; var shots: [Shot] = [] }
struct Shot: Codable { var club: Int; var lat: Double; var lon: Double }
struct Round: Codable { var id = UUID(); var course: String; var date = Date(); var scores: [Int: HoleScore] = [:] }

@MainActor
final class RoundStore: ObservableObject {
    @Published var course: Course?
    @Published var holeIndex = 0 { didSet { if oldValue != holeIndex { WKInterfaceDevice.current().play(.click) } } }
    @Published var round: Round?
    @Published var handicap: Double = UserDefaults.standard.object(forKey: "handicap") as? Double ?? 18 {
        didSet { UserDefaults.standard.set(handicap, forKey: "handicap") }
    }
    @Published var history: [Round] = []
    private var autoPicked = false

    init() { load() }

    var hole: Hole? { guard let c = course, c.holes.indices.contains(holeIndex) else { return nil }; return c.holes[holeIndex] }

    func choose(_ c: Course) {
        course = c; holeIndex = 0
        round = history.last(where: { $0.course == c.name && Calendar.current.isDateInToday($0.date) }) ?? Round(course: c.name)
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
        var t = Clubs.defaults(handicap: handicap)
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
    private func load() {
        if let d = try? Data(contentsOf: url), let h = try? JSONDecoder().decode([Round].self, from: d) { history = h }
    }
}
