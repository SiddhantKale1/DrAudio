#include "DrAudioDSP/StemSplitter.hpp"
#include <cmath>
#include <complex>
#include <vector>
#include <algorithm>
#include <array>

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
    constexpr int timeRadius = 4;
    constexpr int freqRadius = 4;
    constexpr size_t winFrames = 2 * timeRadius + 1; // 9 frames in memory at once (<1 MB total!)
    constexpr float normFactor = 2.0f / 3.0f;        // Hann 75% overlap OLA normalization

    std::vector<float> win(fftSize);
    for (size_t i = 0; i < fftSize; ++i) {
        win[i] = 0.5f * (1.0f - std::cos(kTwoPi * static_cast<float>(i) / static_cast<float>(fftSize - 1)));
    }

    const size_t numFrames = (N + hopSize - 1) / hopSize + 1;
    const float binHz = static_cast<float>(mix.sampleRate) / static_cast<float>(fftSize);

    // 9-frame sliding ring buffer of FFT spectra and mid magnitudes
    std::array<std::vector<Complex>, winFrames> ringSpecL, ringSpecR;
    std::array<std::vector<float>, winFrames> ringMagMid;
    for (size_t r = 0; r < winFrames; ++r) {
        ringSpecL[r].assign(fftSize, Complex(0.0f, 0.0f));
        ringSpecR[r].assign(fftSize, Complex(0.0f, 0.0f));
        ringMagMid[r].assign(bins, 0.0f);
    }

    auto computeFrameIntoSlot = [&](size_t frameIdx, size_t slot) {
        const size_t start = frameIdx * hopSize;
        for (size_t i = 0; i < fftSize; ++i) {
            const size_t idx = start + i;
            const float l = (idx < N) ? mix.left[idx] : 0.0f;
            const float r = (idx < N) ? mix.right[idx] : 0.0f;
            ringSpecL[slot][i] = Complex(l * win[i], 0.0f);
            ringSpecR[slot][i] = Complex(r * win[i], 0.0f);
        }
        fft(ringSpecL[slot], false);
        fft(ringSpecR[slot], false);
        for (size_t k = 0; k < bins; ++k) {
            ringMagMid[slot][k] = std::abs(0.5f * (ringSpecL[slot][k] + ringSpecR[slot][k]));
        }
    };

    // Pre-fill frames 0 .. min(timeRadius, numFrames - 1)
    for (size_t f = 0; f < numFrames && f <= static_cast<size_t>(timeRadius); ++f) {
        computeFrameIntoSlot(f, f % winFrames);
    }

    std::vector<Complex> vocL(fftSize), vocR(fftSize), drmL(fftSize), drmR(fftSize);
    std::vector<Complex> basL(fftSize), basR(fftSize), othL(fftSize), othR(fftSize);
    std::vector<float> scratch;
    scratch.reserve(winFrames);

    auto overlapAdd = [&](std::vector<Complex>& sL, std::vector<Complex>& sR, StereoBuffer& dest, size_t startSample) {
        fft(sL, true);
        fft(sR, true);
        const size_t limit = std::min(fftSize, N - std::min(N, startSample));
        for (size_t i = 0; i < limit; ++i) {
            const size_t idx = startSample + i;
            dest.left[idx] += sL[i].real() * win[i] * normFactor;
            dest.right[idx] += sR[i].real() * win[i] * normFactor;
        }
    };

    for (size_t f = 0; f < numFrames; ++f) {
        const size_t ahead = f + timeRadius;
        if (ahead < numFrames && f > 0) {
            computeFrameIntoSlot(ahead, ahead % winFrames);
        }

        const size_t centerSlot = f % winFrames;
        const size_t minF = (f > static_cast<size_t>(timeRadius)) ? (f - timeRadius) : 0;
        const size_t maxF = std::min(numFrames - 1, f + timeRadius);

        for (size_t k = 0; k < bins; ++k) {
            const float freq = static_cast<float>(k) * binHz;

            scratch.clear();
            for (size_t tf = minF; tf <= maxF; ++tf) {
                scratch.push_back(ringMagMid[tf % winFrames][k]);
            }
            const float H = medianOfWindow(scratch);

            scratch.clear();
            for (int df = -freqRadius; df <= freqRadius; ++df) {
                const int kf = std::clamp<int>(static_cast<int>(k) + df, 0, static_cast<int>(bins - 1));
                scratch.push_back(ringMagMid[centerSlot][kf]);
            }
            const float P = medianOfWindow(scratch);

            const float hpSum = H * H + P * P + 1e-12f;
            const float mHarm = (H * H) / hpSum;
            const float mPerc = (P * P) / hpSum;

            const Complex L = ringSpecL[centerSlot][k];
            const Complex R = ringSpecR[centerSlot][k];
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
                vocL[idx] = cl * mVocal; vocR[idx] = cr * mVocal;
                drmL[idx] = cl * mDrums; drmR[idx] = cr * mDrums;
                basL[idx] = cl * mBass;  basR[idx] = cr * mBass;
                othL[idx] = cl * mOther; othR[idx] = cr * mOther;
            };

            assignBin(k, L, R);
            if (k > 0 && k < bins - 1) {
                assignBin(fftSize - k, std::conj(L), std::conj(R));
            }
        }

        const size_t startSample = f * hopSize;
        overlapAdd(vocL, vocR, out.vocals, startSample);
        overlapAdd(drmL, drmR, out.drums, startSample);
        overlapAdd(basL, basR, out.bass, startSample);
        overlapAdd(othL, othR, out.other, startSample);
    }

    return out;
}

} // namespace draudio
