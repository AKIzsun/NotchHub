import NotchCore
import ServiceManagement
import SwiftUI

struct NotchView: View {
    @ObservedObject var state: NotchState
    @ObservedObject var media: MediaService
    let volume: VolumeService
    let clipboard: ClipboardService
    let shelf: ShelfService
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let size = state.expanded ? state.expandedSize : state.collapsedSize(hasMedia: media.current != nil)
        let theme = state.themeChoice.theme(cover: media.coverTheme)
        // A camera notch is black, so the closed bar has to match it.
        let matchCamera = state.cameraWidth > 0 && !state.expanded
        let glass = state.clarity > 0 && !matchCamera && !reduceTransparency
        // Glass runs straight into the screen edge; the outward curves only suit a solid bar.
        let flare: CGFloat = glass ? 0 : state.expanded ? 10 : min(5, size.height / 3)
        let shape = NotchShape(bottom: state.expanded ? 22 : min(9, size.height / 2), flare: flare)
        ZStack(alignment: .top) {
            if state.hiddenForFullScreen && !state.expanded {
                shape.fill(.black.opacity(0.02))
            } else {
                GlassBackground(shape: shape, clarity: matchCamera ? 0 : state.clarity, clear: state.clearGlass, base: matchCamera ? .black : theme.base)
                    // Push the glass's shiny top rim off the screen, so the bar looks attached to the edge.
                    .padding(.top, glass ? -24 : 0)
            }
            if state.expanded {
                expanded.compositingGroup().shadow(color: .black.opacity(0.55 * state.clarity), radius: 2, y: 0.5).transition(.opacity)
            } else if !state.hiddenForFullScreen, let now = media.current, size.height >= NotchState.minimumContentHeight {
                collapsed(now).compositingGroup().shadow(color: .black.opacity(0.55 * state.clarity), radius: 2, y: 0.5).transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .environment(\.theme, theme)
        .animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.12), value: state.expanded)
        .contextMenu { SettingsItems() }
    }

    private func collapsed(_ now: NowPlaying) -> some View {
        let size = state.collapsedSize(hasMedia: true), height = size.height
        let accent = state.themeChoice.theme(cover: media.coverTheme).accent
        let side = min(height - (height < 24 ? 5 : 10), 34)
        return HStack(spacing: 7) {
            Cover(image: media.cover, size: side, radius: min(4, side / 4))
            if state.cameraWidth == 0 && size.width >= 140 && height >= 18 {
                Text(now.title).font(.system(size: min(max(height * 0.37, 10), 14), weight: .medium))
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer()
            }
            if now.isPlaying {
                PlayingBars(animated: !reduceMotion, color: accent).frame(width: 14, height: min(11, side))
            } else {
                Image(systemName: "pause.fill").font(.system(size: min(10, side), weight: .semibold)).foregroundStyle(accent)
            }
        }
        .padding(.horizontal, size.width < 140 ? 9 : 14)
        .frame(height: height)
        .accessibilityElement(children: .combine)
    }

    private var shrink: CGFloat { min(state.panelScale, 1) }

    private var expanded: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                TabButton(tab: .media, icon: "play.circle", title: "สื่อ", state: state)
                TabButton(tab: .clipboard, icon: "doc.on.clipboard", title: "Clipboard", state: state)
                TabButton(tab: .shelf, icon: "tray.full", title: "ฝากไฟล์", state: state)
                Spacer()
                IconButton(icon: state.tab == .settings ? "gearshape.fill" : "gearshape", label: "ตั้งค่า") {
                    state.tab = state.tab == .settings ? .media : .settings
                }
            }
            Group {
                switch state.tab {
                case .media: MediaView(media: media, spotify: media.spotify, volume: volume, coverSize: 116 * max(state.panelScale, 1))
                case .clipboard: ClipboardView(clipboard: clipboard)
                case .shelf: ShelfView(shelf: shelf, state: state)
                case .settings: SettingsView(state: state, media: media, spotify: media.spotify)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.top, state.cameraWidth > 0 ? state.barHeight + 4 : 12)
        .padding([.horizontal, .bottom], 16)
        .padding(.horizontal, 10)
        // Below 100% everything shrinks together, because the content would not fit otherwise.
        .frame(width: state.expandedSize.width / shrink, height: state.expandedSize.height / shrink)
        .scaleEffect(shrink, anchor: .center)
        .frame(width: state.expandedSize.width, height: state.expandedSize.height)
    }
}

