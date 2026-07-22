import Foundation

public enum CollisionShape: Codable, Hashable, Sendable {
    case circle(radius: Double)
    case box(width: Double, height: Double)

    private enum CodingKeys: String, CodingKey { case type, radius, width, height }
    private enum Kind: String, Codable { case circle, box }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(Kind.self, forKey: .type) {
        case .circle: self = .circle(radius: try c.decode(Double.self, forKey: .radius))
        case .box: self = .box(width: try c.decode(Double.self, forKey: .width), height: try c.decode(Double.self, forKey: .height))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .circle(let radius):
            try c.encode(Kind.circle, forKey: .type); try c.encode(radius, forKey: .radius)
        case .box(let width, let height):
            try c.encode(Kind.box, forKey: .type); try c.encode(width, forKey: .width); try c.encode(height, forKey: .height)
        }
    }

    public var boundingRadius: Double {
        switch self { case .circle(let r): r; case .box(let w, let h): max(w, h) / 2 }
    }

    public var hasValidBounds: Bool {
        switch self {
        case .circle(let radius): radius.isFinite && radius > 0
        case .box(let width, let height): width.isFinite && height.isFinite && width > 0 && height > 0
        }
    }

    public func intersects(_ circle: Circle, centeredAt center: Vector2) -> Bool {
        switch self {
        case .circle(let radius): Circle(center: center, radius: radius).intersects(circle)
        case .box(let width, let height): AxisAlignedBox(center: center, width: width, height: height).intersects(circle)
        }
    }
}

public struct EnemyDefinition: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var family: String
    public var collisionShape: CollisionShape
    public var health: Double
    public var movementSpeed: Double
    public var projectileSpeed: Double
    public var fireIntervalTicks: Int
    public var score: Int
    public var dropEligibility: Bool
    public var presentationID: String

    public var isMiniBoss: Bool { family.hasPrefix("mini") }
}

public struct SpawnGroup: Codable, Hashable, Sendable {
    public var startTick: Int
    public var enemyID: String
    public var count: Int
    public var intervalTicks: Int
    public var formation: String
    public var entryPath: String
    public var weaponPattern: String
}

public struct DropWeight: Codable, Hashable, Sendable {
    public var kind: PickupKind
    public var weight: Int
}

public struct WaveDefinition: Codable, Hashable, Sendable, Identifiable {
    public var id: Int { number }
    public var number: Int
    public var sector: Sector
    public var background: String
    public var clearCondition: String
    public var spawnGroups: [SpawnGroup]
    public var dropTable: [DropWeight]
    public var bossID: String?
    public var checkpointAfter: Bool
}

public struct BossDefinition: Codable, Hashable, Sendable, Identifiable {
    public struct Phase: Codable, Hashable, Sendable {
        public var healthFraction: Double
        public var movement: String
        public var weaponPattern: String
        public var fireIntervalTicks: Int
    }
    public var id: String
    public var health: Double
    public var collisionRadius: Double
    public var score: Int
    public var phases: [Phase]
    public var presentationID: String
}

public struct ContentCatalog: Sendable {
    public var enemies: [String: EnemyDefinition]
    public var waves: [WaveDefinition]
    public var bosses: [String: BossDefinition]
    public var backgrounds: Set<String>
    public var formations: Set<String>
    public var paths: Set<String>
    public var patterns: Set<String>
    var duplicateEnemyIDs: Set<String>
    var duplicateBossIDs: Set<String>

    public init(enemies: [EnemyDefinition], waves: [WaveDefinition], bosses: [BossDefinition]) {
        var enemyMap: [String: EnemyDefinition] = [:]
        var duplicateEnemyIDs: Set<String> = []
        for enemy in enemies {
            if enemyMap.updateValue(enemy, forKey: enemy.id) != nil { duplicateEnemyIDs.insert(enemy.id) }
        }
        var bossMap: [String: BossDefinition] = [:]
        var duplicateBossIDs: Set<String> = []
        for boss in bosses {
            if bossMap.updateValue(boss, forKey: boss.id) != nil { duplicateBossIDs.insert(boss.id) }
        }
        self.enemies = enemyMap
        self.waves = waves.sorted { $0.number < $1.number }
        self.bosses = bossMap
        self.backgrounds = Set(Sector.allCases.map(\.rawValue))
        self.formations = ["line", "vee", "diamond", "staggered", "escort", "ring", "cross"]
        self.paths = ["straight", "sine", "diveLeft", "diveRight", "sweep", "orbit"]
        self.patterns = ["direct", "spread", "homing", "burst", "crossfire", "radial"]
        self.duplicateEnemyIDs = duplicateEnemyIDs
        self.duplicateBossIDs = duplicateBossIDs
    }
}

