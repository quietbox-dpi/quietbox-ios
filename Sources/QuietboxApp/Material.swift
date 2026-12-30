import QuietboxShared
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// Material 3 components: https://m3.material.io/components

/// Material Symbols Rounded. The fonts hold only these: run scripts/build-fonts.py after adding one.
enum Symbol: String {
    case add = "\u{e145}"
    case arrowBack = "\u{e5c4}"
    case bedtime = "\u{f159}"
    case check = "\u{e668}"
    case chevronRight = "\u{e5cc}"
    case close = "\u{e5cd}"
    case copy = "\u{e14d}"
    case delete = "\u{e92e}"
    case dns = "\u{e875}"
    case expandMore = "\u{e5cf}"
    case home = "\u{e9b2}"
    case info = "\u{e88e}"
    case lan = "\u{eb2f}"
    case link = "\u{e250}"
    case log = "\u{ef6e}"
    case palette = "\u{e40a}"
    case power = "\u{f8c7}"
    case settings = "\u{e8b8}"
    case setup = "\u{e663}"
    case tune = "\u{e429}"
}

struct Icon: View {
    let symbol: Symbol
    var filled = false
    var size: CGFloat = 24

    var body: some View {
        Text(symbol.rawValue)
            .font(.custom(filled ? "QuietboxSymbols-Filled" : "QuietboxSymbols-Regular", fixedSize: size))
            .fixedSize()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

// MARK: - Ripple

/// Notes where each touch goes down, because SwiftUI does not tell a ButtonStyle. It never recognises anything itself.
private final class TouchRecorder: UIGestureRecognizer {
    static var location = CGPoint.zero

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first { Self.location = touch.location(in: nil) }
        state = .failed
    }
}

/// In the background of the root view; the ripples need it.
struct RippleTouches: UIViewRepresentable {
    final class Anchor: UIView {
        private let recorder = TouchRecorder()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            recorder.cancelsTouchesInView = false
            recorder.delaysTouchesEnded = false
            window?.addGestureRecognizer(recorder)
        }
    }

    func makeUIView(context: Context) -> Anchor { Anchor() }
    func updateUIView(_ view: Anchor, context: Context) {}
}

/// The pressed state layer: it grows from the finger and fades after the release. Clip it to the container.
private struct Ripple: View {
    let pressed: Bool
    let ink: Color
    @State private var origin = CGPoint.zero
    @State private var count = 0
    @State private var visible = false

