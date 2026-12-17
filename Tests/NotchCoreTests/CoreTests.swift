import Foundation
import Testing
@testable import NotchCore

private func tempDir() -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("nh-" + UUID().uuidString)
    try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
private let t0 = Date(timeIntervalSince1970: 1_000_000)
private func hours(_ h: Double) -> Date { t0.addingTimeInterval(h * 3600) }

@Test(arguments: ClipboardHistory.retentionChoices)
func keepsOnlyTheChosenHours(limit: Int) {
    let h = ClipboardHistory(directory: tempDir(), retentionHours: limit)
    h.add(.text("old"), from: nil, at: t0)
    h.add(.text("new"), from: nil, at: hours(0.5))
    #expect(h.visible(at: hours(Double(limit))).count == 2)
    h.prune(at: hours(Double(limit) + 0.1))
    #expect(h.items.map(\.content) == [.text("new")])
}

@Test func changingWindowHidesButDeletesOnlyOnPrune() {
    let h = ClipboardHistory(directory: tempDir(), retentionHours: 30)
    h.add(.text("a"), from: nil, at: t0)
    h.retentionHours = 1
    #expect(h.visible(at: hours(5)).isEmpty)
    h.retentionHours = 8
    #expect(h.visible(at: hours(5)).count == 1)
}

@Test func duplicatesMoveToTop() {
    let h = ClipboardHistory(directory: tempDir(), retentionHours: 4)
    for (i, s) in ["a", "b", "a"].enumerated() { h.add(.text(s), from: nil, at: hours(Double(i) / 10)) }
    #expect(h.items.map(\.content) == [.text("a"), .text("b")])
}

@Test func historySurvivesRestartAndImagesAreDeleted() throws {
    let dir = tempDir()
    let h = ClipboardHistory(directory: dir, retentionHours: 4)
    h.addImage(png: Data([1, 2, 3]), from: "X", at: t0)
    h.addImage(png: Data([1, 2, 3]), from: "X", at: t0)
    let again = ClipboardHistory(directory: dir, retentionHours: 4)
    #expect(again.items == h.items && again.items.count == 1)
    let files = { try FileManager.default.contentsOfDirectory(atPath: again.imageDirectory.path) }
    #expect(try files().count == 1)
    again.prune(at: hours(5))
    #expect(try files().isEmpty)
    let mode = try FileManager.default.attributesOfItem(atPath: dir.appendingPathComponent("clipboard.json").path)[.posixPermissions] as? Int
    #expect(mode == 0o600)
}

@Test func damagedFileIsKeptAside() throws {
    let dir = tempDir()
    try Data("nope".utf8).write(to: dir.appendingPathComponent("clipboard.json"))
    #expect(ClipboardHistory(directory: dir, retentionHours: 1).items.isEmpty)
    #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("clipboard.json.damaged").path))
}

@Test func shelfForgetsOnlyMovedFilesAndNeverTouchesOriginals() throws {
    let dir = tempDir(), src = tempDir()
    let a = src.appendingPathComponent("a.txt"), b = src.appendingPathComponent("b.txt")
    for u in [a, b] { try Data("x".utf8).write(to: u) }
    let shelf = Shelf(directory: dir)
    shelf.add([a, b, a])
    #expect(shelf.items.count == 2)
    let ids = Set(shelf.items.map(\.id))
    try FileManager.default.moveItem(at: a, to: src.appendingPathComponent("moved.txt"))
    shelf.forgetMoved(ids)
    #expect(shelf.items.map(\.path) == [b.standardizedFileURL.path])
    #expect(Shelf(directory: dir).items == shelf.items)
    shelf.remove(ids)
    #expect(shelf.items.isEmpty && FileManager.default.fileExists(atPath: b.path))
}

@Test func shelfNamesDoNotCollide() throws {
    let shelf = Shelf(directory: tempDir())
    let first = shelf.newFileURL(named: "a/b.png")
    #expect(first.lastPathComponent == "a-b.png")
    try Data().write(to: first)
    #expect(shelf.newFileURL(named: "a/b.png").lastPathComponent == "a-b 2.png")
}

private func update(_ json: String) -> NowPlayingUpdate { NowPlayingUpdate.parse(Data(json.utf8))! }

