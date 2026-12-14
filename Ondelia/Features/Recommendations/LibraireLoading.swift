import SwiftUI

/// While the Librarian looks: a line that changes as it goes, light running over what it is
/// about to replace, and cards drawn as shelves before the first picks arrive.
struct LibraireThinkingLine: View {
    private static var lines: [String] {
        [
            NSLocalizedString("Looking through the shelves…", comment: "Recommendations: the Librarian is picking, first line"),
            NSLocalizedString("Pulling out a few I like…", comment: "Recommendations: the Librarian is picking, second line"),
            NSLocalizedString("Thinking of what you played…", comment: "Recommendations: the Librarian is picking, third line"),
        ]
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 2.4)) { context in
            let index = Int(context.date.timeIntervalSinceReferenceDate / 2.4) % Self.lines.count
            Text(Self.lines[index])
                .id(index)
                .transition(.opacity.combined(with: .offset(y: 6)))
                .animation(.easeInOut(duration: 0.45), value: index)
        }
        .foregroundStyle(.secondary)
        .libraireShimmer()
    }
}

/// The hero card and the two beside it, empty, until the first picks.
struct LibraireSkeleton: View {
    var body: some View {
        VStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.white.opacity(0.06)).frame(height: 230)
            HStack(spacing: 10) {
                ForEach(0..<2, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white.opacity(0.05)).frame(height: 72)
                }
            }
        }
        .libraireShimmer()
        .accessibilityHidden(true)
    }
}

/// A band of light that sweeps across the view, over its own shape only. Still under Reduce Motion.
private struct LibraireShimmer: ViewModifier {
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay {
            if active, !reduceMotion {
                TimelineView(.animation) { context in
                    let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8) / 1.8
                    GeometryReader { geometry in
                        LinearGradient(colors: [.clear, .white.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geometry.size.width * 0.5)
                            .offset(x: (phase * 1.5 - 0.5) * geometry.size.width)
                    }
                }
                .mask(content)
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
    }
}

extension View {
    func libraireShimmer(active: Bool = true) -> some View {
        modifier(LibraireShimmer(active: active))
    }
}
