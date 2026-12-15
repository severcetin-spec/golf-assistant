import SwiftUI

/// "Games" tab: every saved round, from the iPhone and the Apple Watch.
struct HistoryView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        NavigationStack {
            Group {
                if model.rounds.isEmpty {
                    ContentUnavailableView("No rounds yet", systemImage: "flag.checkered",
                                           description: Text("Save holes during a round on the Play tab or on your Apple Watch, and your games appear here."))
                } else {
                    List {
                        if let best = model.rounds.filter({ $0.holes.count >= 18 }).min(by: { $0.toPar < $1.toPar }) {
                            Section("Best 18 holes") { RoundRow(round: best) }
                        }
                        Section("All games") {
                            ForEach(model.rounds) { r in
                                NavigationLink(value: r) { RoundRow(round: r) }
                                    .swipeActions {
                                        Button(role: .destructive) { model.deleteRound(r.id) } label: { Label("Delete", systemImage: "trash") }
                                    }
                            }
                        }
                    }
                }
            }
            .navigationTitle("My games")
            .navigationDestination(for: GolfRound.self) { r in RoundDetail(round: r, model: model) }
            .onAppear { model.refresh() }
        }
    }
}

struct RoundRow: View {
    let round: GolfRound
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(round.course).font(.headline).lineLimit(1)
                HStack(spacing: 6) {
                    Text(round.date)
                    Text("\(round.holes.count) holes")
                    if round.fromWatch { Image(systemName: "applewatch") }
                    if !round.done { Text("in progress").foregroundStyle(.orange) }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(round.strokes)").font(.title3.bold())
                Text(round.toParText).font(.caption).foregroundStyle(round.toPar <= 0 ? .green : .secondary)
            }
        }
    }
}

struct RoundDetail: View {
    let round: GolfRound
    @ObservedObject var model: AppModel

    var body: some View {
        List {
            Section {
                ScorecardView(round: round).listRowInsets(EdgeInsets())
            }
            Section("Summary") {
                LabeledContent("Strokes", value: "\(round.strokes) (\(round.toParText))")
                LabeledContent("Putts", value: "\(round.putts)")
                if let p = round.stableford { LabeledContent("Stableford", value: "\(p)") }
                if let d = round.differential { LabeledContent("Handicap differential", value: String(format: "%.1f", d)) }
                if let t = round.tee { LabeledContent("Tees", value: t) }
            }
        }
        .navigationTitle(round.course)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button { model.share(round) } label: { Label("Share", systemImage: "square.and.arrow.up") }
        }
    }
}

/// The scorecard drawn as a card; also rendered to an image for sharing.
struct ScorecardView: View {
    let round: GolfRound

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(round.course).font(.headline).lineLimit(2)
                    Text(round.date).font(.caption).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("\(round.strokes)").font(.system(size: 34, weight: .bold, design: .rounded))
                    Text(round.toParText).font(.subheadline.bold()).foregroundStyle(Color(red: 0.55, green: 0.88, blue: 0.6))
                }
            }
            let rows = stride(from: 0, to: round.holes.count, by: 9).map { Array(round.holes[$0..<min($0 + 9, round.holes.count)]) }
            ForEach(rows.indices, id: \.self) { i in
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow {
                        ForEach(rows[i], id: \.n) { h in Text("\(h.n)").font(.caption2).foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity) }
                    }
                    GridRow {
                        ForEach(rows[i], id: \.n) { h in
                            Text("\(h.strokes)").font(.callout.monospacedDigit().bold())
                                .frame(maxWidth: .infinity, minHeight: 26)
                                .background(RoundedRectangle(cornerRadius: 6).fill(color(h)))
                        }
                    }
                }
            }
            HStack {
                if let p = round.stableford { Text("\(p) Stableford pts") }
                Text("\(round.putts) putts")
                Spacer()
                Text("Golf Assistant AI").foregroundStyle(.white.opacity(0.6))
            }
            .font(.caption)
        }
        .foregroundStyle(.white)
        .padding(14)
        .background(LinearGradient(colors: [Color(red: 0.09, green: 0.2, blue: 0.13), Color(red: 0.05, green: 0.11, blue: 0.08)], startPoint: .top, endPoint: .bottom))
    }

    private func color(_ h: GolfRound.HoleResult) -> Color {
        guard let par = h.par else { return .white.opacity(0.08) }
        switch h.strokes - par {
        case ..<0: return Color(red: 0.2, green: 0.55, blue: 0.3)      // birdie or better
        case 0: return .white.opacity(0.12)                              // par
        case 1: return Color(red: 0.45, green: 0.35, blue: 0.15)         // bogey
        default: return Color(red: 0.5, green: 0.2, blue: 0.18)          // double or worse
        }
    }
}

@MainActor
enum ScorecardImage {
    static func render(_ round: GolfRound) -> UIImage? {
        let r = ImageRenderer(content: ScorecardView(round: round).frame(width: 360))
        r.scale = 3
        return r.uiImage
    }
}
