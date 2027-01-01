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
    @AppStorage("animations") private var animations = true
    @AppStorage("checkUpdates") private var checkUpdates = true
    @Environment(\.scenePhase) private var phase
    @State private var update: Latest?

    @State private var splash = true
    /// The splash screen still hides the first screen.
    @State private var covered = true

    private var page: Page? { onboarded ? opened : .setup }
    private var animated: Bool { animations && !reduceMotion }

    var body: some View {
        ZStack {
            tabs.shown(page == nil, scale: 1.08)
            Group {
                switch page {
                case .setup: SetupView(welcome: !onboarded, leave: { opened = nil; onboarded = true }, start: start)
                case .connect: ConnectView(back: { opened = nil })
                case nil: EmptyView()
                }
            }
            // the page comes forward out of the one it is opened from
            .transition(.opacity.combined(with: .scale(scale: 0.86)))
        }
        .animation(Motion.overshoot(0.36), value: page)
        // the first screen rises once the splash screen leaves
        .environment(\.visible, !(covered && animated))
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
        .overlay {
            ZStack {
                if let update, page != .setup {
                    UpdateDialog(latest: update) { self.update = nil }.transition(.opacity)
                }
            }
            .animation(Motion.effects, value: update == nil)
        }
        // when the app is opened, and when the check is switched on
        .task(id: checkUpdates && phase == .active) {
            if checkUpdates, phase == .active, let latest = await Latest.check() { update = latest }
        }
        .overlay {
            if splash && animated { Splash(leave: { covered = false }, done: { splash = false }) }
        }
        .onChange(of: tunnel.message) { if $0 != nil { UINotificationFeedbackGenerator().notificationOccurred(.error) } }
        .background(RippleTouches())
        .background(palette.surface.ignoresSafeArea())
        .environment(\.animated, animated)
        .transaction {
            if !animated {
                $0.animation = nil
                $0.disablesAnimations = true
            }
        }
    }

    private var tabs: some View {
        VStack(spacing: 0) {
            // all four stay mounted, so drafts and scroll positions survive a switch
            ZStack {
                HomeView(openTab: { tab = $0 }, open: open).shown(tab == 0, offset: side(0))
                DNSView().shown(tab == 1, offset: side(1))
                StrategiesView().shown(tab == 2, offset: side(2))
                SettingsView(open: open, checkNow: checkNow).shown(tab == 3, offset: side(3))
            }
            NavigationBar(items: [(tr("Ana Sayfa", "Home", "Главная"), .home), ("DNS", .dns), (tr("Stratejiler", "Strategies", "Стратегии"), .tune), (tr("Ayarlar", "Settings", "Настройки"), .settings)], selection: $tab)
        }
    }

    /// Tabs wait on, and come from, their side of the bar.
    private func side(_ i: Int) -> CGFloat { i < tab ? -120 : 120 }

    /// The user asked for it, so there is always an answer, also about a hidden version.
    private func checkNow() {
        store.notice = Notice(text: tr("Yeni sürüm aranıyor…", "Looking for a new version…", "Поиск новой версии…"))
        Task {
            let latest = await Latest.fetch()
            if let latest, latest.isNew {
                store.notice = nil
                update = latest
            } else if latest != nil {
                store.notice = Notice(text: tr("En yeni sürümü kullanıyorsunuz.", "You have the newest version.", "У вас новейшая версия."))
            } else {
                store.notice = Notice(text: tr("Web sitesine ulaşılamadı. Bağlantınızı kontrol edip yeniden deneyin.", "Could not reach the website. Check your connection and try again.", "Не удалось связаться с сайтом. Проверьте подключение и попробуйте ещё раз."))
            }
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

private struct Shown: ViewModifier {
    @Environment(\.visible) private var outer
    let visible: Bool
    let offset: CGFloat
    let scale: CGFloat

    func body(content: Content) -> some View {
        content
            .environment(\.visible, outer && visible)
            .offset(x: visible ? 0 : offset)
            .animation(Motion.spatial, value: visible)
            .scaleEffect(visible ? 1 : scale)
            .animation(visible ? Motion.overshoot(0.36) : .easeOut(duration: 0.24), value: visible)
            .opacity(visible ? 1 : 0)
            .animation(visible ? .easeOut(duration: 0.2).delay(0.04) : .easeIn(duration: 0.14), value: visible)
            .disabled(!visible)
            .accessibilityHidden(!visible)
    }
}

private extension View {
    /// Stays mounted while it is hidden.
    func shown(_ visible: Bool, offset: CGFloat = 0, scale: CGFloat = 1) -> some View {
        modifier(Shown(visible: visible, offset: offset, scale: scale))
    }
}
