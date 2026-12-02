import Foundation

enum LocalGenerators {
    struct NamedFXPreset: Identifiable {
        let id: String
        let name: String
        let subtitle: String
        let category: String
        let fx: TrackFXSettings
        let autoPitch: AutoPitchSettings?
    }

    static let vocalPresets: [NamedFXPreset] = [
        NamedFXPreset(
            id: "clean_studio",
            name: "Clean Studio",
            subtitle: "Natural clean vocals",
            category: "Vocal",
            fx: {
                var f = TrackFXSettings()
                f.gateEnabled = true; f.gateThresholdDb = -48
                f.eqEnabled = true; f.eqLowDb = -2; f.eqMidDb = 1.5; f.eqHighDb = 2.5
                f.compressorEnabled = true; f.compThresholdDb = -18; f.compRatio = 3.5; f.compMakeupDb = 2.5
                f.deEsserEnabled = true; f.deEsserIntensity = 0.45
                f.reverbEnabled = true; f.reverbWet = 0.12
                return f
            }(),
            autoPitch: nil
        ),
        NamedFXPreset(
            id: "rap_vocal",
            name: "Rap Vocal",
            subtitle: "Punchy and upfront",
            category: "Vocal",
            fx: {
                var f = TrackFXSettings()
                f.gateEnabled = true; f.gateThresholdDb = -44
                f.eqEnabled = true; f.eqLowDb = -3; f.eqMidDb = 3.0; f.eqHighDb = 3.5
                f.compressorEnabled = true; f.compThresholdDb = -14; f.compRatio = 6.0; f.compMakeupDb = 4.0
                f.deEsserEnabled = true; f.deEsserIntensity = 0.6
                f.reverbEnabled = true; f.reverbWet = 0.08
                return f
            }(),
            autoPitch: nil
        ),
        NamedFXPreset(
            id: "trap_autotune",
            name: "Trap AutoTune",
            subtitle: "Strong modern tuning",
            category: "Creative FX",
            fx: {
                var f = TrackFXSettings()
                f.eqEnabled = true; f.eqLowDb = -2.5; f.eqMidDb = 2.0; f.eqHighDb = 4.0
                f.compressorEnabled = true; f.compThresholdDb = -16; f.compRatio = 5.0; f.compMakeupDb = 3.5
                f.reverbEnabled = true; f.reverbWet = 0.25
                f.delayEnabled = true; f.delayMs = 310; f.delayFeedback = 0.35; f.delayWet = 0.2
                return f
            }(),
            autoPitch: {
                var a = AutoPitchSettings()
                a.enabled = true; a.preset = .modernRap; a.retuneSpeedMs = 6; a.humanize = 0.05
                return a
            }()
        ),
        NamedFXPreset(
            id: "dreamy",
            name: "Dreamy",
            subtitle: "Soft reverb & space delay",
            category: "Reverb",
            fx: {
                var f = TrackFXSettings()
                f.eqEnabled = true; f.eqLowDb = -1; f.eqHighDb = 2.0
                f.reverbEnabled = true; f.reverbRoomSize = 0.85; f.reverbDamping = 0.35; f.reverbWet = 0.45
                f.delayEnabled = true; f.delayMs = 420; f.delayFeedback = 0.45; f.delayWet = 0.28
                f.chorusEnabled = true; f.chorusWet = 0.25
                return f
            }(),
            autoPitch: nil
        ),
        NamedFXPreset(
            id: "telephone",
            name: "Telephone",
            subtitle: "Narrow-band lo-fi phone",
            category: "Distortion",
            fx: {
                var f = TrackFXSettings()
                f.eqEnabled = true; f.eqLowDb = -10; f.eqMidDb = 6.0; f.eqHighDb = -9.0
                f.ampEnabled = true; f.ampDrive = 0.45; f.ampTone = 0.35; f.ampLevel = 0.85
                f.compressorEnabled = true; f.compThresholdDb = -14; f.compRatio = 6.0; f.compMakeupDb = 3.0
                return f
            }(),
            autoPitch: nil
        ),
        NamedFXPreset(
            id: "deep_voice",
            name: "Deep Voice",
            subtitle: "Lower vocal formant",
            category: "Creative FX",
            fx: {
                var f = TrackFXSettings()
                f.eqEnabled = true; f.eqLowDb = 4.0; f.eqMidDb = 1.0; f.eqHighDb = -2.0
                f.compressorEnabled = true; f.compThresholdDb = -16; f.compRatio = 4.0; f.compMakeupDb = 2.0
                return f
            }(),
            autoPitch: {
                var a = AutoPitchSettings()
                a.enabled = true; a.preset = .classic; a.formantSemitones = -5.0; a.retuneSpeedMs = 30
                return a
            }()
        ),
        NamedFXPreset(
            id: "pop_vocal",
            name: "Pop Vocal",
            subtitle: "Bright & polished",
            category: "Vocal",
            fx: {
                var f = TrackFXSettings()
                f.gateEnabled = true; f.gateThresholdDb = -46
                f.eqEnabled = true; f.eqLowDb = -2.0; f.eqMidDb = 1.5; f.eqHighDb = 4.5
                f.compressorEnabled = true; f.compThresholdDb = -17; f.compRatio = 4.2; f.compMakeupDb = 3.5
                f.deEsserEnabled = true; f.deEsserIntensity = 0.55
                f.reverbEnabled = true; f.reverbWet = 0.18
                return f
            }(),
            autoPitch: {
                var a = AutoPitchSettings()
                a.enabled = true; a.preset = .classic; a.retuneSpeedMs = 28; a.humanize = 0.25
                return a
            }()
        )
    ]