private struct TabButton: View {
    let tab: Tab
    let icon: String
    let title: String
    @ObservedObject var state: NotchState
    var body: some View {
        let on = state.tab == tab
        Button { state.tab = tab } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 11).frame(height: 26)
                .background(Capsule().fill(.white.opacity(on ? 0.18 : 0)))
                .foregroundStyle(.white.opacity(on ? 1 : 0.65))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct LoginToggle: View {
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    var body: some View {
        Toggle("เปิดเมื่อเข้าสู่ระบบ", isOn: Binding(get: { opensAtLogin }, set: { on in
            do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch {
                NSLog("NotchHub: login item: %@", error.localizedDescription)
            }
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }))
    }
}

private struct SettingsItems: View {
    var body: some View {
        LoginToggle()
        Divider()
        Button("ออกจาก NotchHub") { NSApp.terminate(nil) }
    }
}

struct Cover: View {
    let image: NSImage?
    let size: CGFloat
    let radius: CGFloat
    var body: some View {
        ZStack {
            Rectangle().fill(.white.opacity(0.12))
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note").font(.system(size: size * 0.45)).foregroundStyle(.white.opacity(0.6))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: - Media

struct MediaView: View {
    @ObservedObject var media: MediaService
    @ObservedObject var spotify: SpotifyService
    @ObservedObject var volume: VolumeService
    var coverSize: CGFloat
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 8) {
            if let now = media.current {
                player(now)
            } else if media.helperFailed {
                EmptyMessage(icon: "exclamationmark.triangle", title: "อ่านข้อมูลสื่อไม่ได้",
                             detail: "macOS รุ่นนี้อาจเปลี่ยนวิธีเข้าถึงสื่อ ปุ่มปรับเสียงยังใช้ได้")
            } else {
                EmptyMessage(icon: "play.circle", title: "ยังไม่มีอะไรเล่นอยู่", detail: "เปิดเพลงหรือวิดีโอ แล้วจะคุมได้จากตรงนี้")
            }
            volumeRow
        }
    }

    private func player(_ now: NowPlaying) -> some View {
        HStack(spacing: 16) {
            Button { media.openPlayer() } label: { Cover(image: media.cover, size: coverSize, radius: 12) }
                .buttonStyle(.plain).help("เปิดแอปที่กำลังเล่น").accessibilityLabel("เปิดแอปที่กำลังเล่น")
            VStack(alignment: .leading, spacing: 2) {
                Text(now.title.isEmpty ? "ไม่มีชื่อ" : now.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                Text(now.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                Spacer(minLength: 0)
                HStack(spacing: 14) {
                    if let state = spotifyState(now) {
                        toggle("shuffle", "สุ่มเพลง", on: state.shuffling) { spotify.toggleShuffle() }
                    }
                    IconButton(icon: "backward.fill", label: "ก่อนหน้า", size: 16, box: 34) { media.send(.previous) }
                    IconButton(icon: now.isPlaying ? "pause.fill" : "play.fill", label: now.isPlaying ? "หยุดชั่วคราว" : "เล่น", size: 22, box: 42) { media.togglePlay() }
                    IconButton(icon: "forward.fill", label: "ถัดไป", size: 16, box: 34) { media.send(.next) }
                    if let state = spotifyState(now) {
                        toggle("repeat", "เล่นซ้ำ", on: state.repeating) { spotify.toggleRepeat() }
                    }
                }
                .frame(maxWidth: .infinity)
                if now.duration > 0 {
                    TimelineView(.periodic(from: .now, by: 0.5)) { context in
                        let position = now.position(at: context.date)
                        HStack(spacing: 8) {
                            Text(clock(position))
                            BarSlider(value: position / now.duration, label: "ตำแหน่งเวลา", valueText: clock(position), live: false) {
                                media.seek(to: $0 * now.duration)
                            }
                            Text(clock(now.duration))
                        }
                        .font(.system(size: 11).monospacedDigit()).foregroundStyle(.white.opacity(0.75))
                    }
                }
            }
        }
        .frame(height: coverSize)
        .frame(maxHeight: .infinity)
    }

    /// Shuffle and repeat only exist when Spotify itself is being controlled.
    private func spotifyState(_ now: NowPlaying) -> SpotifyState? {
        now.bundleID == SpotifyState.bundleID && spotify.status == .connected ? spotify.state : nil
    }

    private func toggle(_ icon: String, _ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        IconButton(icon: icon, label: label, size: 13, box: 28, action: action)
            .foregroundStyle(on ? theme.accent : .white.opacity(0.55))
            .overlay(alignment: .bottom) { Circle().fill(theme.accent).frame(width: 4, height: 4).opacity(on ? 1 : 0) }
            .accessibilityValue(on ? "เปิด" : "ปิด")
    }

    private var volumeRow: some View {
        HStack(spacing: 8) {
            IconButton(icon: volume.muted || volume.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                       label: volume.muted ? "เปิดเสียง" : "ปิดเสียง", size: 12, box: 24) { volume.setMuted(!volume.muted) }
            BarSlider(value: volume.muted ? 0 : Double(volume.volume), label: "ระดับเสียง",
                      valueText: "\(Int((volume.volume * 100).rounded()))%") { volume.set(Float($0)) }
            Text(volume.available ? "\(volume.muted ? 0 : Int((volume.volume * 100).rounded()))%" : "ปรับไม่ได้")
                .font(.system(size: 11).monospacedDigit()).foregroundStyle(.white.opacity(0.75)).frame(minWidth: 34, alignment: .trailing)
        }
        .disabled(!volume.available)
        .opacity(volume.available ? 1 : 0.5)
    }

    private func clock(_ seconds: Double) -> String {
        let s = Int(seconds)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Clipboard

struct ClipboardView: View {
    @ObservedObject var clipboard: ClipboardService
    @Environment(\.theme) private var theme
    @State private var copied: ClipItem.Content?
    @State private var confirmClear = false

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 2) {
                Text("เก็บย้อนหลัง").font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).padding(.trailing, 4)
                ForEach(ClipboardHistory.retentionChoices, id: \.self) { hours in
                    let on = clipboard.retentionHours == hours
                    Button { clipboard.retentionHours = hours } label: {
                        Text("\(hours)").font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .frame(width: 30, height: 22)
                            .background(Capsule().fill(on ? theme.accent : .white.opacity(0.08)))
                            .foregroundStyle(on ? .black : .white.opacity(0.85))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(hours) ชั่วโมง").accessibilityAddTraits(on ? .isSelected : [])
                }
                Text("ชม.").font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).padding(.leading, 4)
                Spacer()
                if !clipboard.items.isEmpty {
                    Button(confirmClear ? "กดอีกครั้งเพื่อลบหมด" : "ล้างทั้งหมด") {
                        if confirmClear { clipboard.removeAll() }
                        confirmClear.toggle()
                    }
                    .buttonStyle(.plain).font(.system(size: 11, weight: .medium))
                    .foregroundStyle(confirmClear ? Color(red: 1, green: 0.5, blue: 0.45) : .white.opacity(0.75))
                }
            }
            if clipboard.access != .allowed { permission }
            if clipboard.items.isEmpty {
                if clipboard.access == .allowed {
                    EmptyMessage(icon: "doc.on.clipboard", title: "ยังไม่มีประวัติ", detail: "คัดลอกข้อความ รูป หรือไฟล์ แล้วจะมาอยู่ที่นี่")
                } else {
                    Spacer(minLength: 0)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(clipboard.items) { item in
                            ClipRow(item: item, clipboard: clipboard, copied: copied == item.content) {
                                clipboard.copy(item)
                                copied = item.content
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if copied == item.content { copied = nil } }
                            }
                        }
                    }
                }
            }
        }
    }

