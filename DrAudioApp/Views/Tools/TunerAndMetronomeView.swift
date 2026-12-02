import SwiftUI

struct TunerAndMetronomeView: View {
    @EnvironmentObject var audioEngine: AudioEngineManager
    @State private var tuningPreset: String = "Chromatic"
    @State private var showMicDenied: Bool = false

    private let tuningPresets = ["Chromatic", "Guitar (EADGBE)", "Drop D", "Bass (EADG)", "Ukulele"]

    private var inTune: Bool {
        audioEngine.tunerConfidence > 0.6 && abs(audioEngine.tunerCentsOffset) < 6.0
    }

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            VStack(spacing: 24) {
                Picker("Tuning", selection: $tuningPreset) {
                    ForEach(tuningPresets, id: \.self) { p in Text(p).tag(p) }
                }
                .pickerStyle(.menu)
                .padding(.horizontal)

                Spacer()

                VStack(spacing: 10) {
                    Text(audioEngine.tunerNoteName)
                        .font(.system(size: 72, weight: .bold, design: .rounded))
                        .foregroundColor(inTune ? DrAudioTheme.playGreen : DrAudioTheme.textPrimary)

                    Text(String(format: "%.1f Hz", audioEngine.tunerFrequencyHz))
                        .font(.system(.title3, design: .monospaced))
                        .foregroundColor(DrAudioTheme.textSecondary)

                    // Cents needle bar (-50 to +50)
                    GeometryReader { geo in
                        let norm = max(-1.0, min(1.0, Double(audioEngine.tunerCentsOffset) / 50.0))
                        let xPos = geo.size.width * 0.5 + norm * (geo.size.width * 0.42)
                        ZStack {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(DrAudioTheme.panel)
                                .frame(height: 16)
                            Rectangle()
                                .fill(DrAudioTheme.playGreen.opacity(0.45))
                                .frame(width: 4, height: 24)
                            Circle()
                                .fill(inTune ? DrAudioTheme.playGreen : DrAudioTheme.amber)
                                .frame(width: 20, height: 20)
                                .position(x: xPos, y: geo.size.height / 2)
                        }
                    }
                    .frame(height: 30)
                    .padding(.horizontal, 28)

                    Text(String(format: "%+.1f cents", audioEngine.tunerCentsOffset))
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundColor(inTune ? DrAudioTheme.playGreen : DrAudioTheme.textSecondary)
                }

                Spacer()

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
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(audioEngine.isTunerRunning ? DrAudioTheme.recordRed : DrAudioTheme.playGreen)
                        .foregroundColor(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .padding(.horizontal)
                .padding(.bottom, 20)
            }
            .padding(.top)
        }
        .navigationTitle("Instrument Tuner")
        .onDisappear { audioEngine.stopTuner() }
        .alert("Microphone Permission Required", isPresented: $showMicDenied) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please allow microphone access in Settings to use the Instrument Tuner.")
        }
    }
}
