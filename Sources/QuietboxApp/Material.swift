import QuietboxShared
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// Material 3 Expressive components, as in the Android app: https://m3.material.io/components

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
final class TouchRecorder: UIGestureRecognizer {
    static var location = CGPoint.zero
    static weak var window: UIWindow?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first { Self.location = touch.location(in: nil) }
        Self.window = view as? UIWindow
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
struct Ripple: View {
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
    /// The tile around it moves with it.
    var movesTile = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(Ripple(pressed: configuration.isPressed, ink: ink).clipShape(shape))
            .contentShape(shape)
            .preference(key: TilePressed.self, value: movesTile && configuration.isPressed)
    }
}

private struct TilePressed: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = nextValue() || value }
}

// MARK: - Buttons

struct MaterialButton: View {
    enum Kind { case filled, tonal, text, error }

    let title: String
    var icon: Symbol?
    var kind = Kind.tonal
    /// The main action of a screen: as wide as the column.
    var large = false
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if busy { LoadingIndicator().frame(width: 28, height: 28).transition(.opacity.combined(with: .scale)) }
                if let icon { Icon(symbol: icon, size: 18) }
                Text(title)
            }
            .animation(Motion.spatial, value: busy)
        }
        .buttonStyle(Style(kind: kind, large: large))
    }

    /// Its corners tighten while it is pressed.
    private struct Style: ButtonStyle {
        @Environment(\.isEnabled) private var enabled
        @Environment(\.palette) private var palette
        let kind: Kind
        let large: Bool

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
            let shape = RoundedRectangle(cornerRadius: configuration.isPressed ? (large ? 12 : 8) : (large ? 28 : 20), style: .circular)
            configuration.label
                .font(large ? .titleMedium : .labelLarge)
                .padding(.horizontal, plain ? 12 : 24)
                .padding(.vertical, 8)
                .frame(maxWidth: large ? .infinity : nil, minHeight: large ? 56 : 40)
                .foregroundColor(enabled ? colors.ink : palette.onSurface.opacity(0.38))
                .background(enabled || plain ? colors.fill : palette.onSurface.opacity(0.12), in: shape)
                .overlay(Ripple(pressed: configuration.isPressed, ink: colors.ink).clipShape(shape))
                .animation(Motion.fastSpatial, value: configuration.isPressed)
                .pressScale(configuration.isPressed)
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

/// Connected buttons, one of which is selected and round.
struct Segments: View {
    struct Option: Identifiable {
        let id: String
        let title: String
        var failed = false
    }

    let options: [Option]
    let selected: String
    let select: (String) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let on = option.id == selected
                Button {
                    UISelectionFeedbackGenerator().selectionChanged()
                    select(option.id)
                } label: {
                    Text(option.title)
                }
                .buttonStyle(Style(on: on, failed: option.failed, first: option.id == options.first?.id, last: option.id == options.last?.id))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private struct Style: ButtonStyle {
        @Environment(\.palette) private var palette
        let on: Bool
        let failed: Bool
        let first: Bool
        let last: Bool

        func makeBody(configuration: Configuration) -> some View {
            let inner: CGFloat = configuration.isPressed ? 4 : on ? 20 : 8
            let shape = Corners(left: first ? 20 : inner, right: last ? 20 : inner)
            let ink = on ? palette.onPrimary : failed ? palette.error : palette.onSurfaceVariant
            configuration.label
                .font(.labelLarge)
                .foregroundColor(ink)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(on ? palette.primary : palette.surfaceContainerHighest, in: shape)
                .overlay(Ripple(pressed: configuration.isPressed, ink: ink).clipShape(shape))
                .contentShape(Rectangle())
                .animation(Motion.fastSpatial, value: configuration.isPressed)
                .animation(Motion.spatial, value: on)
        }
    }
}

// MARK: - Selection controls

struct Switch: View {
    @Environment(\.palette) private var palette
    let label: String
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            toggle()
        } label: {
            EmptyView()
        }
            .buttonStyle(Style(isOn: isOn))
            .accessibilityRepresentation {
                Toggle(label, isOn: Binding(get: { isOn }, set: { _ in toggle() }))
            }
    }

    /// The handle grows and gets a check mark when it is on, and grows more while it is pressed.
    private struct Style: ButtonStyle {
        @Environment(\.isEnabled) private var enabled
        @Environment(\.palette) private var palette
        let isOn: Bool

        func makeBody(configuration: Configuration) -> some View {
            let handle: CGFloat = configuration.isPressed ? 28 : isOn ? 24 : 16
            Circle()
                .fill(isOn ? palette.onPrimary : palette.outline)
                .frame(width: handle, height: handle)
                .overlay { Icon(symbol: .check, size: 16).foregroundColor(palette.onPrimaryContainer).scaleEffect(isOn ? 1 : 0.01).opacity(isOn ? 1 : 0) }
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
        .appear()
    }
}

