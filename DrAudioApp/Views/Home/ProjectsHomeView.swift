import SwiftUI
import PhotosUI

struct ProjectsHomeView: View {
    @EnvironmentObject var projectStore: ProjectStore
    let onOpenProject: (StudioProject) -> Void

    @State private var searchText: String = ""
    @State private var showNewSheet: Bool = false
    @State private var showSongStarter: Bool = false
    @State private var showSplitter: Bool = false
    @State private var showFilesImporter: Bool = false
    @State private var pickedGalleryItem: PhotosPickerItem? = nil
    @State private var isImportingMedia: Bool = false
    @State private var importError: String? = nil
    @State private var renameTarget: StudioProject? = nil
    @State private var renameDraft: String = ""

    private var filteredProjects: [StudioProject] {
        if searchText.trimmingCharacters(in: .whitespaces).isEmpty {
            return projectStore.projects
        }
        return projectStore.projects.filter {
            $0.title.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Branded Top Bar
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(DrAudioTheme.playGreen)
                                    .frame(width: 9, height: 9)
                                Text("DR AUDIO")
                                    .font(.system(size: 24, weight: .black, design: .rounded))
                                    .tracking(1.1)
                                    .foregroundColor(DrAudioTheme.textPrimary)
                            }
                            Text("On-Device Studio • \(projectStore.formattedStorageUsage())")
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundColor(DrAudioTheme.textSecondary)
                        }
                        Spacer()
                        Button {
                            showNewSheet = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                Text("Create")
                            }
                            .font(.system(size: 14, weight: .bold))
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(DrAudioTheme.playGreen)
                            .foregroundColor(.black)
                            .clipShape(Capsule())
                        }
                    }

                    // Quick Launch Hero Strip
                    VStack(alignment: .leading, spacing: 12) {
                        Text("QUICK STUDIO LAUNCH")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(DrAudioTheme.textSecondary)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            quickTile(
                                title: "Record Vocal",
                                subtitle: "AutoPitch + FX",
                                icon: "mic.fill",
                                accent: DrAudioTheme.recordRed
                            ) {
                                let p = projectStore.createNewProject(
                                    title: "Vocal Session \(projectStore.projects.count + 1)",
                                    initialTrackType: .voice
                                )
                                onOpenProject(p)
                            }

                            quickTile(
                                title: "Import Files",
                                subtitle: "Audio or Video",
                                icon: "folder.badge.plus",
                                accent: DrAudioTheme.muteCyan
                            ) {
                                showFilesImporter = true
                            }

                            PhotosPicker(selection: $pickedGalleryItem, matching: .videos, photoLibrary: .shared()) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Image(systemName: "photo.on.rectangle")
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(DrAudioTheme.playGreen)
                                        .frame(width: 34, height: 34)
                                        .background(DrAudioTheme.playGreen.opacity(0.18))
                                        .clipShape(RoundedRectangle(cornerRadius: 9))
                                    Text("Import Gallery")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(DrAudioTheme.textPrimary)
                                        .lineLimit(1)
                                    Text("Extract Video Audio")
                                        .font(.system(size: 10))
                                        .foregroundColor(DrAudioTheme.textSecondary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
                                .padding(10)
                                .background(DrAudioTheme.surface.opacity(0.88))
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(DrAudioTheme.border))
                            }

                            quickTile(
                                title: "SongStarter",
                                subtitle: "4-Track Beat",
                                icon: "sparkles",
                                accent: DrAudioTheme.indigo
                            ) {
                                showSongStarter = true
                            }
                        }

                        Button {
                            showSplitter = true
                        } label: {
                            HStack {
                                Image(systemName: "scissors")
                                    .foregroundColor(DrAudioTheme.amber)
                                Text("Stem Splitter — Separate Vocals, Drums, Bass & Other")
                                    .font(.caption.bold())
                                    .foregroundColor(DrAudioTheme.textPrimary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundColor(DrAudioTheme.textSecondary)
                            }
                            .padding(12)
                            .background(DrAudioTheme.surface.opacity(0.88))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(DrAudioTheme.border))
                        }
                    }
                    .padding(14)
                    .background(DrAudioTheme.heroGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(DrAudioTheme.border))

                    // Search Bar
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(DrAudioTheme.textSecondary)
                        TextField("Search local projects...", text: $searchText)
                            .foregroundColor(DrAudioTheme.textPrimary)
                        if !searchText.isEmpty {
                            Button { searchText = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(DrAudioTheme.textSecondary)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(DrAudioTheme.border))

                    HStack {
                        Text("YOUR PROJECTS (\(filteredProjects.count))")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(DrAudioTheme.textSecondary)
                        Spacer()
                    }

                    if filteredProjects.isEmpty {
                        VStack(spacing: 14) {
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 44))
                                .foregroundColor(DrAudioTheme.indigo)
                            Text("Start Your First Track")
                                .font(.headline)
                                .foregroundColor(DrAudioTheme.textPrimary)
                            Text("Record vocals, import audio/video from Gallery or Files, or generate a SongStarter beat—100% locally.")
                                .font(.caption)
                                .foregroundColor(DrAudioTheme.textSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 16)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 36)
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(DrAudioTheme.border))
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(filteredProjects) { project in
                                ProjectCardRow(
                                    project: project,
                                    onOpen: { onOpenProject(project) },
                                    onDuplicate: { projectStore.duplicateProject(project) },
                                    onRename: {
                                        renameTarget = project
                                        renameDraft = project.title
                                    },
                                    onDelete: { projectStore.deleteProject(project) }
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }

            if isImportingMedia {
                Color.black.opacity(0.6).ignoresSafeArea()
                VStack(spacing: 12) {
                    ProgressView().tint(DrAudioTheme.playGreen)
                    Text("Extracting & Converting Audio...")
                        .font(.subheadline.bold())
                        .foregroundColor(.white)
                }
                .padding(24)
                .background(DrAudioTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: pickedGalleryItem) { _, item in
            guard let item else { return }
            Task {
                await importFromGallery(item)
                pickedGalleryItem = nil
            }
        }
        .fileImporter(
            isPresented: $showFilesImporter,
            allowedContentTypes: MediaImportService.allowedImportTypes,
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let src = urls.first {
                Task { await importFromFiles(src) }
            }
        }
        .sheet(isPresented: $showNewSheet) {
            NewProjectQuickSheet(
                onSelectTrackType: { type in
                    showNewSheet = false
                    let created = projectStore.createNewProject(title: "Track \(projectStore.projects.count + 1)", initialTrackType: type)
                    onOpenProject(created)
                },
                onOpenSongStarter: {
                    showNewSheet = false
                    showSongStarter = true
                },
                onOpenSplitter: {
                    showNewSheet = false
                    showSplitter = true
                },
                onImportFiles: {
                    showNewSheet = false
                    showFilesImporter = true
                }
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showSongStarter) {
            NavigationStack {
                SongStarterView { project in
                    showSongStarter = false
                    projectStore.saveProject(project)
                    onOpenProject(project)
                }
            }
        }
        .sheet(isPresented: $showSplitter) {
            NavigationStack {
                StemSplitterView { project in
                    showSplitter = false
                    projectStore.saveProject(project)
                    onOpenProject(project)
                }
            }
        }
        .alert("Import Failed", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "Could not extract audio from the selected file.")
        }
        .alert("Rename Project", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Title", text: $renameDraft)
            Button("Save") {
                if var p = renameTarget {
                    p.title = renameDraft.trimmingCharacters(in: .whitespaces).isEmpty ? p.title : renameDraft
                    projectStore.saveProject(p)
                }
                renameTarget = nil
            }
            Button("Cancel", role: .cancel) { renameTarget = nil }
        }
    }

    private func importFromFiles(_ url: URL) async {
        isImportingMedia = true
        let projId = UUID()
        let audioDir = projectStore.projectAudioFolder(for: projId)
        if let res = await MediaImportService.convertToStudioWav(sourceURL: url, destinationDirectory: audioDir) {
            let track = StudioTrack(
                name: res.displayName,
                type: .voice,
                colorHex: DrAudioTheme.trackColors[0],
                audioClips: [AudioClip(name: res.displayName, relativeAudioPath: "audio/\(res.wavURL.lastPathComponent)", startTimeSec: 0, durationSec: res.durationSeconds)]
            )
            let proj = StudioProject(id: projId, title: res.displayName, tracks: [track])
            projectStore.saveProject(proj)
            isImportingMedia = false
            onOpenProject(proj)
        } else {
            isImportingMedia = false
            importError = "No playable audio track found in \(url.lastPathComponent)."
        }
    }

    private func importFromGallery(_ item: PhotosPickerItem) async {
        isImportingMedia = true
        let projId = UUID()
        let audioDir = projectStore.projectAudioFolder(for: projId)
        if let res = await MediaImportService.importFromPhotosPicker(item, destinationDirectory: audioDir) {
            let track = StudioTrack(
                name: "Gallery Audio",
                type: .voice,
                colorHex: DrAudioTheme.trackColors[2],
                audioClips: [AudioClip(name: res.displayName, relativeAudioPath: "audio/\(res.wavURL.lastPathComponent)", startTimeSec: 0, durationSec: res.durationSeconds)]
            )
            let proj = StudioProject(id: projId, title: "Gallery Import \(projectStore.projects.count + 1)", tracks: [track])
            projectStore.saveProject(proj)
            isImportingMedia = false
            onOpenProject(proj)
        } else {
            isImportingMedia = false
            importError = "Could not extract audio from that Gallery video."
        }
    }

    private func quickTile(title: String, subtitle: String, icon: String, accent: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(accent)
                    .frame(width: 34, height: 34)
                    .background(accent.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(DrAudioTheme.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundColor(DrAudioTheme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .padding(10)
            .background(DrAudioTheme.surface.opacity(0.88))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(DrAudioTheme.border))
        }
    }
}

private struct ProjectCardRow: View {
    let project: StudioProject
    let onOpen: () -> Void
    let onDuplicate: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    let accent = Color(hex: project.tracks.first?.colorHex ?? "10E58A")
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(DrAudioTheme.surfaceElevated)
                        WaveformBarsView(seed: abs(project.id.hashValue % 97), color: accent, barCount: 10)
                            .padding(8)
                    }
                    .frame(width: 56, height: 56)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent.opacity(0.45)))

                    VStack(alignment: .leading, spacing: 5) {
                        Text(project.title)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(DrAudioTheme.textPrimary)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            badge("\(Int(project.bpm)) BPM", color: DrAudioTheme.playGreen)
                            badge("\(project.key.rawValue) \(project.scale.rawValue)", color: DrAudioTheme.indigo)
                            Text("\(project.tracks.count) trk")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(DrAudioTheme.textSecondary)
                        }
                    }
                    Spacer()
                }
            }

            Menu {
                Button(action: onOpen) { Label("Open Studio", systemImage: "slider.horizontal.3") }
                Button(action: onRename) { Label("Rename", systemImage: "pencil") }
                Button(action: onDuplicate) { Label("Duplicate", systemImage: "doc.on.doc") }
                Divider()
                Button(role: .destructive, action: onDelete) { Label("Delete", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.bold())
                    .foregroundColor(DrAudioTheme.textSecondary)
                    .frame(width: 44, height: 44)
            }
        }
        .padding(12)
        .background(DrAudioTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(DrAudioTheme.border))
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.16))
            .foregroundColor(color)
            .clipShape(Capsule())
    }
}

