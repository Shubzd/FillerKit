// SpeechTranscriber arrived with the iOS 26 SDK, which needs Swift 6.2.
#if canImport(Speech) && compiler(>=6.2)
import CoreMedia
import Foundation
import Speech

@available(iOS 26, macOS 26, visionOS 26, *)
extension SpokenWord {

    /// The words of a `SpeechTranscriber` result, with their times.
    ///
    /// Create the transcriber with `attributeOptions: [.audioTimeRange]`. Without it
    /// the text carries no times, and every word is placed at zero.
    ///
    /// - Parameters:
    ///   - transcript: The `text` of a final result.
    ///   - silences: Silences from a ``SilenceTracker`` that heard the same audio.
    public static func words(in transcript: AttributedString, silences: [TimeSpan] = []) -> [SpokenWord] {
        var words: [SpokenWord] = []
        for (time, range) in transcript.runs[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self] {
            let text = String(transcript[range].characters)
            let start = time?.start.seconds ?? words.last?.end ?? 0
            let end = time?.end.seconds ?? start
            words += Self.words(in: text, start: start, end: end, silences: silences)
        }
        return words
    }
}
#endif
