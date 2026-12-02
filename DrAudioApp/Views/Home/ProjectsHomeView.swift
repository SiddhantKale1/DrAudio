import SwiftUI

struct ProjectsHomeView: View {
    @EnvironmentObject var projectStore: ProjectStore
    let onOpenProject: (StudioProject) -> Void

    @State private var searchText: String = ""
    @State private var showNewSheet: Bool = false
    @State private var showSongStarter: Bool = false
    @State private var showSplitter: Bool = false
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

                    // Quick Launch Hero Strip (BandLab-style Create Hub, 100% Local)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("QUICK STUDIO LAUNCH")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(DrAudioTheme.textSecondary)

                        HStack(spacing: 10) {
                            quickTile(
                                title: "Record",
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
                                title: "SongStarter",
                                subtitle: "4-Track Beat",
                                icon: "sparkles",
                                accent: DrAudioTheme.indigo
                            ) {
                                showSongStarter = true
                            }

                            quickTile(
                                title: "Splitter",
                                subtitle: "4 Stems AI/DSP",
                                icon: "scissors",
                                accent: DrAudioTheme.amber
                            ) {
                                showSplitter = true
                            }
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

                    // Projects Section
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
                            Text("Everything saves privately on your iPhone—vocals, MIDI instruments, drum patterns, and mastered WAV exports.")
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
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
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

                    Text("Smart Local Starters")
                        .font(.subheadline.bold())
                        .foregroundColor(DrAudioTheme.textSecondary)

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
