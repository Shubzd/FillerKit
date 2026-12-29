import Foundation

/// Finds fillers, crutch phrases and pauses in timed words, and works out pace.
///
/// ```swift
/// let analyzer = TranscriptAnalyzer()
/// let words = analyzer.classify(SpokenWord.words(in: "So, um, I think so.", start: 0, end: 3))
/// let metrics = analyzer.metrics(for: words)
/// metrics.fillerTally   // ["um": 1]
/// ```
public struct TranscriptAnalyzer: Sendable {

    public let vocabulary: Vocabulary
    /// The shortest silence that counts as a pause, in seconds.
    public let pauseThreshold: TimeInterval

    private struct Phrase {
        var words: [String]
        var exceptions: Set<String>
    }

    private let fillers: [String: String]
    private let misheard: [String: Vocabulary.MisheardFiller]
    private let phrases: [Phrase]
    /// Every word used in a phrase of two words or more.
    private let phraseWords: Set<String>

    public init(vocabulary: Vocabulary = .english, pauseThreshold: TimeInterval = 1) {
        self.vocabulary = vocabulary
        self.pauseThreshold = pauseThreshold

        fillers = Self.normalizingKeys(of: vocabulary.fillers)
        misheard = Self.normalizingKeys(of: vocabulary.misheardFillers).mapValues {
            .init(label: $0.label, cannotPrecede: Set($0.cannotPrecede.map(SpokenWord.normalize)))
        }

        let exceptions = Dictionary(
            vocabulary.crutchExceptions.map { (Self.split($0.key), Set($0.value.map(SpokenWord.normalize))) },
            uniquingKeysWith: { $0.union($1) }
        )
        let phrases = vocabulary.crutchPhrases
            .map(Self.split)
            .filter { !$0.isEmpty }
            .map { Phrase(words: $0, exceptions: exceptions[$0] ?? []) }
        // The longest phrase wins. Ties keep the order of the vocabulary.
        self.phrases = phrases.enumerated()
            .sorted { ($1.element.words.count, $0.offset) < ($0.element.words.count, $1.offset) }
            .map(\.element)
        phraseWords = Set(phrases.filter { $0.words.count > 1 }.flatMap(\.words))
    }

    private static func normalizingKeys<Value>(of dictionary: [String: Value]) -> [String: Value] {
        Dictionary(dictionary.map { (SpokenWord.normalize($0.key), $0.value) }, uniquingKeysWith: { first, _ in first })
    }

    private static func split(_ phrase: String) -> [String] {
        phrase.split(whereSeparator: \.isWhitespace)
            .map { SpokenWord.normalize(String($0)) }
            .filter { !$0.isEmpty }
    }

    // MARK: - Classifying

    /// Marks every word as a filler, a crutch or an ordinary word.
    public func classify(_ words: [SpokenWord]) -> [SpokenWord] {
        var words = words
        classify(&words, from: 0)
        return words
    }

    /// Adds newly recognized words to a transcript that is already classified.
    ///
    /// Use this while someone is speaking. It gives the same result as classifying
    /// everything again, but only looks back as far as the new words can change
    /// anything: "kind" becomes a crutch once "of" arrives.
    ///
    /// - Parameters:
    ///   - newWords: The next words, in order.
    ///   - transcript: Words that this analyzer has already classified.
    public func append(_ newWords: [SpokenWord], to transcript: inout [SpokenWord]) {
        guard !newWords.isEmpty else { return }
        // The last word is always read again, because a misheard filler depends on
        // the word after it. Before that, only an unbroken run of words that appear
        // in phrases can be part of one that reaches the new words.
        var start = max(0, transcript.count - 1)
        while start > 0,
              phraseWords.contains(transcript[start].normalized),
              phraseWords.contains(transcript[start - 1].normalized) {
            start -= 1
        }
        transcript += newWords
        classify(&transcript, from: start)
    }

    /// Classifies `words[start...]`. Earlier words are read, never changed.
    private func classify(_ words: inout [SpokenWord], from start: Int) {
        guard start < words.count else { return }
        // One word of context before `start`, for the exceptions.
        let base = max(0, start - 1)
        let keys = words[base...].map(\.normalized)
        func key(_ index: Int) -> String { keys[index - base] }

        for index in start..<words.count {
            let isFiller = fillers[key(index)] != nil
                || isMisheardFiller(words[index], next: index + 1 < words.count ? key(index + 1) : nil)
            words[index].kind = isFiller ? .filler : .word
        }

        for phrase in phrases {
            let length = phrase.words.count
            guard length <= words.count - start else { continue }
            for head in start...(words.count - length) {
                let isMatch = (0..<length).allSatisfy {
                    words[head + $0].kind == .word && key(head + $0) == phrase.words[$0]
                }
                guard isMatch else { continue }
                if head > 0, phrase.exceptions.contains(key(head - 1)) { continue }
                words[head].kind = .crutch
                for offset in 1..<max(1, length) { words[head + offset].kind = .crutchTail }
            }
        }
    }

