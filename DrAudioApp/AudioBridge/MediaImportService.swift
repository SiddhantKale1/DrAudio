import Foundation
import AVFoundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ImportedAudioResult {
    let wavURL: URL
    let durationSeconds: Double
    let displayName: String
}

struct PickedVideoTransferable: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let tempDir = FileManager.default.temporaryDirectory
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let dest = tempDir.appendingPathComponent("gallery_\(UUID().uuidString.prefix(8)).\(ext)")
            if FileManager.default.fileExists(atPath: dest.path) {
                try? FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: received.file, to: dest)
            return Self(url: dest)
        }
    }
}

enum MediaImportService {
    static let allowedImportTypes: [UTType] = [
        .audio, .wav, .mp3, .mpeg4Audio, .aiff,
        .movie, .video, .mpeg4Movie, .quickTimeMovie, .item
    ]

    /// Extracts audio from any iOS audio or video file (MP4, MOV, M4A, MP3, WAV, AIFF)
    /// and writes a clean 48 kHz 16-bit PCM Stereo WAV to `destinationDirectory`.
    static func convertToStudioWav(sourceURL: URL, destinationDirectory: URL) async -> ImportedAudioResult? {
        let didStart = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didStart { sourceURL.stopAccessingSecurityScopedResource() }
        }

        // Copy via NSFileCoordinator to a temporary readable URL (triggers iCloud download if needed)
        let ext = sourceURL.pathExtension.isEmpty ? "dat" : sourceURL.pathExtension
        let stagedURL = FileManager.default.temporaryDirectory.appendingPathComponent("staged_\(UUID().uuidString.prefix(8)).\(ext)")
        try? FileManager.default.removeItem(at: stagedURL)

        var copySuccess = false
        let coordinator = NSFileCoordinator()
        var coordError: NSError?
        coordinator.coordinate(readingItemAt: sourceURL, options: [], error: &coordError) { readableURL in
            if (try? FileManager.default.copyItem(at: readableURL, to: stagedURL)) != nil {
                copySuccess = true
            }
        }
        if !copySuccess {
            copySuccess = (try? FileManager.default.copyItem(at: sourceURL, to: stagedURL)) != nil
        }
        guard copySuccess else { return nil }
        defer { try? FileManager.default.removeItem(at: stagedURL) }

        let asset = AVURLAsset(url: stagedURL)
        guard let audioTracks = try? await asset.loadTracks(withMediaType: .audio),
              let track = audioTracks.first else {
            return nil
        }

        let durationTime = (try? await asset.load(.duration)) ?? .zero
        let durationSec = max(0.25, CMTimeGetSeconds(durationTime).isFinite ? CMTimeGetSeconds(durationTime) : 4.0)

        guard let reader = try? AVAssetReader(asset: asset) else { return nil }
        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 48000.0,
            AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let readerOutput = AVAssetReaderTrackOutput(track: track, outputSettings: outputSettings)
        readerOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(readerOutput) else { return nil }
        reader.add(readerOutput)

        try? FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let cleanBase = baseName.isEmpty ? "Imported" : baseName
        let outURL = destinationDirectory.appendingPathComponent("\(cleanBase)_\(UUID().uuidString.prefix(6)).wav")

        let wavFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48000.0, channels: 2, interleaved: false)!
        guard let outFile = try? AVAudioFile(forWriting: outURL, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 48000.0,
            AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]) else {
            return nil
        }

        guard reader.startReading() else { return nil }
        var totalWrittenFrames = 0

        while reader.status == .reading {
            guard let sampleBuffer = readerOutput.copyNextSampleBuffer() else { break }
            guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
                CMSampleBufferInvalidate(sampleBuffer)
                continue
            }
            var length = 0
            var dataPointer: UnsafeMutablePointer<Int8>?
            CMBlockBufferGetDataPointer(blockBuffer, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &dataPointer)
            if let dataPointer, length > 0 {
                let frameCount = length / (MemoryLayout<Float>.size * 2)
                if frameCount > 0,
                   let pcmBuffer = AVAudioPCMBuffer(pcmFormat: wavFormat, frameCapacity: AVAudioFrameCount(frameCount)) {
                    pcmBuffer.frameLength = AVAudioFrameCount(frameCount)
                    let floatPtr = UnsafeRawPointer(dataPointer).assumingMemoryBound(to: Float.self)
                    if let dstL = pcmBuffer.floatChannelData?[0], let dstR = pcmBuffer.floatChannelData?[1] {
                        for i in 0..<frameCount {
                            dstL[i] = floatPtr[i * 2]
                            dstR[i] = floatPtr[i * 2 + 1]
                        }
                        try? outFile.write(from: pcmBuffer)
                        totalWrittenFrames += frameCount
                    }
                }
            }
            CMSampleBufferInvalidate(sampleBuffer)
        }

        guard totalWrittenFrames > 0 else {
            try? FileManager.default.removeItem(at: outURL)
            return nil
        }
        let actualDuration = max(0.25, Double(totalWrittenFrames) / 48000.0)
        return ImportedAudioResult(wavURL: outURL, durationSeconds: actualDuration, displayName: cleanBase)
    }

    static func importFromPhotosPicker(_ item: PhotosPickerItem, destinationDirectory: URL) async -> ImportedAudioResult? {
        if let picked = try? await item.loadTransferable(type: PickedVideoTransferable.self) {
            defer { try? FileManager.default.removeItem(at: picked.url) }
            if let res = await convertToStudioWav(sourceURL: picked.url, destinationDirectory: destinationDirectory) {
                return res
            }
        }
        if let rawData = try? await item.loadTransferable(type: Data.self) {
            let tmpURL = FileManager.default.temporaryDirectory.appendingPathComponent("gallery_raw_\(UUID().uuidString.prefix(8)).mov")
            try? rawData.write(to: tmpURL)
            defer { try? FileManager.default.removeItem(at: tmpURL) }
            return await convertToStudioWav(sourceURL: tmpURL, destinationDirectory: destinationDirectory)
        }
        return nil
    }
}
