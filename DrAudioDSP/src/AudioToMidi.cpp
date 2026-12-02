#include "DrAudioDSP/AudioToMidi.hpp"
#include "DrAudioDSP/PitchDetector.hpp"
#include <cmath>
#include <algorithm>

namespace draudio {

std::vector<MidiNoteEvent> AudioToMidi::convert(const StereoBuffer& buffer, double bpm, int quantizeSubdiv) {
    std::vector<MidiNoteEvent> events;
    const size_t N = buffer.frameCount();
    if (N < 2048 || buffer.sampleRate <= 0.0) return events;

    std::vector<float> mono(N);
    for (size_t i = 0; i < N; ++i) {
        mono[i] = 0.5f * (buffer.left[i] + buffer.right[i]);
    }

    const size_t winSize = 2048;
    const size_t hopSize = 512;

    bool inNote = false;
    MidiNoteEvent current;
    int lastMidi = -1;

    for (size_t pos = 0; pos + winSize <= N; pos += hopSize) {
        double energy = 0.0;
        for (size_t i = 0; i < winSize; ++i) {
            const float s = mono[pos + i];
            energy += static_cast<double>(s * s);
        }
        const float rms = static_cast<float>(std::sqrt(energy / static_cast<double>(winSize)));
        const double tSec = static_cast<double>(pos) / buffer.sampleRate;

        PitchResult pr = PitchDetector::detectYIN(mono.data() + pos, winSize, buffer.sampleRate, 70.0f, 1100.0f);
        const bool voiced = (rms > 0.02f) && (pr.confidence > 0.65f) && (pr.midiNote >= 24 && pr.midiNote <= 108);

        if (voiced) {
            if (!inNote) {
                inNote = true;
                current.startSec = tSec;
                current.midiNote = pr.midiNote;
                current.velocity = static_cast<uint8_t>(std::clamp(rms * 320.0f, 45.0f, 127.0f));
                lastMidi = pr.midiNote;
            } else if (std::abs(pr.midiNote - lastMidi) >= 1) {
                // Pitch changed -> finalize previous note if >= 50ms
                current.durationSec = tSec - current.startSec;
                if (current.durationSec >= 0.05) {
                    events.push_back(current);
                }
                current.startSec = tSec;
                current.midiNote = pr.midiNote;
                current.velocity = static_cast<uint8_t>(std::clamp(rms * 320.0f, 45.0f, 127.0f));
                lastMidi = pr.midiNote;
            }
        } else if (inNote) {
            current.durationSec = tSec - current.startSec;
            if (current.durationSec >= 0.05) {
                events.push_back(current);
            }
            inNote = false;
            lastMidi = -1;
        }
    }

    if (inNote) {
        current.durationSec = static_cast<double>(N) / buffer.sampleRate - current.startSec;
        if (current.durationSec >= 0.05) {
            events.push_back(current);
        }
    }

    if (quantizeSubdiv > 0 && bpm > 20.0) {
        const double gridSec = (60.0 / bpm) * (4.0 / static_cast<double>(quantizeSubdiv));
        for (auto& ev : events) {
            ev.startSec = std::round(ev.startSec / gridSec) * gridSec;
            ev.durationSec = std::max(gridSec, std::round(ev.durationSec / gridSec) * gridSec);
        }
    }

    return events;
}

} // namespace draudio
