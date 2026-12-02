#ifndef DR_AUDIO_C_API_H
#define DR_AUDIO_C_API_H

#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct DAPitchResult {
    float frequency_hz;
    float confidence;
    int32_t midi_note;
    float cents_offset;
} DAPitchResult;

typedef struct DAMidiEvent {
    double start_sec;
    double duration_sec;
    int32_t midi_note;
    uint8_t velocity;
} DAMidiEvent;

typedef enum DAScaleType {
    DA_SCALE_CHROMATIC = 0,
    DA_SCALE_MAJOR = 1,
    DA_SCALE_MINOR = 2,
    DA_SCALE_PENTATONIC_MAJOR = 3,
    DA_SCALE_PENTATONIC_MINOR = 4,
    DA_SCALE_DORIAN = 5
} DAScaleType;

typedef enum DAAutoPitchPreset {
    DA_AUTOPITCH_CLASSIC = 0,
    DA_AUTOPITCH_MODERN_RAP = 1,
    DA_AUTOPITCH_ROBOT = 2,
    DA_AUTOPITCH_BIG_HARMONY = 3,
    DA_AUTOPITCH_DUET = 4
} DAAutoPitchPreset;

typedef enum DAMasterPreset {
    DA_MASTER_UNIVERSAL = 0,
    DA_MASTER_FIRE = 1,
    DA_MASTER_CLARITY = 2,
    DA_MASTER_TAPE = 3,
    DA_MASTER_NATURAL = 4,
    DA_MASTER_SPATIAL = 5,
    DA_MASTER_CINEMATIC = 6,
    DA_MASTER_PUNCH = 7
} DAMasterPreset;

/* Tuner / Pitch Detection */
DAPitchResult da_detect_pitch(const float* samples, size_t count, double sample_rate);

/* AutoPitch */
typedef void* DAAutoPitchHandle;
DAAutoPitchHandle da_autopitch_create(double sample_rate);
void da_autopitch_destroy(DAAutoPitchHandle handle);
void da_autopitch_set_params(
    DAAutoPitchHandle handle,
    int32_t root_note,       /* 0=C .. 11=B */
    int32_t scale_type,      /* DAScaleType */
    float retune_speed_ms,   /* 0..200 */
    float humanize,          /* 0..1 */
    float mix,               /* 0..1 */
    int32_t preset,          /* DAAutoPitchPreset */
    int32_t enabled
);
void da_autopitch_set_advanced(
    DAAutoPitchHandle handle,
    float correction_amount, /* 0..1 */
    float formant_semitones  /* -12..+12 */
);
void da_autopitch_process(DAAutoPitchHandle handle, const float* input, float* output, size_t count);
DAPitchResult da_autopitch_last_pitch(DAAutoPitchHandle handle);

/* FX Rack */
typedef void* DAFxRackHandle;
DAFxRackHandle da_fx_rack_create(double sample_rate);
void da_fx_rack_destroy(DAFxRackHandle handle);
void da_fx_rack_set_eq(DAFxRackHandle handle, int32_t enabled, float low_db, float mid_db, float high_db);
void da_fx_rack_set_compressor(DAFxRackHandle handle, int32_t enabled, float threshold_db, float ratio, float attack_ms, float release_ms, float makeup_db);
void da_fx_rack_set_gate(DAFxRackHandle handle, int32_t enabled, float threshold_db);
void da_fx_rack_set_reverb(DAFxRackHandle handle, int32_t enabled, float room_size, float damping, float wet);
void da_fx_rack_set_delay(DAFxRackHandle handle, int32_t enabled, float delay_ms, float feedback, float wet);
void da_fx_rack_set_chorus(DAFxRackHandle handle, int32_t enabled, float rate_hz, float depth, float wet);
void da_fx_rack_set_amp(DAFxRackHandle handle, int32_t enabled, float drive, float tone, float level);
void da_fx_rack_set_limiter(DAFxRackHandle handle, int32_t enabled, float ceiling_db);
void da_fx_rack_set_deesser(DAFxRackHandle handle, int32_t enabled, float freq_hz, float intensity);
void da_fx_rack_process_stereo(DAFxRackHandle handle, float* left, float* right, size_t count);

/* Polyphonic Synth */
typedef void* DASynthHandle;
DASynthHandle da_synth_create(double sample_rate);
void da_synth_destroy(DASynthHandle handle);
void da_synth_set_preset(DASynthHandle handle, int32_t preset_id);
void da_synth_note_on(DASynthHandle handle, int32_t midi_note, float velocity);
void da_synth_note_off(DASynthHandle handle, int32_t midi_note);
void da_synth_all_notes_off(DASynthHandle handle);
void da_synth_render_stereo(DASynthHandle handle, float* left, float* right, size_t count);

/* Mastering */
float da_measure_lufs_stereo(const float* left, const float* right, size_t count, double sample_rate);
void da_master_stereo_buffer(
    float* left,
    float* right,
    size_t count,
    double sample_rate,
    int32_t preset,       /* DAMasterPreset */
    int32_t intensity,    /* 0..10 (11 steps) */
    float eq_low_db,      /* -6..+6 */
    float eq_mid_db,      /* -6..+6 */
    float eq_high_db      /* -6..+6 */
);

/* Offline File Processing Utilities */
int32_t da_master_wav_file(
    const char* input_wav_path,
    const char* output_wav_path,
    int32_t preset,
    int32_t intensity,
    float eq_low_db,
    float eq_mid_db,
    float eq_high_db
);

int32_t da_split_stems_wav(
    const char* input_wav_path,
    const char* vocals_out_path,
    const char* drums_out_path,
    const char* bass_out_path,
    const char* other_out_path
);

int32_t da_audio_to_midi_wav(
    const char* input_wav_path,
    double bpm,
    int32_t quantize_subdiv,
    DAMidiEvent* out_events,
    size_t max_events,
    size_t* out_count
);

int32_t da_apply_autopitch_wav(
    const char* input_wav_path,
    const char* output_wav_path,
    int32_t root_note,
    int32_t scale_type,
    float retune_speed_ms,
    float humanize,
    float mix,
    int32_t preset
);

/* Offline MIDI, Drum Pattern, and Clip Pitch/Time Processing */
void da_render_midi_notes_stereo(
    int32_t preset_id,
    const DAMidiEvent* events,
    size_t event_count,
    double sample_rate,
    float* out_left,
    float* out_right,
    size_t frame_count
);

void da_render_drum_pattern_stereo(
    int32_t kit_style,
    double bpm,
    float swing,
    const uint8_t* step_matrix, /* 5 lanes * step_count bytes (0 or 1) */
    int32_t step_count,
    double sample_rate,
    float* out_left,
    float* out_right,
    size_t frame_count
);

void da_pitch_shift_stereo(
    const float* in_left,
    const float* in_right,
    float* out_left,
    float* out_right,
    size_t frame_count,
    double sample_rate,
    float semitones
);

int32_t da_trim_silence_wav(
    const char* input_wav_path,
    const char* output_wav_path,
    float threshold_db
);

int32_t da_write_wav24_stereo(
    const char* output_wav_path,
    const float* left,
    const float* right,
    size_t frame_count,
    double sample_rate
);

#ifdef __cplusplus
}
#endif

#endif /* DR_AUDIO_C_API_H */