    var body: some View {
        GeometryReader { geometry in
            let frame = geometry.frame(in: .global)
            ZStack {
                if count > 0 {
                    // a new identity each time, so that it grows again
                    Splash(ink: ink, size: 2 * hypot(frame.width, frame.height)).position(origin).id(count)
                }
            }
            .opacity(visible ? 0.12 : 0)
            .onChange(of: pressed) { down in
                if down {
                    let touch = TouchRecorder.location
                    // not a touch when it comes from a keyboard or VoiceOver
                    origin = frame.contains(touch)
                        ? CGPoint(x: touch.x - frame.minX, y: touch.y - frame.minY)
                        : CGPoint(x: frame.width / 2, y: frame.height / 2)
                    count += 1
                    visible = true
                } else {
                    withAnimation(.linear(duration: 0.25).delay(0.15)) { visible = false }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Splash: View {
        let ink: Color
        let size: CGFloat
        @State private var grown = false

        var body: some View {
            Circle()
                .fill(ink)
                .frame(width: size, height: size)
                .scaleEffect(grown ? 1 : 0.1)
                .onAppear { withAnimation(.timingCurve(0.2, 0, 0, 1, duration: 0.45)) { grown = true } }
        }
    }
}

/// Anything that can be pressed and has no look of its own.
struct PressStyle<S: Shape>: ButtonStyle {
    let ink: Color
    let shape: S

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(Ripple(pressed: configuration.isPressed, ink: ink).clipShape(shape))
            .contentShape(shape)
    }
}

// MARK: - Buttons

struct MaterialButton: View {
    enum Kind { case filled, tonal, text, error }

    let title: String
    var icon: Symbol?
    var kind = Kind.tonal
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Icon(symbol: icon, size: 18) }
                Text(title)
            }
        }
        .buttonStyle(Style(kind: kind))
    }

    /// Its corners tighten while it is pressed.
    private struct Style: ButtonStyle {
        @Environment(\.isEnabled) private var enabled
        @Environment(\.palette) private var palette
        let kind: Kind

        private var colors: (fill: Color, ink: Color) {
            switch kind {
            case .filled: return (palette.primary, palette.onPrimary)
            case .tonal: return (palette.secondaryContainer, palette.onSecondaryContainer)
            case .text: return (.clear, palette.primary)
            case .error: return (.clear, palette.error)
            }
        }

        func makeBody(configuration: Configuration) -> some View {
            let plain = kind == .text || kind == .error
            let shape = RoundedRectangle(cornerRadius: configuration.isPressed ? 8 : 20, style: .circular)
            configuration.label
                .font(.labelLarge)
                .padding(.horizontal, plain ? 12 : 24)
                .padding(.vertical, 8)
                .frame(minHeight: 40)
                .foregroundColor(enabled ? colors.ink : palette.onSurface.opacity(0.38))
                .background(enabled || plain ? colors.fill : palette.onSurface.opacity(0.12), in: shape)
                .overlay(Ripple(pressed: configuration.isPressed, ink: colors.ink).clipShape(shape))
                .animation(Motion.fastSpatial, value: configuration.isPressed)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
        }
    }
}

struct IconButton: View {
    @Environment(\.palette) private var palette
    let symbol: Symbol
    let label: String
    var ink: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Icon(symbol: symbol).foregroundColor(ink ?? palette.onSurfaceVariant).frame(width: 48, height: 48)
        }
        .buttonStyle(PressStyle(ink: ink ?? palette.onSurfaceVariant, shape: Circle()))
        .accessibilityLabel(label)
    }
}

/// Puts `text` on the clipboard and says so until the text changes.
struct CopyButton: View {
    let title: String
    let text: String
    var kind = MaterialButton.Kind.tonal
    @State private var copied = false

    var body: some View {
        MaterialButton(title: copied ? tr("Kopyalandı", "Copied", "Скопировано") : title, icon: copied ? .check : .copy, kind: kind) {
            UIPasteboard.general.string = text
            copied = true
        }
        .onChange(of: text) { _ in copied = false }
    }
}

/// One track, as on the desktop; the selection slides along it.
struct Segments: View {
    struct Option: Identifiable {
        let id: String
        let title: String
        var failed = false
    }

    @Environment(\.palette) private var palette
    let options: [Option]
    let selected: String
    let select: (String) -> Void

    var body: some View {
        let index = options.firstIndex { $0.id == selected }
        let pill = Capsule(style: .circular)
        HStack(spacing: 0) {
            ForEach(options) { option in
                let on = option.id == selected
                let ink = on ? palette.onPrimary : option.failed ? palette.error : palette.onSurface
                Button { select(option.id) } label: {
                    Text(option.title)
                        .font(.labelLarge)
                        .foregroundColor(ink)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(PressStyle(ink: ink, shape: pill))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .background {
            GeometryReader { geometry in
                let width = geometry.size.width / CGFloat(max(options.count, 1))
                pill.fill(palette.primary)
                    .frame(width: width)
                    .offset(x: width * CGFloat(index ?? 0))
                    .opacity(index == nil ? 0 : 1)
            }
        }
        .background(palette.surfaceContainer, in: pill)
        .animation(Motion.spatial, value: selected)
    }
}

// MARK: - Selection controls

struct Switch: View {
    @Environment(\.palette) private var palette
    let label: String
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) { EmptyView() }
            .buttonStyle(Style(isOn: isOn))
            .accessibilityRepresentation {
                Toggle(label, isOn: Binding(get: { isOn }, set: { _ in toggle() }))
            }
    }

    /// The handle grows when it is on, and more while it is pressed.
    private struct Style: ButtonStyle {
        @Environment(\.isEnabled) private var enabled
        @Environment(\.palette) private var palette
        let isOn: Bool

        func makeBody(configuration: Configuration) -> some View {
            let handle: CGFloat = configuration.isPressed ? 28 : isOn ? 24 : 16
            Circle()
                .fill(isOn ? palette.onPrimary : palette.outline)
                .frame(width: handle, height: handle)
                .frame(width: 32, height: 32)
                .frame(width: 52, alignment: isOn ? .trailing : .leading)
                .background(isOn ? palette.primary : palette.surfaceContainerHighest, in: Capsule(style: .circular))
                .overlay(Capsule(style: .circular).strokeBorder(isOn ? palette.primary : palette.outline, lineWidth: 2))
                // fade it as one picture: the layers would show through each other
                .compositingGroup()
                .opacity(enabled ? 1 : 0.38)
                .animation(Motion.spatial, value: isOn)
                .animation(Motion.effects, value: configuration.isPressed)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
        }
    }
}

struct RadioMark: View {
    @Environment(\.palette) private var palette
    let selected: Bool

