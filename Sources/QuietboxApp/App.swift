import SwiftUI

@main
struct QuietboxApp: App {
    @StateObject private var store = Store()
    @StateObject private var tunnel = TunnelManager()
    @State private var tab = 0

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                HomeView().tabItem { Label("Ana Sayfa", systemImage: "house") }.tag(0)
                DNSView().tabItem { Label("DNS", systemImage: "server.rack") }.tag(1)
                StrategiesView().tabItem { Label("Stratejiler", systemImage: "list.bullet") }.tag(2)
                SettingsView().tabItem { Label("Ayarlar", systemImage: "gearshape") }.tag(3)
                SetupView().tabItem { Label("Kurulum", systemImage: "wand.and.stars") }.tag(4)
            }
            .environmentObject(store)
            .environmentObject(tunnel)
            .accentColor(Palette.primary)
            .preferredColorScheme(.dark)
            // a running proxy or tunnel read the file when it started
            .onChange(of: store.revision) { _ in Task { await tunnel.restart() } }
        }
    }
}
