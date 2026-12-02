#include "DrAudioDSP/MixEngine.hpp"
#include "DrAudioDSP/WavIO.hpp"
#include <algorithm>
#include <cmath>

namespace draudio {

namespace {
float interpolateAutomation(const std::vector<AutomationPoint>& pts, double timeSec, float fallback) {
    if (pts.empty()) return fallback;
    if (timeSec <= pts.front().timeSec) return pts.front().value;
    if (timeSec >= pts.back().timeSec) return pts.back().value;
    for (size_t i = 0; i + 1 < pts.size(); ++i) {
        if (timeSec >= pts[i].timeSec && timeSec <= pts[i + 1].timeSec) {
            const double span = std::max(1e-6, pts[i + 1].timeSec - pts[i].timeSec);
            const float t = static_cast<float>((timeSec - pts[i].timeSec) / span);
            return pts[i].value * (1.0f - t) + pts[i + 1].value * t;
        }
    }
    return fallback;
}
} // namespace

StereoBuffer MixEngine::renderMixdown(const std::vector<TrackSpec>& tracks, double sampleRate, double totalDurationSec) {
    double maxEnd = totalDurationSec;
    for (const auto& t : tracks) {
        for (const auto& c : t.audioClips) {
            const double clipDur = c.durationSec > 0.0
                ? c.durationSec
                : static_cast<double>(c.audio.frameCount()) / std::max(8000.0, c.audio.sampleRate);
            maxEnd = std::max(maxEnd, c.startTimeSec + clipDur);
        }
        for (const auto& m : t.midiClips) {
            maxEnd = std::max(maxEnd, m.startTimeSec + m.durationSec);
        }
    }
    if (maxEnd <= 0.0) maxEnd = 1.0;

    const size_t totalFrames = static_cast<size_t>(std::ceil(maxEnd * sampleRate));
    StereoBuffer mix;
    mix.sampleRate = sampleRate;
    mix.resize(totalFrames);

    bool anySolo = false;
    for (const auto& t : tracks) {
        if (t.solo) { anySolo = true; break; }
    }

    for (const auto& track : tracks) {
        if (track.muted || (anySolo && !track.solo)) continue;

        StereoBuffer trackBuf;
        trackBuf.sampleRate = sampleRate;
        trackBuf.resize(totalFrames);

        // 1. Audio Clips
        for (const auto& clip : track.audioClips) {
            if (clip.audio.frameCount() == 0) continue;
            StereoBuffer resampled = WavIO::resampleLinear(clip.audio, sampleRate);
            const size_t srcOffset = static_cast<size_t>(std::max(0.0, clip.sourceOffsetSec * sampleRate));
            const size_t dstStart = static_cast<size_t>(std::max(0.0, clip.startTimeSec * sampleRate));
            const size_t maxAvail = (srcOffset < resampled.frameCount()) ? (resampled.frameCount() - srcOffset) : 0;
            const size_t clipFrames = clip.durationSec > 0.0
                ? std::min(maxAvail, static_cast<size_t>(clip.durationSec * sampleRate))
                : maxAvail;

            const size_t fadeInFrames = static_cast<size_t>(clip.fadeInSec * sampleRate);
            const size_t fadeOutFrames = static_cast<size_t>(clip.fadeOutSec * sampleRate);

            for (size_t i = 0; i < clipFrames; ++i) {
                const size_t dstIdx = dstStart + i;
                if (dstIdx >= totalFrames) break;
                float env = clip.gain;
                if (fadeInFrames > 0 && i < fadeInFrames) {
                    env *= static_cast<float>(i) / static_cast<float>(fadeInFrames);
                }
                if (fadeOutFrames > 0 && i + fadeOutFrames > clipFrames) {
                    env *= static_cast<float>(clipFrames - i) / static_cast<float>(fadeOutFrames);
                }
                trackBuf.left[dstIdx] += resampled.left[srcOffset + i] * env;
                trackBuf.right[dstIdx] += resampled.right[srcOffset + i] * env;
            }
        }

        // 2. MIDI Clips
        for (const auto& mclip : track.midiClips) {
            if (mclip.notes.empty()) continue;
            SynthEngine synth(sampleRate);
            synth.setPreset(mclip.preset);

            struct EventMsg { size_t frame; bool on; int note; uint8_t vel; };
            std::vector<EventMsg> msgs;
            for (const auto& n : mclip.notes) {
                const size_t onFrame = static_cast<size_t>(std::max(0.0, (mclip.startTimeSec + n.startSec) * sampleRate));
                const size_t offFrame = static_cast<size_t>(std::max(0.0, (mclip.startTimeSec + n.startSec + n.durationSec) * sampleRate));
                msgs.push_back({onFrame, true, n.midiNote, n.velocity});
                msgs.push_back({offFrame, false, n.midiNote, 0});
            }
            std::sort(msgs.begin(), msgs.end(), [](const EventMsg& a, const EventMsg& b) {
                return a.frame < b.frame;
            });

            constexpr size_t block = 256;
            size_t msgIdx = 0;
            std::vector<float> tmpL(block), tmpR(block);
            for (size_t pos = 0; pos < totalFrames; pos += block) {
                const size_t len = std::min(block, totalFrames - pos);
                while (msgIdx < msgs.size() && msgs[msgIdx].frame < pos + len) {
                    if (msgs[msgIdx].on) {
                        synth.noteOn(msgs[msgIdx].note, static_cast<float>(msgs[msgIdx].vel) / 127.0f);
                    } else {
                        synth.noteOff(msgs[msgIdx].note);
                    }
                    ++msgIdx;
                }
                synth.renderStereo(tmpL.data(), tmpR.data(), len);
                for (size_t i = 0; i < len; ++i) {
                    trackBuf.left[pos + i] += tmpL[i];
                    trackBuf.right[pos + i] += tmpR[i];
                }
            }
        }

        // 3. AutoPitch (mono-summed vocal tuning)
        if (track.autoPitch.enabled) {
            AutoPitch ap(sampleRate);
            ap.setParams(track.autoPitch);
            std::vector<float> mono(totalFrames), tuned(totalFrames);
            for (size_t i = 0; i < totalFrames; ++i) {
                mono[i] = 0.5f * (trackBuf.left[i] + trackBuf.right[i]);
            }
            ap.process(mono.data(), tuned.data(), totalFrames);
            trackBuf.left = tuned;
            trackBuf.right = tuned;
        }

        // 4. Track FX Rack
        FxRack fx(sampleRate);
        fx.setEq(track.eq);
        fx.setCompressor(track.compressor);
        fx.setReverb(track.reverb);
        fx.setDelay(track.delay);
        fx.setAmp(track.amp);
        fx.setLimiter({false, -0.3f});
        fx.processStereo(trackBuf.left.data(), trackBuf.right.data(), totalFrames);

        // 5. Volume, Automation & Equal-Power Pan into Master Mix
        const float panClamped = std::clamp(track.pan, -1.0f, 1.0f);
        const float panL = std::cos((panClamped + 1.0f) * 0.25f * kPi);
        const float panR = std::sin((panClamped + 1.0f) * 0.25f * kPi);

        for (size_t i = 0; i < totalFrames; ++i) {
            const float autoVol = track.volumeAutomation.empty()
                ? 1.0f
                : interpolateAutomation(track.volumeAutomation, static_cast<double>(i) / sampleRate, 1.0f);
            const float g = track.volume * autoVol;
            mix.left[i] += trackBuf.left[i] * g * panL;
            mix.right[i] += trackBuf.right[i] * g * panR;
        }
    }

    // Gentle master safety soft-clip
    for (size_t i = 0; i < totalFrames; ++i) {
        mix.left[i] = std::tanh(mix.left[i]);
        mix.right[i] = std::tanh(mix.right[i]);
    }
    return mix;
}

} // namespace draudio