    var body: some View {
        ZStack {
            Circle().strokeBorder(selected ? palette.primary : palette.onSurfaceVariant, lineWidth: 2)
            Circle().fill(palette.primary).frame(width: 10, height: 10).scaleEffect(selected ? 1 : 0)
        }
        .frame(width: 20, height: 20)
        .frame(width: 24, height: 24)
        .animation(Motion.spatial, value: selected)
        .accessibilityHidden(true)
    }
}

// MARK: - Lists

/// A titled list. It rounds the outer corners, each `Tile` its own.
/// Shapes are `.circular` here as in Material: the default of newer iOS versions flattens pills.
struct TileList<Content: View>: View {
    @Environment(\.palette) private var palette
    var title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.labelLarge)
                    .foregroundColor(palette.primary)
                    .padding(.horizontal, 16)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 2) { content }
                .clipShape(RoundedRectangle(cornerRadius: Metrics.outerRadius, style: .circular))
        }
    }
}

/// One item of a list. The shape stays when it is selected, so that the list keeps its outline.
struct Tile<Content: View>: View {
    @Environment(\.palette) private var palette
    var selected = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundColor(selected ? palette.onSecondaryContainer : palette.onSurface)
            .background(selected ? palette.secondaryContainer : palette.surfaceContainer)
            .clipShape(RoundedRectangle(cornerRadius: Metrics.innerRadius, style: .circular))
            .animation(Motion.spatial, value: selected)
    }
}

/// The contents of a list item. Without an action it is not a button.
struct Row<Leading: View, Trailing: View>: View {
    @Environment(\.palette) private var palette
    let title: String
    var supporting: String?
    var action: (() -> Void)?
    let leading: Leading
    let trailing: Trailing

    init(_ title: String, supporting: String? = nil, action: (() -> Void)? = nil,
         @ViewBuilder leading: () -> Leading = { EmptyView() }, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.supporting = supporting
        self.action = action
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        if let action {
            Button(action: action) { label }.buttonStyle(PressStyle(ink: palette.onSurface, shape: Rectangle()))
        } else {
            label.accessibilityElement(children: .combine)
        }
    }

    private var label: some View {
        HStack(spacing: 16) {
            leading.foregroundColor(palette.onSurfaceVariant)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.bodyLarge)
                if let supporting {
                    Text(supporting).font(.bodyMedium).foregroundColor(palette.onSurfaceVariant)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing.foregroundColor(palette.onSurfaceVariant)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 56)
    }
}

struct ExpandArrow: View {
    let expanded: Bool

    var body: some View {
        Icon(symbol: .expandMore).rotationEffect(.degrees(expanded ? 180 : 0))
    }
}

/// A list item that opens to show more.
struct ExpandingTile<Content: View>: View {
    let title: String
    var supporting: String?
    var icon: Symbol?
    @ViewBuilder var content: () -> Content
    @State private var expanded = false

