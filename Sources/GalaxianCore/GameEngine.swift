import Foundation

public final class GameEngine {
    public private(set) var phase: GamePhase = .title
    public private(set) var stage: Int = 1
    public private(set) var score: Int = 0
    public private(set) var highScore: Int = 0
    public private(set) var lives: Int = 3 // Total lives including active ship
    public private(set) var bonusShipAwarded: Bool = false

    public private(set) var aliens: [Alien] = []
    public private(set) var squadrons: [Int: FlagshipSquadron] = [:]
    public private(set) var playerX: Double = Playfield.width * 0.5
    public private(set) var playerShot: PlayerShot?
    public private(set) var enemyShots: [EnemyShot] = []
    public private(set) var explosions: [ExplosionBurst] = []
    public private(set) var floatingScores: [FloatingScore] = []
    public private(set) var sparks: [SparkParticle] = []
    public private(set) var stars: [Star] = []

    public private(set) var formationOffsetX: Double = 0
    private var formationDir: Double = 1.0
    public private(set) var enemyFireFreezeTimer: Double = 0
    public private(set) var screenShake: Double = 0
    public private(set) var extraLifeFlashTimer: Double = 0
    public var isPaused: Bool = false

    public let highScoreStore: HighScoreStore

    private var diveLaunchTimer: Double = 1.5
    private var nextAlienId: Int = 1
    private var nextSquadronId: Int = 1
    private var nextShotId: Int = 1
    private var fireRequested: Bool = false

    private var pendingSoundEvents: [GameSoundEvent] = []
    private var pendingHapticEvents: [HapticEvent] = []

    public var hasDivingAlien: Bool {
        aliens.contains(where: { $0.state == .peelingOut || $0.state == .diving })
    }

    public var hasDivingFlagship: Bool {
        aliens.contains(where: { $0.rank == .flagship && ($0.state == .peelingOut || $0.state == .diving) })
    }

    public var divingAlienPan: Float {
        guard let diver = aliens.first(where: { $0.state == .peelingOut || $0.state == .diving }) else { return 0 }
        return Float((diver.pos.x / Playfield.width) * 2.0 - 1.0)
    }

    public init(highScoreStore: HighScoreStore = HighScoreStore()) {
        self.highScoreStore = highScoreStore
        self.highScore = highScoreStore.topScore
        seedStars()
        buildFormation()
    }

    public func drainSoundEvents() -> [GameSoundEvent] {
        let events = pendingSoundEvents
        pendingSoundEvents.removeAll(keepingCapacity: true)
        return events
    }

    public func drainHapticEvents() -> [HapticEvent] {
        let events = pendingHapticEvents
        pendingHapticEvents.removeAll(keepingCapacity: true)
        return events
    }

    public func startNewGame() {
        stage = 1
        score = 0
        lives = 3
        bonusShipAwarded = false
        isPaused = false
        screenShake = 0
        extraLifeFlashTimer = 0
        enemyFireFreezeTimer = 0
        playerX = Playfield.width * 0.5
        clearCombatEntities()
        buildFormation()
        diveLaunchTimer = 1.4
        phase = .stageIntro(timer: 1.5)
        pendingSoundEvents.append(.stageStart)
    }

    public func returnToTitle() {
        isPaused = false
        clearCombatEntities()
        stage = 1
        buildFormation()
        phase = .title
    }

    public func togglePause() {
        switch phase {
        case .playing, .stageIntro, .playerHit, .stageClear:
            isPaused.toggle()
        default:
            break
        }
    }

    public func setPlayerX(_ rawX: Double) {
        playerX = min(Playfield.playerMaxX, max(Playfield.playerMinX, rawX))
    }

    public func movePlayer(deltaX: Double) {
        setPlayerX(playerX + deltaX)
    }

    public func requestFire() {
        fireRequested = true
    }

    // MARK: - High Score Entry Navigation

