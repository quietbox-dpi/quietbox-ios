import AppIntents
import QuietboxShared

/// What the Control Center item runs. iOS starts the app in the background for it, and as an
/// AudioPlaybackIntent it may begin the silence that keeps the local proxy running.
/// QuietboxControl declares it too. After changing either, change Support/AppIntents to match:
/// only Xcode can generate that, and without it iOS ignores the item.
/// Public, because the compiler leaves out an internal type that no code here uses.
@available(iOS 18, *)
public struct ToggleIntent: SetValueIntent, AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "quietbox"
    public static let isDiscoverable = false

    @Parameter(title: "On") public var value: Bool

    public init() {}

    public func perform() async throws -> some IntentResult {
        try await TunnelManager.shared.set(value)
        return .result()
    }
}
