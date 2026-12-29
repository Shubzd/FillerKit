import XCTest
@testable import FillerKit

final class SpokenWordTests: XCTestCase {

    func testNormalizedDropsCaseAndOuterPunctuation() {
        XCTAssertEqual(SpokenWord("Um,", start: 0, end: 1).normalized, "um")
        XCTAssertEqual(SpokenWord("\"uh\"", start: 0, end: 1).normalized, "uh")
        XCTAssertEqual(SpokenWord("don\u{2019}t", start: 0, end: 1).normalized, "don't")
    }

    func testTimeIsSharedEvenly() {
        let words = SpokenWord.words(in: "one two three four", start: 10, end: 12)
        XCTAssertEqual(words.map(\.text), ["one", "two", "three", "four"])
        assertEqual(words.map(\.start), [10, 10.5, 11, 11.5])
        assertEqual(words.map(\.end), [10.5, 11, 11.5, 12])
    }

    func testWordsArePlacedAroundSilences() {
        let words = SpokenWord.words(
            in: "one two three four", start: 0, end: 10, silences: [TimeSpan(start: 4, end: 6)])
        assertEqual(words.map(\.start), [0, 2, 6, 8])
        assertEqual(words.map(\.end), [2, 4, 8, 10])
    }

    func testAWordCanSpanASilenceWhenThereIsNoOtherRoom() {
        let words = SpokenWord.words(in: "one", start: 0, end: 10, silences: [TimeSpan(start: 4, end: 6)])
        assertEqual(words.map(\.start), [0])
        assertEqual(words.map(\.end), [10])
    }

    func testOverlappingAndUnsortedSilences() {
        let words = SpokenWord.words(
            in: "one two", start: 0, end: 10,
            silences: [TimeSpan(start: 5, end: 8), TimeSpan(start: 2, end: 6), TimeSpan(start: 20, end: 30)])
        assertEqual(words.map(\.start), [0, 8])
        assertEqual(words.map(\.end), [2, 10])
    }

    func testSilencesThatCoverThePhraseAreIgnored() {
        let words = SpokenWord.words(in: "one two", start: 2, end: 4, silences: [TimeSpan(start: 0, end: 9)])
        assertEqual(words.map(\.start), [2, 3])
    }

    func testLonePunctuationStaysWithItsNeighbour() {
        let words = SpokenWord.words(in: "- We went home - then we ate .", start: 0, end: 6)
        XCTAssertEqual(words.map(\.text), ["- We", "went", "home -", "then", "we", "ate ."])
        XCTAssertEqual(words[2].normalized, "home")
        XCTAssertTrue(SpokenWord.words(in: " - ... ", start: 0, end: 1).isEmpty)
    }

    func testEmptyText() {
        XCTAssertTrue(SpokenWord.words(in: "", start: 0, end: 1).isEmpty)
        XCTAssertTrue(SpokenWord.words(in: "  \n ", start: 0, end: 1).isEmpty)
    }

    func testInvalidTimesAreMadeSafe() {
        XCTAssertEqual(TimeSpan(start: .nan, end: .infinity), TimeSpan(start: 0, end: 0))
        XCTAssertEqual(TimeSpan(start: 5, end: 3).duration, 0)
        let words = SpokenWord.words(in: "one two", start: .nan, end: .nan)
        XCTAssertEqual(words.count, 2)
        XCTAssertTrue(words.allSatisfy { $0.start == 0 && $0.end == 0 })
        XCTAssertEqual(TranscriptAnalyzer().metrics(for: words, duration: .infinity).wordCount, 2)
    }

    func testCodableRoundTrip() throws {
        let words = TranscriptAnalyzer().classify(SpokenWord.words(in: "So, um, you know.", start: 0, end: 2))
        let data = try JSONEncoder().encode(words)
        XCTAssertEqual(try JSONDecoder().decode([SpokenWord].self, from: data), words)
    }
}

func assertEqual(
    _ actual: [Double], _ expected: [Double], accuracy: Double = 0.001,
    file: StaticString = #filePath, line: UInt = #line
) {
    XCTAssertEqual(actual.count, expected.count, file: file, line: line)
    for (a, e) in zip(actual, expected) { XCTAssertEqual(a, e, accuracy: accuracy, file: file, line: line) }
}
