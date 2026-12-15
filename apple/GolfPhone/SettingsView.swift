import SwiftUI
import WatchConnectivity

/// "Settings" tab.
struct SettingsView: View {
    @ObservedObject var model: AppModel
    @AppStorage("onboarded") private var onboarded = true
    @State private var hi: Double = 18

    private let privacyURL = URL(string: "https://severcetin-spec.github.io/golf-assistant/privacy.html")!

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $hi, in: 0...54, step: 0.1) {
                        LabeledContent("Handicap index", value: String(format: "%.1f", hi))
                    }
                    .onChange(of: hi) { _, v in model.setHandicap((v * 10).rounded() / 10) }
                } header: { Text("Player") } footer: {
                    Text("Used for handicap strokes, Stableford points and default club distances. Your own club distances are on the Play tab, and they update from the shots you mark.")
                }

                Section("Apple Watch") {
                    LabeledContent("Watch app", value: watchStatus)
                    Text("Rounds played on the watch come to My games here. Your handicap and club distances go to the watch.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                Section {
                    Button { model.shareArchive() } label: { Label("Export all my rounds", systemImage: "square.and.arrow.up") }
                } header: { Text("Your data") } footer: {
                    Text("Rounds, scorecards and club distances stay on this iPhone, in its iCloud backup and in your iCloud account, so a new iPhone gets them back. Nothing is sent to us.")
                }

                Section("Language") {
                    Button {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    } label: { LabeledContent("App language", value: AppModel.language == "fr" ? "Français" : "English") }
                }

                Section("About") {
                    Link("Privacy policy", destination: privacyURL)
                    Button("Show the welcome screens again") { onboarded = false }
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                    Text("Map data © OpenStreetMap contributors (ODbL). Aerial photos © IGN. Weather from Open-Meteo.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .onAppear { hi = model.handicap }
        }
    }

    private var watchStatus: String {
        guard WCSession.isSupported() else { return String(localized: "Not available") }
        let s = WCSession.default
        if !s.isPaired { return String(localized: "No watch paired") }
        return s.isWatchAppInstalled ? String(localized: "Installed") : String(localized: "Not installed")
    }
}
