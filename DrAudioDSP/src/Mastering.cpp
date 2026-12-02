#include "DrAudioDSP/Mastering.hpp"
#include "DrAudioDSP/Effects.hpp"
#include <cmath>
#include <algorithm>

namespace draudio {

float MasteringEngine::measureIntegratedLUFS(const float* left, const float* right, size_t count, double sampleRate) {
    if (!left || !right || count == 0) return -70.0f;

    // Approximate K-weighting with high-pass at 60 Hz + high-shelf +4 dB above 1.5 kHz
    BiquadFilter hpL, hpR, hsL, hsR;
    hpL.setHighPass(sampleRate, 60.0f, 0.707f);
    hpR.setHighPass(sampleRate, 60.0f, 0.707f);
    hsL.setHighShelf(sampleRate, 1500.0f, 4.0f);
    hsR.setHighShelf(sampleRate, 1500.0f, 4.0f);

    double sumSq = 0.0;
    for (size_t i = 0; i < count; ++i) {
        const float wl = hsL.process(hpL.process(left[i]));
        const float wr = hsR.process(hpR.process(right[i]));
        sumSq += static_cast<double>(wl * wl + wr * wr) * 0.5;
    }
    const double meanSq = sumSq / static_cast<double>(count);
    if (meanSq < 1e-12) return -70.0f;
    return static_cast<float>(-0.691 + 10.0 * std::log10(meanSq));
}

void MasteringEngine::processStereo(float* left, float* right, size_t count, double sampleRate, const MasteringParams& params) {
    if (!left || !right || count == 0) return;

    const float intensityNorm = std::clamp(static_cast<float>(params.intensity) / 10.0f, 0.0f, 1.0f);

    // Preset tonal & dynamic profiles
    float presetLow = 0.0f, presetMid = 0.0f, presetHigh = 0.0f;
    float targetLufs = -13.0f;
    float width = 1.05f;
    float tapeSat = 0.0f;

    switch (params.preset) {
        case MasterPreset::Fire:
            presetLow = 2.0f; presetMid = 0.5f; presetHigh = 1.8f; targetLufs = -9.5f; width = 1.15f; break;
        case MasterPreset::Clarity:
            presetLow = -0.5f; presetMid = 1.2f; presetHigh = 2.8f; targetLufs = -11.5f; width = 1.12f; break;
        case MasterPreset::Tape:
            presetLow = 1.5f; presetMid = 0.8f; presetHigh = -0.8f; targetLufs = -12.0f; tapeSat = 0.35f; break;
        case MasterPreset::Natural:
            presetLow = 0.2f; presetMid = 0.0f; presetHigh = 0.4f; targetLufs = -14.0f; width = 1.02f; break;
        case MasterPreset::Spatial:
            presetLow = 0.5f; presetMid = -0.5f; presetHigh = 1.5f; targetLufs = -12.5f; width = 1.28f; break;
        case MasterPreset::Cinematic:
            presetLow = 2.2f; presetMid = -0.4f; presetHigh = 1.2f; targetLufs = -13.0f; width = 1.22f; break;
        case MasterPreset::Punch:
            presetLow = 1.8f; presetMid = 1.4f; presetHigh = 1.0f; targetLufs = -10.5f; width = 1.08f; break;
        case MasterPreset::Universal:
        default:
            presetLow = 0.8f; presetMid = 0.4f; presetHigh = 1.0f; targetLufs = -11.5f; width = 1.08f; break;
    }

    const float lowDb = std::clamp(presetLow * intensityNorm + params.eqLowDb, -9.0f, 9.0f);
    const float midDb = std::clamp(presetMid * intensityNorm + params.eqMidDb, -9.0f, 9.0f);
    const float highDb = std::clamp(presetHigh * intensityNorm + params.eqHighDb, -9.0f, 9.0f);

    // Measure pre-master LUFS for automatic loudness boost
    const float inputLufs = measureIntegratedLUFS(left, right, count, sampleRate);
    const float desiredBoostDb = std::clamp((targetLufs - inputLufs) * (0.4f + 0.6f * intensityNorm), -3.0f, 12.0f);

    FxRack chain(sampleRate);
    chain.setEq({true, lowDb, midDb, highDb});
    chain.setCompressor({
        true,
        -16.0f - intensityNorm * 6.0f,
        2.0f + intensityNorm * 2.2f,
        15.0f,
        120.0f,
        desiredBoostDb * 0.6f
    });
    chain.setLimiter({true, -0.3f});

    // Apply stereo width & optional tape saturation before master chain
    const float effectiveWidth = 1.0f + (width - 1.0f) * intensityNorm;
    const float preGain = dbToGain(desiredBoostDb * 0.4f);

    for (size_t i = 0; i < count; ++i) {
        float l = left[i] * preGain;
        float r = right[i] * preGain;

        if (tapeSat > 0.0f) {
            const float drive = 1.0f + tapeSat * intensityNorm * 1.5f;
            l = std::tanh(l * drive) / std::tanh(drive);
            r = std::tanh(r * drive) / std::tanh(drive);
        }

        const float mid = 0.5f * (l + r);
        const float side = 0.5f * (l - r) * effectiveWidth;
        left[i] = mid + side;
        right[i] = mid - side;
    }

    chain.processStereo(left, right, count);
}

} // namespace draudio
