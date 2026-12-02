import SwiftUI

struct ToolsHubView: View {
    @EnvironmentObject var projectStore: ProjectStore
    @EnvironmentObject var audioEngine: AudioEngineManager
    let onOpenProject: (StudioProject) -> Void

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            List {
                Section("Production Tools") {
                    NavigationLink {
                        TunerAndMetronomeView()
                    } label: {
                        toolRow(icon: "tuningfork", color: DrAudioTheme.playGreen, title: "Tuner & Metronome", subtitle: "YIN pitch arc gauge, tap tempo & click")
                    }

                    NavigationLink {
                        SongStarterView { proj in
                            projectStore.saveProject(proj)
                            onOpenProject(proj)
                        }
                    } label: {
                        toolRow(icon: "sparkles", color: DrAudioTheme.indigo, title: "SongStarter", subtitle: "Procedural chords, bass, melody & drums")
                    }

                    NavigationLink {
                        StemSplitterView { proj in
                            projectStore.saveProject(proj)
                            onOpenProject(proj)
                        }
                    } label: {
                        toolRow(icon: "scissors", color: DrAudioTheme.amber, title: "Stem Splitter", subtitle: "Split Vocals, Drums, Bass & Other locally")
                    }
                }
                .listRowBackground(DrAudioTheme.surface)

                Section("Audio & Device Storage") {
                    Picker("Sample Rate", selection: $audioEngine.sampleRateHz) {
                        Text("44.1 kHz").tag(44100.0)
                        Text("48 kHz").tag(48000.0)
                    }
                    Picker("Latency Buffer", selection: $audioEngine.bufferFrames) {
                        Text("128 frames (~2.6 ms)").tag(128)
                        Text("256 frames (~5.3 ms)").tag(256)
                        Text("512 frames (~10.6 ms)").tag(512)
                    }
                    HStack {
                        Text("Local Storage Used")
                        Spacer()
                        Text(projectStore.formattedStorageUsage())
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundColor(DrAudioTheme.playGreen)
                    }
                    HStack {
                        Text("Cloud / Social Services")
                        Spacer()
                        Text("Disabled (100% Offline)")
                            .font(.caption)
                            .foregroundColor(DrAudioTheme.textSecondary)
                    }
                }
                .listRowBackground(DrAudioTheme.surface)
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Tools & Settings")
    }

    private func toolRow(icon: String, color: Color, title: String, subtitle: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.2))
                .foregroundColor(color)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundColor(DrAudioTheme.textPrimary)
                Text(subtitle).font(.caption).foregroundColor(DrAudioTheme.textSecondary)
            }
        }
        .padding(.vertical, 4)
    }
}
