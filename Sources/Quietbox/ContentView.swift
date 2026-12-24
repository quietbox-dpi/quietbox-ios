import SwiftUI
import CQuietbox

struct ContentView: View {
    @State private var port: UInt16 = 0
    @State private var failed = false

    @Environment(\.horizontalSizeClass) private var sizeClass

    private var on: Bool { port != 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("quietbox").font(.largeTitle).foregroundColor(Palette.onSurface)

            // regular width: iPhone Duo's inner display and iPad; one column each side of the fold
            if sizeClass == .regular {
                HStack(alignment: .bottom, spacing: 48) {
                    VStack { status; Spacer() }
                    button
                }
            } else {
                status
                Spacer()
                button
            }
        }
        .padding(16)
        .background(Palette.surface.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(on ? "Proxy running" : failed ? "Proxy could not start" : "Proxy off")
                .font(.title2.weight(.medium))
            Text(on ? "127.0.0.1:\(String(port))" : "Tap the button to start")
                .font(.body)
        }
        .foregroundColor(on ? Palette.onPrimaryContainer : Palette.onSurfaceVariant)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .background(on ? Palette.primaryContainer : Palette.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private var button: some View {
        Button(action: toggle) {
            Text(on ? "Stop" : "Start")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 56)
                .foregroundColor(Palette.onPrimary)
                .background(Palette.primary)
                .clipShape(Capsule())
        }
    }

    private func toggle() {
        if on {
            qb_stop()
            port = 0
        } else {
            port = qb_start()
            failed = port == 0
        }
    }
}
