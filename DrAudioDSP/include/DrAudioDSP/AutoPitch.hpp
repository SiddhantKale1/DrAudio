#pragma once

#include "Types.hpp"
#include "PitchDetector.hpp"
#include <vector>

namespace draudio {

struct AutoPitchParams {
    int rootNote = 0; // 0 = C .. 11 = B
    ScaleType scale = ScaleType::Major;
    float retuneSpeedMs = 25.0f;    // 0 = hard tune, 200 = gentle
    float humanize = 0.15f;         // 0..1
    float correctionAmount = 1.0f;  // 0..1
    float formantSemitones = 0.0f;  // -12..+12
    float mix = 1.0f;               // 0..1
    AutoPitchPreset preset = AutoPitchPreset::Classic;
    bool enabled = true;
};

class AutoPitch {
public:
    explicit AutoPitch(double sampleRate = 48000.0);

    void setSampleRate(double sampleRate);
    void setParams(const AutoPitchParams& params);
    const AutoPitchParams& params() const { return params_; }

    void reset();
    void process(const float* input, float* output, size_t count);
    PitchResult lastDetectedPitch() const { return lastPitch_; }

private:
    float shiftSample(float readPos) const;
    void processBlockInternal();

    double sampleRate_ = 48000.0;
    AutoPitchParams params_;
    PitchResult lastPitch_;

    std::vector<float> ringBuffer_;
    size_t writePos_ = 0;
    std::vector<float> analysisWindow_;
    std::vector<float> outputAccumulator_;
    size_t samplesSinceAnalysis_ = 0;

    float currentRatio_ = 1.0f;
    float targetRatio_ = 1.0f;
    float grainPhaseA_ = 0.0f;
    float grainPhaseB_ = 0.5f;
    float harmonyPhase1_ = 0.0f;
    float harmonyPhase2_ = 0.0f;
    float robotPhase_ = 0.0f;
};

} // namespace draudio