    public func highScoreMoveChar(delta: Int) {
        guard case .highScoreEntry(var state) = phase else { return }
        let count = HighScoreEntryState.alphabet.count
        let cur = state.letters[state.activeSlot]
        state.letters[state.activeSlot] = ((cur + delta) % count + count) % count
        phase = .highScoreEntry(state)
    }

    public func highScoreNextSlot() {
        guard case .highScoreEntry(var state) = phase else { return }
        if state.activeSlot < 2 {
            state.activeSlot += 1
            phase = .highScoreEntry(state)
        } else {
            highScoreCommit()
        }
    }

    public func highScorePrevSlot() {
        guard case .highScoreEntry(var state) = phase else { return }
        if state.activeSlot > 0 {
            state.activeSlot -= 1
            phase = .highScoreEntry(state)
        }
    }

    public func highScoreTypeChar(_ char: Character) {
        guard case .highScoreEntry(var state) = phase else { return }
        let upper = Character(String(char).uppercased())
        if let idx = HighScoreEntryState.alphabet.firstIndex(of: upper) {
            state.letters[state.activeSlot] = idx
            if state.activeSlot < 2 {
                state.activeSlot += 1
            }
            phase = .highScoreEntry(state)
        }
    }

    public func highScoreBackspace() {
        guard case .highScoreEntry(var state) = phase else { return }
        if state.activeSlot > 0 {
            state.activeSlot -= 1
        }
        state.letters[state.activeSlot] = 0
        phase = .highScoreEntry(state)
    }

    public func highScoreCommit() {
        guard case .highScoreEntry(let state) = phase else { return }
        highScoreStore.record(initials: state.initialsString, score: state.score, stage: state.stage)
        highScore = max(highScore, highScoreStore.topScore)
        phase = .gameOver
    }

    // MARK: - Main Simulation Loop

    public func update(dt rawDt: Double, fireHeld: Bool = false) {
        let dt = min(0.05, max(0.0, rawDt))
        if isPaused { return }

        updateStars(dt: dt)
        screenShake = max(0, screenShake - dt * 26.0)
        extraLifeFlashTimer = max(0, extraLifeFlashTimer - dt)
        enemyFireFreezeTimer = max(0, enemyFireFreezeTimer - dt)
        updateExplosions(dt: dt)
        updateFloatingScores(dt: dt)
        updateSparks(dt: dt)

        switch phase {
        case .title:
            updateFormationSway(dt: dt)
            syncFormationAliens(dt: dt)

        case .stageIntro(var timer):
            updateFormationSway(dt: dt)
            syncFormationAliens(dt: dt)
            timer -= dt
            if timer <= 0 {
                phase = .playing
            } else {
                phase = .stageIntro(timer: timer)
            }

        case .playing:
            if (fireHeld || fireRequested) && playerShot == nil {
                spawnPlayerShot()
            }
            fireRequested = false

            updateFormationSway(dt: dt)
            updateAliens(dt: dt)
            updatePlayerShot(dt: dt)
            updateEnemyShots(dt: dt)
            checkCollisions()

            if case .playing = phase, aliens.isEmpty {
                phase = .stageClear(timer: 1.2)
            }

        case .playerHit(var timer):
            updateFormationSway(dt: dt)
            updateAliens(dt: dt)
            updateEnemyShots(dt: dt)
            timer -= dt
            if timer <= 0 {
                lives -= 1
                if lives > 0 {
                    playerX = Playfield.width * 0.5
                    playerShot = nil
                    enemyShots.removeAll()
                    // Wait until diving aliens finish or snap returning ones smoothly; keep active flow crisp
                    phase = .playing
                } else {
                    if highScoreStore.qualifies(score: score) {
                        phase = .highScoreEntry(HighScoreEntryState(score: score, stage: stage))
                    } else {
                        phase = .gameOver
                    }
                }
            } else {
                phase = .playerHit(timer: timer)
            }

        case .stageClear(var timer):
            timer -= dt
            if timer <= 0 {
                stage += 1
                clearCombatEntities()
                buildFormation()
                diveLaunchTimer = max(0.65, 1.3 - Double(stage) * 0.08)
                phase = .stageIntro(timer: 1.35)
                pendingSoundEvents.append(.stageStart)
            } else {
                phase = .stageClear(timer: timer)
            }

        case .highScoreEntry, .gameOver:
            break
        }
    }

