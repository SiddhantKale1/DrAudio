import SwiftUI

struct FXRackEditorView: View {
    @Binding var fx: TrackFXSettings
    @Binding var autoPitch: AutoPitchSettings
    @Environment(\.dismiss) var dismiss

    @State private var smartPrompt: String = ""
    @State private var activePresetLabel: String = ""

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    // Smart Local FX Prompt Generator
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Smart FX Preset Generator (Offline)")
                            .font(.subheadline.bold())
                            .foregroundColor(DrAudioTheme.indigo)
                        HStack {
                            TextField("e.g. warm lofi vocal, crunchy rock guitar, trap space", text: $smartPrompt)
                                .padding(10)
                                .background(DrAudioTheme.panel)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            Button("Build") {
                                let res = LocalGenerators.generateFXPreset(from: smartPrompt)
                                fx = res.fx
                                if let ap = res.autoPitch {
                                    autoPitch = ap
                                }
                                activePresetLabel = "Applied: \(res.name)"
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

                    // 3-Band EQ Card
                    fxCard(title: "3-Band EQ", isOn: $fx.eqEnabled) {
                        fxSlider("Low", value: $fx.eqLowDb, range: -12...12, unit: "dB")
                        fxSlider("Mid", value: $fx.eqMidDb, range: -12...12, unit: "dB")
                        fxSlider("High", value: $fx.eqHighDb, range: -12...12, unit: "dB")
                    }

                    // Compressor Card
                    fxCard(title: "Compressor", isOn: $fx.compressorEnabled) {
                        fxSlider("Threshold", value: $fx.compThresholdDb, range: -40...0, unit: "dB")
                        fxSlider("Ratio", value: $fx.compRatio, range: 1...12, unit: ":1")
                        fxSlider("Makeup", value: $fx.compMakeupDb, range: 0...15, unit: "dB")
                    }

                    // Amp & Overdrive Card
                    fxCard(title: "Amp & Cab Sim", isOn: $fx.ampEnabled) {
                        fxSlider("Drive", value: $fx.ampDrive, range: 0...1, unit: "")
                        fxSlider("Tone", value: $fx.ampTone, range: 0...1, unit: "")
                        fxSlider("Level", value: $fx.ampLevel, range: 0...1.5, unit: "")
                    }

                    // Reverb Card
                    fxCard(title: "Studio Reverb", isOn: $fx.reverbEnabled) {
                        fxSlider("Room", value: $fx.reverbRoomSize, range: 0...1, unit: "")
                        fxSlider("Damp", value: $fx.reverbDamping, range: 0...1, unit: "")
                        fxSlider("Wet", value: $fx.reverbWet, range: 0...1, unit: "")
                    }

                    // Delay Card
                    fxCard(title: "Stereo Delay", isOn: $fx.delayEnabled) {
                        fxSlider("Time", value: $fx.delayMs, range: 40...1000, unit: "ms")
                        fxSlider("Feedback", value: $fx.delayFeedback, range: 0...0.85, unit: "")
                        fxSlider("Wet", value: $fx.delayWet, range: 0...1, unit: "")
                    }

                    // Chorus & Gate & Limiter
                    fxCard(title: "Chorus", isOn: $fx.chorusEnabled) {
                        fxSlider("Rate", value: $fx.chorusRateHz, range: 0.2...5, unit: "Hz")
                        fxSlider("Depth", value: $fx.chorusDepth, range: 0...1, unit: "")
                        fxSlider("Wet", value: $fx.chorusWet, range: 0...1, unit: "")
                    }

                    fxCard(title: "Noise Gate", isOn: $fx.gateEnabled) {
                        fxSlider("Threshold", value: $fx.gateThresholdDb, range: -70...(-15), unit: "dB")
                    }

                    fxCard(title: "Brickwall Limiter", isOn: $fx.limiterEnabled) {
                        fxSlider("Ceiling", value: $fx.limiterCeilingDb, range: -6...0, unit: "dB")
                    }
                }
                .padding()
            }
        }
        .navigationTitle("FX & Amp Rack")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }

    private func fxCard<Content: View>(title: String, isOn: Binding<Bool>, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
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
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(isOn.wrappedValue ? DrAudioTheme.playGreen.opacity(0.6) : DrAudioTheme.border))
    }

    private func fxSlider(_ name: String, value: Binding<Float>, range: ClosedRange<Float>, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(name).font(.caption).foregroundColor(DrAudioTheme.textSecondary)
                Spacer()
                Text(String(format: "%.2f %@", value.wrappedValue, unit))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(DrAudioTheme.textPrimary)
            }
            Slider(value: value, in: range).tint(DrAudioTheme.indigo)
        }
    }
}
