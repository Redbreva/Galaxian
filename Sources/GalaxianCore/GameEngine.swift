import Foundation

public final class GameEngine {
    public private(set) var phase: GamePhase = .title
    public private(set) var stage: Int = 1
    public private(set) var score: Int = 0
    public private(set) var highScore: Int = 0
    public private(set) var lives: Int = 3 // Total lives including active ship
    public private(set) var bonusShipAwarded: Bool = false

    public private(set) var creatures: [Creature] = []
    public private(set) var squadrons: [Int: MatriarchSquadron] = [:]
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
    public private(set) var respawnInvulnerabilityTimer: Double = 0
    public private(set) var screenShake: Double = 0
    public private(set) var extraLifeFlashTimer: Double = 0
    public var isPaused: Bool = false

    public let highScoreStore: HighScoreStore

    private var diveLaunchTimer: Double = 1.5
    private var playerHitWaitElapsed: Double = 0
    private var nextCreatureId: Int = 1
    private var nextSquadronId: Int = 1
    private var nextShotId: Int = 1
    private var fireRequested: Bool = false

    private var pendingSoundEvents: [GameSoundEvent] = []
    private var pendingHapticEvents: [HapticEvent] = []

    public var hasDivingCreature: Bool {
        creatures.contains(where: { $0.state == .peelingOut || $0.state == .diving })
    }

    public var hasDivingMatriarch: Bool {
        creatures.contains(where: { $0.rank == .matriarch && ($0.state == .peelingOut || $0.state == .diving) })
    }

    public var divingCreaturePan: Float {
        guard let diver = creatures.first(where: { $0.state == .peelingOut || $0.state == .diving }) else { return 0 }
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
        respawnInvulnerabilityTimer = 0
        playerHitWaitElapsed = 0
        playerX = Playfield.width * 0.5
        clearCombatEntities()
        buildFormation()
        diveLaunchTimer = 1.4
        phase = .stageIntro(timer: 1.5)
        pendingSoundEvents.append(.stageStart)
    }

