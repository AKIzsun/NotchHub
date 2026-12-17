import Foundation

/// What the Spotify app reports about itself through AppleScript.
public struct SpotifyState: Equatable {
    public var isPlaying: Bool
    public var position: Double
    public var duration: Double
    public var shuffling: Bool
    public var repeating: Bool
    public var trackID: String
    public var title: String
    public var artist: String
    public var artworkURL: URL?

    public static let bundleID = "com.spotify.client"

    /// Never launches Spotify: it answers "off" when the app is closed.
    /// Times are whole milliseconds, because decimals are written differently in each language.
    public static let script = """
        if application "Spotify" is not running then return "off"
        tell application "Spotify"
            set s to player state as text
            if s is "stopped" then return "stopped"
            set t to current track
            set art to ""
            try
                set art to artwork url of t
            end try
            set p to (round (player position * 1000)) as text
            return s & linefeed & p & linefeed & (duration of t as text) & linefeed & (shuffling as text) & linefeed & (repeating as text) & linefeed & (id of t) & linefeed & art & linefeed & (artist of t) & linefeed & (name of t)
        end tell
        """

    public static func parse(_ output: String) -> SpotifyState? {
        let f = output.trimmingCharacters(in: .newlines).split(separator: "\n", maxSplits: 8, omittingEmptySubsequences: false).map(String.init)
        guard f.count == 9, let position = Double(f[1]), let duration = Double(f[2]) else { return nil }
        return SpotifyState(isPlaying: f[0] == "playing", position: position / 1000, duration: duration / 1000,
                            shuffling: f[3] == "true", repeating: f[4] == "true", trackID: f[5],
                            title: f[8], artist: f[7], artworkURL: trustedArtwork(f[6]))
    }

    /// Covers are only fetched over HTTPS from Spotify's own image servers.
    static func trustedArtwork(_ text: String) -> URL? {
        guard var parts = URLComponents(string: text), let host = parts.host?.lowercased(),
              ["scdn.co", "spotifycdn.com"].contains(where: { host == $0 || host.hasSuffix("." + $0) }) else { return nil }
        parts.scheme = "https"
        return parts.url
    }

    public func nowPlaying(art: Data?, at now: Date = Date()) -> NowPlaying {
        NowPlaying(title: title, artist: artist, bundleID: Self.bundleID, isPlaying: isPlaying, duration: duration,
                   elapsed: position, measuredAt: now, rate: 1, artKey: trackID, art: art)
    }
}

public extension NowPlaying {
    /// Anything else that is playing wins; otherwise Spotify shows.
    /// A video paused while on screen stays (`shown`), so it can be resumed, until Spotify plays.
    static func choose(system: NowPlaying?, spotify: NowPlaying?, shown: NowPlaying? = nil) -> NowPlaying? {
        guard let spotify else { return system }
        guard let system, system.bundleID != SpotifyState.bundleID else { return spotify }
        if system.isPlaying { return system }
        return !spotify.isPlaying && shown?.bundleID == system.bundleID ? system : spotify
    }
}
