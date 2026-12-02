import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct StemSplitterView: View {
    @EnvironmentObject var projectStore: ProjectStore
    @EnvironmentObject var audioEngine: AudioEngineManager
    let onOpenStemsInStudio: (StudioProject) -> Void

    @State private var showPicker: Bool = false
    @State private var pickedGalleryItem: PhotosPickerItem? = nil
    @State private var importedAudio: ImportedAudioResult? = nil
    @State private var isPreparing: Bool = false
    @State private var isSplitting: Bool = false
    @State private var stems: SplitStemURLs? = nil
    @State private var statusMessage: String = ""

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("On-Device Stem Splitter")
                            .font(.title2.bold())
                            .foregroundColor(DrAudioTheme.textPrimary)
                        Text(StemSplitterService.hasBundledCoreMLModel()
                             ? "Engine: CoreML HTDemucs Neural Separator"
                             : "Engine: Built-in C++ HPSS + Spectral Separator • Supports Video & Audio")
                            .font(.caption)
                            .foregroundColor(DrAudioTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 10) {
                        Button {
                            showPicker = true
                        } label: {
                            Label("From Files", systemImage: "folder.badge.plus")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(DrAudioTheme.panel)
                                .foregroundColor(DrAudioTheme.textPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(DrAudioTheme.border))
                        }

                        PhotosPicker(selection: $pickedGalleryItem, matching: .videos, photoLibrary: .shared()) {
                            Label("From Gallery", systemImage: "photo.on.rectangle")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(DrAudioTheme.panel)
                                .foregroundColor(DrAudioTheme.playGreen)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(DrAudioTheme.border))
                        }
                    }

                    if isPreparing {
                        HStack(spacing: 10) {
                            ProgressView().tint(DrAudioTheme.playGreen)
                            Text("Converting selected media to 48 kHz WAV...")
                                .font(.caption.monospaced())
                                .foregroundColor(DrAudioTheme.textSecondary)
                        }
                    }

                    if let media = importedAudio {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Selected: \(media.displayName) (\(String(format: "%.1fs", media.durationSeconds)))")
                                .font(.caption.monospaced())
                                .foregroundColor(DrAudioTheme.playGreen)

                            Button {
                                Task {
                                    isSplitting = true
                                    statusMessage = "Separating Vocals, Drums, Bass & Other..."
                                    let tmpDir = projectStore.rootDirectory.appendingPathComponent("SplitPreview/\(UUID().uuidString.prefix(8))", isDirectory: true)
                                    stems = await StemSplitterService.splitAudioFile(inputURL: media.wavURL, outputDirectory: tmpDir)
                                    statusMessage = stems != nil ? "4 Stems Ready!" : "Splitting failed."
                                    isSplitting = false
                                }
                            } label: {
                                HStack {
                                    if isSplitting { ProgressView().tint(.black) }
                                    Text(isSplitting ? "Splitting Stems..." : "Split into 4 Stems")
                                        .font(.headline)
                                }
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(DrAudioTheme.amber)
                                .foregroundColor(.black)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .disabled(isSplitting)
                        }
                    }

                    if !statusMessage.isEmpty {
                        Text(statusMessage)
                            .font(.caption.monospaced())
                            .foregroundColor(DrAudioTheme.playGreen)
                    }

                    if let res = stems {
                        VStack(spacing: 10) {
                            stemRow("Vocals", url: res.vocals, color: DrAudioTheme.indigo)
                            stemRow("Drums", url: res.drums, color: DrAudioTheme.amber)
                            stemRow("Bass", url: res.bass, color: DrAudioTheme.recordRed)
                            stemRow("Other", url: res.other, color: DrAudioTheme.muteCyan)

                            Button("Open Stems in Studio") {
                                let projId = UUID()
                                let audioDir = projectStore.projectAudioFolder(for: projId)
                                try? FileManager.default.createDirectory(at: audioDir, withIntermediateDirectories: true)

                                let dur = importedAudio?.durationSeconds ?? 12.0
                                let pairs: [(String, URL, String)] = [
                                    ("Vocals", res.vocals, DrAudioTheme.trackColors[4]),
                                    ("Drums", res.drums, DrAudioTheme.trackColors[1]),
                                    ("Bass", res.bass, DrAudioTheme.trackColors[0]),
                                    ("Other", res.other, DrAudioTheme.trackColors[3])
                                ]
                                var tracks: [StudioTrack] = []
                                for (name, url, col) in pairs {
                                    let dst = audioDir.appendingPathComponent("\(name.lowercased()).wav")
                                    try? FileManager.default.copyItem(at: url, to: dst)
                                    tracks.append(
                                        StudioTrack(
                                            name: name,
                                            type: .voice,
                                            colorHex: col,
                                            audioClips: [AudioClip(name: name, relativeAudioPath: "audio/\(dst.lastPathComponent)", startTimeSec: 0, durationSec: dur)]
                                        )
                                    )
                                }
                                let proj = StudioProject(
                                    id: projId,
                                    title: "\(importedAudio?.displayName ?? "Split") Stems",
                                    tracks: tracks
                                )
                                onOpenStemsInStudio(proj)
                            }
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(DrAudioTheme.playGreen)
                            .foregroundColor(.black)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .padding(.top, 8)
                        }
                    }
                }
                .padding()
            }
        }
        .navigationTitle("Stem Splitter")
        .fileImporter(
            isPresented: $showPicker,
            allowedContentTypes: MediaImportService.allowedImportTypes,
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let src = urls.first {
                Task {
                    isPreparing = true
                    statusMessage = ""
                    stems = nil
                    let stageDir = projectStore.rootDirectory.appendingPathComponent("SplitStaged", isDirectory: true)
                    importedAudio = await MediaImportService.convertToStudioWav(sourceURL: src, destinationDirectory: stageDir)
                    if importedAudio == nil { statusMessage = "Could not extract audio from file." }
                    isPreparing = false
                }
            }
        }
        .onChange(of: pickedGalleryItem) { _, item in
            guard let item else { return }
            Task {
                isPreparing = true
                statusMessage = ""
                stems = nil
                let stageDir = projectStore.rootDirectory.appendingPathComponent("SplitStaged", isDirectory: true)
                importedAudio = await MediaImportService.importFromPhotosPicker(item, destinationDirectory: stageDir)
                if importedAudio == nil { statusMessage = "Could not extract audio from Gallery video." }
                pickedGalleryItem = nil
                isPreparing = false
            }
        }
    }

    private func stemRow(_ name: String, url: URL, color: Color) -> some View {
        HStack {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(name).font(.headline).foregroundColor(DrAudioTheme.textPrimary)
            Spacer()
            Button("Preview") {
                audioEngine.previewSingleFile(url: url)
            }
            .buttonStyle(.bordered)
            .tint(color)
        }
        .padding(12)
        .background(DrAudioTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