public enum ContentLoader {
    private struct Envelope<T: Decodable>: Decodable { var items: [T] }

    public static func bundled() throws -> ContentCatalog {
        let decoder = JSONDecoder()
        func decode<T: Decodable>(_ name: String, _: T.Type) throws -> [T] {
            guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Content")
                    ?? Bundle.module.url(forResource: name, withExtension: "json") else {
                throw ContentError.missingResource(name)
            }
            return try decoder.decode(Envelope<T>.self, from: Data(contentsOf: url)).items
        }
        return ContentCatalog(
            enemies: try decode("enemies", EnemyDefinition.self),
            waves: try decode("waves", WaveDefinition.self),
            bosses: try decode("bosses", BossDefinition.self)
        )
    }
}

public enum ContentError: Error, Equatable, CustomStringConvertible {
    case missingResource(String)
    case issues([String])

    public var description: String {
        switch self {
        case .missingResource(let name): "Missing content resource: \(name).json"
        case .issues(let issues): issues.joined(separator: "\n")
        }
    }
}

public enum ContentValidator {
    public static func validate(_ catalog: ContentCatalog) throws {
        var issues: [String] = []
        let numbers = catalog.waves.map(\.number)
        if numbers != Array(1...99) { issues.append("Wave identifiers must cover 1...99 exactly") }
        if Set(numbers).count != numbers.count { issues.append("Wave identifiers must be unique") }
        if !catalog.duplicateEnemyIDs.isEmpty { issues.append("Enemy identifiers must be unique") }
        if !catalog.duplicateBossIDs.isEmpty { issues.append("Boss identifiers must be unique") }

        let standardFamilies = Set(catalog.enemies.values.filter { !$0.isMiniBoss }.map(\.family))
        let miniBossFamilies = Set(catalog.enemies.values.filter(\.isMiniBoss).map(\.family))
        if standardFamilies.count != 8 { issues.append("Content must define exactly eight standard enemy families") }
        if miniBossFamilies.count != 3 { issues.append("Content must define exactly three mini-boss families") }
        if catalog.bosses.count != 2 { issues.append("Content must define exactly two major bosses") }

        for enemy in catalog.enemies.values {
            if !enemy.collisionShape.hasValidBounds { issues.append("Enemy \(enemy.id) has an invalid collision shape") }
            if !enemy.health.isFinite || !enemy.movementSpeed.isFinite || !enemy.projectileSpeed.isFinite
                || enemy.health <= 0 || enemy.movementSpeed <= 0 || enemy.projectileSpeed <= 0
                || enemy.fireIntervalTicks < 1 || enemy.score <= 0 || enemy.score > Int.max / 4 {
                issues.append("Enemy \(enemy.id) has invalid gameplay bounds")
            }
            if enemy.family.isEmpty || enemy.presentationID.isEmpty { issues.append("Enemy \(enemy.id) has incomplete identity metadata") }
        }
        if Set(catalog.enemies.values.map(\.presentationID)).count != catalog.enemies.count {
            issues.append("Enemy presentation identifiers must be unique")
        }
        let bossPresentationIDs = catalog.bosses.values.map(\.presentationID)
        if bossPresentationIDs.contains(where: \.isEmpty) || Set(bossPresentationIDs).count != catalog.bosses.count {
            issues.append("Boss presentation identifiers must be present and unique")
        }
        if !Set(catalog.enemies.values.map(\.presentationID)).isDisjoint(with: bossPresentationIDs) {
            issues.append("Enemy and boss presentation identifiers must not overlap")
        }

        for wave in catalog.waves {
            if wave.sector != .forWave(wave.number) { issues.append("Wave \(wave.number) has the wrong sector") }
            if !catalog.backgrounds.contains(wave.background) { issues.append("Wave \(wave.number) references unknown background \(wave.background)") }
            if wave.clearCondition != "destroyAll" { issues.append("Wave \(wave.number) has unsupported clear condition") }
            if wave.spawnGroups.isEmpty && wave.bossID == nil { issues.append("Wave \(wave.number) has no finite content") }
            for group in wave.spawnGroups {
                if catalog.enemies[group.enemyID] == nil { issues.append("Wave \(wave.number) references unknown enemy \(group.enemyID)") }
                if !catalog.formations.contains(group.formation) { issues.append("Wave \(wave.number) references unknown formation \(group.formation)") }
                if !catalog.paths.contains(group.entryPath) { issues.append("Wave \(wave.number) references unknown path \(group.entryPath)") }
                if !catalog.patterns.contains(group.weaponPattern) { issues.append("Wave \(wave.number) references unknown pattern \(group.weaponPattern)") }
                let validSpawnBounds = group.startTick >= 0 && group.intervalTicks >= 1 && (1...40).contains(group.count)
                if !validSpawnBounds {
                    issues.append("Wave \(wave.number) has invalid spawn bounds")
                } else {
                    let (span, multiplicationOverflow) = (group.count - 1).multipliedReportingOverflow(by: group.intervalTicks)
                    let (endTick, additionOverflow) = group.startTick.addingReportingOverflow(span)
                    if multiplicationOverflow || additionOverflow || endTick > 60 * 180 {
                        issues.append("Wave \(wave.number) has an unbounded schedule")
                    }
                }
            }
            if let bossID = wave.bossID, catalog.bosses[bossID] == nil { issues.append("Wave \(wave.number) references unknown boss \(bossID)") }
            if wave.dropTable.isEmpty { issues.append("Wave \(wave.number) has no drop table") }
            if Set(wave.dropTable.map(\.kind)).count != wave.dropTable.count { issues.append("Wave \(wave.number) has duplicate drop kinds") }
            if wave.dropTable.contains(where: { $0.weight <= 0 }) { issues.append("Wave \(wave.number) has a non-positive drop weight") }
            var totalDropWeight = 0
            var dropWeightOverflow = false
            for item in wave.dropTable where item.weight > 0 {
                let result = totalDropWeight.addingReportingOverflow(item.weight)
                totalDropWeight = result.partialValue
                dropWeightOverflow = dropWeightOverflow || result.overflow
            }
            if dropWeightOverflow { issues.append("Wave \(wave.number) drop weights overflow") }
            let expectedCheckpoint = wave.number == 49 || wave.number == 99 || (wave.number < 46 && wave.number % 5 == 0) || (wave.number >= 50 && (wave.number - 49) % 5 == 0)
            if wave.checkpointAfter != expectedCheckpoint { issues.append("Wave \(wave.number) has invalid checkpoint placement") }
        }
        let referencedEnemyIDs = Set(catalog.waves.flatMap { $0.spawnGroups.map(\.enemyID) })
        if referencedEnemyIDs != Set(catalog.enemies.keys) { issues.append("Every enemy definition must be used by the campaign") }
        let referencedFormations = Set(catalog.waves.flatMap { $0.spawnGroups.map(\.formation) })
        if referencedFormations != catalog.formations { issues.append("Campaign formation coverage is incomplete") }
        let referencedPaths = Set(catalog.waves.flatMap { $0.spawnGroups.map(\.entryPath) } + catalog.bosses.values.flatMap { $0.phases.map(\.movement) })
        if referencedPaths != catalog.paths { issues.append("Campaign path coverage is incomplete") }
        let referencedPatterns = Set(catalog.waves.flatMap { $0.spawnGroups.map(\.weaponPattern) } + catalog.bosses.values.flatMap { $0.phases.map(\.weaponPattern) })
        if referencedPatterns != catalog.patterns { issues.append("Campaign weapon-pattern coverage is incomplete") }
        for boss in catalog.bosses.values {
            if !boss.health.isFinite || !boss.collisionRadius.isFinite || boss.health <= 0 || boss.collisionRadius <= 0 || boss.score <= 0 || boss.score > Int.max / 4 { issues.append("Boss \(boss.id) has invalid bounds") }
            if boss.phases.count < 2 { issues.append("Boss \(boss.id) must have multiple phases") }
            if boss.phases.first?.healthFraction != 1 { issues.append("Boss \(boss.id) must begin at health fraction 1") }
            for (index, phase) in boss.phases.enumerated() {
                if !phase.healthFraction.isFinite || !(0...1).contains(phase.healthFraction) || phase.fireIntervalTicks < 1 { issues.append("Boss \(boss.id) phase \(index) has invalid bounds") }
                if index > 0, phase.healthFraction >= boss.phases[index - 1].healthFraction { issues.append("Boss \(boss.id) phase thresholds must descend") }
                if !catalog.paths.contains(phase.movement) { issues.append("Boss \(boss.id) phase \(index) references unknown path") }
                if !catalog.patterns.contains(phase.weaponPattern) { issues.append("Boss \(boss.id) phase \(index) references unknown pattern") }
            }
        }
        if catalog.waves.first(where: { $0.number == 49 })?.bossID != "umbraRegent" { issues.append("Wave 49 must reference umbraRegent") }
        if catalog.waves.first(where: { $0.number == 99 })?.bossID != "vectorHeart" { issues.append("Wave 99 must reference vectorHeart") }
        if !issues.isEmpty { throw ContentError.issues(issues) }
    }
}
