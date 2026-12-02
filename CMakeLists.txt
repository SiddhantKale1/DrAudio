cmake_minimum_required(VERSION 3.20)
project(DrAudioDSP LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

add_library(DrAudioDSP STATIC
    DrAudioDSP/src/WavIO.cpp
    DrAudioDSP/src/PitchDetector.cpp
    DrAudioDSP/src/AutoPitch.cpp
    DrAudioDSP/src/Effects.cpp
    DrAudioDSP/src/SynthEngine.cpp
    DrAudioDSP/src/DrumSampler.cpp
    DrAudioDSP/src/Mastering.cpp
    DrAudioDSP/src/StemSplitter.cpp
    DrAudioDSP/src/AudioToMidi.cpp
    DrAudioDSP/src/MixEngine.cpp
    DrAudioDSP/src/CBridge.cpp
)

target_include_directories(DrAudioDSP
    PUBLIC
        ${CMAKE_CURRENT_SOURCE_DIR}/DrAudioDSP/include
)

target_compile_options(DrAudioDSP PRIVATE
    -Wall -Wextra -Wpedantic -O2
)

enable_testing()

add_executable(dr_audio_dsp_tests
    tests/dsp_tests.cpp
)
target_link_libraries(dr_audio_dsp_tests PRIVATE DrAudioDSP)
add_test(NAME DrAudioDSPTests COMMAND dr_audio_dsp_tests)
