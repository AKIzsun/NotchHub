import AppKit
import NotchCore
import SwiftUI

/// What the column on the right shows. Music and files always stay on the page.
enum Side: String { case calendar, clipboard, none }

/// Shared state of the notch window.
final class NotchState: ObservableObject {
    @Published var expanded = false
    @Published var side: Side { didSet { defaults.set(side.rawValue, forKey: "side") } }
    @Published var showsSettings = false
    @Published var dropTargeted = false
    @Published var hiddenForFullScreen = false
    @Published var barHeight: CGFloat = 24
    /// Width of a real camera notch, or 0.
    @Published var cameraWidth: CGFloat = 0
    /// 0 is solid black, 1 is the most see-through.
    @Published var clarity: Double { didSet { defaults.set(clarity, forKey: "clarity") } }
    /// Clear glass shows what is behind it sharply; frosted glass blurs it.
    @Published var clearGlass: Bool { didSet { defaults.set(clearGlass, forKey: "clearGlass") } }

    @Published var themeChoice: ThemeChoice { didSet { defaults.set(themeChoice.rawValue, forKey: "theme") } }
    /// The colour mixed with the sliders. In use while the theme is `.custom`, and kept when it is not.
    @Published var customColor: MixedColor { didSet { defaults.set(customColor.rawValue, forKey: "customColor") } }
    @Published var savedColors: SavedColors { didSet { defaults.set(savedColors.stored, forKey: "savedColors") } }
    @Published var language = Language.current {
        // Before the change is announced, so the redraw already uses the new language.
        willSet { Language.current = newValue }
        didSet { defaults.set(language.rawValue, forKey: "language") }
    }
    /// Width of the closed bar while nothing plays, in points.
    @Published var barWidth: Double { didSet { defaults.set(barWidth, forKey: "barWidth") } }
    /// Height of the closed bar, relative to the menu bar.
    @Published var barScale: Double { didSet { defaults.set(barScale, forKey: "barScale") } }
    /// Size of the open panel, relative to its smallest size.
    @Published var panelScale: Double { didSet { defaults.set(panelScale, forKey: "panelScale") } }

    static let defaultClarity = 0.5
    static let defaultCustomColor = MixedColor(hue: 0.48, saturation: 0.8, brightness: 0.6)
    static let barWidths = 24.0...340.0, defaultBarWidth = 60.0
    static let barScales = 0.1...1.6, defaultBarScale = 0.5
    static let panelScales = 0.75...1.6

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func number(_ key: String, _ range: ClosedRange<Double>, _ fallback: Double) -> Double {
            min(max(defaults.object(forKey: key) as? Double ?? fallback, range.lowerBound), range.upperBound)
        }
        clarity = number("clarity", 0...1, Self.defaultClarity)
        clearGlass = defaults.bool(forKey: "clearGlass")
        themeChoice = defaults.string(forKey: "theme").flatMap(ThemeChoice.init(rawValue:)) ?? .black
        customColor = defaults.string(forKey: "customColor").flatMap(MixedColor.init(rawValue:)) ?? Self.defaultCustomColor
        savedColors = SavedColors(stored: defaults.stringArray(forKey: "savedColors") ?? [])
        side = defaults.string(forKey: "side").flatMap(Side.init(rawValue:)) ?? .calendar
        barWidth = number("barWidth", Self.barWidths, Self.defaultBarWidth)
        barScale = number("barScale", Self.barScales, Self.defaultBarScale)
        panelScale = number("panelScale", Self.panelScales, 1)
    }

    /// The theme in use. `cover` is the one made from the music's cover.
    func theme(cover: Theme?) -> Theme { themeChoice.theme(cover: cover, custom: customColor) }

    /// True while the open size is being dragged.
    @Published var resizing = false
    /// How far right of the screen's middle the pointer is.
    var pointerOffset: () -> Double = { 0 }

    var expandedSize: CGSize { Self.expandedSize(at: panelScale) }
    private static let panelWidth = 660.0
    private static func expandedSize(at scale: Double) -> CGSize { CGSize(width: (panelWidth * scale).rounded(), height: (310 * scale).rounded()) }

    /// While the open size is dragged the window stays at its largest and only the panel in it changes, which keeps it steady.
    func windowSize(hasMedia: Bool) -> CGSize {
        resizing ? Self.expandedSize(at: Self.panelScales.upperBound) : expanded ? expandedSize : collapsedSize(hasMedia: hasMedia)
    }

    /// The open size that keeps the knob under the pointer, for a slider this far from the panel's edges.
    /// Uses the pointer's place on the screen: its place in the window is out of date while the window changes.
    func panelScale(left: Double, right: Double, grab: Double) -> Double {
        PanelTrack(panelWidth: Self.panelWidth, left: left, right: right, knob: BarSlider.knob, scales: Self.panelScales)
            .scale(pointer: pointerOffset(), grab: grab)
    }

    func collapsedSize(hasMedia: Bool) -> CGSize {
        if hiddenForFullScreen { return CGSize(width: max(cameraWidth, 180), height: 3) }
        let height = (barHeight * barScale).rounded()
        if cameraWidth > 0 {
            // The bar can grow around a camera notch but never get smaller than it.
            let extra = max(0, barWidth - Self.defaultBarWidth)
            return CGSize(width: cameraWidth + 16 + extra + (hasMedia ? 72 : 0), height: max(height, barHeight))
        }
        // Too thin for a cover: stay a plain strip.
        let extra = hasMedia && height >= Self.minimumContentHeight ? min(max(barWidth * 0.7, 36), 90) : 0
        return CGSize(width: (barWidth + extra).rounded(), height: max(height, 3))
    }
    static let minimumContentHeight: CGFloat = 13
}

