import AVFoundation

/// Says words aloud with the friendliest voice on this Mac.
final class Speaker {
    static let sample = "G is for giraffe!"

    /// English voices worth offering, most natural first. Leaves out joke voices, old robotic ones,
    /// and Apple's Siri voices, which macOS keeps for its own apps.
    static func voices() -> [AVSpeechSynthesisVoice] {
        let unwanted = ["com.apple.speech.synthesis.", "com.apple.eloquence.", "com.apple.siri."]
        var seen = Set<String>()
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { voice in
                voice.language.hasPrefix("en") && !unwanted.contains { voice.identifier.hasPrefix($0) }
                    && voice.voiceTraits.isDisjoint(with: [.isNoveltyVoice, .isPersonalVoice])
            }
            .sorted { rank($0) < rank($1) }
            // macOS lists some voices in two sizes, and a few that it then refuses to load.
            .filter { seen.insert($0.name + $0.language).inserted && AVSpeechSynthesisVoice(identifier: $0.identifier) != nil }
    }

    /// Lower is better: quality first, then American voices, then the fuller recordings.
    private static func rank(_ voice: AVSpeechSynthesisVoice) -> (Int, Int, Int, String) {
        (-voice.quality.rawValue, voice.language == "en-US" ? 0 : 1, voice.identifier.contains("super-compact") ? 1 : 0, voice.name)
    }

    static func title(_ voice: AVSpeechSynthesisVoice) -> String {
        let region = Locale(identifier: voice.language).region?.identifier ?? voice.language
        return "\(voice.name) (\(Locale(identifier: "en").localizedString(forRegionCode: region) ?? region))"
    }

    private let synthesizer = AVSpeechSynthesizer()
    private let voice: AVSpeechSynthesisVoice?

    /// Uses the best voice if `identifier` is nil or that voice is no longer installed.
    init(voiceIdentifier identifier: String?) {
        voice = identifier.flatMap(AVSpeechSynthesisVoice.init(identifier:)) ?? Self.voices().first
    }

    func say(_ text: String) {
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance(text))
    }

    func stop() { synthesizer.stopSpeaking(at: .immediate) }

    func utterance(_ text: String) -> AVSpeechUtterance {
        let words = NSMutableAttributedString(string: text)
        if text.hasPrefix("A is ") {
            // Otherwise it is read as the word "a": "uh is for alligator".
            words.addAttribute(NSAttributedString.Key(AVSpeechSynthesisIPANotationAttribute), value: "ˈeɪ", range: NSRange(location: 0, length: 1))
        }
        let utterance = AVSpeechUtterance(attributedString: words)
        utterance.voice = voice
        // A little slower than normal. Slower still, or a raised pitch, starts to sound robotic.
        utterance.rate = 0.47
        return utterance
    }
}
