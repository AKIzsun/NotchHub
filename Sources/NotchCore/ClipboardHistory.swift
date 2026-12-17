import CryptoKit
import Foundation

public struct ClipItem: Codable, Identifiable, Equatable {
    public enum Content: Codable, Equatable {
        case text(String)
        case image(fileName: String)
        case files([String])
    }
    public var id = UUID()
    public var date: Date
    public var content: Content
    public var sourceApp: String?
}

public final class ClipboardHistory {
    public static let retentionChoices = [1, 2, 4, 8, 16, 30]
    static let maxItems = 1000

    public private(set) var items: [ClipItem] = []
    public var retentionHours: Int
    public let imageDirectory: URL
    private let file: JSONFile<[ClipItem]>

    public init(directory: URL, retentionHours: Int) {
        self.retentionHours = retentionHours
        imageDirectory = directory.appendingPathComponent("ClipboardImages", isDirectory: true)
        makePrivateDirectory(imageDirectory)
        file = JSONFile(url: directory.appendingPathComponent("clipboard.json"))
        items = file.load() ?? []
    }

    /// Adds content to the top. Copying the same thing again only refreshes its time.
    public func add(_ content: ClipItem.Content, from app: String?, at now: Date = Date()) {
        items.removeAll { $0.content == content }
        items.insert(ClipItem(date: now, content: content, sourceApp: app), at: 0)
        if items.count > Self.maxItems { drop { _, index in index >= Self.maxItems } }
        file.save(items)
    }

    public func addImage(png: Data, from app: String?, at now: Date = Date()) {
        let name = SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined() + ".png"
        let url = imageDirectory.appendingPathComponent(name)
        if !FileManager.default.fileExists(atPath: url.path) {
            do { try png.write(to: url, options: .atomic) } catch { return }
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        }
        add(.image(fileName: name), from: app, at: now)
    }

    public func visible(at now: Date = Date()) -> [ClipItem] {
        items.filter { !isExpired($0, at: now) }
    }

    /// Deletes everything older than the chosen window.
    public func prune(at now: Date = Date()) {
        let before = items.count
        drop { item, _ in self.isExpired(item, at: now) }
        if items.count != before { file.save(items) }
    }

    public func remove(_ id: UUID) {
        drop { item, _ in item.id == id }
        file.save(items)
    }

    public func removeAll() {
        drop { _, _ in true }
        file.save(items)
    }

    private func isExpired(_ item: ClipItem, at now: Date) -> Bool {
        now.timeIntervalSince(item.date) > Double(retentionHours) * 3600
    }

    private func drop(_ shouldDrop: (ClipItem, Int) -> Bool) {
        var kept: [ClipItem] = []
        for (index, item) in items.enumerated() {
            if shouldDrop(item, index) {
                if case .image(let name) = item.content {
                    try? FileManager.default.removeItem(at: imageDirectory.appendingPathComponent(name))
                }
            } else {
                kept.append(item)
            }
        }
        items = kept
    }
}
