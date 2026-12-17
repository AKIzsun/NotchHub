import AppKit
import NotchCore

/// Reads what is playing through the bundled helper and sends commands to it.
final class MediaService: ObservableObject {
    enum Command: Int32 { case play = 0, pause = 1, next = 4, previous = 5 }

    @Published private(set) var current: NowPlaying?
    @Published private(set) var cover: NSImage?
    @Published private(set) var coverTheme: Theme?
    @Published private(set) var helperFailed = false

    let spotify = SpotifyService()
    private var system: NowPlaying?
    /// True when commands should go to Spotify directly.
    private var usesSpotify: Bool { spotify.status == .connected && current?.bundleID == SpotifyState.bundleID }

    private var process: Process?
    private var input: Pipe?
    private var buffer = Data()
    private var failures = 0
    private var stopping = false

    private typealias SendFn = @convention(c) (Int32, AnyObject?) -> Bool
    private typealias SeekFn = @convention(c) (Double) -> Void
    private let sendFn: SendFn?
    private let seekFn: SeekFn?

    init() {
        let mr = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW)
        sendFn = dlsym(mr, "MRMediaRemoteSendCommand").map { unsafeBitCast($0, to: SendFn.self) }
        seekFn = dlsym(mr, "MRMediaRemoteSetElapsedTime").map { unsafeBitCast($0, to: SeekFn.self) }
    }

    func start() {
        spotify.onChange = { [weak self] in self?.update() }
        spotify.start()
        startHelper()
    }

    private func startHelper() {
        guard let helper = Bundle.main.path(forResource: "nowplaying", ofType: "dylib") else {
            helperFailed = true
            return
        }
        let p = Process(), out = Pipe(), inp = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = ["-e", """
            use DynaLoader;
            my $lib = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
            my $sym = DynaLoader::dl_find_symbol($lib, "nowplaying_main") or die "symbol";
            DynaLoader::dl_install_xsub("main::run", $sym);
            main::run();
            """, helper]
        p.standardOutput = out
        p.standardInput = inp
        p.standardError = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            DispatchQueue.main.async { self?.receive(data) }
        }
        p.terminationHandler = { [weak self] _ in DispatchQueue.main.async { self?.helperExited() } }
        buffer.removeAll()
        do {
            try p.run()
            process = p
            input = inp
        } catch {
            helperFailed = true
        }
    }

    func stop() {
        stopping = true
        process?.terminate()
    }

    private func helperExited() {
        guard !stopping else { return }
        system = nil
        update()
        failures += 1
        if failures > 5 { helperFailed = true; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(failures) * 2) { [weak self] in self?.startHelper() }
    }

    private func receive(_ data: Data) {
        buffer.append(data)
        while let end = buffer.firstIndex(of: 10) {
            let line = Data(buffer[buffer.startIndex..<end])
            buffer = Data(buffer[(end + 1)...])
            guard let update = NowPlayingUpdate.parse(line) else {
                NSLog("NotchHub: unreadable now-playing line (%d bytes)", line.count)
                continue
            }
            failures = 0
            system = NowPlaying.applying(update, to: system)
        }
        update()
    }

    private func update() {
        // Until the cover is downloaded, macOS often already has it.
        let sameTrack = system?.bundleID == SpotifyState.bundleID && system?.title == spotify.state?.title
        let art = spotify.art ?? (sameTrack ? system?.art : nil)
        show(NowPlaying.choose(system: system, spotify: spotify.state?.nowPlaying(art: art), shown: current))
    }

    private func show(_ new: NowPlaying?) {
        if new?.art != current?.art {
            cover = new?.art.flatMap(NSImage.init(data:))
            coverTheme = cover.flatMap(Theme.from(cover:))
        }
        if new != current { current = new }
    }

    #if DEBUG
    func preview(_ now: NowPlaying?) { show(now) }
    #endif

    // MARK: Commands

    func send(_ command: Command) {
        if usesSpotify {
            let name = switch command { case .play: "play"; case .pause: "pause"; case .next: "next track"; case .previous: "previous track" }
            spotify.send(name)
        } else {
            _ = sendFn?(command.rawValue, nil)
        }
    }

    func togglePlay() {
        guard var now = current else { return send(.play) }
        send(now.isPlaying ? .pause : .play)
        // Show the result at once; the helper confirms it a moment later.
        now.elapsed = now.position()
        now.measuredAt = Date()
        now.isPlaying.toggle()
        current = now
    }

    func seek(to seconds: Double) {
        if usesSpotify { spotify.send("set player position to \(seconds)") } else { seekFn?(seconds) }
        current?.elapsed = seconds
        current?.measuredAt = Date()
    }

    func openPlayer() {
        guard let id = current?.bundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }
}
