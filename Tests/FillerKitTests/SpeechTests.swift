#if canImport(Speech) && compiler(>=6.2)
import CoreMedia
import Speech
import XCTest
import FillerKit

@available(iOS 26, macOS 26, visionOS 26, *)
final class SpeechTests: XCTestCase {

    private func run(_ text: String, _ start: Double? = nil, _ end: Double = 0) -> AttributedString {
        var run = AttributedString(text)
        if let start {
            run[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self] = CMTimeRange(
                start: CMTime(seconds: start, preferredTimescale: 1_000),
                end: CMTime(seconds: end, preferredTimescale: 1_000))
        }
        return run
    }

    func testReadsTheTimeOfEachRun() {
        let words = SpokenWord.words(in: run("So, um,", 1, 2) + run(" we left.", 4, 5))
        XCTAssertEqual(words.map(\.text), ["So,", "um,", "we", "left."])
        assertEqual(words.map(\.start), [1, 1.5, 4, 4.5])
    }

    func testPlacesWordsAroundSilences() {
        let words = SpokenWord.words(in: run("one two", 0, 6), silences: [TimeSpan(start: 2, end: 4)])
        assertEqual(words.map(\.start), [0, 4])
    }

    func testRunsWithoutATimeFollowTheOneBefore() {
        let words = SpokenWord.words(in: run("one", 1, 2) + run(" two"))
        assertEqual(words.map(\.start), [1, 2])
    }
}
#endif
