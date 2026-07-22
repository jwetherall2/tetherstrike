import AppKit
import AVFoundation
import Foundation

struct ResourceFailure: Error, CustomStringConvertible {
    let description: String
}

@inline(__always)
func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw ResourceFailure(description: message) }
}

struct ArtManifest: Decodable {
    struct Asset: Decodable {
        var id: String
        var taxonomy: String
        var mode: String
        var source: String
        var promptFile: String?
        var prompt: String?
        var cleanedSource: String?
        var runtimeFiles: [String]?
        var runtimeFrames: [String]?
        var approval: String
        var review: [String: String]
    }
    var schemaVersion: Int
    var assets: [Asset]
}

func pngSize(at url: URL) throws -> (width: Int, height: Int, hasAlpha: Bool, transparentCorners: Bool) {
    let data = try Data(contentsOf: url)
    guard let bitmap = NSBitmapImageRep(data: data), bitmap.pixelsWide > 0, bitmap.pixelsHigh > 0 else {
        throw ResourceFailure(description: "invalid PNG: \(url.lastPathComponent)")
    }
    let corners = [(0, 0), (bitmap.pixelsWide - 1, 0), (0, bitmap.pixelsHigh - 1), (bitmap.pixelsWide - 1, bitmap.pixelsHigh - 1)]
    let transparent = corners.allSatisfy { x, y in (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 1) < 0.05 }
    return (bitmap.pixelsWide, bitmap.pixelsHigh, bitmap.hasAlpha, transparent)
}

func atlasTextureNames(at atlasURL: URL) throws -> Set<String> {
    let plistURL = atlasURL.appendingPathComponent(atlasURL.deletingPathExtension().lastPathComponent).appendingPathExtension("plist")
    let propertyList = try PropertyListSerialization.propertyList(from: Data(contentsOf: plistURL), format: nil)
    guard let root = propertyList as? [String: Any], let images = root["images"] as? [[String: Any]] else {
        throw ResourceFailure(description: "invalid texture atlas metadata: \(atlasURL.lastPathComponent)")
    }
    let paths = images.compactMap { $0["path"] as? String }
    try require(paths.contains { $0.hasSuffix(".png") && !$0.contains("@2x") }, "\(atlasURL.lastPathComponent) lacks 1x texture pages")
    try require(paths.contains { $0.hasSuffix("@2x.png") }, "\(atlasURL.lastPathComponent) lacks 2x texture pages")
    let subimages = images.flatMap { ($0["subimages"] as? [[String: Any]]) ?? [] }
    return Set(subimages.compactMap { $0["name"] as? String }.map {
        $0.replacingOccurrences(of: "@2x", with: "").replacingOccurrences(of: ".png", with: "")
    })
}

