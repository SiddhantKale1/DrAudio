# Dr Audio (iOS Offline DAW)

**Dr Audio** is a 100% offline, device-storage-only iOS music production studio built with **SwiftUI**, **`AVAudioEngine`**, and a portable **C++20 DSP engine (`DrAudioDSP`)**. No accounts, no cloud sync, no social feed, and no paywalls.

---

## Architecture

- **`DrAudioDSP/`** — Portable C++20 audio DSP library (C ABI in `DrAudioDSP/include/DrAudioDSP/dr_audio_c_api.h` + Swift Package `Package.swift`):
  - `PitchDetector`: YIN pitch tracking & scale quantization (Tuner + AutoPitch)
  - `AutoPitch`: Real-time & offline vocal tuning with key/scale lock, retune speed, humanize, and *Classic / Modern Rap / Robot / Big Harmony / Duet* presets
  - `Effects`: Noise Gate, Amp/Cab Sim, 3-Band EQ, Compressor, Chorus, Stereo Delay, Schroeder Reverb, Brickwall Limiter
  - `SynthEngine`: 16-voice polyphonic synth (*Grand Keys, Warm Pad, Pluck Lead, Sub 808, Reese Bass, Electric Piano*)
  - `DrumSampler`: Synthesized & WAV-backed drum/sampler playback
  - `Mastering`: K-weighted LUFS meter, 8 presets (*Universal, Fire, Clarity, Tape, Natural, Spatial, Cinematic, Punch*), 11-step intensity, 3-band EQ, limiter
  - `StemSplitter`: 4-stem STFT + HPSS + Mid/Side separation (*Vocals, Drums, Bass, Other*) with CoreML HTDemucs hook (`scripts/export_demucs_coreml.py`)
  - `AudioToMidi`: Monophonic pitch + RMS onset tracker with beat quantization
  - `MixEngine` & `WavIO`: Multitrack mixing, fades, volume automation, and 16/24/32-bit WAV I/O
- **`DrAudioApp/`** — Native iOS SwiftUI app:
  - `Storage/ProjectStore.swift`: Local JSON + WAV storage under `Documents/DrAudio/`
  - `AudioBridge/AudioEngineManager.swift`: `AVAudioSession`, interruption/route handling, lazy mic permission, recording, playback, live synth, tuner, and mastered WAV export
  - `Views/`: Projects Home, Sounds Browser, Multitrack Timeline & Mixer, AutoPitch, FX & Amp Rack (+ local Smart FX Prompt Generator), Piano Roll & Keyboard, Drum Machine, Sampler, 4×4 Looper, Mastering Studio, Stem Splitter, SongStarter, Instrument Tuner
- **`assets/`** — Generated royalty-free starter WAV drum kits, loops, 4×4 looper packs, and `catalog.json`

---

## Building & Testing

### 1. Verify C++20 DSP Core on Linux or macOS
```bash
cmake -S . -B build -G Ninja -DCMAKE_CXX_COMPILER=clang++
cmake --build build
ctest --test-dir build --output-on-failure
```

### 2. Regenerate Local Sound Packs
```bash
python3 scripts/generate_starter_packs.py
```

### 3. Build & Run on iOS (requires macOS + Xcode 15+)
```bash
brew install xcodegen
xcodegen generate
open DrAudio.xcodeproj
```
*(Optional)* To upgrade Stem Splitter from the built-in C++ HPSS engine to neural HTDemucs on macOS:
```bash
pip install torch torchaudio demucs coremltools
python3 scripts/export_demucs_coreml.py
```

---

## Verification & Status Notes

- **Verified on Fedora Linux (`x86_64`)**: `DrAudioDSP` C++20 library compilation (`clang++ 22.1.8`) and `dr_audio_dsp_tests` (`PitchDetector`, `AutoPitch`, `FxRack`, `SynthEngine`, `DrumSampler`, `MasteringEngine`, `StemSplitter`, `AudioToMidi`, `MixEngine`, `WavIO`), plus `scripts/generate_starter_packs.py`.
- **Requires macOS + Xcode to compile & run**: `DrAudioApp` SwiftUI compilation, `AVAudioEngine` live microphone/hardware routing, and iOS Simulator / device testing.
- **Permissions**: `NSMicrophoneUsageDescription` is only triggered when tapping **Record** or **Start Microphone Tuner**.
