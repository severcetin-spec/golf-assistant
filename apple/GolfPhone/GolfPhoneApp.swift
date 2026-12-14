import SwiftUI

@main
struct GolfPhoneApp: App {
    var body: some Scene { WindowGroup { WebAppView().ignoresSafeArea(.container, edges: .bottom) } }
}
