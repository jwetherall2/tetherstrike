#!/usr/bin/env swift

import Foundation

let outputDirectory = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("Sources/TetherstrikeCore/Resources/Content", isDirectory: true)

func write(_ object: Any, named name: String) throws {
    let data = try JSONSerialization.data(withJSONObject: ["items": object], options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    try data.write(to: outputDirectory.appendingPathComponent(name), options: .atomic)
}

let standardFamilies: [[String: Any]] = [
    ["id": "needleScout", "family": "needle", "health": 2.0, "movementSpeed": 170.0, "projectileSpeed": 285.0, "fireIntervalTicks": 150, "score": 100, "presentationID": "enemy-needle"],
    ["id": "arcWeaver", "family": "weaver", "health": 3.0, "movementSpeed": 155.0, "projectileSpeed": 300.0, "fireIntervalTicks": 138, "score": 150, "presentationID": "enemy-weaver"],
    ["id": "relayMite", "family": "mite", "health": 3.0, "movementSpeed": 190.0, "projectileSpeed": 315.0, "fireIntervalTicks": 132, "score": 180, "presentationID": "enemy-mite"],
    ["id": "umbraSkate", "family": "skate", "health": 4.0, "movementSpeed": 175.0, "projectileSpeed": 330.0, "fireIntervalTicks": 120, "score": 220, "presentationID": "enemy-skate"],
    ["id": "vaultLeech", "family": "leech", "health": 5.0, "movementSpeed": 165.0, "projectileSpeed": 340.0, "fireIntervalTicks": 114, "score": 260, "presentationID": "enemy-leech"],
    ["id": "furnaceRay", "family": "ray", "health": 6.0, "movementSpeed": 180.0, "projectileSpeed": 360.0, "fireIntervalTicks": 106, "score": 310, "presentationID": "enemy-ray"],
    ["id": "cinderEscort", "family": "escort", "health": 7.0, "movementSpeed": 205.0, "projectileSpeed": 375.0, "fireIntervalTicks": 98, "score": 370, "presentationID": "enemy-escort"],
    ["id": "vectorShrike", "family": "shrike", "health": 8.0, "movementSpeed": 220.0, "projectileSpeed": 395.0, "fireIntervalTicks": 90, "score": 440, "presentationID": "enemy-shrike"],
]

let miniBosses: [[String: Any]] = [
    ["id": "bastionPod", "family": "miniBastion", "health": 26.0, "movementSpeed": 105.0, "projectileSpeed": 320.0, "fireIntervalTicks": 72, "score": 1_400, "presentationID": "mini-bastion"],
    ["id": "helixWarden", "family": "miniHelix", "health": 32.0, "movementSpeed": 115.0, "projectileSpeed": 350.0, "fireIntervalTicks": 66, "score": 1_800, "presentationID": "mini-helix"],
    ["id": "crownEngine", "family": "miniCrown", "health": 40.0, "movementSpeed": 125.0, "projectileSpeed": 385.0, "fireIntervalTicks": 58, "score": 2_300, "presentationID": "mini-crown"],
]

let enemies = (standardFamilies + miniBosses).map { base -> [String: Any] in
    var result = base
    let mini = (base["family"] as? String)?.hasPrefix("mini") == true
    result["collisionShape"] = ["type": "circle", "radius": mini ? 38.0 : 24.0]
    result["dropEligibility"] = !mini
    return result
}

let sectors = ["frontierAlarm", "shatteredRelay", "umbraGate", "enemyInterior", "furnaceReach", "lastVector"]
let formations = ["line", "vee", "diamond", "staggered", "escort", "ring", "cross"]
let paths = ["straight", "sine", "diveLeft", "diveRight", "sweep", "orbit"]
let patterns = ["direct", "spread", "homing", "burst", "crossfire", "radial"]
let enemyIDs = standardFamilies.map { $0["id"] as! String }
let miniIDs = miniBosses.map { $0["id"] as! String }

func sectorIndex(for wave: Int) -> Int {
    switch wave {
    case ...16: 0
    case 17...32: 1
    case 33...49: 2
    case 50...66: 3
    case 67...83: 4
    default: 5
    }
}

func checkpoint(after wave: Int) -> Bool {
    wave == 49 || wave == 99 || (wave < 46 && wave % 5 == 0) || (wave >= 50 && (wave - 49) % 5 == 0)
}

var waves: [[String: Any]] = []
for wave in 1...99 {
    let sector = sectorIndex(for: wave)
    var groups: [[String: Any]] = []
    var bossID: String?

    if wave == 49 {
        bossID = "umbraRegent"
    } else if wave == 99 {
        bossID = "vectorHeart"
    } else {
        let cadence: Int
        if wave <= 45 {
            cadence = (wave - 1) % 5
        } else if wave < 50 {
            cadence = wave - 46
        } else {
            cadence = (wave - 50) % 5
        }
        let groupCount = 1 + min(2, (wave - 1) / 24)
        for groupIndex in 0..<groupCount {
            let familyIndex = min(7, max(0, sector + groupIndex + cadence / 2))
            let count = min(6 + sector + cadence * 2 + groupIndex * 2, 20)
            let patternIndex = min(5, max(cadence, sector - 1))
            groups.append([
                "startTick": 30 + groupIndex * 150,
                "enemyID": enemyIDs[familyIndex],
                "count": count,
                "intervalTicks": max(12, 32 - sector * 3 - cadence),
                "formation": formations[(sector + cadence + groupIndex) % formations.count],
                "entryPath": paths[(sector + groupIndex + cadence) % paths.count],
                "weaponPattern": patterns[patternIndex],
            ])
        }
        if cadence == 4 || [16, 32, 66, 83].contains(wave) {
            groups.append([
                "startTick": 360,
                "enemyID": miniIDs[(sector + wave / 5) % miniIDs.count],
                "count": 1,
                "intervalTicks": 1,
                "formation": "escort",
                "entryPath": sector < 3 ? "sine" : "orbit",
                "weaponPattern": patterns[min(5, sector + 1)],
            ])
        }
    }

    var definition: [String: Any] = [
        "number": wave,
        "sector": sectors[sector],
        "background": sectors[sector],
        "clearCondition": "destroyAll",
        "spawnGroups": groups,
        "dropTable": [
            ["kind": "weapon", "weight": 28],
            ["kind": "missile", "weight": 24],
            ["kind": "bomb", "weight": 14],
            ["kind": "shield", "weight": 34],
        ],
        "checkpointAfter": checkpoint(after: wave),
    ]
    if let bossID { definition["bossID"] = bossID }
    waves.append(definition)
}

let bosses: [[String: Any]] = [
    [
        "id": "umbraRegent", "health": 320.0, "collisionRadius": 82.0, "score": 25_000,
        "presentationID": "boss-umbra-regent",
        "phases": [
            ["healthFraction": 1.0, "movement": "sweep", "weaponPattern": "spread", "fireIntervalTicks": 54],
            ["healthFraction": 0.65, "movement": "orbit", "weaponPattern": "crossfire", "fireIntervalTicks": 42],
            ["healthFraction": 0.3, "movement": "sweep", "weaponPattern": "radial", "fireIntervalTicks": 32],
        ],
    ],
    [
        "id": "vectorHeart", "health": 620.0, "collisionRadius": 100.0, "score": 75_000,
        "presentationID": "boss-vector-heart",
        "phases": [
            ["healthFraction": 1.0, "movement": "sweep", "weaponPattern": "burst", "fireIntervalTicks": 46],
            ["healthFraction": 0.72, "movement": "orbit", "weaponPattern": "spread", "fireIntervalTicks": 38],
            ["healthFraction": 0.45, "movement": "sweep", "weaponPattern": "crossfire", "fireIntervalTicks": 30],
            ["healthFraction": 0.2, "movement": "orbit", "weaponPattern": "radial", "fireIntervalTicks": 24],
        ],
    ],
]

try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
try write(enemies, named: "enemies.json")
try write(waves, named: "waves.json")
try write(bosses, named: "bosses.json")
print("Generated \(waves.count) waves, \(enemies.count) enemy definitions, and \(bosses.count) bosses.")
