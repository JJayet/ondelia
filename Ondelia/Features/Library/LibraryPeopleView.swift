import SwiftUI

/// Every author and narrator in the Library. Picking one narrows the shelf to their audiobooks.
struct LibraryPeopleView: View {
    let entries: [LibraryEntry]
    let onPick: (LibraryPerson) -> Void
    @State private var role = LibraryPerson.Role.author
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var people: [LibraryPerson.Listing] {
        let listings = LibraryPerson.listings(role, credits: entries.map { role == .author ? $0.author : $0.narrator })
        return query.isEmpty ? listings : listings.filter { $0.person.name.localizedStandardContains(query) }
    }

    var body: some View {
        let people = people
        NavigationStack {
            List(people) { listing in
                Button {
                    withHapticFeedback { onPick(listing.person) }
                    dismiss()
                } label: {
                    LabeledContent(listing.person.name) {
                        Text(listing.count, format: .number).monospacedDigit()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .cardRows()
            }
            .overlay {
                if people.isEmpty {
                    if query.isEmpty {
                        ContentUnavailableView(
                            role == .author
                                ? NSLocalizedString("No Authors", comment: "Browse by person: no audiobook names an author")
                                : NSLocalizedString("No Narrators", comment: "Browse by person: no audiobook names a narrator"),
                            systemImage: "person"
                        )
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle(NSLocalizedString("Authors and Narrators", comment: "Browse the Library by person: title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker(NSLocalizedString("Authors and Narrators", comment: "Browse the Library by person: title"), selection: $role) {
                        Text(NSLocalizedString("Authors", comment: "Browse the Library by person: authors")).tag(LibraryPerson.Role.author)
                        Text(NSLocalizedString("Narrators", comment: "Browse the Library by person: narrators")).tag(LibraryPerson.Role.narrator)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(NSLocalizedString("Cancel", comment: "Cancel button")) { dismiss() }
                }
            }
        }
        .tintedSheet()
    }
}
