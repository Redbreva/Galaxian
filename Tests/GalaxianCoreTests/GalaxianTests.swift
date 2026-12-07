import XCTest
@testable import GalaxianCore

final class GalaxianTests: XCTestCase {

    private func makeTempStore() -> (HighScoreStore, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GalaxianTests-\(UUID().uuidString)", isDirectory: true)
        return (HighScoreStore(fileURL: dir.appendingPathComponent("highscores.json")), dir)
    }

    func testInitialSchoolHas38Creatures() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        XCTAssertEqual(engine.creatures.count, 38)
        XCTAssertEqual(engine.creatures.filter { $0.rank == .matriarch }.count, 4)
        XCTAssertEqual(engine.creatures.filter { $0.rank == .barbjaw }.count, 6)
        XCTAssertEqual(engine.creatures.filter { $0.rank == .siphon }.count, 8)
        XCTAssertEqual(engine.creatures.filter { $0.rank == .glassfin }.count, 20)
    }

    func testFormationVsDivingScoringAcrossRanks() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        // Keep an extra creature alive so stageClear doesn't end .playing early
        engine.spawnTestCreature(rank: .glassfin, col: 0, row: 4, state: .inFormation)

        // Glassfin in the school
        let pos1 = engine.formationPosition(col: 5, row: 4)
        engine.spawnTestCreature(rank: .glassfin, col: 5, row: 4, state: .inFormation, pos: pos1)
        engine.spawnTestPlayerShot(pos: pos1 + Vec2(0, 6))
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.score, CreatureRank.glassfin.formationPoints)

        // Diving siphon jelly
        let pos2 = Vec2(300, 300)
        engine.spawnTestCreature(rank: .siphon, col: 4, row: 2, state: .diving, pos: pos2)
        engine.spawnTestPlayerShot(pos: pos2 + Vec2(0, 6))
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.score, CreatureRank.glassfin.formationPoints + CreatureRank.siphon.divingPoints)

        // Diving barbjaw
        let pos3 = Vec2(320, 340)
        engine.spawnTestCreature(rank: .barbjaw, col: 4, row: 1, state: .diving, pos: pos3)
        engine.spawnTestPlayerShot(pos: pos3 + Vec2(0, 6))
        engine.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engine.score, CreatureRank.glassfin.formationPoints + CreatureRank.siphon.divingPoints + CreatureRank.barbjaw.divingPoints)
    }

    func testMatriarchSquadronBonusAndStunnedSchool() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        // Case A: both barbjaws first, then the matriarch -> 110 + 110 + 1000
        let engineA = GameEngine(highScoreStore: store)
        engineA.clearForTesting()
        engineA.spawnTestCreature(rank: .glassfin, col: 0, row: 4, state: .inFormation)
        let sqA = engineA.launchTestMatriarchSquadron(at: Vec2(336, 260))

        for eid in sqA.escortIds {
            let ePos = engineA.creatures.first(where: { $0.id == eid })!.pos
            engineA.spawnTestPlayerShot(pos: ePos + Vec2(0, 6))
            engineA.update(dt: 1.0 / 120.0)
        }
        XCTAssertEqual(engineA.score, 220)

        let fPosA = engineA.creatures.first(where: { $0.id == sqA.matriarchId })!.pos
        engineA.spawnTestPlayerShot(pos: fPosA + Vec2(0, 6))
        engineA.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engineA.score, 1220)
        XCTAssertGreaterThan(engineA.enemyFireFreezeTimer, 2.0)

        // Case B: the matriarch while both escorts are alive -> 250
        let engineB = GameEngine(highScoreStore: store)
        engineB.clearForTesting()
        engineB.spawnTestCreature(rank: .glassfin, col: 0, row: 4, state: .inFormation)
        let sqB = engineB.launchTestMatriarchSquadron(at: Vec2(336, 260))
        let fPosB = engineB.creatures.first(where: { $0.id == sqB.matriarchId })!.pos
        engineB.spawnTestPlayerShot(pos: fPosB + Vec2(0, 6))
        engineB.update(dt: 1.0 / 120.0)
        XCTAssertEqual(engineB.score, 250)
    }

    func testSinglePlayerShotLimitAndReloadOnExit() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        engine.spawnTestCreature(rank: .glassfin, col: 0, row: 4, state: .inFormation)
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

    func testDivingCreatureLoopsBackToFormationWhenManyRemainAndFrenziesWhenFewRemain() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        // With > 5 creatures, diver returns to formation
        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        for col in 0..<6 {
            engine.spawnTestCreature(rank: .glassfin, col: col, row: 4, state: .inFormation)
        }
        let diverId = engine.spawnTestCreature(rank: .barbjaw, col: 6, row: 1, state: .diving, pos: Vec2(336, Playfield.height + 10))
        for _ in 0..<6 {
            engine.update(dt: 1.0 / 30.0)
        }
        let diver = engine.creatures.first(where: { $0.id == diverId })!
        XCTAssertEqual(diver.state, .returning)

        // With <= 5 creatures, diver stays .diving across wrap
        let engineFrenzy = GameEngine(highScoreStore: store)
        engineFrenzy.clearForTesting()
        let frenzyId = engineFrenzy.spawnTestCreature(rank: .barbjaw, col: 6, row: 1, state: .diving, pos: Vec2(336, Playfield.height + 10))
        for _ in 0..<6 {
            engineFrenzy.update(dt: 1.0 / 30.0)
        }
        let frenzyDiver = engineFrenzy.creatures.first(where: { $0.id == frenzyId })!
        XCTAssertEqual(frenzyDiver.state, .diving)
    }

    func testBonusDiverAwardedAt8000Points() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        XCTAssertEqual(engine.lives, 3)

        engine.addPointsForTesting(7_950)
        XCTAssertEqual(engine.lives, 3)
        engine.addPointsForTesting(100)
        XCTAssertEqual(engine.lives, 4)
        XCTAssertTrue(engine.bonusShipAwarded)
        XCTAssertTrue(engine.drainSoundEvents().contains(.extraLife))
    }

    func testEnemyShotHitsPlayerAndFinalLifeEndsGame() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        engine.spawnTestCreature(rank: .glassfin, col: 0, row: 4, state: .inFormation)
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

    func testClearingAllCreaturesAdvancesToStage2() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        let pos = engine.formationPosition(col: 4, row: 3)
        engine.spawnTestCreature(rank: .glassfin, col: 4, row: 3, state: .inFormation, pos: pos)
        engine.spawnTestPlayerShot(pos: pos + Vec2(0, 6))
        engine.update(dt: 1.0 / 120.0)

        guard case .stageClear = engine.phase else {
            XCTFail("Expected .stageClear after clearing all creatures")
            return
        }

        for _ in 0..<200 {
            engine.update(dt: 1.0 / 60.0)
            if case .playing = engine.phase { break }
        }
        XCTAssertEqual(engine.phase, .playing)
        XCTAssertEqual(engine.stage, 2)
        XCTAssertEqual(engine.creatures.count, 38)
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

    func testRespawnWaitsForLowDiversAndGrantsInvulnerability() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        engine.setLivesForTesting(3)
        engine.setPlayerX(336)

        // Keep an enemy in formation plus a diving alien right near bottom danger zone
        engine.spawnTestCreature(rank: .glassfin, col: 0, row: 4, state: .inFormation)
        engine.spawnTestCreature(rank: .barbjaw, col: 5, row: 1, state: .diving, pos: Vec2(336, 480))
        engine.spawnTestEnemyShot(pos: Vec2(336, Playfield.playerY - 2))
        engine.update(dt: 1.0 / 120.0)

        guard case .playerHit = engine.phase else {
            return XCTFail("Expected .playerHit on enemy shot collision")
        }
        // Shots are cleared immediately upon hit
        XCTAssertTrue(engine.enemyShots.isEmpty)

        // Advance past standard 1.35s death timer while diver is still clearing the lower half -> stays in .playerHit briefly, then respawns safely
        for _ in 0..<240 {
            engine.update(dt: 1.0 / 60.0)
            if case .playing = engine.phase { break }
        }
        XCTAssertEqual(engine.phase, .playing)
        XCTAssertEqual(engine.lives, 2)
        XCTAssertGreaterThan(engine.respawnInvulnerabilityTimer, 1.5, "Respawn must grant spawn invulnerability")

        // Spawning an enemy shot AND a diving alien directly on the respawned ship during invulnerability must NOT kill the player
        engine.spawnTestEnemyShot(pos: Vec2(engine.playerX, Playfield.playerY - 2))
        engine.spawnTestCreature(rank: .glassfin, col: 4, row: 3, state: .diving, pos: Vec2(engine.playerX, Playfield.playerY - 2))
        engine.update(dt: 1.0 / 60.0)

        XCTAssertEqual(engine.phase, .playing, "Player must not die immediately on respawn while invulnerable")
        XCTAssertEqual(engine.lives, 2)
        XCTAssertTrue(engine.enemyShots.isEmpty, "Shield should absorb nearby enemy shots during spawn invulnerability")
    }

    func testPostRespawnInvulnerabilityExpiresCleanly() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let engine = GameEngine(highScoreStore: store)
        engine.clearForTesting()
        engine.setLivesForTesting(3)
        engine.setPlayerX(336)
        engine.spawnTestCreature(rank: .glassfin, col: 0, row: 4, state: .inFormation)
        engine.spawnTestEnemyShot(pos: Vec2(336, Playfield.playerY - 2))
        engine.update(dt: 1.0 / 120.0)

        // Advance to respawn
        for _ in 0..<120 {
            engine.update(dt: 1.0 / 60.0)
            if case .playing = engine.phase { break }
        }
        XCTAssertGreaterThan(engine.respawnInvulnerabilityTimer, 2.0)

        // Burn off the 2.5s invulnerability window
        for _ in 0..<180 {
            engine.update(dt: 1.0 / 60.0)
        }
        XCTAssertEqual(engine.respawnInvulnerabilityTimer, 0.0, accuracy: 0.001)

        engine.spawnTestEnemyShot(pos: Vec2(engine.playerX, Playfield.playerY - 2))
        engine.update(dt: 1.0 / 60.0)
        guard case .playerHit = engine.phase else {
            return XCTFail("Expected .playerHit once respawn invulnerability expires")
        }
    }
}
