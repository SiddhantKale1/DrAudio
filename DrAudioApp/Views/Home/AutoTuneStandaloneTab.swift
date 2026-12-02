import SwiftUI

struct AutoTuneStandaloneTab: View {
    @EnvironmentObject var projectStore: ProjectStore
    let onOpenProject: (StudioProject) -> Void

    @State private var settings: AutoPitchSettings = {
        var s = AutoPitchSettings()
        s.enabled = true
        s.preset = .classic
        return s
    }()
    @State private var selectedNamedPreset: String = "Natural Vocal"

    private let namedModes: [(name: String, preset: AutoPitchPresetModel, retune: Float, humanize: Float, corr: Float, formant: Float)] = [
        ("Natural Vocal", .classic, 35, 0.35, 0.72, 0),
        ("Hard Trap Tune", .modernRap, 4, 0.05, 1.0, 0),
        ("T-Pain Style", .modernRap, 0, 0.0, 1.0, 0),
        ("Pop Vocal", .classic, 22, 0.22, 0.85, 0),
        ("R&B Smooth", .classic, 45, 0.30, 0.75, 0),
        ("Robotic Voice", .robot, 0, 0.0, 1.0, 0),
        ("Deep Voice", .classic, 30, 0.2, 0.8, -5),
        ("Big Harmony", .bigHarmony, 18, 0.15, 0.9, 0)
    ]

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("AutoPitch Studio")
                                .font(.system(size: 26, weight: .bold))
                                .foregroundColor(DrAudioTheme.textPrimary)
                            Text("YIN pitch detection + formant-aware scale snap")
                                .font(.caption)
                                .foregroundColor(DrAudioTheme.textSecondary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.enabled)
                            .labelsHidden()
                            .tint(DrAudioTheme.indigo)
                    }

                    // Key / Retune / Correction summary strip
                    HStack(spacing: 10) {
                        statCard(label: "CORRECTION", value: "\(Int(settings.correctionAmount * 100))%", accent: DrAudioTheme.indigo)
                        statCard(label: "KEY", value: "\(settings.rootKey.rawValue) \(settings.scale.rawValue)", accent: DrAudioTheme.muteCyan)
                        statCard(label: "RETUNE", value: settings.retuneSpeedMs < 15 ? "Fast" : "\(Int(settings.retuneSpeedMs))ms", accent: DrAudioTheme.playGreen)
                    }

                    Text("AUTOTUNE PRESETS")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(DrAudioTheme.textSecondary)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(namedModes, id: \.name) { item in
                            Button {
                                selectedNamedPreset = item.name
                                settings.enabled = true
                                settings.preset = item.preset
                                settings.retuneSpeedMs = item.retune
                                settings.humanize = item.humanize
                                settings.correctionAmount = item.corr
                                settings.formantSemitones = item.formant
                            } label: {
                                Text(item.name)
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(selectedNamedPreset == item.name ? DrAudioTheme.indigo : DrAudioTheme.surface)
                                    .foregroundColor(selectedNamedPreset == item.name ? .black : DrAudioTheme.textPrimary)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(DrAudioTheme.border))
                            }
                        }
                    }

                    // Controls card
                    VStack(spacing: 14) {
                        HStack {
                            Picker("Key", selection: $settings.rootKey) {
                                ForEach(MusicalKey.allCases) { k in Text(k.rawValue).tag(k) }
                            }
                            .pickerStyle(.menu)
                            Spacer()
                            Picker("Scale", selection: $settings.scale) {
                                ForEach(MusicalScale.allCases) { s in Text(s.rawValue).tag(s) }
                            }
                            .pickerStyle(.menu)
                        }

                        HStack(spacing: 14) {
                            RotaryKnobView(title: "RETUNE", value: $settings.retuneSpeedMs, range: 0...200, accent: DrAudioTheme.indigo, formatString: "%.0f")
                            RotaryKnobView(title: "HUMANIZE", value: $settings.humanize, range: 0...1, accent: DrAudioTheme.muteCyan, formatString: "%.0f%%", displayMultiplier: 100)
                            RotaryKnobView(title: "FORMANT", value: $settings.formantSemitones, range: -12...12, accent: DrAudioTheme.amber, formatString: "%+.0f")
                            RotaryKnobView(title: "WET/DRY", value: $settings.mix, range: 0...1, accent: DrAudioTheme.playGreen, formatString: "%.0f%%", displayMultiplier: 100)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(DrAudioTheme.border))

                    Button {
                        var proj = projectStore.createNewProject(
                            title: "Vocal (\(selectedNamedPreset))",
                            initialTrackType: .voice
                        )
                        proj.key = settings.rootKey
                        proj.scale = settings.scale
                        proj.tracks[0].autoPitch = settings
                        projectStore.saveProject(proj)
                        onOpenProject(proj)
                    } label: {
                        Label("Start Vocal Session with These Settings", systemImage: "mic.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(DrAudioTheme.indigo)
                            .foregroundColor(.black)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func statCard(label: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(DrAudioTheme.textSecondary)
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundColor(accent)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(DrAudioTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DrAudioTheme.border))
    }
}
