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

// MARK: Sliders

@Test(arguments: [84.0, 466])
func knobStaysOnItsTrackAndUnderThePointer(length: Double) {
    let track = SliderTrack(length: length, knob: 14)
    #expect(track.position(of: 0) == 7 && track.position(of: 1) == length - 7)
    for value in stride(from: 0, through: 1, by: 0.05) {
        #expect(abs(track.value(at: track.position(of: value)) - value) < 1e-9)
    }
    #expect(track.value(at: -50) == 0 && track.value(at: length + 50) == 1)
    #expect(track.position(of: -1) == 7 && track.position(of: 2) == length - 7)
}

@Test func onlyThePressedKnobIsHeld() {
    let track = SliderTrack(length: 84, knob: 14)
    let knob = track.position(of: 0.5)
    #expect(knob == 42)
    #expect(track.grab(at: knob + 5, value: 0.5) == 5)
    #expect(track.grab(at: knob - 7, value: 0.5) == -7)
    // Beside the knob there is nothing to hold: the knob comes to the pointer instead.
    #expect(track.grab(at: knob + 12, value: 0.5) == nil)
}

@Test func trackWithoutRoomStillGivesNumbers() {
    // SwiftUI measures a view at zero width before it lays it out.
    let track = SliderTrack(length: 0, knob: 14)
    #expect((0...1).contains(track.value(at: 3)) && track.position(of: 1) == 7)
}

/// The open-size slider: 88 pt from the panel's left edge and 106 pt from its right one.
private let openSize = PanelTrack(panelWidth: 660, left: 88, right: 106, knob: 14, scales: 0.75...1.6)

@Test func knobMovesWithThePanelItResizes() {
    // Worked out by hand, measured from the middle of the screen.
    #expect(abs(openSize.knob(at: 0.75) - 0.75 * (-330 + 88 + 7)) < 1e-9)
    #expect(abs(openSize.knob(at: 1) - (-330 + 88 + 7 + 452 * 0.25 / 0.85)) < 1e-9)
    #expect(abs(openSize.knob(at: 1.6) - (528 - 106 - 7)) < 1e-9)
}

@Test func resizingKeepsTheKnobUnderThePointer() {
    for scale in stride(from: 0.75, through: 1.6, by: 0.01) {
        for grab in [-6.0, 0, 6] {
            // Below 100 % the knob is drawn smaller, and so is the distance it was grabbed at.
            let pointer = openSize.knob(at: scale) + grab * min(scale, 1)
            #expect(abs(openSize.scale(pointer: pointer, grab: grab) - scale) < 1e-6)
        }
    }
}

@Test func pointerPastTheEndsGivesTheSmallestAndLargestPanel() {
    #expect(abs(openSize.scale(pointer: -2000) - 0.75) < 1e-6)
    #expect(abs(openSize.scale(pointer: 2000) - 1.6) < 1e-6)
}

@Test func panelClosesShortlyAfterThePointerLeaves() {
    var timer = LeaveTimer()
    func closes(at second: Double) -> Bool { timer.outside(at: t0.addingTimeInterval(second)) }
    #expect(!closes(at: 0))
    #expect(!closes(at: 0.3))
    timer.inside()
    #expect(!closes(at: 1))
    #expect(closes(at: 1.4))
}

@Test func panelThatShrankAwayFromThePointerWaitsLonger() {
    var timer = LeaveTimer()
    func closes(at second: Double) -> Bool { timer.outside(at: t0.addingTimeInterval(second)) }
    timer.panelMovedAway()
    #expect(!closes(at: 0))
    #expect(!closes(at: 2.5))
    #expect(closes(at: 3.1))
    // Once the pointer has been back, leaving closes it as usual.
    timer.panelMovedAway()
    timer.inside()
    #expect(!closes(at: 10))
    #expect(closes(at: 10.4))
}

// MARK: Colours

private let everyMix: [MixedColor] = stride(from: 0, to: 1, by: 1.0 / 24).flatMap { hue in
    [0, 0.25, 0.5, 0.75, 1].flatMap { saturation in
        [0, 0.25, 0.5, 0.75, 1].map { MixedColor(hue: hue, saturation: saturation, brightness: $0) }
    }
}

@Test func contrastMatchesKnownValues() {
    #expect(abs(RGB.white.contrast(with: .black) - 21) < 0.001)
    #expect(abs(RGB.black.contrast(with: .white) - 21) < 0.001)
    // The well-known grey that just misses 4.5 on white, and pure red on white.
    let grey = RGB(red: 119.0 / 255, green: 119.0 / 255, blue: 119.0 / 255)
    #expect(abs(grey.contrast(with: .white) - 4.48) < 0.01)
    #expect(abs(RGB(red: 1, green: 0, blue: 0).contrast(with: .white) - 4.0) < 0.01)
}

