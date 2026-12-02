#include "DrAudioDSP/StemSplitter.hpp"
#include <cmath>
#include <complex>
#include <vector>
#include <algorithm>

namespace draudio {

namespace {
using Complex = std::complex<float>;

void fft(std::vector<Complex>& a, bool invert) {
    const size_t n = a.size();
    for (size_t i = 1, j = 0; i < n; ++i) {
        size_t bit = n >> 1;
        for (; j & bit; bit >>= 1) j ^= bit;
        j ^= bit;
        if (i < j) std::swap(a[i], a[j]);
    }
    for (size_t len = 2; len <= n; len <<= 1) {
        const float ang = kTwoPi / static_cast<float>(len) * (invert ? -1.0f : 1.0f);
        const Complex wlen(std::cos(ang), std::sin(ang));
        for (size_t i = 0; i < n; i += len) {
            Complex w(1.0f, 0.0f);
            for (size_t j = 0; j < len / 2; ++j) {
                const Complex u = a[i + j];
                const Complex v = a[i + j + len / 2] * w;
                a[i + j] = u + v;
                a[i + j + len / 2] = u - v;
                w *= wlen;
            }
        }
    }
    if (invert) {
        const float invN = 1.0f / static_cast<float>(n);
        for (auto& x : a) x *= invN;
    }
}

float medianOfWindow(std::vector<float>& scratch) {
    const size_t mid = scratch.size() / 2;
    std::nth_element(scratch.begin(), scratch.begin() + mid, scratch.end());
    return scratch[mid];
}
} // namespace

StemOutputs StemSplitter::split4Stems(const StereoBuffer& mix) {
    StemOutputs out;
    const size_t N = mix.frameCount();
    if (N == 0) return out;

    out.vocals.sampleRate = mix.sampleRate; out.vocals.resize(N);
    out.drums.sampleRate = mix.sampleRate;  out.drums.resize(N);
    out.bass.sampleRate = mix.sampleRate;   out.bass.resize(N);
    out.other.sampleRate = mix.sampleRate;  out.other.resize(N);

    constexpr size_t fftSize = 2048;
    constexpr size_t hopSize = 512;
    constexpr size_t bins = fftSize / 2 + 1;

    std::vector<float> win(fftSize);
    for (size_t i = 0; i < fftSize; ++i) {
        win[i] = 0.5f * (1.0f - std::cos(kTwoPi * static_cast<float>(i) / static_cast<float>(fftSize - 1)));
    }

    const size_t numFrames = (N + hopSize - 1) / hopSize + 1;
    std::vector<std::vector<Complex>> specL(numFrames, std::vector<Complex>(fftSize));
    std::vector<std::vector<Complex>> specR(numFrames, std::vector<Complex>(fftSize));
    std::vector<std::vector<float>> magMid(numFrames, std::vector<float>(bins, 0.0f));

    for (size_t f = 0; f < numFrames; ++f) {
        const size_t start = f * hopSize;
        for (size_t i = 0; i < fftSize; ++i) {
            const size_t idx = start + i;
            const float l = (idx < N) ? mix.left[idx] : 0.0f;
            const float r = (idx < N) ? mix.right[idx] : 0.0f;
            specL[f][i] = Complex(l * win[i], 0.0f);
            specR[f][i] = Complex(r * win[i], 0.0f);
        }
        fft(specL[f], false);
        fft(specR[f], false);
        for (size_t k = 0; k < bins; ++k) {
            const Complex mid = 0.5f * (specL[f][k] + specR[f][k]);
            magMid[f][k] = std::abs(mid);
        }
    }

    // HPSS Masks + Spectral Vocal/Bass heuristics
    const float binHz = static_cast<float>(mix.sampleRate) / static_cast<float>(fftSize);
    constexpr int timeRadius = 4;
    constexpr int freqRadius = 4;
    std::vector<float> scratch;

    std::vector<std::vector<Complex>> vocL(numFrames, std::vector<Complex>(fftSize));
    std::vector<std::vector<Complex>> vocR(numFrames, std::vector<Complex>(fftSize));
    std::vector<std::vector<Complex>> drmL(numFrames, std::vector<Complex>(fftSize));
    std::vector<std::vector<Complex>> drmR(numFrames, std::vector<Complex>(fftSize));
    std::vector<std::vector<Complex>> basL(numFrames, std::vector<Complex>(fftSize));
    std::vector<std::vector<Complex>> basR(numFrames, std::vector<Complex>(fftSize));
    std::vector<std::vector<Complex>> othL(numFrames, std::vector<Complex>(fftSize));
    std::vector<std::vector<Complex>> othR(numFrames, std::vector<Complex>(fftSize));

    for (size_t f = 0; f < numFrames; ++f) {
        for (size_t k = 0; k < bins; ++k) {
            const float freq = static_cast<float>(k) * binHz;

            // Harmonic (median along time)
            scratch.clear();
            for (int dt = -timeRadius; dt <= timeRadius; ++dt) {
                const int tf = std::clamp<int>(static_cast<int>(f) + dt, 0, static_cast<int>(numFrames - 1));
                scratch.push_back(magMid[tf][k]);
            }
            const float H = medianOfWindow(scratch);

            // Percussive (median along frequency)
            scratch.clear();
            for (int df = -freqRadius; df <= freqRadius; ++df) {
                const int kf = std::clamp<int>(static_cast<int>(k) + df, 0, static_cast<int>(bins - 1));
                scratch.push_back(magMid[f][kf]);
            }
            const float P = medianOfWindow(scratch);

            const float hpSum = H * H + P * P + 1e-12f;
            const float mHarm = (H * H) / hpSum;
            const float mPerc = (P * P) / hpSum;

            // Mid/Side center prominence for vocals
            const Complex L = specL[f][k];
            const Complex R = specR[f][k];
            const float midMag = std::abs(L + R);
            const float sideMag = std::abs(L - R);
            const float centerRatio = midMag / (midMag + sideMag + 1e-9f);

            float mBass = (freq < 220.0f) ? (1.0f - std::clamp((freq - 140.0f) / 80.0f, 0.0f, 1.0f)) * mHarm : 0.0f;
            float mVocal = (freq >= 220.0f && freq <= 5500.0f)
                           ? mHarm * std::clamp((centerRatio - 0.35f) * 1.8f, 0.0f, 1.0f)
                           : 0.0f;
            float mDrums = mPerc * (freq > 140.0f ? 1.0f : 0.35f);
            float mOther = std::max(0.0f, 1.0f - (mBass + mVocal + mDrums));

            const float norm = mBass + mVocal + mDrums + mOther + 1e-9f;
            mBass /= norm; mVocal /= norm; mDrums /= norm; mOther /= norm;

            auto assignBin = [&](size_t idx, Complex cl, Complex cr) {
                vocL[f][idx] = cl * mVocal; vocR[f][idx] = cr * mVocal;
                drmL[f][idx] = cl * mDrums; drmR[f][idx] = cr * mDrums;
                basL[f][idx] = cl * mBass;  basR[f][idx] = cr * mBass;
                othL[f][idx] = cl * mOther; othR[f][idx] = cr * mOther;
            };

            assignBin(k, L, R);
            if (k > 0 && k < bins - 1) {
                assignBin(fftSize - k, std::conj(L), std::conj(R));
            }
        }
    }

    auto overlapAdd = [&](std::vector<std::vector<Complex>>& sL, std::vector<std::vector<Complex>>& sR, StereoBuffer& dest) {
        const float normFactor = 2.0f / 3.0f; // Hann window at 75% overlap
        for (size_t f = 0; f < numFrames; ++f) {
            fft(sL[f], true);
            fft(sR[f], true);
            const size_t start = f * hopSize;
            for (size_t i = 0; i < fftSize; ++i) {
                const size_t idx = start + i;
                if (idx < N) {
                    dest.left[idx] += sL[f][i].real() * win[i] * normFactor;
                    dest.right[idx] += sR[f][i].real() * win[i] * normFactor;
                }
            }
        }
    };

    overlapAdd(vocL, vocR, out.vocals);
    overlapAdd(drmL, drmR, out.drums);
    overlapAdd(basL, basR, out.bass);
    overlapAdd(othL, othR, out.other);

    return out;
}

} // namespace draudio