    var body: some View {
        Tile {
            Row(title, supporting: supporting, action: { withAnimation(Motion.spatial) { expanded.toggle() } }) {
                if let icon { Icon(symbol: icon) }
            } trailing: {
                ExpandArrow(expanded: expanded)
            }
            .accessibilityValue(expanded ? tr("Açık", "Open", "Открыто") : tr("Kapalı", "Closed", "Закрыто"))
            if expanded {
                VStack(alignment: .leading, spacing: 12) { content() }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                    .transition(.opacity)
            }
        }
    }
}

struct Badge: View {
    @Environment(\.palette) private var palette
    let text: String
    var ink: Color?

    var body: some View {
        Text(text)
            .font(.labelMedium)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundColor(ink ?? palette.onSurfaceVariant)
            .background(palette.surfaceContainerHighest, in: RoundedRectangle(cornerRadius: 8, style: .circular))
    }
}

// MARK: - Text field

/// Outlined text field: the label is the placeholder until there is something to type over.
struct OutlinedField: View {
    @Environment(\.palette) private var palette
    let label: String
    var placeholder = ""
    @Binding var text: String
    /// What the field lies on, for the gap in the outline.
    var surface: Color?
    @FocusState private var focused: Bool

    var body: some View {
        let floating = focused || !text.isEmpty
        let shape = RoundedRectangle(cornerRadius: Metrics.innerRadius, style: .circular)
        TextField(label, text: $text, prompt: Text(focused ? placeholder : "").foregroundColor(palette.onSurfaceVariant.opacity(0.7)))
            .focused($focused)
            .autocapitalization(.none)
            .disableAutocorrection(true)
            .font(.bodyLarge)
            .foregroundColor(palette.onSurface)
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .overlay(shape.strokeBorder(focused ? palette.primary : palette.outline, lineWidth: focused ? 2 : 1))
            .overlay(alignment: floating ? .topLeading : .leading) {
                Text(label)
                    .font(.bodyLarge)
                    .lineLimit(1)
                    .foregroundColor(focused ? palette.primary : palette.onSurfaceVariant)
                    .padding(.horizontal, 4)
                    .background((surface ?? palette.surfaceContainer).opacity(floating ? 1 : 0))
                    .scaleEffect(floating ? 0.75 : 1, anchor: .leading)
                    .padding(.leading, 12)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    // floating, its middle lies on the outline
                    .alignmentGuide(.top) { $0[VerticalAlignment.center] }
            }
            // the padding is not part of the text field
            .contentShape(shape)
            .onTapGesture { focused = true }
            .animation(Motion.effects, value: floating)
            // room for the label on the outline
            .padding(.top, 8)
    }
}

/// A field and the button that takes what is in it. `submit` returns false to keep the text.
struct EntryRow: View {
    let label: String
    let placeholder: String
    var button = tr("Ekle", "Add", "Добавить")
    var surface: Color?
    var valid: (String) -> Bool = { !$0.isEmpty }
    let submit: (String) -> Bool
    @State private var text = ""

    var body: some View {
        let value = text.trimmingCharacters(in: .whitespaces)
        HStack(spacing: 8) {
            OutlinedField(label: label, placeholder: placeholder, text: $text, surface: surface)
                .submitLabel(.done)
                .onSubmit { send(value) }
            MaterialButton(title: button) { send(value) }
                .disabled(!valid(value))
                .fixedSize()
                .padding(.top, 8)
        }
    }

    private func send(_ value: String) {
        if valid(value), submit(value) { text = "" }
    }
}

// MARK: - Progress

/// As in Material 3: a gap between the indicator and the track, and a dot where the track ends.
struct LinearProgress: View {
    @Environment(\.palette) private var palette
    let value: Double

