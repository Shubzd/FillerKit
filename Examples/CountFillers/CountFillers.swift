// Counts the fillers in a recording, on this Mac.
//
//     swift run count-fillers talk.m4a
//
// Needs macOS 26 or later. The first run may download Apple's speech model.

import AVFAudio
import FillerKit
import Foundation
import Speech

@main
struct CountFillers {

    static func main() async throws {
        guard CommandLine.arguments.count == 2 else { fail("Usage: swift run count-fillers <audio file>") }
        #if compiler(>=6.2)
        guard #available(macOS 26, *) else { fail("This example needs macOS 26 or later.") }
        try await countFillers(in: URL(fileURLWithPath: CommandLine.arguments[1]))
        #else
        fail("This example needs Xcode 26 or later to build.")
        #endif
    }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(1)
    }
}

#if compiler(>=6.2)
@available(macOS 26, *)
func countFillers(in url: URL) async throws {
    let file = try AVAudioFile(forReading: url)

    // 1. Find the silences in the audio.
    let tracker = SilenceTracker()
    let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096)!
    while file.framePosition < file.length {
        try file.read(into: buffer)
        tracker.report(buffer)
    }
    let silences = tracker.silences
    file.framePosition = 0

    // 2. Transcribe it, asking for times.
    let transcriber = SpeechTranscriber(
        locale: Locale(identifier: "en-US"),
        transcriptionOptions: [],
        reportingOptions: [],
        attributeOptions: [.audioTimeRange])
    if let download = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
        print("Downloading Apple's speech model...")
        try await download.downloadAndInstall()
    }
    let speech = SpeechAnalyzer(modules: [transcriber])
    try await speech.start(inputAudioFile: file, finishAfterFile: true)

    // 3. Classify the words as they arrive.
    let analyzer = TranscriptAnalyzer()
    var words: [SpokenWord] = []
    for try await result in transcriber.results where result.isFinal {
        analyzer.append(SpokenWord.words(in: result.text, silences: silences), to: &words)
    }

    // 4. Print the result, with fillers in [brackets] and crutches in (parentheses).
    let metrics = analyzer.metrics(for: words, duration: tracker.time, silences: silences)
    let marked = words.map { word in
        switch word.kind {
        case .word: word.text
        case .filler: "[\(word.text)]"
        case .crutch, .crutchTail: "(\(word.text))"
        }
    }
    print(marked.joined(separator: " "))
    print()
    print("Fillers:  \(metrics.fillerCount)  \(list(metrics.fillerTally))")
    print("Crutches: \(metrics.crutchCount)  \(list(metrics.crutchTally))")
    print("Pace:     \(Int(metrics.wordsPerMinute.rounded())) words a minute")
    print("Pauses:   \(metrics.pauseCount), longest \(String(format: "%.1f", metrics.longestPause)) s")
}

/// "um 5, uh 3", most frequent first.
private func list(_ tally: [String: Int]) -> String {
    tally.sorted { ($1.value, $0.key) < ($0.value, $1.key) }
        .map { "\($0.key) \($0.value)" }
        .joined(separator: ", ")
}
#endif
