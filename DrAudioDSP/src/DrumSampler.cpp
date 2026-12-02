#include "DrAudioDSP/DrumSampler.hpp"
#include <cmath>
#include <algorithm>
#include <cstdint>

namespace draudio {

namespace {
float pseudoNoise(uint32_t& state) {
    state = state * 1664525u + 1013904223u;
    return (static_cast<float>(state & 0xFFFFu) / 32768.0f) - 1.0f;
}
} // namespace

DrumSampler::DrumSampler(double sampleRate) {
    setSampleRate(sampleRate);
    for (int i = 0; i < 8; ++i) {
        padSamples_[i] = synthesizeDrumHit(static_cast<DrumVoiceType>(i), sampleRate_, 0);
    }
}

void DrumSampler::setSampleRate(double sampleRate) {
    sampleRate_ = std::max(8000.0, sampleRate);
}

void DrumSampler::loadPadSample(int padIndex, const std::vector<float>& monoSample) {
    if (padIndex < 0 || padIndex >= 16) return;
    padSamples_[padIndex] = monoSample;
}

void DrumSampler::triggerPad(int padIndex, float velocity, float pitchSemitones, float pan) {
    if (padIndex < 0 || padIndex >= 16 || padSamples_[padIndex].empty()) return;
    ActiveHit* slot = nullptr;
    for (auto& h : activeHits_) {
        if (!h.active) {
            slot = &h;
            break;
        }
    }
    if (!slot) slot = &activeHits_[0];
    slot->active = true;
    slot->padIndex = padIndex;
    slot->readPos = 0.0;
    slot->speed = std::pow(2.0, static_cast<double>(pitchSemitones) / 12.0);
    slot->gain = std::clamp(velocity, 0.05f, 1.5f);
    slot->pan = std::clamp(pan, -1.0f, 1.0f);
}

void DrumSampler::renderStereo(float* left, float* right, size_t count) {
    if (!left || !right || count == 0) return;
    std::fill(left, left + count, 0.0f);
    std::fill(right, right + count, 0.0f);

    for (auto& h : activeHits_) {
        if (!h.active) continue;
        const auto& sample = padSamples_[h.padIndex];
        if (sample.empty()) {
            h.active = false;
            continue;
        }
        const float gL = h.gain * std::cos((h.pan + 1.0f) * 0.25f * kPi);
        const float gR = h.gain * std::sin((h.pan + 1.0f) * 0.25f * kPi);

        for (size_t i = 0; i < count; ++i) {
            const size_t idx0 = static_cast<size_t>(h.readPos);
            if (idx0 + 1 >= sample.size()) {
                h.active = false;
                break;
            }
            const float frac = static_cast<float>(h.readPos - static_cast<double>(idx0));
            const float s = sample[idx0] * (1.0f - frac) + sample[idx0 + 1] * frac;
            left[i] += s * gL;
            right[i] += s * gR;
            h.readPos += h.speed;
        }
    }
}

std::vector<float> DrumSampler::synthesizeDrumHit(DrumVoiceType type, double sampleRate, int kitStyle) {
    const double durSec = (type == DrumVoiceType::Bass808) ? 0.65 : (type == DrumVoiceType::OpenHat ? 0.35 : 0.26);
    const size_t n = static_cast<size_t>(durSec * sampleRate);
    std::vector<float> out(n, 0.0f);
    uint32_t rng = 0x12345678u + static_cast<uint32_t>(kitStyle * 997);

    float phase = 0.0f;
    float prevNoise = 0.0f;

    for (size_t i = 0; i < n; ++i) {
        const float t = static_cast<float>(i) / static_cast<float>(sampleRate);
        const float noise = pseudoNoise(rng);
        float sample = 0.0f;

        switch (type) {
            case DrumVoiceType::Kick: {
                const float f = 48.0f + 135.0f * std::exp(-t * 28.0f);
                phase += f / static_cast<float>(sampleRate);
                const float env = std::exp(-t * 10.5f);
                sample = std::tanh(std::sin(kTwoPi * phase) * 1.4f) * env;
                break;
            }
            case DrumVoiceType::Snare: {
                const float body = std::sin(kTwoPi * 185.0f * t) * std::exp(-t * 18.0f);
                const float hp = noise - prevNoise * 0.65f;
                prevNoise = noise;
                sample = (0.45f * body + 0.65f * hp * std::exp(-t * 14.0f));
                break;
            }
            case DrumVoiceType::ClosedHat: {
                const float hp = noise - prevNoise * 0.88f;
                prevNoise = noise;
                sample = hp * std::exp(-t * 52.0f) * 0.65f;
                break;
            }
            case DrumVoiceType::OpenHat: {
                const float hp = noise - prevNoise * 0.85f;
                prevNoise = noise;
                sample = hp * std::exp(-t * 11.0f) * 0.6f;
                break;
            }
            case DrumVoiceType::Clap: {
                const float burst = (t < 0.03f) ? (0.5f + 0.5f * std::sin(kTwoPi * 110.0f * t)) : 1.0f;
                const float bp = (noise - prevNoise * 0.5f) * burst;
                prevNoise = noise;
                sample = bp * std::exp(-t * 15.0f) * 0.75f;
                break;
            }
            case DrumVoiceType::Bass808: {
                const float f = 45.0f + 55.0f * std::exp(-t * 36.0f);
                phase += f / static_cast<float>(sampleRate);
                sample = std::tanh(std::sin(kTwoPi * phase) * 1.6f) * std::exp(-t * 3.8f);
                break;
            }
            case DrumVoiceType::Tom: {
                const float f = 92.0f + 70.0f * std::exp(-t * 20.0f);
                phase += f / static_cast<float>(sampleRate);
                sample = std::sin(kTwoPi * phase) * std::exp(-t * 11.0f);
                break;
            }
            case DrumVoiceType::Perc:
            default: {
                const float f = 540.0f + 220.0f * std::exp(-t * 40.0f);
                phase += f / static_cast<float>(sampleRate);
                sample = std::sin(kTwoPi * phase) * std::exp(-t * 24.0f) * 0.7f;
                break;
            }
        }
        out[i] = std::clamp(sample, -1.0f, 1.0f);
    }
    return out;
}

} // namespace draudio
