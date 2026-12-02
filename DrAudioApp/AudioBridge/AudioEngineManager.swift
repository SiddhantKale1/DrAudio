import Foundation
import AVFoundation
import Combine
import DrAudioDSP

enum ExportAudioFormat: String, CaseIterable, Identifiable {
    case wav16 = "WAV 16-bit"
    case wav24 = "WAV 24-bit"
    case m4a = "M4A (AAC)"

    var id: String { rawValue }
}

@MainActor
final class AudioEngineManager: ObservableObject {
    @Published var isPlaying: Bool = false
    @Published var isRecording: Bool = false
    @Published var isRecordingPaused: Bool = false
    @Published var isTunerRunning: Bool = false
    @Published var isCountInActive: Bool = false
    @Published var countdownSecondsRemaining: Int = 0
    @Published var playheadSeconds: Double = 0.0
    @Published var metronomeEnabled: Bool = false
    @Published var countInEnabled: Bool = false
    @Published var countdown3SecEnabled: Bool = false
    @Published var liveMonitoringEnabled: Bool = false
    @Published var masterVolume: Float = 1.0
    @Published var sampleRateHz: Double = 48000.0
    @Published var bufferFrames: Int = 256
    @Published var masterPeakLevel: Float = 0.0
    @Published var lastMeasuredLufs: Float = -14.0

    // Live Tuner readouts
    @Published var tunerFrequencyHz: Float = 0.0
    @Published var tunerNoteName: String = "--"
    @Published var tunerCentsOffset: Float = 0.0
    @Published var tunerConfidence: Float = 0.0

    private let engine = AVAudioEngine()
    private var synthHandle: DASynthHandle?
    private var synthNode: AVAudioSourceNode?
    private var trackPlayerNodes: [UUID: AVAudioPlayerNode] = [:]
    private var trackPeakBuffers: [UUID: [Float]] = [:]
    private var previewPlayerNode: AVAudioPlayerNode?
    private var playheadTimer: Timer?
    private var metronomeTimer: Timer?
    private var activeRecorderFile: AVAudioFile?
    private var recordingTrackId: UUID?
    private var recordingStartSec: Double = 0.0
    private var recordingRelPath: String = ""
    private var activeRenderSampleRate: Double = 48000.0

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

