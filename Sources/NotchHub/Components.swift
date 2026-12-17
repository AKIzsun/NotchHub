import AppKit
import SwiftUI

/// Square against the screen edge with small outward curves, rounded at the bottom.
struct NotchShape: Shape {
    var bottom: CGFloat
    var flare: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(bottom, flare) }
        set { bottom = newValue.first; flare = newValue.second }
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

/// A thin slider that works in a window that never becomes active.
struct BarSlider: View {
    var value: Double
    var label: String
    var valueText: String
    var step = 0.05
    /// Called while dragging when `live`, otherwise once at the end.
    var live = true
    var onChange: (Double) -> Void
    @Environment(\.theme) private var theme
    @State private var dragged: Double?
    @State private var hovering = false

    var body: some View {
        GeometryReader { geo in
            let shown = min(max(dragged ?? value, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule().fill(theme.accent.opacity(hovering || dragged != nil ? 1 : 0.85)).frame(width: geo.size.width * shown)
            }
            .frame(height: hovering || dragged != nil ? 7 : 5)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    let v = min(max(g.location.x / max(geo.size.width, 1), 0), 1)
                    dragged = v
                    if live { onChange(v) }
                }
                .onEnded { _ in
                    if !live, let v = dragged { onChange(v) }
                    dragged = nil
                })
        }
        .frame(height: 18)
        .onHover { hovering = $0 }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(valueText)
        .accessibilityAdjustableAction { onChange(min(max(value + ($0 == .increment ? step : -step), 0), 1)) }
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
