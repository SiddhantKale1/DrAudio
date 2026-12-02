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
                    .font(.system(size: 26, weight: .black, design: .rounded))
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
                                    .frame(minHeight: 38)
                                    .background(selectedCategory == cat ? DrAudioTheme.indigo : DrAudioTheme.panel)
                                    .foregroundColor(DrAudioTheme.textPrimary)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .padding(.horizontal)
                }

                ScrollView {
                    LazyVStack(spacing: 10) {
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

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.name)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(DrAudioTheme.textPrimary)
                                        .lineLimit(1)

                                    HStack(spacing: 6) {
                                        Text(item.category)
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(DrAudioTheme.panel)
                                            .foregroundColor(DrAudioTheme.textSecondary)
                                            .clipShape(Capsule())
                                        Text("\(item.bpm) BPM • \(item.key)")
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundColor(DrAudioTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Button {
                                    projectStore.toggleFavorite(soundId: item.id)
                                } label: {
                                    Image(systemName: projectStore.favoriteSoundIds.contains(item.id) ? "heart.fill" : "heart")
                                        .foregroundColor(projectStore.favoriteSoundIds.contains(item.id) ? DrAudioTheme.recordRed : DrAudioTheme.textSecondary)
                                }
                                .frame(width: 36, height: 44)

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
                                        .font(.caption.bold())
                                        .padding(.horizontal, 14)
                                        .frame(minHeight: 36)
                                        .background(DrAudioTheme.indigo)
                                        .foregroundColor(.white)
                                        .clipShape(Capsule())
                                }
                            }
                            .padding(12)
                            .background(DrAudioTheme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(DrAudioTheme.border))
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 20)
                }
            }
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
