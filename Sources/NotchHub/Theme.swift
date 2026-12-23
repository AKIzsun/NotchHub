import AppKit
import NotchCore
import SwiftUI

/// `base` is dark enough for white text; `accent` is light enough for black text.
struct Theme: Equatable {
    var base: Color
    var accent: Color

    static let black = Theme(base: .black, accent: .white)
    static let graphite = Theme(base: Color(white: 0.2), accent: Color(white: 0.9))

    init(base: Color, accent: Color) {
        self.base = base
        self.accent = accent
    }

    init(hue: Double, saturation: Double = 1) {
        base = Color(hue: hue, saturation: 0.75 * saturation, brightness: 0.22)
        accent = Color(hue: hue, saturation: 0.42 * saturation, brightness: 1)
    }

    init(_ color: MixedColor) {
        base = Color(color.base)
        accent = Color(color.accent)
    }
}

extension Color {
    init(_ c: RGB) { self.init(.sRGB, red: c.red, green: c.green, blue: c.blue) }
}

enum ThemeChoice: String, CaseIterable, Identifiable {
    case black, graphite, blue, purple, pink, red, orange, green, cover, custom
    var id: String { rawValue }

    var name: String {
        switch self {
        case .black: L("ดำ", "Black")
        case .graphite: L("เทา", "Graphite")
        case .blue: L("น้ำเงิน", "Blue")
        case .purple: L("ม่วง", "Purple")
        case .pink: L("ชมพู", "Pink")
        case .red: L("แดง", "Red")
        case .orange: L("ส้ม", "Orange")
        case .green: L("เขียว", "Green")
        case .cover: L("ตามปกเพลง", "Match cover")
        case .custom: L("สีผสมเอง", "Custom")
        }
    }

    /// Marks the themes whose colour can change.
    var icon: String? { self == .cover ? "music.note" : self == .custom ? "slider.horizontal.3" : nil }

    func theme(cover: Theme?, custom: MixedColor) -> Theme {
        switch self {
        case .black: .black
        case .graphite: .graphite
        case .blue: Theme(hue: 0.6)
        case .purple: Theme(hue: 0.74)
        case .pink: Theme(hue: 0.91)
        case .red: Theme(hue: 0.0)
        case .orange: Theme(hue: 0.07)
        case .green: Theme(hue: 0.39)
        case .cover: cover ?? .black
        case .custom: Theme(custom)
        }
    }
}

extension Theme {
    /// The cover's main colour, favouring vivid pixels over grey ones.
    static func from(cover: NSImage) -> Theme? {
        let side = 24
        guard let image = cover.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }

        // Group pixels by hue; averaging everything together would only give mud.
        var weight = [Double](repeating: 0, count: 12), x = weight, y = weight, saturation = weight
        for i in 0..<(side * side) {
            let c = NSColor(srgbRed: CGFloat(data[i * 4]) / 255, green: CGFloat(data[i * 4 + 1]) / 255, blue: CGFloat(data[i * 4 + 2]) / 255, alpha: 1)
            let h = Double(c.hueComponent), s = Double(c.saturationComponent), w = s * Double(c.brightnessComponent)
            let bin = min(Int(h * 12), 11)
            weight[bin] += w
            x[bin] += w * cos(h * 2 * .pi)
            y[bin] += w * sin(h * 2 * .pi)
            saturation[bin] += w * s
        }
        let best = weight.indices.max { weight[$0] < weight[$1] }!
        guard weight[best] > Double(side * side) * 0.02 else { return .graphite }
        var hue = atan2(y[best], x[best]) / (2 * .pi)
        if hue < 0 { hue += 1 }
        return Theme(hue: hue, saturation: min(1, 0.4 + saturation[best] / weight[best]))
    }
}

private struct ThemeKey: EnvironmentKey { static let defaultValue = Theme.black }
extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}
