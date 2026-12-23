#if DEBUG
import AppKit
import Combine
import NotchCore
import SwiftUI

/// Gives a window its mouse events directly. The real pointer stays where it is and macOS asks for nothing.
private final class Stage {
    let window: NSWindow

    init(_ window: NSWindow) { self.window = window }

    /// An off-screen window.
    convenience init<Content: View>(_ content: Content, size: CGSize) {
        let view = FirstMouseHostingView(rootView: content)
        view.appearance = NSAppearance(named: .darkAqua)
        self.init(NSWindow(contentRect: NSRect(origin: .init(x: -5000, y: -5000), size: size), styleMask: .borderless, backing: .buffered, defer: false))
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderFrontRegardless()
        wait(0.2)
    }

    func wait(_ seconds: Double = 0.03) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    /// `point` is measured from the window's top left.
    func send(_ type: NSEvent.EventType, _ point: CGPoint) {
        window.sendEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: point.x, y: window.frame.height - point.y), modifierFlags: [],
                                            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                                            eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!)
        wait()
    }
}

extension SelfCheck {
    static func drags() {
        slider()
        openSize()
        colors()
    }

    private static func near(_ a: [Double], _ b: [Double]) -> Bool { a.count == b.count && zip(a, b).allSatisfy { abs($0 - $1) < 0.001 } }

    private struct Probe: View {
        @State var value = 0.5
        let live: Bool
        let log: (Double) -> Void
        var body: some View { BarSlider(value: value, label: "", valueText: "", live: live) { value = $0; log($0) } }
    }

    /// On a track of 466 pt the 14 pt knob travels 452 pt: its centre is at 233 for 50 %, 346 for 75 % and 120 for 25 %.
    private static func slider() {
        var values: [Double] = []
        func drag(live: Bool = true, _ xs: Double...) -> [Double] {
            values = []
            let stage = Stage(Probe(live: live) { values.append($0) }, size: CGSize(width: 466, height: 18))
            stage.send(.leftMouseDown, CGPoint(x: xs[0], y: 9))
            for x in xs.dropFirst() { stage.send(.leftMouseDragged, CGPoint(x: x, y: 9)) }
            stage.send(.leftMouseUp, CGPoint(x: xs.last!, y: 9))
            stage.window.orderOut(nil)
            return values
        }
        var got = drag(238)
        check("pressing the knob off-centre changes nothing", got.isEmpty, got)
        got = drag(238, 300, 351)
        check("the knob keeps its distance to the pointer", near(got, [0.5 + 62 / 452, 0.75]), got)
        got = drag(120)
        check("pressing the track brings the knob there", near(got, [0.25]), got)
        got = drag(233, 900, -400)
        check("the ends are 0 and 1", near(got, [1, 0]), got)
        got = drag(live: false, 233, 300, 346)
        check("seeking happens once, on release", near(got, [0.75]), got)
        got = drag(live: false, 236)
        check("pressing the position knob does not seek", got.isEmpty, got)
    }

    /// The open settings, on throwaway data. Glass cannot be pictured, so checks that look at a picture need a solid panel.
    private static func settings(_ page: SettingsPage, glass: Bool) -> NotchState {
        let state = NotchState(defaults: defaults)
        state.barHeight = 30
        state.clarity = glass ? 0.9 : 0
        state.clearGlass = glass
        state.themeChoice = .black
        state.panelScale = 1
        state.language = .english
        state.expanded = true
        state.showsSettings = true
        SettingsView.firstPage = page
        return state
    }
    private static func view(_ state: NotchState) -> NotchView {
        // Nothing is written here: only the clipboard and the shelf would, and neither is used.
        let data = FileManager.default.temporaryDirectory.appendingPathComponent("nh-\(UUID().uuidString)")
        return NotchView(state: state, media: MediaService(), volume: VolumeService(), clipboard: ClipboardService(directory: data),
                         shelf: ShelfService(directory: data), calendar: CalendarService())
    }

