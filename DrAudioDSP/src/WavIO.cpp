#include "DrAudioDSP/WavIO.hpp"
#include <fstream>
#include <cstring>
#include <algorithm>

namespace draudio {

namespace {
uint16_t readU16(const uint8_t* p) {
    return static_cast<uint16_t>(p[0]) | (static_cast<uint16_t>(p[1]) << 8);
}

uint32_t readU32(const uint8_t* p) {
    return static_cast<uint32_t>(p[0]) |
           (static_cast<uint32_t>(p[1]) << 8) |
           (static_cast<uint32_t>(p[2]) << 16) |
           (static_cast<uint32_t>(p[3]) << 24);
}

void writeU16(std::ofstream& out, uint16_t v) {
    uint8_t b[2] = { static_cast<uint8_t>(v & 0xFF), static_cast<uint8_t>((v >> 8) & 0xFF) };
    out.write(reinterpret_cast<const char*>(b), 2);
}

void writeU32(std::ofstream& out, uint32_t v) {
    uint8_t b[4] = {
        static_cast<uint8_t>(v & 0xFF),
        static_cast<uint8_t>((v >> 8) & 0xFF),
        static_cast<uint8_t>((v >> 16) & 0xFF),
        static_cast<uint8_t>((v >> 24) & 0xFF)
    };
    out.write(reinterpret_cast<const char*>(b), 4);
}
} // namespace

bool WavIO::readStereo(const std::string& path, StereoBuffer& outBuffer) {
    std::ifstream file(path, std::ios::binary);
    if (!file) return false;

    file.seekg(0, std::ios::end);
    const std::streamoff size = file.tellg();
    if (size < 44) return false;
    file.seekg(0, std::ios::beg);

    std::vector<uint8_t> raw(static_cast<size_t>(size));
    if (!file.read(reinterpret_cast<char*>(raw.data()), size)) return false;

    if (std::memcmp(raw.data(), "RIFF", 4) != 0 || std::memcmp(raw.data() + 8, "WAVE", 4) != 0) {
        return false;
    }

    uint16_t audioFormat = 0;
    uint16_t subFormatCode = 0;
    uint16_t numChannels = 0;
    uint32_t sampleRate = 0;
    uint16_t bitsPerSample = 0;
    size_t dataOffset = 0;
    size_t dataSize = 0;

    size_t pos = 12;
    while (pos + 8 <= raw.size()) {
        const uint8_t* hdr = raw.data() + pos;
        uint32_t chunkSize = readU32(hdr + 4);
        size_t payload = pos + 8;
        if (payload + chunkSize > raw.size()) {
            chunkSize = static_cast<uint32_t>(raw.size() - payload);
        }
        if (std::memcmp(hdr, "fmt ", 4) == 0 && chunkSize >= 16) {
            audioFormat = readU16(raw.data() + payload);
            numChannels = readU16(raw.data() + payload + 2);
            sampleRate = readU32(raw.data() + payload + 4);
            bitsPerSample = readU16(raw.data() + payload + 14);
            if (audioFormat == 0xFFFE && chunkSize >= 26) {
                subFormatCode = readU16(raw.data() + payload + 24);
            }
        } else if (std::memcmp(hdr, "data", 4) == 0) {
            dataOffset = payload;
            dataSize = chunkSize;
        }
        pos = payload + chunkSize + (chunkSize & 1u);
    }

    const uint16_t effFormat = (audioFormat == 0xFFFE && subFormatCode != 0) ? subFormatCode : audioFormat;
    if (dataOffset == 0 || dataSize == 0 || numChannels == 0 || sampleRate == 0) {
        return false;
    }

    const size_t bytesPerSample = bitsPerSample / 8;
    if (bytesPerSample == 0) return false;
    const size_t totalFrames = dataSize / (bytesPerSample * numChannels);

    outBuffer.sampleRate = static_cast<double>(sampleRate);
    outBuffer.resize(totalFrames);

    const uint8_t* ptr = raw.data() + dataOffset;
    for (size_t i = 0; i < totalFrames; ++i) {
        auto readChan = [&](size_t ch) -> float {
            const uint8_t* p = ptr + (i * numChannels + ch) * bytesPerSample;
            if ((effFormat == 1 || audioFormat == 0xFFFE) && bitsPerSample == 16) {
                int16_t s = static_cast<int16_t>(readU16(p));
                return static_cast<float>(s) / 32768.0f;
            }
            if ((effFormat == 1 || audioFormat == 0xFFFE) && bitsPerSample == 24) {
                int32_t v = static_cast<int32_t>(p[0]) | (static_cast<int32_t>(p[1]) << 8) | (static_cast<int32_t>(p[2]) << 16);
                if (v & 0x800000) v |= ~0xFFFFFF;
                return static_cast<float>(v) / 8388608.0f;
            }
            if (effFormat == 3 && bitsPerSample == 32) {
                float f = 0.0f;
                std::memcpy(&f, p, 4);
                return f;
            }
            return 0.0f;
        };

        float l = readChan(0);
        float r = (numChannels > 1) ? readChan(1) : l;
        outBuffer.left[i] = l;
        outBuffer.right[i] = r;
    }
    return true;
}

bool WavIO::writeStereo16(const std::string& path, const StereoBuffer& buffer) {
    std::ofstream out(path, std::ios::binary);
    if (!out) return false;

    const size_t frames = buffer.frameCount();
    const uint16_t channels = 2;
    const uint16_t bitsPerSample = 16;
    const uint32_t sampleRate = static_cast<uint32_t>(std::max(8000.0, buffer.sampleRate));
    const uint32_t byteRate = sampleRate * channels * (bitsPerSample / 8);
    const uint16_t blockAlign = channels * (bitsPerSample / 8);
    const uint32_t dataSize = static_cast<uint32_t>(frames * blockAlign);
    const uint32_t riffSize = 36 + dataSize;

    out.write("RIFF", 4);
    writeU32(out, riffSize);
    out.write("WAVE", 4);

    out.write("fmt ", 4);
    writeU32(out, 16);
    writeU16(out, 1); // PCM
    writeU16(out, channels);
    writeU32(out, sampleRate);
    writeU32(out, byteRate);
    writeU16(out, blockAlign);
    writeU16(out, bitsPerSample);

    out.write("data", 4);
    writeU32(out, dataSize);

    std::vector<int16_t> interleaved(frames * 2);
    for (size_t i = 0; i < frames; ++i) {
        float l = std::clamp(buffer.left[i], -1.0f, 1.0f);
        float r = std::clamp(buffer.right[i], -1.0f, 1.0f);
        interleaved[i * 2] = static_cast<int16_t>(std::lrintf(l * 32767.0f));
        interleaved[i * 2 + 1] = static_cast<int16_t>(std::lrintf(r * 32767.0f));
    }
    out.write(reinterpret_cast<const char*>(interleaved.data()), static_cast<std::streamsize>(dataSize));
    return out.good();
}

bool WavIO::writeStereo24(const std::string& path, const StereoBuffer& buffer) {
    std::ofstream out(path, std::ios::binary);
    if (!out) return false;

    const size_t frames = buffer.frameCount();
    const uint16_t channels = 2;
    const uint16_t bitsPerSample = 24;
    const uint32_t sampleRate = static_cast<uint32_t>(std::max(8000.0, buffer.sampleRate));
    const uint32_t byteRate = sampleRate * channels * 3;
    const uint16_t blockAlign = channels * 3;
    const uint32_t dataSize = static_cast<uint32_t>(frames * blockAlign);
    const uint32_t riffSize = 36 + dataSize;

    out.write("RIFF", 4);
    writeU32(out, riffSize);
    out.write("WAVE", 4);

    out.write("fmt ", 4);
    writeU32(out, 16);
    writeU16(out, 1); // PCM
    writeU16(out, channels);
    writeU32(out, sampleRate);
    writeU32(out, byteRate);
    writeU16(out, blockAlign);
    writeU16(out, bitsPerSample);

    out.write("data", 4);
    writeU32(out, dataSize);

    std::vector<uint8_t> bytes(dataSize);
    for (size_t i = 0; i < frames; ++i) {
        const float ch[2] = {
            std::clamp(buffer.left[i], -1.0f, 1.0f),
            std::clamp(buffer.right[i], -1.0f, 1.0f)
        };
        for (int c = 0; c < 2; ++c) {
            int32_t v = static_cast<int32_t>(std::lrintf(ch[c] * 8388607.0f));
            v = std::clamp<int32_t>(v, -8388608, 8388607);
            const size_t off = (i * 2 + c) * 3;
            bytes[off] = static_cast<uint8_t>(v & 0xFF);
            bytes[off + 1] = static_cast<uint8_t>((v >> 8) & 0xFF);
            bytes[off + 2] = static_cast<uint8_t>((v >> 16) & 0xFF);
        }
    }
    out.write(reinterpret_cast<const char*>(bytes.data()), static_cast<std::streamsize>(dataSize));
    return out.good();
}

bool WavIO::writeMono16(const std::string& path, const std::vector<float>& mono, double sampleRate) {
    StereoBuffer b;
    b.sampleRate = sampleRate;
    b.left = mono;
    b.right = mono;
    return writeStereo16(path, b);
}

StereoBuffer WavIO::resampleLinear(const StereoBuffer& input, double targetSampleRate) {
    if (input.frameCount() == 0 || std::abs(input.sampleRate - targetSampleRate) < 1.0) {
        return input;
    }
    const double ratio = input.sampleRate / targetSampleRate;
    const size_t outFrames = static_cast<size_t>(std::max(1.0, static_cast<double>(input.frameCount()) / ratio));
    StereoBuffer out;
    out.sampleRate = targetSampleRate;
    out.resize(outFrames);

    const size_t maxIdx = input.frameCount() - 1;
    for (size_t i = 0; i < outFrames; ++i) {
        double srcPos = static_cast<double>(i) * ratio;
        size_t idx0 = std::min(static_cast<size_t>(srcPos), maxIdx);
        size_t idx1 = std::min(idx0 + 1, maxIdx);
        float frac = static_cast<float>(srcPos - static_cast<double>(idx0));
        out.left[i] = input.left[idx0] * (1.0f - frac) + input.left[idx1] * frac;
        out.right[i] = input.right[idx0] * (1.0f - frac) + input.right[idx1] * frac;
    }
    return out;
}

StereoBuffer WavIO::trimSilence(const StereoBuffer& input, float thresholdDb) {
    const size_t n = input.frameCount();
    if (n == 0) return input;
    const float thresh = dbToGain(thresholdDb);
    size_t first = 0;
    while (first < n && std::max(std::abs(input.left[first]), std::abs(input.right[first])) < thresh) {
        ++first;
    }
    if (first == n) return input;
    size_t last = n - 1;
    while (last > first && std::max(std::abs(input.left[last]), std::abs(input.right[last])) < thresh) {
        --last;
    }
    const size_t pad = static_cast<size_t>(input.sampleRate * 0.02);
    first = (first > pad) ? (first - pad) : 0;
    last = std::min(n - 1, last + pad);

    StereoBuffer out;
    out.sampleRate = input.sampleRate;
    out.left.assign(input.left.begin() + first, input.left.begin() + last + 1);
    out.right.assign(input.right.begin() + first, input.right.begin() + last + 1);
    return out;
}

} // namespace draudio
