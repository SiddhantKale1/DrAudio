#include "DrAudioDSP/dr_audio_c_api.h"
#include "DrAudioDSP/WavIO.hpp"
#include "DrAudioDSP/PitchDetector.hpp"
#include "DrAudioDSP/AutoPitch.hpp"
#include "DrAudioDSP/Effects.hpp"
#include "DrAudioDSP/SynthEngine.hpp"
#include "DrAudioDSP/DrumSampler.hpp"
#include "DrAudioDSP/Mastering.hpp"
#include "DrAudioDSP/StemSplitter.hpp"
#include "DrAudioDSP/AudioToMidi.hpp"
#include "DrAudioDSP/MixEngine.hpp"

#include <cassert>
#include <cmath>
#include <cstdio>
#include <iostream>
#include <vector>

using namespace draudio;

namespace {

std::vector<float> makeSine(float freqHz, double sampleRate, double durSec, float amp = 0.5f) {
    const size_t n = static_cast<size_t>(durSec * sampleRate);
    std::vector<float> out(n);
    for (size_t i = 0; i < n; ++i) {
        out[i] = amp * std::sin(kTwoPi * freqHz * static_cast<float>(i) / static_cast<float>(sampleRate));
    }
    return out;
}

float rmsOf(const std::vector<float>& v, size_t start = 0, size_t end = 0) {
    if (end == 0 || end > v.size()) end = v.size();
    double sum = 0.0;
    for (size_t i = start; i < end; ++i) {
        sum += static_cast<double>(v[i]) * static_cast<double>(v[i]);
    }
    return static_cast<float>(std::sqrt(sum / static_cast<double>(std::max<size_t>(1, end - start))));
}

void testPitchDetectorAndTuner() {
    auto a4 = makeSine(440.0f, 48000.0, 0.25, 0.5f);
    auto pr = PitchDetector::detectYIN(a4.data(), 2048, 48000.0);
    assert(pr.confidence > 0.9f);
    assert(std::abs(pr.frequencyHz - 440.0f) < 1.5f);
    assert(pr.midiNote == 69);

    auto c4Sharp = makeSine(277.18f, 48000.0, 0.25, 0.5f); // C#4 (MIDI 61)
    auto pr2 = PitchDetector::detectYIN(c4Sharp.data(), 2048, 48000.0);
    assert(pr2.midiNote == 61);
    int quantized = PitchDetector::quantizeMidiToScale(freqToMidi(pr2.frequencyHz), 0, ScaleType::Major);
    // In C Major, C#4 snaps to C4 (60) or D4 (62)
    assert(quantized == 60 || quantized == 62);
    std::cout << "[PASS] PitchDetector & Scale Quantizer (A4=" << pr.frequencyHz << " Hz)\n";
}

void testAutoPitch() {
    // Sing slightly sharp of C4 (~270 Hz, between C4=261.63 and C#4=277.18) -> should pull toward C4 in C Major
    const double sr = 48000.0;
    auto sharpC4 = makeSine(270.0f, sr, 0.8, 0.5f);
    std::vector<float> tuned(sharpC4.size());

    AutoPitch ap(sr);
    AutoPitchParams params;
    params.rootNote = 0; // C
    params.scale = ScaleType::Major;
    params.retuneSpeedMs = 5.0f;
    params.humanize = 0.0f;
    params.mix = 1.0f;
    params.preset = AutoPitchPreset::Classic;
    params.enabled = true;
    ap.setParams(params);
    ap.process(sharpC4.data(), tuned.data(), sharpC4.size());

    // Inspect settled tail
    auto prAfter = PitchDetector::detectYIN(tuned.data() + 20000, 2048, sr);
    assert(prAfter.confidence > 0.8f);
    assert(std::abs(prAfter.frequencyHz - 261.63f) < 6.0f);
    std::cout << "[PASS] AutoPitch (270.0 Hz -> " << prAfter.frequencyHz << " Hz in C Major)\n";
}

void testFxRack() {
    const double sr = 48000.0;
    auto sig = makeSine(220.0f, sr, 0.5, 0.6f);
    StereoBuffer buf;
    buf.sampleRate = sr;
    buf.left = sig;
    buf.right = sig;

    FxRack fx(sr);
    fx.setEq({true, 2.0f, -1.0f, 3.0f});
    fx.setCompressor({true, -12.0f, 4.0f, 5.0f, 80.0f, 2.0f});
    fx.setReverb({true, 0.6f, 0.4f, 0.25f});
    fx.setDelay({true, 120.0f, 0.3f, 0.2f});
    fx.setChorus({true, 1.5f, 0.4f, 0.25f});
    fx.setAmp({true, 0.4f, 0.6f, 0.9f});
    fx.setLimiter({true, -0.5f});
    fx.processStereo(buf.left.data(), buf.right.data(), buf.frameCount());

    float peak = 0.0f;
    for (float s : buf.left) peak = std::max(peak, std::abs(s));
    assert(peak <= dbToGain(-0.49f));
    assert(rmsOf(buf.left) > 0.05f);
    std::cout << "[PASS] FxRack (peak capped at " << peak << ")\n";
}

void testSynthAndDrumSampler() {
    const double sr = 48000.0;
    SynthEngine synth(sr);
    synth.setPreset(SynthPreset::GrandKeys);
    synth.noteOn(60, 0.9f);
    synth.noteOn(64, 0.8f);
    synth.noteOn(67, 0.8f);
    std::vector<float> l(4800), r(4800);
    synth.renderStereo(l.data(), r.data(), l.size());
    assert(rmsOf(l) > 0.05f);

    DrumSampler drums(sr);
    drums.triggerPad(0, 1.0f); // Kick
    drums.triggerPad(2, 0.7f); // Hat
    drums.renderStereo(l.data(), r.data(), l.size());
    assert(rmsOf(l) > 0.05f);
    std::cout << "[PASS] SynthEngine & DrumSampler\n";
}

void testMasteringAndLufs() {
    const double sr = 48000.0;
    auto quiet = makeSine(440.0f, sr, 1.0, 0.08f);
    StereoBuffer buf{sr, quiet, quiet};
    float beforeLufs = MasteringEngine::measureIntegratedLUFS(buf.left.data(), buf.right.data(), buf.frameCount(), sr);
    MasteringParams mp;
    mp.preset = MasterPreset::Fire;
    mp.intensity = 8;
    mp.eqHighDb = 1.5f;
    MasteringEngine::processStereo(buf.left.data(), buf.right.data(), buf.frameCount(), sr, mp);
    float afterLufs = MasteringEngine::measureIntegratedLUFS(buf.left.data(), buf.right.data(), buf.frameCount(), sr);
    assert(afterLufs > beforeLufs + 4.0f);
    std::cout << "[PASS] MasteringEngine (LUFS " << beforeLufs << " -> " << afterLufs << ")\n";
}

void testStemSplitterAndAudioToMidi() {
    const double sr = 48000.0;
    // Mix low bass (90 Hz) + center vocal-range melody (440 Hz) + transient pulse
    auto bass = makeSine(90.0f, sr, 1.0, 0.35f);
    auto vox = makeSine(440.0f, sr, 1.0, 0.35f);
    StereoBuffer mix{sr, std::vector<float>(48000), std::vector<float>(48000)};
    for (size_t i = 0; i < 48000; ++i) {
        float pulse = (i % 12000 < 200) ? 0.4f : 0.0f;
        mix.left[i] = bass[i] + vox[i] + pulse;
        mix.right[i] = bass[i] + vox[i] + pulse;
    }

    StemOutputs stems = StemSplitter::split4Stems(mix);
    assert(rmsOf(stems.bass.left) > 0.05f);
    assert(rmsOf(stems.vocals.left) > 0.05f);

    // Audio-to-MIDI on pure 440 Hz -> should yield A4 (69)
    StereoBuffer mel{sr, vox, vox};
    auto midiEvents = AudioToMidi::convert(mel, 120.0, 16);
    assert(!midiEvents.empty());
    assert(midiEvents[0].midiNote == 69);
    std::cout << "[PASS] StemSplitter & AudioToMidi (detected MIDI " << midiEvents[0].midiNote << ")\n";
}

void testMixEngineAndWavIO() {
    const double sr = 48000.0;
    TrackSpec t1;
    t1.id = "synth_track";
    t1.volume = 0.8f;
    MidiClipSpec mclip;
    mclip.startTimeSec = 0.0;
    mclip.durationSec = 1.0;
    mclip.preset = SynthPreset::ElectricPiano;
    mclip.notes.push_back({0.0, 0.5, 60, 100});
    mclip.notes.push_back({0.5, 0.4, 67, 100});
    t1.midiClips.push_back(mclip);

    StereoBuffer mix = MixEngine::renderMixdown({t1}, sr, 1.0);
    const std::string testWav = "/tmp/draudio_test_mix.wav";
    assert(WavIO::writeStereo16(testWav, mix));

    StereoBuffer reloaded;
    assert(WavIO::readStereo(testWav, reloaded));
    assert(reloaded.frameCount() == mix.frameCount());
    assert(rmsOf(reloaded.left) > 0.02f);
    std::remove(testWav.c_str());
    std::cout << "[PASS] MixEngine & WavIO Roundtrip\n";
}

void testCBridgeMidiDrumAndPitchShift() {
    const double sr = 48000.0;
    const size_t frames = 24000;
    std::vector<float> l(frames), r(frames);

    DAMidiEvent ev{0.0, 0.35, 60, 110};
    da_render_midi_notes_stereo(0, &ev, 1, sr, l.data(), r.data(), frames);
    assert(rmsOf(l) > 0.02f);

    std::vector<uint8_t> steps(5 * 16, 0);
    steps[0 * 16 + 0] = 1; // Kick on step 0
    steps[1 * 16 + 4] = 1; // Snare on step 4
    da_render_drum_pattern_stereo(0, 120.0, 0.1f, steps.data(), 16, sr, l.data(), r.data(), frames);
    assert(rmsOf(l) > 0.02f);

    auto a4 = makeSine(440.0f, sr, 0.5, 0.5f);
    std::vector<float> outL(a4.size()), outR(a4.size());
    da_pitch_shift_stereo(a4.data(), a4.data(), outL.data(), outR.data(), a4.size(), sr, 12.0f);
    auto pr = PitchDetector::detectYIN(outL.data() + 8000, 2048, sr);
    assert(pr.confidence > 0.7f);
    assert(std::abs(pr.frequencyHz - 880.0f) < 25.0f);
    std::cout << "[PASS] CBridge MIDI, DrumPattern & PitchShift (440 Hz +12st -> " << pr.frequencyHz << " Hz)\n";
}

} // namespace

int main() {
    testPitchDetectorAndTuner();
    testAutoPitch();
    testFxRack();
    testSynthAndDrumSampler();
    testMasteringAndLufs();
    testStemSplitterAndAudioToMidi();
    testMixEngineAndWavIO();
    testCBridgeMidiDrumAndPitchShift();
    std::cout << "\nALL DR AUDIO DSP TESTS PASSED!\n";
    return 0;
}
