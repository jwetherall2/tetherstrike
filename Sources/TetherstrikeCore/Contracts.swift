import Foundation

public enum Difficulty: String, Codable, CaseIterable, Sendable {
    case rookie
    case pilot
    case ace

    public var projectileSpeedMultiplier: Double {
        switch self { case .rookie: 0.85; case .pilot: 1; case .ace: 1.2 }
    }

    public var damageMultiplier: Double {
        switch self { case .rookie: 0.75; case .pilot: 1; case .ace: 1.25 }
    }

    public var scoreMultiplier: Double {
        switch self { case .rookie: 0.75; case .pilot: 1; case .ace: 1.5 }
    }

    public var displayName: String { rawValue.capitalized }
}

public enum GameAction: String, Codable, CaseIterable, Sendable {
    case moveLeft, moveRight, fire, claw, missile, bomb, pause
}

public struct InputFrame: Codable, Equatable, Sendable {
    public var moveAxis: Double
    public var pointerTargetX: Double?
    public var isFiring: Bool
    public var deployClaw: Bool
    public var launchMissile: Bool
    public var detonateBomb: Bool
    public var pause: Bool

    public init(
        moveAxis: Double = 0,
        pointerTargetX: Double? = nil,
        isFiring: Bool = false,
        deployClaw: Bool = false,
        launchMissile: Bool = false,
        detonateBomb: Bool = false,
        pause: Bool = false
    ) {
        self.moveAxis = moveAxis.isFinite ? min(max(moveAxis, -1), 1) : 0
        self.pointerTargetX = pointerTargetX.flatMap { $0.isFinite ? $0 : nil }
        self.isFiring = isFiring
        self.deployClaw = deployClaw
        self.launchMissile = launchMissile
        self.detonateBomb = detonateBomb
        self.pause = pause
    }
}

public enum Sector: String, Codable, CaseIterable, Sendable {
    case frontierAlarm
    case shatteredRelay
    case umbraGate
    case enemyInterior
    case furnaceReach
    case lastVector

    public var title: String {
        switch self {
        case .frontierAlarm: "Frontier Alarm"
        case .shatteredRelay: "Shattered Relay"
        case .umbraGate: "Umbra Gate"
        case .enemyInterior: "Enemy Interior"
        case .furnaceReach: "Furnace Reach"
        case .lastVector: "Last Vector"
        }
    }

    public static func forWave(_ wave: Int) -> Self {
        switch wave {
        case ...16: .frontierAlarm
        case 17...32: .shatteredRelay
        case 33...49: .umbraGate
        case 50...66: .enemyInterior
        case 67...83: .furnaceReach
        default: .lastVector
        }
    }
}

public enum WeaponTier: Int, Codable, CaseIterable, Comparable, Sendable {
    case single = 1, twin, triple, quad
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    public mutating func upgrade() {
        self = WeaponTier(rawValue: min(rawValue + 1, Self.quad.rawValue)) ?? .quad
    }

    public mutating func degrade() {
        self = WeaponTier(rawValue: max(rawValue - 1, Self.single.rawValue)) ?? .single
    }
}

public enum PickupKind: String, Codable, CaseIterable, Sendable {
    case weapon, missile, bomb, shield
}

public enum ProjectileOwner: String, Codable, Sendable { case player, enemy }
public enum ProjectileKind: String, Codable, Sendable {
    case primary, missile, hostile, hostileNeedle, hostileSpread, homingHostile
}

public struct Inventory: Codable, Equatable, Sendable {
    public static let maximumMissiles = 9
    public static let maximumBombs = 5
    public var missiles: Int
    public var bombs: Int
    public init(missiles: Int = 3, bombs: Int = 2) {
        self.missiles = max(0, missiles)
        self.bombs = max(0, bombs)
    }

    public var isWithinGameplayBounds: Bool {
        (0...Self.maximumMissiles).contains(missiles) && (0...Self.maximumBombs).contains(bombs)
    }
}

public struct Checkpoint: Codable, Equatable, Sendable {
    public static let designedStartWaves: Set<Int> = [
        1, 6, 11, 16, 21, 26, 31, 36, 41, 46,
        50, 55, 60, 65, 70, 75, 80, 85, 90, 95, 99,
    ]
    public var nextWave: Int
    public var campaignSeed: UInt64
    public var bankedScore: Int
    public var inventory: Inventory
    public var weaponTier: WeaponTier

    public init(nextWave: Int = 1, campaignSeed: UInt64, bankedScore: Int = 0, inventory: Inventory = .init(), weaponTier: WeaponTier = .single) {
        self.nextWave = nextWave
        self.campaignSeed = campaignSeed
        self.bankedScore = bankedScore
        self.inventory = inventory
        self.weaponTier = weaponTier
    }

    public var isWithinGameplayBounds: Bool {
        (1...99).contains(nextWave) && bankedScore >= 0 && inventory.isWithinGameplayBounds
    }

    public var isDesignedCampaignCheckpoint: Bool {
        Self.designedStartWaves.contains(nextWave)
    }

    public static func nextDesignedStartWave(after wave: Int) -> Int? {
        designedStartWaves.lazy.filter { $0 > wave }.min()
    }
}

