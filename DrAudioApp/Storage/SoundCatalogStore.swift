import Foundation

@MainActor
final class SoundCatalogStore: ObservableObject {
    @Published var kits: [DrumKitItem] = []
    @Published var sounds: [SoundItem] = []
    @Published var looperPacks: [LooperPackItem] = []

    init() {
        loadBundledCatalog()
    }

    func loadBundledCatalog() {
        guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json", subdirectory: "sounds")
                ?? Bundle.main.url(forResource: "catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(SoundsCatalog.self, from: data) else {
            return
        }
        self.kits = catalog.kits
        self.sounds = catalog.sounds
        self.looperPacks = catalog.looperPacks
    }

    func bundleURL(for relativePath: String) -> URL? {
        let clean = relativePath.replacingOccurrences(of: "bundle://", with: "")
        if let resURL = Bundle.main.resourceURL?.appendingPathComponent(clean),
           FileManager.default.fileExists(atPath: resURL.path) {
            return resURL
        }
        return nil
    }

    /// Palette: local BPM + Key compatibility matcher
    func paletteRecommendations(for project: StudioProject) -> [SoundItem] {
        sounds.sorted { a, b in
            let scoreA = compatibilityScore(sound: a, project: project)
            let scoreB = compatibilityScore(sound: b, project: project)
            return scoreA > scoreB
        }
    }

    private func compatibilityScore(sound: SoundItem, project: StudioProject) -> Int {
        var score = 0
        let bpmDiff = abs(Double(sound.bpm) - project.bpm)
        if bpmDiff < 4 { score += 50 }
        else if bpmDiff < 15 { score += 25 }
        else if abs(Double(sound.bpm) * 2 - project.bpm) < 8 || abs(Double(sound.bpm) / 2 - project.bpm) < 8 { score += 20 }

        if sound.key.lowercased().hasPrefix(project.key.rawValue.lowercased()) {
            score += 40
        }
        return score
    }
}
