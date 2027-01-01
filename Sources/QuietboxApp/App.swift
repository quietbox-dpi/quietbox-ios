import QuietboxShared
import SwiftUI

/// The screens that cover the tabs.
enum Page { case setup, connect }

@main
struct QuietboxApp: App {
    @StateObject private var store = Store()
    @StateObject private var tunnel = TunnelManager.shared

    init() { Shared.setLanguage() }

    var body: some Scene {
        WindowGroup {
            ThemedView()
                .environmentObject(store)
                .environmentObject(tunnel)
                // a running proxy or tunnel read the file when it started
                .onChange(of: store.revision) { _ in Task { await tunnel.restart() } }
        }
    }
}

private struct ThemedView: View {
    @Environment(\.colorScheme) private var system
    @EnvironmentObject var store: Store

    var body: some View {
        let theme = store.config?.theme ?? "dark"
        let palette = Palette(accent: store.config?.accent, light: theme == "light" || (theme == "system" && system == .light))
        RootView()
            .environment(\.palette, palette)
            .font(.bodyLarge)
            .foregroundColor(palette.onSurface)
            .tint(palette.primary)
            .preferredColorScheme(theme == "system" ? nil : theme == "light" ? .light : .dark)
    }
}

private struct RootView: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var store: Store
    @EnvironmentObject var tunnel: TunnelManager
    @State private var tab = 0
    @State private var opened: Page?
    @AppStorage("hasCompletedOnboarding") private var onboarded = false

    private var page: Page? { onboarded ? opened : .setup }

    var body: some View {
        ZStack {
            tabs.shown(page == nil)
            Group {
                switch page {
                case .setup: SetupView(welcome: !onboarded, leave: { opened = nil; onboarded = true }, start: start)
                case .connect: ConnectView(back: { opened = nil })
                case nil: EmptyView()
                }
            }
            // Material's shared axis: the page comes from the side it is opened from
            .transition(.opacity.combined(with: .offset(x: 48)))
        }
        .animation(Motion.spatial, value: page)
        .overlay(alignment: .bottom) {
            ZStack {
                if let notice = store.notice {
                    Snackbar(notice: notice) { store.notice = nil }
                        .padding(.bottom, page == nil ? 64 : 0)
                        .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .bottom)))
                }
            }
            .animation(Motion.spatial, value: store.notice?.text)
        }
        .background(RippleTouches())
        .background(palette.surface.ignoresSafeArea())
        .transaction {
            if reduceMotion {
                $0.animation = nil
                $0.disablesAnimations = true
            }
        }
    }

    private var tabs: some View {
        VStack(spacing: 0) {
            // all four stay mounted, so drafts and scroll positions survive a switch
            ZStack {
                HomeView(openTab: { tab = $0 }, open: open).shown(tab == 0)
                DNSView().shown(tab == 1)
                StrategiesView().shown(tab == 2)
                SettingsView(open: open).shown(tab == 3)
            }
            NavigationBar(items: [(tr("Ana Sayfa", "Home", "Главная"), .home), ("DNS", .dns), (tr("Stratejiler", "Strategies", "Стратегии"), .tune), (tr("Ayarlar", "Settings", "Настройки"), .settings)], selection: $tab)
        }
    }

    private func open(_ page: Page) {
        store.notice = nil
        if page == .setup { store.resetSetup() }
        opened = page
    }

    /// After the setup. The local proxy does nothing until an app uses it, so the first time says how.
    private func start() {
        let first = !onboarded
        opened = nil
        onboarded = true
        tab = 0
        Task {
            if !tunnel.running { await tunnel.start() }
            if first && tunnel.running && tunnel.mode == .proxy { opened = .connect }
        }
    }
}

private extension View {
    /// Material's fade through: the old one is gone before the new one comes.
    func shown(_ visible: Bool) -> some View {
        scaleEffect(visible ? 1 : 0.96)
            .opacity(visible ? 1 : 0)
            .animation(visible ? .easeOut(duration: 0.21).delay(0.09) : .easeIn(duration: 0.09), value: visible)
            .disabled(!visible)
            .accessibilityHidden(!visible)
    }
}
