import Foundation

// MARK: - Wardrobe options

enum HatStyle: String, CaseIterable, Codable, Sendable {
    case off, topHat, bobble, crown, cowboy, party, earmuffs, viking, santa, elf, antlers, headphones, pirate

    /// The twelve hats shown in the 4×3 grid (in grid order).
    static let grid: [HatStyle] = [.topHat, .bobble, .crown, .cowboy,
                                   .party, .earmuffs, .viking, .santa,
                                   .elf, .antlers, .headphones, .pirate]

    var title: String {
        switch self {
        case .off: return "None"
        case .topHat: return "Top hat"
        case .bobble: return "Bobble hat"
        case .crown: return "Crown"
        case .cowboy: return "Cowboy hat"
        case .party: return "Party hat"
        case .earmuffs: return "Earmuffs"
        case .viking: return "Viking"
        case .santa: return "Santa hat"
        case .elf: return "Elf hat"
        case .antlers: return "Antlers"
        case .headphones: return "Headphones"
        case .pirate: return "Pirate hat"
        }
    }
}

enum NoseStyle: String, CaseIterable, Codable, Sendable {
    case carrot, longCarrot, redBall, coal
    var title: String {
        switch self {
        case .carrot: return "Carrot"
        case .longCarrot: return "Long carrot"
        case .redBall: return "Clown"
        case .coal: return "Button"
        }
    }
}

enum EyeStyle: String, CaseIterable, Codable, Sendable {
    case coal, googly, happy, lashes
    var title: String {
        switch self {
        case .coal: return "Coal"
        case .googly: return "Googly"
        case .happy: return "Happy"
        case .lashes: return "Lashes"
        }
    }
}

enum GlassesStyle: String, CaseIterable, Codable, Sendable {
    case off, round, shades, heart
    var title: String {
        switch self {
        case .off: return "None"
        case .round: return "Round"
        case .shades: return "Shades"
        case .heart: return "Hearts"
        }
    }
}

enum MustacheStyle: String, CaseIterable, Codable, Sendable {
    case off, handlebar, chevron, curly
    var title: String {
        switch self {
        case .off: return "None"
        case .handlebar: return "Handlebar"
        case .chevron: return "Chevron"
        case .curly: return "Curly"
        }
    }
}

enum CoatButtons: String, CaseIterable, Codable, Sendable {
    case off, coal, colorful, gold
    var title: String {
        switch self {
        case .off: return "None"
        case .coal: return "Coal"
        case .colorful: return "Candy"
        case .gold: return "Gold"
        }
    }
}

enum BodySize: String, CaseIterable, Codable, Sendable {
    case small, medium, large
    var title: String {
        switch self {
        case .small: return "Small"
        case .medium: return "Medium"
        case .large: return "Large"
        }
    }
    var factor: CGFloat {
        switch self {
        case .small: return 0.85
        case .medium: return 1.0
        case .large: return 1.15
        }
    }
}

enum SnowColor: String, CaseIterable, Codable, Sendable {
    case white, icy, pink, lemon
    var title: String {
        switch self {
        case .white: return "Fresh"
        case .icy: return "Icy"
        case .pink: return "Sunset"
        case .lemon: return "Lemon"
        }
    }
}

enum ScarfStyle: String, CaseIterable, Codable, Sendable {
    case off, red, blue, green, purple, yellow, striped, rainbow
    var title: String {
        switch self {
        case .off: return "None"
        case .red: return "Red"
        case .blue: return "Blue"
        case .green: return "Green"
        case .purple: return "Purple"
        case .yellow: return "Yellow"
        case .striped: return "Candy cane"
        case .rainbow: return "Rainbow"
        }
    }
}

enum SweaterStyle: String, CaseIterable, Codable, Sendable {
    case off, red, green, nordic
    var title: String {
        switch self {
        case .off: return "None"
        case .red: return "Red knit"
        case .green: return "Green knit"
        case .nordic: return "Nordic"
        }
    }
}

enum BowTieStyle: String, CaseIterable, Codable, Sendable {
    case off, red, black, polka
    var title: String {
        switch self {
        case .off: return "None"
        case .red: return "Red"
        case .black: return "Tuxedo"
        case .polka: return "Polka"
        }
    }
}

// MARK: - Outfit