    // MARK: - Testing Helpers

    public func clearForTesting() {
        aliens.removeAll()
        squadrons.removeAll()
        clearCombatEntities()
        stage = 1
        score = 0
        lives = 3
        bonusShipAwarded = false
        enemyFireFreezeTimer = 0
        formationOffsetX = 0
        diveLaunchTimer = 999
        playerX = Playfield.width * 0.5
        phase = .playing
    }

    @discardableResult
    public func spawnTestAlien(rank: AlienRank, col: Int = 5, row: Int = 2, state: AlienFlightState = .inFormation, pos: Vec2? = nil) -> Int {
        let p = pos ?? formationPosition(col: col, row: row)
        var alien = Alien(id: allocateAlienId(), rank: rank, gridCol: col, gridRow: row, pos: p)
        alien.state = state
        if state == .diving {
            alien.vel = Vec2(0, 220)
            alien.angle = .pi
        }
        aliens.append(alien)
        return alien.id
    }

    @discardableResult
    public func launchTestFlagshipSquadron(at pos: Vec2) -> (squadronId: Int, flagshipId: Int, escortIds: [Int]) {
        let sid = allocateSquadronId()
        var flagship = Alien(id: allocateAlienId(), rank: .flagship, gridCol: 3, gridRow: 0, pos: pos)
        flagship.state = .diving
        flagship.squadronId = sid
        flagship.vel = Vec2(0, 180)
        flagship.angle = .pi

        var escort1 = Alien(id: allocateAlienId(), rank: .redEscort, gridCol: 2, gridRow: 1, pos: pos + Vec2(-34, 24))
        escort1.state = .diving
        escort1.squadronId = sid
        escort1.vel = Vec2(0, 180)
        escort1.angle = .pi

        var escort2 = Alien(id: allocateAlienId(), rank: .redEscort, gridCol: 4, gridRow: 1, pos: pos + Vec2(34, 24))
        escort2.state = .diving
        escort2.squadronId = sid
        escort2.vel = Vec2(0, 180)
        escort2.angle = .pi

        aliens.append(contentsOf: [flagship, escort1, escort2])
        squadrons[sid] = FlagshipSquadron(id: sid, flagshipId: flagship.id, initialEscortCount: 2)
        return (sid, flagship.id, [escort1.id, escort2.id])
    }

    public func spawnTestPlayerShot(pos: Vec2) {
        playerShot = PlayerShot(pos: pos)
    }

    public func spawnTestEnemyShot(pos: Vec2, vel: Vec2 = Vec2(0, 260)) {
        enemyShots.append(EnemyShot(id: allocateShotId(), pos: pos, vel: vel))
    }

    public func addPointsForTesting(_ pts: Int) {
        addPoints(pts)
    }

    public func setLivesForTesting(_ count: Int) {
        lives = max(0, count)
    }

    // MARK: - Private Formation & Starfield

    private func allocateAlienId() -> Int {
        defer { nextAlienId += 1 }
        return nextAlienId
    }

    private func allocateSquadronId() -> Int {
        defer { nextSquadronId += 1 }
        return nextSquadronId
    }

    private func allocateShotId() -> Int {
        defer { nextShotId += 1 }
        return nextShotId
    }

    private func clearCombatEntities() {
        playerShot = nil
        enemyShots.removeAll()
        explosions.removeAll()
        floatingScores.removeAll()
        sparks.removeAll()
        squadrons.removeAll()
        fireRequested = false
    }

