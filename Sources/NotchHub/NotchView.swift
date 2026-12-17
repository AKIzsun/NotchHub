import NotchCore
import ServiceManagement
import SwiftUI

struct NotchView: View {
    @ObservedObject var state: NotchState
    @ObservedObject var media: MediaService
    let volume: VolumeService
    let clipboard: ClipboardService
    let shelf: ShelfService
    let calendar: CalendarService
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
        .id(state.language)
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
        HStack(spacing: 12) {
            if state.showsSettings {
                SettingsView(state: state, media: media, spotify: media.spotify, calendar: calendar)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 10) {
                    MediaView(media: media, spotify: media.spotify, volume: volume)
                    ShelfView(shelf: shelf, state: state)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if state.side != .none {
                    Group {
                        if state.side == .calendar { CalendarView(calendar: calendar) } else { ClipboardView(clipboard: clipboard) }
                    }
                    .frame(width: 220)
                    .frame(maxHeight: .infinity)
                }
            }
            rail
        }
        .padding(.top, state.cameraWidth > 0 ? state.barHeight + 4 : 14)
        .padding(.leading, 22)
        .padding(.trailing, 16)
        .padding(.bottom, 16)
        // Below 100% everything shrinks together, because the content would not fit otherwise.
        .frame(width: state.expandedSize.width / shrink, height: state.expandedSize.height / shrink)
        .scaleEffect(shrink, anchor: .center)
        .frame(width: state.expandedSize.width, height: state.expandedSize.height)
    }

    /// The functions, down the right edge. Pressing the open one again leaves only music and files.
    private var rail: some View {
        VStack(spacing: 6) {
            RailButton(icon: "calendar", label: L("ปฏิทิน", "Calendar"), on: !state.showsSettings && state.side == .calendar) { toggle(.calendar) }
            RailButton(icon: "doc.on.clipboard", label: L("ประวัติ Clipboard", "Clipboard history"), on: !state.showsSettings && state.side == .clipboard) { toggle(.clipboard) }
            Spacer(minLength: 0)
            RailButton(icon: "gearshape", label: L("ตั้งค่า", "Settings"), on: state.showsSettings) { state.showsSettings.toggle() }
        }
    }

    private func toggle(_ side: Side) {
        if state.showsSettings {
            state.showsSettings = false
            state.side = side
        } else {
            state.side = state.side == side ? .none : side
        }
    }
}

