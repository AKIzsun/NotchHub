import Foundation

/// Where a slider's knob sits on its track. The knob stops at the ends instead of hanging over them.
public struct SliderTrack {
    private let radius, travel: Double

    public init(length: Double, knob: Double) {
        radius = knob / 2
        travel = max(length - knob, 0)
    }

    /// The knob's centre for a value from 0 to 1.
    public func position(of value: Double) -> Double { radius + travel * min(max(value, 0), 1) }

    /// The value that puts the knob's centre here.
    public func value(at x: Double) -> Double { min(max((x - radius) / max(travel, 1), 0), 1) }

    /// How far from its centre the knob was pressed, or nil when the press was beside it.
    public func grab(at x: Double, value: Double) -> Double? {
        let distance = x - position(of: value)
        return abs(distance) <= radius ? distance : nil
    }
}

/// The slider that resizes the panel it sits on, so its own track moves while it is dragged.
/// Positions are measured from the middle of the screen, where the panel is centred.
public struct PanelTrack {
    /// The panel's width at 100 %, and how far the track is from its edges before any shrinking.
    private let panelWidth, left, right, knobSize: Double
    private let scales: ClosedRange<Double>

    public init(panelWidth: Double, left: Double, right: Double, knob: Double, scales: ClosedRange<Double>) {
        self.panelWidth = panelWidth
        self.left = left
        self.right = right
        self.scales = scales
        knobSize = knob
    }

    /// The knob's centre when the panel has this size.
    public func knob(at scale: Double) -> Double { point(at: scale, grab: 0) }

    /// The size that keeps the knob under the pointer. Larger always moves the knob right, so halving finds it.
    public func scale(pointer: Double, grab: Double = 0) -> Double {
        var low = scales.lowerBound, high = scales.upperBound
        for _ in 0..<40 {
            let middle = (low + high) / 2
            if point(at: middle, grab: grab) < pointer { low = middle } else { high = middle }
        }
        return (low + high) / 2
    }

    private func point(at scale: Double, grab: Double) -> Double {
        // Above 100 % the panel gets wider; below it, everything is drawn smaller instead.
        let shrink = min(scale, 1), width = panelWidth * max(scale, 1)
        let track = SliderTrack(length: width - left - right, knob: knobSize)
        let value = (scale - scales.lowerBound) / (scales.upperBound - scales.lowerBound)
        return shrink * (left - width / 2 + track.position(of: value) + grab)
    }
}
