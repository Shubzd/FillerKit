# Contributing

Thanks for helping. Bug reports, word lists and code are all welcome.

## Report a sentence that is counted wrongly

Open an issue with the sentence, what FillerKit counted and what you expected. If a recognizer produced the text, say which one and on which system.

## Add a language

You need to speak it well. In `Sources/FillerKit/Vocabulary.swift`, add a vocabulary next to `english`:

- `fillers`: how recognizers spell each filler, and the label to count it under.
- `crutchPhrases`: words and phrases people often want to say less.
- `crutchExceptions`: words that make a crutch phrase ordinary speech when they come right before it.
- `misheardFillers`: real words that a recognizer writes when it hears a filler. Only add one that you have seen happen.

When in doubt, leave a word out. Marking ordinary speech as a filler is worse than missing one.

Add tests to `Tests/FillerKitTests/ClassificationTests.swift`. Include sentences that should count and sentences that should not.

## Change the code

Run the tests with `swift test`. A bug fix needs a test that fails without it. For a larger change, please open an issue first.
