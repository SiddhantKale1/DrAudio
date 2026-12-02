import Foundation
import SwiftUI

enum TrackType: String, Codable, CaseIterable, Identifiable {
    case voice = "Voice / Mic"
    case guitar = "Guitar / Bass"
    case instrument = "Virtual Instrument"
    case drumMachine = "Drum Machine"
    case sampler = "Sampler"
    case looper = "Looper"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .voice: return "mic.fill"
        case .guitar: return "guitars.fill"
        case .instrument: return "pianokeys"
        case .drumMachine: return "square.grid.4x3.fill"
        case .sampler: return "waveform.badge.magnifyingglass"
        case .looper: return "square.grid.2x2.fill"
        }
    }
}

enum MusicalKey: String, Codable, CaseIterable, Identifiable {
    case c = "C", cSharp = "C#", d = "D", dSharp = "D#"
    case e = "E", f = "F", fSharp = "F#", g = "G"
    case gSharp = "G#", a = "A", aSharp = "A#", b = "B"

    var id: String { rawValue }
    var semitoneIndex: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }
}

enum MusicalScale: String, Codable, CaseIterable, Identifiable {
    case chromatic = "Chromatic"
    case major = "Major"
    case minor = "Minor"
    case pentatonicMajor = "Pentatonic Maj"
    case pentatonicMinor = "Pentatonic Min"
    case dorian = "Dorian"

    var id: String { rawValue }
    var dspIndex: Int32 {
        Int32(Self.allCases.firstIndex(of: self) ?? 0)
    }
}

enum AutoPitchPresetModel: String, Codable, CaseIterable, Identifiable {
    case classic = "Classic"
    case modernRap = "Modern Rap"
    case robot = "Robot"
    case bigHarmony = "Big Harmony"
    case duet = "Duet"

    var id: String { rawValue }
    var dspIndex: Int32 {
        Int32(Self.allCases.firstIndex(of: self) ?? 0)
    }
}

struct AutoPitchSettings: Codable, Equatable, Hashable {
    var enabled: Bool = false
    var rootKey: MusicalKey = .c
    var scale: MusicalScale = .major
    var retuneSpeedMs: Float = 25.0
    var humanize: Float = 0.15
    var correctionAmount: Float = 1.0
    var formantSemitones: Float = 0.0
    var mix: Float = 1.0
    var preset: AutoPitchPresetModel = .classic
}

struct TrackFXSettings: Codable, Equatable, Hashable {
    var eqEnabled: Bool = false
    var eqLowDb: Float = 0
    var eqMidDb: Float = 0
    var eqHighDb: Float = 0

    var compressorEnabled: Bool = false
    var compThresholdDb: Float = -18
    var compRatio: Float = 4
    var compAttackMs: Float = 10
    var compReleaseMs: Float = 100
    var compMakeupDb: Float = 0

    var deEsserEnabled: Bool = false
    var deEsserFreqHz: Float = 6500
    var deEsserIntensity: Float = 0.5

    var gateEnabled: Bool = false
    var gateThresholdDb: Float = -45

    var reverbEnabled: Bool = false
    var reverbRoomSize: Float = 0.5
    var reverbDamping: Float = 0.45
    var reverbWet: Float = 0.25

    var delayEnabled: Bool = false
    var delayMs: Float = 320
    var delayFeedback: Float = 0.35
    var delayWet: Float = 0.22

    var chorusEnabled: Bool = false
    var chorusRateHz: Float = 1.2
    var chorusDepth: Float = 0.45
    var chorusWet: Float = 0.28

    var ampEnabled: Bool = false
    var ampDrive: Float = 0.45
    var ampTone: Float = 0.55
    var ampLevel: Float = 0.8

    var limiterEnabled: Bool = true
    var limiterCeilingDb: Float = -0.3
}

struct TakeClip: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var relativeAudioPath: String
    var durationSeconds: Double
    var isCompSelected: Bool = true
}

struct AudioClip: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var relativeAudioPath: String
    var startTimeSec: Double = 0.0
    var sourceOffsetSec: Double = 0.0
    var durationSec: Double = 4.0
    var fadeInSec: Double = 0.01
    var fadeOutSec: Double = 0.01
    var gain: Float = 1.0
    var pitchSemitones: Float = 0.0
    var playbackRate: Float = 1.0
    var takes: [TakeClip] = []
}

struct MidiNoteModel: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var midiNote: Int
    var startBeat: Double
    var durationBeats: Double
    var velocity: Int = 100
}

struct MidiClip: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var startBeat: Double = 0.0
    var durationBeats: Double = 8.0
    var presetId: Int = 0
    var notes: [MidiNoteModel] = []
}

struct DrumPattern: Codable, Equatable, Hashable {
    var kitId: String = "trap_808"
    var stepCount: Int = 16
    var swing: Double = 0.0
    // 5 lanes: Kick, Snare, ClosedHat, OpenHat, 808 -> 16 bool steps
    var steps: [[Bool]] = Array(repeating: Array(repeating: false, count: 16), count: 5)
}

struct SamplerSettings: Codable, Equatable, Hashable {
    var relativeSamplePath: String? = nil
    var sampleName: String = "Drop or Record Sample"
    var trimStartNorm: Double = 0.0
    var trimEndNorm: Double = 1.0
    var attackSec: Double = 0.01
    var releaseSec: Double = 0.25
    var pitchSemitones: Int = 0
    var slice16Mode: Bool = false
}

struct AutomationKeyframe: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var timeSec: Double
    var volume: Float
}

struct StudioTrack: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var name: String
    var type: TrackType
    var colorHex: String
    var volume: Float = 0.85
    var pan: Float = 0.0
    var isMuted: Bool = false
    var isSolo: Bool = false
    var isArmed: Bool = false
    var isMonitoring: Bool = false
    var autoPitch: AutoPitchSettings = AutoPitchSettings()
    var fx: TrackFXSettings = TrackFXSettings()
    var audioClips: [AudioClip] = []
    var midiClips: [MidiClip] = []
    var drumPattern: DrumPattern = DrumPattern()
    var sampler: SamplerSettings = SamplerSettings()
    var volumeAutomation: [AutomationKeyframe] = []
}

enum MasteringPresetModel: String, Codable, CaseIterable, Identifiable {
    case universal = "Universal"
    case fire = "Fire"
    case clarity = "Clarity"
    case tape = "Tape"
    case natural = "Natural"
    case spatial = "Spatial"
    case cinematic = "Cinematic"
    case punch = "Punch"

    var id: String { rawValue }
    var dspIndex: Int32 {
        Int32(Self.allCases.firstIndex(of: self) ?? 0)
    }
}

struct MasteringSettings: Codable, Equatable, Hashable {
    var preset: MasteringPresetModel = .universal
    var intensity: Int = 5 // 0..10
    var eqLowDb: Float = 0
    var eqMidDb: Float = 0
    var eqHighDb: Float = 0
}

struct StudioProject: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var title: String
    var bpm: Double = 120.0
    var key: MusicalKey = .c
    var scale: MusicalScale = .minor
    var timeSignatureNumerator: Int = 4
    var timeSignatureDenominator: Int = 4
    var loopEnabled: Bool = false
    var loopStartBeat: Double = 0.0
    var loopEndBeat: Double = 8.0
    var tracks: [StudioTrack] = []
    var mastering: MasteringSettings = MasteringSettings()
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
}
