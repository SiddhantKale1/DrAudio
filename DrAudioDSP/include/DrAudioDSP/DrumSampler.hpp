#pragma once

#include "Types.hpp"
#include <array>
#include <vector>

namespace draudio {

enum class DrumVoiceType : int {
    Kick = 0,
    Snare = 1,
    ClosedHat = 2,
    OpenHat = 3,
    Clap = 4,
    Bass808 = 5,
    Tom = 6,
    Perc = 7
};

class DrumSampler {
public:
    explicit DrumSampler(double sampleRate = 48000.0);

    void setSampleRate(double sampleRate);
    void loadPadSample(int padIndex, const std::vector<float>& monoSample);
    void triggerPad(int padIndex, float velocity = 1.0f, float pitchSemitones = 0.0f, float pan = 0.0f);
    void renderStereo(float* left, float* right, size_t count);

    static std::vector<float> synthesizeDrumHit(DrumVoiceType type, double sampleRate, int kitStyle = 0);

private:
    struct ActiveHit {
        bool active = false;
        int padIndex = 0;
        double readPos = 0.0;
        double speed = 1.0;
        float gain = 1.0f;
        float pan = 0.0f;
    };

    double sampleRate_ = 48000.0;
    std::array<std::vector<float>, 16> padSamples_;
    std::array<ActiveHit, 24> activeHits_;
};

} // namespace draudio
