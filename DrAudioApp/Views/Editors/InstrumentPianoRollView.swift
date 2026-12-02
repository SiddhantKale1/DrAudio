import SwiftUI

struct InstrumentPianoRollView: View {
    @EnvironmentObject var audioEngine: AudioEngineManager
    @Binding var track: StudioTrack
    let projectBpm: Double
    @Environment(\.dismiss) var dismiss

    @State private var selectedPreset: Int = 0
    @State private var octave: Int = 4
    @State private var scaleLock: Bool = false

    private let presets = ["Grand Keys", "Warm Pad", "Pluck Lead", "Sub 808", "Reese Bass", "Electric Piano"]

    private var activeClipIndex: Int {
        if track.midiClips.isEmpty {
            track.midiClips.append(MidiClip(name: "MIDI Pattern", startBeat: 0, durationBeats: 8, presetId: selectedPreset))
        }
        return 0
    }

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            VStack(spacing: 12) {
                // Preset & Quantize bar
                HStack {
                    Picker("Instrument", selection: $selectedPreset) {
                        ForEach(0..<presets.count, id: \.self) { idx in
                            Text(presets[idx]).tag(idx)
                        }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: selectedPreset) { _, newVal in
                        if track.midiClips.indices.contains(0) {
                            track.midiClips[0].presetId = newVal
                        }
                    }

                    Spacer()

                    Button("Quantize 1/16") {
                        quantizeNotes(subdiv: 0.25)
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(DrAudioTheme.indigo)
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                }
                .padding(.horizontal)

                // Piano Roll Grid (16 steps x 12 pitches)
                ScrollView([.horizontal, .vertical]) {
                    VStack(spacing: 2) {
                        ForEach((0..<12).reversed(), id: \.self) { semitone in
                            let midi = octave * 12 + semitone
                            HStack(spacing: 2) {
                                Text(AudioEngineManager.midiNoteLabel(midi))
                                    .font(.system(size: 10, design: .monospaced))
                                    .frame(width: 34)
                                    .foregroundColor(DrAudioTheme.textSecondary)

                                ForEach(0..<16, id: \.self) { step in
                                    let beat = Double(step) * 0.5
                                    let hasNote = hasNoteAt(midi: midi, beat: beat)
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(hasNote ? DrAudioTheme.playGreen : (step % 4 == 0 ? DrAudioTheme.panel : DrAudioTheme.surface))
                                        .frame(width: 30, height: 22)
                                        .onTapGesture {
                                            toggleNote(midi: midi, beat: beat)
                                            audioEngine.synthNoteOn(midiNote: midi, velocity: 0.85, presetId: selectedPreset)
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                                audioEngine.synthNoteOff(midiNote: midi)
                                            }
                                        }
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                }

                // Playable Keyboard
                VStack(spacing: 8) {
                    HStack {
                        Button("- Oct") { octave = max(1, octave - 1) }
                        Text("Octave \(octave)")
                            .font(.system(.caption, design: .monospaced))
                        Button("+ Oct") { octave = min(7, octave + 1) }
                        Spacer()
                        Toggle("Scale Lock", isOn: $scaleLock)
                            .labelsHidden()
                        Text("Scale Lock")
                            .font(.caption)
                            .foregroundColor(DrAudioTheme.textSecondary)
                    }
                    .padding(.horizontal)

                    HStack(spacing: 4) {
                        ForEach(0..<12, id: \.self) { semi in
                            let midi = octave * 12 + semi
                            let isSharp = [1, 3, 6, 8, 10].contains(semi)
                            Button {
                                audioEngine.synthNoteOn(midiNote: midi, velocity: 0.9, presetId: selectedPreset)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                    audioEngine.synthNoteOff(midiNote: midi)
                                }
                            } label: {
                                Text(AudioEngineManager.midiNoteLabel(midi))
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .frame(maxWidth: .infinity, minHeight: 74)
                                    .background(isSharp ? DrAudioTheme.panel : Color.white.opacity(0.92))
                                    .foregroundColor(isSharp ? .white : .black)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.vertical, 8)
                .background(DrAudioTheme.surface)
            }
        }
        .navigationTitle("Instrument & Piano Roll")
        .onAppear {
            selectedPreset = track.midiClips.first?.presetId ?? 0
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }

    private func hasNoteAt(midi: Int, beat: Double) -> Bool {
        guard let clip = track.midiClips.first else { return false }
        return clip.notes.contains { $0.midiNote == midi && abs($0.startBeat - beat) < 0.1 }
    }

    private func toggleNote(midi: Int, beat: Double) {
        let idx = activeClipIndex
        if let existing = track.midiClips[idx].notes.firstIndex(where: { $0.midiNote == midi && abs($0.startBeat - beat) < 0.1 }) {
            track.midiClips[idx].notes.remove(at: existing)
        } else {
            track.midiClips[idx].notes.append(MidiNoteModel(midiNote: midi, startBeat: beat, durationBeats: 0.5, velocity: 100))
        }
    }

    private func quantizeNotes(subdiv: Double) {
        guard track.midiClips.indices.contains(0) else { return }
        for i in track.midiClips[0].notes.indices {
            let b = track.midiClips[0].notes[i].startBeat
            track.midiClips[0].notes[i].startBeat = (b / subdiv).rounded() * subdiv
        }
    }
}
