#include "DrAudioDSP/dr_audio_c_api.h"
#include "DrAudioDSP/PitchDetector.hpp"
#include "DrAudioDSP/AutoPitch.hpp"
#include "DrAudioDSP/Effects.hpp"
#include "DrAudioDSP/SynthEngine.hpp"
#include "DrAudioDSP/DrumSampler.hpp"
#include "DrAudioDSP/Mastering.hpp"
#include "DrAudioDSP/StemSplitter.hpp"
#include "DrAudioDSP/AudioToMidi.hpp"
#include "DrAudioDSP/WavIO.hpp"
#include <algorithm>

using namespace draudio;

extern "C" {

DAPitchResult da_detect_pitch(const float* samples, size_t count, double sample_rate) {
    PitchResult r = PitchDetector::detectYIN(samples, count, sample_rate);
    return { r.frequencyHz, r.confidence, r.midiNote, r.centsOffset };
}

DAAutoPitchHandle da_autopitch_create(double sample_rate) {
    return new AutoPitch(sample_rate);
}

void da_autopitch_destroy(DAAutoPitchHandle handle) {
    delete static_cast<AutoPitch*>(handle);
}

void da_autopitch_set_params(
    DAAutoPitchHandle handle,
    int32_t root_note,
    int32_t scale_type,
    float retune_speed_ms,
    float humanize,
    float mix,
    int32_t preset,
    int32_t enabled
) {
    if (!handle) return;
    AutoPitchParams p = static_cast<AutoPitch*>(handle)->params();
    p.rootNote = root_note;
    p.scale = static_cast<ScaleType>(scale_type);
    p.retuneSpeedMs = retune_speed_ms;
    p.humanize = humanize;
    p.mix = mix;
    p.preset = static_cast<AutoPitchPreset>(preset);
    p.enabled = (enabled != 0);
    static_cast<AutoPitch*>(handle)->setParams(p);
}

void da_autopitch_set_advanced(
    DAAutoPitchHandle handle,
    float correction_amount,
    float formant_semitones
) {
    if (!handle) return;
    AutoPitchParams p = static_cast<AutoPitch*>(handle)->params();
    p.correctionAmount = correction_amount;
    p.formantSemitones = formant_semitones;
    static_cast<AutoPitch*>(handle)->setParams(p);
}

void da_autopitch_process(DAAutoPitchHandle handle, const float* input, float* output, size_t count) {
    if (!handle) return;
    static_cast<AutoPitch*>(handle)->process(input, output, count);
}

DAPitchResult da_autopitch_last_pitch(DAAutoPitchHandle handle) {
    if (!handle) return {0.0f, 0.0f, -1, 0.0f};
    PitchResult r = static_cast<AutoPitch*>(handle)->lastDetectedPitch();
    return { r.frequencyHz, r.confidence, r.midiNote, r.centsOffset };
}

DAFxRackHandle da_fx_rack_create(double sample_rate) {
    return new FxRack(sample_rate);
}

void da_fx_rack_destroy(DAFxRackHandle handle) {
    delete static_cast<FxRack*>(handle);
}

void da_fx_rack_set_eq(DAFxRackHandle handle, int32_t enabled, float low_db, float mid_db, float high_db) {
    if (!handle) return;
    static_cast<FxRack*>(handle)->setEq({enabled != 0, low_db, mid_db, high_db});
}

void da_fx_rack_set_compressor(DAFxRackHandle handle, int32_t enabled, float threshold_db, float ratio, float attack_ms, float release_ms, float makeup_db) {
    if (!handle) return;
    static_cast<FxRack*>(handle)->setCompressor({enabled != 0, threshold_db, ratio, attack_ms, release_ms, makeup_db});
}

void da_fx_rack_set_gate(DAFxRackHandle handle, int32_t enabled, float threshold_db) {
    if (!handle) return;
    static_cast<FxRack*>(handle)->setGate({enabled != 0, threshold_db});
}

void da_fx_rack_set_reverb(DAFxRackHandle handle, int32_t enabled, float room_size, float damping, float wet) {
    if (!handle) return;
    static_cast<FxRack*>(handle)->setReverb({enabled != 0, room_size, damping, wet});
}

void da_fx_rack_set_delay(DAFxRackHandle handle, int32_t enabled, float delay_ms, float feedback, float wet) {
    if (!handle) return;
    static_cast<FxRack*>(handle)->setDelay({enabled != 0, delay_ms, feedback, wet});
}

void da_fx_rack_set_chorus(DAFxRackHandle handle, int32_t enabled, float rate_hz, float depth, float wet) {
    if (!handle) return;
    static_cast<FxRack*>(handle)->setChorus({enabled != 0, rate_hz, depth, wet});
}

void da_fx_rack_set_amp(DAFxRackHandle handle, int32_t enabled, float drive, float tone, float level) {
    if (!handle) return;
    static_cast<FxRack*>(handle)->setAmp({enabled != 0, drive, tone, level});
}

void da_fx_rack_set_limiter(DAFxRackHandle handle, int32_t enabled, float ceiling_db) {
    if (!handle) return;
    static_cast<FxRack*>(handle)->setLimiter({enabled != 0, ceiling_db});
}

void da_fx_rack_set_deesser(DAFxRackHandle handle, int32_t enabled, float freq_hz, float intensity) {
    if (!handle) return;
    static_cast<FxRack*>(handle)->setDeEsser({enabled != 0, freq_hz, intensity});
}

void da_fx_rack_process_stereo(DAFxRackHandle handle, float* left, float* right, size_t count) {
    if (!handle) return;
    static_cast<FxRack*>(handle)->processStereo(left, right, count);
}

DASynthHandle da_synth_create(double sample_rate) {
    return new SynthEngine(sample_rate);
}

void da_synth_destroy(DASynthHandle handle) {
    delete static_cast<SynthEngine*>(handle);
}

void da_synth_set_preset(DASynthHandle handle, int32_t preset_id) {
    if (!handle) return;
    static_cast<SynthEngine*>(handle)->setPreset(static_cast<SynthPreset>(preset_id));
}

void da_synth_note_on(DASynthHandle handle, int32_t midi_note, float velocity) {
    if (!handle) return;
    static_cast<SynthEngine*>(handle)->noteOn(midi_note, velocity);
}

void da_synth_note_off(DASynthHandle handle, int32_t midi_note) {
    if (!handle) return;
    static_cast<SynthEngine*>(handle)->noteOff(midi_note);
}

void da_synth_all_notes_off(DASynthHandle handle) {
    if (!handle) return;
    static_cast<SynthEngine*>(handle)->allNotesOff();
}

void da_synth_render_stereo(DASynthHandle handle, float* left, float* right, size_t count) {
    if (!handle) return;
    static_cast<SynthEngine*>(handle)->renderStereo(left, right, count);
}

float da_measure_lufs_stereo(const float* left, const float* right, size_t count, double sample_rate) {
    return MasteringEngine::measureIntegratedLUFS(left, right, count, sample_rate);
}

void da_master_stereo_buffer(
    float* left,
    float* right,
    size_t count,
    double sample_rate,
    int32_t preset,
    int32_t intensity,
    float eq_low_db,
    float eq_mid_db,
    float eq_high_db
) {
    MasteringParams p;
    p.preset = static_cast<MasterPreset>(preset);
    p.intensity = intensity;
    p.eqLowDb = eq_low_db;
    p.eqMidDb = eq_mid_db;
    p.eqHighDb = eq_high_db;
    MasteringEngine::processStereo(left, right, count, sample_rate, p);
}

int32_t da_master_wav_file(
    const char* input_wav_path,
    const char* output_wav_path,
    int32_t preset,
    int32_t intensity,
    float eq_low_db,
    float eq_mid_db,
    float eq_high_db
) {
    if (!input_wav_path || !output_wav_path) return 0;
    StereoBuffer buf;
    if (!WavIO::readStereo(input_wav_path, buf)) return 0;

    MasteringParams p;
    p.preset = static_cast<MasterPreset>(preset);
    p.intensity = intensity;
    p.eqLowDb = eq_low_db;
    p.eqMidDb = eq_mid_db;
    p.eqHighDb = eq_high_db;
    MasteringEngine::processStereo(buf.left.data(), buf.right.data(), buf.frameCount(), buf.sampleRate, p);
    return WavIO::writeStereo16(output_wav_path, buf) ? 1 : 0;
}

int32_t da_split_stems_wav(
    const char* input_wav_path,
    const char* vocals_out_path,
    const char* drums_out_path,
    const char* bass_out_path,
    const char* other_out_path
) {
    if (!input_wav_path || !vocals_out_path || !drums_out_path || !bass_out_path || !other_out_path) return 0;
    StereoBuffer mix;
    if (!WavIO::readStereo(input_wav_path, mix)) return 0;
    StemOutputs stems = StemSplitter::split4Stems(mix);
    bool ok = WavIO::writeStereo16(vocals_out_path, stems.vocals)
           && WavIO::writeStereo16(drums_out_path, stems.drums)
           && WavIO::writeStereo16(bass_out_path, stems.bass)
           && WavIO::writeStereo16(other_out_path, stems.other);
    return ok ? 1 : 0;
}

int32_t da_audio_to_midi_wav(
    const char* input_wav_path,
    double bpm,
    int32_t quantize_subdiv,
    DAMidiEvent* out_events,
    size_t max_events,
    size_t* out_count
) {
    if (!input_wav_path || !out_events || !out_count) return 0;
    StereoBuffer buf;
    if (!WavIO::readStereo(input_wav_path, buf)) return 0;
    auto events = AudioToMidi::convert(buf, bpm, quantize_subdiv);
    size_t n = std::min(events.size(), max_events);
    for (size_t i = 0; i < n; ++i) {
        out_events[i].start_sec = events[i].startSec;
        out_events[i].duration_sec = events[i].durationSec;
        out_events[i].midi_note = events[i].midiNote;
        out_events[i].velocity = events[i].velocity;
    }
    *out_count = n;
    return 1;
}

int32_t da_apply_autopitch_wav(
    const char* input_wav_path,
    const char* output_wav_path,
    int32_t root_note,
    int32_t scale_type,
    float retune_speed_ms,
    float humanize,
    float mix,
    int32_t preset
) {
    if (!input_wav_path || !output_wav_path) return 0;
    StereoBuffer buf;
    if (!WavIO::readStereo(input_wav_path, buf)) return 0;
    const size_t n = buf.frameCount();
    std::vector<float> mono(n), tuned(n);
    for (size_t i = 0; i < n; ++i) mono[i] = 0.5f * (buf.left[i] + buf.right[i]);

    AutoPitch ap(buf.sampleRate);
    AutoPitchParams p;
    p.rootNote = root_note;
    p.scale = static_cast<ScaleType>(scale_type);
    p.retuneSpeedMs = retune_speed_ms;
    p.humanize = humanize;
    p.mix = mix;
    p.preset = static_cast<AutoPitchPreset>(preset);
    p.enabled = true;
    ap.setParams(p);
    ap.process(mono.data(), tuned.data(), n);

    buf.left = tuned;
    buf.right = tuned;
    return WavIO::writeStereo16(output_wav_path, buf) ? 1 : 0;
}

void da_render_midi_notes_stereo(
    int32_t preset_id,
    const DAMidiEvent* events,
    size_t event_count,
    double sample_rate,
    float* out_left,
    float* out_right,
    size_t frame_count
) {
    if (!out_left || !out_right || frame_count == 0) return;
    std::fill(out_left, out_left + frame_count, 0.0f);
    std::fill(out_right, out_right + frame_count, 0.0f);
    if (!events || event_count == 0) return;

    struct EvMsg { size_t frame; bool on; int note; uint8_t vel; };
    std::vector<EvMsg> msgs;
    msgs.reserve(event_count * 2);
    for (size_t i = 0; i < event_count; ++i) {
        const size_t onF = static_cast<size_t>(std::max(0.0, events[i].start_sec * sample_rate));
        const size_t offF = static_cast<size_t>(std::max(0.0, (events[i].start_sec + events[i].duration_sec) * sample_rate));
        msgs.push_back({onF, true, events[i].midi_note, events[i].velocity});
        msgs.push_back({offF, false, events[i].midi_note, 0});
    }
    std::sort(msgs.begin(), msgs.end(), [](const EvMsg& a, const EvMsg& b) { return a.frame < b.frame; });

    SynthEngine synth(sample_rate);
    synth.setPreset(static_cast<SynthPreset>(preset_id));

    constexpr size_t block = 256;
    size_t msgIdx = 0;
    for (size_t pos = 0; pos < frame_count; pos += block) {
        const size_t len = std::min(block, frame_count - pos);
        while (msgIdx < msgs.size() && msgs[msgIdx].frame < pos + len) {
            if (msgs[msgIdx].on) {
                synth.noteOn(msgs[msgIdx].note, static_cast<float>(msgs[msgIdx].vel) / 127.0f);
            } else {
                synth.noteOff(msgs[msgIdx].note);
            }
            ++msgIdx;
        }
        synth.renderStereo(out_left + pos, out_right + pos, len);
    }
}

void da_render_drum_pattern_stereo(
    int32_t kit_style,
    double bpm,
    float swing,
    const uint8_t* step_matrix,
    int32_t step_count,
    double sample_rate,
    float* out_left,
    float* out_right,
    size_t frame_count
) {
    if (!out_left || !out_right || frame_count == 0) return;
    std::fill(out_left, out_left + frame_count, 0.0f);
    std::fill(out_right, out_right + frame_count, 0.0f);
    if (!step_matrix || step_count <= 0 || bpm <= 20.0) return;

    DrumSampler sampler(sample_rate);
    static constexpr DrumVoiceType laneTypes[5] = {
        DrumVoiceType::Kick,
        DrumVoiceType::Snare,
        DrumVoiceType::ClosedHat,
        DrumVoiceType::OpenHat,
        DrumVoiceType::Bass808
    };
    for (int lane = 0; lane < 5; ++lane) {
        sampler.loadPadSample(lane, DrumSampler::synthesizeDrumHit(laneTypes[lane], sample_rate, kit_style));
    }

    const double stepSec = (60.0 / bpm) / 4.0;
    const double patDurSec = stepSec * static_cast<double>(step_count);
    const double totalSec = static_cast<double>(frame_count) / sample_rate;
    const int loops = static_cast<int>(std::ceil(totalSec / std::max(0.1, patDurSec)));

    struct Trig { size_t frame; int lane; };
    std::vector<Trig> trigs;
    for (int rep = 0; rep < loops; ++rep) {
        for (int s = 0; s < step_count; ++s) {
            const double swingOffset = (s % 2 == 1) ? (stepSec * std::clamp(swing, 0.0f, 0.5f)) : 0.0;
            const double t = rep * patDurSec + s * stepSec + swingOffset;
            const size_t f = static_cast<size_t>(t * sample_rate);
            if (f >= frame_count) break;
            for (int lane = 0; lane < 5; ++lane) {
                if (step_matrix[lane * step_count + s] != 0) {
                    trigs.push_back({f, lane});
                }
            }
        }
    }
    std::sort(trigs.begin(), trigs.end(), [](const Trig& a, const Trig& b) { return a.frame < b.frame; });

    constexpr size_t block = 256;
    size_t idx = 0;
    for (size_t pos = 0; pos < frame_count; pos += block) {
        const size_t len = std::min(block, frame_count - pos);
        while (idx < trigs.size() && trigs[idx].frame < pos + len) {
            const float pan = (trigs[idx].lane == 2) ? -0.15f : (trigs[idx].lane == 3 ? 0.18f : 0.0f);
            sampler.triggerPad(trigs[idx].lane, 0.9f, 0.0f, pan);
            ++idx;
        }
        sampler.renderStereo(out_left + pos, out_right + pos, len);
    }
}

void da_pitch_shift_stereo(
    const float* in_left,
    const float* in_right,
    float* out_left,
    float* out_right,
    size_t frame_count,
    double sample_rate,
    float semitones
) {
    if (!in_left || !in_right || !out_left || !out_right || frame_count == 0) return;
    if (std::abs(semitones) < 0.01f) {
        if (in_left != out_left) std::copy(in_left, in_left + frame_count, out_left);
        if (in_right != out_right) std::copy(in_right, in_right + frame_count, out_right);
        return;
    }

    const float ratio = std::pow(2.0f, std::clamp(semitones, -12.0f, 12.0f) / 12.0f);
    const size_t ringSize = 8192;
    const float grainSamples = static_cast<float>(std::clamp(sample_rate * 0.03, 512.0, 2048.0));

    std::vector<float> ringL(ringSize, 0.0f), ringR(ringSize, 0.0f);
    size_t writePos = 0;
    float phaseA = 0.0f, phaseB = 0.5f;

    auto readRing = [&](const std::vector<float>& ring, float delay) -> float {
        float r = static_cast<float>(writePos) - std::clamp(delay, 1.0f, static_cast<float>(ringSize - 4));
        while (r < 0.0f) r += static_cast<float>(ringSize);
        size_t i0 = static_cast<size_t>(r) % ringSize;
        size_t i1 = (i0 + 1) % ringSize;
        float frac = r - std::floor(r);
        return ring[i0] * (1.0f - frac) + ring[i1] * frac;
    };

    const float delta = (1.0f - ratio) / grainSamples;
    for (size_t i = 0; i < frame_count; ++i) {
        ringL[writePos] = in_left[i];
        ringR[writePos] = in_right[i];

        phaseA += delta; phaseB += delta;
        while (phaseA >= 1.0f) phaseA -= 1.0f;
        while (phaseA < 0.0f) phaseA += 1.0f;
        while (phaseB >= 1.0f) phaseB -= 1.0f;
        while (phaseB < 0.0f) phaseB += 1.0f;

        const float wA = 0.5f * (1.0f - std::cos(kTwoPi * phaseA));
        const float wB = 0.5f * (1.0f - std::cos(kTwoPi * phaseB));
        const float dA = 64.0f + phaseA * grainSamples;
        const float dB = 64.0f + phaseB * grainSamples;

        out_left[i] = readRing(ringL, dA) * wA + readRing(ringL, dB) * wB;
        out_right[i] = readRing(ringR, dA) * wA + readRing(ringR, dB) * wB;
        writePos = (writePos + 1) % ringSize;
    }
}

int32_t da_trim_silence_wav(const char* input_wav_path, const char* output_wav_path, float threshold_db) {
    if (!input_wav_path || !output_wav_path) return 0;
    StereoBuffer buf;
    if (!WavIO::readStereo(input_wav_path, buf)) return 0;
    StereoBuffer trimmed = WavIO::trimSilence(buf, threshold_db);
    return WavIO::writeStereo16(output_wav_path, trimmed) ? 1 : 0;
}

int32_t da_write_wav24_stereo(
    const char* output_wav_path,
    const float* left,
    const float* right,
    size_t frame_count,
    double sample_rate
) {
    if (!output_wav_path || !left || !right || frame_count == 0) return 0;
    StereoBuffer buf;
    buf.sampleRate = sample_rate;
    buf.left.assign(left, left + frame_count);
    buf.right.assign(right, right + frame_count);
    return WavIO::writeStereo24(output_wav_path, buf) ? 1 : 0;
}

} // extern "C"
