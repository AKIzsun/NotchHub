import AppKit
import NotchCore

/// Talks to the Spotify app on this Mac through AppleScript. No Spotify login is involved.
final class SpotifyService: ObservableObject {
    enum Status { case notInstalled, off, closed, idle, connected, denied }

    @Published private(set) var status = Status.off
    @Published private(set) var state: SpotifyState?
    @Published private(set) var linked: Bool
    private(set) var art: Data?
    var onChange: () -> Void = {}

    private let queue = DispatchQueue(label: "spotify")
    private var artTrack: String?
    private var lastRefresh = Date.distantPast
    private var refreshing = false
    private var refreshAgain = false

    static var appURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: SpotifyState.bundleID) }

    init() {
        linked = UserDefaults.standard.bool(forKey: "spotifyLinked")
        if Self.appURL == nil { status = .notInstalled }
    }

    func start() {
        // Spotify announces every play, pause and track change.
        DistributedNotificationCenter.default().addObserver(forName: .init("com.spotify.client.PlaybackStateChanged"), object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self?.refresh() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if app?.bundleIdentifier == SpotifyState.bundleID { self?.refresh() }
        }
        refresh()
    }

    /// Opens Spotify if needed. macOS asks for permission the first time.
    func link() {
        linked = true
        UserDefaults.standard.set(true, forKey: "spotifyLinked")
        guard let url = Self.appURL else { status = .notInstalled; return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { [weak self] _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.refresh() }
        }
    }

    func unlink() {
        linked = false
        UserDefaults.standard.set(false, forKey: "spotifyLinked")
        status = Self.appURL == nil ? .notInstalled : .off
        set(nil)
    }

    /// Picks up seeks made inside Spotify, which are not announced.
    func refreshIfStale() {
        if linked, Date().timeIntervalSince(lastRefresh) > 4 { refresh() }
    }

    func refresh() {
        guard linked else { return }
        if refreshing { refreshAgain = true; return }
        refreshing = true
        lastRefresh = Date()
        run(SpotifyState.script) { [weak self] output, denied in
            guard let self else { return }
            self.refreshing = false
            if self.linked {
                let new = SpotifyState.parse(output)
                self.status = denied ? .denied : new != nil ? .connected : output.hasPrefix("stopped") ? .idle : .closed
                self.set(new)
            }
            if self.refreshAgain { self.refreshAgain = false; self.refresh() }
        }
    }

    func send(_ command: String) {
        run("if application \"Spotify\" is running then tell application \"Spotify\" to \(command)") { [weak self] _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self?.refresh() }
        }
    }

    func toggleShuffle() { state?.shuffling.toggle(); send("set shuffling to not shuffling") }
    func toggleRepeat() { state?.repeating.toggle(); send("set repeating to not repeating") }

    func openPermissionSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Automation")!)
    }

    private func set(_ new: SpotifyState?) {
        if new?.trackID != artTrack {
            artTrack = new?.trackID
            art = nil
            if let id = new?.trackID, let url = new?.artworkURL { loadArt(url, for: id) }
        }
        state = new
        onChange()
    }

    private func loadArt(_ url: URL, for id: String) {
        URLSession.shared.dataTask(with: url) { [weak self] data, response, _ in
            guard let data, (response as? HTTPURLResponse)?.statusCode == 200 else { return }
            DispatchQueue.main.async {
                guard let self, self.artTrack == id else { return }
                self.art = data
                self.onChange()
            }
        }.resume()
    }

    /// A separate process, so a waiting permission prompt never freezes the notch.
    private func run(_ script: String, done: @escaping (_ output: String, _ denied: Bool) -> Void) {
        queue.async {
            let p = Process(), out = Pipe(), err = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", script]
            p.standardOutput = out
            p.standardError = err
            do { try p.run() } catch { DispatchQueue.main.async { done("", false) }; return }
            let output = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let problem = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            p.waitUntilExit()
            if !problem.isEmpty { NSLog("NotchHub: Spotify: %@", problem) }
            DispatchQueue.main.async { done(output, problem.contains("-1743")) }
        }
    }
}
