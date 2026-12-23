#if DEBUG
import AppKit
import NotchCore
import SwiftUI

/// `NotchHub --self-check <folder> [pages|settings|colors|drags|window]` draws the screens to PNG, drops test files on the shelf,
/// drags the sliders and opens and closes the window. Uses throwaway data and never touches the real history, shelf or settings.
enum SelfCheck {
    /// Kept in the output folder, because the usual place holds the real settings.
    private(set) static var defaults = UserDefaults.standard

    static func run(output: URL, part: String?) {
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let settings = output.appendingPathComponent("settings-\(UUID().uuidString)").path
        defaults = UserDefaults(suiteName: settings)!
        defer {
            defaults.removePersistentDomain(forName: settings)
            try? FileManager.default.removeItem(atPath: settings + ".plist")
        }
        if part == nil || part == "pages" { Pictures(output).pages() }
        if part == nil || part == "settings" { Pictures(output).settings() }
        if part == nil || part == "colors" { Pictures(output).colors() }
        if part == nil || part == "drags" { drags() }
        if part == nil || part == "window" { window() }
    }

    static func check(_ name: String, _ ok: Bool, _ detail: Any = "") { print(ok ? "ok  " : "FAIL", name, ok ? "" : "\(detail)") }
}

private final class Pictures {
    private let output, data: URL
    private let media = MediaService(), volume = VolumeService(), calendar = CalendarService()
    private let clipboard: ClipboardService, shelf: ShelfService
    private let state = NotchState(defaults: SelfCheck.defaults)
    private let big = CGSize(width: 680, height: 324)

    init(_ output: URL) {
        self.output = output
        data = output.appendingPathComponent("data-\(UUID().uuidString)")
        clipboard = ClipboardService(directory: data)
        shelf = ShelfService(directory: data)
        // Earlier choices on this Mac must not change the pictures.
        state.barHeight = 30
        state.clarity = 0
        state.clearGlass = false
        state.themeChoice = .black
        state.customColor = NotchState.defaultCustomColor
        state.savedColors = SavedColors(stored: [])
        state.barWidth = NotchState.defaultBarWidth
        state.barScale = NotchState.defaultBarScale
        state.panelScale = 1
        state.language = .thai
        state.side = .calendar
        state.expanded = true
        volume.refresh()
    }
    deinit { try? FileManager.default.removeItem(at: data) }

    private func draw(_ name: String, size: CGSize, wait: Double = 0.25) {
        draw(name, NotchView(state: state, media: media, volume: volume, clipboard: clipboard, shelf: shelf, calendar: calendar)
            .background(Color(red: 0.35, green: 0.5, blue: 0.65)), size: size, wait: wait)
    }

