#include "DrAudioDSP/Effects.hpp"
#include <cmath>
#include <algorithm>

namespace draudio {

void BiquadFilter::reset() {
    z1_ = z2_ = 0.0f;
}

float BiquadFilter::process(float x) {
    const float y = b0_ * x + z1_;
    z1_ = b1_ * x - a1_ * y + z2_;
    z2_ = b2_ * x - a2_ * y;
    return y;
}

void BiquadFilter::setLowShelf(double sampleRate, float freq, float gainDb, float slope) {
    const float A = std::pow(10.0f, gainDb / 40.0f);
    const float w0 = kTwoPi * freq / static_cast<float>(sampleRate);
    const float cosW0 = std::cos(w0);
    const float sinW0 = std::sin(w0);
    const float alpha = sinW0 / 2.0f * std::sqrt((A + 1.0f / A) * (1.0f / slope - 1.0f) + 2.0f);
    const float twoSqrtAAlpha = 2.0f * std::sqrt(A) * alpha;

    const float a0 = (A + 1.0f) + (A - 1.0f) * cosW0 + twoSqrtAAlpha;
    b0_ = (A * ((A + 1.0f) - (A - 1.0f) * cosW0 + twoSqrtAAlpha)) / a0;
    b1_ = (2.0f * A * ((A - 1.0f) - (A + 1.0f) * cosW0)) / a0;
    b2_ = (A * ((A + 1.0f) - (A - 1.0f) * cosW0 - twoSqrtAAlpha)) / a0;
    a1_ = (-2.0f * ((A - 1.0f) + (A + 1.0f) * cosW0)) / a0;
    a2_ = ((A + 1.0f) + (A - 1.0f) * cosW0 - twoSqrtAAlpha) / a0;
}

void BiquadFilter::setHighShelf(double sampleRate, float freq, float gainDb, float slope) {
    const float A = std::pow(10.0f, gainDb / 40.0f);
    const float w0 = kTwoPi * freq / static_cast<float>(sampleRate);
    const float cosW0 = std::cos(w0);
    const float sinW0 = std::sin(w0);
    const float alpha = sinW0 / 2.0f * std::sqrt((A + 1.0f / A) * (1.0f / slope - 1.0f) + 2.0f);
    const float twoSqrtAAlpha = 2.0f * std::sqrt(A) * alpha;

    const float a0 = (A + 1.0f) - (A - 1.0f) * cosW0 + twoSqrtAAlpha;
    b0_ = (A * ((A + 1.0f) + (A - 1.0f) * cosW0 + twoSqrtAAlpha)) / a0;
    b1_ = (-2.0f * A * ((A - 1.0f) + (A + 1.0f) * cosW0)) / a0;
    b2_ = (A * ((A + 1.0f) + (A - 1.0f) * cosW0 - twoSqrtAAlpha)) / a0;
    a1_ = (2.0f * ((A - 1.0f) - (A + 1.0f) * cosW0)) / a0;
    a2_ = ((A + 1.0f) - (A - 1.0f) * cosW0 - twoSqrtAAlpha) / a0;
}

void BiquadFilter::setPeaking(double sampleRate, float freq, float q, float gainDb) {
    const float A = std::pow(10.0f, gainDb / 40.0f);
    const float w0 = kTwoPi * freq / static_cast<float>(sampleRate);
    const float cosW0 = std::cos(w0);
    const float alpha = std::sin(w0) / (2.0f * std::max(0.1f, q));

    const float a0 = 1.0f + alpha / A;
    b0_ = (1.0f + alpha * A) / a0;
    b1_ = (-2.0f * cosW0) / a0;
    b2_ = (1.0f - alpha * A) / a0;
    a1_ = (-2.0f * cosW0) / a0;
    a2_ = (1.0f - alpha / A) / a0;
}

void BiquadFilter::setLowPass(double sampleRate, float freq, float q) {
    const float w0 = kTwoPi * std::clamp(freq, 20.0f, static_cast<float>(sampleRate) * 0.45f) / static_cast<float>(sampleRate);
    const float cosW0 = std::cos(w0);
    const float alpha = std::sin(w0) / (2.0f * std::max(0.1f, q));
    const float a0 = 1.0f + alpha;
    b0_ = ((1.0f - cosW0) * 0.5f) / a0;
    b1_ = (1.0f - cosW0) / a0;
    b2_ = b0_;
    a1_ = (-2.0f * cosW0) / a0;
    a2_ = (1.0f - alpha) / a0;
}

void BiquadFilter::setHighPass(double sampleRate, float freq, float q) {
    const float w0 = kTwoPi * std::clamp(freq, 20.0f, static_cast<float>(sampleRate) * 0.45f) / static_cast<float>(sampleRate);
    const float cosW0 = std::cos(w0);
    const float alpha = std::sin(w0) / (2.0f * std::max(0.1f, q));
    const float a0 = 1.0f + alpha;
    b0_ = ((1.0f + cosW0) * 0.5f) / a0;
    b1_ = -(1.0f + cosW0) / a0;
    b2_ = b0_;
    a1_ = (-2.0f * cosW0) / a0;
    a2_ = (1.0f - alpha) / a0;
}

FxRack::FxRack(double sampleRate) {
    setSampleRate(sampleRate);
    reset();
}

void FxRack::setSampleRate(double sampleRate) {
    sampleRate_ = std::max(8000.0, sampleRate);
    const size_t maxDelaySamples = static_cast<size_t>(sampleRate_ * 2.0);
    delayBufL_.assign(maxDelaySamples, 0.0f);
    delayBufR_.assign(maxDelaySamples, 0.0f);

    const size_t maxChorusSamples = static_cast<size_t>(sampleRate_ * 0.05);
    chorusBufL_.assign(maxChorusSamples, 0.0f);
    chorusBufR_.assign(maxChorusSamples, 0.0f);

    // Schroeder comb / allpass prime lengths scaled to sampleRate
    const double scale = sampleRate_ / 44100.0;
    static constexpr size_t combLens[4] = {1116, 1188, 1277, 1356};
    static constexpr size_t apLens[2] = {556, 441};
    for (size_t i = 0; i < 4; ++i) {
        combsL_[i].buf.assign(static_cast<size_t>(combLens[i] * scale), 0.0f);
        combsR_[i].buf.assign(static_cast<size_t>((combLens[i] + 23) * scale), 0.0f);
    }
    for (size_t i = 0; i < 2; ++i) {
        allpassL_[i].buf.assign(static_cast<size_t>(apLens[i] * scale), 0.0f);
        allpassR_[i].buf.assign(static_cast<size_t>((apLens[i] + 23) * scale), 0.0f);
    }
    updateEqFilters();
    updateAmpFilters();
    updateDeEsserFilters();
}

void FxRack::reset() {
    eqLowL_.reset(); eqMidL_.reset(); eqHighL_.reset();
    eqLowR_.reset(); eqMidR_.reset(); eqHighR_.reset();
    ampCabL_.reset(); ampCabR_.reset(); ampHpL_.reset(); ampHpR_.reset();
    deEssHpL_.reset(); deEssHpR_.reset();
    compEnv_ = 0.0f;
    gateEnv_ = 0.0f;
    deEssEnv_ = 0.0f;
    limiterEnv_ = 1.0f;
    delayIdx_ = 0;
    chorusIdx_ = 0;
    chorusLfoPhase_ = 0.0f;
    std::fill(delayBufL_.begin(), delayBufL_.end(), 0.0f);
    std::fill(delayBufR_.begin(), delayBufR_.end(), 0.0f);
    std::fill(chorusBufL_.begin(), chorusBufL_.end(), 0.0f);
    std::fill(chorusBufR_.begin(), chorusBufR_.end(), 0.0f);
    for (auto& c : combsL_) { std::fill(c.buf.begin(), c.buf.end(), 0.0f); c.idx = 0; c.filterStore = 0.0f; }
    for (auto& c : combsR_) { std::fill(c.buf.begin(), c.buf.end(), 0.0f); c.idx = 0; c.filterStore = 0.0f; }
    for (auto& a : allpassL_) { std::fill(a.buf.begin(), a.buf.end(), 0.0f); a.idx = 0; }
    for (auto& a : allpassR_) { std::fill(a.buf.begin(), a.buf.end(), 0.0f); a.idx = 0; }
}

void FxRack::updateEqFilters() {
    eqLowL_.setLowShelf(sampleRate_, 120.0f, eq_.lowDb);
    eqLowR_.setLowShelf(sampleRate_, 120.0f, eq_.lowDb);
    eqMidL_.setPeaking(sampleRate_, 1200.0f, 1.0f, eq_.midDb);
    eqMidR_.setPeaking(sampleRate_, 1200.0f, 1.0f, eq_.midDb);
    eqHighL_.setHighShelf(sampleRate_, 6500.0f, eq_.highDb);
    eqHighR_.setHighShelf(sampleRate_, 6500.0f, eq_.highDb);
}

void FxRack::updateAmpFilters() {
    const float cabCutoff = 2200.0f + std::clamp(amp_.tone, 0.0f, 1.0f) * 3800.0f;
    ampHpL_.setHighPass(sampleRate_, 90.0f, 0.707f);
    ampHpR_.setHighPass(sampleRate_, 90.0f, 0.707f);
    ampCabL_.setLowPass(sampleRate_, cabCutoff, 0.85f);
    ampCabR_.setLowPass(sampleRate_, cabCutoff, 0.85f);
}

void FxRack::updateDeEsserFilters() {
    const float f = std::clamp(deEsser_.frequencyHz, 3500.0f, 10000.0f);
    deEssHpL_.setHighPass(sampleRate_, f, 0.9f);
    deEssHpR_.setHighPass(sampleRate_, f, 0.9f);
}

void FxRack::setEq(const EqParams& p) { eq_ = p; updateEqFilters(); }
void FxRack::setCompressor(const CompressorParams& p) { comp_ = p; }
void FxRack::setGate(const GateParams& p) { gate_ = p; }
void FxRack::setReverb(const ReverbParams& p) { reverb_ = p; }
void FxRack::setDelay(const DelayParams& p) { delay_ = p; }
void FxRack::setChorus(const ChorusParams& p) { chorus_ = p; }
void FxRack::setAmp(const AmpParams& p) { amp_ = p; updateAmpFilters(); }
void FxRack::setLimiter(const LimiterParams& p) { limiter_ = p; }
void FxRack::setDeEsser(const DeEsserParams& p) { deEsser_ = p; updateDeEsserFilters(); }

void FxRack::processStereo(float* left, float* right, size_t count) {
    if (!left || !right || count == 0) return;

    const float compAtt = std::exp(-1.0f / (static_cast<float>(sampleRate_) * std::max(0.001f, comp_.attackMs / 1000.0f)));
    const float compRel = std::exp(-1.0f / (static_cast<float>(sampleRate_) * std::max(0.005f, comp_.releaseMs / 1000.0f)));
    const float makeupGain = dbToGain(comp_.makeupDb);

    const float gateThresh = dbToGain(gate_.thresholdDb);
    const float gateRel = std::exp(-1.0f / (static_cast<float>(sampleRate_) * 0.08f));

    const size_t delaySamples = std::clamp<size_t>(
        static_cast<size_t>((delay_.delayMs / 1000.0f) * sampleRate_),
        1,
        delayBufL_.size() - 1
    );
    const float delayFb = std::clamp(delay_.feedback, 0.0f, 0.88f);

    const float roomFeedback = 0.7f + std::clamp(reverb_.roomSize, 0.0f, 1.0f) * 0.28f;
    const float damp1 = std::clamp(reverb_.damping, 0.0f, 0.95f) * 0.4f;
    const float damp2 = 1.0f - damp1;

    const float limCeiling = dbToGain(limiter_.ceilingDb);
    const float limRel = std::exp(-1.0f / (static_cast<float>(sampleRate_) * 0.05f));

    for (size_t i = 0; i < count; ++i) {
        float l = left[i];
        float r = right[i];

        // 1. Noise Gate
        if (gate_.enabled) {
            const float level = std::max(std::abs(l), std::abs(r));
            const float target = (level >= gateThresh) ? 1.0f : 0.05f;
            gateEnv_ = (target > gateEnv_) ? (0.85f * gateEnv_ + 0.15f * target) : (gateRel * gateEnv_ + (1.0f - gateRel) * target);
            l *= gateEnv_;
            r *= gateEnv_;
        }

        // 2. Amp / Distortion + Cabinet
        if (amp_.enabled) {
            const float driveGain = 1.0f + std::clamp(amp_.drive, 0.0f, 1.0f) * 18.0f;
            l = ampCabL_.process(std::tanh(ampHpL_.process(l) * driveGain)) * amp_.level;
            r = ampCabR_.process(std::tanh(ampHpR_.process(r) * driveGain)) * amp_.level;
        }

        // 3. 3-Band EQ
        if (eq_.enabled) {
            l = eqHighL_.process(eqMidL_.process(eqLowL_.process(l)));
            r = eqHighR_.process(eqMidR_.process(eqLowR_.process(r)));
        }

        // 4. Compressor
        if (comp_.enabled) {
            const float peak = std::max(std::abs(l), std::abs(r));
            if (peak > compEnv_) {
                compEnv_ = compAtt * compEnv_ + (1.0f - compAtt) * peak;
            } else {
                compEnv_ = compRel * compEnv_ + (1.0f - compRel) * peak;
            }
            const float envDb = gainToDb(compEnv_);
            float gainReductionDb = 0.0f;
            if (envDb > comp_.thresholdDb) {
                const float over = envDb - comp_.thresholdDb;
                gainReductionDb = over * (1.0f - 1.0f / std::max(1.0f, comp_.ratio));
            }
            const float gain = dbToGain(-gainReductionDb) * makeupGain;
            l *= gain;
            r *= gain;
        }

        // 4b. De-Esser (dynamic attenuation of harsh high-band sibilance)
        if (deEsser_.enabled) {
            const float sibL = deEssHpL_.process(l);
            const float sibR = deEssHpR_.process(r);
            const float sibPeak = std::max(std::abs(sibL), std::abs(sibR));
            deEssEnv_ = (sibPeak > deEssEnv_)
                ? (0.7f * deEssEnv_ + 0.3f * sibPeak)
                : (0.995f * deEssEnv_ + 0.005f * sibPeak);
            const float sibThresh = 0.04f * (1.15f - std::clamp(deEsser_.intensity, 0.0f, 1.0f));
            if (deEssEnv_ > sibThresh) {
                const float excess = std::clamp((deEssEnv_ - sibThresh) / std::max(0.01f, sibThresh), 0.0f, 4.0f);
                const float duck = 1.0f / (1.0f + excess * std::clamp(deEsser_.intensity, 0.0f, 1.0f) * 1.4f);
                l *= duck;
                r *= duck;
            }
        }

        // 5. Stereo Chorus
        if (chorus_.enabled && !chorusBufL_.empty()) {
            const float lfo = 0.5f + 0.5f * std::sin(kTwoPi * chorusLfoPhase_);
            chorusLfoPhase_ += chorus_.rateHz / static_cast<float>(sampleRate_);
            if (chorusLfoPhase_ >= 1.0f) chorusLfoPhase_ -= 1.0f;

            const float modSamples = (0.004f + lfo * 0.012f * std::clamp(chorus_.depth, 0.0f, 1.0f)) * static_cast<float>(sampleRate_);
            const size_t bufLen = chorusBufL_.size();
            chorusBufL_[chorusIdx_] = l;
            chorusBufR_[chorusIdx_] = r;

            const size_t readPos = (chorusIdx_ + bufLen - std::min(bufLen - 1, static_cast<size_t>(modSamples))) % bufLen;
            const size_t readPosR = (chorusIdx_ + bufLen - std::min(bufLen - 1, static_cast<size_t>(modSamples * 0.85f))) % bufLen;
            l = l * (1.0f - chorus_.wet * 0.5f) + chorusBufL_[readPos] * chorus_.wet;
            r = r * (1.0f - chorus_.wet * 0.5f) + chorusBufR_[readPosR] * chorus_.wet;
            chorusIdx_ = (chorusIdx_ + 1) % bufLen;
        }

        // 6. Ping-Pong / Stereo Delay
        if (delay_.enabled && !delayBufL_.empty()) {
            const size_t bufLen = delayBufL_.size();
            const size_t readIdx = (delayIdx_ + bufLen - delaySamples) % bufLen;
            const float dL = delayBufL_[readIdx];
            const float dR = delayBufR_[readIdx];
            delayBufL_[delayIdx_] = l + dR * delayFb;
            delayBufR_[delayIdx_] = r + dL * delayFb;
            l += dL * delay_.wet;
            r += dR * delay_.wet;
            delayIdx_ = (delayIdx_ + 1) % bufLen;
        }

        // 7. Schroeder Reverb
        if (reverb_.enabled) {
            const float monoIn = (l + r) * 0.018f;
            float outL = 0.0f;
            float outR = 0.0f;
            for (int c = 0; c < 4; ++c) {
                auto& cL = combsL_[c];
                const float yL = cL.buf[cL.idx];
                cL.filterStore = yL * damp2 + cL.filterStore * damp1;
                cL.buf[cL.idx] = monoIn + cL.filterStore * roomFeedback;
                cL.idx = (cL.idx + 1) % cL.buf.size();
                outL += yL;

                auto& cR = combsR_[c];
                const float yR = cR.buf[cR.idx];
                cR.filterStore = yR * damp2 + cR.filterStore * damp1;
                cR.buf[cR.idx] = monoIn + cR.filterStore * roomFeedback;
                cR.idx = (cR.idx + 1) % cR.buf.size();
                outR += yR;
            }
            for (int a = 0; a < 2; ++a) {
                auto& aL = allpassL_[a];
                const float bufOutL = aL.buf[aL.idx];
                aL.buf[aL.idx] = outL + bufOutL * 0.5f;
                outL = bufOutL - outL;
                aL.idx = (aL.idx + 1) % aL.buf.size();

                auto& aR = allpassR_[a];
                const float bufOutR = aR.buf[aR.idx];
                aR.buf[aR.idx] = outR + bufOutR * 0.5f;
                outR = bufOutR - outR;
                aR.idx = (aR.idx + 1) % aR.buf.size();
            }
            const float w = std::clamp(reverb_.wet, 0.0f, 1.0f);
            l = l * (1.0f - w * 0.35f) + outL * w;
            r = r * (1.0f - w * 0.35f) + outR * w;
        }

        // 8. Brickwall Limiter
        if (limiter_.enabled) {
            const float peak = std::max(std::abs(l), std::abs(r));
            const float needed = (peak > limCeiling) ? (limCeiling / peak) : 1.0f;
            if (needed < limiterEnv_) {
                limiterEnv_ = needed;
            } else {
                limiterEnv_ = limRel * limiterEnv_ + (1.0f - limRel) * needed;
            }
            l = std::clamp(l * limiterEnv_, -limCeiling, limCeiling);
            r = std::clamp(r * limiterEnv_, -limCeiling, limCeiling);
        }

        left[i] = l;
        right[i] = r;
    }
}

} // namespace draudio
