import Foundation

/// A stretch of time in a recording, in seconds from its start.
public struct TimeSpan: Codable, Hashable, Sendable {
    public let start: TimeInterval
    public let end: TimeInterval

    public var duration: TimeInterval { end - start }

    /// Values that are not finite numbers become `start: 0` or `end: start`, and
    /// `end` is never before `start`. Speech frameworks can hand out invalid times.
    public init(start: TimeInterval, end: TimeInterval) {
        self.start = start.isFinite ? start : 0
        self.end = end.isFinite ? max(self.start, end) : self.start
    }
}
