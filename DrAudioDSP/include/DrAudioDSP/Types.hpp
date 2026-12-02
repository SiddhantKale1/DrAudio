#pragma once

#include <cstdint>
#include <vector>
#include <string>
#include <cmath>
#include <algorithm>

namespace draudio {

constexpr float kPi = 3.14159265358979323846f;
constexpr float kTwoPi = 6.28318530717958647692f;

struct StereoBuffer {
    double sampleRate = 48000.0;
    std::vector<float> left;
    std::vector<float> right;

    void resize(size_t frames) {
        left.assign(frames, 0.0f);
        right.assign(frames, 0.0f);
    }

    size_t frameCount() const {
        return std::min(left.size(), right.size());
    }
};

struct PitchResult {
    float frequencyHz = 0.0f;
    float confidence = 0.0f;
    int midiNote = -1;
    float centsOffset = 0.0f;
};

struct MidiNoteEvent {
    double startSec = 0.0;
    double durationSec = 0.25;
    int midiNote = 60;
    uint8_t velocity = 100;
};

enum class ScaleType : int {
    Chromatic = 0,
    Major = 1,
    Minor = 2,
    PentatonicMajor = 3,
    PentatonicMinor = 4,
    Dorian = 5
};

enum class AutoPitchPreset : int {
    Classic = 0,
    ModernRap = 1,
    Robot = 2,
    BigHarmony = 3,
    Duet = 4
};

enum class MasterPreset : int {
    Universal = 0,
    Fire = 1,
    Clarity = 2,
    Tape = 3,
    Natural = 4,
    Spatial = 5,
    Cinematic = 6,
    Punch = 7
};

inline float dbToGain(float db) {
    return std::pow(10.0f, db / 20.0f);
}

inline float gainToDb(float gain) {
    return 20.0f * std::log10(std::max(gain, 1e-7f));
}

inline float midiToFreq(float midi) {
    return 440.0f * std::pow(2.0f, (midi - 69.0f) / 12.0f);
}

inline float freqToMidi(float hz) {
    if (hz <= 1e-3f) return 0.0f;
    return 69.0f + 12.0f * std::log2(hz / 440.0f);
}

} // namespace draudio
