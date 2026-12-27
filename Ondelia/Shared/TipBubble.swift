import SwiftUI

/// A dark bubble that points at a control the listener may not have noticed, shown once.
struct TipBubble: View {
    let title: String
    let message: String
    /// The side its arrow is on, and how far from the bubble's left.
    var arrowEdge = VerticalEdge.bottom
    let arrowMiddle: CGFloat
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).scaledFont(15, weight: .bold)
            Text(message)
                .scaledFont(14.5)
                .opacity(0.8)
            Button {
                withHapticFeedback { onDismiss() }
            } label: {
                Text(NSLocalizedString("Got It", comment: "Dismiss the skip length tip"))
                    .scaledFont(14.5, weight: .bold)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(Color(uiColor: .systemBackground))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 14)
        .padding(.bottom, 4)
        .padding(.horizontal, 16)
        .frame(width: 262, alignment: .leading)
        .background(Color.primary, in: .rect(cornerRadius: 18))
        .overlay(alignment: arrowEdge == .bottom ? .bottomLeading : .topLeading) {
            Arrow()
                .fill(Color.primary)
                .frame(width: 20, height: 9)
                .scaleEffect(y: arrowEdge == .bottom ? 1 : -1)
                .offset(x: arrowMiddle - 10, y: arrowEdge == .bottom ? 8.5 : -8.5)
        }
        .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
        .accessibilityElement(children: .contain)
    }

    private struct Arrow: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }
}

/// A tip shown once, at its own moment. Not one of `AppTips`: those wait for a few uses and come one a day.
enum OneTimeTip: String, CaseIterable {
    /// At the Librarian's orb, over the Library.
    case librarian
    /// At the player's cover: a tap on it reads along.
    case readAlong

    var seenKey: String { "tips.\(rawValue)Seen" }

    var isDue: Bool {
        !UserDefaults.standard.bool(forKey: seenKey) && !ProcessInfo.processInfo.arguments.contains("--uitesting")
    }

    func markSeen() { UserDefaults.standard.set(true, forKey: seenKey) }

    static func reset() { allCases.forEach { UserDefaults.standard.removeObject(forKey: $0.seenKey) } }
}
