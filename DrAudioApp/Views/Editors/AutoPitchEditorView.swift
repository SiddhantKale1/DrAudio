import SwiftUI

struct AutoPitchEditorView: View {
    @Binding var settings: AutoPitchSettings
    @Environment(\.dismiss) var dismiss

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    Toggle("Enable AutoPitch", isOn: $settings.enabled)
                        .font(.headline)
                        .padding()
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .tint(DrAudioTheme.indigo)

                    // Presets
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Vocal Style Presets")
                            .font(.subheadline.bold())
                            .foregroundColor(DrAudioTheme.textSecondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(AutoPitchPresetModel.allCases) { preset in
                                    Button {
                                        settings.preset = preset
                                        settings.enabled = true
                                        if preset == .modernRap || preset == .robot {
                                            settings.retuneSpeedMs = 6
                                        }
                                    } label: {
                                        Text(preset.rawValue)
                                            .font(.subheadline.bold())
                                            .padding(.horizontal, 16)
                                            .frame(minHeight: 42)
                                            .background(settings.preset == preset ? DrAudioTheme.indigo : DrAudioTheme.panel)
                                            .foregroundColor(.white)
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                        }
                    }

                    // Key & Scale
                    HStack(spacing: 12) {
                        VStack(alignment: .leading) {
                            Text("Root Key").font(.caption).foregroundColor(DrAudioTheme.textSecondary)
                            Picker("Key", selection: $settings.rootKey) {
                                ForEach(MusicalKey.allCases) { k in Text(k.rawValue).tag(k) }
                            }
                            .pickerStyle(.menu)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                        VStack(alignment: .leading) {
                            Text("Scale").font(.caption).foregroundColor(DrAudioTheme.textSecondary)
                            Picker("Scale", selection: $settings.scale) {
                                ForEach(MusicalScale.allCases) { s in Text(s.rawValue).tag(s) }
                            }
                            .pickerStyle(.menu)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // Sliders
                    VStack(spacing: 16) {
                        sliderRow(title: "Retune Speed", valueLabel: "\(Int(settings.retuneSpeedMs)) ms", value: $settings.retuneSpeedMs, range: 0...200)
                        sliderRow(title: "Humanize", valueLabel: "\(Int(settings.humanize * 100))%", value: $settings.humanize, range: 0...1)
                        sliderRow(title: "Wet Mix", valueLabel: "\(Int(settings.mix * 100))%", value: $settings.mix, range: 0...1)
                    }
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .padding()
            }
        }
        .navigationTitle("AutoPitch")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }

    private func sliderRow(title: String, valueLabel: String, value: Binding<Float>, range: ClosedRange<Float>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline.bold()).foregroundColor(DrAudioTheme.textPrimary)
                Spacer()
                Text(valueLabel).font(.system(.caption, design: .monospaced)).foregroundColor(DrAudioTheme.playGreen)
            }
            Slider(value: value, in: range).tint(DrAudioTheme.indigo)
        }
    }
}