@Test func huesBecomeTheRightColours() {
    func rgb(_ hue: Double, _ saturation: Double = 1, _ brightness: Double = 1) -> [Double] {
        let c = RGB(hue: hue, saturation: saturation, brightness: brightness)
        return [c.red, c.green, c.blue].map { ($0 * 100).rounded() / 100 }
    }
    #expect(rgb(0) == [1, 0, 0] && rgb(1) == [1, 0, 0])
    #expect(rgb(1.0 / 6) == [1, 1, 0] && rgb(1.0 / 3) == [0, 1, 0] && rgb(0.5) == [0, 1, 1] && rgb(2.0 / 3) == [0, 0, 1])
    #expect(rgb(0.3, 0, 0.4) == [0.4, 0.4, 0.4])
    #expect(rgb(2.0 / 3, 0.5, 0.8) == [0.4, 0.4, 0.8])
}

@Test func textStaysReadableOnEveryMixedColour() {
    for mix in everyMix {
        // The faintest text in the app is 65 % white, on a field 6 % lighter than the panel.
        let field = mix.base.mixed(with: .white, 0.06), text = field.mixed(with: .white, 0.65)
        #expect(text.contrast(with: field) >= 4.5, "text on \(mix)")
        #expect(mix.accent.contrast(with: mix.base) >= 4.5, "sliders on \(mix)")
        #expect(RGB.black.contrast(with: mix.accent) >= 4.5, "text on selected buttons, \(mix)")
    }
}

@Test func brightnessRunsFromBlackToAsBrightAsTextAllows() {
    for hue in [0, 0.15, 0.33, 0.5, 0.66, 0.85] {
        let steps = stride(from: 0, through: 1, by: 0.1).map { MixedColor(hue: hue, saturation: 0.8, brightness: $0).base }
        #expect(steps[0] == .black)
        // No dead stretch: every step makes the panel visibly brighter.
        for (dark, bright) in zip(steps, steps.dropFirst()) { #expect(bright.contrast(with: .black) > dark.contrast(with: .black)) }
        let field = steps[10].mixed(with: .white, 0.06)
        #expect(field.mixed(with: .white, 0.65).contrast(with: field) < 4.6)
    }
}

@Test func strongColoursStayStrong() {
    // Pure red is light enough to stand out from a black panel, so nothing is washed out.
    #expect(MixedColor(hue: 0, saturation: 1, brightness: 0).accent == RGB(red: 1, green: 0, blue: 0))
    // Pure blue is not, so it gets lighter but stays clearly blue.
    let blue = MixedColor(hue: 2.0 / 3, saturation: 1, brightness: 0).accent
    #expect(blue.blue == 1 && blue.red < 0.6 && abs(blue.red - blue.green) < 0.01)
}

@Test func mixedColourSurvivesARestart() {
    let mix = MixedColor(hue: 0.123456, saturation: 1.0 / 3, brightness: 2)
    #expect(MixedColor(rawValue: mix.rawValue) == mix)
    #expect(abs(mix.hue - 0.123) < 0.001 && mix.brightness == 1)
}

@Test(arguments: ["", "red", "0.1,0.2", "0.1,0.2,0.3,0.4", "0.1,,0.3", "0.1,,0.2,0.3", "nan,0,0", "inf,0,0", "1.5,0,0", "0,-1,0"])
func damagedColourIsRefused(text: String) {
    #expect(MixedColor(rawValue: text) == nil)
}

private func mix(_ hue: Double) -> MixedColor { MixedColor(hue: hue, saturation: 0.5, brightness: 0.5) }

@Test func savingAgainForgetsTheColour() {
    var saved = SavedColors(stored: [])
    saved.toggle(mix(0.1))
    saved.toggle(mix(0.2))
    #expect(saved.colors == [mix(0.1), mix(0.2)])
    #expect(SavedColors(stored: saved.stored) == saved)
    saved.toggle(mix(0.1))
    #expect(saved.colors == [mix(0.2)])
}

@Test func savedColoursSkipDamageAndRepeats() {
    let saved = SavedColors(stored: [mix(0.1).rawValue, "broken", mix(0.2).rawValue, mix(0.1).rawValue])
    #expect(saved.colors == [mix(0.1), mix(0.2)])
}

@Test func fullListKeepsWhatItHas() {
    var saved = SavedColors(stored: (0..<20).map { mix(Double($0) / 20).rawValue })
    #expect(saved.colors.count == SavedColors.limit && saved.isFull)
    let before = saved
    saved.toggle(mix(0.99))
    #expect(saved == before)
    saved.toggle(mix(0))
    #expect(!saved.isFull && !saved.colors.contains(mix(0)))
}
