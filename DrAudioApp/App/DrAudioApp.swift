import SwiftUI

@main
struct DrAudioApp: App {
    @StateObject private var projectStore = ProjectStore()
    @StateObject private var catalogStore = SoundCatalogStore()
    @StateObject private var audioEngine = AudioEngineManager()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(projectStore)
                .environmentObject(catalogStore)
                .environmentObject(audioEngine)
                .preferredColorScheme(.dark)
        }
    }
}