    private func seedStars() {
        let colors: [ColorRGBA] = [
            ColorRGBA(hex: 0xFF3B4D),
            ColorRGBA(hex: 0x2BFF7A),
            ColorRGBA(hex: 0x33C9FF),
            ColorRGBA(hex: 0xFFE63B),
            ColorRGBA(hex: 0xFF47EB),
            ColorRGBA(hex: 0xFFFFFF)
        ]
        stars.removeAll()
        for i in 0..<72 {
            stars.append(
                Star(
                    x: Double.random(in: 8...(Playfield.width - 8)),
                    y: Double.random(in: 0...Playfield.height),
                    speed: Double.random(in: 36...88),
                    color: colors[i % colors.count],
                    blinkPhase: Double.random(in: 0...(2.0 * .pi)),
                    blinkRate: Double.random(in: 2.5...7.5),
                    size: Double.random(in: 1.6...2.8)
                )
            )
        }
    }

    private func updateStars(dt: Double) {
        for idx in stars.indices {
            stars[idx].y += stars[idx].speed * dt
            stars[idx].blinkPhase += stars[idx].blinkRate * dt
            if stars[idx].y > Playfield.height {
                stars[idx].y -= Playfield.height
                stars[idx].x = Double.random(in: 8...(Playfield.width - 8))
            }
        }
    }

    public func formationPosition(col: Int, row: Int) -> Vec2 {
        let baseCenter = Playfield.width * 0.5 + formationOffsetX
        let x = baseCenter + (Double(col) - 4.5) * Playfield.colSpacing
        let y = Playfield.formationOriginY + Double(row) * Playfield.rowSpacing
        return Vec2(x, y)
    }

    private func buildFormation() {
        aliens.removeAll()
        squadrons.removeAll()
        formationOffsetX = 0
        formationDir = 1.0

        // Row 0: 2 Flagships at cols 3, 6
        for col in [3, 6] {
            aliens.append(Alien(id: allocateAlienId(), rank: .flagship, gridCol: col, gridRow: 0, pos: formationPosition(col: col, row: 0)))
        }
        // Row 1: 6 Red Escorts at cols 2...7
        for col in 2...7 {
            aliens.append(Alien(id: allocateAlienId(), rank: .redEscort, gridCol: col, gridRow: 1, pos: formationPosition(col: col, row: 1)))
        }
        // Row 2: 8 Purple Emissaries at cols 1...8
        for col in 1...8 {
            aliens.append(Alien(id: allocateAlienId(), rank: .purpleEmissary, gridCol: col, gridRow: 2, pos: formationPosition(col: col, row: 2)))
        }
        // Rows 3...5: 30 Blue Drones at cols 0...9
        for row in 3...5 {
            for col in 0...9 {
                aliens.append(Alien(id: allocateAlienId(), rank: .blueDrone, gridCol: col, gridRow: row, pos: formationPosition(col: col, row: row)))
            }
        }
    }

    private func updateFormationSway(dt: Double) {
        let swaySpeed = 48.0 + min(30.0, Double(stage - 1) * 4.5)
        formationOffsetX += formationDir * swaySpeed * dt
        let maxSway = 86.0
        if formationOffsetX > maxSway {
            formationOffsetX = maxSway
            formationDir = -1.0
        } else if formationOffsetX < -maxSway {
            formationOffsetX = -maxSway
            formationDir = 1.0
        }
    }

    private func syncFormationAliens(dt: Double) {
        for idx in aliens.indices where aliens[idx].state == .inFormation {
            aliens[idx].animPhase += dt * 4.5
            aliens[idx].pos = formationPosition(col: aliens[idx].gridCol, row: aliens[idx].gridRow)
            aliens[idx].angle = 0
        }
    }

    // MARK: - Alien Dive-Bombing & Escort Squadrons

