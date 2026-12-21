import BBCHighScores
import Foundation

public struct HighScoreEntry: BBCHighScoreRecord {
    public let initials: String
    public let score: Int
    public let stage: Int

    public init(initials: String, score: Int, stage: Int) {
        let cleaned = initials
            .uppercased()
            .filter { $0.isLetter || $0.isNumber || $0 == " " }
            .prefix(3)
        self.initials = String(cleaned).padding(toLength: 3, withPad: " ", startingAt: 0)
        self.score = max(0, score)
        self.stage = max(1, stage)
    }
}

public final class HighScoreStore {
    public static let maxEntries = 8

    public static let defaultEntries: [HighScoreEntry] = [
        HighScoreEntry(initials: "KEL", score: 22_000, stage: 8),
        HighScoreEntry(initials: "REE", score: 17_500, stage: 7),
        HighScoreEntry(initials: "COR", score: 13_500, stage: 6),
        HighScoreEntry(initials: "TID", score: 10_000, stage: 5),
        HighScoreEntry(initials: "SAL", score: 7_500, stage: 4),
        HighScoreEntry(initials: "FIN", score: 5_000, stage: 3),
        HighScoreEntry(initials: "MER", score: 3_500, stage: 2),
        HighScoreEntry(initials: "DEP", score: 2_000, stage: 1)
    ]

    public let fileURL: URL
    private let store: BBCHighScoreStore<HighScoreEntry>

    public var entries: [HighScoreEntry] { store.entries }
    public var topScore: Int { store.highest }

    public init(fileURL: URL? = nil) {
        let resolvedURL = fileURL ?? BBCHighScoreStore<HighScoreEntry>.defaultURL(appFolder: "Galaxian")
        self.fileURL = resolvedURL
        self.store = BBCHighScoreStore(
            fileURL: resolvedURL,
            maxEntries: Self.maxEntries,
            defaultHighest: 0,
            seed: Self.defaultEntries,
            prettyPrint: true,
            sort: { $0.score != $1.score ? $0.score > $1.score : $0.stage > $1.stage }
        )
    }

    public func qualifies(score: Int) -> Bool {
        store.qualifies(score)
    }

    @discardableResult
    public func record(initials: String, score: Int, stage: Int) -> [HighScoreEntry] {
        store.insert(HighScoreEntry(initials: initials, score: score, stage: stage))
        return store.entries
    }

    public func load() { store.reload() }
    public func save() { store.save() }
}
