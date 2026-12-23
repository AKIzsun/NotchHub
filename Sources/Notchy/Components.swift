import AppKit
import NotchCore
import SwiftUI

/// Square against the screen edge with small outward curves, rounded at the bottom.
struct NotchShape: Shape {
    var bottom: CGFloat
    var flare: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(bottom, flare) }
        set { bottom = newValue.first; flare = newValue.second }
    }

    /// The closed bar. Its curves shrink with it, so that a thin bar keeps a clean outline.
    static func closed(height: CGFloat, glass: Bool) -> NotchShape {
        NotchShape(bottom: min(9, height / 2), flare: glass ? 0 : min(5, height / 3))
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        let left = r.minX + flare, right = r.maxX - flare
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: left, y: r.minY + flare), control: CGPoint(x: left, y: r.minY))
        p.addLine(to: CGPoint(x: left, y: r.maxY - bottom))
        p.addQuadCurve(to: CGPoint(x: left + bottom, y: r.maxY), control: CGPoint(x: left, y: r.maxY))
        p.addLine(to: CGPoint(x: right - bottom, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: right, y: r.maxY - bottom), control: CGPoint(x: right, y: r.maxY))
        p.addLine(to: CGPoint(x: right, y: r.minY + flare))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: right, y: r.minY))
        p.closeSubpath()
        return p
    }
}

/// A thin slider with a raised knob. It works in a window that never becomes active.
struct BarSlider: View {
    static let knob = 14.0
    /// Name of the open panel's coordinate space.
    static let panel = "panel"
    var value: Double
    var label: String
    var valueText: String
    var step = 0.05
    /// Called while dragging when `live`, otherwise once at the end.
    var live = true
    /// Shows these colours along the track, instead of filling it up to the knob.
    var colors: [Color]?
    /// For a slider that moves while it is dragged, because it resizes the panel it is on.
    /// Gives the value from the track's distance to the panel's edges and where the knob is held.
    var locate: ((_ left: Double, _ right: Double, _ grab: Double) -> Double)?
    var onHold: (Bool) -> Void = { _ in }
    var onChange: (Double) -> Void
    @Environment(\.theme) private var theme
    @GestureState private var held = false
    @State private var hovering = false
    @State private var dragged: Double?
    /// How far from its centre the knob was pressed; nil while nothing is pressed.
    @State private var grab: Double?

