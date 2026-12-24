import SwiftUI
import UIKit

/// The soft shadow under a cover, as an image drawn once per size.
///
/// `.shadow` is worked out from the view it is put on: every cover was drawn aside, then blurred,
/// again for each frame of a scroll, and a grid shows a dozen at once. A cover is always the same
/// rounded square, so its shadow never changes.
struct CoverShadow: View {
    /// The cover's side. The shadow takes that much room and spills over around it.
    let side: CGFloat
    let cornerRadius: CGFloat
    /// As `.shadow(radius:y:)` takes them.
    let radius: CGFloat
    let y: CGFloat
    /// On a dark screen; a light one takes less than half of it.
    var opacity: Double = 0.5
    @Environment(\.colorScheme) private var colorScheme

    /// What reads as depth on near-black is a grey smudge on white.
    static func strength(_ opacity: Double, in colorScheme: ColorScheme) -> Double {
        colorScheme == .dark ? opacity : opacity * 0.4
    }

    var body: some View {
        // Nothing to draw while a grid cell is being measured.
        if side >= 1 {
            let margin = CoverShadowCache.margin(radius: radius, y: y)
            Image(uiImage: CoverShadowCache.image(side: side, cornerRadius: cornerRadius, radius: radius, y: y))
                .resizable()
                .frame(width: side + 2 * margin, height: side + 2 * margin)
                .padding(-margin)
                .opacity(Self.strength(opacity, in: colorScheme))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

@MainActor
enum CoverShadowCache {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        // The app draws covers at some fifteen sizes; resizing a Mac window goes through more.
        cache.countLimit = 32
        return cache
    }()

    /// How far around the cover the shadow still shows.
    static func margin(radius: CGFloat, y: CGFloat) -> CGFloat { (3 * radius + abs(y)).rounded(.up) }

    /// The shadow alone, in opaque black, with nothing where the cover goes: a cover still being
    /// decoded is see-through.
    static func image(side: CGFloat, cornerRadius: CGFloat, radius: CGFloat, y: CGFloat) -> UIImage {
        // Whole points: two columns a fraction apart share one.
        let side = side.rounded()
        let key = "\(side)-\(cornerRadius)-\(radius.rounded())-\(y.rounded())" as NSString
        if let cached = cache.object(forKey: key) { return cached }

        let margin = margin(radius: radius, y: y)
        let square = CGRect(x: margin, y: margin, width: side, height: side)
        let canvas = CGRect(x: 0, y: 0, width: side + 2 * margin, height: side + 2 * margin)
        let format = UIGraphicsImageRendererFormat.default()
        // It is a blur: one pixel per point holds all there is to see.
        format.scale = 1
        format.opaque = false
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: canvas.size, format: format).image { context in
            // Two points under the cover's edge, or its smoothed corners would show a light line.
            let outside = UIBezierPath(rect: canvas)
            outside.append(UIBezierPath(roundedRect: square.insetBy(dx: 2, dy: 2), cornerRadius: max(cornerRadius - 2, 0)))
            outside.usesEvenOddFillRule = true
            outside.addClip()
            // The square itself is drawn off the canvas; only its shadow lands on it.
            let away = canvas.width * 2
            context.cgContext.setShadow(
                offset: CGSize(width: away, height: y), blur: radius * 2, color: UIColor.black.cgColor
            )
            UIColor.black.setFill()
            UIBezierPath(roundedRect: square.offsetBy(dx: -away, dy: 0), cornerRadius: cornerRadius).fill()
        }
        cache.setObject(image, forKey: key)
        return image
    }
}