final class NotchPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isMovable = false
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        appearance = NSAppearance(named: .darkAqua)
    }
    override var canBecomeKey: Bool { false }
    // Without this, macOS pushes the window below the menu bar.
    override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }
}

/// Lets the first click work although the app is never active.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Root view: notices the pointer and accepts dropped files.
final class NotchContainerView: NSView {
    var onEnter: () -> Void = {}
    var onDragEnter: () -> Void = {}
    var setTargeted: (Bool) -> Void = { _ in }
    weak var shelf: ShelfService?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes(ShelfService.acceptedTypes)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func mouseEntered(with event: NSEvent) { onEnter() }

    private func operation(_ info: NSDraggingInfo) -> NSDragOperation {
        guard !(info.draggingSource is ShelfService), ShelfService.accepts(info.draggingPasteboard) else { return [] }
        return info.draggingSourceOperationMask.contains(.copy) ? .copy : info.draggingSourceOperationMask.intersection([.generic, .link])
    }
    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
        let op = operation(info)
        if op != [] { onDragEnter(); setTargeted(true) }
        return op
    }
    override func draggingUpdated(_ info: NSDraggingInfo) -> NSDragOperation { operation(info) }
    override func draggingExited(_ info: NSDraggingInfo?) { setTargeted(false) }
    override func draggingEnded(_ info: NSDraggingInfo) { setTargeted(false) }
    override func performDragOperation(_ info: NSDraggingInfo) -> Bool { shelf?.accept(info.draggingPasteboard) ?? false }
}

final class NotchController {
    let state: NotchState
    private let pointer: () -> NSPoint
    private let media: MediaService
    private let volume: VolumeService
    private let clipboard: ClipboardService
    private let shelf: ShelfService
    private let calendar: CalendarService
    private let panel = NotchPanel()
    private var watchTimer: Timer?
    private var leaving = LeaveTimer()
    private var menuOpen = false
    private var idleDragCount = NSPasteboard(name: .drag).changeCount
    private var monitors: [Any] = []
    private var observers: [Any] = []

    init(state: NotchState = NotchState(), media: MediaService, volume: VolumeService, clipboard: ClipboardService, shelf: ShelfService,
         calendar: CalendarService, pointer: @escaping () -> NSPoint = { NSEvent.mouseLocation }) {
        self.state = state
        self.pointer = pointer
        self.media = media
        self.volume = volume
        self.clipboard = clipboard
        self.shelf = shelf
        self.calendar = calendar

        let container = NotchContainerView(frame: .zero)
        container.shelf = shelf
        container.onEnter = { [weak self] in self?.pointerEntered() }
        container.onDragEnter = { [weak self] in self?.expand() }
        container.setTargeted = { [weak self] in self?.state.dropTargeted = $0 }
        let host = FirstMouseHostingView(rootView: NotchView(state: state, media: media, volume: volume, clipboard: clipboard, shelf: shelf, calendar: calendar))
        host.sizingOptions = []
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        panel.contentView = container
        state.pointerOffset = { [weak self] in pointer().x - (self?.screen?.frame.midX ?? 0) }

        place()
        panel.orderFrontRegardless()
        watchEnvironment()
    }

    // MARK: Placement

