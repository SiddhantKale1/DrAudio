import Foundation
import AVFoundation
import Combine
import DrAudioDSP

@MainActor
final class AudioEngineManager: ObservableObject {
    @Published var isPlaying: Bool = false
    @Published var isRecording: Bool = false
    @Published var isTunerRunning: Bool = false
    @Published var playheadSeconds: Double = 0.0
    @Published var metronomeEnabled: Bool = false
    @Published var sampleRateHz: Double = 48000.0
    @Published var bufferFrames: Int = 256
    @Published var masterPeakLevel: Float = 0.0

    // Live Tuner readouts
    @Published var tunerFrequencyHz: Float = 0.0
    @Published var tunerNoteName: String = "--"
    @Published var tunerCentsOffset: Float = 0.0
    @Published var tunerConfidence: Float = 0.0

    private let engine = AVAudioEngine()
    private var synthHandle: DASynthHandle?
    private var synthNode: AVAudioSourceNode?
    private var trackPlayers: [UUID: AVAudioPlayerNode] = [:]
    private var metronomePlayer = AVAudioPlayerNode()
    private var playheadTimer: Timer?
    private var activeRecorderFile: AVAudioFile?
    private var recordingTrackId: UUID?
    private var recordingStartSec: Double = 0.0
    private var recordingRelPath: String = ""

    private var interruptionObserver: NSObjectProtocol?
    private var routeObserver: NSObjectProtocol?

    init() {
        setupNotifications()
    }

    deinit {
        if let obs = interruptionObserver { NotificationCenter.default.removeObserver(obs) }
        if let obs = routeObserver { NotificationCenter.default.removeObserver(obs) }
        if let s = synthHandle { da_synth_destroy(s) }
    }

