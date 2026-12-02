#include "DrAudioDSP/AutoPitch.hpp"
#include <cmath>
#include <algorithm>

namespace draudio {

namespace {
constexpr size_t kRingSize = 8192;
constexpr size_t kAnalysisSize = 2048;
constexpr size_t kHopSize = 256;
constexpr float kGrainSizeSamples = 1440.0f; // ~30 ms at 48 kHz
} // namespace

AutoPitch::AutoPitch(double sampleRate) {
    setSampleRate(sampleRate);
    reset();
}

void AutoPitch::setSampleRate(double sampleRate) {
    sampleRate_ = std::max(8000.0, sampleRate);
    ringBuffer_.assign(kRingSize, 0.0f);
    analysisWindow_.assign(kAnalysisSize, 0.0f);
}

void AutoPitch::setParams(const AutoPitchParams& params) {
    params_ = params;
}

void AutoPitch::reset() {
    std::fill(ringBuffer_.begin(), ringBuffer_.end(), 0.0f);
    writePos_ = 0;
    samplesSinceAnalysis_ = 0;
    currentRatio_ = 1.0f;
    targetRatio_ = 1.0f;
    grainPhaseA_ = 0.0f;
    grainPhaseB_ = 0.5f;
    harmonyPhase1_ = 0.0f;
    harmonyPhase2_ = 0.0f;
    robotPhase_ = 0.0f;
    lastPitch_ = PitchResult{};
}

float AutoPitch::shiftSample(float delaySamples) const {
    const float clampedDelay = std::clamp(delaySamples, 1.0f, static_cast<float>(kRingSize - 4));
    float readIdx = static_cast<float>(writePos_) - clampedDelay;
    while (readIdx < 0.0f) readIdx += static_cast<float>(kRingSize);

    const size_t i0 = static_cast<size_t>(readIdx) % kRingSize;
    const size_t i1 = (i0 + 1) % kRingSize;
    const float frac = readIdx - std::floor(readIdx);
    return ringBuffer_[i0] * (1.0f - frac) + ringBuffer_[i1] * frac;
}

void AutoPitch::processBlockInternal() {
    for (size_t i = 0; i < kAnalysisSize; ++i) {
        const size_t idx = (writePos_ + kRingSize - kAnalysisSize + i) % kRingSize;
        analysisWindow_[i] = ringBuffer_[idx];
    }

    PitchResult pr = PitchDetector::detectYIN(analysisWindow_.data(), kAnalysisSize, sampleRate_, 70.0f, 950.0f);
    lastPitch_ = pr;

    if (pr.confidence > 0.55f && pr.frequencyHz > 65.0f) {
        const float exactMidi = freqToMidi(pr.frequencyHz);
        int targetMidi = PitchDetector::quantizeMidiToScale(exactMidi, params_.rootNote, params_.scale);

        const float corr = std::clamp(params_.correctionAmount, 0.0f, 1.0f);
        const float formantShift = std::clamp(params_.formantSemitones, -12.0f, 12.0f);

        if (params_.preset == AutoPitchPreset::Robot) {
            // Robotic hard lock + optional formant shift
            const float targetFreq = midiToFreq(static_cast<float>(targetMidi) + formantShift * 0.5f);
            targetRatio_ = targetFreq / pr.frequencyHz;
        } else {
            const float diffSemitones = static_cast<float>(targetMidi) - exactMidi;
            const float humanizeScale = 1.0f - std::clamp(params_.humanize * 0.45f, 0.0f, 0.45f);
            const float correctedSemitones = diffSemitones * humanizeScale * corr + formantShift * 0.35f;
            targetRatio_ = std::pow(2.0f, correctedSemitones / 12.0f);
        }
        targetRatio_ = std::clamp(targetRatio_, 0.5f, 2.0f);
    } else {
        targetRatio_ = 1.0f;
    }
}

void AutoPitch::process(const float* input, float* output, size_t count) {
    if (!input || !output || count == 0) return;

    if (!params_.enabled) {
        if (input != output) {
            std::copy(input, input + count, output);
        }
        return;
    }

    // Smoothing coefficient derived from retuneSpeedMs
    const float retuneSec = std::max(0.002f, params_.retuneSpeedMs / 1000.0f);
    const float effectiveRetune = (params_.preset == AutoPitchPreset::ModernRap || params_.preset == AutoPitchPreset::Robot)
                                  ? std::min(retuneSec, 0.008f)
                                  : retuneSec;
    const float coeff = 1.0f - std::exp(-1.0f / (static_cast<float>(sampleRate_) * effectiveRetune));

    for (size_t i = 0; i < count; ++i) {
        const float dry = input[i];
        ringBuffer_[writePos_] = dry;

        ++samplesSinceAnalysis_;
        if (samplesSinceAnalysis_ >= kHopSize) {
            samplesSinceAnalysis_ = 0;
            processBlockInternal();
        }

        currentRatio_ += coeff * (targetRatio_ - currentRatio_);

        // Dual-grain overlap-add pitch shifter (constant latency ~15 ms)
        const float rateDelta = (1.0f - currentRatio_) / kGrainSizeSamples;
        grainPhaseA_ += rateDelta;
        grainPhaseB_ += rateDelta;
        while (grainPhaseA_ >= 1.0f) grainPhaseA_ -= 1.0f;
        while (grainPhaseA_ < 0.0f) grainPhaseA_ += 1.0f;
        while (grainPhaseB_ >= 1.0f) grainPhaseB_ -= 1.0f;
        while (grainPhaseB_ < 0.0f) grainPhaseB_ += 1.0f;

        const float winA = 0.5f * (1.0f - std::cos(kTwoPi * grainPhaseA_));
        const float winB = 0.5f * (1.0f - std::cos(kTwoPi * grainPhaseB_));
        const float delayA = 64.0f + grainPhaseA_ * kGrainSizeSamples;
        const float delayB = 64.0f + grainPhaseB_ * kGrainSizeSamples;

        float tuned = shiftSample(delayA) * winA + shiftSample(delayB) * winB;

        // Preset styling
        if (params_.preset == AutoPitchPreset::Robot) {
            // Subtle metallic vocoder ring at target pitch
            const float robotFreq = lastPitch_.midiNote > 0 ? midiToFreq(static_cast<float>(lastPitch_.midiNote)) : 140.0f;
            robotPhase_ += robotFreq / static_cast<float>(sampleRate_);
            if (robotPhase_ >= 1.0f) robotPhase_ -= 1.0f;
            const float carrier = (robotPhase_ < 0.5f ? 1.0f : -1.0f) * 0.25f + 0.75f;
            tuned *= carrier;
        } else if (params_.preset == AutoPitchPreset::BigHarmony || params_.preset == AutoPitchPreset::Duet) {
            const float h1Ratio = (params_.preset == AutoPitchPreset::BigHarmony) ? 1.2599f : 1.4983f; // +4st or +7st
            const float h1Delta = (1.0f - (currentRatio_ * h1Ratio)) / kGrainSizeSamples;
            harmonyPhase1_ += h1Delta;
            while (harmonyPhase1_ >= 1.0f) harmonyPhase1_ -= 1.0f;
            while (harmonyPhase1_ < 0.0f) harmonyPhase1_ += 1.0f;
            const float hw1 = 0.5f * (1.0f - std::cos(kTwoPi * harmonyPhase1_));
            const float harm1 = shiftSample(64.0f + harmonyPhase1_ * kGrainSizeSamples) * hw1;

            if (params_.preset == AutoPitchPreset::BigHarmony) {
                const float h2Ratio = 1.4983f; // +7st fifth
                const float h2Delta = (1.0f - (currentRatio_ * h2Ratio)) / kGrainSizeSamples;
                harmonyPhase2_ += h2Delta;
                while (harmonyPhase2_ >= 1.0f) harmonyPhase2_ -= 1.0f;
                while (harmonyPhase2_ < 0.0f) harmonyPhase2_ += 1.0f;
                const float hw2 = 0.5f * (1.0f - std::cos(kTwoPi * harmonyPhase2_));
                const float harm2 = shiftSample(64.0f + harmonyPhase2_ * kGrainSizeSamples) * hw2;
                tuned = 0.65f * tuned + 0.25f * harm1 + 0.22f * harm2;
            } else {
                tuned = 0.72f * tuned + 0.32f * harm1;
            }
        }

        const float wet = std::clamp(params_.mix, 0.0f, 1.0f);
        output[i] = dry * (1.0f - wet) + tuned * wet;

        writePos_ = (writePos_ + 1) % kRingSize;
    }
}

} // namespace draudio
