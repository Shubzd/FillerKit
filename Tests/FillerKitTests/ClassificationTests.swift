import XCTest
import FillerKit

final class ClassificationTests: XCTestCase {

    private let analyzer = TranscriptAnalyzer()

    /// The fillers and crutch phrases found in a sentence, as "um x2, you know x1".
    private func found(in text: String, using analyzer: TranscriptAnalyzer? = nil) -> String {
        let analyzer = analyzer ?? self.analyzer
        let metrics = analyzer.metrics(for: analyzer.classify(SpokenWord.words(in: text, start: 0, end: 5)))
        return metrics.fillerTally.merging(metrics.crutchTally) { $0 + $1 }
            .sorted { $0.key < $1.key }
            .map { "\($0.key) x\($0.value)" }
            .joined(separator: ", ")
    }

    // MARK: Fillers

    func testFillers() {
        XCTAssertEqual(found(in: "So, um, I think, ah, we should, umm, go. Uh, yeah."), "uh x2, um x2")
        XCTAssertEqual(found(in: "Hmm, er, well."), "er x1, hmm x1")
        XCTAssertEqual(found(in: "The umbrella is here."), "")
    }

    /// A recognizer can write "uh" as the article "a".
    func testMisheardArticleIsAFiller() {
        XCTAssertEqual(found(in: "I can hear the arm and a of this chat."), "uh x1")
        XCTAssertEqual(found(in: "So, a, we should go."), "uh x1")
        XCTAssertEqual(found(in: "I went to a um shop."), "uh x1, um x1")
        XCTAssertEqual(found(in: "And then a"), "uh x1")
    }

    func testRealArticleIsNotAFiller() {
        XCTAssertEqual(found(in: "I need a review and a coffee."), "")
        XCTAssertEqual(found(in: "It was a very good day."), "")
        XCTAssertEqual(found(in: "That is a really nice place."), "")
        XCTAssertEqual(found(in: "It was a just decision and a well earned rest."), "")
    }

    // MARK: Crutches

    func testPhraseMarksItsHeadAndTail() {
        let words = analyzer.classify(SpokenWord.words(in: "It is, you know, fine.", start: 0, end: 3))
        XCTAssertEqual(words.map(\.kind), [.word, .word, .crutch, .crutchTail, .word])
    }

    func testLike() {
        XCTAssertEqual(found(in: "It was, like, really loud."), "like x1")
        for text in ["I like this a lot.", "I'd like to go home.", "I\u{2019}d like to go.", "It looks like rain.",
                     "She doesn't like it.", "Something like that."] {
            XCTAssertEqual(found(in: text), "", text)
        }
    }

    func testKindOfAndSortOf() {
        XCTAssertEqual(found(in: "It is kind of done, sort of."), "kind of x1, sort of x1")
        XCTAssertEqual(found(in: "What kind of music is it?"), "")
        XCTAssertEqual(found(in: "It was some sort of bird."), "")
    }

    func testYouKnowAndIMean() {
        XCTAssertEqual(found(in: "I mean, it works, you know."), "i mean x1, you know x1")
        XCTAssertEqual(found(in: "Do you know the answer?"), "")
        XCTAssertEqual(found(in: "That is what I mean."), "")
    }

    // MARK: Custom vocabularies

    func testLongestPhraseWins() {
        let analyzer = TranscriptAnalyzer(vocabulary: Vocabulary(
            fillers: [:], crutchPhrases: ["you know", "you know what i mean"]))
        XCTAssertEqual(found(in: "It works, you know what I mean? You know.", using: analyzer),
                       "you know x1, you know what i mean x1")
    }

    func testVocabularyIgnoresCaseAndPunctuation() {
        let analyzer = TranscriptAnalyzer(vocabulary: Vocabulary(
            fillers: ["Euh": "euh"], crutchPhrases: ["Du  Coup", "don\u{2019}t worry", "  "],
            crutchExceptions: ["DU COUP": ["Tout,"]]))
        XCTAssertEqual(found(in: "Euh, du coup, don't worry.", using: analyzer), "don't worry x1, du coup x1, euh x1")
        XCTAssertEqual(found(in: "tout du coup", using: analyzer), "")
    }

    func testExtendingEnglish() {
        var vocabulary = Vocabulary.english
        vocabulary.crutchPhrases.append("at the end of the day")
        XCTAssertEqual(found(in: "At the end of the day, um, it works.", using: TranscriptAnalyzer(vocabulary: vocabulary)),
                       "at the end of the day x1, um x1")
    }

    // MARK: Live transcripts

    private func live(_ chunks: [String], using analyzer: TranscriptAnalyzer) -> [WordKind] {
        var transcript: [SpokenWord] = []
        for (index, chunk) in chunks.enumerated() {
            analyzer.append(SpokenWord.words(in: chunk, start: Double(index), end: Double(index + 1)), to: &transcript)
        }
        return transcript.map(\.kind)
    }

    func testPhraseSplitAcrossResults() {
        XCTAssertEqual(live(["It is kind", "of done."], using: analyzer), [.word, .word, .crutch, .crutchTail, .word])
        XCTAssertEqual(live(["I really", "like this."], using: analyzer), [.word, .word, .word, .word])
    }

    func testLongPhraseSplitAcrossResults() {
        let analyzer = TranscriptAnalyzer(vocabulary: Vocabulary(fillers: [:], crutchPhrases: ["at the end"]))
        XCTAssertEqual(live(["so at the", "end we left"], using: analyzer),
                       [.word, .crutch, .crutchTail, .crutchTail, .word, .word])
        XCTAssertEqual(live(["so at", "the", "end"], using: analyzer), [.word, .crutch, .crutchTail, .crutchTail])
    }

    func testArticleAtTheEndOfAResultIsReadAgain() {
        XCTAssertEqual(live(["I need a"], using: analyzer), [.word, .word, .filler])
        XCTAssertEqual(live(["I need a", "coffee"], using: analyzer), [.word, .word, .word, .word])
    }

    /// Any way of cutting up a transcript gives the same result as all at once.
    func testAppendingAlwaysMatchesClassifyingEverything() {
        var vocabulary = Vocabulary.english
        // Overlapping on purpose.
        vocabulary.crutchPhrases += ["know what", "what i mean", "you know what i mean", "of a", "like like"]
        let analyzer = TranscriptAnalyzer(vocabulary: vocabulary)
        let pool = ["you", "know", "what", "i", "mean", "like", "kind", "of", "a", "um", "a,", "very", "home", "do", "would"]
        var random = SeededGenerator(seed: 42)

        for _ in 0..<3_000 {
            let texts = (0..<Int.random(in: 1...14, using: &random)).map { _ in pool.randomElement(using: &random)! }
            let words = texts.enumerated().map { SpokenWord($1, start: Double($0), end: Double($0) + 1) }
            var transcript: [SpokenWord] = []
            var rest = words[...]
            while !rest.isEmpty {
                let chunk = rest.prefix(Int.random(in: 1...4, using: &random))
                analyzer.append(Array(chunk), to: &transcript)
                rest = rest.dropFirst(chunk.count)
            }
            XCTAssertEqual(transcript, analyzer.classify(words), texts.joined(separator: " "))
        }
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
