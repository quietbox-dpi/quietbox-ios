import SwiftUI

@main
struct QuietboxApp: App {
    @StateObject private var store = Store()
    @StateObject private var tunnel = TunnelManager()
    @State private var tab = 0
    @AppStorage("hasCompletedOnboarding") private var onboarded = false

    var body: some Scene {
        WindowGroup {
            let palette = Palette(accent: store.config?.accent)
            Group {
                if store.firstRun && !onboarded {
                    SetupView {
                        store.error = nil
                        onboarded = true
                    }
                } else {
                    main
                }
            }
            .environmentObject(store)
            .environmentObject(tunnel)
            .environment(\.palette, palette)
            .tint(palette.primary)
            .preferredColorScheme(.dark)
            // a running proxy or tunnel read the file when it started
            .onChange(of: store.revision) { _ in Task { await tunnel.restart() } }
        }
    }

    private var main: some View {
        VStack(spacing: 0) {
            // all five stay mounted, so drafts and scroll positions survive a switch
            ZStack {
                HomeView(openSetup: { tab = 4 }).shown(tab == 0)
                DNSView().shown(tab == 1)
                StrategiesView().shown(tab == 2)
                SettingsView().shown(tab == 3)
                SetupView().shown(tab == 4)
            }
            NavigationBar(tab: $tab)
        }
    }
}

private extension View {
    func shown(_ visible: Bool) -> some View {
        opacity(visible ? 1 : 0).disabled(!visible).accessibilityHidden(!visible)
    }
}

/// Material 3 navigation bar: the indicator is behind the icon only.
private struct NavigationBar: View {
    @Environment(\.palette) private var palette
    @Binding var tab: Int

    private static let items = [
        ("Ana Sayfa", "house"),
        ("DNS", "server.rack"),
        ("Stratejiler", "list.bullet"),
        ("Ayarlar", "gearshape"),
        ("Kurulum", "wand.and.stars"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Self.items.indices, id: \.self) { i in
                let selected = tab == i
                Button {
                    // a hidden field would keep the keyboard up
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    tab = i
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: Self.items[i].1)
                            .foregroundColor(selected ? palette.onSecondaryContainer : palette.onSurfaceVariant)
                            .frame(width: 64, height: 32)
                            .background(selected ? palette.secondaryContainer : .clear)
                            .clipShape(Capsule())
                            .accessibilityHidden(true)
                        Text(Self.items[i].0)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundColor(selected ? palette.onSurface : palette.onSurfaceVariant)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        // five labels do not fit at larger sizes; the system tab bar does not scale them either
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .background(palette.surfaceContainer.ignoresSafeArea())
    }
}
