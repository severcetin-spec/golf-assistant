import SwiftUI
import CoreLocation

struct ContentView: View {
    @StateObject private var gps = LocationManager()
    @StateObject private var store = RoundStore()
    @StateObject private var workout = WorkoutManager()

    var body: some View {
        NavigationStack {
            if store.course == nil {
                CoursePicker(store: store, gps: gps)
            } else {
                TabView {
                    DistanceView(store: store, gps: gps)
                    ScoreView(store: store, workout: workout)
                    ShotView(store: store, gps: gps)
                    CoursePicker(store: store, gps: gps)
                }
                .tabViewStyle(.verticalPage)
            }
        }
        .onAppear { gps.start() }
        .onChange(of: gps.location) { _, l in if let l { store.update(with: l) } }
        // a golf workout keeps GPS running with the wrist down and saves the round to Apple Health
        .onChange(of: store.course) { _, c in if c != nil { workout.start() } else { workout.finish() } }
    }
}

struct DistanceView: View {
    @ObservedObject var store: RoundStore
    @ObservedObject var gps: LocationManager
    @State private var crown = 0.0
    @State private var crownReady = false

    var body: some View {
        if let h = store.hole {
            let here = gps.location ?? Hole.loc(h.tee)
            let f = here.distance(from: Hole.loc(h.f)), c = here.distance(from: Hole.loc(h.c)), b = here.distance(from: Hole.loc(h.b))
            VStack(spacing: 2) {
                HStack {
                    Text("Hole \(h.n)").font(.headline)
                    Spacer()
                    Text("Par \(h.par)").foregroundStyle(.secondary)
                }
                Text("\(Int(c.rounded()))").font(.system(size: 64, weight: .bold, design: .rounded)).minimumScaleFactor(0.5)
                HStack {
                    Label("\(Int(f.rounded()))", systemImage: "arrow.down").font(.title3)
                    Spacer()
                    Label("\(Int(b.rounded()))", systemImage: "arrow.up").font(.title3)
                }
                Text(LocalizedStringKey(Clubs.suggest(c, table: store.clubTable))).font(.headline).foregroundStyle(.green)
                if gps.location == nil {
                    Text(gps.denied ? LocalizedStringKey("Location is off") : LocalizedStringKey("From the tee (no GPS yet)")).font(.footnote).foregroundStyle(.orange)
                } else if let hz = nextHazard(h, here) {
                    Text(hz).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)
            .focusable()
            .digitalCrownRotation($crown, from: 0, through: Double(max(0, (store.course?.holes.count ?? 1) - 1)), by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
            .onAppear { crown = Double(store.holeIndex) }
            .onChange(of: crown) { _, v in let i = Int(v.rounded()); if i != store.holeIndex && crownReady { store.holeIndex = i } }
            .onChange(of: store.holeIndex) { _, i in if Int(crown.rounded()) != i { crownReady = false; crown = Double(i); DispatchQueue.main.async { crownReady = true } } }
            .task { crown = Double(store.holeIndex); try? await Task.sleep(nanoseconds: 300_000_000); crownReady = true }
        } else {
            Text("No hole data")
        }
    }
    private func nextHazard(_ h: Hole, _ here: CLLocation) -> String? {
        let toGreen = here.distance(from: Hole.loc(h.c))
        let list = h.hz.map { ($0.t, here.distance(from: Hole.loc($0.p)), Hole.loc($0.p).distance(from: Hole.loc(h.c))) }
            .filter { $0.1 > 10 && $0.2 < toGreen }.sorted { $0.1 < $1.1 }
        guard let z = list.first else { return nil }
        return z.0 == "bunker" ? String(localized: "Bunker \(Int(z.1.rounded())) m") : String(localized: "Water \(Int(z.1.rounded())) m")
    }
}

struct ScoreView: View {
    @ObservedObject var store: RoundStore
    @ObservedObject var workout: WorkoutManager
    @State private var confirmFinish = false
    var body: some View {
        if let h = store.hole {
            let s = store.score(for: h)
            ScrollView { VStack(spacing: 6) {
                Text("Hole \(h.n) score").font(.headline)
                Stepper("Strokes \(s.strokes)", value: Binding(get: { s.strokes }, set: { v in var n = s; n.strokes = max(1, v); n.putts = min(n.putts, n.strokes); store.setScore(n, for: h) }), in: 1...15)
                Stepper("Putts \(s.putts)", value: Binding(get: { s.putts }, set: { v in var n = s; n.putts = max(0, min(v, s.strokes)); store.setScore(n, for: h) }), in: 0...8)
                if let p = store.stableford(h) { Text("\(p) Stableford pts").foregroundStyle(.green) }
                let total = store.round?.scores.values.reduce(0) { $0 + $1.strokes } ?? 0
                Text("Round: \(total) strokes").font(.footnote).foregroundStyle(.secondary)
                if workout.running {
                    Text("♥ \(Int(workout.heartRate)) · \(Int(workout.calories)) kcal").font(.caption2).foregroundStyle(.red)
                }
                Button("Finish round") { confirmFinish = true }.font(.footnote).tint(.orange)
                Text(verbatim: "v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"))")
                    .font(.system(size: 10)).foregroundStyle(.secondary).padding(.top, 4)
            } }
            .confirmationDialog("Finish this round and send it to your iPhone?", isPresented: $confirmFinish) {
                Button("Finish round") { store.finishRound() }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}

struct ShotView: View {
    @ObservedObject var store: RoundStore
    @ObservedObject var gps: LocationManager
    @State private var club = 0
    var body: some View {
        VStack(spacing: 6) {
            Text("Mark your ball").font(.headline)
            Picker("Club", selection: $club) { ForEach(Clubs.names.indices, id: \.self) { Text(LocalizedStringKey(Clubs.names[$0])).tag($0) } }.frame(height: 50)
            Button("Mark here") { if let l = gps.location { store.markShot(club: club, at: l) } }
                .buttonStyle(.borderedProminent).tint(.green).disabled(gps.location == nil)
            if let h = store.hole { Text("\(store.score(for: h).shots.count) shots marked on this hole").font(.footnote).foregroundStyle(.secondary) }
        }
    }
}

struct CoursePicker: View {
    @ObservedObject var store: RoundStore
    @ObservedObject var gps: LocationManager
    var body: some View {
        List {
            Section("Handicap") {
                Stepper(String(format: "%.0f", store.handicap), value: $store.handicap, in: 0...54)
            }
            Section("Courses") {
                ForEach(sorted) { c in
                    Button { store.choose(c) } label: {
                        VStack(alignment: .leading) {
                            Text(c.name).font(.footnote)
                            if let l = gps.location { Text(String(format: "%.1f km", c.location.distance(from: l) / 1000)).font(.caption2).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
        }
    }
    private var sorted: [Course] {
        guard let l = gps.location else { return CourseData.all }
        return CourseData.all.sorted { $0.location.distance(from: l) < $1.location.distance(from: l) }
    }
}
