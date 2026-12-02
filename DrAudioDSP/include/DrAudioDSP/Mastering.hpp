#pragma once

#include "Types.hpp"

namespace draudio {

struct MasteringParams {
    MasterPreset preset = MasterPreset::Universal;
    int intensity = 5; // 0..10 (11 steps)
    float eqLowDb = 0.0f;
    float eqMidDb = 0.0f;
    float eqHighDb = 0.0f;
};

class MasteringEngine {
public:
    static float measureIntegratedLUFS(const float* left, const float* right, size_t count, double sampleRate);
    static void processStereo(float* left, float* right, size_t count, double sampleRate, const MasteringParams& params);
};

} // namespace draudio
