import XCTest
@testable import GalaxianCore

final class GameEngineTests: XCTestCase {

    private func makeTempStore() -> (HighScoreStore, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GalaxianTests-\(UUID().uuidString)", isDirectory: true)
        return (HighScoreStore(fileURL: dir.appendingPathComponent("highscores.json")), dir)
    }

    func testInitialFormationHas46AliensWithAuthenticCounts() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        XCTAssertEqual(engine.aliens.count, 46)
        XCTAssertEqual(engine.aliens.filter { $0.rank == .flagship }.count, 2)
        XCTAssertEqual(engine.aliens.filter { $0.rank == .redEscort }.count, 6)
        XCTAssertEqual(engine.aliens.filter { $0.rank == .purpleEmissary }.count, 8)
        XCTAssertEqual(engine.aliens.filter { $0.rank == .blueDrone }.count, 30)
    }

    func testFormationVsDivingScoringAcrossRanks() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        // Keep an extra alien alive so stageClear doesn't end .playing early
        engine.spawnTestAlien(rank: .blueDrone, col: 0, row: 5, state: .inFormation)

        // Formation Blue Drone = 30
        let pos1 = engine.formationPosition(col: 5, row: 4)
        engine.spawnTestAlien(rank: .blueDrone, col: 5, row: 4, state: .inFormation, pos: pos1)
        engine.spawnTestPlayerShot(pos: pos1 + Vec2(0, 6))
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.score, 30)

        // Diving Purple Emissary = 80
        let pos2 = Vec2(300, 300)
        engine.spawnTestAlien(rank: .purpleEmissary, col: 4, row: 2, state: .diving, pos: pos2)
        engine.spawnTestPlayerShot(pos: pos2 + Vec2(0, 6))
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.score, 30 + 80)

        // Diving Red Escort = 100
        let pos3 = Vec2(320, 340)
        engine.spawnTestAlien(rank: .redEscort, col: 4, row: 1, state: .diving, pos: pos3)
        engine.spawnTestPlayerShot(pos: pos3 + Vec2(0, 6))
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.score, 30 + 80 + 100)
    }

    func testFlagshipSquadron800And200ScoringPlusEnemyCeasefire() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        // Case A: Destroy both Red Escorts first, then Flagship -> 100 + 100 + 800 = 1000
        let engineA = GameEngine(highScoreStore: store)
        engineA.clearForTesting()
        engineA.spawnTestAlien(rank: .blueDrone, col: 0, row: 5, state: .inFormation)
        let sqA = engineA.launchTestFlagshipSquadron(at: Vec2(336, 260))

        for eid in sqA.escortIds {
            let ePos = engineA.aliens.first(where: { $0.id == eid })!.pos
            engineA.spawnTestPlayerShot(pos: ePos + Vec2(0, 6))
            engineA.update(dt: 1.0 / 120.0)
        }
        XCTAssertEqual(engineA.score, 200)

        let fPosA = engineA.aliens.first(where: { $0.id == sqA.flagshipId })!.pos
        engineA.spawnTestPlayerShot(pos: fPosA + Vec2(0, 6))
        engineA.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engineA.score, 1000)
        XCTAssertGreaterThan(engineA.enemyFireFreezeTimer, 2.0)

        // Case B: Destroy Flagship while both escorts are still alive -> 200 pts
        let engineB = GameEngine(highScoreStore: store)
        engineB.clearForTesting()
        engineB.spawnTestAlien(rank: .blueDrone, col: 0, row: 5, state: .inFormation)
        let sqB = engineB.launchTestFlagshipSquadron(at: Vec2(336, 260))
        let fPosB = engineB.aliens.first(where: { $0.id == sqB.flagshipId })!.pos
        engineB.spawnTestPlayerShot(pos: fPosB + Vec2(0, 6))
        engineB.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engineB.score, 200)
    }

    func testSinglePlayerShotLimitAndReloadOnExit() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        engine.spawnTestAlien(rank: .blueDrone, col: 0, row: 5, state: .inFormation)
        engine.setPlayerX(500)

        engine.requestFire()
        engine.update(dt: 1.0 / 120.0)
        XCTAssertNotNil(engine.playerShot)
        let firstY = engine.playerShot!.pos.y

        // Requesting another fire while shot is in flight does not spawn a second shot
        engine.requestFire()
        engine.update(dt: 1.0 / 120.0)
        XCTAssertNotNil(engine.playerShot)
        XCTAssertLessThan(engine.playerShot!.pos.y, firstY)

        // Advance until shot leaves top of playfield and reloads
        for _ in 0..<120 {
            engine.update(dt: 1.0 / 120.0)
            if engine.playerShot == nil { break }
        }
        XCTAssertNil(engine.playerShot)

        engine.requestFire()
        engine.update(dt: 1.0 / 120.0)
        XCTAssertNotNil(engine.playerShot)
    }

    func testDivingAlienLoopsBackToFormationWhenManyRemainAndFrenziesWhenFewRemain() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        // With > 5 aliens, diver returns to formation
        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        for col in 0..<6 {
            engine.spawnTestAlien(rank: .blueDrone, col: col, row: 5, state: .inFormation)
        }
        let diverId = engine.spawnTestAlien(rank: .redEscort, col: 6, row: 1, state: .diving, pos: Vec2(336, Playfield.height + 10))
        for _ in 0..<6 {
            engine.update(dt: 1.0 / 30.0)
        }
        let diver = engine.aliens.first(where: { $0.id == diverId })!
        XCTAssertEqual(diver.state, .returning)

        // With <= 5 aliens, diver stays .diving across wrap
        let engineFrenzy = GameEngine(highScoreStore: store)
        engineFrenzy.clearForTesting()
        let frenzyId = engineFrenzy.spawnTestAlien(rank: .redEscort, col: 6, row: 1, state: .diving, pos: Vec2(336, Playfield.height + 10))
        for _ in 0..<6 {
            engineFrenzy.update(dt: 1.0 / 30.0)
        }
        let frenzyDiver = engineFrenzy.aliens.first(where: { $0.id == frenzyId })!
        XCTAssertEqual(frenzyDiver.state, .diving)
    }

    func testBonusGalaxipAwardedAt7000Points() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        XCTAssertEqual(engine.lives, 3)

        engine.addPointsForTesting(7_050)
        XCTAssertEqual(engine.lives, 4)
        XCTAssertTrue(engine.bonusShipAwarded)
        XCTAssertTrue(engine.drainSoundEvents().contains(.extraLife))
    }

    func testEnemyShotHitsPlayerAndFinalLifeEndsGame() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        engine.spawnTestAlien(rank: .blueDrone, col: 0, row: 5, state: .inFormation)
        engine.setLivesForTesting(1)
        engine.setPlayerX(336)

        engine.spawnTestEnemyShot(pos: Vec2(336, Playfield.playerY - 2))
        engine.update(dt: 1.0 / 120.0)

        guard case .playerHit = engine.phase else {
            XCTFail("Expected .playerHit phase")
            return
        }

        for _ in 0..<120 {
            engine.update(dt: 1.0 / 60.0)
            if case .gameOver = engine.phase { break }
        }
        XCTAssertEqual(engine.phase, .gameOver)
    }

    func testClearingAllAliensAdvancesToStage2() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        let pos = engine.formationPosition(col: 4, row: 3)
        engine.spawnTestAlien(rank: .blueDrone, col: 4, row: 3, state: .inFormation, pos: pos)
        engine.spawnTestPlayerShot(pos: pos + Vec2(0, 6))
        engine.update(dt: 1.0 / 120.0)

        guard case .stageClear = engine.phase else {
            XCTFail("Expected .stageClear after clearing all aliens")
            return
        }

        for _ in 0..<200 {
            engine.update(dt: 1.0 / 60.0)
            if case .playing = engine.phase { break }
        }
        XCTAssertEqual(engine.phase, .playing)
        XCTAssertEqual(engine.stage, 2)
        XCTAssertEqual(engine.aliens.count, 46)
    }

    func testHighScoreStorePersistsSortsAndCapsAtEight() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        store.record(initials: "AAA", score: 25_000, stage: 9)
        store.record(initials: "BBB", score: 31_000, stage: 12)
        store.record(initials: "LOW", score: 400, stage: 1)

        XCTAssertEqual(store.entries.count, HighScoreStore.maxEntries)
        XCTAssertEqual(store.entries[0].initials, "BBB")
        XCTAssertEqual(store.entries[0].score, 31_000)

        let reloaded = HighScoreStore(fileURL: store.fileURL)
        XCTAssertEqual(reloaded.entries.count, HighScoreStore.maxEntries)
        XCTAssertEqual(reloaded.entries[0].initials, "BBB")
        XCTAssertEqual(reloaded.topScore, 31_000)
    }
}
