# FillerKit

Find filler words, crutch phrases and pauses in speech transcripts, and measure speaking pace. In Swift, with no dependencies.

```swift
import FillerKit

let analyzer = TranscriptAnalyzer()
let words = analyzer.classify(SpokenWord.words(
    in: "So, um, I think we should, you know, keep going.", start: 0, end: 4))

let metrics = analyzer.metrics(for: words)
metrics.fillerTally   // ["um": 1]
metrics.crutchTally   // ["you know": 1]
```

FillerKit does not transcribe audio. It works on the output of a speech recognizer, and has built-in support for Apple's `SpeechTranscriber`. Everything runs on the device. It can only count the fillers that the recognizer writes down, and in natural conversation many are left out: see [Limits](#limits).

It handles the parts that a plain word search gets wrong:

- **"Like" is not always a crutch.** "It was, like, loud" counts. "I'd like to go" does not. The same goes for "what kind of" and "do you know".
- **"Uh" is not always written "uh".** Apple's recognizer can write "ah", or even the article "a". FillerKit counts "the arm and a of this chat" and leaves "a very good day" alone.
- **Live results arrive in pieces.** A phrase split across two results is still found, without going through the whole transcript again.

## Try it

On macOS 26 or later, with a recording in English:

```
swift run count-fillers talk.m4a
```

```
So [um,] I wanted to talk about the plan. [Ah,] it was a very good week, and, [um,] we should, (you) (know,) keep going. What kind of music do you like? It was, (like,) really loud, and [ah,] I would like to go home.

Fillers:  4  uh 2, um 2
Crutches: 2  like 1, you know 1
Pace:     124 words a minute
Pauses:   2, longest 2.0 s
```

The code is in [Examples/CountFillers](Examples/CountFillers/CountFillers.swift).

## Install

In Xcode, choose File > Add Package Dependencies and enter the URL of this repository. Or in `Package.swift`:

```swift
.package(url: "https://github.com/Shubzd/FillerKit", from: "0.1.0")
```

FillerKit needs Swift 6 (Xcode 16) and iOS 16, macOS 13 or visionOS 1. Reading `SpeechTranscriber` results needs Xcode 26 and iOS 26, macOS 26 or visionOS 26.

## Use it with SpeechTranscriber

Ask the transcriber for times, then add each final result to the transcript:

```swift
let transcriber = SpeechTranscriber(
    locale: Locale(identifier: "en-US"),
    transcriptionOptions: [],
    reportingOptions: [.volatileResults],
    attributeOptions: [.audioTimeRange])

let analyzer = TranscriptAnalyzer()
var transcript: [SpokenWord] = []

for try await result in transcriber.results where result.isFinal {
    analyzer.append(SpokenWord.words(in: result.text), to: &transcript)
    let metrics = analyzer.metrics(for: transcript)
    print(metrics.fillerCount, metrics.wordsPerMinute)
}
```

Each word has a `kind`, so you can highlight fillers as they appear.

## Use it with another recognizer

Make a `SpokenWord` for each word. If you only have times for whole phrases, let FillerKit share the time between the words:

```swift
let word = SpokenWord("um,", start: 1.2, end: 1.5)
let phrase = SpokenWord.words(in: "we should keep going", start: 1.5, end: 3)
```

## Measure pauses

By default, a pause is a gap of at least one second between two words. That works when the recognizer times each word.

Some time whole phrases, which hides the pauses inside them. `SpeechTranscriber` did this on an iPhone with iOS 26, and timed each word on macOS 27. If yours times phrases, measure the silences in the audio itself:

```swift
let silence = SilenceTracker()

input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
    silence.report(buffer)
    // Send the buffer to the recognizer too.
}

// Later, with the words of a phrase and then the whole transcript:
let words = SpokenWord.words(in: result.text, silences: silence.silences)
let metrics = analyzer.metrics(for: transcript, silences: silence.silences)
```

## Change the words

```swift
var vocabulary = Vocabulary.english
vocabulary.crutchPhrases.append("at the end of the day")
let analyzer = TranscriptAnalyzer(vocabulary: vocabulary)
```

Only English is built in. You can make a `Vocabulary` for any language that puts spaces between words, and [new languages are welcome](CONTRIBUTING.md).

## Limits

- **It can only count what the recognizer writes down.** Recognizers often drop fillers, so expect the count to be too low, sometimes far too low. We tried `SpeechTranscriber` on macOS 27 with eight 90-second clips of real meetings, one speaker each, picked because they are full of fillers. The speakers said "um" or "uh" 290 times, and FillerKit counted 49. The best clip gave 21 of 31, the worst 1 of 46. Test with your own recognizer and speakers before you rely on the numbers. The clips and the hand-made transcripts are from the [AMI Meeting Corpus](https://groups.inf.ed.ac.uk/ami/corpus/) (CC BY 4.0).
- **The word rules are rules of thumb.** They look at the words next to each other, not at meaning, so some sentences will be counted wrongly. If you find one, please open an issue with the sentence.

## License

[MIT](LICENSE)
