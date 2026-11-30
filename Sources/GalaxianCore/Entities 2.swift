import Foundation

public enum CreatureFlightState: Equatable, Sendable {
    case inFormation
    case peelingOut
    case diving
    case returning
}

public struct Creature: Equatable, Sendable {
    public let id: Int
    public let rank: CreatureRank
    public let gridCol: Int
    public let gridRow: Int

    public var state: CreatureFlightState
    public var pos: Vec2
    public var vel: Vec2
    public var angle: Double          // Radians (0 = facing up/formation, pi = diving down)
    public var stateTimer: Double
    public var peelSign: Double       // -1.0 (left peel) or +1.0 (right peel)
    public var squadronId: Int?
    public var escortOffsetX: Double
    public var shotsRemaining: Int
    public var shotTimer: Double
    public var animPhase: Double
    public var diveSpeed: Double

    public init(
        id: Int,
        rank: CreatureRank,
        gridCol: Int,
        gridRow: Int,
        pos: Vec2
    ) {
        self.id = id
        self.rank = rank
        self.gridCol = gridCol
        self.gridRow = gridRow
        self.state = .inFormation
        self.pos = pos
        self.vel = .zero
        self.angle = 0
        self.stateTimer = 0
        self.peelSign = 1.0
        self.squadronId = nil
        self.escortOffsetX = 0
        self.shotsRemaining = 0
        self.shotTimer = 0
        self.animPhase = Double(gridCol + gridRow) * 0.6
        self.diveSpeed = 230.0
    }
}

public struct MatriarchSquadron: Equatable, Sendable {
    public let id: Int
    public let matriarchId: Int
    public let initialEscortCount: Int
    public var escortsDestroyed: Int

    public init(id: Int, matriarchId: Int, initialEscortCount: Int) {
        self.id = id
        self.matriarchId = matriarchId
        self.initialEscortCount = initialEscortCount
        self.escortsDestroyed = 0
    }
}

public struct PlayerShot: Equatable, Sendable {
    public var pos: Vec2
    public let speed: Double

    public init(pos: Vec2, speed: Double = 1080.0) {
        self.pos = pos
        self.speed = speed
    }
}

public struct EnemyShot: Equatable, Sendable {
    public let id: Int
    public var pos: Vec2
    public var vel: Vec2

    public init(id: Int, pos: Vec2, vel: Vec2) {
        self.id = id
        self.pos = pos
        self.vel = vel
    }
}

public struct ExplosionBurst: Equatable, Sendable {
    public var pos: Vec2
    public var age: Double
    public let duration: Double
    public let maxRadius: Double
    public let colorPrimary: ColorRGBA
    public let colorSecondary: ColorRGBA
    public let isPlayer: Bool

    public var isFinished: Bool { age >= duration }

    public init(
        pos: Vec2,
        duration: Double = 0.42,
        maxRadius: Double = 24.0,
        colorPrimary: ColorRGBA,
        colorSecondary: ColorRGBA,
        isPlayer: Bool = false
    ) {
        self.pos = pos
        self.age = 0
        self.duration = duration
        self.maxRadius = maxRadius
        self.colorPrimary = colorPrimary
        self.colorSecondary = colorSecondary
        self.isPlayer = isPlayer
    }
}

public struct FloatingScore: Equatable, Sendable {
    public var pos: Vec2
    public let text: String
    public let color: ColorRGBA
    public var age: Double
    public let lifetime: Double

    public var isFinished: Bool { age >= lifetime }

    public init(pos: Vec2, text: String, color: ColorRGBA, lifetime: Double = 1.0) {
        self.pos = pos
        self.text = text
        self.color = color
        self.age = 0
        self.lifetime = lifetime
    }
}

public struct SparkParticle: Equatable, Sendable {
    public var pos: Vec2
    public var vel: Vec2
    public var age: Double
    public let lifetime: Double
    public let color: ColorRGBA
    public let size: Double

    public var isFinished: Bool { age >= lifetime }

    public init(pos: Vec2, vel: Vec2, lifetime: Double, color: ColorRGBA, size: Double = 2.6) {
        self.pos = pos
        self.vel = vel
        self.age = 0
        self.lifetime = lifetime
        self.color = color
        self.size = size
    }
}

public struct Star: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public let speed: Double
    public let color: ColorRGBA
    public var blinkPhase: Double
    public let blinkRate: Double
    public let size: Double

    public init(
        x: Double,
        y: Double,
        speed: Double,
        color: ColorRGBA,
        blinkPhase: Double,
        blinkRate: Double,
        size: Double
    ) {
        self.x = x
        self.y = y
        self.speed = speed
        self.color = color
        self.blinkPhase = blinkPhase
        self.blinkRate = blinkRate
        self.size = size
    }
}