    private func isMisheardFiller(_ word: SpokenWord, next: String?) -> Bool {
        guard let rule = misheard[word.normalized] else { return false }
        guard let next else { return true }
        return word.text.last.map { ",.?!".contains($0) } == true
            || rule.cannotPrecede.contains(next)
            || fillers[next] != nil
    }

    // MARK: - Metrics

    /// Counts fillers, crutches and pauses, and works out pace.
    ///
    /// - Parameters:
    ///   - words: Words from ``classify(_:)`` or ``append(_:to:)``, in order.
    ///   - duration: Length of the recording. Defaults to the end of the last word.
    ///   - silences: Silences from a ``SilenceTracker``. Pass them if your recognizer
    ///     times whole phrases, which hides the pauses inside them. Without them,
    ///     pauses are the gaps between words.
    public func metrics(
        for words: [SpokenWord],
        duration: TimeInterval? = nil,
        silences: [TimeSpan]? = nil
    ) -> SpeechMetrics {
        var metrics = SpeechMetrics()
        let recorded = duration.map { $0.isFinite ? $0 : 0 } ?? 0
        metrics.duration = max(0, recorded, words.last?.end ?? 0)

        for (index, word) in words.enumerated() {
            switch word.kind {
            case .word:
                metrics.wordCount += 1
            case .filler:
                metrics.fillerCount += 1
                metrics.fillerTally[fillerLabel(for: word), default: 0] += 1
                if Self.opensSentence(at: index, in: words) { metrics.fillersAtSentenceStart += 1 }
            case .crutch:
                metrics.crutchCount += 1
                metrics.crutchTally[Self.phrase(at: index, in: words), default: 0] += 1
            case .crutchTail:
                break
            }
        }

        if let first = words.first, let last = words.last {
            metrics.speakingDuration = max(0, last.end - first.start)
            let pauses = silences.map { Self.clip($0, from: first.start, to: last.end) } ?? Self.gaps(in: words)
            for pause in pauses where pause.duration >= pauseThreshold {
                metrics.pauseCount += 1
                metrics.totalPause += pause.duration
                metrics.longestPause = max(metrics.longestPause, pause.duration)
            }
        }

        let minutes = max(metrics.speakingDuration, Self.shortestRatePeriod) / 60
        metrics.wordsPerMinute = Double(metrics.wordCount) / minutes
        metrics.fillersPerMinute = Double(metrics.fillerCount) / minutes
        metrics.minutes = Self.minutes(of: words, duration: metrics.duration)
        return metrics
    }

    /// Rates over less time than this are treated as if they covered this much.
    private static let shortestRatePeriod: TimeInterval = 15

    private func fillerLabel(for word: SpokenWord) -> String {
        let key = word.normalized
        return fillers[key] ?? misheard[key]?.label ?? key
    }

    /// True when only fillers stand between this word and the start of a sentence.
    private static func opensSentence(at index: Int, in words: [SpokenWord]) -> Bool {
        guard let previous = words[..<index].last(where: { $0.kind != .filler }) else { return true }
        return previous.text.last.map { ".?!".contains($0) } == true
    }

    /// The whole phrase that starts at a `.crutch` word: "you know", not "you".
    private static func phrase(at index: Int, in words: [SpokenWord]) -> String {
        let tail = words[(index + 1)...].prefix { $0.kind == .crutchTail }
        return ([words[index]] + tail).map(\.normalized).joined(separator: " ")
    }

    private static func gaps(in words: [SpokenWord]) -> [TimeSpan] {
        zip(words, words.dropFirst()).map { TimeSpan(start: $0.end, end: $1.start) }
    }

    private static func clip(_ spans: [TimeSpan], from start: TimeInterval, to end: TimeInterval) -> [TimeSpan] {
        spans.map { TimeSpan(start: max($0.start, start), end: min($0.end, end)) }
    }

    private static func minutes(of words: [SpokenWord], duration: TimeInterval) -> [SpeechMetrics.Minute] {
        guard duration > 0 else { return [] }
        let count = Int((duration / 60).rounded(.up))
        var minutes = (0..<count).map { SpeechMetrics.Minute(index: $0) }
        for word in words {
            let index = min(count - 1, max(0, Int(word.start / 60)))
            switch word.kind {
            case .word: minutes[index].wordCount += 1
            case .filler: minutes[index].fillerCount += 1
            case .crutch, .crutchTail: break
            }
        }
        for index in minutes.indices {
            let seconds = min(60, max(shortestRatePeriod, duration - Double(index) * 60))
            minutes[index].wordsPerMinute = Double(minutes[index].wordCount) * 60 / seconds
        }
        return minutes
    }
}
