import SwiftUI
import UniformTypeIdentifiers

struct SamplerEditorView: View {
    @EnvironmentObject var projectStore: ProjectStore
    @EnvironmentObject var audioEngine: AudioEngineManager
    @Binding var sampler: SamplerSettings
    let projectId: UUID
    @Environment(\.dismiss) var dismiss

    @State private var showImporter: Bool = false

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 10) {
                        Text(sampler.sampleName)
                            .font(.headline)
                            .foregroundColor(DrAudioTheme.textPrimary)

                        HStack(spacing: 12) {
                            Button("Load Audio Sample") {
                                showImporter = true
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(DrAudioTheme.indigo)

                            if let rel = sampler.relativeSamplePath {
                                Button("Audition") {
                                    let url = projectStore.resolveAudioURL(projectId: projectId, relativePath: rel)
                                    audioEngine.previewSingleFile(url: url)
                                }
                                .buttonStyle(.bordered)
                                .tint(DrAudioTheme.playGreen)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    VStack(spacing: 12) {
                        HStack {
                            Text("Trim Start")
                            Spacer()
                            Text(String(format: "%.0f%%", sampler.trimStartNorm * 100))
                                .font(.system(.caption, design: .monospaced))
                        }
                        Slider(value: $sampler.trimStartNorm, in: 0...max(0.05, sampler.trimEndNorm - 0.05))
                            .tint(DrAudioTheme.playGreen)

                        HStack {
                            Text("Trim End")
                            Spacer()
                            Text(String(format: "%.0f%%", sampler.trimEndNorm * 100))
                                .font(.system(.caption, design: .monospaced))
                        }
                        Slider(value: $sampler.trimEndNorm, in: min(0.95, sampler.trimStartNorm + 0.05)...1)
                            .tint(DrAudioTheme.playGreen)

                        Stepper("Pitch Transpose: \(sampler.pitchSemitones) st", value: $sampler.pitchSemitones, in: -24...24)
                        Toggle("16-Pad Slice Mode", isOn: $sampler.slice16Mode)
                            .tint(DrAudioTheme.indigo)
                    }
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .padding()
            }
        }
        .navigationTitle("Sampler")
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.audio, .wav, .mp3, .mpeg4Audio],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let src = urls.first,
               let copied = projectStore.importAudioFile(into: projectId, from: src) {
                sampler.sampleName = src.deletingPathExtension().lastPathComponent
                sampler.relativeSamplePath = "audio/\(copied.lastPathComponent)"
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }
}