    private func updateAliens(dt: Double) {
        // 1. Launch new divers periodically during .playing
        if case .playing = phase {
            diveLaunchTimer -= dt
            let maxDivers = min(8, 3 + stage / 2 + (aliens.count <= 8 ? 3 : 0))
            let activeDivers = aliens.filter { $0.state != .inFormation }.count
            if diveLaunchTimer <= 0 && activeDivers < maxDivers {
                launchNextDive()
                let baseInterval = max(0.42, 1.55 - Double(stage - 1) * 0.11)
                diveLaunchTimer = aliens.count <= 6 ? baseInterval * 0.55 : baseInterval
            }
        }

        // 2. Step every alien
        for idx in aliens.indices {
            aliens[idx].animPhase += dt * (aliens[idx].state == .inFormation ? 4.5 : 10.5)

            switch aliens[idx].state {
            case .inFormation:
                aliens[idx].pos = formationPosition(col: aliens[idx].gridCol, row: aliens[idx].gridRow)
                aliens[idx].angle = 0

            case .peelingOut:
                aliens[idx].stateTimer += dt
                let t = aliens[idx].stateTimer
                // Arch upward & outward then sweep downward
                let speed = aliens[idx].diveSpeed
                let turnAngle = t / 0.45 * (.pi * 0.95)
                let vx = aliens[idx].peelSign * sin(turnAngle) * speed * 0.95
                let vy = -cos(turnAngle) * speed * 0.85
                aliens[idx].vel = Vec2(vx, vy)
                aliens[idx].pos = aliens[idx].pos + aliens[idx].vel * dt
                aliens[idx].angle = atan2(vx, -vy)

                if t >= 0.45 {
                    aliens[idx].state = .diving
                    aliens[idx].stateTimer = 0
                }

            case .diving:
                aliens[idx].stateTimer += dt
                let targetX = playerX + aliens[idx].escortOffsetX
                let dx = targetX - aliens[idx].pos.x
                let desiredVx = min(195.0, max(-195.0, dx * 1.45)) + sin(aliens[idx].stateTimer * 4.5) * 48.0
                let speed = aliens[idx].diveSpeed
                let vy = max(145.0, sqrt(max(10_000.0, speed * speed - desiredVx * desiredVx * 0.45)))

                aliens[idx].vel = Vec2(desiredVx, vy)
                aliens[idx].pos = aliens[idx].pos + aliens[idx].vel * dt
                aliens[idx].angle = atan2(desiredVx, -vy)

                // Aimed plasma firing during upper-mid dive
                if case .playing = phase,
                   enemyFireFreezeTimer <= 0,
                   aliens[idx].shotsRemaining > 0,
                   aliens[idx].pos.y > 220 && aliens[idx].pos.y < 520 {
                    aliens[idx].shotTimer -= dt
                    if aliens[idx].shotTimer <= 0 {
                        aliens[idx].shotsRemaining -= 1
                        aliens[idx].shotTimer = 0.28
                        spawnEnemyShot(from: aliens[idx].pos)
                    }
                }

                // Past bottom edge -> loop to top
                if aliens[idx].pos.y > Playfield.height + 24.0 {
                    aliens[idx].pos.y = -24.0
                    if aliens.count <= 5 {
                        // Final frenzy: continue diving immediately!
                        aliens[idx].pos.x = min(Playfield.width - 40, max(40, aliens[idx].pos.x))
                        aliens[idx].shotsRemaining = min(2, 1 + stage / 3)
                    } else {
                        aliens[idx].state = .returning
                        aliens[idx].squadronId = nil
                        aliens[idx].escortOffsetX = 0
                    }
                }

            case .returning:
                let home = formationPosition(col: aliens[idx].gridCol, row: aliens[idx].gridRow)
                let delta = home - aliens[idx].pos
                let dist = delta.length
                let returnSpeed = 240.0
                if dist <= returnSpeed * dt + 2.0 {
                    aliens[idx].pos = home
                    aliens[idx].vel = .zero
                    aliens[idx].angle = 0
                    aliens[idx].state = .inFormation
                } else {
                    let dir = delta / dist
                    aliens[idx].vel = dir * returnSpeed
                    aliens[idx].pos = aliens[idx].pos + aliens[idx].vel * dt
                    aliens[idx].angle = atan2(dir.x, -dir.y)
                }
            }
        }
    }

