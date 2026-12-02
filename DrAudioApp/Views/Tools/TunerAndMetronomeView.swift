import SwiftUI

struct TunerAndMetronomeView: View {
    @EnvironmentObject var audioEngine: AudioEngineManager
    @State private var tuningPreset: String = "Chromatic"
    @State private var showMicDenied: Bool = false
    @State private var standaloneBpm: Double = 120.0
    @State private var isClickRunning: Bool = false
    @State private var tapTimestamps: [Date] = []

    private let tuningPresets = ["Chromatic", "Guitar (EADGBE)", "Drop D", "Bass (EADG)", "Ukulele"]

    private var inTune: Bool {
        audioEngine.tunerConfidence > 0.6 && abs(audioEngine.tunerCentsOffset) < 6.0
    }

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 20) {
                    Picker("Tuning", selection: $tuningPreset) {
                        ForEach(tuningPresets, id: \.self) { p in Text(p).tag(p) }
                    }
                    .pickerStyle(.menu)
                    .padding(10)
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    // Analog-style Cents Arc Gauge
                    VStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .trim(from: 0.55, to: 0.95)
                                .stroke(DrAudioTheme.panel, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                                .frame(width: 220, height: 220)

                            let norm = max(-1.0, min(1.0, Double(audioEngine.tunerCentsOffset) / 50.0))
                            Rectangle()
                                .fill(inTune ? DrAudioTheme.playGreen : DrAudioTheme.amber)
                                .frame(width: 4, height: 86)
                                .offset(y: -43)
                                .rotationEffect(.degrees(norm * 68.0))
                                .animation(.easeOut(duration: 0.08), value: audioEngine.tunerCentsOffset)

                            VStack(spacing: 4) {
                                Text(audioEngine.tunerNoteName)
                                    .font(.system(size: 58, weight: .black, design: .rounded))
                                    .foregroundColor(inTune ? DrAudioTheme.playGreen : DrAudioTheme.textPrimary)
                                Text(String(format: "%.1f Hz • %+.1f¢", audioEngine.tunerFrequencyHz, audioEngine.tunerCentsOffset))
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(inTune ? DrAudioTheme.playGreen : DrAudioTheme.textSecondary)
                            }
                            .offset(y: 26)
                        }
                        .frame(height: 190)

                        Button {
                            if audioEngine.isTunerRunning {
                                audioEngine.stopTuner()
                            } else {
                                Task {
                                    let ok = await audioEngine.startTuner()
                                    if !ok { showMicDenied = true }
                                }
                            }
                        } label: {
                            Text(audioEngine.isTunerRunning ? "Stop Tuner" : "Start Microphone Tuner")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(audioEngine.isTunerRunning ? DrAudioTheme.recordRed : DrAudioTheme.playGreen)
                                .foregroundColor(.black)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // Standalone Metronome & Tap Tempo Card
                    VStack(spacing: 14) {
                        HStack {
                            Text("METRONOME & TAP TEMPO")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(DrAudioTheme.textSecondary)
                            Spacer()
                            Text("\(Int(standaloneBpm)) BPM")
                                .font(.system(.headline, design: .monospaced))
                                .foregroundColor(DrAudioTheme.amber)
                        }

                        Slider(value: $standaloneBpm, in: 50...220, step: 1)
                            .tint(DrAudioTheme.amber)
                            .onChange(of: standaloneBpm) { _, newBpm in
                                if isClickRunning {
                                    audioEngine.startStandaloneMetronome(bpm: newBpm)
                                }
                            }

                        HStack(spacing: 12) {
                            Button("Tap Tempo") {
                                let now = Date()
                                tapTimestamps = tapTimestamps.filter { now.timeIntervalSince($0) < 2.5 }
                                tapTimestamps.append(now)
                                if tapTimestamps.count >= 2 {
                                    let intervals = zip(tapTimestamps, tapTimestamps.dropFirst()).map { $1.timeIntervalSince($0) }
                                    let avg = intervals.reduce(0, +) / Double(intervals.count)
                                    if avg > 0.25 && avg < 1.5 {
                                        standaloneBpm = round(60.0 / avg)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(DrAudioTheme.indigo)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))

                            Button(isClickRunning ? "Stop Click" : "Start Click") {
                                isClickRunning.toggle()
                                if isClickRunning {
                                    audioEngine.startStandaloneMetronome(bpm: standaloneBpm)
                                } else {
                                    audioEngine.stopStandaloneMetronome()
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(isClickRunning ? DrAudioTheme.recordRed : DrAudioTheme.amber)
                            .foregroundColor(.black)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .padding()
                    .background(DrAudioTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .padding()
            }
        }
        .navigationTitle("Tuner & Metronome")
        .onDisappear {
            audioEngine.stopTuner()
            audioEngine.stopStandaloneMetronome()
            isClickRunning = false
        }
        .alert("Microphone Permission Required", isPresented: $showMicDenied) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please allow microphone access in Settings to use the Instrument Tuner.")
        }
    }
}
