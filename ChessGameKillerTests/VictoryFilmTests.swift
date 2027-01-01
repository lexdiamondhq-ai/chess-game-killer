import AVFoundation
import SwiftUI
import XCTest
@testable import ChessGameKiller

/// Draws each victory scene picture by picture, with the app's own code, into a silent film
/// (`victory-film-<slug>.mp4`, 30 pictures a second), so it can be watched from anywhere with her
/// voice laid under it: every picture is drawn at exactly its time, as a slow test Mac can't on
/// its screen. By hand only: run the workflow with `pictures` on; the pictures jobs print one film
/// each (BEGIN-FILM name, base64, END-FILM).
@MainActor
final class VictoryFilmTests: XCTestCase {
    private static let fps: Int32 = 30
    private static let points = CGSize(width: 390, height: 845)
    private static let pixels = CGSize(width: 540, height: 1170)

    func testFilmEveryScene() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let folder = environment["SNAPSHOT_DIR"], environment["VICTORY_FILMS"] == "true" else {
            throw XCTSkip("Filmed by hand only: run the workflow with pictures on")
        }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        for story in VictoryStory.all {
            let url = URL(fileURLWithPath: folder).appendingPathComponent("victory-film-\(story.beaten.rival.slug).mp4")
            try await film(story, to: url)
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
            print("VICTORY FILM \(url.lastPathComponent): \(size) bytes")
        }
    }

    private func film(_ story: VictoryStory, to url: URL) async throws {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let width = Int(Self.pixels.width), height = Int(Self.pixels.height)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 1_600_000],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
        ])
        writer.add(input)
        XCTAssertTrue(writer.startWriting(), "\(writer.error.map(String.init(describing:)) ?? "")")
        writer.startSession(atSourceTime: .zero)

        let art = VictoryArt(story: story)
        let count = Int(story.length * Double(Self.fps))
        for index in 0..<count {
            let time = Double(index) / Double(Self.fps)
            let picture = try XCTUnwrap(draw(story, art: art, at: time), "picture \(index)")
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            let buffer = try XCTUnwrap(pixelBuffer(picture, pool: adaptor.pixelBufferPool))
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: Self.fps))
        }
        input.markAsFinished()
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed, "\(writer.error.map(String.init(describing:)) ?? "")")
    }

    private func draw(_ story: VictoryStory, art: VictoryArt, at time: Double) -> CGImage? {
        let frame = VictoryFrame(story: story, art: art, time: time)
            .frame(width: Self.points.width, height: Self.points.height)
            .background(Color.black)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: frame)
        renderer.scale = Self.pixels.width / Self.points.width
        renderer.isOpaque = true
        return renderer.cgImage
    }

    private func pixelBuffer(_ image: CGImage, pool: CVPixelBufferPool?) -> CVPixelBuffer? {
        guard let pool else { return nil }
        var made: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
        guard let buffer = made else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }
}
