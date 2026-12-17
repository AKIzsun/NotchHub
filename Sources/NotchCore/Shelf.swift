import Foundation

public struct ShelfItem: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var path: String
    public var url: URL { URL(fileURLWithPath: path) }
    public var exists: Bool { FileManager.default.fileExists(atPath: path) }
}

/// Holds references to files. The files themselves stay where they are.
public final class Shelf {
    public private(set) var items: [ShelfItem] = []
    /// Files that only exist because they were dropped here, such as images from a web page.
    public let ownedDirectory: URL
    private let file: JSONFile<[ShelfItem]>

    public init(directory: URL) {
        ownedDirectory = directory.appendingPathComponent("ShelfFiles", isDirectory: true)
        makePrivateDirectory(ownedDirectory)
        file = JSONFile(url: directory.appendingPathComponent("shelf.json"))
        items = file.load() ?? []
    }

    public func add(_ urls: [URL]) {
        for url in urls {
            let path = url.standardizedFileURL.path
            guard !items.contains(where: { $0.path == path }) else { continue }
            items.append(ShelfItem(path: path))
        }
        file.save(items)
    }

    /// Takes items off the shelf. Original files are untouched; the shelf's own copies go to the Trash.
    public func remove(_ ids: Set<UUID>) {
        for item in items where ids.contains(item.id) && owns(item) && item.exists {
            try? FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
        }
        items.removeAll { ids.contains($0.id) }
        file.save(items)
    }

    /// After a drag out, forgets the items whose file was moved away.
    public func forgetMoved(_ ids: Set<UUID>) {
        let before = items.count
        items.removeAll { ids.contains($0.id) && !$0.exists }
        if items.count != before { file.save(items) }
    }

    public func owns(_ item: ShelfItem) -> Bool {
        item.path.hasPrefix(ownedDirectory.standardizedFileURL.path + "/")
    }

    /// A free file name inside the shelf's own folder.
    public func newFileURL(named name: String) -> URL {
        let safe = name.replacingOccurrences(of: "/", with: "-") as NSString
        let ext = safe.pathExtension
        var url = ownedDirectory.appendingPathComponent(safe as String)
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            let base = "\(safe.deletingPathExtension) \(n)"
            url = ownedDirectory.appendingPathComponent(ext.isEmpty ? base : "\(base).\(ext)")
            n += 1
        }
        return url
    }
}
