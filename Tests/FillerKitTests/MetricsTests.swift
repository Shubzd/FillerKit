import XCTest
import FillerKit

final class MetricsTests: XCTestCase {

    private let analyzer = TranscriptAnalyzer()

    private func words(_ text: String, from start: TimeInterval = 0, to end: TimeInterval) -> [SpokenWord] {
        analyzer.classify(SpokenWord.words(in: text, start: start, end: end))
    }

    private func plain(_ count: Int) -> String {
        Array(repeating: "word", count: count).joined(separator: " ")
    }

    func testPace() {
        let metrics = analyzer.metrics(for: words(plain(150), to: 60))
        XCTAssertEqual(metrics.wordCount, 150)
        XCTAssertEqual(metrics.wordsPerMinute, 150, accuracy: 0.01)
        XCTAssertEqual(metrics.duration, 60, accuracy: 0.001)
    }

    func testFillersDoNotCountTowardsPace() {
        let metrics = analyzer.metrics(for: words("um one two um three four um", to: 30))
        XCTAssertEqual(metrics.wordCount, 4)
        XCTAssertEqual(metrics.wordsPerMinute, 8, accuracy: 0.01)
        XCTAssertEqual(metrics.fillerTally, ["um": 3])
        XCTAssertEqual(metrics.fillersPerMinute, 6, accuracy: 0.01)
    }

    func testPaceIgnoresTheTimeBeforeSpeaking() {
        let metrics = analyzer.metrics(for: words(plain(30), from: 5, to: 20), duration: 25)
        XCTAssertEqual(metrics.speakingDuration, 15, accuracy: 0.001)
        XCTAssertEqual(metrics.wordsPerMinute, 120, accuracy: 0.01)
    }

    func testShortSpeechDoesNotGetAnExtremeRate() {
        XCTAssertEqual(analyzer.metrics(for: words("one two three", to: 0.5)).wordsPerMinute, 12, accuracy: 0.01)
    }

    func testFillersAtSentenceStart() {
        let metrics = analyzer.metrics(for: words("Um, uh, we left. Um, it was, um, late.", to: 8))
        XCTAssertEqual(metrics.fillerCount, 4)
        XCTAssertEqual(metrics.fillersAtSentenceStart, 3)
    }

    func testPausesFromGapsBetweenWords() {
        let spoken = words("one two", to: 1)
            + words("three four", from: 2.5, to: 3.5)   // 1.5 s gap
            + words("five", from: 3.7, to: 4)           // too short to count
            + words("six", from: 8, to: 8.5)            // 4 s gap
        let metrics = analyzer.metrics(for: spoken)
        XCTAssertEqual(metrics.pauseCount, 2)
        XCTAssertEqual(metrics.longestPause, 4, accuracy: 0.001)
        XCTAssertEqual(metrics.totalPause, 5.5, accuracy: 0.001)
    }

    func testPausesFromSilences() {
        let silences = [
            TimeSpan(start: 0, end: 1),     // before the first word
            TimeSpan(start: 5, end: 7),     // inside the phrase
            TimeSpan(start: 13, end: 15),   // after the last word
        ]
        let spoken = analyzer.classify(
            SpokenWord.words(in: "one two three four five six", start: 1, end: 13, silences: silences))
        let metrics = analyzer.metrics(for: spoken, duration: 15, silences: silences)
        XCTAssertEqual(metrics.pauseCount, 1)
        XCTAssertEqual(metrics.longestPause, 2, accuracy: 0.001)
    }

    func testPauseThreshold() {
        let spoken = words("one", to: 1) + words("two", from: 1.5, to: 2)
        XCTAssertEqual(analyzer.metrics(for: spoken).pauseCount, 0)
        XCTAssertEqual(TranscriptAnalyzer(pauseThreshold: 0.5).metrics(for: spoken).pauseCount, 1)
    }

    func testMinutes() {
        let metrics = analyzer.metrics(for: words(plain(300), to: 150))
        XCTAssertEqual(metrics.minutes.map(\.index), [0, 1, 2])
        XCTAssertEqual(metrics.minutes.map(\.wordCount).reduce(0, +), 300)
        // The last 30 seconds are scaled up to a full minute.
        XCTAssertEqual(metrics.minutes[2].wordsPerMinute, Double(metrics.minutes[2].wordCount) * 2, accuracy: 0.01)
    }

    func testNoWords() {
        let metrics = analyzer.metrics(for: [], duration: 5)
        XCTAssertEqual(metrics.wordCount, 0)
        XCTAssertEqual(metrics.wordsPerMinute, 0)
        XCTAssertEqual(metrics.duration, 5)
        XCTAssertEqual(analyzer.metrics(for: []), SpeechMetricsFixture.empty)
    }
}

private enum SpeechMetricsFixture {
    static let empty = try! JSONDecoder().decode(SpeechMetrics.self, from: Data("""
        {"wordCount":0,"fillerCount":0,"fillersAtSentenceStart":0,"fillerTally":{},"crutchCount":0,"crutchTally":{},
         "duration":0,"speakingDuration":0,"wordsPerMinute":0,"fillersPerMinute":0,"pauseCount":0,"longestPause":0,
         "totalPause":0,"minutes":[]}
        """.utf8))
}
