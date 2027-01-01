import AppIntents
import QuietboxShared
import SwiftUI
import WidgetKit

@main
struct ControlBundle: WidgetBundle {
    var body: some Widget {
        if #available(iOS 18, *) { PowerControl() }
    }
}

/// Turns the tunnel or the local proxy on and off from Control Center, the lock screen or the Action button.
@available(iOS 18, *)
struct PowerControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Shared.controlKind, provider: Provider()) { on in
            ControlWidgetToggle("quietbox", isOn: on, action: ToggleIntent()) { on in
                // iOS only draws SF Symbols here; a custom one would need a compiled asset catalog, which xtool cannot make
                Label(on ? tr("Aktif", "On", "Включено") : tr("Kapalı", "Off", "Выключено"), systemImage: "power")
            }
        }
        .displayName("quietbox")
    }

    struct Provider: ControlValueProvider {
        let previewValue = false
        func currentValue() async throws -> Bool { Shared.isRunning }
    }
}

/// Only names the app's intent of the same name: iOS runs an AudioPlaybackIntent in the app, never here.
@available(iOS 18, *)
struct ToggleIntent: SetValueIntent, AudioPlaybackIntent {
    static let title: LocalizedStringResource = "quietbox"
    static let isDiscoverable = false

    @Parameter(title: "On") var value: Bool

    func perform() async throws -> some IntentResult { .result() }
}
