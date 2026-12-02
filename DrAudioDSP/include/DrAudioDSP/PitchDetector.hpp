#pragma once

#include "Types.hpp"

namespace draudio {

class PitchDetector {
public:
    static PitchResult detectYIN(const float* samples, size_t count, double sampleRate, float minHz = 65.0f, float maxHz = 1100.0f);
    static int quantizeMidiToScale(float fractionalMidi, int rootNote, ScaleType scale);
};

} // namespace draudio
