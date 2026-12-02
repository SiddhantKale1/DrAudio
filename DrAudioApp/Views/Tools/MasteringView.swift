import SwiftUI

struct MasteringView: View {
    @EnvironmentObject var projectStore: ProjectStore
    @EnvironmentObject var audioEngine: AudioEngineManager
    @Binding var project: StudioProject
    let onExported: (URL) -> Void
    @Environment(\.dismiss) var dismiss

    @State private var applyMastering: Bool = true
    @State private var exportFormat: ExportAudioFormat = .wav16
    @State private var exportSampleRate: Double = 48000.0
    @State private var exportedURL: URL? = nil
    @State private var exportedStems: [URL] = []
    @State private var isExporting: Bool = false

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    // Master Header + LUFS + Before/After Toggle
                    VStack(spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(applyMastering ? project.mastering.preset.rawValue.uppercased() : "MASTER BYPASSED (RAW)")
                                    .font(.system(size: 14, weight: .black, design: .monospaced))
                                    .foregroundColor(applyMastering ? DrAudioTheme.amber : DrAudioTheme.textSecondary)
                                Text("Measured Loudness: \(String(format: "%.1f", audioEngine.lastMeasuredLufs)) LUFS")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(DrAudioTheme.muteCyan)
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

                        Toggle("Enable Auto Mastering (Before / After A/B)", isOn: $applyMastering)
                            .font(.subheadline.bold())
                            .tint(DrAudioTheme.amber)
                    }
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(DrAudioTheme.border))

                    if applyMastering {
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
                    }

                    // Export Format & Sample Rate Settings
                    VStack(alignment: .leading, spacing: 12) {
                        Text("EXPORT SETTINGS")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(DrAudioTheme.textSecondary)

                        Picker("Format", selection: $exportFormat) {
                            ForEach(ExportAudioFormat.allCases) { fmt in
                                Text(fmt.rawValue).tag(fmt)
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker("Sample Rate", selection: $exportSampleRate) {
                            Text("44.1 kHz").tag(44100.0)
                            Text("48 kHz").tag(48000.0)
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    Button {
                        Task {
                            isExporting = true
                            projectStore.saveProject(project)
                            if let url = await audioEngine.exportProject(
                                project: project,
                                store: projectStore,
                                format: exportFormat,
                                exportSampleRate: exportSampleRate,
                                applyMastering: applyMastering
                            ) {
                                exportedURL = url
                                onExported(url)
                            }
                            isExporting = false
                        }
                    } label: {
                        HStack {
                            if isExporting { ProgressView().tint(.black) }
                            Text(isExporting ? "Rendering Audio..." : "Export Full Mix (\(exportFormat.rawValue))")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(DrAudioTheme.playGreen)
                        .foregroundColor(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(isExporting)

                    Button {
                        isExporting = true
                        projectStore.saveProject(project)
                        exportedStems = audioEngine.exportIndividualStems(project: project, store: projectStore, sampleRate: exportSampleRate)
                        isExporting = false
                    } label: {
                        Text("Export Individual Track Stems (24-bit WAV)")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(DrAudioTheme.panel)
                            .foregroundColor(DrAudioTheme.muteCyan)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(DrAudioTheme.border))
                    }
                    .disabled(isExporting)

                    if let url = exportedURL {
                        VStack(spacing: 10) {
                            Text("Saved (\(String(format: "%.1f LUFS", audioEngine.lastMeasuredLufs))) to My Projects → Exports:")
                                .font(.caption)
                                .foregroundColor(DrAudioTheme.playGreen)
                            Text(url.lastPathComponent)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(DrAudioTheme.textPrimary)
                            HStack(spacing: 12) {
                                Button("Play Mix") {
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

                    if !exportedStems.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Exported \(exportedStems.count) Stems:")
                                .font(.caption.bold())
                                .foregroundColor(DrAudioTheme.muteCyan)
                            ForEach(exportedStems, id: \.self) { stem in
                                Text("• \(stem.lastPathComponent)")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(DrAudioTheme.textSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding()
            }
        }
        .navigationTitle("Mastering & Export")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }
}