struct Outfit: Codable, Equatable, Sendable {
    var hat: HatStyle = .topHat
    var nose: NoseStyle = .carrot
    var eyes: EyeStyle = .coal
    var glasses: GlassesStyle = .off
    var mustache: MustacheStyle = .off
    var buttons: CoatButtons = .coal
    var size: BodySize = .medium
    var snow: SnowColor = .white
    var scarf: ScarfStyle = .red
    var sweater: SweaterStyle = .off
    var bowTie: BowTieStyle = .off

    init() {}

    // Tolerant decoding: unknown / missing values fall back to defaults.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Outfit()
        func get<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            ((try? c.decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
        }
        hat = get(.hat, d.hat)
        nose = get(.nose, d.nose)
        eyes = get(.eyes, d.eyes)
        glasses = get(.glasses, d.glasses)
        mustache = get(.mustache, d.mustache)
        buttons = get(.buttons, d.buttons)
        size = get(.size, d.size)
        snow = get(.snow, d.snow)
        scarf = get(.scarf, d.scarf)
        sweater = get(.sweater, d.sweater)
        bowTie = get(.bowTie, d.bowTie)
    }

    static func random() -> Outfit {
        var o = Outfit()
        o.hat = HatStyle.grid.randomElement() ?? .topHat
        o.nose = NoseStyle.allCases.randomElement() ?? .carrot
        o.eyes = EyeStyle.allCases.randomElement() ?? .coal
        o.glasses = GlassesStyle.allCases.randomElement() ?? .off
        o.mustache = MustacheStyle.allCases.randomElement() ?? .off
        o.buttons = CoatButtons.allCases.randomElement() ?? .coal
        o.size = BodySize.allCases.randomElement() ?? .medium
        o.snow = SnowColor.allCases.randomElement() ?? .white
        o.scarf = ScarfStyle.allCases.randomElement() ?? .red
        o.sweater = SweaterStyle.allCases.randomElement() ?? .off
        o.bowTie = BowTieStyle.allCases.randomElement() ?? .off
        return o
    }
}

extension Notification.Name {
    static let outfitChanged = Notification.Name("SnowBuddyOutfitChanged")
}

/// Holds the current outfit, persists it to UserDefaults and broadcasts changes.
@MainActor
final class OutfitStore: ObservableObject {
    static let shared = OutfitStore()
    private static let key = "SnowBuddy.outfit"

    @Published var outfit: Outfit {
        didSet {
            guard outfit != oldValue else { return }
            if let data = try? JSONEncoder().encode(outfit) {
                UserDefaults.standard.set(data, forKey: Self.key)
            }
            NotificationCenter.default.post(name: .outfitChanged, object: nil)
        }
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(Outfit.self, from: data) {
            outfit = saved
        } else {
            outfit = Outfit()
        }
    }
}

// MARK: - App preferences

enum SnowIntensity: Int, CaseIterable {
    case light = 0, medium, heavy, blizzard
    var title: String {
        switch self {
        case .light: return "Light"
        case .medium: return "Medium"
        case .heavy: return "Heavy"
        case .blizzard: return "Blizzard"
        }
    }
    var factor: CGFloat {
        switch self {
        case .light: return 0.5
        case .medium: return 1.0
        case .heavy: return 1.8
        case .blizzard: return 3.0
        }
    }
}

enum Prefs {
    private static var d: UserDefaults { .standard }

    private static func bool(_ key: String, _ fallback: Bool) -> Bool {
        d.object(forKey: key) as? Bool ?? fallback
    }

    static var snowing: Bool {
        get { bool("SnowBuddy.snowing", true) }
        set { d.set(newValue, forKey: "SnowBuddy.snowing") }
    }
    static var showSnowman: Bool {
        get { bool("SnowBuddy.showSnowman", true) }
        set { d.set(newValue, forKey: "SnowBuddy.showSnowman") }
    }
    static var showPlow: Bool {
        get { bool("SnowBuddy.showPlow", true) }
        set { d.set(newValue, forKey: "SnowBuddy.showPlow") }
    }
    static var intensity: SnowIntensity {
        get { SnowIntensity(rawValue: d.object(forKey: "SnowBuddy.intensity") as? Int ?? 1) ?? .medium }
        set { d.set(newValue.rawValue, forKey: "SnowBuddy.intensity") }
    }
}
