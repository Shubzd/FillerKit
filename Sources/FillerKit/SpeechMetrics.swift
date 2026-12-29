import Foundation

/// What the timed words say about a stretch of speech.
///
/// To keep results over time, store the ``SpokenWord`` values rather than this,
/// and work the metrics out again when you need them.
public struct SpeechMetrics: Codable, Hashable, Sendable {
    /// Words spoken, without fillers and crutches.
    public internal(set) var wordCount = 0

    public internal(set) var fillerCount = 0
    /// Fillers that came before the first real word of a sentence.
    public internal(set) var fillersAtSentenceStart = 0
    /// Fillers by label: `["um": 5, "uh": 3]`.
    public internal(set) var fillerTally: [String: Int] = [:]

    /// Crutch words and phrases. A phrase counts once.
    public internal(set) var crutchCount = 0
    /// Crutches by phrase: `["like": 4, "you know": 2]`.
    public internal(set) var crutchTally: [String: Int] = [:]

    /// Length of the recording, in seconds.
    public internal(set) var duration: TimeInterval = 0
    /// Seconds from the first word to the last. Rates use this, so time spent
    /// getting ready to speak does not count.
    public internal(set) var speakingDuration: TimeInterval = 0

    /// Pace over ``speakingDuration``, pauses included. Fillers and crutches do not
    /// count as words. Speech under 15 seconds is treated as 15 seconds, because a
    /// rate from a few words means little.
    public internal(set) var wordsPerMinute: Double = 0
    /// Fillers per minute, worked out the same way.
    public internal(set) var fillersPerMinute: Double = 0

    /// Pauses between the first word and the last.
    public internal(set) var pauseCount = 0
    public internal(set) var longestPause: TimeInterval = 0
    public internal(set) var totalPause: TimeInterval = 0

    /// The recording minute by minute, for a chart.
    public internal(set) var minutes: [Minute] = []

    /// One minute of a recording. The last one is usually shorter.
    public struct Minute: Codable, Hashable, Sendable, Identifiable {
        /// 0 for the first minute.
        public internal(set) var index: Int
        public internal(set) var wordCount = 0
        public internal(set) var fillerCount = 0
        /// Pace in this minute, scaled up when the last minute is a partial one.
        public internal(set) var wordsPerMinute: Double = 0

        public var id: Int { index }
    }
}
