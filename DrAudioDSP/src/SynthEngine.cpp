#include "DrAudioDSP/SynthEngine.hpp"
#include <cmath>
#include <algorithm>

namespace draudio {

namespace {
float softSaw(float phase) {
    return 2.0f * phase - 1.0f;
}

float pulseWave(float phase, float width) {
    return phase < width ? 1.0f : -1.0f;
}
} // namespace

SynthEngine::SynthEngine(double sampleRate) {
    setSampleRate(sampleRate);
}

void SynthEngine::setSampleRate(double sampleRate) {
    sampleRate_ = std::max(8000.0, sampleRate);
}

void SynthEngine::setPreset(SynthPreset preset) {
    preset_ = preset;
}

void SynthEngine::noteOn(int midiNote, float velocity) {
    Voice* slot = nullptr;
    for (auto& v : voices_) {
        if (!v.active) {
            slot = &v;
            break;
        }
    }
    if (!slot) slot = &voices_[0];

    slot->active = true;
    slot->releasing = false;
    slot->midiNote = midiNote;
    slot->velocity = std::clamp(velocity, 0.05f, 1.0f);
    slot->phase1 = 0.0f;
    slot->phase2 = 0.25f;
    slot->env = 0.0f;
    slot->pan = std::clamp((midiNote - 60) / 48.0f, -0.35f, 0.35f);
    slot->lpFilter.reset();

    float cutoff = 4200.0f;
    switch (preset_) {
        case SynthPreset::WarmPad: cutoff = 1800.0f; break;
        case SynthPreset::PluckLead: cutoff = 5800.0f; break;
        case SynthPreset::Sub808: cutoff = 420.0f; break;
        case SynthPreset::ReeseBass: cutoff = 950.0f; break;
        case SynthPreset::ElectricPiano: cutoff = 3100.0f; break;
        case SynthPreset::GrandKeys:
        default: cutoff = 4500.0f; break;
    }
    slot->lpFilter.setLowPass(sampleRate_, cutoff, 0.8f);
}

void SynthEngine::noteOff(int midiNote) {
    for (auto& v : voices_) {
        if (v.active && v.midiNote == midiNote) {
            v.releasing = true;
        }
    }
}

void SynthEngine::allNotesOff() {
    for (auto& v : voices_) {
        v.releasing = true;
    }
}

void SynthEngine::renderStereo(float* left, float* right, size_t count) {
    if (!left || !right || count == 0) return;
    std::fill(left, left + count, 0.0f);
    std::fill(right, right + count, 0.0f);

    float attackSec = 0.008f;
    float releaseSec = 0.25f;
    switch (preset_) {
        case SynthPreset::WarmPad: attackSec = 0.22f; releaseSec = 0.75f; break;
        case SynthPreset::PluckLead: attackSec = 0.003f; releaseSec = 0.16f; break;
        case SynthPreset::Sub808: attackSec = 0.004f; releaseSec = 0.38f; break;
        case SynthPreset::ReeseBass: attackSec = 0.015f; releaseSec = 0.22f; break;
        case SynthPreset::ElectricPiano: attackSec = 0.005f; releaseSec = 0.32f; break;
        case SynthPreset::GrandKeys:
        default: attackSec = 0.006f; releaseSec = 0.28f; break;
    }

    const float attStep = 1.0f / std::max(1.0f, static_cast<float>(sampleRate_) * attackSec);
    const float relFactor = std::exp(-4.6f / std::max(1.0f, static_cast<float>(sampleRate_) * releaseSec));

    for (auto& v : voices_) {
        if (!v.active) continue;

        const float freq = midiToFreq(static_cast<float>(v.midiNote));
        const float dt1 = freq / static_cast<float>(sampleRate_);
        const float detune = (preset_ == SynthPreset::WarmPad || preset_ == SynthPreset::ReeseBass) ? 1.006f : 1.0015f;
        const float dt2 = (freq * detune) / static_cast<float>(sampleRate_);

        const float gainL = std::cos((v.pan + 1.0f) * 0.25f * kPi);
        const float gainR = std::sin((v.pan + 1.0f) * 0.25f * kPi);

        for (size_t i = 0; i < count; ++i) {
            if (!v.releasing) {
                v.env = std::min(1.0f, v.env + attStep);
            } else {
                v.env *= relFactor;
                if (v.env < 1e-4f) {
                    v.active = false;
                    break;
                }
            }

            float raw = 0.0f;
            switch (preset_) {
                case SynthPreset::Sub808:
                    raw = std::sin(kTwoPi * v.phase1) + 0.18f * std::tanh(2.2f * std::sin(kTwoPi * v.phase1));
                    break;
                case SynthPreset::ElectricPiano:
                    raw = 0.72f * std::sin(kTwoPi * v.phase1 + 0.35f * std::sin(kTwoPi * v.phase2 * 2.0f))
                        + 0.28f * std::sin(kTwoPi * v.phase1 * 2.0f);
                    break;
                case SynthPreset::WarmPad:
                case SynthPreset::ReeseBass:
                    raw = 0.5f * softSaw(v.phase1) + 0.5f * softSaw(v.phase2);
                    break;
                case SynthPreset::PluckLead:
                    raw = 0.6f * pulseWave(v.phase1, 0.35f) + 0.4f * softSaw(v.phase2);
                    break;
                case SynthPreset::GrandKeys:
                default:
                    raw = 0.55f * std::sin(kTwoPi * v.phase1) + 0.3f * softSaw(v.phase2) + 0.15f * std::sin(kTwoPi * v.phase1 * 3.0f);
                    break;
            }

            const float filtered = v.lpFilter.process(raw) * v.env * v.velocity * 0.22f;
            left[i] += filtered * gainL;
            right[i] += filtered * gainR;

            v.phase1 += dt1;
            v.phase2 += dt2;
            if (v.phase1 >= 1.0f) v.phase1 -= 1.0f;
            if (v.phase2 >= 1.0f) v.phase2 -= 1.0f;
        }
    }
}

} // namespace draudio
