import SwiftUI

/// "What We Said" (design 16b/16f): the week's thread, dated, as a timeline. No bubbles: the
/// persona's lines read as a chronicle, the listener's answers as small capsules.
struct LibraireThreadView: View {
    @AppStorage(Recommender.Persona.key) private var persona: Recommender.Persona = .ondine
    @Environment(\.dismiss) private var dismiss

    private let thread = LibraireThread.shared

    var body: some View {
        ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header.padding(.vertical, 20)
                    if thread.entries.isEmpty {
                        Text(NSLocalizedString("Nothing said yet this week.", comment: "Recommendations thread: empty"))
                            .foregroundStyle(.secondary)
                            .padding(.top, 24)
                    }
                    ForEach(thread.entries) { entry in
                        row(entry, latest: entry.id == thread.entries.last?.id)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
        }
        .presentationDetents([.large, .medium])
        .presentationBackground(.thinMaterial)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(NSLocalizedString("What We Said", comment: "Recommendations: the thread of this week"))
                    .font(.system(size: 22, weight: .bold))
                Text(String(format: NSLocalizedString("%@ · this week", comment: "Recommendations thread: the persona's name"), persona.name))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(NSLocalizedString("Close", comment: "Close button"))
        }
    }

    private func row(_ entry: LibraireThread.Entry, latest: Bool) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                if latest {
                    LibraireOrb(size: 22)
                } else {
                    Circle().fill(.secondary).frame(width: 7, height: 7).padding(.top, 6)
                }
                Rectangle().fill(Color.primary.opacity(0.12)).frame(width: 1)
            }
            .frame(width: 22)
            VStack(alignment: .leading, spacing: 8) {
                if let reply = entry.reply {
                    Text(String(format: NSLocalizedString("you · %@", comment: "Recommendations: the chip the listener answered with"), reply))
                        .font(.system(size: 12.5, weight: .medium))
                        .padding(.horizontal, 11)
                        .frame(height: 28)
                        .overlay { Capsule().strokeBorder(Color.primary.opacity(0.24), lineWidth: 0.5) }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                Text(Libraire.when(entry.date))
                    .font(.system(size: 11.5, weight: latest ? .semibold : .regular))
                    .foregroundStyle(latest ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                Text(Libraire.plain(entry.line))
                    .font(.system(size: latest ? 19 : 15.5, weight: latest ? .semibold : .regular))
                    .fixedSize(horizontal: false, vertical: true)
                if let book = entry.books.first { bookRow(book, since: entry.date) }
            }
            .padding(.bottom, 22)
        }
    }

    private func bookRow(_ book: LibraireThread.Book, since date: Date) -> some View {
        let local = Libraire.libraryBook(book.id)
        let started = local.map { $0.lastPlayed > date && Recommender.isStarted($0) } ?? false
        return HStack(spacing: 12) {
            LibraireSavedCover(book: book, side: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(book.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text([book.tag, book.duration?.hoursMinutesFormatted].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if started {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.green)
                    .accessibilityLabel(NSLocalizedString("Started", comment: "Recommendations thread: the listener began this book"))
            }
        }
        .padding(10)
        .glassCard(cornerRadius: 18)
    }
}
