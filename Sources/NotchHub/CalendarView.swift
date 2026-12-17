import NotchCore
import SwiftUI

struct CalendarView: View {
    @ObservedObject var calendar: CalendarService
    @Environment(\.theme) private var theme

    var body: some View {
        switch calendar.access {
        case .allowed: agenda
        case .notAsked:
            ask(L("เชื่อมปฏิทิน Google", "Connect Google Calendar"), L("ดูนัดแต่ละวันได้จากตรงนี้ macOS จะถามสิทธิ์อ่านปฏิทิน", "See each day’s events here. macOS will ask for calendar access."), L("เชื่อมต่อ", "Connect"), calendar.connect)
        case .denied:
            ask(L("ยังอ่านปฏิทินไม่ได้", "Can’t read the calendar"), L("เปิดสิทธิ์ “เข้าถึงทั้งหมด” ให้ NotchHub ในหน้าตั้งค่า", "Give NotchHub “Full Access” in System Settings"), L("ตั้งค่าสิทธิ์", "Open Settings"), calendar.connect)
        }
    }

    private func ask(_ title: String, _ detail: String, _ button: String, _ action: @escaping () -> Void) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "calendar").font(.system(size: 24)).foregroundStyle(.white.opacity(0.5))
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Choice(title: button, selected: true, action: action)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var agenda: some View {
        let today = Agenda.events(on: calendar.day, from: calendar.events)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                Button { calendar.select(Date()) } label: {
                    Text(dayTitle).font(.system(size: 13, weight: .semibold)).lineLimit(1).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(L("กลับไปวันนี้", "Back to today"))
                Spacer(minLength: 4)
                IconButton(icon: "chevron.left", label: L("สัปดาห์ก่อน", "Previous week"), size: 10, box: 22) { calendar.moveWeek(-1) }
                IconButton(icon: "chevron.right", label: L("สัปดาห์ถัดไป", "Next week"), size: 10, box: 22) { calendar.moveWeek(1) }
            }
            HStack(spacing: 0) {
                ForEach(Agenda.week(containing: calendar.day), id: \.self) { dayButton($0) }
            }
            if today.isEmpty {
                Text(L("ไม่มีนัด", "No events")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(today) { EventRow(event: $0, day: calendar.day) { calendar.openInGoogle(calendar.day) } }
                    }
                }
            }
            if !calendar.hasOnlineAccount {
                HStack {
                    Text(L("ยังไม่พบบัญชี Google", "No Google account")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Choice(title: L("เพิ่มบัญชี", "Add"), selected: true, action: calendar.addAccount)
                }
            }
        }
    }

    private var dayTitle: String {
        let name = calendar.day.formatted(.dateTime.day().month(.wide).locale(Language.current.locale))
        return Calendar.current.isDateInToday(calendar.day) ? L("วันนี้ \(name)", "Today, \(name)") : name
    }

    private func dayButton(_ date: Date) -> some View {
        let on = date == calendar.day
        let count = Agenda.events(on: date, from: calendar.events).count
        let number = Text(date.formatted(.dateTime.day().locale(Language.current.locale)))
        return Button { calendar.select(date) } label: {
            VStack(spacing: 3) {
                Text(date.formatted(.dateTime.weekday(.narrow).locale(Language.current.locale))).font(.system(size: 10)).foregroundStyle(.white.opacity(0.65))
                number.font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(on ? theme.accent : .clear))
                    .overlay(Circle().strokeBorder(theme.accent.opacity(!on && Calendar.current.isDateInToday(date) ? 0.8 : 0)))
                    .foregroundStyle(on ? .black : .white)
                Circle().fill(theme.accent).frame(width: 4, height: 4).opacity(count > 0 ? 1 : 0)
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Language.current.locale)) + " " + L("\(count) นัด", "\(count) events"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct EventRow: View {
    let event: AgendaEvent
    let day: Date
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                Capsule().fill(Color(.sRGB, red: event.color[0], green: event.color[1], blue: event.color[2])).frame(width: 3)
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.title.isEmpty ? L("ไม่มีชื่อ", "Untitled") : event.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Text(event.place.isEmpty ? time : "\(time) · \(event.place)")
                        .font(.system(size: 10).monospacedDigit()).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 5).padding(.vertical, 4).frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(hovering ? 0.12 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("\(event.title)\n\(time)\(event.place.isEmpty ? "" : "\n" + event.place)\n" + L("คลิกเพื่อเปิดวันนี้ใน Google Calendar", "Click to open this day in Google Calendar"))
    }

    private var time: String {
        if event.isAllDay { return L("ทั้งวัน", "All day") }
        // A time on another day needs its date to make sense here.
        func text(_ date: Date) -> String {
            let clock = date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Language.current.locale))
            return Calendar.current.isDate(date, inSameDayAs: day) ? clock : date.formatted(.dateTime.day().month(.abbreviated).locale(Language.current.locale)) + " " + clock
        }
        return event.end > event.start ? "\(text(event.start))–\(text(event.end))" : text(event.start)
    }
}
