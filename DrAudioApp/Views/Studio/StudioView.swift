import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct StudioView: View {
    @EnvironmentObject var projectStore: ProjectStore
    @EnvironmentObject var catalogStore: SoundCatalogStore
    @EnvironmentObject var audioEngine: AudioEngineManager

    @State var project: StudioProject
    @State private var selectedTrackId: UUID? = nil
    @State private var selectedClipId: UUID? = nil
    @State private var viewMode: StudioViewMode = .timeline
    @State private var activeEditorSheet: ActiveEditorSheet? = nil
    @State private var showAddTrackSheet: Bool = false
    @State private var showTempoKeyPopover: Bool = false
    @State private var showImportPicker: Bool = false
    @State private var showPaletteSheet: Bool = false
    @State private var showMasteringSheet: Bool = false
    @State private var showPitchStretchSheet: Bool = false
    @State private var showTrimFadeMoveSheet: Bool = false
    @State private var showTakesSheet: Bool = false
    @State private var tapTimestamps: [Date] = []
    @State private var timelineZoom: CGFloat = 1.0
    @State private var undoStack: [StudioProject] = []
    @State private var redoStack: [StudioProject] = []
    @State private var showMicDeniedAlert: Bool = false
    @State private var pickedGalleryItem: PhotosPickerItem? = nil
    @State private var showGalleryPickerSheet: Bool = false
    @State private var isImportingMedia: Bool = false
    @State private var importError: String? = nil

    enum StudioViewMode: String, CaseIterable {
        case timeline = "Arrange"
        case mixer = "Mixer"
    }

    enum ActiveEditorSheet: Identifiable {
        case autoPitch(UUID)
        case fxRack(UUID)
        case instrument(UUID)
        case drumMachine(UUID)
        case sampler(UUID)
        case looper(UUID)

        var id: String {
            switch self {
            case .autoPitch(let id): return "ap_\(id)"
            case .fxRack(let id): return "fx_\(id)"
            case .instrument(let id): return "inst_\(id)"
            case .drumMachine(let id): return "drum_\(id)"
            case .sampler(let id): return "smp_\(id)"
            case .looper(let id): return "loop_\(id)"
            }
        }
    }

    private var selectedTrackIndex: Int? {
        if let sid = selectedTrackId {
            return project.tracks.firstIndex(where: { $0.id == sid })
        }
        return project.tracks.isEmpty ? nil : 0
    }

    var body: some View {
        GeometryReader { geo in
            let headerWidth: CGFloat = geo.size.width < 395 ? 114 : 134
            ZStack {
                DrAudioTheme.canvas.ignoresSafeArea()

                VStack(spacing: 0) {
                    topHeaderBar
                    Divider().overlay(DrAudioTheme.border)

                    if viewMode == .timeline {
                        timelineWorkspace(headerWidth: headerWidth)
                    } else {
                        mixerWorkspace
                    }

                    if let clipId = selectedClipId, let tidx = selectedTrackIndex,
                       let cidx = project.tracks[tidx].audioClips.firstIndex(where: { $0.id == clipId }) {
                        floatingClipToolbar(trackIndex: tidx, clipIndex: cidx)
                    }

                    Divider().overlay(DrAudioTheme.border)
                    bottomTransportBar(isCompact: geo.size.width < 395)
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

                if audioEngine.countdownSecondsRemaining > 0 {
                    Color.black.opacity(0.65).ignoresSafeArea()
                    Text("\(audioEngine.countdownSecondsRemaining)")
                        .font(.system(size: 84, weight: .black, design: .rounded))
                        .foregroundColor(DrAudioTheme.recordRed)
                }
            }
        }
        .onChange(of: project.tracks) { _, _ in
            audioEngine.updateLiveTrackMix(project: project)
        }
        .onChange(of: audioEngine.masterVolume) { _, _ in
            audioEngine.updateLiveTrackMix(project: project)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button {
                    showTempoKeyPopover = true
                } label: {
                    VStack(spacing: 1) {
                        Text(project.title)
                            .font(.subheadline.bold())
                            .foregroundColor(DrAudioTheme.textPrimary)
                            .lineLimit(1)
                        Text("\(Int(project.bpm)) BPM • \(project.key.rawValue) \(project.scale.rawValue)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(DrAudioTheme.playGreen)
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showMasteringSheet = true } label: {
                        Label("Master & Export WAV", systemImage: "dial.high.fill")
                    }
                    Button { showPaletteSheet = true } label: {
                        Label("Palette Compatible Loops", systemImage: "sparkles.rectangle.stack")
                    }
                    Button { showImportPicker = true } label: {
                        Label("Import Audio/Video (Files)", systemImage: "folder.badge.plus")
                    }
                    Button { showGalleryPickerSheet = true } label: {
                        Label("Import Video Audio (Gallery)", systemImage: "photo.on.rectangle")
                    }
                    Toggle("Live Headphone Monitor", isOn: $audioEngine.liveMonitoringEnabled)
                    Toggle("3s Recording Countdown", isOn: $audioEngine.countdown3SecEnabled)
                    Toggle("1-Bar Count-In", isOn: $audioEngine.countInEnabled)
                    Button {
                        projectStore.saveProject(project)
                    } label: {
                        Label("Save Project", systemImage: "internaldrive")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .foregroundColor(DrAudioTheme.textPrimary)
                }
            }
        }
        .onAppear {
            if selectedTrackId == nil { selectedTrackId = project.tracks.first?.id }
        }
        .onDisappear {
            audioEngine.stopPlayback()
            projectStore.saveProject(project)
        }
        .sheet(isPresented: $showTempoKeyPopover) {
            tempoAndKeySheet.presentationDetents([.medium])
        }
        .sheet(isPresented: $showAddTrackSheet) {
            addTrackSheet.presentationDetents([.medium])
        }
        .sheet(isPresented: $showMasteringSheet) {
            NavigationStack {
                MasteringView(project: $project) { _ in }
            }
        }
        .sheet(isPresented: $showPaletteSheet) {
            paletteSheet.presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showPitchStretchSheet) {
            if let tidx = selectedTrackIndex,
               let cid = selectedClipId,
               let cidx = project.tracks[tidx].audioClips.firstIndex(where: { $0.id == cid }) {
                pitchAndStretchSheet(trackIndex: tidx, clipIndex: cidx)
                    .presentationDetents([.medium])
            }
        }
        .sheet(isPresented: $showTrimFadeMoveSheet) {
            if let tidx = selectedTrackIndex,
               let cid = selectedClipId,
               let cidx = project.tracks[tidx].audioClips.firstIndex(where: { $0.id == cid }) {
                trimFadeMoveSheet(trackIndex: tidx, clipIndex: cidx)
                    .presentationDetents([.medium, .large])
            }
        }
        .sheet(isPresented: $showTakesSheet) {
            if let tidx = selectedTrackIndex,
               let cid = selectedClipId,
               let cidx = project.tracks[tidx].audioClips.firstIndex(where: { $0.id == cid }) {
                takesSheet(trackIndex: tidx, clipIndex: cidx)
                    .presentationDetents([.medium])
            }
        }
        .sheet(item: $activeEditorSheet) { sheet in
            NavigationStack {
                editorDestination(for: sheet)
            }
        }
        .fileImporter(
            isPresented: $showImportPicker,
            allowedContentTypes: MediaImportService.allowedImportTypes,
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let src = urls.first {
                Task {
                    isImportingMedia = true
                    let audioDir = projectStore.projectAudioFolder(for: project.id)
                    if let res = await MediaImportService.convertToStudioWav(sourceURL: src, destinationDirectory: audioDir) {
                        pushUndo()
                        let targetIdx = selectedTrackIndex ?? 0
                        if project.tracks.indices.contains(targetIdx) {
                            project.tracks[targetIdx].audioClips.append(
                                AudioClip(
                                    name: res.displayName,
                                    relativeAudioPath: "audio/\(res.wavURL.lastPathComponent)",
                                    startTimeSec: audioEngine.playheadSeconds,
                                    durationSec: res.durationSeconds
                                )
                            )
                            projectStore.saveProject(project)
                        }
                    } else {
                        importError = "Could not extract audio from \(src.lastPathComponent)."
                    }
                    isImportingMedia = false
                }
            }
        }
        .photosPicker(isPresented: $showGalleryPickerSheet, selection: $pickedGalleryItem, matching: .videos)
        .onChange(of: pickedGalleryItem) { _, item in
            guard let item else { return }
            Task {
                isImportingMedia = true
                let audioDir = projectStore.projectAudioFolder(for: project.id)
                if let res = await MediaImportService.importFromPhotosPicker(item, destinationDirectory: audioDir) {
                    pushUndo()
                    let targetIdx = selectedTrackIndex ?? 0
                    if project.tracks.indices.contains(targetIdx) {
                        project.tracks[targetIdx].audioClips.append(
                            AudioClip(
                                name: res.displayName,
                                relativeAudioPath: "audio/\(res.wavURL.lastPathComponent)",
                                startTimeSec: audioEngine.playheadSeconds,
                                durationSec: res.durationSeconds
                            )
                        )
                        projectStore.saveProject(project)
                    }
                } else {
                    importError = "Could not extract audio from the selected Gallery video."
                }
                pickedGalleryItem = nil
                isImportingMedia = false
            }
        }
        .alert("Import Failed", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "Unsupported file or missing audio track.")
        }
        .alert("Microphone Permission Needed", isPresented: $showMicDeniedAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Enable microphone access for Dr Audio in iOS Settings to record vocals or instruments.")
        }
    }

    private var topHeaderBar: some View {
        HStack(spacing: 10) {
            Picker("Mode", selection: $viewMode) {
                ForEach(StudioViewMode.allCases, id: \.self) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 160)

            Spacer()

            Button {
                timelineZoom = max(0.6, timelineZoom - 0.25)
            } label: {
                Image(systemName: "minus.magnifyingglass")
                    .frame(minWidth: 32, minHeight: 32)
            }
            Button {
                timelineZoom = min(2.2, timelineZoom + 0.25)
            } label: {
                Image(systemName: "plus.magnifyingglass")
                    .frame(minWidth: 32, minHeight: 32)
            }

            Button { performUndo() } label: {
                Image(systemName: "arrow.uturn.backward")
                    .frame(minWidth: 34, minHeight: 34)
            }
            .disabled(undoStack.isEmpty)

            Button { performRedo() } label: {
                Image(systemName: "arrow.uturn.forward")
                    .frame(minWidth: 34, minHeight: 34)
            }
            .disabled(redoStack.isEmpty)

            Button { showMasteringSheet = true } label: {
                Label("Master", systemImage: "wand.and.stars")
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .frame(minHeight: 32)
                    .background(DrAudioTheme.amber.opacity(0.2))
                    .foregroundColor(DrAudioTheme.amber)
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(DrAudioTheme.surface)
    }

    private func timelineWorkspace(headerWidth: CGFloat) -> some View {
        let barWidth = 72.0 * Double(timelineZoom)
        let playheadX = (audioEngine.playheadSeconds * (project.bpm / 60.0) / 4.0) * barWidth

        return ScrollView(.vertical) {
            VStack(spacing: 0) {
                // Ruler Row
                HStack(spacing: 0) {
                    HStack {
                        Text("TRACKS")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(DrAudioTheme.textSecondary)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .frame(width: headerWidth, height: 32)
                    .background(DrAudioTheme.panel)

                    ScrollView(.horizontal, showsIndicators: false) {
                        ZStack(alignment: .leading) {
                            HStack(spacing: 0) {
                                ForEach(1...16, id: \.self) { bar in
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(bar)")
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundColor(DrAudioTheme.textSecondary)
                                        Rectangle()
                                            .fill(DrAudioTheme.border)
                                            .frame(width: 1, height: 10)
                                    }
                                    .padding(.leading, 4)
                                    .frame(width: barWidth, height: 32, alignment: .leading)
                                }
                            }
                            if project.loopEnabled {
                                let loopStartPx = (project.loopStartBeat / 4.0) * barWidth
                                let loopWidthPx = max(24.0, ((project.loopEndBeat - project.loopStartBeat) / 4.0) * barWidth)
                                Rectangle()
                                    .fill(DrAudioTheme.playGreen.opacity(0.28))
                                    .frame(width: loopWidthPx, height: 6)
                                    .offset(x: loopStartPx, y: -13)
                            }
                            Rectangle()
                                .fill(DrAudioTheme.playGreen)
                                .frame(width: 2, height: 32)
                                .offset(x: playheadX)
                        }
                    }
                }
                .background(DrAudioTheme.panel)

                ForEach(Array(project.tracks.enumerated()), id: \.element.id) { idx, track in
                    trackRow(index: idx, track: track, headerWidth: headerWidth, barWidth: barWidth, playheadX: playheadX)
                }

                Button {
                    showAddTrackSheet = true
                } label: {
                    Label("Add Track", systemImage: "plus.circle.fill")
                        .font(.subheadline.bold())
                        .foregroundColor(DrAudioTheme.playGreen)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DrAudioTheme.border, style: StrokeStyle(lineWidth: 1, dash: [5])))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
            }
        }
    }

    private func trackRow(index: Int, track: StudioTrack, headerWidth: CGFloat, barWidth: Double, playheadX: Double) -> some View {
        let isSelected = (selectedTrackId == track.id)
        let trackColor = Color(hex: track.colorHex)
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(trackColor)
                        .frame(width: 4, height: 20)
                    Image(systemName: track.type.iconName)
                        .font(.caption2)
                        .foregroundColor(trackColor)
                    Text(track.name)
                        .font(.system(size: 12, weight: .bold))
                        .lineLimit(1)
                        .foregroundColor(DrAudioTheme.textPrimary)
                }

                HStack(spacing: 4) {
                    trackBadgeButton("M", active: track.isMuted, activeColor: DrAudioTheme.muteCyan) {
                        pushUndo()
                        project.tracks[index].isMuted.toggle()
                        projectStore.saveProject(project)
                    }
                    trackBadgeButton("S", active: track.isSolo, activeColor: DrAudioTheme.soloYellow) {
                        pushUndo()
                        project.tracks[index].isSolo.toggle()
                        projectStore.saveProject(project)
                    }
                    trackBadgeButton("R", active: track.isArmed, activeColor: DrAudioTheme.recordRed) {
                        pushUndo()
                        project.tracks[index].isArmed.toggle()
                    }
                }

                Slider(value: $project.tracks[index].volume, in: 0...1.2)
                    .tint(trackColor)
                    .controlSize(.mini)
            }
            .padding(8)
            .frame(width: headerWidth, height: 96, alignment: .leading)
            .background(isSelected ? DrAudioTheme.surfaceElevated : DrAudioTheme.surface)
            .overlay(Rectangle().stroke(isSelected ? DrAudioTheme.indigo : DrAudioTheme.border, lineWidth: isSelected ? 1.5 : 0.5))
            .onTapGesture {
                selectedTrackId = track.id
            }

            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(DrAudioTheme.canvas)
                        .frame(width: 16 * barWidth, height: 96)

                    // Vertical bar lines
                    HStack(spacing: 0) {
                        ForEach(1...16, id: \.self) { _ in
                            Rectangle()
                                .fill(Color.clear)
                                .frame(width: barWidth, height: 96)
                                .overlay(Rectangle().fill(DrAudioTheme.border.opacity(0.4)).frame(width: 0.5), alignment: .leading)
                        }
                    }

                    ForEach(track.audioClips) { clip in
                        let effDur = clip.durationSec / Double(max(0.5, clip.playbackRate))
                        let widthPx = max(56.0, (effDur * (project.bpm / 60.0) / 4.0) * barWidth)
                        let offsetPx = (clip.startTimeSec * (project.bpm / 60.0) / 4.0) * barWidth
                        ZStack(alignment: .topLeading) {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(trackColor.opacity(0.24))
                            WaveformBarsView(seed: abs(clip.id.hashValue % 127), color: trackColor, barCount: max(10, Int(widthPx / 6)))
                                .padding(.horizontal, 6)
                                .padding(.top, 22)
                                .padding(.bottom, 6)

                            HStack(spacing: 4) {
                                Text(clip.name)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                if abs(clip.pitchSemitones) >= 0.5 {
                                    Text("\(clip.pitchSemitones > 0 ? "+" : "")\(Int(clip.pitchSemitones))st")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 4)
                                        .background(DrAudioTheme.indigo)
                                        .clipShape(Capsule())
                                }
                            }
                            .padding(.horizontal, 6)
                            .padding(.top, 4)
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(selectedClipId == clip.id ? Color.white : trackColor, lineWidth: selectedClipId == clip.id ? 2 : 1)
                        )
                        .frame(width: widthPx, height: 80)
                        .offset(x: offsetPx)
                        .onTapGesture {
                            selectedTrackId = track.id
                            selectedClipId = (selectedClipId == clip.id) ? nil : clip.id
                        }
                    }

                    ForEach(track.midiClips) { mclip in
                        let widthPx = max(64.0, (mclip.durationBeats / 4.0) * barWidth)
                        let offsetPx = (mclip.startBeat / 4.0) * barWidth
                        ZStack(alignment: .topLeading) {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(DrAudioTheme.indigo.opacity(0.28))
                            MidiPreviewStrip(notes: mclip.notes, totalBeats: mclip.durationBeats, color: DrAudioTheme.playGreen)
                                .padding(.horizontal, 6)
                                .padding(.top, 20)
                                .padding(.bottom, 6)
                            Text(mclip.name)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.top, 4)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DrAudioTheme.indigo, lineWidth: 1))
                        .frame(width: widthPx, height: 80)
                        .offset(x: offsetPx)
                        .onTapGesture {
                            selectedTrackId = track.id
                            activeEditorSheet = .instrument(track.id)
                        }
                    }

                    if track.type == .drumMachine {
                        let activeSteps = track.drumPattern.steps.flatMap { $0 }.filter { $0 }.count
                        ZStack(alignment: .topLeading) {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(DrAudioTheme.amber.opacity(0.22))
                            VStack(spacing: 4) {
                                ForEach(0..<min(5, track.drumPattern.steps.count), id: \.self) { lane in
                                    HStack(spacing: 3) {
                                        ForEach(0..<min(16, track.drumPattern.steps[lane].count), id: \.self) { st in
                                            RoundedRectangle(cornerRadius: 1.5)
                                                .fill(track.drumPattern.steps[lane][st] ? DrAudioTheme.amber : DrAudioTheme.panel)
                                                .frame(height: 6)
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.top, 24)

                            Text("Drums • \(activeSteps) hits")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.top, 4)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DrAudioTheme.amber, lineWidth: 1))
                        .frame(width: max(180, barWidth * 2), height: 80)
                        .padding(.leading, 4)
                        .onTapGesture {
                            selectedTrackId = track.id
                            activeEditorSheet = .drumMachine(track.id)
                        }
                    }

                    // Playhead Line
                    Rectangle()
                        .fill(DrAudioTheme.playGreen)
                        .frame(width: 2, height: 96)
                        .offset(x: playheadX)
                }
            }
        }
        .overlay(Rectangle().stroke(DrAudioTheme.border, lineWidth: 0.5))
    }

    private func trackBadgeButton(_ title: String, active: Bool, activeColor: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .frame(width: 28, height: 24)
                .background(active ? activeColor : DrAudioTheme.canvas)
                .foregroundColor(active ? .black : DrAudioTheme.textSecondary)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(DrAudioTheme.border, lineWidth: 0.5))
        }
    }

    private var mixerWorkspace: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            HStack(spacing: 12) {
                ForEach(Array(project.tracks.enumerated()), id: \.element.id) { idx, track in
                    let trackColor = Color(hex: track.colorHex)
                    VStack(spacing: 12) {
                        Text(track.name)
                            .font(.caption.bold())
                            .lineLimit(1)
                            .foregroundColor(DrAudioTheme.textPrimary)

                        RotaryKnobView(
                            title: "PAN",
                            value: $project.tracks[idx].pan,
                            range: -1...1,
                            accent: DrAudioTheme.indigo,
                            formatString: "%+.1f"
                        )

                        HStack(spacing: 10) {
                            PeakMeterBar(level: audioEngine.isPlaying && !track.isMuted ? min(1.0, track.volume * audioEngine.masterPeakLevel) : 0.0, vertical: true)
                                .frame(width: 10, height: 150)

                            Slider(value: $project.tracks[idx].volume, in: 0...1.2)
                                .rotationEffect(.degrees(-90))
                                .frame(width: 140, height: 40)
                                .tint(trackColor)
                                .frame(width: 40, height: 150)
                        }

                        Text("\(Int(track.volume * 100))%")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(DrAudioTheme.textPrimary)

                        HStack(spacing: 8) {
                            trackBadgeButton("M", active: track.isMuted, activeColor: DrAudioTheme.muteCyan) {
                                project.tracks[idx].isMuted.toggle()
                            }
                            trackBadgeButton("S", active: track.isSolo, activeColor: DrAudioTheme.soloYellow) {
                                project.tracks[idx].isSolo.toggle()
                            }
                        }

                        Button("FX Rack") {
                            activeEditorSheet = .fxRack(track.id)
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(DrAudioTheme.panel)
                        .foregroundColor(.white)
                        .clipShape(Capsule())
                    }
                    .padding(12)
                    .frame(width: 136)
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(DrAudioTheme.border))
                }

                // Master Bus Strip
                VStack(spacing: 12) {
                    Text("MASTER")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundColor(DrAudioTheme.amber)

                    Spacer().frame(height: 64)

                    HStack(spacing: 10) {
                        PeakMeterBar(level: audioEngine.masterPeakLevel, vertical: true)
                            .frame(width: 12, height: 150)

                        Slider(value: $audioEngine.masterVolume, in: 0...1.2)
                            .rotationEffect(.degrees(-90))
                            .frame(width: 140, height: 40)
                            .tint(DrAudioTheme.amber)
                            .frame(width: 40, height: 150)
                    }

                    Text("\(Int(audioEngine.masterVolume * 100))%")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(DrAudioTheme.amber)

                    Button("Master FX") {
                        showMasteringSheet = true
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(DrAudioTheme.amber.opacity(0.2))
                    .foregroundColor(DrAudioTheme.amber)
                    .clipShape(Capsule())
                }
                .padding(12)
                .frame(width: 136)
                .background(DrAudioTheme.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(DrAudioTheme.amber.opacity(0.5)))
            }
            .padding()
        }
    }

    private func floatingClipToolbar(trackIndex: Int, clipIndex: Int) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                clipActionChip("Split", icon: "scissors") {
                    var orig = project.tracks[trackIndex].audioClips[clipIndex]
                    let effDur = orig.durationSec / Double(max(0.5, orig.playbackRate))
                    guard effDur > 0.35 else { return }
                    pushUndo()

                    let playheadRel = audioEngine.playheadSeconds - orig.startTimeSec
                    let usePlayhead = (playheadRel > 0.15 && playheadRel < effDur - 0.15)
                    let splitTimelineSec = usePlayhead ? playheadRel : (effDur * 0.5)
                    let splitSourceSec = splitTimelineSec * Double(max(0.5, orig.playbackRate))

                    var second = orig
                    second.id = UUID()
                    second.name = "\(orig.name) (2)"
                    second.startTimeSec += splitTimelineSec
                    second.sourceOffsetSec += splitSourceSec
                    second.durationSec = max(0.2, orig.durationSec - splitSourceSec)
                    orig.durationSec = max(0.2, splitSourceSec)

                    project.tracks[trackIndex].audioClips[clipIndex] = orig
                    project.tracks[trackIndex].audioClips.insert(second, at: clipIndex + 1)
                    selectedClipId = second.id
                    projectStore.saveProject(project)
                    if audioEngine.isPlaying {
                        audioEngine.startPlayback(project: project, store: projectStore)
                    }
                }

                clipActionChip("Trim/Move", icon: "slider.horizontal.3") {
                    showTrimFadeMoveSheet = true
                }

                clipActionChip("Pitch/Stretch", icon: "tuningfork") {
                    showPitchStretchSheet = true
                }

                clipActionChip("Trim Silence", icon: "waveform.path.badge.minus") {
                    let clip = project.tracks[trackIndex].audioClips[clipIndex]
                    if let trimmed = audioEngine.trimSilence(clip: clip, projectId: project.id, store: projectStore) {
                        pushUndo()
                        project.tracks[trackIndex].audioClips[clipIndex] = trimmed
                        projectStore.saveProject(project)
                    }
                }

                clipActionChip("Takes (\(project.tracks[trackIndex].audioClips[clipIndex].takes.count))", icon: "square.stack") {
                    showTakesSheet = true
                }

                clipActionChip("Audio→MIDI", icon: "pianokeys") {
                    let clip = project.tracks[trackIndex].audioClips[clipIndex]
                    let url = projectStore.resolveAudioURL(projectId: project.id, relativePath: clip.relativeAudioPath)
                    let notes = StemSplitterService.convertAudioToMidi(inputURL: url, bpm: project.bpm)
                    pushUndo()
                    let midiTrack = StudioTrack(
                        name: "\(clip.name) MIDI",
                        type: .instrument,
                        colorHex: DrAudioTheme.trackColors[4],
                        midiClips: [MidiClip(name: "Converted MIDI", startBeat: 0, durationBeats: 8, notes: notes)]
                    )
                    project.tracks.append(midiTrack)
                    selectedClipId = nil
                    projectStore.saveProject(project)
                }

                clipActionChip("Duplicate", icon: "plus.square.on.square") {
                    pushUndo()
                    var dup = project.tracks[trackIndex].audioClips[clipIndex]
                    dup.id = UUID()
                    dup.startTimeSec += dup.durationSec
                    project.tracks[trackIndex].audioClips.append(dup)
                    projectStore.saveProject(project)
                }

                clipActionChip("Delete", icon: "trash", isDestructive: true) {
                    pushUndo()
                    project.tracks[trackIndex].audioClips.remove(at: clipIndex)
                    selectedClipId = nil
                    projectStore.saveProject(project)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(DrAudioTheme.panel)
    }

    private func clipActionChip(_ title: String, icon: String, isDestructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .frame(minHeight: 34)
                .background(isDestructive ? DrAudioTheme.recordRed.opacity(0.2) : DrAudioTheme.surface)
                .foregroundColor(isDestructive ? DrAudioTheme.recordRed : DrAudioTheme.textPrimary)
                .clipShape(Capsule())
        }
    }

    private func bottomTransportBar(isCompact: Bool) -> some View {
        VStack(spacing: 8) {
            if let idx = selectedTrackIndex {
                let track = project.tracks[idx]
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button { activeEditorSheet = .autoPitch(track.id) } label: {
                            Label("AutoPitch", systemImage: "waveform.and.mic")
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .frame(minHeight: 34)
                                .background(track.autoPitch.enabled ? DrAudioTheme.indigo : DrAudioTheme.panel)
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                        }
                        Button { activeEditorSheet = .fxRack(track.id) } label: {
                            Label("FX & Amp", systemImage: "slider.horizontal.below.rectangle")
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .frame(minHeight: 34)
                                .background(DrAudioTheme.panel)
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                        }
                        Menu {
                            Button { showImportPicker = true } label: {
                                Label("From Files (Audio / Video)", systemImage: "folder.badge.plus")
                            }
                            Button { showGalleryPickerSheet = true } label: {
                                Label("From Gallery (Video Audio)", systemImage: "photo.on.rectangle")
                            }
                        } label: {
                            Label("Import", systemImage: "square.and.arrow.down")
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .frame(minHeight: 34)
                                .background(DrAudioTheme.panel)
                                .foregroundColor(DrAudioTheme.muteCyan)
                                .clipShape(Capsule())
                        }
                        Button {
                            switch track.type {
                            case .drumMachine: activeEditorSheet = .drumMachine(track.id)
                            case .sampler: activeEditorSheet = .sampler(track.id)
                            case .looper: activeEditorSheet = .looper(track.id)
                            default: activeEditorSheet = .instrument(track.id)
                            }
                        } label: {
                            Label(track.type == .voice ? "Keys" : "Editor", systemImage: track.type.iconName)
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .frame(minHeight: 34)
                                .background(DrAudioTheme.panel)
                                .foregroundColor(DrAudioTheme.playGreen)
                                .clipShape(Capsule())
                        }
                        Spacer(minLength: 8)
                        PeakMeterBar(level: audioEngine.masterPeakLevel)
                            .frame(width: 70, height: 10)
                    }
                    .padding(.horizontal, 12)
                }
            }

            HStack(spacing: isCompact ? 8 : 14) {
                Button { audioEngine.playheadSeconds = 0 } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.title3)
                        .frame(minWidth: 44, minHeight: 44)
                }

                Button {
                    if audioEngine.isPlaying {
                        audioEngine.stopPlayback()
                    } else {
                        audioEngine.startPlayback(project: project, store: projectStore)
                    }
                } label: {
                    Image(systemName: audioEngine.isPlaying ? "stop.fill" : "play.fill")
                        .font(.title2)
                        .frame(minWidth: 48, minHeight: 44)
                        .background(DrAudioTheme.playGreen)
                        .foregroundColor(.black)
                        .clipShape(Capsule())
                }

                Button {
                    if audioEngine.isRecording {
                        audioEngine.stopRecording(project: &project, store: projectStore)
                    } else if let idx = selectedTrackIndex {
                        let track = project.tracks[idx]
                        Task {
                            let ok = await audioEngine.startRecording(project: project, track: track, store: projectStore)
                            if !ok { showMicDeniedAlert = true }
                        }
                    }
                } label: {
                    Image(systemName: audioEngine.isRecording ? "stop.circle.fill" : "record.circle.fill")
                        .font(.title)
                        .frame(minWidth: 48, minHeight: 44)
                        .foregroundColor(DrAudioTheme.recordRed)
                }

                if audioEngine.isRecording {
                    Button {
                        if audioEngine.isRecordingPaused {
                            audioEngine.resumeRecording(project: project, store: projectStore)
                        } else {
                            audioEngine.pauseRecording()
                        }
                    } label: {
                        Image(systemName: audioEngine.isRecordingPaused ? "play.circle" : "pause.circle")
                            .font(.title2)
                            .frame(minWidth: 40, minHeight: 44)
                            .foregroundColor(DrAudioTheme.amber)
                    }

                    Button {
                        if let idx = selectedTrackIndex {
                            let track = project.tracks[idx]
                            Task {
                                _ = await audioEngine.retakeRecording(project: project, track: track, store: projectStore)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.counterclockwise.circle")
                            .font(.title2)
                            .frame(minWidth: 40, minHeight: 44)
                            .foregroundColor(DrAudioTheme.muteCyan)
                    }
                }

                Button {
                    project.loopEnabled.toggle()
                    projectStore.saveProject(project)
                } label: {
                    Image(systemName: "repeat")
                        .font(.title3)
                        .frame(minWidth: 40, minHeight: 44)
                        .foregroundColor(project.loopEnabled ? DrAudioTheme.playGreen : DrAudioTheme.textSecondary)
                }

                Button {
                    audioEngine.metronomeEnabled.toggle()
                } label: {
                    Image(systemName: "metronome.fill")
                        .font(.title3)
                        .frame(minWidth: 40, minHeight: 44)
                        .foregroundColor(audioEngine.metronomeEnabled ? DrAudioTheme.amber : DrAudioTheme.textSecondary)
                }

                Spacer()

                Text(audioEngine.isCountInActive ? "COUNT" : String(format: "%05.2fs", audioEngine.playheadSeconds))
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(audioEngine.isCountInActive ? DrAudioTheme.amber : DrAudioTheme.textPrimary)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
        }
        .padding(.top, 8)
        .background(DrAudioTheme.surface)
    }

    private func trimFadeMoveSheet(trackIndex: Int, clipIndex: Int) -> some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    Text("Clip Position, Trim & Fades")
                        .font(.title3.bold())
                        .foregroundColor(DrAudioTheme.textPrimary)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Start Time")
                            Spacer()
                            Text(String(format: "%.2fs", project.tracks[trackIndex].audioClips[clipIndex].startTimeSec))
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(DrAudioTheme.muteCyan)
                        }
                        Slider(value: $project.tracks[trackIndex].audioClips[clipIndex].startTimeSec, in: 0...60, step: 0.05)
                            .tint(DrAudioTheme.muteCyan)
                    }
                    .padding().background(DrAudioTheme.surface).clipShape(RoundedRectangle(cornerRadius: 12))

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Clip Gain")
                            Spacer()
                            Text(String(format: "%.2fx", project.tracks[trackIndex].audioClips[clipIndex].gain))
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(DrAudioTheme.indigo)
                        }
                        Slider(value: $project.tracks[trackIndex].audioClips[clipIndex].gain, in: 0.1...2.0, step: 0.05)
                            .tint(DrAudioTheme.indigo)
                    }
                    .padding().background(DrAudioTheme.surface).clipShape(RoundedRectangle(cornerRadius: 12))

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Duration (Trim End)")
                            Spacer()
                            Text(String(format: "%.2fs", project.tracks[trackIndex].audioClips[clipIndex].durationSec))
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(DrAudioTheme.playGreen)
                        }
                        Slider(value: $project.tracks[trackIndex].audioClips[clipIndex].durationSec, in: 0.25...60, step: 0.1)
                            .tint(DrAudioTheme.playGreen)
                    }
                    .padding().background(DrAudioTheme.surface).clipShape(RoundedRectangle(cornerRadius: 12))

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Fade In / Out")
                            Spacer()
                            Text(String(format: "%.2fs / %.2fs", project.tracks[trackIndex].audioClips[clipIndex].fadeInSec, project.tracks[trackIndex].audioClips[clipIndex].fadeOutSec))
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(DrAudioTheme.amber)
                        }
                        Slider(value: $project.tracks[trackIndex].audioClips[clipIndex].fadeInSec, in: 0...2.0, step: 0.02)
                            .tint(DrAudioTheme.amber)
                        Slider(value: $project.tracks[trackIndex].audioClips[clipIndex].fadeOutSec, in: 0...2.0, step: 0.02)
                            .tint(DrAudioTheme.amber)
                    }
                    .padding().background(DrAudioTheme.surface).clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .padding()
            }
        }
    }

    private func pitchAndStretchSheet(trackIndex: Int, clipIndex: Int) -> some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            VStack(spacing: 18) {
                Text("Clip Pitch & Time-Stretch")
                    .font(.title3.bold())
                    .foregroundColor(DrAudioTheme.textPrimary)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Pitch Transpose")
                        Spacer()
                        Text("\(Int(project.tracks[trackIndex].audioClips[clipIndex].pitchSemitones)) semitones")
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundColor(DrAudioTheme.indigo)
                    }
                    Slider(value: $project.tracks[trackIndex].audioClips[clipIndex].pitchSemitones, in: -12...12, step: 1)
                        .tint(DrAudioTheme.indigo)
                }
                .padding()
                .background(DrAudioTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Playback Speed")
                        Spacer()
                        Text(String(format: "%.2fx", project.tracks[trackIndex].audioClips[clipIndex].playbackRate))
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundColor(DrAudioTheme.playGreen)
                    }
                    Slider(value: $project.tracks[trackIndex].audioClips[clipIndex].playbackRate, in: 0.5...2.0, step: 0.05)
                        .tint(DrAudioTheme.playGreen)
                }
                .padding()
                .background(DrAudioTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                Button("Reset to Original") {
                    project.tracks[trackIndex].audioClips[clipIndex].pitchSemitones = 0
                    project.tracks[trackIndex].audioClips[clipIndex].playbackRate = 1.0
                    projectStore.saveProject(project)
                }
                .foregroundColor(DrAudioTheme.textSecondary)

                Spacer()
            }
            .padding()
        }
    }

    private func takesSheet(trackIndex: Int, clipIndex: Int) -> some View {
        let clip = project.tracks[trackIndex].audioClips[clipIndex]
        return ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                Text("Recorded Takes (\(clip.takes.count))")
                    .font(.title3.bold())
                    .foregroundColor(DrAudioTheme.textPrimary)

                if clip.takes.isEmpty {
                    Text("Only one take recorded on this clip so far. Record again at the same position to layer additional takes.")
                        .font(.subheadline)
                        .foregroundColor(DrAudioTheme.textSecondary)
                } else {
                    List(clip.takes) { take in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(take.name).font(.headline).foregroundColor(DrAudioTheme.textPrimary)
                                Text(String(format: "%.2fs", take.durationSeconds))
                                    .font(.caption.monospaced())
                                    .foregroundColor(DrAudioTheme.textSecondary)
                            }
                            Spacer()
                            Button("Preview") {
                                let url = projectStore.resolveAudioURL(projectId: project.id, relativePath: take.relativeAudioPath)
                                audioEngine.previewSingleFile(url: url)
                            }
                            .buttonStyle(.bordered)
                            Button(clip.relativeAudioPath == take.relativeAudioPath ? "Active" : "Use") {
                                project.tracks[trackIndex].audioClips[clipIndex].relativeAudioPath = take.relativeAudioPath
                                project.tracks[trackIndex].audioClips[clipIndex].durationSec = take.durationSeconds
                                projectStore.saveProject(project)
                                showTakesSheet = false
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(clip.relativeAudioPath == take.relativeAudioPath ? DrAudioTheme.playGreen : DrAudioTheme.indigo)
                        }
                        .listRowBackground(DrAudioTheme.surface)
                    }
                    .scrollContentBackground(.hidden)
                }
                Spacer()
            }
            .padding()
        }
    }

    @ViewBuilder
    private func editorDestination(for sheet: ActiveEditorSheet) -> some View {
        switch sheet {
        case .autoPitch(let id):
            if let idx = project.tracks.firstIndex(where: { $0.id == id }) {
                AutoPitchEditorView(settings: $project.tracks[idx].autoPitch) { bypass in
                    audioEngine.previewTrackWithAutoPitchAB(
                        track: project.tracks[idx],
                        project: project,
                        store: projectStore,
                        bypassAutoPitch: bypass
                    )
                }
            }
        case .fxRack(let id):
            if let idx = project.tracks.firstIndex(where: { $0.id == id }) {
                FXRackEditorView(
                    fx: $project.tracks[idx].fx,
                    autoPitch: $project.tracks[idx].autoPitch,
                    onPreviewTrack: {
                        audioEngine.previewTrackWithAutoPitchAB(
                            track: project.tracks[idx],
                            project: project,
                            store: projectStore,
                            bypassAutoPitch: false
                        )
                    },
                    onApplyChanges: {
                        projectStore.saveProject(project)
                    }
                )
            }
        case .instrument(let id):
            if let idx = project.tracks.firstIndex(where: { $0.id == id }) {
                InstrumentPianoRollView(track: $project.tracks[idx], projectBpm: project.bpm)
            }
        case .drumMachine(let id):
            if let idx = project.tracks.firstIndex(where: { $0.id == id }) {
                DrumMachineEditorView(pattern: $project.tracks[idx].drumPattern, bpm: project.bpm)
            }
        case .sampler(let id):
            if let idx = project.tracks.firstIndex(where: { $0.id == id }) {
                SamplerEditorView(sampler: $project.tracks[idx].sampler, projectId: project.id)
            }
        case .looper(let id):
            if let idx = project.tracks.firstIndex(where: { $0.id == id }) {
                LooperView(onCaptureLoopToProject: { soundPath, name, dur in
                    project.tracks[idx].audioClips.append(
                        AudioClip(name: name, relativeAudioPath: "bundle://\(soundPath)", startTimeSec: 0, durationSec: dur)
                    )
                    projectStore.saveProject(project)
                })
            }
        }
    }

    private var tempoAndKeySheet: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            VStack(spacing: 18) {
                Text("Project Tempo & Key")
                    .font(.title3.bold())
                    .foregroundColor(DrAudioTheme.textPrimary)

                HStack {
                    Text("BPM: \(Int(project.bpm))")
                        .font(.system(.headline, design: .monospaced))
                    Spacer()
                    Stepper("", value: $project.bpm, in: 50...220, step: 1)
                        .labelsHidden()
                }
                .padding()
                .background(DrAudioTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                Button("Tap Tempo") {
                    let now = Date()
                    tapTimestamps = tapTimestamps.filter { now.timeIntervalSince($0) < 2.5 }
                    tapTimestamps.append(now)
                    if tapTimestamps.count >= 2 {
                        let intervals = zip(tapTimestamps, tapTimestamps.dropFirst()).map { $1.timeIntervalSince($0) }
                        let avg = intervals.reduce(0, +) / Double(intervals.count)
                        if avg > 0.25 && avg < 1.5 {
                            project.bpm = round(60.0 / avg)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(DrAudioTheme.indigo)
                .foregroundColor(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                HStack {
                    Picker("Key", selection: $project.key) {
                        ForEach(MusicalKey.allCases) { k in Text(k.rawValue).tag(k) }
                    }
                    Picker("Scale", selection: $project.scale) {
                        ForEach(MusicalScale.allCases) { s in Text(s.rawValue).tag(s) }
                    }
                }
                .pickerStyle(.menu)
                .padding()
                .background(DrAudioTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                Spacer()
            }
            .padding()
        }
    }

    private var addTrackSheet: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                Text("Add Track")
                    .font(.title3.bold())
                    .foregroundColor(DrAudioTheme.textPrimary)
                ForEach(TrackType.allCases) { type in
                    Button {
                        pushUndo()
                        let color = DrAudioTheme.trackColors[project.tracks.count % DrAudioTheme.trackColors.count]
                        let t = StudioTrack(name: "\(type.rawValue) \(project.tracks.count + 1)", type: type, colorHex: color)
                        project.tracks.append(t)
                        selectedTrackId = t.id
                        projectStore.saveProject(project)
                        showAddTrackSheet = false
                    } label: {
                        HStack {
                            Image(systemName: type.iconName).foregroundColor(DrAudioTheme.playGreen)
                            Text(type.rawValue).foregroundColor(DrAudioTheme.textPrimary)
                            Spacer()
                            Image(systemName: "plus").foregroundColor(DrAudioTheme.textSecondary)
                        }
                        .padding()
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                Spacer()
            }
            .padding()
        }
    }

    private var paletteSheet: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            List(catalogStore.paletteRecommendations(for: project)) { item in
                HStack {
                    VStack(alignment: .leading) {
                        Text(item.name).font(.headline).foregroundColor(DrAudioTheme.textPrimary)
                        Text("\(item.bpm) BPM • \(item.key) • \(item.category)")
                            .font(.caption.monospaced())
                            .foregroundColor(DrAudioTheme.textSecondary)
                    }
                    Spacer()
                    Button("Add") {
                        pushUndo()
                        let idx = selectedTrackIndex ?? 0
                        if project.tracks.indices.contains(idx) {
                            project.tracks[idx].audioClips.append(
                                AudioClip(name: item.name, relativeAudioPath: "bundle://\(item.file)", startTimeSec: 0, durationSec: item.durationSec)
                            )
                            projectStore.saveProject(project)
                        }
                        showPaletteSheet = false
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(DrAudioTheme.playGreen)
                }
                .listRowBackground(DrAudioTheme.surface)
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Palette Matches")
    }

    private func pushUndo() {
        undoStack.append(project)
        redoStack.removeAll()
    }

    private func performUndo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(project)
        project = prev
        projectStore.saveProject(project)
    }

    private func performRedo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(project)
        project = next
        projectStore.saveProject(project)
    }
}