    private var screen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.screens.first
    }

    private func place() {
        guard let screen else { return }
        let camera = screen.safeAreaInsets.top > 0
            ? screen.frame.width - (screen.auxiliaryTopLeftArea?.width ?? 0) - (screen.auxiliaryTopRightArea?.width ?? 0) : 0
        // The gap above visibleFrame is the real menu bar height; it is 0 while the menu bar hides itself.
        let gap = screen.frame.maxY - screen.visibleFrame.maxY
        let bar = max(screen.safeAreaInsets.top, gap, NSStatusBar.system.thickness)
        if state.cameraWidth != camera { state.cameraWidth = camera }
        if state.barHeight != bar { state.barHeight = bar }
        let size = state.windowSize(hasMedia: media.current != nil)
        let frame = NSRect(x: (screen.frame.midX - size.width / 2).rounded(), y: screen.frame.maxY - size.height,
                           width: size.width, height: size.height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    // MARK: Expanding

    private func pointerEntered() {
        guard !state.expanded else { return }
        // A short wait, so passing through on the way to a menu does not open it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, !self.state.expanded, NSEvent.pressedMouseButtons == 0,
                  self.contains(self.pointer(), margin: 0) else { return }
            self.expand()
        }
    }

    private func contains(_ point: NSPoint, margin: CGFloat) -> Bool {
        // The top pixel row reports y == maxY, which NSRect.contains excludes.
        let f = panel.frame.insetBy(dx: -margin, dy: -margin)
        return point.x >= f.minX && point.x <= f.maxX && point.y >= f.minY && point.y <= f.maxY + 1
    }

    /// Always opens on the page itself, which is also where dragged files land.
    func expand() {
        state.showsSettings = false
        guard !state.expanded else { return }
        calendar.open()
        volume.refresh()
        clipboard.updateAccess()
        clipboard.refresh()
        shelf.refresh()
        media.spotify.refresh()
        leaving = LeaveTimer()
        state.expanded = true
        place()
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.watchPointer() }
        RunLoop.main.add(timer, forMode: .common)
        watchTimer = timer
    }

    private func watchPointer() {
        volume.refresh()
        media.spotify.refreshIfStale()
        if menuOpen || contains(pointer(), margin: 10) { leaving.inside(); return }
        // Keep it open while a slider is held, but not while a file is being dragged away.
        if NSEvent.pressedMouseButtons != 0 && !shelf.isDraggingOut && !fileDragActive { return }
        if leaving.outside(at: Date()) { collapse() }
    }

    private func collapse() {
        watchTimer?.invalidate()
        watchTimer = nil
        state.expanded = false
        state.resizing = false
        state.dropTargeted = false
        clipboard.prune()
        // Shrink the window only after the closing animation.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.place() }
    }

    // MARK: Environment

    /// True while anything draggable (not a plain mouse drag) is in flight.
    private var fileDragActive: Bool {
        let drag = NSPasteboard(name: .drag)
        return drag.changeCount != idleDragCount && ShelfService.accepts(drag)
    }

    private func watchEnvironment() {
        // Mouse-only global monitors need no Accessibility permission.
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged, handler: { [weak self] _ in self?.mouseDragged() }) { monitors.append(m) }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp, .leftMouseDown], handler: { [weak self] _ in
            self?.idleDragCount = NSPasteboard(name: .drag).changeCount
        }) { monitors.append(m) }

        let center = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        func on(_ c: NotificationCenter, _ name: Notification.Name, _ action: @escaping () -> Void) {
            observers.append(c.addObserver(forName: name, object: nil, queue: .main) { _ in action() })
        }
        on(center, NSApplication.didChangeScreenParametersNotification) { [weak self] in self?.place() }
        on(center, NSMenu.didBeginTrackingNotification) { [weak self] in self?.menuOpen = true }
        on(center, NSMenu.didEndTrackingNotification) { [weak self] in self?.menuOpen = false }
        on(workspace, NSWorkspace.activeSpaceDidChangeNotification) { [weak self] in self?.checkFullScreen() }
        on(workspace, NSWorkspace.didActivateApplicationNotification) { [weak self] in self?.checkFullScreen() }

        // The collapsed width depends on whether something is playing.
        observers.append(media.$current.map { $0 != nil }.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { if self?.state.expanded == false { self?.place() } }
        })
        observers.append(state.$panelScale.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.place() } })
        observers.append(state.$resizing.removeDuplicates().dropFirst().sink { [weak self] resizing in
            DispatchQueue.main.async {
                self?.place()
                if !resizing { self?.leaving.panelMovedAway() }
            }
        })
        let prune = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            if self?.state.expanded == false { self?.clipboard.prune() }
        }
        RunLoop.main.add(prune, forMode: .common)
        checkFullScreen()
    }

    private func mouseDragged() {
        guard !state.expanded, !shelf.isDraggingOut, let screen else { return }
        let p = pointer()
        guard abs(p.x - screen.frame.midX) < 260, p.y > screen.frame.maxY - 130, p.y <= screen.frame.maxY + 1,
              fileDragActive else { return }
        expand()
    }

    /// Over a full-screen app only a thin strip stays, so it does not cover the video.
    private func checkFullScreen() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, let screen = self.screen else { return }
            let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
            let main = NSWorkspace.shared.frontmostApplication?.processIdentifier
            let full = windows.contains { w in
                guard w[kCGWindowLayer as String] as? Int == 0, w[kCGWindowOwnerPID as String] as? pid_t == main,
                      let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b) else { return false }
                return r.size == screen.frame.size
            }
            if self.state.hiddenForFullScreen != full {
                self.state.hiddenForFullScreen = full
                if !self.state.expanded { self.place() }
            }
        }
    }
}
