import SwiftUI
import UIKit

// The movement and shapes of Material 3 Expressive, as in the Android app.

private struct AnimatedKey: EnvironmentKey { static let defaultValue = true }
private struct VisibleKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    /// False when animations are off in the settings or in iOS.
    var animated: Bool {
        get { self[AnimatedKey.self] }
        set { self[AnimatedKey.self] = newValue }
    }

    /// False in a tab that is mounted but not on the screen.
    var visible: Bool {
        get { self[VisibleKey.self] }
        set { self[VisibleKey.self] = newValue }
    }
}

// MARK: - Entrances

/// Rises into place each time its screen is shown. What is lower on the screen comes later.
private struct Appear: ViewModifier {
    @Environment(\.visible) private var visible
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown ? 1 : 0.94)
            .offset(y: shown ? 0 : 36)
            .opacity(shown ? 1 : 0)
            .background {
                GeometryReader { geometry in
                    let top = geometry.frame(in: .global).minY
                    Color.clear
                        .onAppear { if visible { rise(from: top) } }
                        .onChange(of: visible) { now in
                            guard now else { return }
                            var still = Transaction()
                            still.disablesAnimations = true
                            withTransaction(still) { shown = false }
                            DispatchQueue.main.async { rise(from: top) }
                        }
                }
            }
    }

    private func rise(from top: CGFloat) {
        withAnimation(Motion.overshoot(0.46).delay(min(max(top, 0), 800) / 4000)) { shown = true }
    }
}

/// Jumps out of nothing when it is first shown, for marks and labels.
private struct PopIn: ViewModifier {
    let turn: Double
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown ? 1 : 0.01)
            .rotationEffect(.degrees(shown ? 0 : -turn))
            .onAppear { withAnimation(.spring(response: 0.31, dampingFraction: 0.45)) { shown = true } }
    }
}

extension View {
    func appear() -> some View { modifier(Appear()) }
    func popIn(turn: Double = 0) -> some View { modifier(PopIn(turn: turn)) }

    /// Sinks a little while it is held.
    func pressScale(_ pressed: Bool) -> some View {
        scaleEffect(pressed ? 0.96 : 1).animation(Motion.press, value: pressed)
    }

    /// Moves out and swings back each time `count` goes up by one.
    func kick(_ count: Int, _ move: Kick.Move, stiffness: Double = 260, damping: Double = 0.35, velocity: Double = 14) -> some View {
        modifier(Kick(count: Double(count), move: move, stiffness: stiffness, damping: damping, velocity: velocity))
            .animation(.linear(duration: 1), value: count)
    }
}

/// A spring that is pushed while at rest. SwiftUI's own only move between two different values.
struct Kick: GeometryEffect {
    enum Move { case lift(CGFloat), turn(Double), grow }

    /// The part after the point is the seconds since the push.
    var count: Double
    let move: Move
    let stiffness: Double
    let damping: Double
    let velocity: Double

    var animatableData: Double {
        get { count }
        set { count = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let t = count - count.rounded(.down)
        let natural = stiffness.squareRoot(), damped = natural * (1 - damping * damping).squareRoot()
        let out = velocity / damped * exp(-damping * natural * t) * sin(damped * t)
        let middle = CGAffineTransform(translationX: size.width / 2, y: size.height / 2)
        let moved: CGAffineTransform
        switch move {
        case .lift(let height): moved = middle.translatedBy(x: 0, y: -out * height)
        case .turn(let degrees): moved = middle.rotated(by: out * degrees * .pi / 180)
        case .grow: moved = middle.scaledBy(x: 1 + out, y: 1 + out)
        }
        return ProjectionTransform(moved.translatedBy(x: -size.width / 2, y: -size.height / 2))
    }
}

@MainActor private weak var oldTheme: UIView?

/// Runs `change`, which changes the theme. The new one shows in a circle that grows from the last touch over a picture
/// of the old one.
@MainActor
func reveal<T>(animated: Bool, _ change: () -> T) -> T {
    // of the app and not the window, where the picture of a change that is still running lies
    guard animated, let window = TouchRecorder.window,
          let old = window.rootViewController?.view.snapshotView(afterScreenUpdates: false) else { return change() }
    oldTheme?.removeFromSuperview()
    oldTheme = old
    let touch = TouchRecorder.location, size = window.bounds.size
    func hole(_ radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.addRect(window.bounds)
        path.addEllipse(in: CGRect(x: touch.x - radius, y: touch.y - radius, width: 2 * radius, height: 2 * radius))
        return path
    }
    let mask = CAShapeLayer()
    mask.fillRule = .evenOdd
    mask.path = hole(hypot(max(touch.x, size.width - touch.x), max(touch.y, size.height - touch.y)))
    old.layer.mask = mask
    old.isUserInteractionEnabled = false
    window.addSubview(old)

    let grow = CABasicAnimation(keyPath: "path")
    grow.fromValue = hole(1)
    grow.duration = 0.7
    grow.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.2, 1)
    CATransaction.begin()
    CATransaction.setCompletionBlock { old.removeFromSuperview() }
    mask.add(grow, forKey: nil)
    CATransaction.commit()
    return change()
}

// MARK: - Shapes

/// A circle with a wavy outline; with no depth a plain one. The default is close to Material's Cookie9Sided.
struct Cookie: Shape {
    var lobes = 9.0
    var depth = 0.12
    /// A second wave on top of the first, to change from one shape into another.
    var nextLobes = 0.0
    var nextDepth = 0.0

    var animatableData: Double {
        get { depth }
        set { depth = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        path.addLines((0..<180).map { i in
            let angle = Double(i) / 180 * 2 * .pi
            let dent = depth * (1 - cos(lobes * angle)) / 2 + nextDepth * (1 - cos(nextLobes * angle)) / 2
            let r = radius * (1 - dent)
            return CGPoint(x: rect.midX + r * sin(angle), y: rect.midY - r * cos(angle))
        })
        path.closeSubpath()
        return path
    }
}

/// A rectangle whose left and right corners differ.
struct Corners: Shape {
    var left: CGFloat
    var right: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(left, right) }
        set { (left, right) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let most = min(rect.width, rect.height) / 2
        let l = min(max(left, 0), most), r = min(max(right, 0), most)
        let topLeft = CGPoint(x: rect.minX, y: rect.minY), topRight = CGPoint(x: rect.maxX, y: rect.minY)
        let bottomLeft = CGPoint(x: rect.minX, y: rect.maxY), bottomRight = CGPoint(x: rect.maxX, y: rect.maxY)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + l, y: rect.minY))
        path.addArc(tangent1End: topRight, tangent2End: bottomRight, radius: r)
        path.addArc(tangent1End: bottomRight, tangent2End: bottomLeft, radius: r)
        path.addArc(tangent1End: bottomLeft, tangent2End: topLeft, radius: l)
        path.addArc(tangent1End: topLeft, tangent2End: topRight, radius: l)
        path.closeSubpath()
        return path
    }
}

/// The active part of a wavy progress indicator.
struct Wave: Shape {
    /// 0..1, one wavelength.
    let phase: Double
    var height: CGFloat
    static let length: CGFloat = 40

    var animatableData: CGFloat {
        get { height }
        set { height = newValue }
    }

    func path(in rect: CGRect) -> Path {
        // the round ends of the line need room
        let end = max(rect.maxX - 2, rect.minX + 2)
        var path = Path()
        path.addLines((stride(from: rect.minX + 2, to: end, by: 2) + [end]).map { x in
            CGPoint(x: x, y: rect.midY + height * sin((x / Self.length - phase) * 2 * .pi))
        })
        return path
    }
}
