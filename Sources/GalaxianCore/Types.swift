import Foundation

public enum Playfield {
    public static let width: Double = 672.0
    public static let height: Double = 768.0
    public static let hudBottom: Double = 62.0
    public static let playerY: Double = 674.0
    public static let playerMinX: Double = 28.0
    public static let playerMaxX: Double = 644.0

    // 46-alien convoy formation layout (10 columns x 6 rows)
    public static let formationOriginY: Double = 112.0
    public static let colSpacing: Double = 46.0
    public static let rowSpacing: Double = 38.0
    public static let cols = 10
    public static let rows = 6

    public static let bonusLifeScore = 7_000
    public static let maxReserveShips = 5
}

public struct Vec2: Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(_ x: Double = 0, _ y: Double = 0) {
        self.x = x
        self.y = y
    }

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Vec2(0, 0)

    public var lengthSquared: Double { x * x + y * y }
    public var length: Double { sqrt(lengthSquared) }

    public func distance(to other: Vec2) -> Double {
        (other - self).length
    }

    public func normalized() -> Vec2 {
        let len = length
        guard len > 1e-9 else { return .zero }
        return Vec2(x / len, y / len)
    }

    public static func + (lhs: Vec2, rhs: Vec2) -> Vec2 {
        Vec2(lhs.x + rhs.x, lhs.y + rhs.y)
    }

    public static func - (lhs: Vec2, rhs: Vec2) -> Vec2 {
        Vec2(lhs.x - rhs.x, lhs.y - rhs.y)
    }

    public static func * (lhs: Vec2, rhs: Double) -> Vec2 {
        Vec2(lhs.x * rhs, lhs.y * rhs)
    }

    public static func * (lhs: Double, rhs: Vec2) -> Vec2 {
        Vec2(lhs * rhs.x, lhs * rhs.y)
    }

    public static func / (lhs: Vec2, rhs: Double) -> Vec2 {
        Vec2(lhs.x / rhs, lhs.y / rhs)
    }
}

public struct ColorRGBA: Equatable, Sendable {
    public var r: Float
    public var g: Float
    public var b: Float
    public var a: Float

    public init(r: Float, g: Float, b: Float, a: Float = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public init(hex: UInt32, alpha: Float = 1.0) {
        self.r = Float((hex >> 16) & 0xFF) / 255.0
        self.g = Float((hex >> 8) & 0xFF) / 255.0
        self.b = Float(hex & 0xFF) / 255.0
        self.a = alpha
    }

    public func scaled(_ factor: Float, alpha: Float? = nil) -> ColorRGBA {
        ColorRGBA(r: r * factor, g: g * factor, b: b * factor, a: alpha ?? a)
    }

    public func withAlpha(_ alpha: Float) -> ColorRGBA {
        ColorRGBA(r: r, g: g, b: b, a: alpha)
    }

    public static let black = ColorRGBA(r: 0, g: 0, b: 0, a: 1)
    public static let white = ColorRGBA(r: 1, g: 1, b: 1, a: 1)
}

public enum DisplayMode: Int, CaseIterable, Codable, Sendable {
    case phosphorHD = 0
    case arcadeCRT = 1
    case pureCrisp = 2

    public var title: String {
        switch self {
        case .phosphorHD: return "Phosphor HD"
        case .arcadeCRT: return "Arcade CRT"
        case .pureCrisp: return "Pure Crisp"
        }
    }

    public func next() -> DisplayMode {
        let all = DisplayMode.allCases
        return all[(rawValue + 1) % all.count]
    }
}

public enum InputGlyphStyle: Int, Equatable, Sendable {
    case keyboardMouse = 0
    case playStation = 1
    case xbox = 2
}

public enum AlienRank: Int, CaseIterable, Sendable {
    case flagship = 0
    case redEscort = 1
    case purpleEmissary = 2
    case blueDrone = 3

    public var formationPoints: Int {
        switch self {
        case .flagship: return 60
        case .redEscort: return 50
        case .purpleEmissary: return 40
        case .blueDrone: return 30
        }
    }

    public var divingPoints: Int {
        switch self {
        case .flagship: return 150
        case .redEscort: return 100
        case .purpleEmissary: return 80
        case .blueDrone: return 60
        }
    }
}

public struct HighScoreEntryState: Equatable, Sendable {
    public static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 ")
    public var letters: [Int] = [0, 0, 0]
    public var activeSlot: Int = 0
    public var score: Int
    public var stage: Int

    public init(score: Int, stage: Int) {
        self.score = score
        self.stage = stage
    }

    public var initialsString: String {
        String(letters.map { Self.alphabet[$0] })
    }
}

public enum GamePhase: Equatable, Sendable {
    case title
    case stageIntro(timer: Double)
    case playing
    case playerHit(timer: Double)
    case stageClear(timer: Double)
    case highScoreEntry(HighScoreEntryState)
    case gameOver
}

public enum GameSoundEvent: Equatable, Sendable {
    case laserFire(x: Float)
    case alienDestroyed(isFlagship: Bool, x: Float)
    case flagshipBonus(points: Int, x: Float)
    case playerDeath(x: Float)
    case stageStart
    case extraLife
    case enemyShot(x: Float)
}

public enum HapticEvent: Equatable, Sendable {
    case shot
    case kill(heavy: Bool)
    case flagshipBonus
    case playerDeath
    case extraLife
}
