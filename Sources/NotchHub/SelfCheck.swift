#if DEBUG
import AppKit
import NotchCore
import SwiftUI

/// `NotchHub --self-check <folder>` draws every screen to PNG and drops test files on the shelf.
/// Uses throwaway data and never touches the real history or shelf.
enum SelfCheck {
    static func run(output: URL) {
        let fm = FileManager.default
        try? fm.createDirectory(at: output, withIntermediateDirectories: true)
        let data = output.appendingPathComponent("data-\(UUID().uuidString)")
        let media = MediaService(), volume = VolumeService(), clipboard = ClipboardService(directory: data), shelf = ShelfService(directory: data), calendar = CalendarService()
        let state = NotchState()
        state.barHeight = 30

        func draw(_ name: String, size: CGSize) {
            let view = NSHostingView(rootView: NotchView(state: state, media: media, volume: volume, clipboard: clipboard, shelf: shelf, calendar: calendar)
                .background(Color(red: 0.35, green: 0.5, blue: 0.65)))
            view.appearance = NSAppearance(named: .darkAqua)
            let window = NSWindow(contentRect: NSRect(origin: .init(x: -5000, y: -5000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = view
            window.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(0.8))
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: output.appendingPathComponent(name + ".png"))
            window.orderOut(nil)
        }
        let big = CGSize(width: 680, height: 324)
        // Earlier choices on this Mac must not change the pictures.
        state.clarity = 0
        state.themeChoice = .black
        state.barWidth = NotchState.defaultBarWidth
        state.barScale = NotchState.defaultBarScale
        state.panelScale = 1

        volume.refresh()
        state.expanded = true
        Language.current = .thai
        state.side = .calendar
        calendar.preview(access: .notAsked)
        draw("empty-calendar-ask", size: big)
        calendar.preview(access: .denied)
        draw("empty-calendar-denied", size: big)
        state.side = .none
        draw("empty-plain", size: big)
        state.side = .clipboard
        draw("empty-clipboard", size: big)
        state.side = .calendar

        let art = NSImage(size: NSSize(width: 200, height: 200), flipped: false) { r in
            NSGradient(starting: .systemOrange, ending: .systemPink)!.draw(in: r, angle: 60)
            return true
        }
        let png = pngData(fromTIFF: art.tiffRepresentation!)!
        let line: [String: Any] = ["active": true, "playing": true, "title": "ชื่อเพลงทดสอบที่ยาวมากจนต้องตัดท้ายออกไปบ้าง", "artist": "ศิลปินทดสอบ",
                                   "duration": 245, "elapsed": 80, "rate": 1, "artKey": "x", "art": png.base64EncodedString()]
        let update = NowPlayingUpdate.parse(try! JSONSerialization.data(withJSONObject: line))!
        media.preview(NowPlaying.applying(update, to: nil))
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
        clipboard.history.addImage(png: png, from: "Preview", at: Date().addingTimeInterval(-900))
        clipboard.history.add(.files(["/System/Applications/Calculator.app", "/etc/hosts"]), from: "Finder")
        clipboard.history.add(.text("ข้อความภาษาไทย\nหลายบรรทัด"), from: "Notes")
        clipboard.refresh()
        state.side = .clipboard
        draw("clipboard", size: big)

        // Drops go through the same code as real ones, with a private pasteboard.
        let source = output.appendingPathComponent("source")
        try? fm.createDirectory(at: source, withIntermediateDirectories: true)
        let files = (1...3).map { source.appendingPathComponent("เอกสาร \($0).txt") }
        for f in files { try? Data("test".utf8).write(to: f) }
        let board = NSPasteboard.withUniqueName()
        board.clearContents()
        board.writeObjects(files as [NSURL])
        print("drop files:", ShelfService.accepts(board) && shelf.accept(board), shelf.items.count == 3)
        board.clearContents()
        board.setData(png, forType: .png)
        print("drop image data:", ShelfService.accepts(board) && shelf.accept(board), shelf.items.count == 4 && shelf.items[3].exists)
        board.clearContents()
        board.setString("text", forType: .string)
        print("rejects plain text:", !ShelfService.accepts(board))
        print("originals untouched:", files.allSatisfy { fm.fileExists(atPath: $0.path) })
        shelf.toggle(shelf.items[0].id)
        shelf.toggle(shelf.items[3].id)
        state.side = .calendar
        draw("shelf", size: big)
        state.dropTargeted = true
        draw("shelf-drop", size: big)
        state.dropTargeted = false
        state.showsSettings = true
        for page in SettingsPage.allCases {
            SettingsView.firstPage = page
            draw("settings-\(page)", size: big)
        }
        state.language = .english
        for page in SettingsPage.allCases {
            SettingsView.firstPage = page
            draw("en-settings-\(page)", size: big)
        }
        state.showsSettings = false
        draw("en-page", size: big)
        state.side = .clipboard
        draw("en-clipboard", size: big)
        state.side = .calendar
        shelf.remove(Set(shelf.items.map(\.id)))
        calendar.preview(access: .notAsked)
        draw("en-ask", size: big)
        state.language = .thai
        state.themeChoice = .cover
        state.showsSettings = false
        draw("theme-cover", size: big)
        state.panelScale = 1.6
        draw("panel-large", size: CGSize(width: 1076, height: 510))
        state.panelScale = 1
        state.expanded = false
        state.themeChoice = .blue
        state.barWidth = NotchState.barWidths.upperBound
        state.barScale = NotchState.barScales.upperBound
        draw("bar-large", size: CGSize(width: 450, height: 60))
        state.expanded = true
        state.panelScale = NotchState.panelScales.lowerBound
        draw("panel-small", size: big)
        state.showsSettings = true
        SettingsView.firstPage = .size
        draw("panel-small-settings", size: big)
        state.expanded = false
        state.panelScale = 1
        state.barWidth = NotchState.barWidths.lowerBound
        state.barScale = NotchState.barScales.lowerBound
        draw("bar-small", size: CGSize(width: 450, height: 60))
        let level = volume.volume
        volume.set(level)
        print("volume readable/settable:", volume.available, abs(volume.volume - level) < 0.02)
        print("clipboard access:", clipboard.access)
        try? fm.removeItem(at: data)
    }
}
#endif
