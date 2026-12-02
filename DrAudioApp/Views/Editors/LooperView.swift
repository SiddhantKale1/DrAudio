import SwiftUI

struct LooperView: View {
    @EnvironmentObject var catalogStore: SoundCatalogStore
    @EnvironmentObject var audioEngine: AudioEngineManager
    let onCaptureLoopToProject: (String, String, Double) -> Void
    @Environment(\.dismiss) var dismiss

    @State private var selectedPackId: String = "midnight_trap"
    @State private var activePadId: String? = nil

    private var activePack: LooperPackItem? {
        catalogStore.looperPacks.first { $0.id == selectedPackId } ?? catalogStore.looperPacks.first
    }

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            VStack(spacing: 14) {
                if let pack = activePack {
                    Picker("Loop Pack", selection: $selectedPackId) {
                        ForEach(catalogStore.looperPacks) { p in
                            Text("\(p.name) (\(p.bpm) BPM)").tag(p.id)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                        ForEach(pack.pads) { pad in
                            let isPlaying = (activePadId == pad.id && audioEngine.isPlaying)
                            Button {
                                if isPlaying {
                                    audioEngine.stopPlayback()
                                    activePadId = nil
                                } else if let url = catalogStore.bundleURL(for: pad.file) {
                                    audioEngine.previewSingleFile(url: url)
                                    activePadId = pad.id
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    Text(pad.column.uppercased())
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundColor(.white.opacity(0.75))
                                    Text(pad.name)
                                        .font(.caption.bold())
                                        .foregroundColor(.white)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity, minHeight: 82)
                                .background(isPlaying ? DrAudioTheme.playGreen.opacity(0.75) : padColor(col: pad.col))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(isPlaying ? Color.white : Color.clear, lineWidth: 2)
                                )
                            }
                        }
                    }
                    .padding(.horizontal)

                    if let pid = activePadId, let activePad = pack.pads.first(where: { $0.id == pid }) {
                        Button("Drop Active Loop into Timeline") {
                            let dur = (60.0 / Double(pack.bpm)) * 8.0
                            onCaptureLoopToProject(activePad.file, activePad.name, dur)
                            dismiss()
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(DrAudioTheme.indigo)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .padding(.horizontal)
                    }
                } else {
                    Text("No looper packs found in bundle.")
                        .foregroundColor(DrAudioTheme.textSecondary)
                }
                Spacer()
            }
            .padding(.top)
        }
        .navigationTitle("Looper Grid")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") {
                    audioEngine.stopPlayback()
                    dismiss()
                }
            }
        }
    }

    private func padColor(col: Int) -> Color {
        switch col {
        case 0: return DrAudioTheme.amber.opacity(0.45)
        case 1: return DrAudioTheme.recordRed.opacity(0.45)
        case 2: return DrAudioTheme.indigo.opacity(0.55)
        default: return DrAudioTheme.muteCyan.opacity(0.45)
        }
    }
}
