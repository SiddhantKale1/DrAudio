import SwiftUI

struct FXRackEditorView: View {
    @EnvironmentObject var audioEngine: AudioEngineManager
    @Binding var fx: TrackFXSettings
    @Binding var autoPitch: AutoPitchSettings
    var onPreviewTrack: (() -> Void)? = nil
    var onApplyChanges: (() -> Void)? = nil
    @Environment(\.dismiss) var dismiss

    @State private var smartPrompt: String = ""
    @State private var activePresetLabel: String = ""
    @State private var savedABConfig: TrackFXSettings? = nil

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    if let onPreviewTrack {
                        HStack(spacing: 10) {
                            Button {
                                if audioEngine.isPlaying {
                                    audioEngine.stopPlayback()
                                } else {
                                    onApplyChanges?()
                                    onPreviewTrack()
                                }
                            } label: {
                                Label(audioEngine.isPlaying ? "Stop Preview" : "Preview Track with FX", systemImage: audioEngine.isPlaying ? "stop.fill" : "play.fill")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(audioEngine.isPlaying ? DrAudioTheme.recordRed : DrAudioTheme.playGreen)
                                    .foregroundColor(.black)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                    // Signal Chain Overview Strip
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            chainNode("Gate", active: fx.gateEnabled)
                            arrow
                            chainNode("Amp", active: fx.ampEnabled)
                            arrow
                            chainNode("EQ", active: fx.eqEnabled)
                            arrow
                            chainNode("Comp", active: fx.compressorEnabled)
                            arrow
                            chainNode("De-Ess", active: fx.deEsserEnabled)
                            arrow
                            chainNode("Chorus", active: fx.chorusEnabled)
                            arrow
                            chainNode("Delay", active: fx.delayEnabled)
                            arrow
                            chainNode("Reverb", active: fx.reverbEnabled)
                            arrow
                            chainNode("Limit", active: fx.limiterEnabled)
                        }
                        .padding(.horizontal, 4)
                    }
                    .padding(10)
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    // Curated Vocal FX Presets Library
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("VOCAL & CREATIVE FX PRESETS")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(DrAudioTheme.textSecondary)
                            Spacer()
                            Button("A/B Swap") {
                                if let saved = savedABConfig {
                                    savedABConfig = fx
                                    fx = saved
                                } else {
                                    savedABConfig = fx
                                    fx = TrackFXSettings()
                                }
                            }
                            .font(.caption.bold())
                            .foregroundColor(DrAudioTheme.muteCyan)

                            Button("Reset") {
                                fx = TrackFXSettings()
                                activePresetLabel = "Reset all FX"
                            }
                            .font(.caption.bold())
                            .foregroundColor(DrAudioTheme.amber)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(LocalGenerators.vocalPresets) { preset in
                                    Button {
                                        savedABConfig = fx
                                        fx = preset.fx
                                        if let ap = preset.autoPitch { autoPitch = ap }
                                        activePresetLabel = "Preset: \(preset.name) — \(preset.subtitle)"
                                    } label: {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(preset.name).font(.caption.bold())
                                            Text(preset.subtitle).font(.system(size: 9)).opacity(0.75)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(DrAudioTheme.panel)
                                        .foregroundColor(DrAudioTheme.textPrimary)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(DrAudioTheme.border))
                                    }
                                }
                            }
                        }
                    }

                    // Smart Local FX Prompt Generator
                    VStack(alignment: .leading, spacing: 8) {
                        Text("SMART FX PROMPT BUILDER")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(DrAudioTheme.indigo)
                        HStack {
                            TextField("e.g. warm lofi vocal, crunchy rock guitar", text: $smartPrompt)
                                .padding(10)
                                .background(DrAudioTheme.panel)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            Button("Build") {
                                let res = LocalGenerators.generateFXPreset(from: smartPrompt)
                                fx = res.fx
                                if let ap = res.autoPitch { autoPitch = ap }
                                activePresetLabel = "Loaded: \(res.name)"
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(DrAudioTheme.indigo)
                        }
                        if !activePresetLabel.isEmpty {
                            Text(activePresetLabel)
                                .font(.caption.monospaced())
                                .foregroundColor(DrAudioTheme.playGreen)
                        }
                    }
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    fxCard(title: "3-Band EQ", isOn: $fx.eqEnabled) {
                        HStack(spacing: 20) {
                            RotaryKnobView(title: "LOW dB", value: $fx.eqLowDb, range: -12...12, accent: DrAudioTheme.playGreen, formatString: "%+.1f")
                            RotaryKnobView(title: "MID dB", value: $fx.eqMidDb, range: -12...12, accent: DrAudioTheme.indigo, formatString: "%+.1f")
                            RotaryKnobView(title: "HIGH dB", value: $fx.eqHighDb, range: -12...12, accent: DrAudioTheme.amber, formatString: "%+.1f")
                        }
                        .frame(maxWidth: .infinity)
                    }

                    fxCard(title: "Compressor", isOn: $fx.compressorEnabled) {
                        HStack(spacing: 18) {
                            RotaryKnobView(title: "THRESH", value: $fx.compThresholdDb, range: -40...0, accent: DrAudioTheme.amber, formatString: "%.0f")
                            RotaryKnobView(title: "RATIO", value: $fx.compRatio, range: 1...12, accent: DrAudioTheme.indigo, formatString: "%.1f")
                            RotaryKnobView(title: "MAKEUP", value: $fx.compMakeupDb, range: 0...15, accent: DrAudioTheme.playGreen, formatString: "+%.1f")
                        }
                        .frame(maxWidth: .infinity)
                    }

                    fxCard(title: "De-Esser (Sibilance Control)", isOn: $fx.deEsserEnabled) {
                        HStack(spacing: 20) {
                            RotaryKnobView(title: "FREQ Hz", value: $fx.deEsserFreqHz, range: 3500...10000, accent: DrAudioTheme.muteCyan, formatString: "%.0f")
                            RotaryKnobView(title: "INTENSITY", value: $fx.deEsserIntensity, range: 0...1, accent: DrAudioTheme.indigo, formatString: "%.0f%%", displayMultiplier: 100)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    fxCard(title: "Amp & Distortion", isOn: $fx.ampEnabled) {
                        HStack(spacing: 18) {
                            RotaryKnobView(title: "DRIVE", value: $fx.ampDrive, range: 0...1, accent: DrAudioTheme.recordRed, formatString: "%.0f%%", displayMultiplier: 100)
                            RotaryKnobView(title: "TONE", value: $fx.ampTone, range: 0...1, accent: DrAudioTheme.amber, formatString: "%.0f%%", displayMultiplier: 100)
                            RotaryKnobView(title: "LEVEL", value: $fx.ampLevel, range: 0...1.5, accent: DrAudioTheme.playGreen, formatString: "%.2f")
                        }
                        .frame(maxWidth: .infinity)
                    }

                    fxCard(title: "Studio Reverb", isOn: $fx.reverbEnabled) {
                        HStack(spacing: 18) {
                            RotaryKnobView(title: "ROOM", value: $fx.reverbRoomSize, range: 0...1, accent: DrAudioTheme.muteCyan, formatString: "%.0f%%", displayMultiplier: 100)
                            RotaryKnobView(title: "DAMP", value: $fx.reverbDamping, range: 0...1, accent: DrAudioTheme.indigo, formatString: "%.0f%%", displayMultiplier: 100)
                            RotaryKnobView(title: "WET", value: $fx.reverbWet, range: 0...1, accent: DrAudioTheme.playGreen, formatString: "%.0f%%", displayMultiplier: 100)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    fxCard(title: "Stereo Delay", isOn: $fx.delayEnabled) {
                        HStack(spacing: 18) {
                            RotaryKnobView(title: "TIME ms", value: $fx.delayMs, range: 40...1000, accent: DrAudioTheme.muteCyan, formatString: "%.0f")
                            RotaryKnobView(title: "FDBK", value: $fx.delayFeedback, range: 0...0.85, accent: DrAudioTheme.indigo, formatString: "%.0f%%", displayMultiplier: 100)
                            RotaryKnobView(title: "WET", value: $fx.delayWet, range: 0...1, accent: DrAudioTheme.playGreen, formatString: "%.0f%%", displayMultiplier: 100)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    fxCard(title: "Chorus", isOn: $fx.chorusEnabled) {
                        HStack(spacing: 18) {
                            RotaryKnobView(title: "RATE Hz", value: $fx.chorusRateHz, range: 0.2...5, accent: DrAudioTheme.indigo, formatString: "%.1f")
                            RotaryKnobView(title: "DEPTH", value: $fx.chorusDepth, range: 0...1, accent: DrAudioTheme.muteCyan, formatString: "%.0f%%", displayMultiplier: 100)
                            RotaryKnobView(title: "WET", value: $fx.chorusWet, range: 0...1, accent: DrAudioTheme.playGreen, formatString: "%.0f%%", displayMultiplier: 100)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    fxCard(title: "Noise Gate & Limiter", isOn: $fx.gateEnabled) {
                        HStack(spacing: 24) {
                            RotaryKnobView(title: "GATE dB", value: $fx.gateThresholdDb, range: -70...(-15), accent: DrAudioTheme.amber, formatString: "%.0f")
                            Toggle("Limiter", isOn: $fx.limiterEnabled)
                                .tint(DrAudioTheme.playGreen)
                        }
                    }
                }
                .padding()
            }
        }
        .navigationTitle("FX & Amp Rack")
        .onChange(of: fx) { _, _ in
            onApplyChanges?()
        }
        .onDisappear {
            onApplyChanges?()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") {
                    onApplyChanges?()
                    dismiss()
                }
            }
        }
    }

    private var arrow: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 9))
            .foregroundColor(DrAudioTheme.textSecondary)
    }

    private func chainNode(_ title: String, active: Bool) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(active ? DrAudioTheme.playGreen.opacity(0.22) : DrAudioTheme.panel)
            .foregroundColor(active ? DrAudioTheme.playGreen : DrAudioTheme.textSecondary)
            .clipShape(Capsule())
    }

    private func fxCard<Content: View>(title: String, isOn: Binding<Bool>, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(title, isOn: isOn)
                .font(.headline)
                .tint(DrAudioTheme.playGreen)
            if isOn.wrappedValue {
                content()
            }
        }
        .padding()
        .background(DrAudioTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(isOn.wrappedValue ? DrAudioTheme.playGreen.opacity(0.55) : DrAudioTheme.border))
    }
}
