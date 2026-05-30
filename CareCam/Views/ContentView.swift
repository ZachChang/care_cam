import SwiftUI

/// Root navigation. Four tabs in the order defined by the project spec:
/// Monitor, Zone Setup, Settings, History.
struct ContentView: View {
    @StateObject private var camera = CameraSessionController()
    @StateObject private var history = HistoryStore()

    var body: some View {
        TabView {
            MonitorView()
                .tabItem { Label("Monitor", systemImage: "video") }

            ZoneSetupView()
                .tabItem { Label("Zone", systemImage: "rectangle.dashed") }

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }

            HistoryView()
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
        }
        .environmentObject(camera)
        .environmentObject(history)
    }
}

#Preview {
    ContentView()
}
