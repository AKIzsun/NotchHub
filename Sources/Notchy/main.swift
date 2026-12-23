import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: NotchController?
    private let media = MediaService()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The folder keeps the app's old name, so the history and the shelf survive the rename.
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NotchHub", isDirectory: true)
        let clipboard = ClipboardService(directory: support)
        let calendar = CalendarService()
        controller = NotchController(media: media, volume: VolumeService(), clipboard: clipboard, shelf: ShelfService(directory: support), calendar: calendar)
        media.start()
        clipboard.start()
        calendar.start()
    }

    func applicationWillTerminate(_ notification: Notification) { media.stop() }
}

let app = NSApplication.shared
#if DEBUG
if let i = CommandLine.arguments.firstIndex(of: "--self-check") {
    SelfCheck.run(output: URL(fileURLWithPath: CommandLine.arguments[i + 1]), part: CommandLine.arguments.dropFirst(i + 2).first)
    exit(0)
}
#endif
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
