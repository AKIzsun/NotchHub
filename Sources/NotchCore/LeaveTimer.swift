import Foundation

/// Decides when the open panel closes after the pointer has left it.
public struct LeaveTimer {
    private static let usual = 0.35
    private var leftAt: Date?
    private var patience = usual

    public init() {}

    public mutating func inside() { self = LeaveTimer() }

    /// True once the pointer has been away long enough.
    public mutating func outside(at now: Date) -> Bool {
        let since = leftAt ?? now
        leftAt = since
        return now.timeIntervalSince(since) > patience
    }

    /// The panel shrank and the pointer stayed where it was, so give it time to come back.
    public mutating func panelMovedAway() { patience = 3 }
}
