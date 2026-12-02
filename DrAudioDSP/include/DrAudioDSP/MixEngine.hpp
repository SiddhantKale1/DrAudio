#pragma once

#include "Types.hpp"
#include "Effects.hpp"
#include "AutoPitch.hpp"
#include "SynthEngine.hpp"
#include <vector>
#include <string>

namespace draudio {

struct AutomationPoint {
    double timeSec = 0.0;
    float value = 1.0f;
};

struct AudioClipSpec {
    double startTimeSec = 0.0;
    double sourceOffsetSec = 0.0;
    double durationSec = 0.0;
    double fadeInSec = 0.01;
    double fadeOutSec = 0.01;
    float gain = 1.0f;
    StereoBuffer audio;
};

struct MidiClipSpec {
    double startTimeSec = 0.0;
    double durationSec = 4.0;
    SynthPreset preset = SynthPreset::GrandKeys;
    std::vector<MidiNoteEvent> notes;
};

struct TrackSpec {
    std::string id;
    float volume = 0.85f;
    float pan = 0.0f; // -1..+1
    bool muted = false;
    bool solo = false;
    AutoPitchParams autoPitch;
    EqParams eq;
    CompressorParams compressor;
    ReverbParams reverb;
    DelayParams delay;
    AmpParams amp;
    std::vector<AudioClipSpec> audioClips;
    std::vector<MidiClipSpec> midiClips;
    std::vector<AutomationPoint> volumeAutomation;
};

class MixEngine {
public:
    static StereoBuffer renderMixdown(
        const std::vector<TrackSpec>& tracks,
        double sampleRate = 48000.0,
        double totalDurationSec = 0.0
    );
};

} // namespace draudio
