import Foundation

public struct AgendaEvent: Equatable, Identifiable {
    public var id: String
    public var title: String
    public var start: Date
    /// The first moment after the event.
    public var end: Date
    public var isAllDay: Bool
    public var place: String
    /// sRGB red, green and blue of its calendar, 0 to 1.
    public var color: [Double]

    public init(id: String, title: String, start: Date, end: Date, isAllDay: Bool, place: String = "", color: [Double] = [1, 1, 1]) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.place = place
        self.color = color
    }
}

public enum Agenda {
    /// Everything that touches the day: whole-day events first, then by time.
    public static func events(on day: Date, from events: [AgendaEvent], calendar: Calendar = .current) -> [AgendaEvent] {
        guard let span = calendar.dateInterval(of: .day, for: day) else { return [] }
        return events
            .filter { $0.start < span.end && ($0.end > span.start || $0.start == span.start) }
            .enumerated()
            .sorted { a, b in
                if a.element.isAllDay != b.element.isAllDay { return a.element.isAllDay }
                return a.element.start == b.element.start ? a.offset < b.offset : a.element.start < b.element.start
            }
            .map(\.element)
    }

    /// The start of each day in the week around `date`.
    public static func week(containing date: Date, calendar: Calendar = .current) -> [Date] {
        guard let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }
}