    private func draw<Content: View>(_ name: String, _ content: Content, size: CGSize, wait: Double = 0.25) {
        let view = NSHostingView(rootView: content)
        view.appearance = NSAppearance(named: .darkAqua)
        let window = NSWindow(contentRect: NSRect(origin: .init(x: -5000, y: -5000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: output.appendingPathComponent(name + ".png"))
        window.orderOut(nil)
    }

    private lazy var art: Data = {
        let image = NSImage(size: NSSize(width: 200, height: 200), flipped: false) { r in
            NSGradient(starting: .systemOrange, ending: .systemPink)!.draw(in: r, angle: 60)
            return true
        }
        return pngData(fromTIFF: image.tiffRepresentation!)!
    }()

    private func play() {
        let line: [String: Any] = ["active": true, "playing": true, "title": "ชื่อเพลงทดสอบที่ยาวมากจนต้องตัดท้ายออกไปบ้าง", "artist": "ศิลปินทดสอบ",
                                   "duration": 245, "elapsed": 80, "rate": 1, "artKey": "x", "art": art.base64EncodedString()]
        let update = NowPlayingUpdate.parse(try! JSONSerialization.data(withJSONObject: line))!
        media.preview(NowPlaying.applying(update, to: nil))
    }

    // MARK: Music, files, calendar and clipboard

    func pages() {
        calendar.preview(access: .notAsked)
        draw("empty-calendar-ask", size: big)
        calendar.preview(access: .denied)
        draw("empty-calendar-denied", size: big)
        state.side = .none
        draw("empty-plain", size: big)
        state.side = .clipboard
        draw("empty-clipboard", size: big)
        state.side = .calendar

        play()
        state.expanded = false
        draw("collapsed", size: CGSize(width: 240, height: 44))
        state.expanded = true
        calendar.preview(access: .allowed, accounts: [.init(id: "1", name: "iCloud", online: false)])
        draw("calendar-no-google", size: big)
        let today = Calendar.current.startOfDay(for: Date())
        func time(_ day: Double, _ hour: Double) -> Date { today.addingTimeInterval((day * 24 + hour) * 3600) }
        calendar.preview(access: .allowed, accounts: [.init(id: "2", name: "Google", online: true), .init(id: "1", name: "iCloud", online: false)], events: [
            AgendaEvent(id: "a", title: "วันหยุดทดสอบ", start: today, end: time(1, 0), isAllDay: true, color: [0.4, 0.8, 0.5]),
            AgendaEvent(id: "b", title: "ประชุมทีมที่ชื่อยาวมากจนต้องตัดท้ายออก", start: time(0, 9.5), end: time(0, 10.5), isAllDay: false, place: "ห้อง 4", color: [0.3, 0.6, 1]),
            AgendaEvent(id: "c", title: "เดินทาง", start: time(0, 22), end: time(1, 2), isAllDay: false, color: [1, 0.6, 0.3]),
            AgendaEvent(id: "d", title: "หมอฟัน", start: time(-1, 13), end: time(-1, 14), isAllDay: false, color: [1, 0.4, 0.5]),
        ])
        draw("page", size: big)

        clipboard.history.add(.text("https://example.com/some/long/path"), from: "Safari", at: Date().addingTimeInterval(-3000))
        clipboard.history.addImage(png: art, from: "Preview", at: Date().addingTimeInterval(-900))
        clipboard.history.add(.files(["/System/Applications/Calculator.app", "/etc/hosts"]), from: "Finder")
        clipboard.history.add(.text("ข้อความภาษาไทย\nหลายบรรทัด"), from: "Notes")
        clipboard.refresh()
        state.side = .clipboard
        draw("clipboard", size: big, wait: 0.8)
        dropFiles()
        state.side = .calendar
        draw("shelf", size: big, wait: 0.8)
        state.dropTargeted = true
        draw("shelf-drop", size: big, wait: 0.8)
        state.dropTargeted = false

        state.language = .english
        draw("en-page", size: big, wait: 0.8)
        state.side = .clipboard
        draw("en-clipboard", size: big, wait: 0.8)
        state.side = .calendar
        shelf.remove(Set(shelf.items.map(\.id)))
        calendar.preview(access: .notAsked)
        draw("en-ask", size: big)
        state.language = .thai
        state.themeChoice = .cover
        draw("theme-cover", size: big)
        state.panelScale = 1.6
        draw("panel-large", size: CGSize(width: 1076, height: 510))
        state.panelScale = 1
        state.expanded = false
        state.themeChoice = .blue
        state.barWidth = NotchState.barWidths.upperBound
        state.barScale = NotchState.barScales.upperBound
        draw("bar-large", size: CGSize(width: 450, height: 60))
        state.barWidth = NotchState.barWidths.lowerBound
        state.barScale = NotchState.barScales.lowerBound
        draw("bar-small", size: CGSize(width: 450, height: 60))
        state.expanded = true
        state.panelScale = NotchState.panelScales.lowerBound
        draw("panel-small", size: big)

        let level = volume.volume
        volume.set(level)
        print("volume readable/settable:", volume.available, abs(volume.volume - level) < 0.02)
        print("clipboard access:", clipboard.access)
    }

    /// Drops go through the same code as real ones, with a private pasteboard.
    private func dropFiles() {
        let fm = FileManager.default, source = output.appendingPathComponent("source")
        try? fm.createDirectory(at: source, withIntermediateDirectories: true)
        let files = (1...3).map { source.appendingPathComponent("เอกสาร \($0).txt") }
        for f in files { try? Data("test".utf8).write(to: f) }
        let board = NSPasteboard.withUniqueName()
        board.clearContents()
        board.writeObjects(files as [NSURL])
        print("drop files:", ShelfService.accepts(board) && shelf.accept(board), shelf.items.count == 3)
        board.clearContents()
        board.setData(art, forType: .png)
        print("drop image data:", ShelfService.accepts(board) && shelf.accept(board), shelf.items.count == 4 && shelf.items[3].exists)
        board.clearContents()
        board.setString("text", forType: .string)
        print("rejects plain text:", !ShelfService.accepts(board))
        print("originals untouched:", files.allSatisfy { fm.fileExists(atPath: $0.path) })
        shelf.toggle(shelf.items[0].id)
        shelf.toggle(shelf.items[3].id)
    }

    // MARK: Settings

    func settings() {
        calendar.preview(access: .allowed, accounts: [.init(id: "2", name: "Google", online: true), .init(id: "1", name: "iCloud", online: false)])
        state.showsSettings = true
        for language in Language.allCases {
            state.language = language
            for page in SettingsPage.allCases {
                SettingsView.firstPage = page
                draw("\(language.rawValue)-settings-\(page)", size: big)
            }
        }

        // What sliders look like on nearly clear glass, over light and dark. The glass itself cannot be pictured.
        for (name, background) in [("light", Color.white), ("dark", Color(white: 0.08))] {
            draw("sliders-\(name)", VStack(spacing: 14) {
                ForEach([ThemeChoice.black, .blue]) { choice in
                    HStack(spacing: 14) { ForEach([0, 0.5, 1], id: \.self) { BarSlider(value: $0, label: "", valueText: "") { _ in } } }
                        .environment(\.theme, choice.theme(cover: nil, custom: NotchState.defaultCustomColor))
                }
            }.padding(16).compositingGroup().shadow(color: .black.opacity(0.48), radius: 2, y: 0.5).background(background), size: CGSize(width: 420, height: 90))
        }

        // A camera notch moves the page down. One that is too tall would slide up behind the notch.
        state.cameraWidth = 200
        state.barHeight = 39
        for language in Language.allCases {
            state.language = language
            for page in SettingsPage.allCases {
                SettingsView.firstPage = page
                let view = NSHostingView(rootView: SettingsView(state: state, media: media, spotify: media.spotify, calendar: calendar)
                    .frame(width: 578).environment(\._accessibilityReduceTransparency, true))
                let room = state.expandedSize.height - state.barHeight - 4 - 16
                SelfCheck.check("\(language.rawValue) \(page) fits below a camera notch", view.fittingSize.height <= room, "\(view.fittingSize.height) > \(room)")
            }
            SettingsView.firstPage = .color
            draw("\(language.rawValue)-camera-solid", NotchView(state: state, media: media, volume: volume, clipboard: clipboard, shelf: shelf, calendar: calendar)
                .environment(\._accessibilityReduceTransparency, true), size: big)
        }
        state.cameraWidth = 0
        state.barHeight = 30

        // A thin bar, to see that its preview has the right outline.
        state.clarity = 0
        state.barWidth = 50
        state.barScale = 0.134
        SettingsView.firstPage = .size
        draw("thin-bar-size", size: big)
    }

    // MARK: Mixed colours

    func colors() {
        // As many saved colours as fit.
        SettingsView.firstPage = .color
        state.showsSettings = true
        state.language = .english
        state.savedColors = SavedColors(stored: (0..<20).map { MixedColor(hue: Double($0) / 12, saturation: 0.9, brightness: 0.8).rawValue })
        state.themeChoice = .custom
        for (name, color) in [("red", MixedColor(hue: 0, saturation: 1, brightness: 1)), ("yellow", MixedColor(hue: 0.15, saturation: 0.9, brightness: 1)),
                              ("blue", MixedColor(hue: 0.62, saturation: 0.9, brightness: 1)), ("grey", MixedColor(hue: 0, saturation: 0, brightness: 1)),
                              ("favourite", state.savedColors.colors[9])] {
            state.customColor = color
            draw("mixed-\(name)", size: big)
        }
        state.language = .thai
        draw("mixed-th", size: big)
        state.showsSettings = false
        play()
        draw("mixed-page", size: big)
        state.showsSettings = true
        // The smallest panel holds the same rows, drawn smaller.
        state.panelScale = NotchState.panelScales.lowerBound
        for page in [SettingsPage.color, .size] {
            SettingsView.firstPage = page
            draw("small-settings-\(page)", size: big)
        }
    }
}
#endif
