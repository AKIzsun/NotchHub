import NotchCore
import ServiceManagement
import SwiftUI

enum SettingsPage: CaseIterable {
    case color, size, music, calendar, general

    var title: String {
        switch self {
        case .color: L("สี", "Colour")
        case .size: L("ขนาด", "Size")
        case .music: "Spotify"
        case .calendar: L("ปฏิทิน", "Calendar")
        case .general: L("ทั่วไป", "General")
        }
    }
}

struct SettingsView: View {
    @ObservedObject var state: NotchState
    @ObservedObject var media: MediaService
    @ObservedObject var spotify: SpotifyService
    @ObservedObject var calendar: CalendarService
    /// The page to open on; remembers the last one used.
    static var firstPage = SettingsPage.color
    @State private var page = SettingsView.firstPage
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach(SettingsPage.allCases, id: \.self) { p in
                    Choice(title: p.title, selected: page == p) { page = p; Self.firstPage = p }
                }
                Spacer()
                if page == .color || page == .size {
                    Button(L("คืนค่าเริ่มต้น", "Reset"), action: reset).buttonStyle(.plain).font(.system(size: 11, weight: .medium))
                }
            }
            switch page {
            case .color: color
            case .size: size
            case .music: music
            case .calendar: calendars
            case .general: general
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 12))
    }

    private func reset() {
        if page == .color {
            state.themeChoice = .black
            state.clarity = NotchState.defaultClarity
            state.clearGlass = false
        } else {
            state.barWidth = NotchState.defaultBarWidth
            state.barScale = NotchState.defaultBarScale
            state.panelScale = 1
        }
    }

    // MARK: Pages

    @ViewBuilder private var color: some View {
        let mixed = state.customColor
        row(L("ธีม", "Theme")) {
            ForEach(ThemeChoice.allCases) { choice in
                Swatch(theme: choice.theme(cover: media.coverTheme, custom: mixed), name: choice.name, icon: choice.icon,
                       selected: state.themeChoice == choice) { state.themeChoice = choice }
            }
            Text(state.themeChoice.name).foregroundStyle(.white.opacity(0.75)).padding(.leading, 4)
        }
        row(L("เฉดสี", "Hue")) {
            BarSlider(value: mixed.hue, label: L("เฉดสี", "Hue"), valueText: "\(Int((mixed.hue * 360).rounded()))°",
                      colors: (0...6).map { Color(RGB(hue: Double($0) / 6, saturation: 1, brightness: 1)) }) { mix(hue: $0) }
        }
        row(L("ความสด", "Saturation")) {
            BarSlider(value: mixed.saturation, label: L("ความสด", "Saturation"), valueText: percent(mixed.saturation),
                      colors: [0, 1].map { Color(RGB(hue: mixed.hue, saturation: $0, brightness: 1)) }) { mix(saturation: $0) }
            Text(L("ความสว่าง", "Brightness")).font(.system(size: 12, weight: .semibold)).padding(.leading, 10)
            BarSlider(value: mixed.brightness, label: L("ความสว่าง", "Brightness"), valueText: percent(mixed.brightness),
                      colors: [0, 1].map { Color(MixedColor(hue: mixed.hue, saturation: mixed.saturation, brightness: $0).base) }) { mix(brightness: $0) }
        }
        row(L("สีที่ชอบ", "Favourites")) { favourites }
        row(L("ความใส", "Clarity")) {
            BarSlider(value: state.clarity, label: L("ความใส", "Clarity"), valueText: percent(state.clarity)) { state.clarity = $0 }
            value(percent(state.clarity))
        }
        row(L("กระจก", "Glass")) {
            Choice(title: L("ฝ้า", "Frosted"), selected: !state.clearGlass) { state.clearGlass = false }
            Choice(title: L("ใส", "Clear"), selected: state.clearGlass) { state.clearGlass = true }
            Text(reduceTransparency ? L("macOS เปิด “ลดความโปร่งใส” อยู่ แถบจึงเป็นสีทึบ", "“Reduce transparency” is on in macOS, so the bar is solid")
                : state.clearGlass ? L("เห็นด้านหลังคมชัด", "Shows what is behind sharply") : L("เบลอด้านหลัง", "Blurs what is behind"))
                .foregroundStyle(.white.opacity(0.75))
        }
    }

    /// Moving a slider also switches to the mixed colour, so that the change is seen at once.
    private func mix(hue: Double? = nil, saturation: Double? = nil, brightness: Double? = nil) {
        let old = state.customColor
        state.customColor = MixedColor(hue: hue ?? old.hue, saturation: saturation ?? old.saturation, brightness: brightness ?? old.brightness)
        state.themeChoice = .custom
    }

    @ViewBuilder private var favourites: some View {
        let mixed = state.customColor, colors = state.savedColors.colors
        let inUse = state.themeChoice == .custom, saved = inUse && colors.contains(mixed), full = state.savedColors.isFull && !saved
        IconButton(icon: saved ? "star.fill" : "star",
                   label: saved ? L("เอาสีนี้ออกจากสีที่ชอบ", "Remove this colour from favourites")
                       : full ? L("เก็บได้ \(SavedColors.limit) สี เอาสีเก่าออกก่อน", "Holds \(SavedColors.limit) colours. Remove one first.")
                       : L("เก็บสีนี้ไว้", "Save this colour")) { state.savedColors.toggle(mixed) }
            .disabled(!inUse || full)
        ForEach(Array(colors.enumerated()), id: \.element) { i, color in
            Swatch(theme: Theme(color), name: L("สีที่ชอบ \(i + 1)", "Favourite \(i + 1)"), selected: inUse && color == mixed) {
                state.customColor = color
                state.themeChoice = .custom
            }
            .contextMenu { Button(L("เอาสีนี้ออก", "Remove this colour")) { state.savedColors.toggle(color) } }
        }
        if colors.isEmpty {
            Text(L("เลื่อนผสมสีด้านบน แล้วกดดาวเพื่อเก็บไว้", "Mix a colour above, then press the star to keep it")).foregroundStyle(.white.opacity(0.75))
        } else if full {
            Text(L("เต็มแล้ว", "Full")).foregroundStyle(.white.opacity(0.75))
        }
    }

    @ViewBuilder private var size: some View {
        let bar = state.collapsedSize(hasMedia: false)
        slider(L("กว้าง", "Width"), $state.barWidth, NotchState.barWidths, text: "\(Int(bar.width))")
        slider(L("สูง", "Height"), $state.barScale, NotchState.barScales, text: "\(Int(bar.height))")
        slider(L("ตอนขยาย", "Open size"), $state.panelScale, NotchState.panelScales, text: percent(state.panelScale), resizesPanel: true)
        HStack(alignment: .top, spacing: 10) {
            Text(L("ตัวอย่างแถบตอนหุบ", "Closed bar preview")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.75))
            NotchShape.closed(height: bar.height, glass: state.clarity > 0 && state.cameraWidth == 0 && !reduceTransparency).fill(theme.accent)
                .frame(width: bar.width, height: bar.height)
                .frame(maxWidth: .infinity)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var music: some View {
        let (title, detail) = spotifyText
        HStack(spacing: 12) {
            Image(systemName: spotify.status == .connected || spotify.status == .idle ? "checkmark.circle.fill" : "music.note")
                .font(.system(size: 22)).foregroundStyle(theme.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            switch spotify.status {
            case .notInstalled: EmptyView()
            case .off: Choice(title: L("เชื่อมต่อ", "Connect"), selected: true) { spotify.link() }
            case .closed: Choice(title: L("เปิด Spotify", "Open Spotify"), selected: true) { spotify.link() }
            case .denied: Choice(title: L("ตั้งค่าสิทธิ์", "Open Settings"), selected: true) { spotify.openPermissionSettings() }
            case .idle, .connected: EmptyView()
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.1)))
        if spotify.linked {
            HStack {
                Text(L("ปกติแสดงเพลงจาก Spotify ถ้ากำลังเล่น YouTube หรือสื่ออื่นอยู่ จะสลับไปอันนั้นให้", "Shows Spotify by default. Switches to YouTube or anything else while it is playing."))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Choice(title: L("ยกเลิกการเชื่อมต่อ", "Disconnect"), selected: false) { spotify.unlink() }
            }
        }
    }

    private var spotifyText: (String, String) {
        switch spotify.status {
        case .notInstalled: (L("ไม่พบ Spotify", "Spotify not found"), L("ติดตั้งแอป Spotify บนเครื่องนี้ก่อน", "Install the Spotify app on this Mac first"))
        case .off: (L("เชื่อมต่อกับ Spotify", "Connect to Spotify"), L("คุมแอป Spotify ในเครื่องนี้โดยตรง พร้อมปุ่มสุ่มและเล่นซ้ำ macOS จะถามสิทธิ์ในครั้งแรก", "Controls the Spotify app on this Mac, with shuffle and repeat. macOS asks for permission the first time."))
        case .closed: (L("Spotify ปิดอยู่", "Spotify is closed"), L("เชื่อมต่อไว้แล้ว เปิด Spotify เมื่อไรจะใช้ได้ทันที", "Connected. It works as soon as Spotify opens."))
        case .idle: (L("เชื่อมต่อแล้ว", "Connected"), L("ยังไม่ได้เลือกเพลงใน Spotify", "No song is selected in Spotify"))
        case .connected: (L("เชื่อมต่อแล้ว", "Connected"), spotify.state.map { "\($0.title) · \($0.artist)" } ?? "")
        case .denied: (L("ยังไม่ได้รับสิทธิ์", "Permission needed"), L("เปิดสวิตช์ Spotify ใต้ชื่อ NotchHub ในหน้า Automation", "Turn on Spotify under NotchHub on the Automation page"))
        }
    }

    @ViewBuilder private var calendars: some View {
        if calendar.access == .allowed {
            Text(L("ใช้บัญชีที่เพิ่มไว้ใน macOS เลือกได้ว่าจะแสดงนัดจากบัญชีไหน", "Uses the accounts added in macOS. Choose which ones to show.")).foregroundStyle(.white.opacity(0.75))
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(calendar.accounts) { account in
                        Toggle(account.name, isOn: Binding(get: { calendar.isShown(account) }, set: { calendar.setShown(account, $0) }))
                            .toggleStyle(.checkbox)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Choice(title: L("เพิ่มบัญชี Google", "Add Google account"), selected: !calendar.hasOnlineAccount, action: calendar.addAccount)
        } else {
            Text(calendar.access == .denied ? L("เปิดสิทธิ์ “เข้าถึงทั้งหมด” ให้ NotchHub ในหน้าตั้งค่าของ macOS", "Give NotchHub “Full Access” in macOS System Settings")
                                            : L("แสดงนัดจาก Google ผ่านบัญชีที่เพิ่มไว้ใน macOS แอปอ่านอย่างเดียว ไม่แก้ไขนัด", "Shows Google events through the account added in macOS. Read-only: it never changes events."))
                .foregroundStyle(.white.opacity(0.75))
            Choice(title: calendar.access == .denied ? L("ตั้งค่าสิทธิ์", "Open Settings") : L("เชื่อมต่อ", "Connect"), selected: true, action: calendar.connect)
        }
    }

    @ViewBuilder private var general: some View {
        HStack(spacing: 6) {
            // Both words, so the switch can be found from either language.
            Text("ภาษา / Language").font(.system(size: 12, weight: .semibold)).padding(.trailing, 6)
            ForEach(Language.allCases, id: \.self) { language in
                Choice(title: language.name, selected: state.language == language) { state.language = language }
            }
        }
        .padding(.top, 6)
        LoginToggle().toggleStyle(.checkbox)
        Button { NSApp.terminate(nil) } label: {
            Text(L("ออกจาก NotchHub", "Quit NotchHub")).font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12).frame(height: 26).background(Capsule().fill(.white.opacity(0.18))).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: Pieces

    /// Fits the longest label in either language.
    private static let labelWidth: CGFloat = 68

    private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
    private func value(_ text: String) -> some View { Text(text).monospacedDigit().frame(width: 40, alignment: .trailing) }

    private func row<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 12, weight: .semibold)).frame(width: Self.labelWidth, alignment: .leading)
            content()
        }
        .frame(height: 28)
    }

    private func slider(_ title: String, _ binding: Binding<Double>, _ range: ClosedRange<Double>, text: String, resizesPanel: Bool = false) -> some View {
        let span = range.upperBound - range.lowerBound
        return HStack(spacing: 6) {
            Text(title).font(.system(size: 12, weight: .semibold)).frame(width: Self.labelWidth, alignment: .leading)
            BarSlider(value: (binding.wrappedValue - range.lowerBound) / span, label: title, valueText: text,
                      locate: resizesPanel ? { (state.panelScale(left: $0, right: $1, grab: $2) - range.lowerBound) / span } : nil,
                      onHold: { if resizesPanel { state.resizing = $0 } }) {
                binding.wrappedValue = range.lowerBound + $0 * span
            }
            value(text)
        }
        .frame(height: 20)
    }
}

/// A round sample of a theme.
private struct Swatch: View {
    var theme: Theme
    var name: String
    var icon: String?
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(LinearGradient(colors: [theme.accent, theme.base], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay { if let icon { Image(systemName: icon).font(.system(size: 10, weight: .bold)) } }
                .frame(width: 22, height: 22)
                .padding(3)
                .overlay(Circle().strokeBorder(.white.opacity(selected ? 1 : 0), lineWidth: 2))
                .contentShape(Circle())
        }
        .buttonStyle(.plain).help(name)
        .accessibilityLabel(name).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
