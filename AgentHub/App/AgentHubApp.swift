import SwiftUI

@main
struct AgentHubApp: App {
    @StateObject private var store = HubStore()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(MuseTheme.accent)
        }
    }
}
