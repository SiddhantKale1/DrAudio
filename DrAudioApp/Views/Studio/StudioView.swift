import SwiftUI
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
    @State private var exportedFileURL: URL? = nil
    @State private var tapTimestamps: [Date] = []
    @State private var timelineZoom: CGFloat = 1.0
    @State private var undoStack: [StudioProject] = []
    @State private var redoStack: [StudioProject] = []
    @State private var showMicDeniedAlert: Bool = false

    enum StudioViewMode: String, CaseIterable {
        case timeline = "Timeline"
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
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                topHeaderBar
                Divider().overlay(DrAudioTheme.border)

                if viewMode == .timeline {
                    timelineWorkspace
                } else {
                    mixerWorkspace
                }

                if let clipId = selectedClipId, let tidx = selectedTrackIndex,
                   let cidx = project.tracks[tidx].audioClips.firstIndex(where: { $0.id == clipId }) {
                    floatingClipToolbar(trackIndex: tidx, clipIndex: cidx)
                }

                Divider().overlay(DrAudioTheme.border)
                bottomTransportBar
            }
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
                        Text("\(Int(project.bpm)) BPM • \(project.key.rawValue) \(project.scale.rawValue)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(DrAudioTheme.playGreen)
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showMasteringSheet = true } label: {
                        Label("Master & Export", systemImage: "dial.high.fill")
                    }
                    Button { showPaletteSheet = true } label: {
                        Label("Palette Compatible Loops", systemImage: "sparkles.rectangle.stack")
                    }
                    Button { showImportPicker = true } label: {
                        Label("Import Audio File", systemImage: "square.and.arrow.down")
                    }
                    Button {
                        projectStore.saveProject(project)
                    } label: {
                        Label("Save Now", systemImage: "internaldrive")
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
            tempoAndKeySheet
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showAddTrackSheet) {
            addTrackSheet
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showMasteringSheet) {
            NavigationStack {
                MasteringView(project: $project) { url in
                    exportedFileURL = url
                }
            }
        }
        .sheet(isPresented: $showPaletteSheet) {
            paletteSheet
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $activeEditorSheet) { sheet in
            NavigationStack {
                editorDestination(for: sheet)
            }
        }
        .fileImporter(
            isPresented: $showImportPicker,
            allowedContentTypes: [.audio, .wav, .mp3, .mpeg4Audio, .aiff],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let src = urls.first,
               let copied = projectStore.importAudioFile(into: project.id, from: src) {
                pushUndo()
                let targetIdx = selectedTrackIndex ?? 0
                if project.tracks.indices.contains(targetIdx) {
                    project.tracks[targetIdx].audioClips.append(
                        AudioClip(
                            name: src.deletingPathExtension().lastPathComponent,
                            relativeAudioPath: "audio/\(copied.lastPathComponent)",
                            startTimeSec: audioEngine.playheadSeconds,
                            durationSec: 4.0
                        )
                    )
                    projectStore.saveProject(project)
                }
            }
        }
        .alert("Microphone Permission Needed", isPresented: $showMicDeniedAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Enable microphone access for Dr Audio in iOS Settings to record vocals or instruments.")
        }
    }

    private var topHeaderBar: some View {
        HStack(spacing: 12) {
            Picker("Mode", selection: $viewMode) {
                ForEach(StudioViewMode.allCases, id: \.self) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 180)

            Spacer()

            Button {
                performUndo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .frame(minWidth: 36, minHeight: 36)
            }
            .disabled(undoStack.isEmpty)

            Button {
                performRedo()
            } label: {
                Image(systemName: "arrow.uturn.forward")
                    .frame(minWidth: 36, minHeight: 36)
            }
            .disabled(redoStack.isEmpty)

            Button {
                showMasteringSheet = true
            } label: {
                Label("Master", systemImage: "wand.and.stars")
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .frame(minHeight: 32)
                    .background(DrAudioTheme.amber.opacity(0.2))
                    .foregroundColor(DrAudioTheme.amber)
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(DrAudioTheme.surface)
    }

    private var timelineWorkspace: some View {
        ScrollView(.vertical) {
            VStack(spacing: 8) {
                // Ruler
                HStack(spacing: 0) {
                    Text("TRACKS")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(DrAudioTheme.textSecondary)
                        .frame(width: 126, alignment: .leading)
                        .padding(.leading, 10)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 0) {
                            ForEach(1...16, id: \.self) { bar in
                                VStack(alignment: .leading) {
                                    Text("\(bar)")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(DrAudioTheme.textSecondary)
                                    Rectangle()
                                        .fill(DrAudioTheme.border)
                                        .frame(width: 1, height: 10)
                                }
                                .frame(width: 72 * timelineZoom, alignment: .leading)
                            }
                        }
                    }
                }
                .padding(.vertical, 6)
                .background(DrAudioTheme.panel)

                ForEach(Array(project.tracks.enumerated()), id: \.element.id) { idx, track in
                    trackRow(index: idx, track: track)
                }

                Button {
                    showAddTrackSheet = true
                } label: {
                    Label("Add Track", systemImage: "plus.circle.fill")
                        .font(.subheadline.bold())
                        .foregroundColor(DrAudioTheme.playGreen)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DrAudioTheme.border, style: StrokeStyle(lineWidth: 1, dash: [5])))
                }
                .padding(.horizontal, 10)
                .padding(.top, 6)
            }
            .padding(.bottom, 16)
        }
    }

    private func trackRow(index: Int, track: StudioTrack) -> some View {
        let isSelected = (selectedTrackId == track.id)
        return HStack(spacing: 0) {
            // Left Track Header
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(hex: track.colorHex))
                        .frame(width: 4, height: 22)
                    Image(systemName: track.type.iconName)
                        .font(.caption)
                        .foregroundColor(Color(hex: track.colorHex))
                    Text(track.name)
                        .font(.caption.bold())
                        .lineLimit(1)
                        .foregroundColor(DrAudioTheme.textPrimary)
                }

                HStack(spacing: 6) {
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
            }
            .padding(8)
            .frame(width: 126, height: 84, alignment: .leading)
            .background(isSelected ? DrAudioTheme.panel : DrAudioTheme.surface)
            .overlay(Rectangle().stroke(isSelected ? DrAudioTheme.indigo : DrAudioTheme.border, lineWidth: isSelected ? 1.5 : 0.5))
            .onTapGesture {
                selectedTrackId = track.id
            }

            // Right Timeline Clips Area
            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(DrAudioTheme.canvas)
                        .frame(width: 16 * 72 * timelineZoom, height: 84)

                    ForEach(track.audioClips) { clip in
                        let widthPx = max(48.0, (clip.durationSec * (project.bpm / 60.0) / 4.0) * 72.0 * Double(timelineZoom))
                        let offsetPx = (clip.startTimeSec * (project.bpm / 60.0) / 4.0) * 72.0 * Double(timelineZoom)
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(hex: track.colorHex).opacity(0.35))
                            .overlay(
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(clip.name)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Text("\(String(format: "%.1fs", clip.durationSec))")
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundColor(.white.opacity(0.75))
                                }
                                .padding(6),
                                alignment: .topLeading
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(selectedClipId == clip.id ? Color.white : Color(hex: track.colorHex), lineWidth: selectedClipId == clip.id ? 2 : 1)
                            )
                            .frame(width: widthPx, height: 70)
                            .offset(x: offsetPx)
                            .onTapGesture {
                                selectedTrackId = track.id
                                selectedClipId = (selectedClipId == clip.id) ? nil : clip.id
                            }
                    }

                    ForEach(track.midiClips) { mclip in
                        let widthPx = max(56.0, (mclip.durationBeats / 4.0) * 72.0 * Double(timelineZoom))
                        let offsetPx = (mclip.startBeat / 4.0) * 72.0 * Double(timelineZoom)
                        RoundedRectangle(cornerRadius: 8)
                            .fill(DrAudioTheme.indigo.opacity(0.42))
                            .overlay(
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(mclip.name)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(.white)
                                    Text("\(mclip.notes.count) notes")
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundColor(.white.opacity(0.8))
                                }
                                .padding(6),
                                alignment: .topLeading
                            )
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(DrAudioTheme.indigo, lineWidth: 1))
                            .frame(width: widthPx, height: 70)
                            .offset(x: offsetPx)
                            .onTapGesture {
                                selectedTrackId = track.id
                                activeEditorSheet = .instrument(track.id)
                            }
                    }

                    if track.type == .drumMachine {
                        let activeSteps = track.drumPattern.steps.flatMap { $0 }.filter { $0 }.count
                        RoundedRectangle(cornerRadius: 8)
                            .fill(DrAudioTheme.amber.opacity(0.28))
                            .overlay(
                                Text("Drum Pattern • \(activeSteps) hits")
                                    .font(.caption.bold())
                                    .foregroundColor(.white)
                            )
                            .frame(width: 240, height: 70)
                            .padding(.leading, 4)
                            .onTapGesture {
                                selectedTrackId = track.id
                                activeEditorSheet = .drumMachine(track.id)
                            }
                    }
                }
            }
        }
        .overlay(Rectangle().stroke(DrAudioTheme.border, lineWidth: 0.5))
    }

    private func trackBadgeButton(_ title: String, active: Bool, activeColor: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .frame(width: 30, height: 28)
                .background(active ? activeColor : DrAudioTheme.canvas)
                .foregroundColor(active ? .black : DrAudioTheme.textSecondary)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }

    private var mixerWorkspace: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            HStack(spacing: 12) {
                ForEach(Array(project.tracks.enumerated()), id: \.element.id) { idx, track in
                    VStack(spacing: 12) {
                        Text(track.name)
                            .font(.caption.bold())
                            .lineLimit(1)
                            .foregroundColor(DrAudioTheme.textPrimary)

                        Text(String(format: "Pan %.2f", track.pan))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(DrAudioTheme.textSecondary)
                        Slider(value: $project.tracks[idx].pan, in: -1...1)
                            .tint(DrAudioTheme.indigo)

                        VStack {
                            Slider(value: $project.tracks[idx].volume, in: 0...1.2)
                                .rotationEffect(.degrees(-90))
                                .frame(width: 140, height: 40)
                                .tint(Color(hex: track.colorHex))
                        }
                        .frame(height: 150)

                        Text("\(Int(track.volume * 100))%")
                            .font(.system(size: 11, design: .monospaced))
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
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(DrAudioTheme.panel)
                        .clipShape(Capsule())
                    }
                    .padding(12)
                    .frame(width: 128)
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(DrAudioTheme.border))
                }
            }
            .padding()
        }
    }

    private func floatingClipToolbar(trackIndex: Int, clipIndex: Int) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button("Split") {
                    pushUndo()
                    var orig = project.tracks[trackIndex].audioClips[clipIndex]
                    let splitOffset = max(0.25, orig.durationSec * 0.5)
                    var second = orig
                    second.id = UUID()
                    second.name = "\(orig.name) (2)"
                    second.startTimeSec += splitOffset
                    second.sourceOffsetSec += splitOffset
                    second.durationSec = max(0.25, orig.durationSec - splitOffset)
                    orig.durationSec = splitOffset
                    project.tracks[trackIndex].audioClips[clipIndex] = orig
                    project.tracks[trackIndex].audioClips.insert(second, at: clipIndex + 1)
                    projectStore.saveProject(project)
                }
                Button("Duplicate") {
                    pushUndo()
                    var dup = project.tracks[trackIndex].audioClips[clipIndex]
                    dup.id = UUID()
                    dup.startTimeSec += dup.durationSec
                    project.tracks[trackIndex].audioClips.append(dup)
                    projectStore.saveProject(project)
                }
                Button("Audio→MIDI") {
                    let clip = project.tracks[trackIndex].audioClips[clipIndex]
                    let url = projectStore.resolveAudioURL(projectId: project.id, relativePath: clip.relativeAudioPath)
                    let notes = StemSplitterService.convertAudioToMidi(inputURL: url, bpm: project.bpm)
                    pushUndo()
                    var midiTrack = StudioTrack(
                        name: "\(clip.name) MIDI",
                        type: .instrument,
                        colorHex: DrAudioTheme.trackColors[4],
                        midiClips: [MidiClip(name: "Converted MIDI", startBeat: 0, durationBeats: 8, notes: notes)]
                    )
                    midiTrack.isArmed = false
                    project.tracks.append(midiTrack)
                    selectedClipId = nil
                    projectStore.saveProject(project)
                }
                Button("Delete", role: .destructive) {
                    pushUndo()
                    project.tracks[trackIndex].audioClips.remove(at: clipIndex)
                    selectedClipId = nil
                    projectStore.saveProject(project)
                }
            }
            .font(.caption.bold())
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .background(DrAudioTheme.panel)
    }

    private var bottomTransportBar: some View {
        VStack(spacing: 8) {
            // Selected track quick tool pills
            if let idx = selectedTrackIndex {
                let track = project.tracks[idx]
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button {
                            activeEditorSheet = .autoPitch(track.id)
                        } label: {
                            Label("AutoPitch", systemImage: "waveform.and.mic")
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .frame(minHeight: 36)
                                .background(track.autoPitch.enabled ? DrAudioTheme.indigo : DrAudioTheme.panel)
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                        }
                        Button {
                            activeEditorSheet = .fxRack(track.id)
                        } label: {
                            Label("FX & Amp", systemImage: "slider.horizontal.below.rectangle")
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .frame(minHeight: 36)
                                .background(DrAudioTheme.panel)
                                .foregroundColor(.white)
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
                            Label("Editor", systemImage: track.type.iconName)
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .frame(minHeight: 36)
                                .background(DrAudioTheme.panel)
                                .foregroundColor(DrAudioTheme.playGreen)
                                .clipShape(Capsule())
                        }
                    }
                    .padding(.horizontal, 12)
                }
            }

            // Transport controls
            HStack(spacing: 14) {
                Button {
                    audioEngine.playheadSeconds = 0
                } label: {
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

                Button {
                    project.loopEnabled.toggle()
                    projectStore.saveProject(project)
                } label: {
                    Image(systemName: "repeat")
                        .font(.title3)
                        .frame(minWidth: 44, minHeight: 44)
                        .foregroundColor(project.loopEnabled ? DrAudioTheme.playGreen : DrAudioTheme.textSecondary)
                }

                Spacer()

                Text(String(format: "%05.2fs", audioEngine.playheadSeconds))
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundColor(DrAudioTheme.textPrimary)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
        }
        .padding(.top, 8)
        .background(DrAudioTheme.surface)
    }

    @ViewBuilder
    private func editorDestination(for sheet: ActiveEditorSheet) -> some View {
        switch sheet {
        case .autoPitch(let id):
            if let idx = project.tracks.firstIndex(where: { $0.id == id }) {
                AutoPitchEditorView(settings: $project.tracks[idx].autoPitch)
            }
        case .fxRack(let id):
            if let idx = project.tracks.firstIndex(where: { $0.id == id }) {
                FXRackEditorView(fx: $project.tracks[idx].fx, autoPitch: $project.tracks[idx].autoPitch)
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
                            Image(systemName: type.iconName)
                                .foregroundColor(DrAudioTheme.playGreen)
                            Text(type.rawValue)
                                .foregroundColor(DrAudioTheme.textPrimary)
                            Spacer()
                            Image(systemName: "plus")
                                .foregroundColor(DrAudioTheme.textSecondary)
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
