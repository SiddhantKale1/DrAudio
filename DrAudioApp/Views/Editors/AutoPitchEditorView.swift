import SwiftUI

struct AutoPitchEditorView: View {
    @Binding var settings: AutoPitchSettings
    @Environment(\.dismiss) var dismiss

    private let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

    private func scaleContains(semitone: Int) -> Bool {
        let rel = (semitone - settings.rootKey.semitoneIndex + 12) % 12
        switch settings.scale {
        case .chromatic: return true
        case .major: return [0, 2, 4, 5, 7, 9, 11].contains(rel)
        case .minor: return [0, 2, 3, 5, 7, 8, 10].contains(rel)
        case .pentatonicMajor: return [0, 2, 4, 7, 9].contains(rel)
        case .pentatonicMinor: return [0, 3, 5, 7, 10].contains(rel)
        case .dorian: return [0, 2, 3, 5, 7, 9, 10].contains(rel)
        }
    }

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    Toggle("Enable AutoPitch", isOn: $settings.enabled)
                        .font(.headline)
                        .padding()
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(settings.enabled ? DrAudioTheme.indigo : DrAudioTheme.border))
                        .tint(DrAudioTheme.indigo)

                    // Circular Interactive Note Wheel
                    ZStack {
                        Circle()
                            .stroke(DrAudioTheme.border, lineWidth: 2)
                            .frame(width: 210, height: 210)

                        VStack(spacing: 2) {
                            Text(settings.rootKey.rawValue)
                                .font(.system(size: 36, weight: .black, design: .rounded))
                                .foregroundColor(DrAudioTheme.textPrimary)
                            Text(settings.scale.rawValue.uppercased())
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(DrAudioTheme.playGreen)
                        }

                        ForEach(0..<12, id: \.self) { idx in
                            let angle = Double(idx) * (360.0 / 12.0) - 90.0
                            let rad = angle * Double.pi / 180.0
                            let r: Double = 94
                            let active = scaleContains(semitone: idx)
                            let isRoot = (idx == settings.rootKey.semitoneIndex)
                            Button {
                                settings.rootKey = MusicalKey.allCases[idx]
                            } label: {
                                Text(noteNames[idx])
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .frame(width: 34, height: 34)
                                    .background(isRoot ? DrAudioTheme.indigo : (active ? DrAudioTheme.playGreen.opacity(0.25) : DrAudioTheme.panel))
                                    .foregroundColor(isRoot ? .white : (active ? DrAudioTheme.playGreen : DrAudioTheme.textSecondary))
                                    .clipShape(Circle())
                                    .overlay(Circle().stroke(isRoot ? Color.white : DrAudioTheme.border, lineWidth: isRoot ? 1.5 : 0.5))
                            }
                            .offset(x: CGFloat(cos(rad) * r), y: CGFloat(sin(rad) * r))
                        }
                    }
                    .frame(height: 240)
                    .frame(maxWidth: .infinity)
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // Presets
                    VStack(alignment: .leading, spacing: 10) {
                        Text("VOCAL STYLE PRESETS")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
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

                    // Scale Selector
                    Picker("Scale", selection: $settings.scale) {
                        ForEach(MusicalScale.allCases) { s in Text(s.rawValue).tag(s) }
                    }
                    .pickerStyle(.segmented)

                    // Rotary Knobs
                    HStack(spacing: 18) {
                        RotaryKnobView(
                            title: "RETUNE (ms)",
                            value: $settings.retuneSpeedMs,
                            range: 0...200,
                            accent: DrAudioTheme.indigo,
                            formatString: "%.0f"
                        )
                        RotaryKnobView(
                            title: "HUMANIZE",
                            value: $settings.humanize,
                            range: 0...1,
                            accent: DrAudioTheme.amber,
                            formatString: "%.0f%%",
                            displayMultiplier: 100
                        )
                        RotaryKnobView(
                            title: "WET MIX",
                            value: $settings.mix,
                            range: 0...1,
                            accent: DrAudioTheme.playGreen,
                            formatString: "%.0f%%",
                            displayMultiplier: 100
                        )
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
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
}
