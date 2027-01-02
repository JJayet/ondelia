import SwiftUI

/// Someone in "About the Book", and a way to know more.
struct TidbitPersonRow: View {
    struct Person: Identifiable {
        let subject: TidbitSheet.Subject
        let name: String
        let detail: String
        var isCharacter = false
        var id: String { subject.id }
    }

    let person: Person
    let action: () -> Void

    var body: some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            HStack(spacing: 13) {
                TidbitInitials(name: person.name, isCharacter: person.isCharacter, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).scaledFont(16, weight: .semibold)
                    Text(person.detail).scaledFont(13.5).foregroundStyle(Color.quietText)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                RowChevron()
            }
            .frame(minHeight: 66)
            .overlay(alignment: .bottom) { RowHairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityIdentifiers.Tidbits.personRow(person.id))
    }
}

/// Initials in a circle: there is no picture to show without asking for one more thing.
struct TidbitInitials: View {
    let name: String
    /// "Captain Nemo" is an N: the title before the name says nothing.
    var isCharacter = false
    let size: CGFloat

    private var letters: String {
        let words = name.split(separator: " ")
        let shown = isCharacter ? words.suffix(1) : words.prefix(1) + words.dropFirst().suffix(1)
        return shown.compactMap(\.first).map { String($0).uppercased() }.joined()
    }

    var body: some View {
        Text(letters)
            .font(.system(size: size * 0.36, weight: .semibold))
            .frame(width: size, height: size)
            .background(.primary.opacity(0.14), in: Circle())
            .overlay { Circle().strokeBorder(.primary.opacity(0.2), lineWidth: 0.5) }
            .accessibilityHidden(true)
    }
}