    var body: some View {
        GeometryReader { geometry in
            let done = max(4, geometry.size.width * min(max(value, 0), 1))
            HStack(spacing: 4) {
                Capsule(style: .circular).fill(palette.primary).frame(width: done)
                Capsule(style: .circular).fill(palette.secondaryContainer)
                    .overlay(alignment: .trailing) { Circle().fill(palette.primary).frame(width: 4, height: 4) }
            }
        }
        .frame(height: 4)
        .clipped()
        .animation(Motion.spatial, value: value)
        .accessibilityElement()
        .accessibilityLabel(tr("İlerleme", "Progress", "Ход выполнения"))
        .accessibilityValue(tr("%\(Int(value * 100))", "\(Int(value * 100))%", "\(Int(value * 100)) %"))
    }
}

struct Spinner: View {
    @Environment(\.palette) private var palette
    @State private var turning = false

    var body: some View {
        Circle()
            .inset(by: 1.5)
            .trim(from: 0, to: 0.3)
            .stroke(palette.primary, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .rotationEffect(.degrees(turning ? 360 : 0))
            .animation(.linear(duration: 1.2).repeatForever(autoreverses: false), value: turning)
            .background(Circle().strokeBorder(palette.secondaryContainer, lineWidth: 3))
            .onAppear { turning = true }
    }
}

// MARK: - Snackbar

struct Snackbar: View {
    @Environment(\.palette) private var palette
    let notice: Notice
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text(notice.text)
                .font(.bodyMedium)
                .foregroundColor(palette.surface)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 14)
            if let undo = notice.undo {
                Button(action: undo) {
                    Text(tr("Geri al", "Undo", "Отменить")).font(.labelLarge).foregroundColor(palette.primaryContainer).padding(12)
                }
                .buttonStyle(PressStyle(ink: palette.surface, shape: Capsule(style: .circular)))
            }
            IconButton(symbol: .close, label: tr("Kapat", "Close", "Закрыть"), ink: palette.surface, action: dismiss)
        }
        .padding(.leading, 16)
        .background(palette.onSurface, in: RoundedRectangle(cornerRadius: Metrics.innerRadius, style: .circular))
        .frame(maxWidth: Metrics.column)
        .padding(Metrics.margin)
    }
}

// MARK: - Navigation bar

struct NavigationBar: View {
    @Environment(\.palette) private var palette
    let items: [(title: String, symbol: Symbol)]
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                Button {
                    // a hidden field would keep the keyboard up
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    selection = i
                } label: {
                    Text(items[i].title)
                }
                .buttonStyle(ItemStyle(symbol: items[i].symbol, selected: selection == i))
                .accessibilityAddTraits(selection == i ? .isSelected : [])
            }
        }
        .frame(maxWidth: Metrics.column)
        .frame(maxWidth: .infinity)
        // the labels do not fit at larger sizes; the system tab bar does not scale them either
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .background(palette.surfaceContainer.ignoresSafeArea())
    }

    /// The indicator opens from the middle, and the icon fills in.
    private struct ItemStyle: ButtonStyle {
        @Environment(\.palette) private var palette
        let symbol: Symbol
        let selected: Bool

        func makeBody(configuration: Configuration) -> some View {
            VStack(spacing: 4) {
                ZStack {
                    Capsule(style: .circular)
                        .fill(palette.secondaryContainer)
                        .scaleEffect(x: selected ? 1 : 0.4)
                        .opacity(selected ? 1 : 0)
                    Ripple(pressed: configuration.isPressed, ink: palette.onSurface).clipShape(Capsule(style: .circular))
                    Icon(symbol: symbol).opacity(selected ? 0 : 1)
                    Icon(symbol: symbol, filled: true).opacity(selected ? 1 : 0)
                }
                .foregroundColor(selected ? palette.onSecondaryContainer : palette.onSurfaceVariant)
                .frame(width: 64, height: 32)
                configuration.label
                    .font(.labelMedium)
                    .lineLimit(1)
                    .foregroundColor(selected ? palette.onSurface : palette.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .contentShape(Rectangle())
            .animation(Motion.spatial, value: selected)
        }
    }
}
