#pragma once

#include "Types.hpp"
#include <vector>

namespace draudio {

class AudioToMidi {
public:
    static std::vector<MidiNoteEvent> convert(
        const StereoBuffer& buffer,
        double bpm = 120.0,
        int quantizeSubdiv = 16 // 4, 8, 16, or 0 for unquantized
    );
};

} // namespace draudio