@Test func coverStaysForSameTrackAndClearsForNext() {
    let one = NowPlaying.applying(update(#"{"active":true,"title":"A","artKey":"A","art":"AQID"}"#), to: nil)
    #expect(one?.art == Data([1, 2, 3]))
    let paused = NowPlaying.applying(update(#"{"active":true,"title":"A","artKey":"A","playing":false}"#), to: one)
    #expect(paused?.art == Data([1, 2, 3]))
    #expect(NowPlaying.applying(update(#"{"active":true,"title":"B","artKey":"B"}"#), to: paused)?.art == nil)
    #expect(NowPlaying.applying(update(#"{"active":false}"#), to: paused) == nil)
}

@Test func positionAdvancesOnlyWhilePlayingAndStopsAtEnd() {
    var n = NowPlaying.applying(update(#"{"active":true,"playing":true,"duration":100,"elapsed":10,"timestamp":1000000,"rate":2}"#), to: nil)!
    #expect(n.position(at: t0.addingTimeInterval(5)) == 20)
    #expect(n.position(at: t0.addingTimeInterval(500)) == 100)
    n.isPlaying = false
    #expect(n.position(at: t0.addingTimeInterval(5)) == 10)
}

private func spotify(_ state: String, art: String = "https://i.scdn.co/image/ab") -> SpotifyState? {
    SpotifyState.parse("\(state)\n61500\n200000\ntrue\nfalse\nspotify:track:1\n\(art)\nArtist\nName\n")
}

@Test func readsSpotifyOutput() {
    let s = spotify("playing")
    #expect(s?.isPlaying == true && s?.position == 61.5 && s?.duration == 200)
    #expect(s?.shuffling == true && s?.repeating == false && s?.title == "Name" && s?.artist == "Artist")
    #expect(s?.artworkURL?.absoluteString == "https://i.scdn.co/image/ab")
    #expect(SpotifyState.parse("off") == nil && SpotifyState.parse("stopped\n") == nil)
}

@Test func coversComeOnlyFromSpotify() {
    #expect(spotify("paused", art: "http://i.scdn.co/image/ab")?.artworkURL?.scheme == "https")
    for bad in ["", "https://example.com/a", "https://scdn.co.example.com/a", "file:///etc/hosts"] {
        #expect(spotify("paused", art: bad)?.artworkURL == nil)
    }
}

@Test func otherPlayingMediaReplacesSpotify() {
    let video = NowPlaying.applying(update(#"{"active":true,"title":"V","playing":true,"bundleID":"com.google.Chrome"}"#), to: nil)
    let idleVideo = NowPlaying.applying(update(#"{"active":true,"title":"V","playing":false,"bundleID":"com.google.Chrome"}"#), to: nil)
    let own = NowPlaying.applying(update(#"{"active":true,"title":"N","playing":true,"bundleID":"com.spotify.client"}"#), to: nil)
    let on = spotify("playing")!.nowPlaying(art: nil), off = spotify("paused")!.nowPlaying(art: nil)
    #expect(NowPlaying.choose(system: video, spotify: on) == video)
    #expect(NowPlaying.choose(system: video, spotify: off) == video)
    #expect(NowPlaying.choose(system: video, spotify: nil) == video)
    #expect(NowPlaying.choose(system: own, spotify: on) == on)
    #expect(NowPlaying.choose(system: nil, spotify: off) == off)
    // Paused video: gives way to Spotify, unless it is what the user just paused here.
    #expect(NowPlaying.choose(system: idleVideo, spotify: on, shown: video) == on)
    #expect(NowPlaying.choose(system: idleVideo, spotify: off, shown: video) == idleVideo)
    #expect(NowPlaying.choose(system: idleVideo, spotify: off, shown: off) == off)
}

// MARK: Agenda

private let bangkok: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Asia/Bangkok")!
    c.firstWeekday = 1
    return c
}()
private func at(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    bangkok.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}
private func event(_ title: String, _ start: Date, _ end: Date, allDay: Bool = false) -> AgendaEvent {
    AgendaEvent(id: title, title: title, start: start, end: end, isAllDay: allDay)
}
private func titles(_ day: Int, _ events: [AgendaEvent]) -> [String] {
    Agenda.events(on: at(day, 15), from: events, calendar: bangkok).map(\.title)
}

@Test func eventsShowOnEveryDayTheyCoverAndNoOther() {
    let allDay = event("all", at(17), at(18), allDay: true)
    let allDayLastSecond = event("last", at(17), at(18).addingTimeInterval(-1), allDay: true)
    let late = event("late", at(17, 23), at(18, 1))
    let untilMidnight = event("mid", at(17, 22), at(18))
    let trip = event("trip", at(16), at(19), allDay: true)
    let moment = event("moment", at(18), at(18))
    let all = [late, untilMidnight, moment, allDay, allDayLastSecond, trip]
    #expect(titles(15, all) == [])
    #expect(titles(16, all) == ["trip"])
    #expect(titles(17, all) == ["trip", "all", "last", "mid", "late"])
    #expect(titles(18, all) == ["trip", "late", "moment"])
    #expect(titles(19, all) == [])
}

@Test func weekStartsOnTheChosenWeekday() {
    let week = Agenda.week(containing: at(17, 12), calendar: bangkok)
    #expect(week == (13...19).map { at($0) })
    var monday = bangkok
    monday.firstWeekday = 2
    #expect(Agenda.week(containing: at(20), calendar: monday).first == at(14))
}
