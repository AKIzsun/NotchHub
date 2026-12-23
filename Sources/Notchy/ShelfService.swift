import AppKit
import NotchCore
import QuickLookThumbnailing

/// The file shelf, plus dragging files in and out of it.
final class ShelfService: NSObject, ObservableObject, NSDraggingSource {
    @Published private(set) var items: [ShelfItem] = []
    @Published var selection: Set<UUID> = []
    @Published private(set) var thumbnails: [UUID: NSImage] = [:]
    @Published private(set) var message: String?
    private(set) var isDraggingOut = false

    private let shelf: Shelf
    private var draggedIDs: Set<UUID> = []
    /// Keeps the drag's view alive when the panel closes before the drop.
    private var dragView: NSView?
    private let promiseQueue = OperationQueue()

    init(directory: URL) {
        shelf = Shelf(directory: directory)
        super.init()
        refresh()
    }

    func refresh() {
        items = shelf.items
        selection.formIntersection(items.map(\.id))
        for item in items where thumbnails[item.id] == nil { loadThumbnail(item) }
    }

    func remove(_ ids: Set<UUID>) { shelf.remove(ids); refresh() }

    func toggle(_ id: UUID) {
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
    }

    func toggleAll() { selection = selection.count == items.count ? [] : Set(items.map(\.id)) }

    private func loadThumbnail(_ item: ShelfItem) {
        thumbnails[item.id] = NSWorkspace.shared.icon(forFile: item.path)
        let request = QLThumbnailGenerator.Request(fileAt: item.url, size: CGSize(width: 64, height: 64),
                                                   scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] result, _ in
            guard let image = result?.nsImage else { return }
            DispatchQueue.main.async { self?.thumbnails[item.id] = image }
        }
    }

    // MARK: Dragging in

    static let acceptedTypes: [NSPasteboard.PasteboardType] =
        [.fileURL, .png, .tiff] + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }

    static func accepts(_ pasteboard: NSPasteboard) -> Bool {
        pasteboard.availableType(from: acceptedTypes) != nil
    }

    func accept(_ pasteboard: NSPasteboard) -> Bool {
        message = nil
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            shelf.add(urls.compactMap(keepIfTemporary))
            refresh()
            return true
        }
        // Read image data now: the pasteboard is gone by the time a promise fails.
        let image = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff).flatMap(pngData(fromTIFF:))
        if let promises = pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver],
           !promises.isEmpty {
            receive(promises, fallback: image)
            return true
        }
        return image.map(addImage) ?? false
    }

    private func receive(_ promises: [NSFilePromiseReceiver], fallback: Data?) {
        let folder = shelf.ownedDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for promise in promises {
            promise.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: promiseQueue) { [weak self] url, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if error == nil {
                        self.shelf.add([url])
                        self.refresh()
                    } else if !(fallback.map(self.addImage) ?? false) {
                        self.message = L("รับไฟล์นี้ไม่สำเร็จ ลองบันทึกลงเครื่องก่อนแล้วลากมาใหม่", "Could not receive this file. Save it first, then drag it here.")
                    }
                }
            }
        }
    }

    private func addImage(_ png: Data) -> Bool {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let url = shelf.newFileURL(named: "Image \(format.string(from: Date())).png")
        do { try png.write(to: url) } catch {
            message = L("บันทึกรูปไม่สำเร็จ", "Could not save the image")
            return false
        }
        shelf.add([url])
        refresh()
        return true
    }

    /// Temporary files can vanish at any time, so the shelf keeps its own copy of those.
    private func keepIfTemporary(_ url: URL) -> URL? {
        let path = url.resolvingSymlinksInPath().path
        guard ["/private/var/folders/", "/var/folders/", "/private/tmp/", "/tmp/"].contains(where: path.hasPrefix) else { return url }
        let copy = shelf.newFileURL(named: url.lastPathComponent)
        do {
            try FileManager.default.copyItem(at: url, to: copy)
            return copy
        } catch { return url }
    }

    // MARK: Dragging out

    func beginDrag(of id: UUID, from view: NSView, event: NSEvent) {
        let ids = selection.contains(id) ? selection : [id]
        let dragged = items.filter { ids.contains($0.id) && $0.exists }
        guard !dragged.isEmpty else { return }
        let origin = view.convert(event.locationInWindow, from: nil)
        let draggingItems = dragged.enumerated().map { index, item in
            let draggingItem = NSDraggingItem(pasteboardWriter: item.url as NSURL)
            let image = thumbnails[item.id] ?? NSWorkspace.shared.icon(forFile: item.path)
            let offset = CGFloat(min(index, 5)) * 5
            draggingItem.setDraggingFrame(NSRect(x: origin.x - 24 + offset, y: origin.y - 24 - offset, width: 48, height: 48),
                                          contents: image)
            return draggingItem
        }
        draggedIDs = Set(dragged.map(\.id))
        isDraggingOut = true
        dragView = view
        view.beginDraggingSession(with: draggingItems, event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.move, .copy, .generic] : []
    }

    /// The receiving app does the move or copy. Big moves finish late, so look more than once.
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        isDraggingOut = false
        dragView = nil
        guard operation != [] else { return }
        let ids = draggedIDs
        for delay in [0.2, 1, 3, 10] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.shelf.forgetMoved(ids)
                self?.refresh()
            }
        }
    }
}