    /// Drags the open-size slider in a window that follows the panel like the real one, and finds the knob in the picture itself.
    private static func openSize() {
        let state = settings(.size, glass: false)
        let stage = Stage(view(state), size: state.expandedSize)
        let window = stage.window, middle = window.frame.midX, top = window.frame.maxY
        func place() {
            let size = state.windowSize(hasMedia: false)
            window.setFrame(NSRect(x: (middle - size.width / 2).rounded(), y: top - size.height, width: size.width, height: size.height), display: true)
        }
        var followers: Set<AnyCancellable> = []
        state.$panelScale.dropFirst().sink { _ in DispatchQueue.main.async(execute: place) }.store(in: &followers)
        state.$resizing.dropFirst().sink { _ in DispatchQueue.main.async(execute: place) }.store(in: &followers)
        defer { followers = []; window.orderOut(nil) }

        /// The row's middle is 112 pt down at 100 % and more, and moves up as the panel shrinks.
        func knob() -> Double {
            let view = window.contentView!, rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            let pixels = Double(rep.pixelsWide) / view.bounds.width, shrink = min(state.panelScale, 1)
            let left = (view.bounds.width - state.expandedSize.width) / 2
            // 5 pt above the middle there is only the knob, because the bar is thinner.
            let y = Int((112 - 5) * shrink * pixels)
            let track = Int((left + 94 * shrink) * pixels)..<Int((left + state.expandedSize.width - 104 * shrink) * pixels)
            let bright = track.filter { rep.colorAt(x: $0, y: y)!.brightnessComponent > 0.6 }
            guard let first = bright.first, let last = bright.last else { return .nan }
            return Double(first + last + 1) / 2 / pixels - view.bounds.width / 2
        }

        let start = knob(), grab = 4.0
        var pointer = start + grab
        state.pointerOffset = { pointer }
        stage.send(.leftMouseDown, CGPoint(x: pointer + window.frame.width / 2, y: 112))
        check("holding the open-size knob changes nothing", state.panelScale == 1, state.panelScale)

        var worst = 0.0, sizes: [Double] = [], frames: Set<String> = []
        let path = [start + 40, start + 120, 300, 380, 250, 60, -20, start - 10, -130, -160, -120]
        for x in path {
            pointer = x + grab
            // The position in the window is wrong on purpose: it is what a late event looks like after the window has moved.
            stage.send(.leftMouseDragged, CGPoint(x: pointer + window.frame.width / 2 - 198, y: 112))
            stage.wait()
            worst = max(worst, abs(knob() + grab * min(state.panelScale, 1) - pointer))
            sizes.append(state.panelScale)
            frames.insert(NSStringFromRect(window.frame))
        }
        let fromLeft = path.indices.sorted { path[$0] < path[$1] }.map { sizes[$0] }
        check("the panel changes size while dragging", Set(sizes).count == path.count && fromLeft == fromLeft.sorted(), sizes)
        check("the knob stays under the pointer", worst < 1, "off by \(worst) pt")
        check("the window keeps still while dragging", frames.count == 1, frames)
        for (x, end) in [(700.0, NotchState.panelScales.upperBound), (-700, NotchState.panelScales.lowerBound)] {
            pointer = x
            stage.send(.leftMouseDragged, CGPoint(x: 0, y: 112))
            check("the pointer past the end gives \(end)", abs(state.panelScale - end) < 0.0001, state.panelScale)
        }
        stage.send(.leftMouseUp, .zero)
        stage.wait(0.1)
        check("the window fits the panel after letting go", !state.resizing && window.frame.size == state.expandedSize, "\(window.frame.size) \(state.expandedSize)")
    }

    /// The real window and its controller, invisible and with a pretend pointer.
    static func window() {
        let state = settings(.size, glass: true)
        state.expanded = false
        let data = FileManager.default.temporaryDirectory.appendingPathComponent("nh-\(UUID().uuidString)")
        let calendar = CalendarService()
        calendar.preview(access: .notAsked)
        var pointer = NSPoint.zero
        let controller = NotchController(state: state, media: MediaService(), volume: VolumeService(), clipboard: ClipboardService(directory: data),
                                         shelf: ShelfService(directory: data), calendar: calendar, pointer: { pointer })
        let window = NSApp.windows.first { $0 is NotchPanel }!, stage = Stage(window)
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        defer { window.orderOut(nil) }

        let middle = window.frame.midX, top = window.frame.maxY
        // The open-size row's middle is 98 pt below the page's top.
        let row = 98 + (state.cameraWidth > 0 ? state.barHeight + 4 : 14)
        func point(_ x: Double) { pointer = NSPoint(x: middle + x, y: top - row) }
        func send(_ type: NSEvent.EventType) { stage.send(type, CGPoint(x: pointer.x - window.frame.minX, y: top - pointer.y)) }
        func secondsUntilClosed() -> Double {
            let start = Date()
            while state.expanded && Date().timeIntervalSince(start) < 6 { stage.wait(0.02) }
            return Date().timeIntervalSince(start)
        }

        point(0)
        controller.expand()
        state.showsSettings = true
        stage.wait(0.6)
        check("the real window opens at the panel's size", window.frame.size == state.expandedSize, window.frame)

        // At 100 % the knob is 96 pt left of the middle.
        point(-96)
        send(.leftMouseDown)
        stage.wait(0.1)
        var sizes: Set<String> = [], scales: Set<Double> = []
        for x in [-60.0, 0, 120, 40, -120, -500] {
            point(x)
            send(.leftMouseDragged)
            stage.wait(0.05)
            sizes.insert(NSStringFromSize(window.frame.size))
            scales.insert(state.panelScale)
        }
        check("dragging changes the panel", scales.count == 6 && abs(scales.min()! - 0.75) < 0.0001, scales)
        check("the real window stays at its largest meanwhile", sizes == ["{1056, 496}"], sizes)
        send(.leftMouseUp)
        stage.wait(0.1)
        check("the real window fits after letting go", window.frame.size == state.expandedSize && abs(window.frame.midX - middle) <= 0.5 && window.frame.maxY == top, window.frame)

        // The panel is now 495 pt wide, so the pointer is outside. Both moments are noted as they happen, so a busy Mac cannot spoil the result.
        var closed = Date.distantPast, shrunk: Date?
        let closing = state.$expanded.sink { if !$0 { closed = Date() } }
        let shrinking = NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: window, queue: nil) { _ in shrunk = shrunk ?? Date() }
        defer { closing.cancel(); NotificationCenter.default.removeObserver(shrinking) }
        var seconds = secondsUntilClosed()
        check("it waits for a pointer that was left outside", (2.5...4).contains(seconds), seconds)
        let limit = Date().addingTimeInterval(3)
        while shrunk == nil && Date() < limit { stage.wait(0.02) }
        let kept = shrunk?.timeIntervalSince(closed) ?? 0
        check("the window keeps its size during the closing animation", (0.29...2).contains(kept), kept)
        check("the window ends up as small as the bar", window.frame.size == state.collapsedSize(hasMedia: false), window.frame)

