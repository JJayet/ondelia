import MediaPlayer
import Testing
import UIKit
@testable import Isora

@Suite("Now Playing artwork")
@MainActor
struct NowPlayingArtworkTests {
    /// Tall, as a printed book's cover: green, with a red band at the top and at the bottom that
    /// a square crop leaves out.
    private func tallCover() throws -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let jpeg = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 1200), format: format)
            .jpegData(withCompressionQuality: 0.9) { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 800, height: 1200))
                UIColor.green.setFill()
                context.fill(CGRect(x: 0, y: 150, width: 800, height: 900))
            }
        return try #require(UIImage(data: jpeg))
    }

    /// Red and green of the pixel at the middle of `row`, 0...1 from the top.
    private func color(of image: UIImage, atRow row: CGFloat) throws -> (red: UInt8, green: UInt8) {
        let source = try #require(image.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let (width, height) = (CGFloat(source.width), CGFloat(source.height))
        context.draw(source, in: CGRect(x: -width / 2, y: -height * (1 - row), width: width, height: height))
        return (pixel[0], pixel[1])
    }

    @Test("A tall cover asked for as a square is cropped, not squashed")
    func tallCoverIsCropped() throws {
        // What iOS asks for a tall cover, whatever the bounds it was given.
        let image = try #require(GlobalAudioManager.artwork(for: tallCover()).image(at: CGSize(width: 768, height: 768)))
        #expect(image.size == CGSize(width: 768, height: 768))
        for row in [0.02, 0.5, 0.98] {
            let (red, green) = try color(of: image, atRow: row)
            #expect(green > 200 && red < 60, "row \(row)")
        }
    }

    @Test("Never more pixels than the cover has")
    func noLargerThanTheCover() throws {
        let image = try #require(GlobalAudioManager.artwork(for: tallCover()).image(at: CGSize(width: 768, height: 768)))
        #expect(try #require(image.cgImage).width <= 800)
    }
}