    private func launchNextDive() {
        let inForm = aliens.filter { $0.state == .inFormation }
        guard !inForm.isEmpty else { return }

        // 28% chance to launch a Flagship Squadron if a Flagship is available in formation
        if let flagshipIdx = aliens.firstIndex(where: { $0.state == .inFormation && $0.rank == .flagship }),
           Double.random(in: 0...1) < 0.30 {
            let flagship = aliens[flagshipIdx]
            let peelSign = flagship.gridCol < 5 ? -1.0 : 1.0
            let diveSpeed = 215.0 + min(95.0, Double(stage - 1) * 14.0)

            // Find up to 2 adjacent Red Escorts in row 1
            let escortOffsets = [flagship.gridCol - 1, flagship.gridCol + 1]
            var escortIndices: [Int] = []
            for eCol in escortOffsets {
                if let eIdx = aliens.firstIndex(where: { $0.state == .inFormation && $0.rank == .redEscort && $0.gridCol == eCol }) {
                    escortIndices.append(eIdx)
                }
            }

            let sid = allocateSquadronId()
            squadrons[sid] = FlagshipSquadron(id: sid, flagshipId: flagship.id, initialEscortCount: escortIndices.count)

            aliens[flagshipIdx].state = .peelingOut
            aliens[flagshipIdx].stateTimer = 0
            aliens[flagshipIdx].peelSign = peelSign
            aliens[flagshipIdx].squadronId = sid
            aliens[flagshipIdx].escortOffsetX = 0
            aliens[flagshipIdx].diveSpeed = diveSpeed
            aliens[flagshipIdx].shotsRemaining = min(3, 1 + stage / 2)
            aliens[flagshipIdx].shotTimer = 0.35

            for eIdx in escortIndices {
                let relX = (Double(aliens[eIdx].gridCol) - Double(flagship.gridCol)) * 34.0
                aliens[eIdx].state = .peelingOut
                aliens[eIdx].stateTimer = 0
                aliens[eIdx].peelSign = peelSign
                aliens[eIdx].squadronId = sid
                aliens[eIdx].escortOffsetX = relX
                aliens[eIdx].diveSpeed = diveSpeed
                aliens[eIdx].shotsRemaining = 1
                aliens[eIdx].shotTimer = 0.45
            }
            return
        }

        // Otherwise launch an outer-edge non-flagship alien
        let nonFlagship = inForm.filter { $0.rank != .flagship }
        let pool = nonFlagship.isEmpty ? inForm : nonFlagship
        // Prefer lower rows / outer columns
        let chosen = pool.sorted {
            let edgeA = abs(Double($0.gridCol) - 4.5) + Double($0.gridRow) * 0.8
            let edgeB = abs(Double($1.gridCol) - 4.5) + Double($1.gridRow) * 0.8
            return edgeA > edgeB
        }.prefix(6).randomElement()!

        if let idx = aliens.firstIndex(where: { $0.id == chosen.id }) {
            let peelSign = chosen.gridCol < 5 ? -1.0 : 1.0
            aliens[idx].state = .peelingOut
            aliens[idx].stateTimer = 0
            aliens[idx].peelSign = peelSign
            aliens[idx].squadronId = nil
            aliens[idx].escortOffsetX = 0
            aliens[idx].diveSpeed = 220.0 + min(105.0, Double(stage - 1) * 15.0)
            aliens[idx].shotsRemaining = min(3, 1 + stage / 2)
            aliens[idx].shotTimer = 0.32
        }
    }

    // MARK: - Shots & Collisions

    private func spawnPlayerShot() {
        playerShot = PlayerShot(pos: Vec2(playerX, Playfield.playerY - 14.0))
        let pan = Float((playerX / Playfield.width) * 2.0 - 1.0)
        pendingSoundEvents.append(.laserFire(x: pan))
        pendingHapticEvents.append(.shot)
    }

