import SwiftUI

struct RootTabView: View {
    @State private var selectedTab: Int = 0
    @State private var activeProject: StudioProject? = nil

    var body: some View {
        NavigationStack {
            TabView(selection: $selectedTab) {
                ProjectsHomeView(onOpenProject: { project in
                    activeProject = project
                })
                .tabItem {
                    Label("Projects", systemImage: "music.note.list")
                }
                .tag(0)

                SoundsBrowserView(onCreateProjectWithSound: { project in
                    activeProject = project
                })
                .tabItem {
                    Label("Sounds", systemImage: "waveform")
                }
                .tag(1)

                ToolsHubView(onOpenProject: { project in
                    activeProject = project
                })
                .tabItem {
                    Label("Tools", systemImage: "slider.horizontal.3")
                }
                .tag(2)
            }
            .tint(DrAudioTheme.indigo)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationDestination(item: $activeProject) { project in
                StudioView(project: project)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DrAudioTheme.canvas.ignoresSafeArea())
    }
}