private struct NewProjectQuickSheet: View {
    let onSelectTrackType: (TrackType) -> Void
    let onOpenSongStarter: () -> Void
    let onOpenSplitter: () -> Void
    let onImportFiles: () -> Void

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("New Studio Session")
                        .font(.title2.bold())
                        .foregroundColor(DrAudioTheme.textPrimary)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(TrackType.allCases) { type in
                            Button {
                                onSelectTrackType(type)
                            } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: type.iconName)
                                        .font(.title2)
                                        .foregroundColor(DrAudioTheme.playGreen)
                                    Text(type.rawValue)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(DrAudioTheme.textPrimary)
                                }
                                .frame(maxWidth: .infinity, minHeight: 88)
                                .background(DrAudioTheme.panel)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(DrAudioTheme.border))
                            }
                        }
                    }

                    Button(action: onImportFiles) {
                        HStack {
                            Image(systemName: "folder.badge.plus").foregroundColor(DrAudioTheme.muteCyan)
                            VStack(alignment: .leading) {
                                Text("Import Audio or Video from Files").font(.headline).foregroundColor(DrAudioTheme.textPrimary)
                                Text("MP4, MOV, MP3, M4A, WAV supported").font(.caption).foregroundColor(DrAudioTheme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundColor(DrAudioTheme.textSecondary)
                        }
                        .padding()
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    Button(action: onOpenSongStarter) {
                        HStack {
                            Image(systemName: "sparkles").foregroundColor(DrAudioTheme.indigo)
                            VStack(alignment: .leading) {
                                Text("SongStarter").font(.headline).foregroundColor(DrAudioTheme.textPrimary)
                                Text("Generate chords, bass, melody & drums offline").font(.caption).foregroundColor(DrAudioTheme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundColor(DrAudioTheme.textSecondary)
                        }
                        .padding()
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    Button(action: onOpenSplitter) {
                        HStack {
                            Image(systemName: "scissors").foregroundColor(DrAudioTheme.amber)
                            VStack(alignment: .leading) {
                                Text("Stem Splitter").font(.headline).foregroundColor(DrAudioTheme.textPrimary)
                                Text("Separate Vocals, Drums, Bass & Other locally").font(.caption).foregroundColor(DrAudioTheme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundColor(DrAudioTheme.textSecondary)
                        }
                        .padding()
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding()
            }
        }
    }
}