private struct RailButton: View {
    let icon: String
    let label: String
    let on: Bool
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold))
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(on ? 0.22 : hovering ? 0.12 : 0)))
                .foregroundStyle(.white.opacity(on || hovering ? 1 : 0.7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(label).accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct LoginToggle: View {
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    var body: some View {
        Toggle(L("เปิดเมื่อเข้าสู่ระบบ", "Open at login"), isOn: Binding(get: { opensAtLogin }, set: { on in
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
        Button(L("ออกจาก NotchHub", "Quit NotchHub")) { NSApp.terminate(nil) }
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
    @Environment(\.theme) private var theme
    private let coverSize: CGFloat = 84

    var body: some View {
        if let now = media.current {
            player(now)
        } else {
            HStack(spacing: 10) {
                Image(systemName: media.helperFailed ? "exclamationmark.triangle" : "music.note").foregroundStyle(.white.opacity(0.6))
                Text(media.helperFailed ? L("อ่านข้อมูลสื่อไม่ได้", "Can’t read media") : L("ยังไม่มีอะไรเล่นอยู่", "Nothing is playing"))
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                    .help(media.helperFailed ? L("macOS รุ่นนี้อาจเปลี่ยนวิธีเข้าถึงสื่อ ปุ่มปรับเสียงยังใช้ได้", "This macOS version may have changed media access. Volume still works.") : "")
                Spacer(minLength: 0)
                volumeControl.frame(width: 120)
            }
            .frame(height: 28)
        }
    }

    private func player(_ now: NowPlaying) -> some View {
        HStack(spacing: 14) {
            Button { media.openPlayer() } label: {
                Cover(image: media.cover, size: coverSize, radius: 12)
                    .overlay(alignment: .bottomTrailing) {
                        // Shows at a glance whether this is Spotify or the browser.
                        if let icon = appIcon(now) { Image(nsImage: icon).resizable().frame(width: 24, height: 24).offset(x: 5, y: 5) }
                    }
            }
            .buttonStyle(.plain).help(L("เปิดแอปที่กำลังเล่น", "Open the playing app")).accessibilityLabel(L("เปิดแอปที่กำลังเล่น", "Open the playing app"))
            VStack(alignment: .leading, spacing: 0) {
                Text(now.title.isEmpty ? L("ไม่มีชื่อ", "Untitled") : now.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text(now.artist).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                Spacer(minLength: 0)
                HStack(spacing: 2) {
                    if let state = spotifyState(now) {
                        toggle("shuffle", L("สุ่มเพลง", "Shuffle"), on: state.shuffling) { spotify.toggleShuffle() }
                    }
                    IconButton(icon: "backward.fill", label: L("ก่อนหน้า", "Previous"), size: 13) { media.send(.previous) }
                    IconButton(icon: now.isPlaying ? "pause.fill" : "play.fill", label: now.isPlaying ? L("หยุดชั่วคราว", "Pause") : L("เล่น", "Play"), size: 18, box: 32) { media.togglePlay() }
                    IconButton(icon: "forward.fill", label: L("ถัดไป", "Next"), size: 13) { media.send(.next) }
                    if let state = spotifyState(now) {
                        toggle("repeat", L("เล่นซ้ำ", "Repeat"), on: state.repeating) { spotify.toggleRepeat() }
                    }
                    Spacer(minLength: 8)
                    volumeControl.frame(maxWidth: 110)
                }
                if now.duration > 0 {
                    TimelineView(.periodic(from: .now, by: 0.5)) { context in
                        let position = now.position(at: context.date)
                        HStack(spacing: 8) {
                            Text(clock(position))
                            BarSlider(value: position / now.duration, label: L("ตำแหน่งเวลา", "Position"), valueText: clock(position), live: false) {
                                media.seek(to: $0 * now.duration)
                            }
                            Text(clock(now.duration))
                        }
                        .font(.system(size: 10).monospacedDigit()).foregroundStyle(.white.opacity(0.75))
                    }
                }
            }
        }
        .frame(height: coverSize)
    }

    private func appIcon(_ now: NowPlaying) -> NSImage? {
        now.bundleID.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    /// Shuffle and repeat only exist when Spotify itself is being controlled.
    private func spotifyState(_ now: NowPlaying) -> SpotifyState? {
        now.bundleID == SpotifyState.bundleID && spotify.status == .connected ? spotify.state : nil
    }

    private func toggle(_ icon: String, _ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        IconButton(icon: icon, label: label, size: 11, box: 24, action: action)
            .foregroundStyle(on ? theme.accent : .white.opacity(0.55))
            .overlay(alignment: .bottom) { Circle().fill(theme.accent).frame(width: 4, height: 4).opacity(on ? 1 : 0) }
            .accessibilityValue(on ? L("เปิด", "On") : L("ปิด", "Off"))
    }

    private var volumeControl: some View {
        HStack(spacing: 2) {
            IconButton(icon: volume.muted || volume.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                       label: volume.muted ? L("เปิดเสียง", "Unmute") : L("ปิดเสียง", "Mute"), size: 11, box: 24) { volume.setMuted(!volume.muted) }
            BarSlider(value: volume.muted ? 0 : Double(volume.volume), label: L("ระดับเสียง", "Volume"),
                      valueText: "\(Int((volume.volume * 100).rounded()))%") { volume.set(Float($0)) }
        }
        .disabled(!volume.available)
        .opacity(volume.available ? 1 : 0.5)
        .help(volume.available ? L("ระดับเสียง", "Volume") + " \(volume.muted ? 0 : Int((volume.volume * 100).rounded()))%" : L("อุปกรณ์เสียงนี้ปรับจากเครื่องไม่ได้", "This audio device can’t be adjusted from the Mac"))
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
            HStack {
                Text("Clipboard").font(.system(size: 13, weight: .semibold))
                Spacer()
                if !clipboard.items.isEmpty {
                    Button(confirmClear ? L("กดอีกครั้งเพื่อลบหมด", "Press again to clear") : L("ล้างทั้งหมด", "Clear all")) {
                        if confirmClear { clipboard.removeAll() }
                        confirmClear.toggle()
                    }
                    .buttonStyle(.plain).font(.system(size: 11, weight: .medium))
                    .foregroundStyle(confirmClear ? Color(red: 1, green: 0.5, blue: 0.45) : .white.opacity(0.75))
                }
            }
            .frame(height: 22)
            HStack(spacing: 2) {
                ForEach(ClipboardHistory.retentionChoices, id: \.self) { hours in
                    let on = clipboard.retentionHours == hours
                    Button { clipboard.retentionHours = hours } label: {
                        Text("\(hours)").font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .frame(maxWidth: .infinity).frame(height: 22)
                            .background(Capsule().fill(on ? theme.accent : .white.opacity(0.08)))
                            .foregroundStyle(on ? .black : .white.opacity(0.85))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("\(hours) ชั่วโมง", "\(hours) hours")).accessibilityAddTraits(on ? .isSelected : [])
                }
                Text(L("ชม.", "hrs")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).padding(.leading, 4)
            }
            .help(L("เก็บประวัติย้อนหลังกี่ชั่วโมง", "How many hours of history to keep"))
            if clipboard.access != .allowed { permission }
            if clipboard.items.isEmpty {
                if clipboard.access == .allowed {
                    EmptyMessage(icon: "doc.on.clipboard", title: L("ยังไม่มีประวัติ", "No history yet"), detail: L("คัดลอกข้อความ รูป หรือไฟล์ แล้วจะมาอยู่ที่นี่", "Copied text, images and files appear here"))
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
        VStack(alignment: .leading, spacing: 8) {
            Text(L("ต้องเลือก “อนุญาต” ให้ NotchHub ในหน้าตั้งค่าก่อน จึงจะเก็บประวัติได้", "Choose “Allow” for NotchHub in System Settings to keep history"))
                .font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
            Choice(title: L("ตั้งค่าสิทธิ์", "Open Settings"), selected: true) { clipboard.requestAccess() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                    if copied { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).accessibilityLabel(L("คัดลอกแล้ว", "Copied")) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("คลิกเพื่อคัดลอก", "Click to copy"))
            IconButton(icon: "xmark", label: L("ลบรายการนี้", "Delete this item"), size: 9, box: 20) { clipboard.remove(item.id) }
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
        case .image: return L("รูปภาพ", "Image")
        case .files(let paths):
            let first = (paths.first.map { ($0 as NSString).lastPathComponent }) ?? ""
            return paths.count > 1 ? L("\(first) และอีก \(paths.count - 1) ไฟล์", "\(first) and \(paths.count - 1) more") : first
        }
    }

    private var detail: String {
        let time = item.date.formatted(Calendar.current.isDateInToday(item.date)
            ? .dateTime.hour().minute().locale(Language.current.locale) : .dateTime.weekday(.abbreviated).hour().minute().locale(Language.current.locale))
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
                EmptyMessage(icon: "tray.and.arrow.down", title: L("ลากไฟล์หรือรูปมาวางที่นี่", "Drop files or images here"),
                             detail: L("ไฟล์จริงยังอยู่ที่เดิมจนกว่าจะลากออก\nลากออกเพื่อย้าย · กด Option ค้างเพื่อคัดลอก", "Files stay where they are until you drag them out\nDrag out to move · hold Option to copy"))
            } else {
                HStack(spacing: 12) {
                    Text(shelf.selection.isEmpty ? L("\(shelf.items.count) รายการ", "\(shelf.items.count) item\(shelf.items.count == 1 ? "" : "s")") : L("เลือก \(shelf.selection.count) จาก \(shelf.items.count)", "\(shelf.selection.count) of \(shelf.items.count) selected"))
                        .foregroundStyle(.white.opacity(0.65))
                    Spacer()
                    Button(shelf.selection.count == shelf.items.count ? L("ไม่เลือก", "Deselect") : L("เลือกทั้งหมด", "Select all")) { shelf.toggleAll() }
                    Button(shelf.selection.isEmpty ? L("เอาออกทั้งหมด", "Remove all") : L("เอาออก", "Remove")) {
                        shelf.remove(shelf.selection.isEmpty ? Set(shelf.items.map(\.id)) : shelf.selection)
                    }
                    .help(L("เอาออกจากที่ฝากเท่านั้น ไฟล์ต้นฉบับไม่ถูกลบ", "Only removes it from here. The original file is not deleted."))
                }
                .font(.system(size: 11, weight: .medium)).buttonStyle(.plain)
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 6)], spacing: 6) {
                        ForEach(shelf.items) { ShelfCell(item: $0, shelf: shelf) }
                    }
                }
            }
            if let message = shelf.message {
                Text(message).font(.system(size: 11)).foregroundStyle(.white.opacity(0.75)).padding(.bottom, shelf.items.isEmpty ? 10 : 0)
            }
        }
        .padding(shelf.items.isEmpty ? 0 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(state.dropTargeted ? 0.16 : 0.06)))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(.white.opacity(state.dropTargeted ? 0.9 : 0.22), style: StrokeStyle(lineWidth: state.dropTargeted ? 1.5 : 1, dash: [6, 4]))
                .allowsHitTesting(false)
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
            Image(nsImage: shelf.thumbnails[item.id] ?? NSImage()).resizable().scaledToFit().frame(width: 44, height: 36)
            Text(item.url.lastPathComponent).font(.system(size: 10)).lineLimit(1).truncationMode(.middle)
        }
        .padding(5).frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(on ? 0.22 : hovering ? 0.1 : 0)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(theme.accent.opacity(on ? 0.8 : 0)))
        .opacity(item.exists ? 1 : 0.35)
        .overlay { FileDragArea(id: item.id, shelf: shelf) }
        .overlay(alignment: .topTrailing) {
            if hovering { IconButton(icon: "xmark.circle.fill", label: L("เอาออก", "Remove"), size: 13, box: 20) { shelf.remove([item.id]) } }
        }
        .onHover { hovering = $0 }
        .help(item.exists ? L("\(item.path)\nลากออกเพื่อย้าย กด Option ค้างเพื่อคัดลอก", "\(item.path)\nDrag out to move, hold Option to copy") : L("ไม่พบไฟล์นี้แล้ว: \(item.path)", "File no longer found: \(item.path)"))
        .contextMenu {
            Button(L("แสดงใน Finder", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            Button(L("เอาออกจากที่ฝาก", "Remove from shelf")) { shelf.remove([item.id]) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { shelf.toggle(item.id) }
    }
}
