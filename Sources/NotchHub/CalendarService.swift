import AppKit
import EventKit
import NotchCore

/// Reads appointments from macOS Calendar, which syncs the Google accounts added in System Settings. Read-only.
final class CalendarService: ObservableObject {
    enum Access { case notAsked, denied, allowed }
    struct Account: Identifiable, Equatable {
        var id: String
        var name: String
        var online: Bool
    }

    @Published private(set) var access = Access.notAsked
    @Published private(set) var accounts: [Account] = []
    /// Everything in the week that contains `day`.
    @Published private(set) var events: [AgendaEvent] = []
    @Published private(set) var day = Calendar.current.startOfDay(for: Date())
    /// Accounts switched on or off by hand; the others follow the default in `isShown`.
    @Published private var choices: [String: Bool]

    private let store = EKEventStore()
    private let queue = DispatchQueue(label: "calendar")
    private var request = 0
    private var isPreview = false

    init() { choices = UserDefaults.standard.dictionary(forKey: "calendarAccounts") as? [String: Bool] ?? [:] }

    func start() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in self?.refresh() }
        refresh()
    }

    /// Called when the panel opens: back to today, with fresh data.
    func open() {
        guard !isPreview else { return }
        day = Calendar.current.startOfDay(for: Date())
        refresh()
        if access == .allowed { queue.async { [store] in store.refreshSourcesIfNecessary() } }
    }

    func select(_ date: Date) {
        let sameWeek = Agenda.week(containing: day) == Agenda.week(containing: date)
        day = Calendar.current.startOfDay(for: date)
        if !sameWeek { refresh() }
    }

    func moveWeek(_ amount: Int) {
        if let date = Calendar.current.date(byAdding: .weekOfYear, value: amount, to: day) { select(date) }
    }

    // MARK: Permission

    /// Only runs when the user presses the connect button, because macOS asks for permission here.
    func connect() {
        guard access == .notAsked else { return openSettings("com.apple.settings.PrivacySecurity.extension?Privacy_Calendars") }
        NSApp.activate()
        store.requestFullAccessToEvents { [weak self] _, error in
            if let error { NSLog("NotchHub: calendar: %@", error.localizedDescription) }
            DispatchQueue.main.async { self?.store.reset(); self?.refresh() }
        }
    }

    func addAccount() { openSettings("com.apple.Internet-Accounts-Settings.extension") }

    private func openSettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:" + pane)!)
    }

    // MARK: Accounts

    /// Google accounts arrive over CalDAV, like iCloud.
    var hasOnlineAccount: Bool { accounts.contains(where: \.online) }

    /// Without a choice: the online accounts, or everything when there are none.
    func isShown(_ account: Account) -> Bool { choices[account.id] ?? (account.online || !hasOnlineAccount) }

    func setShown(_ account: Account, _ on: Bool) {
        choices[account.id] = on
        UserDefaults.standard.set(choices, forKey: "calendarAccounts")
        refresh()
    }

    // MARK: Reading

    func refresh() {
        guard !isPreview else { return }
        access = switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .allowed
        case .notDetermined: .notAsked
        default: .denied
        }
        guard access == .allowed else {
            accounts = []
            events = []
            return
        }
        let calendars = store.calendars(for: .event)
        var seen = Set<String>()
        accounts = calendars.compactMap(\.source).filter { seen.insert($0.sourceIdentifier).inserted }.map {
            Account(id: $0.sourceIdentifier, name: $0.title, online: $0.sourceType == .calDAV && $0.title.lowercased() != "icloud")
        }.sorted { $0.online != $1.online ? $0.online : $0.name < $1.name }
        let shown = Set(accounts.filter(isShown).map(\.id))
        let chosen = calendars.filter { $0.source.map { shown.contains($0.sourceIdentifier) } ?? false }

        request += 1
        let current = request
        let week = Agenda.week(containing: day)
        // An empty calendar list would mean "all of them" to EventKit.
        guard !chosen.isEmpty, let start = week.first, let last = week.last,
              let end = Calendar.current.date(byAdding: .day, value: 1, to: last) else { events = []; return }
        queue.async { [weak self, store] in
            let found = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: chosen))
                .filter { $0.status != .canceled && $0.attendees?.first(where: \.isCurrentUser)?.participantStatus != .declined }
                .map(Self.agendaEvent)
            DispatchQueue.main.async {
                guard let self, self.request == current, self.events != found else { return }
                self.events = found
            }
        }
    }

    private static func agendaEvent(_ e: EKEvent) -> AgendaEvent {
        let color = e.calendar?.cgColor.flatMap(NSColor.init(cgColor:))?.usingColorSpace(.sRGB)
        return AgendaEvent(id: "\(e.calendarItemIdentifier) \(e.startDate.timeIntervalSince1970)",
                           title: e.title ?? "", start: e.startDate, end: e.endDate, isAllDay: e.isAllDay, place: e.location ?? "",
                           color: color.map { [$0.redComponent, $0.greenComponent, $0.blueComponent].map(Double.init) } ?? [1, 1, 1])
    }

    func openInGoogle(_ date: Date) {
        let d = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        NSWorkspace.shared.open(URL(string: "https://calendar.google.com/calendar/r/day/\(d.year!)/\(d.month!)/\(d.day!)")!)
    }

    #if DEBUG
    func preview(access: Access, accounts: [Account] = [], events: [AgendaEvent] = []) {
        isPreview = true
        self.access = access
        self.accounts = accounts
        self.events = events
    }
    #endif
}