    private var permission: some View {
        HStack {
            Text("ต้องอนุญาตก่อนจึงจะเก็บประวัติได้: เลือก “อนุญาต” ให้ NotchHub ในหน้าตั้งค่า")
                .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button { clipboard.requestAccess() } label: {
                Text("ตั้งค่าสิทธิ์").font(.system(size: 12, weight: .semibold)).foregroundStyle(.black)
                    .padding(.horizontal, 12).frame(height: 26).background(Capsule().fill(.white))
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.1)))
    }
}

private struct ClipRow: View {
    let item: ClipItem
    let clipboard: ClipboardService
    let copied: Bool
    let copy: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Button(action: copy) {
                HStack(spacing: 10) {
                    icon.frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.system(size: 12)).lineLimit(1)
                        Text(detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if copied { Label("คัดลอกแล้ว", systemImage: "checkmark").font(.system(size: 11, weight: .semibold)) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("คลิกเพื่อคัดลอก")
            IconButton(icon: "xmark", label: "ลบรายการนี้", size: 9, box: 20) { clipboard.remove(item.id) }
                .opacity(hovering ? 1 : 0)
        }
        .padding(.horizontal, 6).frame(height: 38)
        .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(hovering ? 0.1 : 0)))
        .onHover { hovering = $0 }
    }

    @ViewBuilder private var icon: some View {
        switch item.content {
        case .text: Image(systemName: "text.alignleft").foregroundStyle(.white.opacity(0.6))
        case .image(let name): ClipThumbnail(url: clipboard.imageURL(name))
        case .files(let paths): Image(nsImage: NSWorkspace.shared.icon(forFile: paths.first ?? "")).resizable()
        }
    }

    private var title: String {
        switch item.content {
        case .text(let t): return t.prefix(300).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        case .image: return "รูปภาพ"
        case .files(let paths):
            let first = (paths.first.map { ($0 as NSString).lastPathComponent }) ?? ""
            return paths.count > 1 ? "\(first) และอีก \(paths.count - 1) ไฟล์" : first
        }
    }

    private var detail: String {
        let time = item.date.formatted(Calendar.current.isDateInToday(item.date)
            ? .dateTime.hour().minute() : .dateTime.weekday(.abbreviated).hour().minute())
        return [time, item.sourceApp].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Decodes a small version off the main thread.
private struct ClipThumbnail: View {
    let url: URL
    @State private var image: CGImage?
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.1))
            if let image { Image(decorative: image, scale: 2).resizable().scaledToFill() }
        }
        .frame(width: 30, height: 30)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .task(id: url) {
            image = await Task.detached {
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 90] as CFDictionary)
            }.value
        }
    }
}