    // MARK: - Standalone / Live Metronome Click
    func playMetronomeClick(accent: Bool) {
        configureAudioSession(recordEnabled: isRecording)
        let sr = sampleRateHz
        let frames = Int(sr * 0.045)
        let freq: Float = accent ? 1100.0 : 760.0
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sr, channels: 2, interleaved: false)!
        guard let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else { return }
        pcm.frameLength = AVAudioFrameCount(frames)
        if let l = pcm.floatChannelData?[0], let r = pcm.floatChannelData?[1] {
            for i in 0..<frames {
                let t = Float(i) / Float(sr)
                let val = sin(2.0 * Float.pi * freq * t) * exp(-t * 95.0) * (accent ? 0.55 : 0.35)
                l[i] = val
                r[i] = val
            }
        }
        let player = previewPlayerNode ?? {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            previewPlayerNode = p
            return p
        }()
        if !engine.isRunning { try? engine.start() }
        player.scheduleBuffer(pcm, at: nil, options: [], completionHandler: nil)
        if !player.isPlaying { player.play() }
    }

    func startStandaloneMetronome(bpm: Double, beatsPerBar: Int = 4) {
        stopStandaloneMetronome()
        var beat = 0
        let interval = 60.0 / max(40.0, bpm)
        playMetronomeClick(accent: true)
        beat = 1
        metronomeTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.playMetronomeClick(accent: (beat % max(1, beatsPerBar)) == 0)
                beat += 1
            }
        }
    }

    func stopStandaloneMetronome() {
        metronomeTimer?.invalidate()
        metronomeTimer = nil
    }

    // MARK: - Per-Track Rendering (used for Real-Time Mixer + Export)
    private func projectDurationSeconds(_ project: StudioProject) -> Double {
        let beatToSec = 60.0 / max(40.0, project.bpm)
        var maxSec = 4.0
        for track in project.tracks {
            for clip in track.audioClips {
                let effDur = clip.durationSec / Double(max(0.5, clip.playbackRate))
                maxSec = max(maxSec, clip.startTimeSec + effDur)
            }
            for mclip in track.midiClips {
                maxSec = max(maxSec, (mclip.startBeat + mclip.durationBeats) * beatToSec)
            }
            if track.type == .drumMachine {
                maxSec = max(maxSec, Double(track.drumPattern.stepCount) * (beatToSec / 4.0) * 4.0)
            }
        }
        return maxSec
    }

    private func renderTrackStereo(
        track: StudioTrack,
        project: StudioProject,
        store: ProjectStore,
        totalFrames: Int,
        sampleRate sr: Double,
        applyAutoPitch: Bool = true
    ) -> (left: [Float], right: [Float]) {
        let beatToSec = 60.0 / max(40.0, project.bpm)
        var trL = [Float](repeating: 0, count: totalFrames)
        var trR = [Float](repeating: 0, count: totalFrames)

        // 1. Audio Clips
        for clip in track.audioClips {
            let url = store.resolveAudioURL(projectId: project.id, relativePath: clip.relativeAudioPath)
            guard let file = try? AVAudioFile(forReading: url),
                  let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { continue }
            try? file.read(into: buf)
            let srcSr = file.processingFormat.sampleRate
            let chCount = Int(buf.format.channelCount)
            let srcFrames = Int(buf.frameLength)
            guard srcFrames > 0, let ch0 = buf.floatChannelData?[0] else { continue }
            let ch1 = chCount > 1 ? buf.floatChannelData![1] : ch0

            let speed = Double(max(0.5, min(2.0, clip.playbackRate))) * (srcSr / sr)
            let offsetSamples = max(0.0, clip.sourceOffsetSec * srcSr)
            let outCount = min(
                totalFrames - min(totalFrames, Int(clip.startTimeSec * sr)),
                Int(clip.durationSec * sr / Double(max(0.5, clip.playbackRate)))
            )
            guard outCount > 0 else { continue }

            var clipL = [Float](repeating: 0, count: outCount)
            var clipR = [Float](repeating: 0, count: outCount)
            for i in 0..<outCount {
                let pos = offsetSamples + Double(i) * speed
                let i0 = min(srcFrames - 1, Int(pos))
                let i1 = min(srcFrames - 1, i0 + 1)
                let frac = Float(pos - Double(i0))
                clipL[i] = (ch0[i0] * (1 - frac) + ch0[i1] * frac) * clip.gain
                clipR[i] = (ch1[i0] * (1 - frac) + ch1[i1] * frac) * clip.gain
            }

            if abs(clip.pitchSemitones) >= 0.05 {
                var shiftedL = [Float](repeating: 0, count: outCount)
                var shiftedR = [Float](repeating: 0, count: outCount)
                da_pitch_shift_stereo(&clipL, &clipR, &shiftedL, &shiftedR, outCount, sr, clip.pitchSemitones)
                clipL = shiftedL
                clipR = shiftedR
            }

            let dstStart = max(0, Int(clip.startTimeSec * sr))
            let fadeInFrames = Int(clip.fadeInSec * sr)
            let fadeOutFrames = Int(clip.fadeOutSec * sr)
            for i in 0..<outCount {
                let d = dstStart + i
                if d >= totalFrames { break }
                var env: Float = 1.0
                if fadeInFrames > 0 && i < fadeInFrames {
                    env *= Float(i) / Float(fadeInFrames)
                }
                if fadeOutFrames > 0 && i + fadeOutFrames > outCount {
                    env *= Float(outCount - i) / Float(fadeOutFrames)
                }
                trL[d] += clipL[i] * env
                trR[d] += clipR[i] * env
            }
        }

        // 2. MIDI Clips via SynthEngine
        for mclip in track.midiClips where !mclip.notes.isEmpty {
            let daEvents: [DAMidiEvent] = mclip.notes.map { n in
                DAMidiEvent(
                    start_sec: (mclip.startBeat + n.startBeat) * beatToSec,
                    duration_sec: max(0.05, n.durationBeats * beatToSec),
                    midi_note: Int32(n.midiNote),
                    velocity: UInt8(max(1, min(127, n.velocity)))
                )
            }
            var midiL = [Float](repeating: 0, count: totalFrames)
            var midiR = [Float](repeating: 0, count: totalFrames)
            daEvents.withUnsafeBufferPointer { ptr in
                da_render_midi_notes_stereo(Int32(mclip.presetId), ptr.baseAddress, daEvents.count, sr, &midiL, &midiR, totalFrames)
            }
            for i in 0..<totalFrames {
                trL[i] += midiL[i]
                trR[i] += midiR[i]
            }
        }

        // 3. Drum Machine Pattern via DrumSampler
        if track.type == .drumMachine {
            let stepsCount = max(1, track.drumPattern.stepCount)
            var flatSteps = [UInt8](repeating: 0, count: 5 * stepsCount)
            for lane in 0..<min(5, track.drumPattern.steps.count) {
                for s in 0..<min(stepsCount, track.drumPattern.steps[lane].count) {
                    flatSteps[lane * stepsCount + s] = track.drumPattern.steps[lane][s] ? 1 : 0
                }
            }
            if flatSteps.contains(1) {
                let kitStyle: Int32 = track.drumPattern.kitId == "lofi_boom" ? 1 : (track.drumPattern.kitId == "house_club" ? 2 : 0)
                var dL = [Float](repeating: 0, count: totalFrames)
                var dR = [Float](repeating: 0, count: totalFrames)
                flatSteps.withUnsafeBufferPointer { ptr in
                    da_render_drum_pattern_stereo(kitStyle, project.bpm, Float(track.drumPattern.swing), ptr.baseAddress, Int32(stepsCount), sr, &dL, &dR, totalFrames)
                }
                for i in 0..<totalFrames {
                    trL[i] += dL[i]
                    trR[i] += dR[i]
                }
            }
        }

        // 4. AutoPitch
        if applyAutoPitch && track.autoPitch.enabled, let ap = da_autopitch_create(sr) {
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
            da_autopitch_set_advanced(ap, track.autoPitch.correctionAmount, track.autoPitch.formantSemitones)
            var mono = zip(trL, trR).map { 0.5 * ($0 + $1) }
            var tuned = [Float](repeating: 0, count: totalFrames)
            da_autopitch_process(ap, &mono, &tuned, totalFrames)
            trL = tuned
            trR = tuned
        }

        // 5. FX Rack (includes De-Esser)
        if let fx = da_fx_rack_create(sr) {
            defer { da_fx_rack_destroy(fx) }
            da_fx_rack_set_eq(fx, track.fx.eqEnabled ? 1 : 0, track.fx.eqLowDb, track.fx.eqMidDb, track.fx.eqHighDb)
            da_fx_rack_set_compressor(fx, track.fx.compressorEnabled ? 1 : 0, track.fx.compThresholdDb, track.fx.compRatio, track.fx.compAttackMs, track.fx.compReleaseMs, track.fx.compMakeupDb)
            da_fx_rack_set_deesser(fx, track.fx.deEsserEnabled ? 1 : 0, track.fx.deEsserFreqHz, track.fx.deEsserIntensity)
            da_fx_rack_set_gate(fx, track.fx.gateEnabled ? 1 : 0, track.fx.gateThresholdDb)
            da_fx_rack_set_reverb(fx, track.fx.reverbEnabled ? 1 : 0, track.fx.reverbRoomSize, track.fx.reverbDamping, track.fx.reverbWet)
            da_fx_rack_set_delay(fx, track.fx.delayEnabled ? 1 : 0, track.fx.delayMs, track.fx.delayFeedback, track.fx.delayWet)
            da_fx_rack_set_chorus(fx, track.fx.chorusEnabled ? 1 : 0, track.fx.chorusRateHz, track.fx.chorusDepth, track.fx.chorusWet)
            da_fx_rack_set_amp(fx, track.fx.ampEnabled ? 1 : 0, track.fx.ampDrive, track.fx.ampTone, track.fx.ampLevel)
            da_fx_rack_set_limiter(fx, track.fx.limiterEnabled ? 1 : 0, track.fx.limiterCeilingDb)
            da_fx_rack_process_stereo(fx, &trL, &trR, totalFrames)
        }

        return (trL, trR)
    }

    // MARK: - Live Per-Track Playback (Mute / Solo / Volume / Pan work in real time!)
    func updateLiveTrackMix(project: StudioProject) {
        let anySolo = project.tracks.contains { $0.isSolo }
        engine.mainMixerNode.outputVolume = masterVolume
        for track in project.tracks {
            guard let player = trackPlayerNodes[track.id] else { continue }
            let audible = !track.isMuted && (!anySolo || track.isSolo)
            player.volume = audible ? track.volume : 0.0
            player.pan = track.pan
        }
    }

    func startPlayback(project: StudioProject, store: ProjectStore) {
        stopPlayback()
        configureAudioSession(recordEnabled: isRecording)

        let sr = sampleRateHz
        activeRenderSampleRate = sr
        let maxSec = projectDurationSeconds(project)
        let totalFrames = Int(ceil(maxSec * sr))
        let startFrame = min(max(0, Int(playheadSeconds * sr)), max(0, totalFrames - 1))
        let remainingFrames = max(1, totalFrames - startFrame)
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sr, channels: 2, interleaved: false)!

        var scheduledNodes: [AVAudioPlayerNode] = []
        let anySolo = project.tracks.contains { $0.isSolo }

        for track in project.tracks {
            let rendered = renderTrackStereo(track: track, project: project, store: store, totalFrames: totalFrames, sampleRate: sr)
            guard let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(remainingFrames)) else { continue }
            pcm.frameLength = AVAudioFrameCount(remainingFrames)
            if let dstL = pcm.floatChannelData?[0], let dstR = pcm.floatChannelData?[1] {
                rendered.left.withUnsafeBufferPointer { ptr in
                    if let base = ptr.baseAddress { dstL.update(from: base + startFrame, count: remainingFrames) }
                }
                rendered.right.withUnsafeBufferPointer { ptr in
                    if let base = ptr.baseAddress { dstR.update(from: base + startFrame, count: remainingFrames) }
                }
            }

            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            let audible = !track.isMuted && (!anySolo || track.isSolo)
            player.volume = audible ? track.volume : 0.0
            player.pan = track.pan
            trackPlayerNodes[track.id] = player
            trackPeakBuffers[track.id] = rendered.left
            scheduledNodes.append(player)

            if project.loopEnabled {
                player.scheduleBuffer(pcm, at: nil, options: .loops, completionHandler: nil)
            } else {
                player.scheduleBuffer(pcm, at: nil, options: [], completionHandler: nil)
            }
        }

        // Optional Metronome Track Node
        if metronomeEnabled {
            let clickPlayer = AVAudioPlayerNode()
            let beatToSec = 60.0 / max(40.0, project.bpm)
            var metroL = [Float](repeating: 0, count: remainingFrames)
            var metroR = [Float](repeating: 0, count: remainingFrames)
            let framesPerBeat = max(1, Int(beatToSec * sr))
            let clickFrames = Int(0.035 * sr)
            let numBeats = max(1, project.timeSignatureNumerator)
            var beatIndex = 0
            var pos = 0
            while pos < remainingFrames {
                let accent = (beatIndex % numBeats) == 0
                let f: Float = accent ? 1100.0 : 760.0
                for c in 0..<clickFrames where (pos + c) < remainingFrames {
                    let t = Float(c) / Float(sr)
                    let click = sin(2.0 * Float.pi * f * t) * exp(-t * 95.0) * (accent ? 0.42 : 0.25)
                    metroL[pos + c] = click
                    metroR[pos + c] = click
                }
                pos += framesPerBeat
                beatIndex += 1
            }
            if let mpcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(remainingFrames)) {
                mpcm.frameLength = AVAudioFrameCount(remainingFrames)
                if let dstL = mpcm.floatChannelData?[0], let dstR = mpcm.floatChannelData?[1] {
                    metroL.withUnsafeBufferPointer { dstL.update(from: $0.baseAddress!, count: remainingFrames) }
                    metroR.withUnsafeBufferPointer { dstR.update(from: $0.baseAddress!, count: remainingFrames) }
                }
                engine.attach(clickPlayer)
                engine.connect(clickPlayer, to: engine.mainMixerNode, format: format)
                trackPlayerNodes[UUID()] = clickPlayer
                scheduledNodes.append(clickPlayer)
                clickPlayer.scheduleBuffer(mpcm, at: nil, options: project.loopEnabled ? .loops : [], completionHandler: nil)
            }
        }

        engine.mainMixerNode.outputVolume = masterVolume
        if !engine.isRunning {
            try? engine.start()
        }
        for p in scheduledNodes {
            p.play()
        }
        isPlaying = true

        let startPlayhead = playheadSeconds
        let startWall = Date()
        playheadTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isPlaying else { return }
                let nextPos = startPlayhead + Date().timeIntervalSince(startWall)
                if project.loopEnabled {
                    let loopEnd = max(1.0, project.loopEndBeat * 60.0 / project.bpm)
                    self.playheadSeconds = nextPos >= loopEnd ? (project.loopStartBeat * 60.0 / project.bpm) : nextPos
                } else if nextPos >= maxSec {
                    self.stopPlayback()
                    self.playheadSeconds = 0
                } else {
                    self.playheadSeconds = nextPos
                }

                let frameIdx = min(totalFrames - 1, max(0, Int(self.playheadSeconds * sr)))
                var peak: Float = 0.0
                for (_, buf) in self.trackPeakBuffers where frameIdx < buf.count {
                    peak = max(peak, abs(buf[frameIdx]))
                }
                self.masterPeakLevel = min(1.0, peak * self.masterVolume)
            }
        }
    }

    func stopPlayback() {
        playheadTimer?.invalidate()
        playheadTimer = nil
        for (_, p) in trackPlayerNodes {
            p.stop()
            engine.detach(p)
        }
        trackPlayerNodes.removeAll()
        trackPeakBuffers.removeAll()
        if let p = previewPlayerNode {
            p.stop()
            engine.detach(p)
            previewPlayerNode = nil
        }
        masterPeakLevel = 0
        isPlaying = false
    }

    // MARK: - Recording (with Countdown / Count-In, Live Monitoring, Pause / Resume / Retake)
    func startRecording(project: StudioProject, track: StudioTrack, store: ProjectStore) async -> Bool {
        let granted = await requestMicrophonePermission()
        guard granted else { return false }

        if countdown3SecEnabled {
            for sec in [3, 2, 1] {
                countdownSecondsRemaining = sec
                playMetronomeClick(accent: sec == 1)
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            countdownSecondsRemaining = 0
        } else if countInEnabled {
            isCountInActive = true
            let beatDur = 60.0 / max(40.0, project.bpm)
            let beats = max(1, project.timeSignatureNumerator)
            for b in 0..<beats {
                playMetronomeClick(accent: b == 0)
                try? await Task.sleep(nanoseconds: UInt64(beatDur * 1_000_000_000))
            }
            isCountInActive = false
        }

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
        isRecordingPaused = false

        if liveMonitoringEnabled {
            engine.connect(input, to: engine.mainMixerNode, format: format)
        }

        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self, !self.isRecordingPaused else { return }
            try? self.activeRecorderFile?.write(from: buffer)
        }

        isRecording = true
        startPlayback(project: project, store: store)
        return true
    }

    func pauseRecording() {
        guard isRecording && !isRecordingPaused else { return }
        isRecordingPaused = true
        stopPlayback()
    }

    func resumeRecording(project: StudioProject, store: ProjectStore) {
        guard isRecording && isRecordingPaused else { return }
        isRecordingPaused = false
        startPlayback(project: project, store: store)
    }

    func retakeRecording(project: StudioProject, track: StudioTrack, store: ProjectStore) async -> Bool {
        if isRecording {
            engine.inputNode.removeTap(onBus: 0)
            activeRecorderFile = nil
            let abandoned = store.resolveAudioURL(projectId: project.id, relativePath: recordingRelPath)
            try? FileManager.default.removeItem(at: abandoned)
            isRecording = false
            isRecordingPaused = false
            stopPlayback()
            playheadSeconds = recordingStartSec
        }
        return await startRecording(project: project, track: track, store: store)
    }

    func stopRecording(project: inout StudioProject, store: ProjectStore) {
        guard isRecording else { return }
        engine.inputNode.removeTap(onBus: 0)
        if liveMonitoringEnabled {
            engine.disconnectNodeInput(engine.mainMixerNode, bus: 0)
        }
        activeRecorderFile = nil
        isRecording = false
        isRecordingPaused = false
        let endSec = playheadSeconds
        stopPlayback()

        if let tid = recordingTrackId,
           let idx = project.tracks.firstIndex(where: { $0.id == tid }) {
            let dur = max(0.25, endSec - recordingStartSec)
            let takeNumber = (project.tracks[idx].audioClips.first?.takes.count ?? 0) + 1
            let take = TakeClip(name: "Take \(takeNumber)", relativeAudioPath: recordingRelPath, durationSeconds: dur)
            if var existingClip = project.tracks[idx].audioClips.last,
               abs(existingClip.startTimeSec - recordingStartSec) < 0.75 {
                existingClip.takes.append(take)
                existingClip.relativeAudioPath = recordingRelPath
                existingClip.durationSec = max(existingClip.durationSec, dur)
                project.tracks[idx].audioClips[project.tracks[idx].audioClips.count - 1] = existingClip
            } else {
                let clip = AudioClip(
                    name: "Vocal Take \(takeNumber)",
                    relativeAudioPath: recordingRelPath,
                    startTimeSec: recordingStartSec,
                    durationSec: dur,
                    takes: [take]
                )
                project.tracks[idx].audioClips.append(clip)
            }
            store.saveProject(project)
        }
    }

    // MARK: - Live Previews (AutoPitch A/B, Single File, Sampler Slices)
    func previewSingleFile(url: URL) {
        stopPlayback()
        configureAudioSession(recordEnabled: false)
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRateHz, channels: 2)!
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        previewPlayerNode = player
        if let file = try? AVAudioFile(forReading: url) {
            player.scheduleFile(file, at: nil, completionHandler: nil)
        }
        if !engine.isRunning { try? engine.start() }
        player.play()
        isPlaying = true
    }

    func previewTrackWithAutoPitchAB(track: StudioTrack, project: StudioProject, store: ProjectStore, bypassAutoPitch: Bool) {
        stopPlayback()
        configureAudioSession(recordEnabled: false)
        let sr = sampleRateHz
        let totalFrames = Int(ceil(projectDurationSeconds(project) * sr))
        let rendered = renderTrackStereo(track: track, project: project, store: store, totalFrames: totalFrames, sampleRate: sr, applyAutoPitch: !bypassAutoPitch)
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sr, channels: 2, interleaved: false)!
        guard let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(totalFrames)) else { return }
        pcm.frameLength = AVAudioFrameCount(totalFrames)
        if let dstL = pcm.floatChannelData?[0], let dstR = pcm.floatChannelData?[1] {
            rendered.left.withUnsafeBufferPointer { dstL.update(from: $0.baseAddress!, count: totalFrames) }
            rendered.right.withUnsafeBufferPointer { dstR.update(from: $0.baseAddress!, count: totalFrames) }
        }
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        previewPlayerNode = player
        if !engine.isRunning { try? engine.start() }
        player.scheduleBuffer(pcm, at: nil, options: [], completionHandler: nil)
        player.play()
        isPlaying = true
    }

    func previewSamplerSlice(url: URL, trimStartNorm: Double, trimEndNorm: Double, pitchSemitones: Int, sliceIndex: Int?) {
        stopPlayback()
        configureAudioSession(recordEnabled: false)
        guard let file = try? AVAudioFile(forReading: url),
              let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { return }
        try? file.read(into: buf)
        let total = Int(buf.frameLength)
        guard total > 16, let ch0 = buf.floatChannelData?[0] else { return }
        let ch1 = buf.format.channelCount > 1 ? buf.floatChannelData![1] : ch0
        let sr = file.processingFormat.sampleRate

        let regionStart = Int(Double(total) * max(0.0, min(0.95, trimStartNorm)))
        let regionEnd = Int(Double(total) * max(trimStartNorm + 0.05, min(1.0, trimEndNorm)))
        let regionLen = max(16, regionEnd - regionStart)

        let sliceStart: Int
        let sliceLen: Int
        if let idx = sliceIndex {
            let step = max(16, regionLen / 16)
            sliceStart = min(regionEnd - 16, regionStart + idx * step)
            sliceLen = min(step, regionEnd - sliceStart)
        } else {
            sliceStart = regionStart
            sliceLen = regionLen
        }

        var inL = Array(UnsafeBufferPointer(start: ch0 + sliceStart, count: sliceLen))
        var inR = Array(UnsafeBufferPointer(start: ch1 + sliceStart, count: sliceLen))
        if pitchSemitones != 0 {
            var outL = [Float](repeating: 0, count: sliceLen)
            var outR = [Float](repeating: 0, count: sliceLen)
            da_pitch_shift_stereo(&inL, &inR, &outL, &outR, sliceLen, sr, Float(pitchSemitones))
            inL = outL
            inR = outR
        }

        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sr, channels: 2, interleaved: false)!
        guard let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sliceLen)) else { return }
        pcm.frameLength = AVAudioFrameCount(sliceLen)
        if let dstL = pcm.floatChannelData?[0], let dstR = pcm.floatChannelData?[1] {
            inL.withUnsafeBufferPointer { dstL.update(from: $0.baseAddress!, count: sliceLen) }
            inR.withUnsafeBufferPointer { dstR.update(from: $0.baseAddress!, count: sliceLen) }
        }

        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        previewPlayerNode = player
        if !engine.isRunning { try? engine.start() }
        player.scheduleBuffer(pcm, at: nil, options: [], completionHandler: nil)
        player.play()
        isPlaying = true
    }

    func trimSilence(clip: AudioClip, projectId: UUID, store: ProjectStore) -> AudioClip? {
        let srcURL = store.resolveAudioURL(projectId: projectId, relativePath: clip.relativeAudioPath)
        let audioDir = store.projectAudioFolder(for: projectId)
        let outName = "trimmed_\(UUID().uuidString.prefix(6)).wav"
        let dstURL = audioDir.appendingPathComponent(outName)
        guard da_trim_silence_wav(srcURL.path, dstURL.path, -40.0) == 1,
              let file = try? AVAudioFile(forReading: dstURL) else { return nil }
        var updated = clip
        updated.relativeAudioPath = "audio/\(outName)"
        updated.durationSec = max(0.25, Double(file.length) / file.processingFormat.sampleRate)
        updated.sourceOffsetSec = 0
        return updated
    }

    // MARK: - Mastering & Multi-Format Export (WAV 16/24-bit, M4A, Stems)
    func exportProject(
        project: StudioProject,
        store: ProjectStore,
        format exportFormat: ExportAudioFormat,
        exportSampleRate: Double,
        applyMastering: Bool
    ) async -> URL? {
        let sr = exportSampleRate
        let totalFrames = Int(ceil(projectDurationSeconds(project) * sr))
        var mixL = [Float](repeating: 0, count: totalFrames)
        var mixR = [Float](repeating: 0, count: totalFrames)
        let anySolo = project.tracks.contains { $0.isSolo }

        for track in project.tracks {
            if track.isMuted || (anySolo && !track.isSolo) { continue }
            let tr = renderTrackStereo(track: track, project: project, store: store, totalFrames: totalFrames, sampleRate: sr)
            let panL = cos((track.pan + 1.0) * 0.25 * Float.pi)
            let panR = sin((track.pan + 1.0) * 0.25 * Float.pi)
            for i in 0..<totalFrames {
                mixL[i] += tr.left[i] * track.volume * panL * masterVolume
                mixR[i] += tr.right[i] * track.volume * panR * masterVolume
            }
        }

        if applyMastering {
            da_master_stereo_buffer(
                &mixL,
                &mixR,
                totalFrames,
                sr,
                project.mastering.preset.dspIndex,
                Int32(project.mastering.intensity),
                project.mastering.eqLowDb,
                project.mastering.eqMidDb,
                project.mastering.eqHighDb
            )
            lastMeasuredLufs = da_measure_lufs_stereo(mixL, mixR, totalFrames, sr)
        } else {
            for i in 0..<totalFrames {
                mixL[i] = tanh(mixL[i])
                mixR[i] = tanh(mixR[i])
            }
            lastMeasuredLufs = da_measure_lufs_stereo(mixL, mixR, totalFrames, sr)
        }

        let safeTitle = project.title.replacingOccurrences(of: "/", with: "-")
        let suffix = applyMastering ? "Mastered" : "Mix"

        if exportFormat == .wav24 {
            let outURL = store.exportsDirectory.appendingPathComponent("\(safeTitle)_\(suffix)_24bit.wav")
            guard da_write_wav24_stereo(outURL.path, &mixL, &mixR, totalFrames, sr) == 1 else { return nil }
            store.recalculateStorage()
            return outURL
        }

        // Write 16-bit PCM WAV first (either final target or intermediate for M4A)
        let wavURL = store.exportsDirectory.appendingPathComponent("\(safeTitle)_\(suffix).wav")
        let avFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sr, channels: 2, interleaved: false)!
        guard let pcm = AVAudioPCMBuffer(pcmFormat: avFormat, frameCapacity: AVAudioFrameCount(totalFrames)),
              let outFile = try? AVAudioFile(forWriting: wavURL, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: sr,
                AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false
              ]) else { return nil }
        pcm.frameLength = AVAudioFrameCount(totalFrames)
        if let dstL = pcm.floatChannelData?[0], let dstR = pcm.floatChannelData?[1] {
            mixL.withUnsafeBufferPointer { dstL.update(from: $0.baseAddress!, count: totalFrames) }
            mixR.withUnsafeBufferPointer { dstR.update(from: $0.baseAddress!, count: totalFrames) }
        }
        try? outFile.write(from: pcm)

        if exportFormat == .wav16 {
            store.recalculateStorage()
            return wavURL
        }

        // Convert WAV -> M4A (AAC)
        let m4aURL = store.exportsDirectory.appendingPathComponent("\(safeTitle)_\(suffix).m4a")
        try? FileManager.default.removeItem(at: m4aURL)
        let asset = AVURLAsset(url: wavURL)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            return wavURL
        }
        session.outputURL = m4aURL
        session.outputFileType = .m4a
        await session.export()
        try? FileManager.default.removeItem(at: wavURL)
        store.recalculateStorage()
        return session.status == .completed ? m4aURL : nil
    }

    func exportIndividualStems(project: StudioProject, store: ProjectStore, sampleRate sr: Double) -> [URL] {
        let totalFrames = Int(ceil(projectDurationSeconds(project) * sr))
        var exported: [URL] = []
        let safeTitle = project.title.replacingOccurrences(of: "/", with: "-")
        for track in project.tracks where !track.isMuted {
            var tr = renderTrackStereo(track: track, project: project, store: store, totalFrames: totalFrames, sampleRate: sr)
            let safeTrack = track.name.replacingOccurrences(of: "/", with: "-")
            let url = store.exportsDirectory.appendingPathComponent("\(safeTitle)_Stem_\(safeTrack).wav")
            if da_write_wav24_stereo(url.path, &tr.left, &tr.right, totalFrames, sr) == 1 {
                exported.append(url)
            }
        }
        store.recalculateStorage()
        return exported
    }

    static func midiNoteLabel(_ midi: Int) -> String {
        guard midi >= 0 && midi <= 127 else { return "--" }
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let name = names[midi % 12]
        let octave = (midi / 12) - 1
        return "\(name)\(octave)"
    }
}
