import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct SamplerEditorView: View {
    @EnvironmentObject var projectStore: ProjectStore
    @EnvironmentObject var audioEngine: AudioEngineManager
    @Binding var sampler: SamplerSettings
    let projectId: UUID
    @Environment(\.dismiss) var dismiss

    @State private var showImporter: Bool = false
    @State private var pickedGalleryItem: PhotosPickerItem? = nil
    @State private var isImporting: Bool = false

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(DrAudioTheme.surfaceElevated)
                            WaveformBarsView(seed: sampler.sampleName.hashValue, color: DrAudioTheme.indigo, barCount: 36)
                                .padding(12)
                        }
                        .frame(height: 90)

                        Text(sampler.sampleName)
                            .font(.headline)
                            .foregroundColor(DrAudioTheme.textPrimary)

                        HStack(spacing: 10) {
                            Button("Files") {
                                showImporter = true
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(DrAudioTheme.indigo)

                            PhotosPicker(selection: $pickedGalleryItem, matching: .videos, photoLibrary: .shared()) {
                                Text("Gallery")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(DrAudioTheme.muteCyan)

                            if let rel = sampler.relativeSamplePath {
                                Button("Play Full") {
                                    let url = projectStore.resolveAudioURL(projectId: projectId, relativePath: rel)
                                    audioEngine.previewSamplerSlice(
                                        url: url,
                                        trimStartNorm: sampler.trimStartNorm,
                                        trimEndNorm: sampler.trimEndNorm,
                                        pitchSemitones: sampler.pitchSemitones,
                                        sliceIndex: nil
                                    )
                                }
                                .buttonStyle(.bordered)
                                .tint(DrAudioTheme.playGreen)
                            }
                        }

                        if isImporting {
                            ProgressView("Converting audio...").tint(DrAudioTheme.playGreen)
                        }
                    }
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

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

                        Stepper("Pitch Transpose: \(sampler.pitchSemitones) st", value: $sampler.pitchSemitones, in: -12...12)
                        Toggle("16-Pad Slice Grid", isOn: $sampler.slice16Mode)
                            .tint(DrAudioTheme.indigo)
                    }
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    if sampler.slice16Mode {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                            ForEach(0..<16, id: \.self) { pad in
                                Button {
                                    if let rel = sampler.relativeSamplePath {
                                        let url = projectStore.resolveAudioURL(projectId: projectId, relativePath: rel)
                                        audioEngine.previewSamplerSlice(
                                            url: url,
                                            trimStartNorm: sampler.trimStartNorm,
                                            trimEndNorm: sampler.trimEndNorm,
                                            pitchSemitones: sampler.pitchSemitones,
                                            sliceIndex: pad
                                        )
                                    }
                                } label: {
                                    VStack(spacing: 4) {
                                        Text("S\(pad + 1)")
                                            .font(.system(size: 13, weight: .black, design: .monospaced))
                                        Text("\(pad * 6)%")
                                            .font(.system(size: 9, design: .monospaced))
                                            .opacity(0.75)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 62)
                                    .background(DrAudioTheme.indigo.opacity(0.28))
                                    .foregroundColor(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(DrAudioTheme.indigo.opacity(0.6)))
                                }
                            }
                        }
                    }
                }
                .padding()
            }
        }
        .navigationTitle("Sampler")
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: MediaImportService.allowedImportTypes,
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let src = urls.first {
                Task {
                    isImporting = true
                    let audioDir = projectStore.projectAudioFolder(for: projectId)
                    if let res = await MediaImportService.convertToStudioWav(sourceURL: src, destinationDirectory: audioDir) {
                        sampler.sampleName = res.displayName
                        sampler.relativeSamplePath = "audio/\(res.wavURL.lastPathComponent)"
                        sampler.slice16Mode = true
                    }
                    isImporting = false
                }
            }
        }
        .onChange(of: pickedGalleryItem) { _, item in
            guard let item else { return }
            Task {
                isImporting = true
                let audioDir = projectStore.projectAudioFolder(for: projectId)
                if let res = await MediaImportService.importFromPhotosPicker(item, destinationDirectory: audioDir) {
                    sampler.sampleName = res.displayName
                    sampler.relativeSamplePath = "audio/\(res.wavURL.lastPathComponent)"
                    sampler.slice16Mode = true
                }
                pickedGalleryItem = nil
                isImporting = false
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }
}
