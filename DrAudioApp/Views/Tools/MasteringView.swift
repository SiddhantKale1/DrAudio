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
                    // Presets
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Mastering Presets")
                            .font(.subheadline.bold())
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

                    // 11-Step Intensity
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Intensity (11-Step)")
                                .font(.headline)
                            Spacer()
                            Text("\(project.mastering.intensity) / 10")
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundColor(DrAudioTheme.amber)
                        }
                        Slider(
                            value: Binding(
                                get: { Double(project.mastering.intensity) },
                                set: { project.mastering.intensity = Int($0.rounded()) }
                            ),
                            in: 0...10,
                            step: 1
                        )
                        .tint(DrAudioTheme.amber)
                    }
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    // 3-Band Mastering EQ
                    VStack(alignment: .leading, spacing: 12) {
                        Text("3-Band Mastering EQ")
                            .font(.headline)
                        eqRow("Low", value: $project.mastering.eqLowDb)
                        eqRow("Mid", value: $project.mastering.eqMidDb)
                        eqRow("High", value: $project.mastering.eqHighDb)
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
                            Text("Saved locally to Exports:")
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

    private func eqRow(_ label: String, value: Binding<Float>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label).font(.caption).foregroundColor(DrAudioTheme.textSecondary)
                Spacer()
                Text(String(format: "%+.1f dB", value.wrappedValue))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(DrAudioTheme.textPrimary)
            }
            Slider(value: value, in: -6...6).tint(DrAudioTheme.amber)
        }
    }
}
