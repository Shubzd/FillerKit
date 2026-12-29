/// The words to listen for in one language.
///
/// Start from ``english`` and change what you need, or build one for another
/// language. Case and outer punctuation do not matter.
public struct Vocabulary: Hashable, Sendable {

    /// A real word that a recognizer writes when it hears a filler.
    public struct MisheardFiller: Hashable, Sendable {
        /// The filler it is counted as.
        public var label: String
        /// Words that cannot follow the real word. When one does, or nothing does,
        /// or punctuation closes the word, it was the filler.
        public var cannotPrecede: Set<String>

        public init(label: String, cannotPrecede: Set<String>) {
            self.label = label
            self.cannotPrecede = cannotPrecede
        }
    }

    /// Every spelling of a filler, and the label it is counted under. Several
    /// spellings can share a label, so "um" and "umm" are tallied together.
    public var fillers: [String: String]

    /// Words and phrases to count as crutches, such as "basically" or "you know".
    /// Where two overlap, the longer one wins.
    public var crutchPhrases: [String]

    /// For a crutch phrase, the words that make it ordinary speech when they come
    /// right before it: "like" is a crutch, but not after "would".
    public var crutchExceptions: [String: Set<String>]

    /// Real words that may be a misheard filler.
    public var misheardFillers: [String: MisheardFiller]

    public init(
        fillers: [String: String],
        crutchPhrases: [String] = [],
        crutchExceptions: [String: Set<String>] = [:],
        misheardFillers: [String: MisheardFiller] = [:]
    ) {
        self.fillers = fillers
        self.crutchPhrases = crutchPhrases
        self.crutchExceptions = crutchExceptions
        self.misheardFillers = misheardFillers
    }
}

extension Vocabulary {

    /// English fillers and common crutch phrases.
    public static let english = Vocabulary(
        fillers: [
            "um": "um", "umm": "um", "ummm": "um", "uhm": "um",
            "uh": "uh", "uhh": "uh", "uhhh": "uh", "ah": "uh", "ahh": "uh", "ahhh": "uh",
            "er": "er", "err": "er", "erm": "er",
            "hmm": "hmm", "hm": "hmm", "hmmm": "hmm", "mm": "hmm", "mmm": "hmm", "mhm": "hmm",
            "eh": "eh",
        ],
        crutchPhrases: [
            "like", "basically", "actually", "literally", "you know", "kind of",
            "sort of", "i mean", "honestly", "obviously",
        ],
        crutchExceptions: [
            // "I like it", "I'd like to", "it looks like", "something like that"
            "like": [
                "i", "you", "we", "they", "he", "she", "it", "would", "will", "might", "really",
                "i'd", "you'd", "we'd", "they'd", "he'd", "she'd", "who'd",
                "i'll", "you'll", "we'll", "they'll", "he'll", "she'll",
                "do", "does", "did", "not", "to", "just",
                "don't", "doesn't", "didn't", "won't", "wouldn't",
                "dont", "doesnt", "didnt", "wont", "wouldnt",
                "look", "looks", "looked", "feel", "feels", "felt",
                "sound", "sounds", "sounded", "seem", "seems", "seemed",
                "something", "anything", "nothing", "much", "exactly", "things", "stuff",
                "people", "more", "less",
            ],
            // "what kind of music", "some sort of bird"
            "kind of": kindExceptions,
            "sort of": kindExceptions,
            // "do you know the answer", "let you know"
            "you know": [
                "do", "did", "don't", "didn't", "dont", "didnt", "if", "let", "when", "once",
                "before", "until", "what", "how", "as",
            ],
            // "that is what I mean"
            "i mean": ["what", "when", "if"],
        ],
        misheardFillers: [
            // Apple's iOS 26 model can write "uh" as the article "a": "the arm and a of
            // this chat". Adverbs are left out on purpose: "a very good day" is fine.
            "a": MisheardFiller(label: "uh", cannotPrecede: [
                "a", "an", "the", "of", "and", "or", "but", "so", "to", "in", "on", "at",
                "for", "with", "from", "by", "is", "are", "was", "were", "be", "been",
                "i", "you", "we", "they", "he", "she", "it", "this", "that", "these",
                "those", "my", "your", "our", "their", "his", "her", "its", "if", "then",
                "than", "because", "when", "while", "where", "what", "which", "who",
                "how", "also", "like", "okay", "ok", "yeah", "actually", "basically",
                "as", "about", "into", "over", "after", "before",
            ])
        ]
    )

    private static let kindExceptions: Set<String> = [
        "what", "which", "this", "that", "these", "those", "a", "the", "some", "any", "every",
        "each", "another", "other", "same", "different", "new", "right", "wrong", "certain",
        "no", "one", "his", "her", "my", "your", "our", "their",
    ]
}