    var body: some View {
        GeometryReader { geo in
            let track = SliderTrack(length: geo.size.width, knob: Self.knob)
            let end = track.position(of: dragged ?? value), active = hovering || held
            ZStack(alignment: .leading) {
                if let colors {
                    // The colours start and end where the knob does.
                    let inset = track.position(of: 0) / max(geo.size.width, 1)
                    Capsule().fill(LinearGradient(colors: colors, startPoint: UnitPoint(x: inset, y: 0.5), endPoint: UnitPoint(x: 1 - inset, y: 0.5)))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
                        .frame(height: active ? 9 : 8)
                } else {
                    Capsule().fill(.white.opacity(0.2)).frame(height: active ? 7 : 5)
                    Capsule().fill(theme.accent.opacity(active ? 1 : 0.85)).frame(width: end, height: active ? 7 : 5)
                }
                Knob().frame(width: Self.knob, height: Self.knob).scaleEffect(active ? 1.15 : 1).offset(x: end - Self.knob / 2)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($held) { _, held, _ in held = true }
                .onChanged { g in
                    if grab == nil {
                        let distance = track.grab(at: g.location.x, value: value)
                        grab = distance ?? 0
                        // Pressing the knob only takes hold of it.
                        if distance != nil { return }
                    }
                    var v = track.value(at: g.location.x - (grab ?? 0))
                    if let locate, let panel = geo.bounds(of: .named(Self.panel)) {
                        v = locate(-panel.minX, panel.maxX - geo.size.width, grab ?? 0)
                    }
                    dragged = v
                    if live { onChange(v) }
                }
                .onEnded { _ in
                    if !live, let v = dragged { onChange(v) }
                    letGo()
                })
        }
        .frame(height: 18)
        .onHover { hovering = $0 }
        // macOS can also cancel a drag, which never ends it.
        .onChange(of: held) { _, held in
            if !held { letGo() }
            onHold(held)
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(valueText)
        .accessibilityAdjustableAction { onChange(min(max(value + ($0 == .increment ? step : -step), 0), 1)) }
    }

    private func letGo() {
        dragged = nil
        grab = nil
    }
}

/// Raised, so the end of a slider is easy to see and to take hold of.
private struct Knob: View {
    var body: some View {
        Circle()
            .fill(LinearGradient(colors: [.white, Color(white: 0.76)], startPoint: .top, endPoint: .bottom))
            .overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
    }
}

struct IconButton: View {
    var icon: String
    var label: String
    var size: CGFloat = 13
    var box: CGFloat = 28
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .semibold))
                .frame(width: box, height: box)
                .background(Circle().fill(.white.opacity(hovering ? 0.16 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

struct EmptyMessage: View {
    var icon: String
    var title: String
    var detail: String
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 24)).foregroundStyle(.white.opacity(0.5))
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Click to select, double-click to open, drag to take the file out.
struct FileDragArea: NSViewRepresentable {
    let id: UUID
    let shelf: ShelfService

    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) { view.id = id; view.shelf = shelf }

    final class DragView: NSView {
        var id = UUID()
        weak var shelf: ShelfService?
        private var down: NSEvent?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { down = event }
        override func mouseDragged(with event: NSEvent) {
            guard let start = down, hypot(event.locationInWindow.x - start.locationInWindow.x,
                                          event.locationInWindow.y - start.locationInWindow.y) > 4 else { return }
            down = nil
            shelf?.beginDrag(of: id, from: self, event: start)
        }
        override func mouseUp(with event: NSEvent) {
            guard down != nil, let shelf else { return }
            down = nil
            if event.clickCount == 2, let item = shelf.items.first(where: { $0.id == id }) {
                NSWorkspace.shared.open(item.url)
            } else {
                shelf.toggle(id)
            }
        }
    }
}

/// Small moving bars. Core Animation runs them outside the app, so they cost it no CPU.
struct PlayingBars: NSViewRepresentable {
    var animated: Bool
    var color: Color
    func makeNSView(context: Context) -> BarsView { BarsView() }
    func updateNSView(_ view: BarsView, context: Context) {
        view.animated = animated
        view.color = NSColor(color).cgColor
    }

    final class BarsView: NSView {
        var animated = true { didSet { if animated != oldValue { restart() } } }
        var color = CGColor.white { didSet { bars.forEach { $0.backgroundColor = color } } }
        private let bars = (0..<4).map { _ in CALayer() }

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            for bar in bars {
                bar.backgroundColor = color
                bar.cornerRadius = 1
                layer?.addSublayer(bar)
            }
        }
        required init?(coder: NSCoder) { fatalError("not used") }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (i, bar) in bars.enumerated() {
                bar.bounds = CGRect(x: 0, y: 0, width: 2, height: bounds.height)
                bar.position = CGPoint(x: CGFloat(i) * 4 + 1, y: bounds.midY)
                bar.transform = CATransform3DMakeScale(1, [0.5, 1, 0.7, 0.4][i], 1)
            }
            CATransaction.commit()
        }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); restart() }

        private func restart() {
            for (i, bar) in bars.enumerated() {
                bar.removeAllAnimations()
                guard animated, window != nil else { continue }
                let move = CABasicAnimation(keyPath: "transform.scale.y")
                move.fromValue = 0.3
                move.toValue = 1
                move.duration = [0.45, 0.6, 0.38, 0.52][i]
                move.autoreverses = true
                move.repeatCount = .infinity
                bar.add(move, forKey: "move")
            }
        }
    }
}

/// Liquid Glass with an adjustable coloured layer on top that keeps white text readable.
struct GlassBackground: View {
    var shape: NotchShape
    var clarity: Double
    var clear: Bool
    var base: Color
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency || clarity <= 0 {
            shape.fill(base)
        } else {
            ZStack {
                if #available(macOS 26.0, *) {
                    Color.clear.glassEffect(clear ? .clear : .regular, in: shape)
                } else {
                    BlurView().clipShape(shape)
                }
                shape.fill(base.opacity(1 - clarity * 0.9))
            }
        }
    }
}

/// Before macOS 26 there is no Liquid Glass, so use the ordinary window blur.
private struct BlurView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// One option in a row of choices.
struct Choice: View {
    var title: String
    var selected: Bool
    var action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 14).frame(height: 24)
                .background(Capsule().fill(selected ? theme.accent : .white.opacity(0.12)))
                .foregroundStyle(selected ? .black : .white)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
