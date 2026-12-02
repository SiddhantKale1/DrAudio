#pragma once

#include "Types.hpp"

namespace draudio {

struct StemOutputs {
    StereoBuffer vocals;
    StereoBuffer drums;
    StereoBuffer bass;
    StereoBuffer other;
};

class StemSplitter {
public:
    // Pure C++ STFT + HPSS (Harmonic-Percussive Source Separation) + Mid/Side & Sub-band masking.
    // On iOS, StemSplitterCoordinator prefers CoreML HTDemucs when bundled and falls back to this engine.
    static StemOutputs split4Stems(const StereoBuffer& mix);
};

} // namespace draudio
