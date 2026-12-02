import SwiftUI

struct MyExportsProjectsView: View {
    @EnvironmentObject var projectStore: ProjectStore
    @EnvironmentObject var audioEngine: AudioEngineManager
    let onOpenProject: (StudioProject) -> Void

    @State private var segment: Int = 0
    @State private var exports: [URL] = []

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            VStack(spacing: 14) {
                HStack {
                    Text("My Projects")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(DrAudioTheme.textPrimary)
                    Spacer()
                    Text(projectStore.formattedStorageUsage())
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(DrAudioTheme.muteCyan)
                }
                .padding(.horizontal)

                Picker("View", selection: $segment) {
                    Text("Drafts (\(projectStore.projects.count))").tag(0)
                    Text("Exports (\(exports.count))").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                ScrollView {
                    LazyVStack(spacing: 10) {
                        if segment == 0 {
                            ForEach(projectStore.projects) { project in
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(project.title)
                                            .font(.headline)
                                            .foregroundColor(DrAudioTheme.textPrimary)
                                        Text("\(Int(project.bpm)) BPM • \(project.key.rawValue) \(project.scale.rawValue) • \(project.tracks.count) tracks")
                                            .font(.caption.monospaced())
                                            .foregroundColor(DrAudioTheme.textSecondary)
                                    }
                                    Spacer()
                                    Button("Open") {
                                        onOpenProject(project)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(DrAudioTheme.indigo)
                                }
                                .padding(14)
                                .background(DrAudioTheme.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(DrAudioTheme.border))
                            }
                        } else {
                            if exports.isEmpty {
                                Text("No exported mixes yet. Open a project and tap Master / Export to save WAV or M4A tracks.")
                                    .font(.subheadline)
                                    .foregroundColor(DrAudioTheme.textSecondary)
                                    .multilineTextAlignment(.center)
                                    .padding(32)
                            } else {
                                ForEach(exports, id: \.self) { url in
                                    HStack(spacing: 10) {
                                        Button {
                                            audioEngine.previewSingleFile(url: url)
                                        } label: {
                                            Image(systemName: "play.circle.fill")
                                                .font(.title2)
                                                .foregroundColor(DrAudioTheme.playGreen)
                                        }
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(url.lastPathComponent)
                                                .font(.subheadline.bold())
                                                .foregroundColor(DrAudioTheme.textPrimary)
                                                .lineLimit(1)
                                            Text(url.pathExtension.uppercased())
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundColor(DrAudioTheme.muteCyan)
                                        }
                                        Spacer()
                                        ShareLink(item: url) {
                                            Image(systemName: "square.and.arrow.up")
                                                .frame(width: 36, height: 36)
                                        }
                                        Button(role: .destructive) {
                                            projectStore.deleteExportedFile(url)
                                            exports = projectStore.listExportedFiles()
                                        } label: {
                                            Image(systemName: "trash")
                                                .frame(width: 36, height: 36)
                                        }
                                    }
                                    .padding(12)
                                    .background(DrAudioTheme.surface)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(DrAudioTheme.border))
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            exports = projectStore.listExportedFiles()
        }
    }
}
