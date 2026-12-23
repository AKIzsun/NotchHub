import Foundation

/// An sRGB colour, every channel from 0 to 1.
public struct RGB: Equatable {
    public let red, green, blue: Double
    public static let black = RGB(red: 0, green: 0, blue: 0), white = RGB(red: 1, green: 1, blue: 1)

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public init(hue: Double, saturation: Double, brightness: Double) {
        func channel(_ offset: Double) -> Double {
            let k = (offset + hue * 6).truncatingRemainder(dividingBy: 6)
            return brightness * (1 - saturation * max(0, min(k, 4 - k, 1)))
        }
        self.init(red: channel(5), green: channel(3), blue: channel(1))
    }

    /// This colour with some of another one painted over it.
    public func mixed(with other: RGB, _ amount: Double) -> RGB {
        RGB(red: red + (other.red - red) * amount, green: green + (other.green - green) * amount, blue: blue + (other.blue - blue) * amount)
    }

    /// WCAG contrast, from 1 to 21. Small text needs 4.5.
    public func contrast(with other: RGB) -> Double {
        (max(luminance, other.luminance) + 0.05) / (min(luminance, other.luminance) + 0.05)
    }

    private var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

/// A theme colour the user mixed. The text in the app is white, so the lightest panels it can make are still dark enough for that.
public struct MixedColor: Hashable {
    /// All from 0 to 1. Brightness 1 is the brightest panel whose text can still be read.
    public let hue, saturation, brightness: Double
    private static let readable = 4.5

    public init(hue: Double, saturation: Double, brightness: Double) {
        // Three decimals are finer than a slider can be set, and are the same after saving and loading.
        func tidy(_ v: Double) -> Double { (min(max(v, 0), 1) * 1000).rounded() / 1000 }
        self.hue = tidy(hue)
        self.saturation = tidy(saturation)
        self.brightness = tidy(brightness)
    }

    /// Reads what `rawValue` wrote. Anything else is nil.
    public init?(rawValue: String) {
        let parts = rawValue.split(separator: ",", omittingEmptySubsequences: false).map { Double($0) ?? -1 }
        guard parts.count == 3, parts.allSatisfy((0...1).contains) else { return nil }
        self.init(hue: parts[0], saturation: parts[1], brightness: parts[2])
    }
    public var rawValue: String { "\(hue),\(saturation),\(brightness)" }

    /// The panel.
    public var base: RGB {
        RGB(hue: hue, saturation: saturation, brightness: brightness * Self.largest {
            // The faintest text is 65 % white and the largest field it stands on is 6 % lighter than the panel.
            let field = RGB(hue: hue, saturation: saturation, brightness: $0).mixed(with: .white, 0.06)
            return field.mixed(with: .white, 0.65).contrast(with: field) >= Self.readable
        })
    }

    /// Sliders and selected buttons: as strong as the colour can be while it stands out from the panel.
    public var accent: RGB {
        let base = base
        return RGB(hue: hue, saturation: saturation * Self.largest {
            RGB(hue: hue, saturation: saturation * $0, brightness: 1).contrast(with: base) >= Self.readable
        }, brightness: 1)
    }

    /// The largest number from 0 to 1 that passes a test which small numbers pass and large ones may not.
    private static func largest(_ passes: (Double) -> Bool) -> Double {
        if passes(1) { return 1 }
        var low = 0.0, high = 1.0
        for _ in 0..<20 {
            let middle = (low + high) / 2
            if passes(middle) { low = middle } else { high = middle }
        }
        return low
    }
}

/// The colours the user saved, oldest first.
public struct SavedColors: Equatable {
    /// As many as fit on one row.
    public static let limit = 12
    public private(set) var colors: [MixedColor] = []

    /// Skips damaged entries and repeats.
    public init(stored: [String]) {
        for color in stored.compactMap(MixedColor.init(rawValue:)) where !colors.contains(color) && !isFull { colors.append(color) }
    }
    public var stored: [String] { colors.map(\.rawValue) }
    public var isFull: Bool { colors.count >= Self.limit }

    /// Saves the colour, or forgets it if it was saved already.
    public mutating func toggle(_ color: MixedColor) {
        if let i = colors.firstIndex(of: color) { colors.remove(at: i) } else if !isFull { colors.append(color) }
    }
}
