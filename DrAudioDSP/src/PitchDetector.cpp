#include "DrAudioDSP/PitchDetector.hpp"
#include <vector>
#include <cmath>
#include <algorithm>
#include <array>

namespace draudio {

PitchResult PitchDetector::detectYIN(const float* samples, size_t count, double sampleRate, float minHz, float maxHz) {
    PitchResult result;
    if (!samples || count < 256 || sampleRate <= 0.0) {
        return result;
    }

    // Check RMS energy first to reject silence
    double energy = 0.0;
    for (size_t i = 0; i < count; ++i) {
        energy += static_cast<double>(samples[i]) * static_cast<double>(samples[i]);
    }
    const double rms = std::sqrt(energy / static_cast<double>(count));
    if (rms < 0.005) {
        return result;
    }

    const size_t minLag = std::max<size_t>(2, static_cast<size_t>(sampleRate / maxHz));
    const size_t maxLag = std::min(count / 2, static_cast<size_t>(sampleRate / minHz));
    if (maxLag <= minLag + 2) {
        return result;
    }

    const size_t halfLen = count / 2;
    std::vector<float> diff(maxLag + 1, 0.0f);
    for (size_t tau = 1; tau <= maxLag; ++tau) {
        double sum = 0.0;
        for (size_t j = 0; j < halfLen; ++j) {
            const float d = samples[j] - samples[j + tau];
            sum += static_cast<double>(d * d);
        }
        diff[tau] = static_cast<float>(sum);
    }

    // Cumulative mean normalized difference function (CMNDF)
    std::vector<float> cmndf(maxLag + 1, 1.0f);
    double runningSum = 0.0;
    for (size_t tau = 1; tau <= maxLag; ++tau) {
        runningSum += diff[tau];
        if (runningSum > 1e-12) {
            cmndf[tau] = static_cast<float>(diff[tau] * tau / runningSum);
        } else {
            cmndf[tau] = 1.0f;
        }
    }

    const float threshold = 0.15f;
    size_t bestTau = 0;
    for (size_t tau = minLag; tau < maxLag; ++tau) {
        if (cmndf[tau] < threshold) {
            while (tau + 1 <= maxLag && cmndf[tau + 1] < cmndf[tau]) {
                ++tau;
            }
            bestTau = tau;
            break;
        }
    }

    if (bestTau == 0) {
        float minVal = 1.0f;
        for (size_t tau = minLag; tau <= maxLag; ++tau) {
            if (cmndf[tau] < minVal) {
                minVal = cmndf[tau];
                bestTau = tau;
            }
        }
        if (minVal > 0.35f) {
            return result;
        }
    }

    // Parabolic interpolation around bestTau
    float refinedTau = static_cast<float>(bestTau);
    if (bestTau > 1 && bestTau < maxLag) {
        const float s0 = cmndf[bestTau - 1];
        const float s1 = cmndf[bestTau];
        const float s2 = cmndf[bestTau + 1];
        const float denom = 2.0f * (2.0f * s1 - s2 - s0);
        if (std::abs(denom) > 1e-6f) {
            refinedTau += (s0 - s2) / denom;
        }
    }

    if (refinedTau <= 0.0f) return result;

    result.frequencyHz = static_cast<float>(sampleRate / static_cast<double>(refinedTau));
    result.confidence = std::clamp(1.0f - cmndf[bestTau], 0.0f, 1.0f);
    const float exactMidi = freqToMidi(result.frequencyHz);
    result.midiNote = static_cast<int>(std::lround(exactMidi));
    result.centsOffset = (exactMidi - static_cast<float>(result.midiNote)) * 100.0f;
    return result;
}

int PitchDetector::quantizeMidiToScale(float fractionalMidi, int rootNote, ScaleType scale) {
    static constexpr std::array<int, 12> kChromatic = {0,1,2,3,4,5,6,7,8,9,10,11};
    static constexpr std::array<int, 7>  kMajor = {0,2,4,5,7,9,11};
    static constexpr std::array<int, 7>  kMinor = {0,2,3,5,7,8,10};
    static constexpr std::array<int, 5>  kPentMajor = {0,2,4,7,9};
    static constexpr std::array<int, 5>  kPentMinor = {0,3,5,7,10};
    static constexpr std::array<int, 7>  kDorian = {0,2,3,5,7,9,10};

    const int* intervals = kChromatic.data();
    size_t count = kChromatic.size();

    switch (scale) {
        case ScaleType::Major: intervals = kMajor.data(); count = kMajor.size(); break;
        case ScaleType::Minor: intervals = kMinor.data(); count = kMinor.size(); break;
        case ScaleType::PentatonicMajor: intervals = kPentMajor.data(); count = kPentMajor.size(); break;
        case ScaleType::PentatonicMinor: intervals = kPentMinor.data(); count = kPentMinor.size(); break;
        case ScaleType::Dorian: intervals = kDorian.data(); count = kDorian.size(); break;
        case ScaleType::Chromatic:
        default: break;
    }

    const int root = ((rootNote % 12) + 12) % 12;
    const int baseMidi = static_cast<int>(std::floor(fractionalMidi));

    int bestMidi = static_cast<int>(std::lround(fractionalMidi));
    float bestDist = 1e6f;

    for (int m = baseMidi - 12; m <= baseMidi + 12; ++m) {
        const int pc = ((m - root) % 12 + 12) % 12;
        bool inScale = false;
        for (size_t i = 0; i < count; ++i) {
            if (intervals[i] == pc) {
                inScale = true;
                break;
            }
        }
        if (inScale) {
            const float dist = std::abs(static_cast<float>(m) - fractionalMidi);
            if (dist < bestDist) {
                bestDist = dist;
                bestMidi = m;
            }
        }
    }
    return bestMidi;
}

} // namespace draudio
