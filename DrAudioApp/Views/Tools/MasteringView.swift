import SwiftUI

struct MasteringView: View {
    @EnvironmentObject var projectStore: ProjectStore
    @EnvironmentObject var audioEngine: AudioEngineManager
    @Binding var project: StudioProject
    let onExported: (URL) -> Void
    @Environment(\.dismiss) var dismiss

    @State private var exportedURL: URL? = nil
    @State private var isExporting: Bool = false

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    // Intensity Arc Header + LUFS Readout
                    VStack(spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(project.mastering.preset.rawValue.uppercased())
                                    .font(.system(size: 16, weight: .black, design: .monospaced))
                                    .foregroundColor(DrAudioTheme.amber)
                                Text("Target Loudness • Measured \(String(format: "%.1f", audioEngine.lastMeasuredLufs)) LUFS")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(DrAudioTheme.textSecondary)
                            }
                            Spacer()
                            RotaryKnobView(
                                title: "INTENSITY",
                                value: Binding(
                                    get: { Float(project.mastering.intensity) },
                                    set: { project.mastering.intensity = Int($0.rounded()) }
                                ),
                                range: 0...10,
                                accent: DrAudioTheme.amber,
                                formatString: "%.0f/10"
                            )
                        }
                    }
                    .padding()
                    .background(DrAudioTheme.heroGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(DrAudioTheme.border))

                    // Presets
                    VStack(alignment: .leading, spacing: 10) {
                        Text("MASTERING PRESETS")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(DrAudioTheme.textSecondary)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(MasteringPresetModel.allCases) { preset in
                                Button {
                                    project.mastering.preset = preset
                                } label: {
                                    Text(preset.rawValue)
                                        .font(.subheadline.bold())
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(project.mastering.preset == preset ? DrAudioTheme.amber : DrAudioTheme.panel)
                                        .foregroundColor(project.mastering.preset == preset ? .black : DrAudioTheme.textPrimary)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                    }

                    // 3-Band Mastering EQ Knobs
                    VStack(alignment: .leading, spacing: 12) {
                        Text("3-BAND MASTERING EQ")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(DrAudioTheme.textSecondary)
                        HStack(spacing: 20) {
                            RotaryKnobView(title: "LOW dB", value: $project.mastering.eqLowDb, range: -6...6, accent: DrAudioTheme.playGreen, formatString: "%+.1f")
                            RotaryKnobView(title: "MID dB", value: $project.mastering.eqMidDb, range: -6...6, accent: DrAudioTheme.indigo, formatString: "%+.1f")
                            RotaryKnobView(title: "HIGH dB", value: $project.mastering.eqHighDb, range: -6...6, accent: DrAudioTheme.amber, formatString: "%+.1f")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    Button {
                        isExporting = true
                        projectStore.saveProject(project)
                        if let url = audioEngine.exportAndMasterProject(project: project, store: projectStore) {
                            exportedURL = url
                            onExported(url)
                        }
                        isExporting = false
                    } label: {
                        HStack {
                            if isExporting { ProgressView().tint(.black) }
                            Text(isExporting ? "Mastering Mix..." : "Master & Export WAV")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(DrAudioTheme.playGreen)
                        .foregroundColor(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    if let url = exportedURL {
                        VStack(spacing: 10) {
                            Text("Mastered (\(String(format: "%.1f LUFS", audioEngine.lastMeasuredLufs))) • Saved to Exports:")
                                .font(.caption)
                                .foregroundColor(DrAudioTheme.playGreen)
                            Text(url.lastPathComponent)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(DrAudioTheme.textPrimary)
                            HStack(spacing: 12) {
                                Button("Play Master") {
                                    audioEngine.previewSingleFile(url: url)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(DrAudioTheme.indigo)

                                ShareLink(item: url) {
                                    Label("Share", systemImage: "square.and.arrow.up")
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding()
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding()
            }
        }
        .navigationTitle("Mastering Studio")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }
}
