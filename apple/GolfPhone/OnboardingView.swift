import SwiftUI
import CoreLocation

/// Three short welcome screens on first launch: what the app does, the player's
/// level, then location permission. Everything fits one iPhone screen, no scrolling.
struct OnboardingView: View {
    @ObservedObject var model: AppModel
    var done: () -> Void
    @State private var page = 0
    @State private var hasHandicap = true
    @State private var hi: Double = 18
    @State private var driver: Double = 190
    @StateObject private var location = LocationAsk()

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                welcome.tag(0)
                level.tag(1)
                ready.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if page < 2 { withAnimation { page += 1 } } else { finish() }
            } label: {
                Text(page < 2 ? LocalizedStringKey("Continue") : LocalizedStringKey("Start playing")).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.35, green: 0.82, blue: 0.48))
            .foregroundStyle(.black)
            .padding(.horizontal, 24).padding(.bottom, 16)
        }
        .background(Color(red: 0.06, green: 0.10, blue: 0.08).ignoresSafeArea())
        .foregroundStyle(.white)
        .onAppear { hi = model.handicap }
    }

    private var welcome: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "flag.and.flag.filled.crossed").font(.system(size: 56)).foregroundStyle(Color(red: 0.35, green: 0.82, blue: 0.48))
            Text("Golf Assistant AI").font(.largeTitle.bold())
            VStack(alignment: .leading, spacing: 12) {
                feature("location.fill", "Distance to the front, middle and back of every green")
                feature("figure.golf", "The right club for your own distances")
                feature("sparkles", "A coach after every hole and round")
                feature("applewatch", "Distances and score on your Apple Watch")
            }
            .padding(.horizontal, 28)
            Spacer()
        }
    }

    private var level: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("Your game").font(.title.bold())
            Toggle("I have a handicap index", isOn: $hasHandicap).padding(.horizontal, 28)
            if hasHandicap {
                VStack(spacing: 4) {
                    Text(String(format: "%.1f", hi)).font(.system(size: 44, weight: .bold, design: .rounded))
                    Slider(value: $hi, in: 0...54, step: 0.5)
                    Text("Handicap index").font(.footnote).foregroundStyle(.white.opacity(0.7))
                }
                .padding(.horizontal, 28)
            } else {
                Text("No problem: the app starts you at 36 and estimates your handicap from your rounds.")
                    .font(.callout).multilineTextAlignment(.center).padding(.horizontal, 28).foregroundStyle(.white.opacity(0.8))
            }
            VStack(spacing: 4) {
                Text("\(Int(driver)) m").font(.system(size: 32, weight: .bold, design: .rounded))
                Slider(value: $driver, in: 120...280, step: 5)
                Text("How far your driver usually carries").font(.footnote).foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 28)
            Spacer()
        }
    }

    private var ready: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "location.circle.fill").font(.system(size: 56)).foregroundStyle(Color(red: 0.35, green: 0.82, blue: 0.48))
            Text("Find your course").font(.title.bold())
            Text("Allow location and the app opens the nearest course and the hole you are on. Your position stays on this iPhone.")
                .multilineTextAlignment(.center).padding(.horizontal, 28).foregroundStyle(.white.opacity(0.85))
            if location.status == .notDetermined {
                Button("Allow location") { location.ask() }.buttonStyle(.bordered).tint(.white)
            } else if location.status == .denied || location.status == .restricted {
                Text("Location is off. You can turn it on later in Settings, or tap the map to measure.")
                    .font(.footnote).multilineTextAlignment(.center).padding(.horizontal, 28).foregroundStyle(.orange)
            } else {
                Label("Location is on", systemImage: "checkmark.circle.fill").foregroundStyle(Color(red: 0.35, green: 0.82, blue: 0.48))
            }
            Spacer()
        }
    }

    private func feature(_ icon: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).frame(width: 26).foregroundStyle(Color(red: 0.35, green: 0.82, blue: 0.48))
            Text(text)
        }
    }

    private func finish() {
        model.setup(handicap: hasHandicap ? hi : 36, driver: driver)
        done()
    }
}

final class LocationAsk: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var status: CLAuthorizationStatus = .notDetermined
    private let lm = CLLocationManager()
    override init() { super.init(); status = lm.authorizationStatus; lm.delegate = self }
    func ask() { lm.requestWhenInUseAuthorization() }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) { DispatchQueue.main.async { self.status = m.authorizationStatus } }
}
