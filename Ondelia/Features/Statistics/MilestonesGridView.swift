import SwiftUI

/// The badges: a check once earned, until then how far along.
struct MilestonesGridView: View {
    let statistics: ReadingStatistics
    let stats: ListeningStats
    var columns = 3
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private struct Badge: Identifiable {
        let milestone: Milestone
        let progress: Int
        let isEarned: Bool
        var id: String { milestone.id }
    }

    /// The earned ones first, each half in the badges' own order.
    private var badges: [Badge] {
        let all = Milestone.all.map { milestone in
            let progress = statistics.progress(of: milestone, in: stats)
            return Badge(
                milestone: milestone,
                progress: progress,
                isEarned: progress >= milestone.target || statistics.hasEarned(milestone)
            )
        }
        return all.filter(\.isEarned) + all.filter { !$0.isEarned }
    }

    /// As many as leave room for their titles.
    private var fitting: Int {
        if dynamicTypeSize >= .accessibility3 { return columns / 3 }
        return dynamicTypeSize.isAccessibilitySize ? (columns + 1) / 2 : columns
    }

    var body: some View {
        let all = badges
        VStack(spacing: 10) {
            HStack {
                Text(NSLocalizedString("Milestones", comment: "Statistics: badges row"))
                    .scaledFont(15, weight: .semibold)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(String(
                    format: NSLocalizedString("%d of %d", comment: "Position in a count: chapter 51 of 75, book 1 of 3"),
                    all.filter(\.isEarned).count, all.count
                ))
                .scaledFont(15)
            }
            .foregroundStyle(.primary.opacity(0.78))
            .padding(.horizontal, 6)

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: fitting), spacing: 20
            ) {
                ForEach(all) { cell($0) }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 20)
            .card()
        }
    }

    private func cell(_ badge: Badge) -> some View {
        let milestone = badge.milestone
        return VStack(spacing: 8) {
            Group {
                if badge.isEarned {
                    Image(systemName: "checkmark")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Color.onAccent)
                        .frame(width: 58, height: 58)
                        .background(.tint, in: .circle)
                } else {
                    ring(Double(badge.progress) / Double(milestone.target))
                        .overlay {
                            Image(systemName: milestone.symbol)
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.primary.opacity(0.7))
                        }
                }
            }
            .frame(width: 62, height: 62)
            VStack(spacing: 2) {
                Text(milestone.title)
                    .scaledFont(13, weight: .medium)
                    .foregroundStyle(.primary.opacity(0.88))
                if !badge.isEarned {
                    Text(verbatim: "\(badge.progress)/\(milestone.target)")
                        .scaledFont(12)
                        .monospacedDigit()
                        .foregroundStyle(Color.quietText)
                }
            }
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            badge.isEarned
                ? String(format: NSLocalizedString("%@, earned", comment: "Milestone accessibility: unlocked"), milestone.title)
                : String(
                    format: NSLocalizedString("%@, %d of %d", comment: "Milestone accessibility: progress"),
                    milestone.title, badge.progress, milestone.target
                )
        )
    }

    private func ring(_ progress: Double) -> some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.2), lineWidth: 4)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(.tint, style: StrokeStyle(lineWidth: 4, lineCap: progress > 0 ? .round : .butt))
                .rotationEffect(.degrees(-90))
        }
        .padding(4)
    }
}

/// Slides in from the top when a badge is earned, and leaves on its own or at a tap.
struct MilestoneToast: View {
    let milestone: Milestone
    let dismiss: () -> Void
    private static var heading: String { NSLocalizedString("Milestone earned", comment: "Toast title") }

    var body: some View {
        Button(action: dismiss) {
            HStack(spacing: 12) {
                Image(systemName: milestone.symbol)
                    .scaledSymbol(20, weight: .semibold)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    SectionLabel(Self.heading)
                    Text(milestone.title).scaledFont(15, weight: .semibold)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            // Opaque: it passes over a list that scrolls.
            .background(Color.sheet, in: .rect(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(NSLocalizedString("Closes this message.", comment: "Accessibility: what a tap on a passing message does"))
        .padding(.horizontal, 16)
        .onAppear { AccessibilityNotification.Announcement("\(Self.heading). \(milestone.title)").post() }
        .passes(after: 10, leave: dismiss)
        .transition(.move(edge: .top).combined(with: .opacity))
        .sensoryFeedback(.success, trigger: milestone)
    }
}
