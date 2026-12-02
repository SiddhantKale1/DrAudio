import Foundation

@MainActor
final class ProjectStore: ObservableObject {
    @Published var projects: [StudioProject] = []
    @Published var favoriteSoundIds: Set<String> = []
    @Published var storageUsageBytes: Int64 = 0

    private let fm = FileManager.default
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    var rootDirectory: URL {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("DrAudio", isDirectory: true)
    }

    var projectsDirectory: URL {
        rootDirectory.appendingPathComponent("Projects", isDirectory: true)
    }

    var exportsDirectory: URL {
        rootDirectory.appendingPathComponent("Exports", isDirectory: true)
    }

    var userSamplesDirectory: URL {
        rootDirectory.appendingPathComponent("UserSamples", isDirectory: true)
    }

    init() {
        ensureDirectories()
        loadAllProjects()
        loadFavorites()
        recalculateStorage()
    }

    func ensureDirectories() {
        try? fm.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: projectsDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: exportsDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: userSamplesDirectory, withIntermediateDirectories: true)
    }

    func projectFolder(for projectId: UUID) -> URL {
        projectsDirectory.appendingPathComponent(projectId.uuidString, isDirectory: true)
    }

    func projectAudioFolder(for projectId: UUID) -> URL {
        projectFolder(for: projectId).appendingPathComponent("audio", isDirectory: true)
    }

    func resolveAudioURL(projectId: UUID, relativePath: String) -> URL {
        if relativePath.hasPrefix("bundle://") {
            let trimmed = String(relativePath.dropFirst("bundle://".count))
            if let url = Bundle.main.resourceURL?.appendingPathComponent(trimmed) {
                return url
            }
        }
        return projectFolder(for: projectId).appendingPathComponent(relativePath)
    }

    func loadAllProjects() {
        guard let folders = try? fm.contentsOfDirectory(
            at: projectsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            projects = []
            return
        }
        var loaded: [StudioProject] = []
        for folder in folders {
            let jsonURL = folder.appendingPathComponent("project.json")
            if let data = try? Data(contentsOf: jsonURL),
               let project = try? decoder.decode(StudioProject.self, from: data) {
                loaded.append(project)
            }
        }
        projects = loaded.sorted { $0.updatedAt > $1.updatedAt }
    }

    func saveProject(_ project: StudioProject) {
        var updated = project
        updated.updatedAt = Date()
        let folder = projectFolder(for: updated.id)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try? fm.createDirectory(at: projectAudioFolder(for: updated.id), withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("project.json")
        if let data = try? encoder.encode(updated) {
            try? data.write(to: url, options: .atomic)
        }
        if let idx = projects.firstIndex(where: { $0.id == updated.id }) {
            projects[idx] = updated
        } else {
            projects.insert(updated, at: 0)
        }
        projects.sort { $0.updatedAt > $1.updatedAt }
        recalculateStorage()
    }

    func createNewProject(title: String = "Untitled Track", bpm: Double = 120, initialTrackType: TrackType = .voice) -> StudioProject {
        let color = DrAudioTheme.trackColors[0]
        let track = StudioTrack(
            name: initialTrackType.rawValue,
            type: initialTrackType,
            colorHex: color,
            isArmed: initialTrackType == .voice || initialTrackType == .guitar
        )
        let project = StudioProject(
            title: title,
            bpm: bpm,
            tracks: [track]
        )
        saveProject(project)
        return project
    }

    func duplicateProject(_ project: StudioProject) {
        var copy = project
        copy.id = UUID()
        copy.title = "\(project.title) Copy"
        copy.createdAt = Date()
        copy.updatedAt = Date()

        let srcFolder = projectFolder(for: project.id)
        let dstFolder = projectFolder(for: copy.id)
        try? fm.copyItem(at: srcFolder, to: dstFolder)
        saveProject(copy)
    }

    func deleteProject(_ project: StudioProject) {
        try? fm.removeItem(at: projectFolder(for: project.id))
        projects.removeAll { $0.id == project.id }
        recalculateStorage()
    }

    func importAudioFile(into projectId: UUID, from sourceURL: URL) -> URL? {
        let audioDir = projectAudioFolder(for: projectId)
        try? fm.createDirectory(at: audioDir, withIntermediateDirectories: true)
        let safeName = "\(UUID().uuidString.prefix(8))_\(sourceURL.lastPathComponent)"
        let dest = audioDir.appendingPathComponent(safeName)
        let didStart = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didStart { sourceURL.stopAccessingSecurityScopedResource() }
        }
        do {
            if fm.fileExists(atPath: dest.path) {
                try fm.removeItem(at: dest)
            }
            try fm.copyItem(at: sourceURL, to: dest)
            recalculateStorage()
            return dest
        } catch {
            return nil
        }
    }

    func toggleFavorite(soundId: String) {
        if favoriteSoundIds.contains(soundId) {
            favoriteSoundIds.remove(soundId)
        } else {
            favoriteSoundIds.insert(soundId)
        }
        UserDefaults.standard.set(Array(favoriteSoundIds), forKey: "dr_audio_favorites")
    }

    private func loadFavorites() {
        let arr = UserDefaults.standard.stringArray(forKey: "dr_audio_favorites") ?? []
        favoriteSoundIds = Set(arr)
    }

    func recalculateStorage() {
        var total: Int64 = 0
        if let enumerator = fm.enumerator(at: rootDirectory, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let fileURL as URL in enumerator {
                if let vals = try? fileURL.resourceValues(forKeys: [.fileSizeKey]),
                   let size = vals.fileSize {
                    total += Int64(size)
                }
            }
        }
        storageUsageBytes = total
    }

    func formattedStorageUsage() -> String {
        ByteCountFormatter.string(fromByteCount: storageUsageBytes, countStyle: .file)
    }

    func listExportedFiles() -> [URL] {
        guard let files = try? fm.contentsOfDirectory(
            at: exportsDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return files.sorted {
            let d0 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let d1 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return d0 > d1
        }
    }

    func deleteExportedFile(_ url: URL) {
        try? fm.removeItem(at: url)
        recalculateStorage()
    }
}