    public func returnToTitle() {
        isPaused = false
        respawnInvulnerabilityTimer = 0
        playerHitWaitElapsed = 0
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
        respawnInvulnerabilityTimer = max(0, respawnInvulnerabilityTimer - dt)
        updateExplosions(dt: dt)
        updateFloatingScores(dt: dt)
        updateSparks(dt: dt)

        switch phase {
        case .title:
            updateFormationSway(dt: dt)
            syncFormationCreatures(dt: dt)

        case .stageIntro(var timer):
            updateFormationSway(dt: dt)
            syncFormationCreatures(dt: dt)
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
            updateCreatures(dt: dt)
            updatePlayerShot(dt: dt)
            updateEnemyShots(dt: dt)
            checkCollisions()

            if case .playing = phase, creatures.isEmpty {
                phase = .stageClear(timer: 1.2)
            }

        case .playerHit(var timer):
            updateFormationSway(dt: dt)
            updateCreatures(dt: dt)
            enemyShots.removeAll()
            playerHitWaitElapsed += dt
            timer -= dt
            let lowDiver = creatures.contains(where: { $0.state == .diving && $0.pos.y > 420.0 })
            let readyToRespawn = timer <= 0 && (lives <= 1 || !lowDiver || playerHitWaitElapsed >= 2.8)
            if readyToRespawn {
                for idx in creatures.indices where creatures[idx].state == .diving && creatures[idx].pos.y > 420.0 {
                    creatures[idx].state = .returning
                    creatures[idx].squadronId = nil
                    creatures[idx].escortOffsetX = 0
                }
                lives -= 1
                if lives > 0 {
                    playerX = Playfield.width * 0.5
                    playerShot = nil
                    enemyShots.removeAll()
                    respawnInvulnerabilityTimer = 2.5
                    enemyFireFreezeTimer = max(enemyFireFreezeTimer, 1.0)
                    diveLaunchTimer = max(diveLaunchTimer, 1.2)
                    phase = .playing
                } else {
                    if highScoreStore.qualifies(score: score) {
                        phase = .highScoreEntry(HighScoreEntryState(score: score, stage: stage))
                    } else {
                        phase = .gameOver
                    }
                }
            } else {
                phase = .playerHit(timer: max(0, timer))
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
        creatures.removeAll()
        squadrons.removeAll()
        clearCombatEntities()
        stage = 1
        score = 0
        lives = 3
        bonusShipAwarded = false
        enemyFireFreezeTimer = 0
        respawnInvulnerabilityTimer = 0
        playerHitWaitElapsed = 0
        formationOffsetX = 0
        diveLaunchTimer = 999
        playerX = Playfield.width * 0.5
        phase = .playing
    }

    @discardableResult
    public func spawnTestCreature(rank: CreatureRank, col: Int = 5, row: Int = 2, state: CreatureFlightState = .inFormation, pos: Vec2? = nil) -> Int {
        let p = pos ?? formationPosition(col: col, row: row)
        var creature = Creature(id: allocateCreatureId(), rank: rank, gridCol: col, gridRow: row, pos: p)
        creature.state = state
        if state == .diving {
            creature.vel = Vec2(0, 220)
            creature.angle = .pi
        }
        creatures.append(creature)
        return creature.id
    }

    @discardableResult
    public func launchTestMatriarchSquadron(at pos: Vec2) -> (squadronId: Int, matriarchId: Int, escortIds: [Int]) {
        let sid = allocateSquadronId()
        var matriarch = Creature(id: allocateCreatureId(), rank: .matriarch, gridCol: 3, gridRow: 0, pos: pos)
        matriarch.state = .diving
        matriarch.squadronId = sid
        matriarch.vel = Vec2(0, 180)
        matriarch.angle = .pi

        var escort1 = Creature(id: allocateCreatureId(), rank: .barbjaw, gridCol: 2, gridRow: 1, pos: pos + Vec2(-34, 24))
        escort1.state = .diving
        escort1.squadronId = sid
        escort1.vel = Vec2(0, 180)
        escort1.angle = .pi

        var escort2 = Creature(id: allocateCreatureId(), rank: .barbjaw, gridCol: 4, gridRow: 1, pos: pos + Vec2(34, 24))
        escort2.state = .diving
        escort2.squadronId = sid
        escort2.vel = Vec2(0, 180)
        escort2.angle = .pi

        creatures.append(contentsOf: [matriarch, escort1, escort2])
        squadrons[sid] = MatriarchSquadron(id: sid, matriarchId: matriarch.id, initialEscortCount: 2)
        return (sid, matriarch.id, [escort1.id, escort2.id])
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

    private func allocateCreatureId() -> Int {
        defer { nextCreatureId += 1 }
        return nextCreatureId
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
        creatures.removeAll()
        squadrons.removeAll()
        formationOffsetX = 0
        formationDir = 1.0

        // Row 0: 4 matriarchs, each with a pair of barbjaws below it
        for col in [1, 3, 6, 8] {
            creatures.append(Creature(id: allocateCreatureId(), rank: .matriarch, gridCol: col, gridRow: 0, pos: formationPosition(col: col, row: 0)))
        }
        // Row 1: 6 barbjaws
        for col in 2...7 {
            creatures.append(Creature(id: allocateCreatureId(), rank: .barbjaw, gridCol: col, gridRow: 1, pos: formationPosition(col: col, row: 1)))
        }
        // Row 2: 8 siphon jellies
        for col in 1...8 {
            creatures.append(Creature(id: allocateCreatureId(), rank: .siphon, gridCol: col, gridRow: 2, pos: formationPosition(col: col, row: 2)))
        }
        // Rows 3-4: 20 glassfins
        for row in 3...4 {
            for col in 0...9 {
                creatures.append(Creature(id: allocateCreatureId(), rank: .glassfin, gridCol: col, gridRow: row, pos: formationPosition(col: col, row: row)))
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

    private func syncFormationCreatures(dt: Double) {
        for idx in creatures.indices where creatures[idx].state == .inFormation {
            creatures[idx].animPhase += dt * 4.5
            creatures[idx].pos = formationPosition(col: creatures[idx].gridCol, row: creatures[idx].gridRow)
            creatures[idx].angle = 0
        }
    }

    // MARK: - Creature Dive-Bombing & Escort Squadrons

    private func updateCreatures(dt: Double) {
        // 1. Launch new divers periodically during .playing
        if case .playing = phase {
            diveLaunchTimer -= dt
            let maxDivers = min(8, 3 + stage / 2 + (creatures.count <= 8 ? 3 : 0))
            let activeDivers = creatures.filter { $0.state != .inFormation }.count
            if diveLaunchTimer <= 0 && activeDivers < maxDivers {
                launchNextDive()
                let baseInterval = max(0.42, 1.55 - Double(stage - 1) * 0.11)
                diveLaunchTimer = creatures.count <= 6 ? baseInterval * 0.55 : baseInterval
            }
        }

        // 2. Step every creature
        for idx in creatures.indices {
            creatures[idx].animPhase += dt * (creatures[idx].state == .inFormation ? 4.5 : 10.5)

            switch creatures[idx].state {
            case .inFormation:
                creatures[idx].pos = formationPosition(col: creatures[idx].gridCol, row: creatures[idx].gridRow)
                creatures[idx].angle = 0

            case .peelingOut:
                creatures[idx].stateTimer += dt
                let t = creatures[idx].stateTimer
                // Arch upward & outward then sweep downward
                let speed = creatures[idx].diveSpeed
                let turnAngle = t / 0.45 * (.pi * 0.95)
                let vx = creatures[idx].peelSign * sin(turnAngle) * speed * 0.95
                let vy = -cos(turnAngle) * speed * 0.85
                creatures[idx].vel = Vec2(vx, vy)
                creatures[idx].pos = creatures[idx].pos + creatures[idx].vel * dt
                creatures[idx].angle = atan2(vx, -vy)

                if t >= 0.45 {
                    creatures[idx].state = .diving
                    creatures[idx].stateTimer = 0
                }

            case .diving:
                creatures[idx].stateTimer += dt
                let targetX = playerX + creatures[idx].escortOffsetX
                let dx = targetX - creatures[idx].pos.x
                let desiredVx = min(195.0, max(-195.0, dx * 1.45)) + sin(creatures[idx].stateTimer * 4.5) * 48.0
                let speed = creatures[idx].diveSpeed
                let vy = max(145.0, sqrt(max(10_000.0, speed * speed - desiredVx * desiredVx * 0.45)))

                creatures[idx].vel = Vec2(desiredVx, vy)
                creatures[idx].pos = creatures[idx].pos + creatures[idx].vel * dt
                creatures[idx].angle = atan2(desiredVx, -vy)

                // Aimed plasma firing during upper-mid dive
                if case .playing = phase,
                   enemyFireFreezeTimer <= 0,
                   creatures[idx].shotsRemaining > 0,
                   creatures[idx].pos.y > 220 && creatures[idx].pos.y < 520 {
                    creatures[idx].shotTimer -= dt
                    if creatures[idx].shotTimer <= 0 {
                        creatures[idx].shotsRemaining -= 1
                        creatures[idx].shotTimer = 0.28
                        spawnEnemyShot(from: creatures[idx].pos)
                    }
                }

                // Past bottom edge -> loop to top
                if creatures[idx].pos.y > Playfield.height + 24.0 {
                    creatures[idx].pos.y = -24.0
                    let isPlayerHitPhase: Bool = { if case .playerHit = phase { return true }; return false }()
                    if creatures.count <= 5 && !isPlayerHitPhase {
                        // Final frenzy: continue diving immediately!
                        creatures[idx].pos.x = min(Playfield.width - 40, max(40, creatures[idx].pos.x))
                        creatures[idx].shotsRemaining = min(2, 1 + stage / 3)
                    } else {
                        creatures[idx].state = .returning
                        creatures[idx].squadronId = nil
                        creatures[idx].escortOffsetX = 0
                    }
                }

            case .returning:
                let home = formationPosition(col: creatures[idx].gridCol, row: creatures[idx].gridRow)
                let delta = home - creatures[idx].pos
                let dist = delta.length
                let returnSpeed = 240.0
                if dist <= returnSpeed * dt + 2.0 {
                    creatures[idx].pos = home
                    creatures[idx].vel = .zero
                    creatures[idx].angle = 0
                    creatures[idx].state = .inFormation
                } else {
                    let dir = delta / dist
                    creatures[idx].vel = dir * returnSpeed
                    creatures[idx].pos = creatures[idx].pos + creatures[idx].vel * dt
                    creatures[idx].angle = atan2(dir.x, -dir.y)
                }
            }
        }
    }

    private func launchNextDive() {
        let inForm = creatures.filter { $0.state == .inFormation }
        guard !inForm.isEmpty else { return }

        // 28% chance to launch a Matriarch Squadron if a Matriarch is available in formation
        if let matriarchIdx = creatures.firstIndex(where: { $0.state == .inFormation && $0.rank == .matriarch }),
           Double.random(in: 0...1) < 0.30 {
            let matriarch = creatures[matriarchIdx]
            let peelSign = matriarch.gridCol < 5 ? -1.0 : 1.0
            let diveSpeed = 215.0 + min(95.0, Double(stage - 1) * 14.0)

            // Find up to 2 adjacent Barbjaws in row 1
            let escortOffsets = [matriarch.gridCol - 1, matriarch.gridCol + 1]
            var escortIndices: [Int] = []
            for eCol in escortOffsets {
                if let eIdx = creatures.firstIndex(where: { $0.state == .inFormation && $0.rank == .barbjaw && $0.gridCol == eCol }) {
                    escortIndices.append(eIdx)
                }
            }

            let sid = allocateSquadronId()
            squadrons[sid] = MatriarchSquadron(id: sid, matriarchId: matriarch.id, initialEscortCount: escortIndices.count)

            creatures[matriarchIdx].state = .peelingOut
            creatures[matriarchIdx].stateTimer = 0
            creatures[matriarchIdx].peelSign = peelSign
            creatures[matriarchIdx].squadronId = sid
            creatures[matriarchIdx].escortOffsetX = 0
            creatures[matriarchIdx].diveSpeed = diveSpeed
            creatures[matriarchIdx].shotsRemaining = min(3, 1 + stage / 2)
            creatures[matriarchIdx].shotTimer = 0.35

            for eIdx in escortIndices {
                let relX = (Double(creatures[eIdx].gridCol) - Double(matriarch.gridCol)) * 34.0
                creatures[eIdx].state = .peelingOut
                creatures[eIdx].stateTimer = 0
                creatures[eIdx].peelSign = peelSign
                creatures[eIdx].squadronId = sid
                creatures[eIdx].escortOffsetX = relX
                creatures[eIdx].diveSpeed = diveSpeed
                creatures[eIdx].shotsRemaining = 1
                creatures[eIdx].shotTimer = 0.45
            }
            return
        }

        // Otherwise launch an outer-edge non-matriarch creature
        let nonMatriarch = inForm.filter { $0.rank != .matriarch }
        let pool = nonMatriarch.isEmpty ? inForm : nonMatriarch
        // Prefer lower rows / outer columns
        let chosen = pool.sorted {
            let edgeA = abs(Double($0.gridCol) - 4.5) + Double($0.gridRow) * 0.8
            let edgeB = abs(Double($1.gridCol) - 4.5) + Double($1.gridRow) * 0.8
            return edgeA > edgeB
        }.prefix(6).randomElement()!

        if let idx = creatures.firstIndex(where: { $0.id == chosen.id }) {
            let peelSign = chosen.gridCol < 5 ? -1.0 : 1.0
            creatures[idx].state = .peelingOut
            creatures[idx].stateTimer = 0
            creatures[idx].peelSign = peelSign
            creatures[idx].squadronId = nil
            creatures[idx].escortOffsetX = 0
            creatures[idx].diveSpeed = 220.0 + min(105.0, Double(stage - 1) * 15.0)
            creatures[idx].shotsRemaining = min(3, 1 + stage / 2)
            creatures[idx].shotTimer = 0.32
        }
    }

    // MARK: - Shots & Collisions

    private func spawnPlayerShot() {
        playerShot = PlayerShot(pos: Vec2(playerX, Playfield.playerY - 14.0))
        let pan = Float((playerX / Playfield.width) * 2.0 - 1.0)
        pendingSoundEvents.append(.pulseFire(x: pan))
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
        // 1. Player Shot vs Creatures
        if let shot = playerShot {
            if let aIdx = creatures.firstIndex(where: { $0.pos.distance(to: shot.pos) < 17.5 }) {
                let hit = creatures[aIdx]
                playerShot = nil
                handleCreatureHit(atIndex: aIdx, creature: hit)
            }
        }

        // 2. Enemy Shots vs Player
        let playerCenter = Vec2(playerX, Playfield.playerY)
        if respawnInvulnerabilityTimer > 0 {
            for idx in enemyShots.indices.reversed() where enemyShots[idx].pos.distance(to: playerCenter) < 22.0 {
                let p = enemyShots[idx].pos
                enemyShots.remove(at: idx)
                for _ in 0..<5 {
                    let a = Double.random(in: 0...(2.0 * .pi))
                    let spd = Double.random(in: 45...115)
                    sparks.append(SparkParticle(pos: p, vel: Vec2(cos(a) * spd, sin(a) * spd), lifetime: 0.22, color: ColorRGBA(hex: 0x38F0FF), size: 2.2))
                }
            }
            return
        }

        if enemyShots.contains(where: { $0.pos.distance(to: playerCenter) < 15.0 }) {
            triggerPlayerDeath()
            return
        }

        // 3. Diving Aliens vs Player
        if let hitIdx = creatures.firstIndex(where: { $0.state != .inFormation && $0.pos.distance(to: playerCenter) < 20.0 }) {
            let creature = creatures[hitIdx]
            creatures.remove(at: hitIdx)
            spawnExplosion(at: creature.pos, primary: ColorRGBA(hex: 0xFFE63B), secondary: ColorRGBA(hex: 0xFF3344), isPlayer: false)
            triggerPlayerDeath()
        }
    }

    private func handleCreatureHit(atIndex idx: Int, creature: Creature) {
        let isDiving = creature.state != .inFormation
        let pan = Float((creature.pos.x / Playfield.width) * 2.0 - 1.0)

        var awardedPoints = isDiving ? creature.rank.divingPoints : creature.rank.formationPoints
        var isSpecialBonus = false

        if isDiving, let sid = creature.squadronId, var sq = squadrons[sid] {
            if creature.rank == .barbjaw {
                sq.escortsDestroyed += 1
                squadrons[sid] = sq
            } else if creature.rank == .matriarch {
                if sq.initialEscortCount == 2 {
                    switch sq.escortsDestroyed {
                    case 2: awardedPoints = 1_000
                    case 1: awardedPoints = 400
                    default: awardedPoints = 250
                    }
                } else if sq.initialEscortCount == 1 {
                    awardedPoints = sq.escortsDestroyed >= 1 ? 400 : 250
                } else {
                    awardedPoints = 180
                }
                isSpecialBonus = true
                squadrons.removeValue(forKey: sid)
            }
        }

        if isDiving && creature.rank == .matriarch {
            // Losing a diving matriarch stuns the school: no shots for a moment
            enemyFireFreezeTimer = 2.5
            floatingScores.append(FloatingScore(pos: creature.pos, text: "\(awardedPoints)", color: ColorRGBA(hex: 0xFFE63B)))
            isSpecialBonus = true
        }

        addPoints(awardedPoints)

        let colors = explosionColors(for: creature.rank)
        spawnExplosion(at: creature.pos, primary: colors.0, secondary: colors.1, isPlayer: false)

        if isSpecialBonus {
            pendingSoundEvents.append(.matriarchBonus(points: awardedPoints, x: pan))
            pendingHapticEvents.append(.matriarchBonus)
        } else {
            pendingSoundEvents.append(.creatureDestroyed(isMatriarch: creature.rank == .matriarch, x: pan))
            pendingHapticEvents.append(.kill(heavy: creature.rank == .matriarch || isDiving))
        }

        creatures.remove(at: idx)
    }

    private func explosionColors(for rank: CreatureRank) -> (ColorRGBA, ColorRGBA) {
        switch rank {
        case .matriarch:       return (ColorRGBA(hex: 0xFFE63B), ColorRGBA(hex: 0xFF3131))
        case .barbjaw:      return (ColorRGBA(hex: 0xFF3B4D), ColorRGBA(hex: 0xFFE63B))
        case .siphon: return (ColorRGBA(hex: 0xFF47EB), ColorRGBA(hex: 0x38F0FF))
        case .glassfin:      return (ColorRGBA(hex: 0x33D6FF), ColorRGBA(hex: 0xFFFFFF))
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
        enemyShots.removeAll()
        enemyFireFreezeTimer = max(enemyFireFreezeTimer, 2.5)
        playerHitWaitElapsed = 0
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
