import SwiftUI

struct RootTabView: View {
    @EnvironmentObject var projectStore: ProjectStore
    @State private var selectedTab: Int = 0
    @State private var activeProject: StudioProject? = nil

    var body: some View {
        NavigationStack {
            TabView(selection: $selectedTab) {
                ProjectsHomeView(onOpenProject: { project in
                    activeProject = project
                })
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }
                .tag(0)

                SoundsBrowserView(onCreateProjectWithSound: { project in
                    activeProject = project
                })
                .tabItem {
                    Label("Sounds", systemImage: "waveform")
                }
                .tag(1)

                AutoTuneStandaloneTab(onOpenProject: { project in
                    activeProject = project
                })
                .tabItem {
                    Label("AutoTune", systemImage: "waveform.and.mic")
                }
                .tag(2)

                ToolsHubView(onOpenProject: { project in
                    activeProject = project
                })
                .tabItem {
                    Label("Tools", systemImage: "slider.horizontal.3")
                }
                .tag(3)

                MyExportsProjectsView(onOpenProject: { project in
                    activeProject = project
                })
                .tabItem {
                    Label("My Projects", systemImage: "folder.fill")
                }
                .tag(4)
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
