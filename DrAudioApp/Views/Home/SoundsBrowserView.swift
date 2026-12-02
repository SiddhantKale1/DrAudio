import SwiftUI

struct SoundsBrowserView: View {
    @EnvironmentObject var catalogStore: SoundCatalogStore
    @EnvironmentObject var projectStore: ProjectStore
    @EnvironmentObject var audioEngine: AudioEngineManager
    let onCreateProjectWithSound: (StudioProject) -> Void

    @State private var selectedCategory: String = "All"
    @State private var playingSoundId: String? = nil

    private let categories = ["All", "Drums", "Bass", "Synth", "Keys", "Favorites"]

    private var filteredSounds: [SoundItem] {
        catalogStore.sounds.filter { item in
            if selectedCategory == "All" { return true }
            if selectedCategory == "Favorites" { return projectStore.favoriteSoundIds.contains(item.id) }
            return item.category == selectedCategory
        }
    }

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                Text("Dr Audio Sounds")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(DrAudioTheme.textPrimary)
                    .padding(.horizontal)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(categories, id: \.self) { cat in
                            Button {
                                selectedCategory = cat
                            } label: {
                                Text(cat)
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 40)
                                    .background(selectedCategory == cat ? DrAudioTheme.indigo : DrAudioTheme.panel)
                                    .foregroundColor(DrAudioTheme.textPrimary)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .padding(.horizontal)
                }

                List {
                    ForEach(filteredSounds) { item in
                        HStack(spacing: 12) {
                            Button {
                                if playingSoundId == item.id && audioEngine.isPlaying {
                                    audioEngine.stopPlayback()
                                    playingSoundId = nil
                                } else if let url = catalogStore.bundleURL(for: item.file) {
                                    audioEngine.previewSingleFile(url: url)
                                    playingSoundId = item.id
                                }
                            } label: {
                                Image(systemName: (playingSoundId == item.id && audioEngine.isPlaying) ? "stop.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 36))
                                    .foregroundColor(DrAudioTheme.playGreen)
                            }
                            .frame(minWidth: 44, minHeight: 44)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name)
                                    .font(.headline)
                                    .foregroundColor(DrAudioTheme.textPrimary)
                                Text("\(item.category) • \(item.bpm) BPM • \(item.key)")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundColor(DrAudioTheme.textSecondary)
                            }

                            Spacer()

                            Button {
                                projectStore.toggleFavorite(soundId: item.id)
                            } label: {
                                Image(systemName: projectStore.favoriteSoundIds.contains(item.id) ? "heart.fill" : "heart")
                                    .foregroundColor(projectStore.favoriteSoundIds.contains(item.id) ? DrAudioTheme.recordRed : DrAudioTheme.textSecondary)
                            }
                            .frame(minWidth: 44, minHeight: 44)

                            Button {
                                var proj = projectStore.createNewProject(title: item.name, bpm: Double(item.bpm), initialTrackType: .voice)
                                proj.tracks[0].audioClips.append(
                                    AudioClip(
                                        name: item.name,
                                        relativeAudioPath: "bundle://\(item.file)",
                                        startTimeSec: 0,
                                        durationSec: item.durationSec
                                    )
                                )
                                projectStore.saveProject(proj)
                                onCreateProjectWithSound(proj)
                            } label: {
                                Text("Use")
                                    .font(.subheadline.bold())
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 36)
                                    .background(DrAudioTheme.indigo)
                                    .foregroundColor(.white)
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(10)
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .listRowBackground(DrAudioTheme.canvas)
                        .listRowSeparator(.hidden)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            .padding(.top, 8)
        }
    }
}