/// One item of a list. It is rounder while it is selected or pressed.
struct Tile<Content: View>: View {
    @Environment(\.palette) private var palette
    @State private var pressed = false
    var selected = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundColor(selected ? palette.onSecondaryContainer : palette.onSurface)
            .background(selected ? palette.secondaryContainer : palette.surfaceContainer)
            .clipShape(RoundedRectangle(cornerRadius: selected || pressed ? Metrics.outerRadius : Metrics.innerRadius, style: .circular))
            .animation(Motion.spatial, value: selected)
            .animation(Motion.fastSpatial, value: pressed)
            .pressScale(pressed)
            .onPreferenceChange(TilePressed.self) { pressed = $0 }
    }
}

/// The contents of a list item. Without an action it is not a button.
struct Row<Leading: View, Trailing: View>: View {
    @Environment(\.palette) private var palette
    let title: String
    var supporting: String?
    var badge: Badge?
    var action: (() -> Void)?
    let leading: Leading
    let trailing: Trailing

    init(_ title: String, supporting: String? = nil, badge: Badge? = nil, action: (() -> Void)? = nil,
         @ViewBuilder leading: () -> Leading = { EmptyView() }, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.supporting = supporting
        self.badge = badge
        self.action = action
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        if let action {
            Button(action: action) { label }.buttonStyle(PressStyle(ink: palette.onSurface, shape: Rectangle(), movesTile: true))
        } else {
            label.accessibilityElement(children: .combine)
        }
    }

