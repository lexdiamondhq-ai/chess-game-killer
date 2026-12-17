import AVFoundation
import SwiftUI
import UIKit

/// Turns a highlight reel into a 1080×1920 video with Leo's voice, ready for
/// Instagram, TikTok or Messages.
@MainActor
enum ReelExporter {
    static let size = CGSize(width: 360, height: 640)
    static let scale: CGFloat = 3
    static let fps: Int32 = 30

    enum Failure: Error { case writer, frame }

    /// Removes orphaned `reel-*` folders and `reel-silent-*.mp4` files left behind in temp storage.
    nonisolated static func sweepOrphanedExports(in directory: URL = FileManager.default.temporaryDirectory) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for item in items where item.lastPathComponent.hasPrefix("reel-") {
            try? fm.removeItem(at: item)
        }
    }

    static func export(_ reel: GameReel, theme: BoardTheme) async throws -> URL {
        let root = FileManager.default.temporaryDirectory
        let silent = root.appendingPathComponent("reel-silent-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: silent) }

        let folder = root.appendingPathComponent("reel-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var succeeded = false
        defer {
            if !succeeded {
                try? FileManager.default.removeItem(at: folder)
            }
        }
        let final = folder.appendingPathComponent("Chess highlights.mp4")

        try await writeFrames(reel, theme: theme, to: silent)
        try Task.checkCancellation()
        if try await addVoice(reel, video: silent, to: final) {
            succeeded = true
            return final
        }
        try Task.checkCancellation()
        try FileManager.default.moveItem(at: silent, to: final)
        succeeded = true
        return final
    }

    // MARK: Pictures

    private static func writeFrames(_ reel: GameReel, theme: BoardTheme, to url: URL) async throws {
        let pixels = CGSize(width: size.width * scale, height: size.height * scale)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(pixels.width),
            AVVideoHeightKey: Int(pixels.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 6_000_000],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(pixels.width),
            kCVPixelBufferHeightKey as String: Int(pixels.height),
        ])
        guard writer.canAdd(input) else { throw Failure.writer }
        writer.add(input)
        guard writer.startWriting() else { throw Failure.writer }
        var finishedWriting = false
        defer {
            if !finishedWriting && writer.status == .writing {
                writer.cancelWriting()
            }
        }
        writer.startSession(atSourceTime: .zero)

        let frames = Int(reel.length * Double(fps))
        for frame in 0..<frames {
            if Task.isCancelled {
                writer.cancelWriting()
                throw CancellationError()
            }
            guard writer.status == .writing else { throw Failure.writer }
            while !input.isReadyForMoreMediaData {
                if Task.isCancelled {
                    writer.cancelWriting()
                    throw CancellationError()
                }
                guard writer.status == .writing else { throw Failure.writer }
                try await Task.sleep(for: .milliseconds(5))
            }
            let appended: Bool = try autoreleasepool {
                let time = Double(frame) / Double(fps)
                let renderer = ImageRenderer(content: ReelFrame(reel: reel, theme: theme, time: time)
                    .frame(width: size.width, height: size.height))
                renderer.scale = scale
                guard let image = renderer.cgImage,
                      let buffer = pixelBuffer(from: image, size: pixels, pool: adaptor.pixelBufferPool)
                else { throw Failure.frame }
                return adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: fps))
            }
            guard appended else {
                writer.cancelWriting()
                throw Failure.writer
            }
            // Yield every frame so animations, cancel taps, and progress indicators stay responsive.
            await Task.yield()
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw Failure.writer }
        finishedWriting = true
    }

    private static func pixelBuffer(from image: CGImage, size: CGSize, pool: CVPixelBufferPool?) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        if let pool {
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        } else {
            CVPixelBufferCreate(nil, Int(size.width), Int(size.height), kCVPixelFormatType_32BGRA, nil, &buffer)
        }
        guard let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(origin: .zero, size: size))
        return buffer
    }

    // MARK: Sound

    /// Lays the coach's recorded lines over the video. False when none of them are recorded.
    private static func addVoice(_ reel: GameReel, video: URL, to url: URL) async throws -> Bool {
        let coach = Coach.current
        let clips = reel.narration.compactMap { cue -> (Double, URL)? in
            Bundle.main.url(forResource: CoachVoice.fileName(for: cue.text, coach: coach), withExtension: "mp3").map { (cue.time, $0) }
        }
        guard !clips.isEmpty else { return false }

        let composition = AVMutableComposition()
        let source = AVURLAsset(url: video)
        guard let videoTrack = try await source.loadTracks(withMediaType: .video).first,
              let compositionVideo = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let compositionAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { return false }
        let duration = try await source.load(.duration)
        try compositionVideo.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: videoTrack, at: .zero)

        var free = CMTime.zero
        for (time, clipURL) in clips {
            let clip = AVURLAsset(url: clipURL)
            guard let track = try await clip.loadTracks(withMediaType: .audio).first else { continue }
            let length = try await clip.load(.duration)
            // Never overlap the previous line, and never run past the end of the video.
            let start = CMTimeMaximum(CMTime(seconds: time, preferredTimescale: 600), free)
            let room = CMTimeSubtract(duration, start)
            guard room > .zero else { break }
            let used = CMTimeMinimum(length, room)
            try compositionAudio.insertTimeRange(CMTimeRange(start: .zero, duration: used), of: track, at: start)
            free = CMTimeAdd(start, used)
        }

        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            return false
        }
        session.outputURL = url
        session.outputFileType = .mp4
        try await withTaskCancellationHandler {
            await session.export()
        } onCancel: {
            session.cancelExport()
        }
        try Task.checkCancellation()
        return session.status == .completed
    }
}