// MARK: - Shelf

struct ShelfView: View {
    @ObservedObject var shelf: ShelfService
    @ObservedObject var state: NotchState

    var body: some View {
        VStack(spacing: 8) {
            if shelf.items.isEmpty {
                EmptyMessage(icon: "tray.and.arrow.down", title: "ลากไฟล์หรือรูปมาวางที่นี่",
                             detail: "ไฟล์จริงยังอยู่ที่เดิม จนกว่าจะลากออกไปวางที่ใหม่")
            } else {
                HStack(spacing: 12) {
                    Text(shelf.selection.isEmpty ? "\(shelf.items.count) รายการ" : "เลือก \(shelf.selection.count) จาก \(shelf.items.count)")
                        .foregroundStyle(.white.opacity(0.65))
                    Spacer()
                    Button(shelf.selection.count == shelf.items.count ? "ไม่เลือก" : "เลือกทั้งหมด") { shelf.toggleAll() }
                    Button(shelf.selection.isEmpty ? "เอาออกทั้งหมด" : "เอาออก") {
                        shelf.remove(shelf.selection.isEmpty ? Set(shelf.items.map(\.id)) : shelf.selection)
                    }
                    .help("เอาออกจากที่ฝากเท่านั้น ไฟล์ต้นฉบับไม่ถูกลบ")
                }
                .font(.system(size: 11, weight: .medium)).buttonStyle(.plain)
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 6)], spacing: 6) {
                        ForEach(shelf.items) { ShelfCell(item: $0, shelf: shelf) }
                    }
                }
                Text(shelf.message ?? "ลากออกเพื่อย้าย · กด Option ค้างเพื่อคัดลอก · คลิกเพื่อเลือกหลายไฟล์")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
            }
        }
        .overlay {
            if state.dropTargeted {
                RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.08))).padding(-6).allowsHitTesting(false)
            }
        }
    }
}

private struct ShelfCell: View {
    let item: ShelfItem
    @ObservedObject var shelf: ShelfService
    @Environment(\.theme) private var theme
    @State private var hovering = false

    var body: some View {
        let on = shelf.selection.contains(item.id)
        VStack(spacing: 4) {
            Image(nsImage: shelf.thumbnails[item.id] ?? NSImage()).resizable().scaledToFit().frame(width: 48, height: 44)
            Text(item.url.lastPathComponent).font(.system(size: 10)).lineLimit(1).truncationMode(.middle)
        }
        .padding(6).frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(on ? 0.22 : hovering ? 0.1 : 0)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(theme.accent.opacity(on ? 0.8 : 0)))
        .opacity(item.exists ? 1 : 0.35)
        .overlay { FileDragArea(id: item.id, shelf: shelf) }
        .overlay(alignment: .topTrailing) {
            if hovering { IconButton(icon: "xmark.circle.fill", label: "เอาออก", size: 13, box: 20) { shelf.remove([item.id]) } }
        }
        .onHover { hovering = $0 }
        .help(item.exists ? item.path : "ไม่พบไฟล์นี้แล้ว: \(item.path)")
        .contextMenu {
            Button("แสดงใน Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            Button("เอาออกจากที่ฝาก") { shelf.remove([item.id]) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { shelf.toggle(item.id) }
    }
}
