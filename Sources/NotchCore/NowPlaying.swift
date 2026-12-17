import Foundation

/// One line of JSON from the now-playing helper.
public struct NowPlayingUpdate: Decodable {
    public var active: Bool
    public var title: String?
    public var artist: String?
    public var bundleID: String?
    public var playing: Bool?
    public var duration: Double?
    public var elapsed: Double?
    public var timestamp: Double?
    public var rate: Double?
    public var artKey: String?
    /// Only present when the artwork is new.
    public var art: Data?

    public static func parse(_ line: Data) -> NowPlayingUpdate? {
        try? JSONDecoder().decode(NowPlayingUpdate.self, from: line)
    }
}

public struct NowPlaying: Equatable {
    public var title: String
    public var artist: String
    public var bundleID: String?
    public var isPlaying: Bool
    public var duration: Double
    public var elapsed: Double
    public var measuredAt: Date
    public var rate: Double
    public var artKey: String
    public var art: Data?

    /// Applies an update, keeping the cover while the track is the same.
    public static func applying(_ u: NowPlayingUpdate, to old: NowPlaying?, now: Date = Date()) -> NowPlaying? {
        guard u.active else { return nil }
        let key = u.artKey ?? ""
        let playing = u.playing ?? false
        let rate = u.rate ?? 1
        return NowPlaying(
            title: u.title ?? "", artist: u.artist ?? "", bundleID: u.bundleID,
            isPlaying: playing, duration: max(0, u.duration ?? 0), elapsed: max(0, u.elapsed ?? 0),
            measuredAt: u.timestamp.map(Date.init(timeIntervalSince1970:)) ?? now,
            rate: rate > 0 ? rate : 1, artKey: key,
            art: u.art ?? (old?.artKey == key ? old?.art : nil))
    }

    public func position(at now: Date = Date()) -> Double {
        let moved = isPlaying ? max(0, now.timeIntervalSince(measuredAt)) * rate : 0
        let position = elapsed + moved
        return duration > 0 ? min(position, duration) : position
    }
}
