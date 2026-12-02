import Foundation

struct SoundItem: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let category: String
    let bpm: Int
    let key: String
    let file: String
    let durationSec: Double
}

struct DrumKitItem: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let samples: [String: String]
}

struct LooperPadItem: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let column: String
    let row: Int
    let col: Int
    let file: String
}

struct LooperPackItem: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let bpm: Int
    let key: String
    let pads: [LooperPadItem]
}

struct SoundsCatalog: Codable {
    let kits: [DrumKitItem]
    let sounds: [SoundItem]
    let looperPacks: [LooperPackItem]
}
