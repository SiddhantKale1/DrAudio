import SwiftUI
import UniformTypeIdentifiers

struct StemSplitterView: View {
    @EnvironmentObject var projectStore: ProjectStore
    @EnvironmentObject var audioEngine: AudioEngineManager
    let onOpenStemsInStudio: (StudioProject) -> Void

    @State private var showPicker: Bool = false
    @State private var selectedURL: URL? = nil
    @State private var isSplitting: Bool = false
    @State private var stems: SplitStemURLs? = nil
    @State private var statusMessage: String = ""

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            VStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("On-Device Stem Splitter")
                        .font(.title2.bold())
                        .foregroundColor(DrAudioTheme.textPrimary)
                    Text(StemSplitterService.hasBundledCoreMLModel()
                         ? "Engine: CoreML HTDemucs Neural Separator"
                         : "Engine: Built-in C++ HPSS + Spectral Separator (bundle HTDemucs.mlpackage for neural separation)")
                        .font(.caption)
                        .foregroundColor(DrAudioTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    showPicker = true
                } label: {
                    Label(selectedURL?.lastPathComponent ?? "Pick Audio File (WAV)", systemImage: "folder.badge.plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(DrAudioTheme.panel)
                        .foregroundColor(DrAudioTheme.textPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DrAudioTheme.border))
                }

                if let src = selectedURL {
                    Button {
                        Task {
                            isSplitting = true
                            statusMessage = "Separating Vocals, Drums, Bass & Other..."
                            let tmpDir = projectStore.rootDirectory.appendingPathComponent("SplitPreview/\(UUID().uuidString.prefix(8))", isDirectory: true)
                            let didStart = src.startAccessingSecurityScopedResource()
                            defer { if didStart { src.stopAccessingSecurityScopedResource() } }
                            stems = await StemSplitterService.splitAudioFile(inputURL: src, outputDirectory: tmpDir)
                            statusMessage = stems != nil ? "4 Stems Ready!" : "Splitting failed (ensure valid PCM WAV file)."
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
                                        audioClips: [AudioClip(name: name, relativeAudioPath: "audio/\(dst.lastPathComponent)", startTimeSec: 0, durationSec: 12)]
                                    )
                                )
                            }
                            let proj = StudioProject(
                                id: projId,
                                title: "\(selectedURL?.deletingPathExtension().lastPathComponent ?? "Split") Stems",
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
                Spacer()
            }
            .padding()
        }
        .navigationTitle("Stem Splitter")
        .fileImporter(
            isPresented: $showPicker,
            allowedContentTypes: [.wav, .audio],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result {
                selectedURL = urls.first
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