    /// Local Smart FX Preset Generator: maps natural text prompts to curated TrackFXSettings
    static func generateFXPreset(from prompt: String) -> (name: String, fx: TrackFXSettings, autoPitch: AutoPitchSettings?) {
        let p = prompt.lowercased()
        var fx = TrackFXSettings()
        var ap: AutoPitchSettings? = nil

        if p.contains("vocal") || p.contains("rap") || p.contains("sing") || p.contains("voice") {
            fx.gateEnabled = true
            fx.gateThresholdDb = -46
            fx.eqEnabled = true
            fx.eqLowDb = -2.5
            fx.eqMidDb = 2.0
            fx.eqHighDb = 3.5
            fx.compressorEnabled = true
            fx.compThresholdDb = -16
            fx.compRatio = 4.5
            fx.compMakeupDb = 3.0
            fx.reverbEnabled = true
            fx.reverbWet = p.contains("dry") ? 0.08 : 0.24
            fx.delayEnabled = p.contains("space") || p.contains("trap") || p.contains("echo")
            fx.delayWet = 0.22
            if p.contains("trap") || p.contains("auto") || p.contains("modern") {
                var a = AutoPitchSettings()
                a.enabled = true
                a.preset = .modernRap
                a.retuneSpeedMs = 8
                ap = a
            }
        }

        if p.contains("lofi") || p.contains("lo-fi") || p.contains("warm") || p.contains("vintage") {
            fx.eqEnabled = true
            fx.eqLowDb = 2.5
            fx.eqMidDb = 0.5
            fx.eqHighDb = -4.5
            fx.chorusEnabled = true
            fx.chorusWet = 0.22
            fx.ampEnabled = true
            fx.ampDrive = 0.22
            fx.ampTone = 0.35
        }

        if p.contains("rock") || p.contains("guitar") || p.contains("crunch") || p.contains("metal") {
            fx.gateEnabled = true
            fx.ampEnabled = true
            fx.ampDrive = p.contains("metal") ? 0.85 : 0.55
            fx.ampTone = 0.65
            fx.eqEnabled = true
            fx.eqLowDb = 1.5
            fx.eqMidDb = 2.5
            fx.eqHighDb = 1.8
            fx.reverbEnabled = true
            fx.reverbWet = 0.18
        }

        if p.contains("space") || p.contains("ambient") || p.contains("dream") {
            fx.reverbEnabled = true
            fx.reverbRoomSize = 0.85
            fx.reverbWet = 0.45
            fx.delayEnabled = true
            fx.delayMs = 420
            fx.delayFeedback = 0.48
            fx.delayWet = 0.30
            fx.chorusEnabled = true
            fx.chorusWet = 0.30
        }

        let label = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        return (label.isEmpty ? "Custom Chain" : label, fx, ap)
    }

    enum SongStarterGenre: String, CaseIterable, Identifiable {
        case trap = "Trap"
        case lofi = "Lo-Fi"
        case pop = "Pop"
        case house = "House"

        var id: String { rawValue }
    }

    /// Local SongStarter: procedural 4-bar chord progression + bassline + melody + drum pattern
    static func generateStarterProject(
        genre: SongStarterGenre,
        key: MusicalKey,
        moodPrompt: String = ""
    ) -> StudioProject {
        let isMinor = genre == .trap || genre == .lofi || moodPrompt.lowercased().contains("dark") || moodPrompt.lowercased().contains("sad")
        let bpm: Double
        switch genre {
        case .trap: bpm = 132
        case .lofi: bpm = 88
        case .pop: bpm = 114
        case .house: bpm = 124
        }

        let scaleIntervals = isMinor ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11]
        let rootMidi = 60 + key.semitoneIndex
        let degrees = isMinor ? [0, 5, 3, 4] : [0, 4, 5, 3] // i-VI-iv-v or I-V-vi-IV