func runResourceChecks() throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    let sourceDirectory = root.appendingPathComponent("ArtSource/ImageGen", isDirectory: true)
    let artDirectory = root.appendingPathComponent("Resources/Art", isDirectory: true)
    let audioDirectory = root.appendingPathComponent("Resources/Audio", isDirectory: true)
    let manifestURL = sourceDirectory.appendingPathComponent("manifest.json")
    let manifest = try JSONDecoder().decode(ArtManifest.self, from: Data(contentsOf: manifestURL))
    try require(manifest.schemaVersion == 1, "unsupported art manifest schema")
    try require(manifest.assets.count == 26, "art manifest must contain all 26 ImageGen source groups")
    try require(Set(manifest.assets.map(\.id)).count == manifest.assets.count, "art manifest contains duplicate IDs")

    var claimedRuntime = Set<String>()
    for asset in manifest.assets {
        try require(!asset.taxonomy.isEmpty, "\(asset.id) generation classification is incomplete")
        try require(asset.mode == "built-in ImageGen", "\(asset.id) has an unexpected generation mode")
        try require(asset.approval == "approved", "\(asset.id) is not approved")
        let reviewKeys = Set(asset.review.keys)
        try require(reviewKeys.contains("alpha"), "\(asset.id) lacks alpha review")
        try require(reviewKeys.contains("minimumSize"), "\(asset.id) lacks minimum-size review")
        try require(reviewKeys.contains("originality"), "\(asset.id) lacks originality review")
        try require(reviewKeys.contains("palette"), "\(asset.id) lacks palette review")
        try require(reviewKeys.contains("silhouette") || reviewKeys.contains("silhouetteOrComposition"), "\(asset.id) lacks silhouette/composition review")
        try require(reviewKeys.contains("text") || reviewKeys.contains("textAndWatermark"), "\(asset.id) lacks text/watermark review")
        try require(asset.review.values.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }, "\(asset.id) has an empty review result")
        try require(FileManager.default.fileExists(atPath: sourceDirectory.appendingPathComponent(asset.source).path), "\(asset.id) source is missing")
        if let promptFile = asset.promptFile {
            let promptURL = sourceDirectory.appendingPathComponent(promptFile)
            try require(FileManager.default.fileExists(atPath: promptURL.path), "\(asset.id) prompt file is missing")
            let prompt = try String(contentsOf: promptURL, encoding: .utf8)
            try require(prompt.count > 200, "\(asset.id) prompt is incomplete")
        } else {
            try require((asset.prompt?.count ?? 0) > 200, "\(asset.id) embedded prompt is incomplete")
        }
        if let cleanedSource = asset.cleanedSource {
            let url = sourceDirectory.appendingPathComponent(cleanedSource).standardizedFileURL
            try require(FileManager.default.fileExists(atPath: url.path), "\(asset.id) cleaned source is missing")
            claimedRuntime.insert(url.lastPathComponent)
        }
        for runtime in asset.runtimeFiles ?? [] {
            let url = sourceDirectory.appendingPathComponent(runtime).standardizedFileURL
            try require(FileManager.default.fileExists(atPath: url.path), "\(asset.id) runtime output \(url.lastPathComponent) is missing")
            claimedRuntime.insert(url.lastPathComponent)
        }
        for frame in asset.runtimeFrames ?? [] {
            let url = artDirectory.appendingPathComponent(frame)
            try require(FileManager.default.fileExists(atPath: url.path), "\(asset.id) runtime frame \(frame) is missing")
            claimedRuntime.insert(frame)
        }
    }

    let artFiles = try FileManager.default.contentsOfDirectory(at: artDirectory, includingPropertiesForKeys: [.fileSizeKey])
    let pngFiles = artFiles.filter { $0.pathExtension.lowercased() == "png" }
    try require(Set(pngFiles.map(\.lastPathComponent)) == claimedRuntime, "manifest/runtime PNG coverage differs")
    let opaqueIllustrationPrefixes = ["sector-", "opening", "ending", "dmg-background"]
    for url in pngFiles {
        let image = try pngSize(at: url)
        try require(image.width >= 32 && image.height >= 32, "\(url.lastPathComponent) is below minimum production dimensions")
        if !opaqueIllustrationPrefixes.contains(where: { url.lastPathComponent.hasPrefix($0) }) {
            try require(image.hasAlpha, "\(url.lastPathComponent) lacks an alpha channel")
            try require(image.transparentCorners, "\(url.lastPathComponent) has non-transparent corner matte")
        }
    }
    try require(FileManager.default.fileExists(atPath: artDirectory.appendingPathComponent("AppIcon.icns").path), "AppIcon.icns is missing")

    let atlasDirectory = root.appendingPathComponent("Resources/Atlases", isDirectory: true)
    let atlasURLs = try FileManager.default.contentsOfDirectory(at: atlasDirectory, includingPropertiesForKeys: nil).filter { $0.pathExtension == "atlasc" }
    let requiredAtlases = Set(["TetherstrikeGameplay"] + ["frontier-alarm", "shattered-relay", "umbra-gate", "enemy-interior", "furnace-reach", "last-vector"].map { "TetherstrikeSector-\($0)" })
    try require(Set(atlasURLs.map { $0.deletingPathExtension().lastPathComponent }) == requiredAtlases, "compiled texture atlas inventory differs")
    let gameplayExpected = Set(pngFiles.filter {
        let name = $0.lastPathComponent
        return !name.hasPrefix("sector-") && !["opening.png", "ending.png", "dmg-background.png", "app-icon-master.png"].contains(name) && !name.contains("-sheet")
    }.map { $0.deletingPathExtension().lastPathComponent })
    for atlasURL in atlasURLs {
        let names = try atlasTextureNames(at: atlasURL)
        try require(!names.isEmpty, "\(atlasURL.lastPathComponent) contains no textures")
        if atlasURL.lastPathComponent == "TetherstrikeGameplay.atlasc" {
            try require(names == gameplayExpected, "gameplay atlas/source texture coverage differs")
        } else {
            let prefix = atlasURL.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "TetherstrikeSector-", with: "sector-")
            let expected = Set(["far", "middle", "near"].map { "\(prefix)-\($0)" })
            try require(names == expected, "\(atlasURL.lastPathComponent) layer coverage differs")
        }
    }

    let requiredAudio = Set([
        "title-loop", "combat-one", "combat-two", "combat-three", "boss-one", "boss-two", "ending-cue",
        "primary-1", "primary-2", "primary-3", "primary-4", "missile", "bomb", "claw-extend", "claw-capture",
        "pickup-weapon", "pickup-missile", "pickup-bomb", "pickup-shield", "shield-hit", "shield-recharge",
        "explosion", "player-destroyed", "alert", "menu-move", "menu-select",
    ])
    let wavFiles = try FileManager.default.contentsOfDirectory(at: audioDirectory, includingPropertiesForKeys: nil).filter { $0.pathExtension == "wav" }
    try require(Set(wavFiles.map { $0.deletingPathExtension().lastPathComponent }) == requiredAudio, "audio inventory differs from the 26-cue release contract")
    for url in wavFiles {
        let file = try AVAudioFile(forReading: url)
        let format = file.fileFormat
        let duration = Double(file.length) / format.sampleRate
        try require(abs(format.sampleRate - 44_100) < 0.1, "\(url.lastPathComponent) is not 44.1 kHz")
        try require(format.channelCount == 2, "\(url.lastPathComponent) is not stereo")
        try require(duration >= 0.05, "\(url.lastPathComponent) is empty")
        let isMusic = ["title-loop", "combat-", "boss-", "ending-cue"].contains { url.deletingPathExtension().lastPathComponent.hasPrefix($0) }
        if isMusic { try require(duration >= 8, "\(url.lastPathComponent) is too short for a score cue") }
    }

    let iconset = root.appendingPathComponent("Resources/AppIcon.iconset", isDirectory: true)
    let iconPNGs = try FileManager.default.contentsOfDirectory(at: iconset, includingPropertiesForKeys: nil).filter { $0.pathExtension == "png" }
    try require(iconPNGs.count == 10, "AppIcon.iconset must contain ten standard renditions")
    let atlasFiles = atlasURLs.flatMap { atlasURL -> [URL] in
        guard let enumerator = FileManager.default.enumerator(at: atlasURL, includingPropertiesForKeys: [.fileSizeKey]) else { return [] }
        return enumerator.compactMap { $0 as? URL }.filter { !$0.hasDirectoryPath }
    }
    let runtimeBytes = try (pngFiles + wavFiles + atlasFiles + [artDirectory.appendingPathComponent("AppIcon.icns")]).reduce(Int64(0)) { total, url in
        total + (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize.map(Int64.init) ?? 0)
    }
    try require(runtimeBytes < 300 * 1_024 * 1_024, "runtime art/audio exceeds the 300 MB distribution target")
    try require(!(pngFiles + wavFiles).contains { $0.lastPathComponent.lowercased().contains("galactix") }, "release resources contain a prohibited legacy name")

    print(String(format: "PASS: %d approved ImageGen groups, %d runtime PNGs, %d Retina atlases, %d original audio cues, %.1f MB total", manifest.assets.count, pngFiles.count, atlasURLs.count, wavFiles.count, Double(runtimeBytes) / 1_048_576))
}

do {
    try runResourceChecks()
} catch {
    fputs("FAIL: \(error)\n", stderr)
    exit(1)
}
