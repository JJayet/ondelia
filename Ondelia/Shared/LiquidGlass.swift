import LibraryModels
import SwiftUI
import UIKit

// MARK: - Cover tint
//
// The average colour of a cover is usually muddy, so each sample is pushed back up in saturation
// and clamped in brightness before a screen or a missing cover is drawn with it.

/// Two colours sampled from a cover, top-left and bottom-right.
struct CoverTint: Equatable {
    var primary: Color
    var secondary: Color

    static let fallback = CoverTint(
        primary: Color(red: 0.36, green: 0.89, blue: 0.93),
        secondary: Color(red: 0.18, green: 0.16, blue: 0.55)
    )
}

@MainActor
enum CoverTintCache {
    /// Cap on remembered tints. A tint is two colours and cheap to sample again, so there is no
    /// reason to hold one per book in a library of any size for the whole run.
    private static let limit = 256

    private static var tints: [UUID: CoverTint] = [:]

    static func tint(for audiobook: AudiobookModel?) -> CoverTint {
        guard let audiobook else { return .fallback }
        if let cached = tints[audiobook.id] { return cached }
        // Whatever is in memory, else a small one: two colours are all that is kept of it.
        guard let image = CoverImageCache.cached(audiobook.id, tier: CoverImageCache.tiers[0])
            ?? audiobook.coverImageData.flatMap({ UIImage.coverThumbnail(from: $0, maxPixels: CoverImageCache.tiers[0]) })
        else { return .fallback }
        let tint = Self.sample(image)
        // ponytail: flushes the whole dictionary at the cap. Swap in an LRU if a huge library
        // makes the re-sampling visible.
        if tints.count >= Self.limit { tints.removeAll() }
        tints[audiobook.id] = tint
        return tint
    }

    static func invalidate(_ audiobook: AudiobookModel) {
        tints.removeValue(forKey: audiobook.id)
    }

    /// Redraws the cover into a 2×2 bitmap and keeps the two opposite corners.
    private static func sample(_ image: UIImage) -> CoverTint {
        let size = CGSize(width: 2, height: 2)
        var pixels = [UInt8](repeating: 0, count: 16)
        let space = CGColorSpaceCreateDeviceRGB()
        guard let cgImage = image.cgImage,
              let context = CGContext(
                  data: &pixels,
                  width: 2,
                  height: 2,
                  bitsPerComponent: 8,
                  bytesPerRow: 8,
                  space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return .fallback }

        context.draw(cgImage, in: CGRect(origin: .zero, size: size))
        return CoverTint(
            primary: vivid(pixels[0], pixels[1], pixels[2]),
            secondary: vivid(pixels[12], pixels[13], pixels[14])
        )
    }

    private static func vivid(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Color {
        let ui = UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        guard ui.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else {
            return CoverTint.fallback.primary
        }
        return Color(
            hue: hue,
            saturation: min(max(saturation, 0.55), 1),
            brightness: min(max(brightness, 0.42), 0.82)
        )
    }
}

// MARK: - Cards and pills

/// The rim every glass surface in the design carries: a lit top edge in the dark, a plain
/// hairline in the light, where a white rim would be invisible.
private struct GlassRim: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        guard environment.colorScheme == .dark else {
            return AnyShapeStyle(Color.black.opacity(0.07))
        }
        return AnyShapeStyle(
            LinearGradient(
                colors: [.white.opacity(0.22), .white.opacity(0.06)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}

extension View {
    /// The card every panel in the design uses: a flat fill, lighter than the colour under it.
    func card(cornerRadius: CGFloat = 26) -> some View {
        background(Color.calmFill, in: .rect(cornerRadius: cornerRadius, style: .continuous))
    }

    /// Small glass pill: filter chips, speed, sleep timer, transcript.
    func glassPill(height: CGFloat = 38, tinted: Bool = false) -> some View {
        let shape = Capsule(style: .continuous)
        return scaledFont(13, weight: .semibold)
            .padding(.horizontal, 16)
            .frame(minHeight: height)
            .glassEffect(.regular, in: shape)
            .overlay { shape.strokeBorder(tinted ? AnyShapeStyle(.tint.opacity(0.35)) : AnyShapeStyle(GlassRim()), lineWidth: 0.5) }
    }
}

// MARK: - Type

/// The label that opens every section in the design.
struct SectionLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .scaledFont(15, weight: .semibold)
            .foregroundStyle(Color.quietText)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Thin capsule progress line — the design never uses the stock `ProgressView` bar.
struct ProgressLine: View {
    let value: Double
    var height: CGFloat = 4
    /// nil follows the view's tint, which is the theme's accent. `Color.accentColor` does
    /// not: it reads the asset catalogue, not `.tint()`.
    var color: Color?

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint))
                    .frame(width: geometry.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: height)
    }
}
