import SwiftUI

/// A view drawn on white, one pixel per point, as shades of grey: to compare two ways of drawing
/// the same thing.
@MainActor
struct RenderedPixels {
    let width: Int
    let height: Int
    private let shades: [UInt8]

    init?(_ view: some View, width: Int, height: Int) {
        let renderer = ImageRenderer(
            content: view.frame(width: CGFloat(width), height: CGFloat(height)).background(.white).clipped()
        )
        renderer.scale = 1
        guard let image = renderer.cgImage else { return nil }
        var shades = [UInt8](repeating: 0, count: width * height)
        let drawn = shades.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        self.width = width
        self.height = height
        self.shades = shades
    }

    /// 0 is black and 255 white; the first row is the top one.
    subscript(x: Int, y: Int) -> Int { Int(shades[y * width + x]) }

    /// The largest difference between two drawings of the same size, and where it is.
    func largestDifference(from other: RenderedPixels) -> (shades: Int, x: Int, y: Int) {
        var largest = (shades: 0, x: 0, y: 0)
        for index in shades.indices {
            let difference = abs(Int(shades[index]) - Int(other.shades[index]))
            if difference > largest.shades { largest = (difference, index % width, index / width) }
        }
        return largest
    }
}
