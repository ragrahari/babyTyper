import AppKit

/// What a key press shows and says.
struct Card: Equatable {
    var big: String      // the letter or number, empty for a picture-only card
    var picture: String  // emoji
    var word: String
    var speech: String
}

enum Content {
    static let letters: [Character: (emoji: String, word: String)] = [
        "A": ("🐊", "Alligator"), "B": ("🐻", "Bear"), "C": ("🐱", "Cat"), "D": ("🐶", "Dog"),
        "E": ("🐘", "Elephant"), "F": ("🐟", "Fish"), "G": ("🦒", "Giraffe"), "H": ("🦛", "Hippo"),
        "I": ("🦎", "Iguana"), "J": ("🪼", "Jellyfish"), "K": ("🐨", "Koala"), "L": ("🦁", "Lion"),
        "M": ("🐵", "Monkey"), "N": ("🪺", "Nest"), "O": ("🦉", "Owl"), "P": ("🐧", "Penguin"),
        "Q": ("👸", "Queen"), "R": ("🐰", "Rabbit"), "S": ("🐍", "Snake"), "T": ("🐯", "Tiger"),
        "U": ("🦄", "Unicorn"), "V": ("🌋", "Volcano"), "W": ("🐳", "Whale"), "X": ("🦊", "Fox"),
        "Y": ("🪀", "Yo-yo"), "Z": ("🦓", "Zebra"),
    ]

    static let numberWords = ["Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"]

    /// Shown for every key that is not a letter or number.
    static let surprises: [(emoji: String, word: String)] = [
        ("🐸", "Frog"), ("🦆", "Duck"), ("🐮", "Cow"), ("🐷", "Pig"), ("🐔", "Chicken"), ("🐴", "Horse"),
        ("🐑", "Sheep"), ("🐢", "Turtle"), ("🦋", "Butterfly"), ("🐝", "Bee"), ("🐙", "Octopus"),
        ("🦖", "Dinosaur"), ("🚗", "Car"), ("🚂", "Train"), ("🚀", "Rocket"), ("🎈", "Balloon"),
        ("🌈", "Rainbow"), ("🍎", "Apple"), ("🍌", "Banana"), ("⚽️", "Ball"),
    ]

    /// Number keys by position, so Shift or another layout does not matter.
    static let digitKeys: [UInt16: Int] = [
        29: 0, 18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9,
        82: 0, 83: 1, 84: 2, 85: 3, 86: 4, 87: 5, 88: 6, 89: 7, 91: 8, 92: 9,
    ]

    static func card(for event: CGEvent) -> Card {
        if event.type == .keyDown, let key = NSEvent(cgEvent: event) {
            if let digit = digitKeys[key.keyCode] { return numberCard(digit) }
            let typed = key.characters(byApplyingModifiers: [])?.uppercased() ?? ""
            if typed.count == 1, let letter = typed.first, let card = letterCard(letter) { return card }
        }
        let pick = surprises.randomElement()!
        return Card(big: "", picture: pick.emoji, word: pick.word, speech: greeting(pick.word))
    }

    static func letterCard(_ letter: Character) -> Card? {
        guard let item = letters[letter] else { return nil }
        let speech = letter == "X" ? "X is at the end of fox!" : "\(letter) is for \(item.word.lowercased())!"
        return Card(big: String(letter), picture: item.emoji, word: item.word, speech: speech)
    }

    static func numberCard(_ digit: Int) -> Card {
        let stars = digit == 0 ? "Zero!" : digit == 1 ? "One star!" : "\(numberWords[digit]) stars!"
        return Card(big: String(digit), picture: String(repeating: "⭐️", count: digit), word: numberWords[digit], speech: stars)
    }

    private static func greeting(_ word: String) -> String {
        let name = word.lowercased()
        let article = "aeiou".contains(name.first!) ? "an" : "a"
        return ["Hello, \(name)!", "Look, it's \(article) \(name)!", "I see \(article) \(name)!"].randomElement()!
    }
}