        point(0)
        controller.expand()
        stage.wait(0.3)
        point(-500)
        seconds = secondsUntilClosed()
        check("next time it closes quickly again", seconds < 1, seconds)
    }

    /// Mixes, saves, picks and forgets colours on the colour page. The rows are 36 pt apart, with the first one 60 pt down.
    private static func colors() {
        var state = settings(.color, glass: true)
        state.themeChoice = .blue
        state.customColor = MixedColor(hue: 0.5, saturation: 0.5, brightness: 0.5)
        state.savedColors = SavedColors(stored: [])
        let stage = Stage(view(state), size: state.expandedSize)
        defer { stage.window.orderOut(nil) }
        func click(_ x: Double, _ y: Double) {
            stage.send(.leftMouseDown, CGPoint(x: x, y: y))
            stage.send(.leftMouseUp, CGPoint(x: x, y: y))
            stage.wait(0.1)
        }
        let theme = 60.0, hue = 96.0, saved = 168.0
        // The hue track is 504 pt long and starts at 96, so its knob travels from 103 to 593.
        stage.send(.leftMouseDown, CGPoint(x: 103 + 490 * 0.25, y: hue))
        check("the hue slider switches to the mixed colour", state.themeChoice == .custom && abs(state.customColor.hue - 0.25) < 0.002, state.customColor)
        stage.send(.leftMouseDragged, CGPoint(x: 103 + 490 * 0.75, y: hue))
        check("the colour changes while dragging", abs(state.customColor.hue - 0.75) < 0.002, state.customColor)
        stage.send(.leftMouseUp, CGPoint(x: 103 + 490 * 0.75, y: hue))
        let purple = state.customColor

        click(110, saved)
        check("the star saves the colour", state.savedColors.colors == [purple], state.savedColors)
        click(110, theme)
        check("a ready-made theme leaves both alone", state.themeChoice == .black && state.customColor == purple && state.savedColors.colors == [purple], state.themeChoice)
        click(110, saved)
        check("the star does nothing for ready-made themes", state.savedColors.colors == [purple], state.savedColors)
        state.customColor = MixedColor(hue: 0.1, saturation: 1, brightness: 1)
        stage.wait(0.1)
        click(144, saved)
        check("a saved colour can be picked again", state.themeChoice == .custom && state.customColor == purple, state.customColor)
        click(584, 26)
        check("reset keeps saved colours", state.themeChoice == .black && state.savedColors.colors == [purple], state.savedColors)
        state = NotchState(defaults: defaults)
        check("colours survive a restart", state.customColor == purple && state.savedColors.colors == [purple], state.savedColors)

        defaults.set("custom", forKey: "theme")
        defaults.set("oops", forKey: "customColor")
        defaults.set(["x", purple.rawValue], forKey: "savedColors")
        state = NotchState(defaults: defaults)
        check("damaged settings still open", state.themeChoice == .custom && state.customColor == NotchState.defaultCustomColor && state.savedColors.colors == [purple], state.customColor)
    }
}
#endif
