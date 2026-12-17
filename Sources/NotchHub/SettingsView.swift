import NotchCore
import ServiceManagement
import SwiftUI

enum SettingsPage: String, CaseIterable {
    case color = "สี", size = "ขนาด", music = "Spotify", general = "ทั่วไป"
}

struct SettingsView: View {
    @ObservedObject var state: NotchState
    @ObservedObject var media: MediaService
    @ObservedObject var spotify: SpotifyService
    /// The page to open on; remembers the last one used.
    static var firstPage = SettingsPage.color
    @State private var page = SettingsView.firstPage
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach(SettingsPage.allCases, id: \.self) { p in
                    Choice(title: p.rawValue, selected: page == p) { page = p; Self.firstPage = p }
                }
                Spacer()
                if page == .color || page == .size {
                    Button("คืนค่าเริ่มต้น", action: reset).buttonStyle(.plain).font(.system(size: 11, weight: .medium))
                }
            }
            switch page {
            case .color: color
            case .size: size
            case .music: music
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
        row("ธีม") {
            ForEach(ThemeChoice.allCases) { choice in
                let t = choice.theme(cover: media.coverTheme), on = state.themeChoice == choice
                Button { state.themeChoice = choice } label: {
                    Circle()
                        .fill(LinearGradient(colors: [t.accent, t.base], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay { if choice == .cover { Image(systemName: "music.note").font(.system(size: 10, weight: .bold)) } }
                        .frame(width: 22, height: 22)
                        .padding(3)
                        .overlay(Circle().strokeBorder(.white.opacity(on ? 1 : 0), lineWidth: 2))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain).help(choice.name)
                .accessibilityLabel(choice.name).accessibilityAddTraits(on ? .isSelected : [])
            }
            Text(state.themeChoice.name).foregroundStyle(.white.opacity(0.75)).padding(.leading, 4)
        }
        row("ความใส") {
            BarSlider(value: state.clarity, label: "ความใส", valueText: percent(state.clarity)) { state.clarity = $0 }
            value(percent(state.clarity))
        }
        row("กระจก") {
            Choice(title: "ฝ้า", selected: !state.clearGlass) { state.clearGlass = false }
            Choice(title: "ใส", selected: state.clearGlass) { state.clearGlass = true }
            Text(state.clearGlass ? "เห็นด้านหลังคมชัด" : "เบลอด้านหลัง").foregroundStyle(.white.opacity(0.75))
        }
        if reduceTransparency {
            Text("macOS เปิด “ลดความโปร่งใส” อยู่ แถบจึงเป็นสีทึบ").font(.system(size: 11)).foregroundStyle(.white.opacity(0.75))
        }
    }

    @ViewBuilder private var size: some View {
        let bar = state.collapsedSize(hasMedia: false)
        slider("กว้าง", $state.barWidth, NotchState.barWidths, text: "\(Int(bar.width))")
        slider("สูง", $state.barScale, NotchState.barScales, text: "\(Int(bar.height))")
        // Applied on release: resizing while dragging would move the slider under the pointer.
        slider("ตอนขยาย", $state.panelScale, NotchState.panelScales, text: percent(state.panelScale), live: false)
        HStack(alignment: .top, spacing: 10) {
            Text("ตัวอย่างแถบตอนหุบ").font(.system(size: 11)).foregroundStyle(.white.opacity(0.75))
            NotchShape(bottom: 9, flare: 5).fill(.white.opacity(0.28))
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
            case .off: Choice(title: "เชื่อมต่อ", selected: true) { spotify.link() }
            case .closed: Choice(title: "เปิด Spotify", selected: true) { spotify.link() }
            case .denied: Choice(title: "ตั้งค่าสิทธิ์", selected: true) { spotify.openPermissionSettings() }
            case .idle, .connected: EmptyView()
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.1)))
        if spotify.linked {
            HStack {
                Text("ถ้ามีวิดีโอหรือเสียงอื่นเล่นอยู่ขณะ Spotify หยุด แถบจะสลับไปคุมอันนั้นให้")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Choice(title: "ยกเลิกการเชื่อมต่อ", selected: false) { spotify.unlink() }
            }
        }
    }

    private var spotifyText: (String, String) {
        switch spotify.status {
        case .notInstalled: ("ไม่พบ Spotify", "ติดตั้งแอป Spotify บนเครื่องนี้ก่อน")
        case .off: ("เชื่อมต่อกับ Spotify", "คุมแอป Spotify ในเครื่องนี้โดยตรง พร้อมปุ่มสุ่มและเล่นซ้ำ macOS จะถามสิทธิ์ในครั้งแรก")
        case .closed: ("Spotify ปิดอยู่", "เชื่อมต่อไว้แล้ว เปิด Spotify เมื่อไรจะใช้ได้ทันที")
        case .idle: ("เชื่อมต่อแล้ว", "ยังไม่ได้เลือกเพลงใน Spotify")
        case .connected: ("เชื่อมต่อแล้ว", spotify.state.map { "\($0.title) · \($0.artist)" } ?? "")
        case .denied: ("ยังไม่ได้รับสิทธิ์", "เปิดสวิตช์ Spotify ใต้ชื่อ NotchHub ในหน้า Automation")
        }
    }

    @ViewBuilder private var general: some View {
        LoginToggle().toggleStyle(.checkbox).padding(.top, 6)
        Button { NSApp.terminate(nil) } label: {
            Text("ออกจาก NotchHub").font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12).frame(height: 26).background(Capsule().fill(.white.opacity(0.18))).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: Pieces

    private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
    private func value(_ text: String) -> some View { Text(text).monospacedDigit().frame(width: 40, alignment: .trailing) }

    private func row<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 12, weight: .semibold)).frame(width: 60, alignment: .leading)
            content()
        }
        .frame(height: 28)
    }

    private func slider(_ title: String, _ binding: Binding<Double>, _ range: ClosedRange<Double>, text: String, live: Bool = true) -> some View {
        let span = range.upperBound - range.lowerBound
        return HStack(spacing: 6) {
            Text(title).font(.system(size: 12, weight: .semibold)).frame(width: 60, alignment: .leading)
            BarSlider(value: (binding.wrappedValue - range.lowerBound) / span, label: title, valueText: text, live: live) {
                binding.wrappedValue = range.lowerBound + $0 * span
            }
            value(text)
        }
        .frame(height: 20)
    }
}