public struct HighScore: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var score: Int
    public var wave: Int
    public var completed: Bool
    public var date: Date
    public init(id: UUID = UUID(), score: Int, wave: Int, completed: Bool, date: Date = Date()) {
        self.id = id; self.score = score; self.wave = wave; self.completed = completed; self.date = date
    }
}

public struct CampaignSlot: Codable, Equatable, Sendable {
    public var checkpoint: Checkpoint
    public var completed: Bool
    public init(checkpoint: Checkpoint, completed: Bool = false) { self.checkpoint = checkpoint; self.completed = completed }
}

public struct SaveData: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 2
    public var schemaVersion: Int
    public var campaigns: [Difficulty: CampaignSlot]
    public var scores: [Difficulty: [HighScore]]
    public var completionFlags: Set<Difficulty>
    public var lastUsedInputProfile: String?

    public init(
        schemaVersion: Int = Self.currentSchemaVersion,
        campaigns: [Difficulty: CampaignSlot] = [:],
        scores: [Difficulty: [HighScore]] = [:],
        completionFlags: Set<Difficulty> = [],
        lastUsedInputProfile: String? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.campaigns = campaigns
        self.scores = scores
        self.completionFlags = completionFlags
        self.lastUsedInputProfile = lastUsedInputProfile
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, campaigns, scores, completionFlags, lastUsedInputProfile
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        if !container.contains(.campaigns) {
            campaigns = [:]
        } else {
            do {
                campaigns = try container.decode([Difficulty: CampaignSlot].self, forKey: .campaigns)
            } catch {
                let strings = try container.decode([String: CampaignSlot].self, forKey: .campaigns)
                campaigns = try Self.difficultyMap(strings, codingPath: container.codingPath + [CodingKeys.campaigns])
            }
        }
        if !container.contains(.scores) {
            scores = [:]
        } else {
            do {
                scores = try container.decode([Difficulty: [HighScore]].self, forKey: .scores)
            } catch {
                let strings = try container.decode([String: [HighScore]].self, forKey: .scores)
                scores = try Self.difficultyMap(strings, codingPath: container.codingPath + [CodingKeys.scores])
            }
        }
        completionFlags = try container.decodeIfPresent(Set<Difficulty>.self, forKey: .completionFlags) ?? []
        lastUsedInputProfile = try container.decodeIfPresent(String.self, forKey: .lastUsedInputProfile)
    }

    private static func difficultyMap<Value>(_ strings: [String: Value], codingPath: [CodingKey]) throws -> [Difficulty: Value] {
        var result: [Difficulty: Value] = [:]
        for (key, value) in strings {
            guard let difficulty = Difficulty(rawValue: key) else {
                throw DecodingError.dataCorrupted(.init(codingPath: codingPath, debugDescription: "Unknown difficulty key \(key)"))
            }
            result[difficulty] = value
        }
        return result
    }

    public mutating func record(_ highScore: HighScore, difficulty: Difficulty) {
        var entries = scores[difficulty, default: []]
        entries.append(highScore)
        entries.sort { $0.score == $1.score ? $0.date < $1.date : $0.score > $1.score }
        scores[difficulty] = Array(entries.prefix(10))
    }
}

public enum SaveMigrationError: Error, Equatable {
    case invalidSchema(Int)
    case unsupportedFutureSchema(Int)
}

public enum ProgressValidationError: Error, Equatable {
    case invalidCampaign(Difficulty)
    case invalidScoreTable(Difficulty)
    case invalidInputProfile(String)
}

public enum SaveMigrator {
    public static func decodeAndMigrate(_ data: Data, decoder: JSONDecoder = JSONDecoder()) throws -> SaveData {
        var save = try decoder.decode(SaveData.self, from: data)
        if save.schemaVersion < 1 {
            throw SaveMigrationError.invalidSchema(save.schemaVersion)
        }
        if save.schemaVersion > SaveData.currentSchemaVersion {
            throw SaveMigrationError.unsupportedFutureSchema(save.schemaVersion)
        }
        if save.schemaVersion < 2 {
            for difficulty in Difficulty.allCases where save.scores[difficulty] == nil {
                save.scores[difficulty] = []
            }
            save.schemaVersion = 2
        }
        for (difficulty, slot) in save.campaigns {
            guard slot.checkpoint.isWithinGameplayBounds,
                  slot.checkpoint.isDesignedCampaignCheckpoint,
                  !slot.completed || slot.checkpoint.nextWave == 99 else {
                throw ProgressValidationError.invalidCampaign(difficulty)
            }
        }
        for (difficulty, entries) in save.scores {
            guard entries.count <= 10,
                  Set(entries.map(\.id)).count == entries.count,
                  entries.allSatisfy({ entry in
                      entry.score >= 0 && (1...99).contains(entry.wave) && (!entry.completed || entry.wave == 99)
                  }) else {
                throw ProgressValidationError.invalidScoreTable(difficulty)
            }
        }
        if let profile = save.lastUsedInputProfile,
           !["keyboard", "mouseKeyboard", "extendedGamepad"].contains(profile) {
            throw ProgressValidationError.invalidInputProfile(profile)
        }
        return save
    }
}
