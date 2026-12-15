import SwiftUI

@main
struct GolfPhoneApp: App {
    @StateObject private var model = AppModel()
    @AppStorage("onboarded") private var onboarded = false

    var body: some Scene {
        WindowGroup {
            TabView {
                WebAppView(model: model)
                    .ignoresSafeArea(.container, edges: .top)
                    .tabItem { Label("Play", systemImage: "flag.fill") }
                HistoryView(model: model)
                    .tabItem { Label("My games", systemImage: "list.bullet.rectangle") }
                SettingsView(model: model)
                    .tabItem { Label("Settings", systemImage: "gearshape") }
            }
            .tint(Color(red: 0.35, green: 0.82, blue: 0.48))
            .preferredColorScheme(.dark)
            .fullScreenCover(isPresented: Binding(get: { !onboarded }, set: { onboarded = !$0 })) {
                OnboardingView(model: model) { onboarded = true }
            }
        }
    }
}
