#include "DrAudioDSP/dr_audio_c_api.h"
#include "DrAudioDSP/PitchDetector.hpp"
#include "DrAudioDSP/AutoPitch.hpp"
#include "DrAudioDSP/Effects.hpp"
#include "DrAudioDSP/SynthEngine.hpp"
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
    AutoPitchParams p;
    p.rootNote = root_note;
    p.scale = static_cast<ScaleType>(scale_type);
    p.retuneSpeedMs = retune_speed_ms;
    p.humanize = humanize;
    p.mix = mix;
    p.preset = static_cast<AutoPitchPreset>(preset);
    p.enabled = (enabled != 0);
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

} // extern "C"
