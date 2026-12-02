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

            VStack(spacing: 12) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Dr Audio")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundColor(DrAudioTheme.textPrimary)
                        Text("Offline Device Storage • \(projectStore.formattedStorageUsage())")
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundColor(DrAudioTheme.textSecondary)
                    }
                    Spacer()
                    Button {
                        showNewSheet = true
                    } label: {
                        Label("New", systemImage: "plus")
                            .font(.system(size: 15, weight: .semibold))
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(DrAudioTheme.playGreen)
                            .foregroundColor(.black)
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal)

                // Search bar
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(DrAudioTheme.textSecondary)
                    TextField("Search local projects...", text: $searchText)
                        .foregroundColor(DrAudioTheme.textPrimary)
                }
                .padding(12)
                .background(DrAudioTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(DrAudioTheme.border))
                .padding(.horizontal)

                if filteredProjects.isEmpty {
                    Spacer()
                    VStack(spacing: 14) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 48))
                            .foregroundColor(DrAudioTheme.indigo)
                        Text("No Local Projects Yet")
                            .font(.title3.bold())
                            .foregroundColor(DrAudioTheme.textPrimary)
                        Text("Start a blank multitrack session, generate ideas with SongStarter, or split a song into stems.")
                            .font(.subheadline)
                            .foregroundColor(DrAudioTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                        HStack(spacing: 12) {
                            Button("Blank Track") { showNewSheet = true }
                                .buttonStyle(.borderedProminent)
                                .tint(DrAudioTheme.indigo)
                            Button("SongStarter") { showSongStarter = true }
                                .buttonStyle(.bordered)
                                .tint(DrAudioTheme.playGreen)
                        }
                    }
                    Spacer()
                } else {
                    List {
                        ForEach(filteredProjects) { project in
                            Button {
                                onOpenProject(project)
                            } label: {
                                ProjectCardRow(project: project)
                            }
                            .listRowBackground(DrAudioTheme.canvas)
                            .listRowSeparator(.hidden)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    projectStore.deleteProject(project)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                Button {
                                    projectStore.duplicateProject(project)
                                } label: {
                                    Label("Duplicate", systemImage: "doc.on.doc")
                                }
                                .tint(DrAudioTheme.indigo)
                                Button {
                                    renameTarget = project
                                    renameDraft = project.title
                                } label: {
                                    Label("Rename", systemImage: "pencil")
                                }
                                .tint(DrAudioTheme.amber)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .padding(.top, 8)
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
}

private struct ProjectCardRow: View {
    let project: StudioProject

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 10)
                .fill(
                    LinearGradient(
                        colors: [DrAudioTheme.indigo, Color(hex: project.tracks.first?.colorHex ?? "22C55E")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 52, height: 52)
                .overlay(
                    Image(systemName: "waveform")
                        .font(.title3.bold())
                        .foregroundColor(.white)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(project.title)
                    .font(.headline)
                    .foregroundColor(DrAudioTheme.textPrimary)
                HStack(spacing: 8) {
                    Text("\(Int(project.bpm)) BPM")
                    Text("•")
                    Text("\(project.key.rawValue) \(project.scale.rawValue)")
                    Text("•")
                    Text("\(project.tracks.count) tracks")
                }
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(DrAudioTheme.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundColor(DrAudioTheme.textSecondary)
        }
        .padding(14)
        .background(DrAudioTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(DrAudioTheme.border))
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
                    Text("Create New Project")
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
                        .font(.headline)
                        .foregroundColor(DrAudioTheme.textSecondary)

                    Button(action: onOpenSongStarter) {
                        HStack {
                            Image(systemName: "sparkles")
                                .foregroundColor(DrAudioTheme.indigo)
                            VStack(alignment: .leading) {
                                Text("SongStarter")
                                    .font(.headline)
                                    .foregroundColor(DrAudioTheme.textPrimary)
                                Text("Generate chords, bass, melody & drums locally")
                                    .font(.caption)
                                    .foregroundColor(DrAudioTheme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundColor(DrAudioTheme.textSecondary)
                        }
                        .padding()
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    Button(action: onOpenSplitter) {
                        HStack {
                            Image(systemName: "scissors")
                                .foregroundColor(DrAudioTheme.amber)
                            VStack(alignment: .leading) {
                                Text("Stem Splitter")
                                    .font(.headline)
                                    .foregroundColor(DrAudioTheme.textPrimary)
                                Text("Separate Vocals, Drums, Bass & Other on-device")
                                    .font(.caption)
                                    .foregroundColor(DrAudioTheme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundColor(DrAudioTheme.textSecondary)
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