        var chordNotes: [MidiNoteModel] = []
        var bassNotes: [MidiNoteModel] = []
        var melodyNotes: [MidiNoteModel] = []

        for (bar, deg) in degrees.enumerated() {
            let start = Double(bar) * 4.0
            let triad = [0, 2, 4].map { offset in
                let idx = (deg + offset) % scaleIntervals.count
                let oct = (deg + offset) / scaleIntervals.count
                return rootMidi + scaleIntervals[idx] + oct * 12
            }
            for n in triad {
                chordNotes.append(MidiNoteModel(midiNote: n, startBeat: start, durationBeats: 3.75, velocity: 85))
            }
            let bassRoot = rootMidi - 24 + scaleIntervals[deg % scaleIntervals.count]
            bassNotes.append(MidiNoteModel(midiNote: bassRoot, startBeat: start, durationBeats: 1.5, velocity: 108))
            bassNotes.append(MidiNoteModel(midiNote: bassRoot, startBeat: start + 2.5, durationBeats: 1.25, velocity: 96))

            // Melody motif
            let mel1 = triad[0] + 12
            let mel2 = triad[2] + 12
            melodyNotes.append(MidiNoteModel(midiNote: mel1, startBeat: start + 0.5, durationBeats: 1.0, velocity: 95))
            melodyNotes.append(MidiNoteModel(midiNote: mel2, startBeat: start + 2.0, durationBeats: 1.5, velocity: 90))
        }

        var drumPattern = DrumPattern()
        switch genre {
        case .trap:
            drumPattern.kitId = "trap_808"
            for i in [0, 6, 10] { drumPattern.steps[0][i] = true }
            for i in [4, 12] { drumPattern.steps[1][i] = true }
            for i in [0, 2, 4, 6, 8, 9, 10, 12, 14] { drumPattern.steps[2][i] = true }
            for i in [0, 10] { drumPattern.steps[4][i] = true }
        case .lofi:
            drumPattern.kitId = "lofi_boom"
            drumPattern.swing = 0.2
            for i in [0, 7, 10] { drumPattern.steps[0][i] = true }
            for i in [4, 12] { drumPattern.steps[1][i] = true }
            for i in stride(from: 0, to: 16, by: 2) { drumPattern.steps[2][i] = true }
        case .house:
            drumPattern.kitId = "house_club"
            for i in [0, 4, 8, 12] { drumPattern.steps[0][i] = true }
            for i in [4, 12] { drumPattern.steps[1][i] = true }
            for i in [2, 6, 10, 14] { drumPattern.steps[3][i] = true }
        case .pop:
            drumPattern.kitId = "trap_808"
            for i in [0, 8, 10] { drumPattern.steps[0][i] = true }
            for i in [4, 12] { drumPattern.steps[1][i] = true }
            for i in stride(from: 0, to: 16, by: 2) { drumPattern.steps[2][i] = true }
        }

        let drumsTrack = StudioTrack(
            name: "\(genre.rawValue) Drums",
            type: .drumMachine,
            colorHex: DrAudioTheme.trackColors[1],
            drumPattern: drumPattern
        )
        let chordsTrack = StudioTrack(
            name: "Chords",
            type: .instrument,
            colorHex: DrAudioTheme.trackColors[4],
            midiClips: [MidiClip(name: "Chords", startBeat: 0, durationBeats: 16, presetId: isMinor ? 1 : 5, notes: chordNotes)]
        )
        let bassTrack = StudioTrack(
            name: "Bass / 808",
            type: .instrument,
            colorHex: DrAudioTheme.trackColors[0],
            midiClips: [MidiClip(name: "Bassline", startBeat: 0, durationBeats: 16, presetId: 3, notes: bassNotes)]
        )
        let leadTrack = StudioTrack(
            name: "Lead Melody",
            type: .instrument,
            colorHex: DrAudioTheme.trackColors[3],
            midiClips: [MidiClip(name: "Hook", startBeat: 0, durationBeats: 16, presetId: 2, notes: melodyNotes)]
        )

        return StudioProject(
            title: "\(genre.rawValue) Starter in \(key.rawValue)",
            bpm: bpm,
            key: key,
            scale: isMinor ? .minor : .major,
            loopEnabled: true,
            loopStartBeat: 0,
            loopEndBeat: 16,
            tracks: [drumsTrack, chordsTrack, bassTrack, leadTrack]
        )
    }
}
