import Foundation

/// What a word counts as.
public enum WordKind: String, Codable, Hashable, Sendable {
    /// An ordinary word.
    case word
    /// A vocal filler, such as "um", "uh" or "hmm".
    case filler
    /// A crutch word, or the first word of a crutch phrase, such as "basically"
    /// or the "you" in "you know". Each phrase is counted once, here.
    case crutch
    /// The second or a later word of a crutch phrase, such as the "know" in
    /// "you know". Highlight it with the phrase, but do not count it again.
    case crutchTail
}

/// One word of a transcript and when it was said.
public struct SpokenWord: Codable, Hashable, Sendable {
    /// The word as the recognizer wrote it, punctuation included: "Um,".
    public let text: String
    /// Seconds from the start of the recording.
    public let start: TimeInterval
    public let end: TimeInterval
    /// `.word` until a ``TranscriptAnalyzer`` classifies it.
    public var kind: WordKind

    public init(_ text: String, start: TimeInterval, end: TimeInterval, kind: WordKind = .word) {
        let span = TimeSpan(start: start, end: end)
        self.text = text
        self.start = span.start
        self.end = span.end
        self.kind = kind
    }

    /// The word in lowercase without its outer punctuation: "Um," becomes "um".
    public var normalized: String { Self.normalize(text) }

    static func normalize(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .trimmingCharacters(in: outerPunctuation)
    }

    private static let outerPunctuation = CharacterSet.alphanumerics
        .union(CharacterSet(charactersIn: "'"))
        .inverted
}

// MARK: - Splitting a phrase into words

extension SpokenWord {

    /// Splits a phrase into words and gives each one a share of the phrase's time.
    ///
    /// Some speech recognizers time a whole phrase, not each word. Without
    /// `silences`, the time is shared out evenly. With them, words are placed only
    /// where someone was speaking, so a pause in the middle of the phrase falls
    /// between two words instead of being smeared over all of them.
    ///
    /// Words are split on whitespace. A token with no letters or digits, such as a
    /// lone dash, stays attached to the word beside it, so it is never counted.
    ///
    /// - Parameters:
    ///   - text: What was said.
    ///   - start: When the phrase starts, in seconds.
    ///   - end: When the phrase ends, in seconds.
    ///   - silences: Silences from a ``SilenceTracker`` that heard the same audio.
    public static func words(
        in text: String,
        start: TimeInterval,
        end: TimeInterval,
        silences: [TimeSpan] = []
    ) -> [SpokenWord] {
        let tokens = tokens(in: text)
        guard !tokens.isEmpty else { return [] }

        let phrase = TimeSpan(start: start, end: end)
        var voiced = voicedSpans(of: phrase, silences: silences)
        // Almost no voice left means the silences do not fit this phrase.
        if voiced.reduce(0, { $0 + $1.duration }) < 0.2 { voiced = [phrase] }

        let share = voiced.reduce(0) { $0 + $1.duration } / Double(tokens.count)
        let tolerance = 1e-9
        var words: [SpokenWord] = []
        var index = 0
        var cursor = voiced[0].start

        for token in tokens {
            // A word never starts inside a silence.
            while index < voiced.count - 1, cursor >= voiced[index].end - tolerance {
                index += 1
                cursor = voiced[index].start
            }
            let wordStart = cursor
            var remaining = share
            while index < voiced.count - 1, voiced[index].end - cursor < remaining - tolerance {
                remaining -= voiced[index].end - cursor
                index += 1
                cursor = voiced[index].start
            }
            cursor = min(voiced[index].end, cursor + remaining)
            words.append(SpokenWord(token, start: wordStart, end: cursor))
        }
        return words
    }

    private static func tokens(in text: String) -> [String] {
        var tokens: [String] = []
        var leading = ""
        for token in text.split(whereSeparator: \.isWhitespace) {
            if !normalize(String(token)).isEmpty {
                tokens.append(leading + token)
                leading = ""
            } else if tokens.isEmpty {
                leading += token + " "
            } else {
                tokens[tokens.count - 1] += " " + token
            }
        }
        return tokens
    }

    /// What is left of `phrase` once the silences are cut out. Never empty.
    private static func voicedSpans(of phrase: TimeSpan, silences: [TimeSpan]) -> [TimeSpan] {
        var voiced: [TimeSpan] = []
        var cursor = phrase.start
        for silence in silences.sorted(by: { $0.start < $1.start })
        where silence.end > phrase.start && silence.start < phrase.end {
            if silence.start > cursor {
                voiced.append(TimeSpan(start: cursor, end: silence.start))
            }
            cursor = max(cursor, min(phrase.end, silence.end))
        }
        if phrase.end > cursor { voiced.append(TimeSpan(start: cursor, end: phrase.end)) }
        return voiced.isEmpty ? [phrase] : voiced
    }
}
