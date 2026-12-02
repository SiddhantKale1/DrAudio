import SwiftUI

struct DrumMachineEditorView: View {
    @EnvironmentObject var catalogStore: SoundCatalogStore
    @EnvironmentObject var audioEngine: AudioEngineManager
    @Binding var pattern: DrumPattern
    let bpm: Double
    @Environment(\.dismiss) var dismiss

    private let laneNames = ["Kick", "Snare", "Cl. Hat", "Op. Hat", "808"]
    private let kitSampleKeys = ["kick", "snare", "closed_hat", "open_hat", "bass_808"]

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            VStack(spacing: 14) {
                HStack {
                    Picker("Kit", selection: $pattern.kitId) {
                        ForEach(catalogStore.kits) { kit in
                            Text(kit.name).tag(kit.id)
                        }
                    }
                    .pickerStyle(.menu)

                    Spacer()

                    Text("Swing \(Int(pattern.swing * 100))%")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(DrAudioTheme.textSecondary)
                    Slider(value: $pattern.swing, in: 0...0.5)
                        .frame(width: 110)
                        .tint(DrAudioTheme.amber)
                }
                .padding(.horizontal)

                // 16-Step Sequencer Grid
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(spacing: 8) {
                        ForEach(0..<laneNames.count, id: \.self) { lane in
                            HStack(spacing: 6) {
                                Button {
                                    previewDrumLane(lane: lane)
                                } label: {
                                    Text(laneNames[lane])
                                        .font(.caption.bold())
                                        .frame(width: 68, height: 40)
                                        .background(DrAudioTheme.panel)
                                        .foregroundColor(DrAudioTheme.textPrimary)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }

                                ForEach(0..<16, id: \.self) { step in
                                    let active = pattern.steps[lane][step]
                                    Button {
                                        pattern.steps[lane][step].toggle()
                                        if pattern.steps[lane][step] {
                                            previewDrumLane(lane: lane)
                                        }
                                    } label: {
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(active ? DrAudioTheme.amber : (step % 4 == 0 ? DrAudioTheme.panel : DrAudioTheme.surface))
                                            .frame(width: 34, height: 40)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 6)
                                                    .stroke(DrAudioTheme.border, lineWidth: 1)
                                            )
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                }

                // Live Finger Drumming Pads
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(0..<laneNames.count, id: \.self) { lane in
                        Button {
                            previewDrumLane(lane: lane)
                        } label: {
                            Text(laneNames[lane])
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 68)
                                .background(DrAudioTheme.panel)
                                .foregroundColor(DrAudioTheme.amber)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(DrAudioTheme.amber.opacity(0.4)))
                        }
                    }
                }
                .padding(.horizontal)

                Spacer()
            }
            .padding(.top)
        }
        .navigationTitle("Drum Machine")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }

    private func previewDrumLane(lane: Int) {
        guard let kit = catalogStore.kits.first(where: { $0.id == pattern.kitId }) ?? catalogStore.kits.first,
              let rel = kit.samples[kitSampleKeys[lane]],
              let url = catalogStore.bundleURL(for: rel) else { return }
        audioEngine.previewSingleFile(url: url)
    }
}
