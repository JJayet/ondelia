import SwiftUI

/// The pick in evidence (design 16a): cover, tag, title, what to do with it, and why.
struct LibraireHeroCard: View {
    let pick: Recommender.Pick
    let onListen: () -> Void

    private var queue: PlayQueue { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                LibraireCover(candidate: pick.candidate, side: 112, cornerRadius: 14)
                    .shadow(color: .black.opacity(0.55), radius: 12, y: 10)
                VStack(alignment: .leading, spacing: 0) {
                    Text(pick.tag.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.4)
                        .foregroundStyle(.tint)
                    Text(pick.candidate.title)
                        .font(.system(size: 20, weight: .bold))
                        .tracking(-0.5)
                        .lineLimit(2)
                        .padding(.top, 6)
                    Text(Libraire.byline(pick.candidate))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.top, 4)
                    Spacer(minLength: 12)
                    actions
                }
            }
            Divider().padding(.top, 14)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(NSLocalizedString("Why", comment: "Recommendations: label before the reason for a pick").uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                Text(Libraire.plain(pick.reason))
                    .font(.system(size: 13.5))
                    .foregroundStyle(.primary.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 12)
        }
        .padding(16)
        .glassCard(cornerRadius: 28)
        .shadow(color: .black.opacity(0.35), radius: 18, y: 14)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button(action: onListen) {
                Label(NSLocalizedString("Listen", comment: "Recommendations: play the pick"), systemImage: "play.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .foregroundStyle(Color(red: 0.02, green: 0.14, blue: 0.17))
                    .background(.tint, in: Capsule())
            }
            .buttonStyle(.plain)
            if case .book(let book) = pick.candidate.source {
                let queued = queue.contains(book)
                Button {
                    withHapticFeedback { queue.toggle(book) }
                } label: {
                    Image(systemName: queued ? "checkmark" : "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .glassEffect(.regular.interactive(), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(queued
                    ? NSLocalizedString("Remove from Up Next", comment: "Recommendations: take the pick out of the play queue")
                    : NSLocalizedString("Add to Up Next", comment: "Recommendations: put the pick in the play queue"))
            }
        }
    }
}

/// One of the two picks under the hero; a tap puts it in evidence.
struct LibraireOtherPick: View {
    let pick: Recommender.Pick
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                LibraireCover(candidate: pick.candidate, side: 48, cornerRadius: 8)
                    .shadow(color: .black.opacity(0.5), radius: 7, y: 6)
                VStack(alignment: .leading, spacing: 3) {
                    Text(pick.candidate.title)
                        .font(.system(size: 12.5, weight: .semibold))
                    Text([pick.tag, pick.candidate.duration?.hoursMinutesFormatted].compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .glassCard(cornerRadius: 20)
        }
        .buttonStyle(.plain)
    }
}

/// A reply chip (design 16a): plain, pressed in the accent, or the accent outline of Surprise Me.
struct LibraireChip: View {
    let label: String
    var pressed = false
    var lively = false
    let action: () -> Void

    var body: some View {
        let accent = ThemeManager.shared.accentColor.color
        Button(action: action) {
            HStack(spacing: 7) {
                if lively { Image(systemName: "sparkle").font(.system(size: 12, weight: .semibold)) }
                Text(label)
            }
            .font(.system(size: 13.5, weight: .semibold))
            .padding(.horizontal, 16)
            .frame(height: 44)
            .foregroundStyle(pressed ? Color(red: 0.02, green: 0.14, blue: 0.17) : lively ? accent : .primary)
            .background(pressed ? accent : lively ? accent.opacity(0.08) : Color.primary.opacity(0.07), in: Capsule())
            .overlay {
                Capsule().strokeBorder(pressed ? accent : lively ? accent.opacity(0.45) : Color.primary.opacity(0.16), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(pressed ? .isSelected : [])
    }
}

extension Libraire {
    /// "Patrick Rothfuss · 27 h 55".
    static func byline(_ candidate: Recommender.Candidate) -> String {
        [candidate.author, candidate.duration?.hoursMinutesFormatted].compactMap { $0 }.joined(separator: " · ")
    }
}
