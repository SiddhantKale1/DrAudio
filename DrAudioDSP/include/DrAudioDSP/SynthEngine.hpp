#pragma once

#include "Types.hpp"
#include "Effects.hpp"
#include <array>

namespace draudio {

enum class SynthPreset : int {
    GrandKeys = 0,
    WarmPad = 1,
    PluckLead = 2,
    Sub808 = 3,
    ReeseBass = 4,
    ElectricPiano = 5
};

class SynthEngine {
public:
    explicit SynthEngine(double sampleRate = 48000.0);

    void setSampleRate(double sampleRate);
    void setPreset(SynthPreset preset);
    void noteOn(int midiNote, float velocity);
    void noteOff(int midiNote);
    void allNotesOff();

    void renderStereo(float* left, float* right, size_t count);

private:
    struct Voice {
        bool active = false;
        bool releasing = false;
        int midiNote = 60;
        float velocity = 0.8f;
        float phase1 = 0.0f;
        float phase2 = 0.0f;
        float env = 0.0f;
        float pan = 0.0f;
        BiquadFilter lpFilter;
    };

    double sampleRate_ = 48000.0;
    SynthPreset preset_ = SynthPreset::GrandKeys;
    std::array<Voice, 16> voices_;
};

} // namespace draudio