    private var label: some View {
        HStack(spacing: 16) {
            leading.foregroundColor(palette.onSurfaceVariant)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(.bodyLarge)
                    badge
                }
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

/// A list item that opens another one below it.
struct ExpandingTile<Content: View>: View {
    let title: String
    var supporting: String?
    var icon: Symbol?
    @ViewBuilder var content: () -> Content
    @State private var expanded = false

    var body: some View {
        VStack(spacing: 2) {
            Tile {
                Row(title, supporting: supporting, action: { withAnimation(Motion.spatial) { expanded.toggle() } }) {
                    if let icon { Icon(symbol: icon) }
                } trailing: {
                    ExpandArrow(expanded: expanded)
                }
                .accessibilityValue(expanded ? tr("Açık", "Open", "Открыто") : tr("Kapalı", "Closed", "Закрыто"))
            }
            if expanded {
                Tile {
                    VStack(alignment: .leading, spacing: 12) { content() }.padding(16)
                }
                .transition(.opacity)
            }
        }
    }
}

struct Badge: View {
    @Environment(\.palette) private var palette
    let text: String
    var ink: Color?
    var fill: Color?
    var turn = 0.0

    var body: some View {
        Text(text)
            .font(.labelMedium)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .foregroundColor(ink ?? palette.onSecondaryContainer)
            .background(fill ?? palette.secondaryContainer, in: RoundedRectangle(cornerRadius: 12, style: .circular))
            .popIn(turn: turn)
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
        let shape = RoundedRectangle(cornerRadius: Metrics.outerRadius, style: .circular)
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
                    .padding(.leading, floating ? 16 : 12)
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

/// A moving wave, which is flat near both ends, then a gap and the track with a dot where it ends.
struct LinearProgress: View {
    @Environment(\.palette) private var palette
    @Environment(\.animated) private var animated
    let value: Double

    var body: some View {
        GeometryReader { geometry in
            let done = max(4, geometry.size.width * min(max(value, 0), 1))
            HStack(spacing: 4) {
                TimelineView(.animation(paused: !animated)) { time in
                    Wave(phase: time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1), height: value < 0.1 || value > 0.95 ? 0 : 3)
                        .stroke(palette.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                }
                .frame(width: done)
                Capsule(style: .circular).fill(palette.secondaryContainer)
                    .overlay(alignment: .trailing) { Circle().fill(palette.primary).frame(width: 4, height: 4) }
                    .frame(height: 4)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 10)
        .clipped()
        .animation(Motion.spatial, value: value)
        .accessibilityElement()
        .accessibilityLabel(tr("İlerleme", "Progress", "Ход выполнения"))
        .accessibilityValue(tr("%\(Int(value * 100))", "\(Int(value * 100))%", "\(Int(value * 100)) %"))
    }
}

/// The wavy circular indicator, for work of unknown length.
struct Spinner: View {
    @Environment(\.palette) private var palette
    @Environment(\.animated) private var animated

    var body: some View {
        TimelineView(.animation(paused: !animated)) { time in
            let t = time.date.timeIntervalSinceReferenceDate
            let length = 0.4 + 0.25 * sin(t * 2)
            ZStack {
                Circle().inset(by: 2).trim(from: length + 0.08, to: 0.92).stroke(palette.secondaryContainer, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                Cookie(depth: 0.16).trim(from: 0, to: length).stroke(palette.primary, style: StrokeStyle(lineWidth: 3, lineCap: .round)).padding(1.5)
            }
            .rotationEffect(.degrees((t * 240).truncatingRemainder(dividingBy: 360)))
        }
        .accessibilityHidden(true)
    }
}

/// A turning shape that keeps changing into the next one. It has the colour of the text around it.
struct LoadingIndicator: View {
    @Environment(\.animated) private var animated
    private static let shapes: [(lobes: Double, depth: Double)] = [(10, 0.2), (9, 0.12), (5, 0.14), (2, 0.3), (8, 0.16), (4, 0.2)]

    var body: some View {
        TimelineView(.animation(paused: !animated)) { time in
            let t = time.date.timeIntervalSinceReferenceDate / 0.65
            let step = Int(t), part = t - t.rounded(.down)
            let change = part * part * (3 - 2 * part)
            let now = Self.shapes[step % Self.shapes.count], next = Self.shapes[(step + 1) % Self.shapes.count]
            Cookie(lobes: now.lobes, depth: now.depth * (1 - change), nextLobes: next.lobes, nextDepth: next.depth * change)
                .rotationEffect(.degrees(((Double(step % 4) + change) * 90 + t * 30).truncatingRemainder(dividingBy: 360)))
        }
        .accessibilityHidden(true)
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
                    if selection != i { UISelectionFeedbackGenerator().selectionChanged() }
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
                    TabIcon(symbol: symbol, selected: selected)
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

    /// Swings out and back when its tab is opened.
    private struct TabIcon: View {
        let symbol: Symbol
        let selected: Bool
        @State private var opened = 0

        var body: some View {
            ZStack {
                Icon(symbol: symbol).opacity(selected ? 0 : 1)
                Icon(symbol: symbol, filled: true).opacity(selected ? 1 : 0)
            }
            .kick(opened, symbol == .home ? .lift(9) : .turn(symbol == .settings ? 120 : 32))
            .onChange(of: selected) { if $0 { opened += 1 } }
        }
    }
}