    private func setupNotifications() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let info = notification.userInfo,
                  let typeVal = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeVal) else { return }
            if type == .began {
                Task { @MainActor in
                    self.stopPlayback()
                    self.stopTuner()
                }
            }
        }

        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.configureAudioSession(recordEnabled: self?.isRecording == true || self?.isTunerRunning == true)
            }
        }
    }

    func configureAudioSession(recordEnabled: Bool) {
        let session = AVAudioSession.sharedInstance()
        do {
            let category: AVAudioSession.Category = recordEnabled ? .playAndRecord : .playback
            let options: AVAudioSession.CategoryOptions = recordEnabled
                ? [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP]
                : [.mixWithOthers]
            try session.setCategory(category, mode: .measurement, options: options)
            try session.setPreferredSampleRate(sampleRateHz)
            try session.setPreferredIOBufferDuration(Double(bufferFrames) / sampleRateHz)
            try session.setActive(true)
        } catch {
            print("AVAudioSession error: \(error)")
        }
    }

    func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    // MARK: - Live Synth Audition
    func ensureSynthAttached(presetId: Int = 0) {
        if synthHandle == nil {
            synthHandle = da_synth_create(sampleRateHz)
        }
        da_synth_set_preset(synthHandle, Int32(presetId))

        if synthNode == nil {
            let format = AVAudioFormat(standardFormatWithSampleRate: sampleRateHz, channels: 2)!
            let handle = synthHandle
            let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
                let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
                guard abl.count >= 2,
                      let ptrL = abl[0].mData?.assumingMemoryBound(to: Float.self),
                      let ptrR = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                    return noErr
                }
                if let h = handle {
                    da_synth_render_stereo(h, ptrL, ptrR, Int(frameCount))
                }
                return noErr
            }
            synthNode = node
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
        }
        configureAudioSession(recordEnabled: false)
        if !engine.isRunning {
            try? engine.start()
        }
    }

    func synthNoteOn(midiNote: Int, velocity: Float = 0.85, presetId: Int = 0) {
        ensureSynthAttached(presetId: presetId)
        da_synth_note_on(synthHandle, Int32(midiNote), velocity)
    }

    func synthNoteOff(midiNote: Int) {
        da_synth_note_off(synthHandle, Int32(midiNote))
    }

    // MARK: - Live Tuner
    func startTuner() async -> Bool {
        let granted = await requestMicrophonePermission()
        guard granted else { return false }

        configureAudioSession(recordEnabled: true)
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)

        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            guard let self, let ch = buffer.floatChannelData?[0] else { return }
            let count = Int(buffer.frameLength)
            let res = da_detect_pitch(ch, count, format.sampleRate)
            Task { @MainActor in
                self.tunerFrequencyHz = res.frequency_hz
                self.tunerConfidence = res.confidence
                self.tunerCentsOffset = res.cents_offset
                self.tunerNoteName = Self.midiNoteLabel(Int(res.midi_note))
            }
        }
        if !engine.isRunning {
            try? engine.start()
        }
        isTunerRunning = true
        return true
    }

    func stopTuner() {
        guard isTunerRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        isTunerRunning = false
        tunerFrequencyHz = 0
        tunerNoteName = "--"
        tunerCentsOffset = 0
        tunerConfidence = 0
    }

    // MARK: - Multitrack Playback & Recording
    func startPlayback(project: StudioProject, store: ProjectStore) {
        stopPlayback()
        configureAudioSession(recordEnabled: false)

        let anySolo = project.tracks.contains { $0.isSolo }
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRateHz, channels: 2)!

        for track in project.tracks {
            if track.isMuted || (anySolo && !track.isSolo) { continue }
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            player.volume = track.volume
            player.pan = track.pan
            trackPlayers[track.id] = player

            for clip in track.audioClips {
                let url = store.resolveAudioURL(projectId: project.id, relativePath: clip.relativeAudioPath)
                if let file = try? AVAudioFile(forReading: url) {
                    let offsetFrames = AVAudioFramePosition(max(0.0, clip.startTimeSec - playheadSeconds) * sampleRateHz)
                    let startTime = AVAudioTime(sampleTime: offsetFrames, atRate: sampleRateHz)
                    player.scheduleFile(file, at: startTime, completionHandler: nil)
                }
            }
            player.play()
        }

        if !engine.isRunning {
            try? engine.start()
        }
        isPlaying = true
        let startPlayhead = playheadSeconds
        let startWall = Date()
        playheadTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isPlaying else { return }
                self.playheadSeconds = startPlayhead + Date().timeIntervalSince(startWall)
                if project.loopEnabled, self.playheadSeconds >= (project.loopEndBeat * 60.0 / project.bpm) {
                    self.playheadSeconds = project.loopStartBeat * 60.0 / project.bpm
                }
            }
        }
    }

    func stopPlayback() {
        playheadTimer?.invalidate()
        playheadTimer = nil
        for (_, player) in trackPlayers {
            player.stop()
            engine.detach(player)
        }
        trackPlayers.removeAll()
        isPlaying = false
    }

    func startRecording(project: StudioProject, track: StudioTrack, store: ProjectStore) async -> Bool {
        let granted = await requestMicrophonePermission()
        guard granted else { return false }

        configureAudioSession(recordEnabled: true)
        let audioDir = store.projectAudioFolder(for: project.id)
        try? FileManager.default.createDirectory(at: audioDir, withIntermediateDirectories: true)

        let fileName = "take_\(UUID().uuidString.prefix(8)).wav"
        let outURL = audioDir.appendingPathComponent(fileName)
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)

        guard let avFile = try? AVAudioFile(forWriting: outURL, settings: format.settings) else {
            return false
        }
        activeRecorderFile = avFile
        recordingTrackId = track.id
        recordingStartSec = playheadSeconds
        recordingRelPath = "audio/\(fileName)"

        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            try? self?.activeRecorderFile?.write(from: buffer)
        }

        startPlayback(project: project, store: store)
        isRecording = true
        return true
    }

    func stopRecording(project: inout StudioProject, store: ProjectStore) {
        guard isRecording else { return }
        engine.inputNode.removeTap(onBus: 0)
        activeRecorderFile = nil
        isRecording = false
        let endSec = playheadSeconds
        stopPlayback()

        if let tid = recordingTrackId,
           let idx = project.tracks.firstIndex(where: { $0.id == tid }) {
            let dur = max(0.25, endSec - recordingStartSec)
            let takeNumber = (project.tracks[idx].audioClips.first?.takes.count ?? 0) + 1
            let take = TakeClip(name: "Take \(takeNumber)", relativeAudioPath: recordingRelPath, durationSeconds: dur)
            let clip = AudioClip(
                name: "Vocal Recording \(takeNumber)",
                relativeAudioPath: recordingRelPath,
                startTimeSec: recordingStartSec,
                durationSec: dur,
                takes: [take]
            )
            project.tracks[idx].audioClips.append(clip)
            store.saveProject(project)
        }
    }

    // MARK: - Offline Preview Audio / Mastering / Export
    func previewSingleFile(url: URL) {
        stopPlayback()
        configureAudioSession(recordEnabled: false)
        let player = AVAudioPlayerNode()
        let key = UUID()
        engine.attach(player)
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRateHz, channels: 2)!
        engine.connect(player, to: engine.mainMixerNode, format: format)
        if let file = try? AVAudioFile(forReading: url) {
            player.scheduleFile(file, at: nil, completionHandler: nil)
        }
        if !engine.isRunning { try? engine.start() }
        player.play()
        trackPlayers[key] = player
        isPlaying = true
    }

    func exportAndMasterProject(project: StudioProject, store: ProjectStore) -> URL? {
        // Bounce audio clips into a stereo float mixdown, apply track AutoPitch/FX, then apply MasteringEngine
        let sampleRate = 48000.0
        var maxSec = 4.0
        for track in project.tracks {
            for clip in track.audioClips {
                maxSec = max(maxSec, clip.startTimeSec + clip.durationSec)
            }
            for mclip in track.midiClips {
                maxSec = max(maxSec, (mclip.startBeat + mclip.durationBeats) * (60.0 / project.bpm))
            }
        }
        let totalFrames = Int(ceil(maxSec * sampleRate))
        var mixL = [Float](repeating: 0, count: totalFrames)
        var mixR = [Float](repeating: 0, count: totalFrames)
        let anySolo = project.tracks.contains { $0.isSolo }

        for track in project.tracks {
            if track.isMuted || (anySolo && !track.isSolo) { continue }
            var trL = [Float](repeating: 0, count: totalFrames)
            var trR = [Float](repeating: 0, count: totalFrames)

            for clip in track.audioClips {
                let url = store.resolveAudioURL(projectId: project.id, relativePath: clip.relativeAudioPath)
                if let file = try? AVAudioFile(forReading: url),
                   let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) {
                    try? file.read(into: buf)
                    let chCount = Int(buf.format.channelCount)
                    let frames = Int(buf.frameLength)
                    let dstStart = Int(clip.startTimeSec * sampleRate)
                    if let ch0 = buf.floatChannelData?[0] {
                        let ch1 = chCount > 1 ? buf.floatChannelData![1] : ch0
                        for i in 0..<frames {
                            let d = dstStart + i
                            if d >= 0 && d < totalFrames {
                                trL[d] += ch0[i] * clip.gain
                                trR[d] += ch1[i] * clip.gain
                            }
                        }
                    }
                }
            }

            // Apply AutoPitch if enabled
            if track.autoPitch.enabled, let ap = da_autopitch_create(sampleRate) {
                defer { da_autopitch_destroy(ap) }
                da_autopitch_set_params(
                    ap,
                    Int32(track.autoPitch.rootKey.semitoneIndex),
                    track.autoPitch.scale.dspIndex,
                    track.autoPitch.retuneSpeedMs,
                    track.autoPitch.humanize,
                    track.autoPitch.mix,
                    track.autoPitch.preset.dspIndex,
                    1
                )
                var mono = zip(trL, trR).map { 0.5 * ($0 + $1) }
                var tuned = [Float](repeating: 0, count: totalFrames)
                da_autopitch_process(ap, &mono, &tuned, totalFrames)
                trL = tuned
                trR = tuned
            }

            // Apply FX Rack
            if let fx = da_fx_rack_create(sampleRate) {
                defer { da_fx_rack_destroy(fx) }
                da_fx_rack_set_eq(fx, track.fx.eqEnabled ? 1 : 0, track.fx.eqLowDb, track.fx.eqMidDb, track.fx.eqHighDb)
                da_fx_rack_set_compressor(fx, track.fx.compressorEnabled ? 1 : 0, track.fx.compThresholdDb, track.fx.compRatio, track.fx.compAttackMs, track.fx.compReleaseMs, track.fx.compMakeupDb)
                da_fx_rack_set_gate(fx, track.fx.gateEnabled ? 1 : 0, track.fx.gateThresholdDb)
                da_fx_rack_set_reverb(fx, track.fx.reverbEnabled ? 1 : 0, track.fx.reverbRoomSize, track.fx.reverbDamping, track.fx.reverbWet)
                da_fx_rack_set_delay(fx, track.fx.delayEnabled ? 1 : 0, track.fx.delayMs, track.fx.delayFeedback, track.fx.delayWet)
                da_fx_rack_set_chorus(fx, track.fx.chorusEnabled ? 1 : 0, track.fx.chorusRateHz, track.fx.chorusDepth, track.fx.chorusWet)
                da_fx_rack_set_amp(fx, track.fx.ampEnabled ? 1 : 0, track.fx.ampDrive, track.fx.ampTone, track.fx.ampLevel)
                da_fx_rack_set_limiter(fx, track.fx.limiterEnabled ? 1 : 0, track.fx.limiterCeilingDb)
                da_fx_rack_process_stereo(fx, &trL, &trR, totalFrames)
            }

            let panL = cos((track.pan + 1.0) * 0.25 * Float.pi)
            let panR = sin((track.pan + 1.0) * 0.25 * Float.pi)
            for i in 0..<totalFrames {
                mixL[i] += trL[i] * track.volume * panL
                mixR[i] += trR[i] * track.volume * panR
            }
        }

        da_master_stereo_buffer(
            &mixL,
            &mixR,
            totalFrames,
            sampleRate,
            project.mastering.preset.dspIndex,
            Int32(project.mastering.intensity),
            project.mastering.eqLowDb,
            project.mastering.eqMidDb,
            project.mastering.eqHighDb
        )

        let safeTitle = project.title.replacingOccurrences(of: "/", with: "-")
        let outURL = store.exportsDirectory.appendingPathComponent("\(safeTitle)_Mastered.wav")
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 2, interleaved: false)!
        guard let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(totalFrames)),
              let outFile = try? AVAudioFile(forWriting: outURL, settings: format.settings) else {
            return nil
        }
        pcm.frameLength = AVAudioFrameCount(totalFrames)
        if let dstL = pcm.floatChannelData?[0], let dstR = pcm.floatChannelData?[1] {
            mixL.withUnsafeBufferPointer { dstL.update(from: $0.baseAddress!, count: totalFrames) }
            mixR.withUnsafeBufferPointer { dstR.update(from: $0.baseAddress!, count: totalFrames) }
        }
        try? outFile.write(from: pcm)
        store.recalculateStorage()
        return outURL
    }

    static func midiNoteLabel(_ midi: Int) -> String {
        guard midi >= 0 && midi <= 127 else { return "--" }
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let name = names[midi % 12]
        let octave = (midi / 12) - 1
        return "\(name)\(octave)"
    }
}
