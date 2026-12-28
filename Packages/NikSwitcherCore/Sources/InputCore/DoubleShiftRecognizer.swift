import Foundation

/// A deterministic recognizer for two short, independent Shift presses.
/// It never holds or consumes a keyboard event; callers decide how to act on a match.
public struct DoubleShiftRecognizer: Sendable {
    public enum Event: Sendable {
        case shiftDown
        case shiftUp
        case otherKey
        case reset
    }

    private enum State: Sendable {
        case idle
        case firstDown(TimeInterval)
        case waitingForSecond(TimeInterval)
        case secondDown(TimeInterval)
        case cancelledUntilRelease
    }

    private var state = State.idle
    public let maximumTapDuration: TimeInterval
    public let maximumInterval: TimeInterval

    public init(maximumTapDuration: TimeInterval = 0.25, maximumInterval: TimeInterval = 0.25) {
        precondition(maximumTapDuration > 0 && maximumInterval > 0)
        self.maximumTapDuration = maximumTapDuration
        self.maximumInterval = maximumInterval
    }

    @discardableResult
    public mutating func process(_ event: Event, at time: TimeInterval) -> Bool {
        switch (state, event) {
        case (_, .reset): state = .idle
        case (.firstDown, .otherKey), (.secondDown, .otherKey): state = .cancelledUntilRelease
        case (.cancelledUntilRelease, .otherKey), (.cancelledUntilRelease, .shiftDown): break
        case (.cancelledUntilRelease, .shiftUp): state = .idle
        case (_, .otherKey): state = .idle
        case (.idle, .shiftDown): state = .firstDown(time)
        case (.firstDown(let start), .shiftUp):
            state = isWithin(time - start, maximumTapDuration) ? .waitingForSecond(time) : .idle
        case (.waitingForSecond(let start), .shiftDown):
            state = isWithin(time - start, maximumInterval) ? .secondDown(time) : .firstDown(time)
        case (.secondDown(let start), .shiftUp):
            state = .idle
            return isWithin(time - start, maximumTapDuration)
        case (.firstDown, .shiftDown), (.secondDown, .shiftDown): state = .cancelledUntilRelease
        case (.idle, .shiftUp), (.waitingForSecond, .shiftUp): state = .idle
        }
        return false
    }

    private func isWithin(_ elapsed: TimeInterval, _ limit: TimeInterval) -> Bool {
        elapsed >= 0 && elapsed <= limit
    }
}
