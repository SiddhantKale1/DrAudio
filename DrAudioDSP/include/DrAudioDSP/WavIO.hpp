#pragma once

#include "Types.hpp"
#include <string>

namespace draudio {

class WavIO {
public:
    static bool readStereo(const std::string& path, StereoBuffer& outBuffer);
    static bool writeStereo16(const std::string& path, const StereoBuffer& buffer);
    static bool writeStereo24(const std::string& path, const StereoBuffer& buffer);
    static bool writeMono16(const std::string& path, const std::vector<float>& mono, double sampleRate);
    static StereoBuffer resampleLinear(const StereoBuffer& input, double targetSampleRate);
    static StereoBuffer trimSilence(const StereoBuffer& input, float thresholdDb = -42.0f);
};

} // namespace draudio
