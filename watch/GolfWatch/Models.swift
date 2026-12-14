import Foundation
import CoreLocation

struct CourseFile: Codable { let courses: [Course] }

struct Course: Codable, Identifiable, Hashable {
    var id: String { name }
    let name: String
    let center: [Double]
    let holes: [Hole]
    let tees: [TeeSet]
    var location: CLLocation { CLLocation(latitude: center[0], longitude: center[1]) }
}

struct TeeSet: Codable, Hashable { let name: String; let cr: Double?; let slope: Double?; let par: Int? }

struct Hazard: Codable, Hashable { let t: String; let p: [Double] }

struct Hole: Codable, Identifiable, Hashable {
    var id: Int { n }
    let n: Int
    let par: Int
    let si: Int?
    let tee: [Double]
    let f: [Double]
    let c: [Double]
    let b: [Double]
    let hz: [Hazard]
    let l: [[Double]]?   // line of play, tee to green
    static func loc(_ p: [Double]) -> CLLocation { CLLocation(latitude: p[0], longitude: p[1]) }
}

enum CourseData {
    static let all: [Course] = {
        guard let url = Bundle.main.url(forResource: "courses", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(CourseFile.self, from: data) else { return [] }
        return file.courses
    }()
}

/// Club distances (metres, carry). Defaults scale with the handicap; shots the
/// player marks on the watch replace them once a club has three or more.
enum Clubs {
    static let names = ["Driver", "3 wood", "5 wood", "Hybrid", "5 iron", "6 iron", "7 iron", "8 iron", "9 iron", "PW", "GW", "SW", "LW"]
    static let base: [Double] = [210, 190, 175, 165, 155, 145, 135, 125, 115, 105, 90, 75, 60]
    static func defaults(handicap: Double) -> [Double] {
        let f = max(0.62, 1 - max(0, handicap) * 0.0085)
        return base.map { ($0 * f / 5).rounded() * 5 }
    }
    static func suggest(_ d: Double, table: [Double]) -> String {
        if d > table[0] + 10 { return "Driver" }
        if d < table[table.count - 1] - 15 { return "Chip / putt" }
        var best = 0
        for (i, c) in table.enumerated() where c >= d - 4 { best = i }
        return names[best]
    }
}