    private func spawnEnemyShot(from origin: Vec2) {
        let target = Vec2(playerX, Playfield.playerY)
        let dir = (target - origin).normalized()
        let speed = 265.0 + min(115.0, Double(stage - 1) * 16.0)
        // Slight clamp so bolts travel mostly downward
        let clampedDir = Vec2(min(0.55, max(-0.55, dir.x)), max(0.72, dir.y)).normalized()
        enemyShots.append(EnemyShot(id: allocateShotId(), pos: origin + Vec2(0, 10), vel: clampedDir * speed))
        let pan = Float((origin.x / Playfield.width) * 2.0 - 1.0)
        pendingSoundEvents.append(.enemyShot(x: pan))
    }

    private func updatePlayerShot(dt: Double) {
        guard var shot = playerShot else { return }
        shot.pos.y -= shot.speed * dt
        if shot.pos.y < Playfield.hudBottom {
            playerShot = nil
        } else {
            playerShot = shot
        }
    }

    private func updateEnemyShots(dt: Double) {
        for idx in enemyShots.indices.reversed() {
            enemyShots[idx].pos = enemyShots[idx].pos + enemyShots[idx].vel * dt
            if enemyShots[idx].pos.y > Playfield.height + 16 ||
                enemyShots[idx].pos.x < -16 ||
                enemyShots[idx].pos.x > Playfield.width + 16 {
                enemyShots.remove(at: idx)
            }
        }
    }

    private func checkCollisions() {
        // 1. Player Shot vs Aliens
        if let shot = playerShot {
            if let aIdx = aliens.firstIndex(where: { $0.pos.distance(to: shot.pos) < 17.5 }) {
                let hit = aliens[aIdx]
                playerShot = nil
                handleAlienHit(atIndex: aIdx, alien: hit)
            }
        }

        // 2. Enemy Shots vs Galaxip
        let playerCenter = Vec2(playerX, Playfield.playerY)
        if enemyShots.contains(where: { $0.pos.distance(to: playerCenter) < 15.0 }) {
            triggerPlayerDeath()
            return
        }

        // 3. Diving Aliens vs Galaxip
        if let hitIdx = aliens.firstIndex(where: { $0.state != .inFormation && $0.pos.distance(to: playerCenter) < 20.0 }) {
            let alien = aliens[hitIdx]
            aliens.remove(at: hitIdx)
            spawnExplosion(at: alien.pos, primary: ColorRGBA(hex: 0xFFE63B), secondary: ColorRGBA(hex: 0xFF3344), isPlayer: false)
            triggerPlayerDeath()
        }
    }

    private func handleAlienHit(atIndex idx: Int, alien: Alien) {
        let isDiving = alien.state != .inFormation
        let pan = Float((alien.pos.x / Playfield.width) * 2.0 - 1.0)

        var awardedPoints = isDiving ? alien.rank.divingPoints : alien.rank.formationPoints
        var isSpecialBonus = false

        if isDiving, let sid = alien.squadronId, var sq = squadrons[sid] {
            if alien.rank == .redEscort {
                sq.escortsDestroyed += 1
                squadrons[sid] = sq
            } else if alien.rank == .flagship {
                if sq.initialEscortCount == 2 {
                    switch sq.escortsDestroyed {
                    case 2: awardedPoints = 800
                    case 1: awardedPoints = 300
                    default: awardedPoints = 200
                    }
                } else if sq.initialEscortCount == 1 {
                    awardedPoints = sq.escortsDestroyed >= 1 ? 300 : 200
                } else {
                    awardedPoints = 150
                }
                isSpecialBonus = true
                squadrons.removeValue(forKey: sid)
            }
        }

        if isDiving && alien.rank == .flagship {
            // Classic Namco ceasefire: destroying a diving Flagship pauses enemy firing briefly
            enemyFireFreezeTimer = 2.5
            floatingScores.append(FloatingScore(pos: alien.pos, text: "\(awardedPoints)", color: ColorRGBA(hex: 0xFFE63B)))
            isSpecialBonus = true
        }

        addPoints(awardedPoints)

        let colors = explosionColors(for: alien.rank)
        spawnExplosion(at: alien.pos, primary: colors.0, secondary: colors.1, isPlayer: false)

        if isSpecialBonus {
            pendingSoundEvents.append(.flagshipBonus(points: awardedPoints, x: pan))
            pendingHapticEvents.append(.flagshipBonus)
        } else {
            pendingSoundEvents.append(.alienDestroyed(isFlagship: alien.rank == .flagship, x: pan))
            pendingHapticEvents.append(.kill(heavy: alien.rank == .flagship || isDiving))
        }

        aliens.remove(at: idx)
    }

