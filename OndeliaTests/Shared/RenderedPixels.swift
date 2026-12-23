import SwiftUI
import UIKit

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
        self.init(image, width: width, height: height)
    }

    /// The same, drawn in a window as on the device: comparing with a blur through `ImageRenderer`
    /// gave a blank image on the CI simulator. No larger than an iPhone is wide.
    init?(onScreen view: some View, width: Int, height: Int) {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            return nil
        }
        let window = UIWindow(windowScene: scene)
        // Clear of the status bar, whose safe area would push the view down.
        window.frame = CGRect(x: 0, y: 200, width: width, height: height)
        window.rootViewController = UIHostingController(
            rootView: view.frame(width: CGFloat(width), height: CGFloat(height)).background(.white).clipped()
        )
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.preferredRange = .standard
        var drawn = false
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            drawn = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        guard drawn, let cgImage = image.cgImage else { return nil }
        self.init(cgImage, width: width, height: height)
    }

    private init?(_ image: CGImage, width: Int, height: Int) {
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
