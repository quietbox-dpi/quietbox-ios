import QuietboxShared
import SwiftUI

/// Asks the website once a day whether there is a newer version of the app.
struct Latest: Decodable {
    let version: String
    /// Per language.
    let changes: [String: [String]]

    private static let address = URL(string: "https://quietbox-dpi.github.io/latest.json")!
    static let downloadPage = URL(string: "https://quietbox-dpi.github.io/#download")!

    static var installed: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    var isNew: Bool { Version.isNewer(version, than: Self.installed) }

    /// The newer version to tell the user about, if any.
    static func check() async -> Latest? {
        let defaults = UserDefaults.standard
        // also when the clock was set back, or it could take years
        guard abs(Date().timeIntervalSince1970 - defaults.double(forKey: "updatesCheckedAt")) >= 24 * 60 * 60 else { return nil }
        guard let latest = await fetch(), latest.isNew, latest.version != defaults.string(forKey: "hiddenUpdate") else { return nil }
        return latest
    }

    /// Nil if the website cannot be reached. That does not count as a check, so the next opening of the app tries again.
    static func fetch() async -> Latest? {
        guard let (data, response) = try? await URLSession.shared.data(from: address),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let latest = try? JSONDecoder().decode([String: Latest].self, from: data)["ios"]
        else { return nil }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "updatesCheckedAt")
        return latest
    }

    /// Never tells about this version again.
    func hide() { UserDefaults.standard.set(version, forKey: "hiddenUpdate") }
}

/// Tells about a newer version, over everything else.
struct UpdateDialog: View {
    @Environment(\.palette) private var palette
    @Environment(\.openURL) private var openURL
    let latest: Latest
    let close: () -> Void
    @State private var height: CGFloat = 0

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                Text(tr("Yeni sürüm: \(latest.version)", "New version: \(latest.version)", "Новая версия: \(latest.version)"))
                    .font(.titleLargeEmphasized)
                    .accessibilityAddTraits(.isHeader)
                // as high as its text, and it scrolls when that does not fit
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array((latest.changes[tr("tr", "en", "ru")] ?? []).enumerated()), id: \.offset) { change in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("•").accessibilityHidden(true)
                                Text(change.element).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .font(.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)
                    .background { GeometryReader { g in Color.clear.onAppear { height = g.size.height }.onChange(of: g.size.height) { height = $0 } } }
                }
                .frame(maxHeight: height)
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    MaterialButton(title: tr("Sonra", "Later", "Позже"), kind: .text) {
                        latest.hide()
                        close()
                    }
                    MaterialButton(title: tr("İndir", "Download", "Скачать"), kind: .filled) {
                        openURL(Latest.downloadPage)
                        close()
                    }
                }
            }
            .padding(24)
            .background(palette.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 28, style: .circular))
            .frame(maxWidth: 480)
            .padding(Metrics.margin)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}
