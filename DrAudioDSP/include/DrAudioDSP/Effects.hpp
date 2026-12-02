#pragma once

#include "Types.hpp"
#include <array>
#include <vector>

namespace draudio {

class BiquadFilter {
public:
    void setLowShelf(double sampleRate, float freq, float gainDb, float slope = 0.707f);
    void setPeaking(double sampleRate, float freq, float q, float gainDb);
    void setHighShelf(double sampleRate, float freq, float gainDb, float slope = 0.707f);
    void setLowPass(double sampleRate, float freq, float q = 0.707f);
    void setHighPass(double sampleRate, float freq, float q = 0.707f);
    void reset();
    float process(float x);

private:
    float b0_ = 1.0f, b1_ = 0.0f, b2_ = 0.0f;
    float a1_ = 0.0f, a2_ = 0.0f;
    float z1_ = 0.0f, z2_ = 0.0f;
};

struct EqParams {
    bool enabled = false;
    float lowDb = 0.0f;
    float midDb = 0.0f;
    float highDb = 0.0f;
};

struct CompressorParams {
    bool enabled = false;
    float thresholdDb = -18.0f;
    float ratio = 4.0f;
    float attackMs = 10.0f;
    float releaseMs = 100.0f;
    float makeupDb = 0.0f;
};

struct GateParams {
    bool enabled = false;
    float thresholdDb = -45.0f;
};

struct ReverbParams {
    bool enabled = false;
    float roomSize = 0.55f;
    float damping = 0.45f;
    float wet = 0.25f;
};

struct DelayParams {
    bool enabled = false;
    float delayMs = 320.0f;
    float feedback = 0.35f;
    float wet = 0.25f;
};

struct ChorusParams {
    bool enabled = false;
    float rateHz = 1.2f;
    float depth = 0.45f;
    float wet = 0.30f;
};

struct AmpParams {
    bool enabled = false;
    float drive = 0.45f;
    float tone = 0.55f;
    float level = 0.8f;
};

struct LimiterParams {
    bool enabled = true;
    float ceilingDb = -0.3f;
};

struct DeEsserParams {
    bool enabled = false;
    float frequencyHz = 6500.0f;
    float intensity = 0.5f; // 0..1
};

class FxRack {
public:
    explicit FxRack(double sampleRate = 48000.0);

    void setSampleRate(double sampleRate);
    void reset();

    void setEq(const EqParams& p);
    void setCompressor(const CompressorParams& p);
    void setGate(const GateParams& p);
    void setReverb(const ReverbParams& p);
    void setDelay(const DelayParams& p);
    void setChorus(const ChorusParams& p);
    void setAmp(const AmpParams& p);
    void setLimiter(const LimiterParams& p);
    void setDeEsser(const DeEsserParams& p);

    void processStereo(float* left, float* right, size_t count);

private:
    void updateEqFilters();
    void updateAmpFilters();
    void updateDeEsserFilters();

    double sampleRate_ = 48000.0;

    EqParams eq_;
    CompressorParams comp_;
    GateParams gate_;
    ReverbParams reverb_;
    DelayParams delay_;
    ChorusParams chorus_;
    AmpParams amp_;
    LimiterParams limiter_;
    DeEsserParams deEsser_;

    BiquadFilter eqLowL_, eqMidL_, eqHighL_;
    BiquadFilter eqLowR_, eqMidR_, eqHighR_;
    BiquadFilter ampCabL_, ampCabR_, ampHpL_, ampHpR_;
    BiquadFilter deEssHpL_, deEssHpR_;

    float compEnv_ = 0.0f;
    float gateEnv_ = 0.0f;
    float deEssEnv_ = 0.0f;
    float limiterEnv_ = 1.0f;

    // Delay buffers
    std::vector<float> delayBufL_, delayBufR_;
    size_t delayIdx_ = 0;

    // Chorus buffers
    std::vector<float> chorusBufL_, chorusBufR_;
    size_t chorusIdx_ = 0;
    float chorusLfoPhase_ = 0.0f;

    // Schroeder Reverb comb & allpass buffers
    struct Comb {
        std::vector<float> buf;
        size_t idx = 0;
        float filterStore = 0.0f;
    };
    struct Allpass {
        std::vector<float> buf;
        size_t idx = 0;
    };
    std::array<Comb, 4> combsL_, combsR_;
    std::array<Allpass, 2> allpassL_, allpassR_;
};

} // namespace draudio