    private func explosionColors(for rank: AlienRank) -> (ColorRGBA, ColorRGBA) {
        switch rank {
        case .flagship:       return (ColorRGBA(hex: 0xFFE63B), ColorRGBA(hex: 0xFF3131))
        case .redEscort:      return (ColorRGBA(hex: 0xFF3B4D), ColorRGBA(hex: 0xFFE63B))
        case .purpleEmissary: return (ColorRGBA(hex: 0xFF47EB), ColorRGBA(hex: 0x38F0FF))
        case .blueDrone:      return (ColorRGBA(hex: 0x33D6FF), ColorRGBA(hex: 0xFFFFFF))
        }
    }

    private func triggerPlayerDeath() {
        let playerPos = Vec2(playerX, Playfield.playerY)
        let pan = Float((playerX / Playfield.width) * 2.0 - 1.0)
        pendingSoundEvents.append(.playerDeath(x: pan))
        pendingHapticEvents.append(.playerDeath)
        spawnExplosion(at: playerPos, primary: ColorRGBA.white, secondary: ColorRGBA(hex: 0xFF3344), isPlayer: true)
        screenShake = 12.0
        playerShot = nil
        phase = .playerHit(timer: 1.35)
    }

    private func spawnExplosion(at pos: Vec2, primary: ColorRGBA, secondary: ColorRGBA, isPlayer: Bool) {
        explosions.append(
            ExplosionBurst(
                pos: pos,
                duration: isPlayer ? 0.85 : 0.40,
                maxRadius: isPlayer ? 44.0 : 24.0,
                colorPrimary: primary,
                colorSecondary: secondary,
                isPlayer: isPlayer
            )
        )
        let count = isPlayer ? 36 : 16
        for _ in 0..<count {
            let angle = Double.random(in: 0...(2.0 * .pi))
            let speed = Double.random(in: isPlayer ? 55...250 : 45...180)
            sparks.append(
                SparkParticle(
                    pos: pos,
                    vel: Vec2(cos(angle) * speed, sin(angle) * speed),
                    lifetime: Double.random(in: isPlayer ? 0.35...0.75 : 0.18...0.40),
                    color: Bool.random() ? primary : secondary,
                    size: Double.random(in: 2.0...3.6)
                )
            )
        }
    }

    private func addPoints(_ pts: Int) {
        guard pts > 0 else { return }
        score += pts
        if score > highScore {
            highScore = score
        }
        if !bonusShipAwarded && score >= Playfield.bonusLifeScore {
            bonusShipAwarded = true
            if lives <= Playfield.maxReserveShips {
                lives += 1
            }
            extraLifeFlashTimer = 2.4
            pendingSoundEvents.append(.extraLife)
            pendingHapticEvents.append(.extraLife)
        }
    }

    private func updateExplosions(dt: Double) {
        for idx in explosions.indices.reversed() {
            explosions[idx].age += dt
            if explosions[idx].isFinished {
                explosions.remove(at: idx)
            }
        }
    }

    private func updateFloatingScores(dt: Double) {
        for idx in floatingScores.indices.reversed() {
            floatingScores[idx].age += dt
            floatingScores[idx].pos.y -= 20.0 * dt
            if floatingScores[idx].isFinished {
                floatingScores.remove(at: idx)
            }
        }
    }

    private func updateSparks(dt: Double) {
        for idx in sparks.indices.reversed() {
            sparks[idx].age += dt
            if sparks[idx].isFinished {
                sparks.remove(at: idx)
                continue
            }
            sparks[idx].pos = sparks[idx].pos + sparks[idx].vel * dt
        }
    }
}
