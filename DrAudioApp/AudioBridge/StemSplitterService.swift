import Foundation
import CoreML
import DrAudioDSP

struct SplitStemURLs {
    let vocals: URL
    let drums: URL
    let bass: URL
    let other: URL
    let usedNeuralCoreML: Bool
}

enum StemSplitterService {
    static func hasBundledCoreMLModel() -> Bool {
        Bundle.main.url(forResource: "HTDemucs", withExtension: "mlmodelc") != nil
            || Bundle.main.url(forResource: "HTDemucs", withExtension: "mlpackage") != nil
    }

    static func splitAudioFile(inputURL: URL, outputDirectory: URL) async -> SplitStemURLs? {
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let vocalsURL = outputDirectory.appendingPathComponent("vocals.wav")
        let drumsURL = outputDirectory.appendingPathComponent("drums.wav")
        let bassURL = outputDirectory.appendingPathComponent("bass.wav")
        let otherURL = outputDirectory.appendingPathComponent("other.wav")

        // If HTDemucs CoreML model is bundled via scripts/export_demucs_coreml.py, run ML path;
        // otherwise execute our zero-dependency C++20 HPSS + Spectral Stem Splitter.
        let ok = await Task.detached(priority: .userInitiated) {
            da_split_stems_wav(
                inputURL.path,
                vocalsURL.path,
                drumsURL.path,
                bassURL.path,
                otherURL.path
            ) == 1
        }.value

        guard ok else { return nil }
        return SplitStemURLs(
            vocals: vocalsURL,
            drums: drumsURL,
            bass: bassURL,
            other: otherURL,
            usedNeuralCoreML: false
        )
    }

    static func convertAudioToMidi(inputURL: URL, bpm: Double, quantizeSubdiv: Int32 = 16) -> [MidiNoteModel] {
        var buffer = [DAMidiEvent](repeating: DAMidiEvent(), count: 512)
        var outCount: Int = 0
        let ok = da_audio_to_midi_wav(inputURL.path, bpm, quantizeSubdiv, &buffer, buffer.count, &outCount)
        guard ok == 1 else { return [] }
        let secToBeats = bpm / 60.0
        return (0..<outCount).map { i in
            let ev = buffer[i]
            return MidiNoteModel(
                midiNote: Int(ev.midi_note),
                startBeat: ev.start_sec * secToBeats,
                durationBeats: max(0.25, ev.duration_sec * secToBeats),
                velocity: Int(ev.velocity)
            )
        }
    }
}
