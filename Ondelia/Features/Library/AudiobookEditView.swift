import LibraryModels
import PhotosUI
import SwiftUI

/// An audiobook's title, author, narrator and cover, as the Library shows them. The files keep
/// what they say.
struct AudiobookEditView: View {
    let audiobook: AudiobookModel
    @State private var title: String
    @State private var author: String
    @State private var narrator: String
    @State private var cover = AudiobookManager.CoverEdit.keep
    /// What `cover` looks like, while it is a new one.
    @State private var newCover: UIImage?
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var couldNotReadPhoto = false
    @Environment(\.dismiss) private var dismiss

    init(audiobook: AudiobookModel) {
        self.audiobook = audiobook
        _title = State(initialValue: audiobook.title ?? "")
        _author = State(initialValue: audiobook.author ?? "")
        _narrator = State(initialValue: audiobook.narrator ?? "")
    }

    private var hasCover: Bool {
        switch cover {
        case .keep: audiobook.coverImageData != nil
        case .remove: false
        case .replace: true
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 14) {
                        preview
                        HStack(spacing: 20) {
                            PhotosPicker(selection: $pickedPhoto, matching: .images) {
                                Text(NSLocalizedString("Choose Cover", comment: "Edit audiobook: pick a cover from the photos"))
                            }
                            if hasCover {
                                Button(NSLocalizedString("Remove Cover", comment: "Edit audiobook: go back to no cover"), role: .destructive) {
                                    (cover, newCover, pickedPhoto) = (.remove, nil, nil)
                                }
                            }
                        }
                        .buttonStyle(.borderless)
                    }
                    .frame(maxWidth: .infinity)
                }
                .cardRows()
                Section {
                    field(NSLocalizedString("Title", comment: "Sort by title"), text: $title)
                    field(NSLocalizedString("Author", comment: "Sort by author"), text: $author)
                    field(NSLocalizedString("Narrator", comment: "Edit audiobook: narrator field"), text: $narrator)
                } footer: {
                    Text(NSLocalizedString(
                        "Changes what the Library shows, not the audio files.",
                        comment: "Edit audiobook: footer"
                    ))
                }
                .cardRows()
                Section { detectCredits }
                    .cardRows()
            }
            .navigationTitle(NSLocalizedString("Edit Audiobook", comment: "Edit audiobook: title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NSLocalizedString("Cancel", comment: "Cancel button")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(NSLocalizedString("Save", comment: "Save button")) {
                        withHapticFeedback {
                            AudiobookManager.shared.update(
                                audiobook, title: title, author: author, narrator: narrator, cover: cover
                            )
                        }
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .task(id: pickedPhoto) { await readPhoto() }
            .alert(
                NSLocalizedString("This image could not be read.", comment: "Edit audiobook: the picked cover is unusable"),
                isPresented: $couldNotReadPhoto
            ) {
                Button(NSLocalizedString("OK", comment: "OK button"), role: .cancel) {}
            }
        }
        .tintedSheet()
    }

    @ViewBuilder private var detectCredits: some View {
        // Only a file on this device can be listened through.
        if AudiobookManager.shared.hasFile(audiobook) {
            Button {
                CreditsDetector.shared.detect(audiobook, near: audiobook.currentPosition, asked: true)
            } label: {
                // Greyed out with nothing said, a scan in flight read as a broken button.
                if CreditsDetector.shared.isBusy(with: audiobook.id) {
                    Label(
                        NSLocalizedString("Detecting credits…", comment: "An audiobook is being scanned for its credits"),
                        systemImage: "wand.and.stars"
                    )
                } else if CreditsStore.shared.isScanned(audiobook.id, detectorVersion: CreditsDetector.version) {
                    Label(
                        NSLocalizedString("Redetect credits", comment: "Scan an audiobook for its credits again"),
                        systemImage: "wand.and.stars"
                    )
                } else {
                    Label(
                        NSLocalizedString("Detect credits", comment: "Find an audiobook's opening and closing credits"),
                        systemImage: "wand.and.stars"
                    )
                }
            }
            .disabled(CreditsDetector.shared.isBusy(with: audiobook.id))
        }
    }

    @ViewBuilder private var preview: some View {
        if let newCover {
            Image(uiImage: newCover)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 160, height: 160)
                .clipShape(.rect(cornerRadius: 16))
                .accessibilityHidden(true)
        } else if hasCover {
            CoverArtView(audiobook: audiobook, size: 160, cornerRadius: 16)
        } else {
            RoundedRectangle(cornerRadius: 16)
                .fill(.quaternary)
                .frame(width: 160, height: 160)
                .overlay {
                    Image(systemName: "book.closed").font(.system(size: 44)).foregroundStyle(.secondary)
                }
                .accessibilityHidden(true)
        }
    }

    private func field(_ label: String, text: Binding<String>) -> some View {
        LabeledContent(label) {
            TextField(label, text: text, axis: .vertical)
                .multilineTextAlignment(.trailing)
        }
    }

    /// A photo is far larger than any cover drawn: decoded straight to size, off the main actor.
    private func readPhoto() async {
        guard let pickedPhoto else { return }
        let data = try? await pickedPhoto.loadTransferable(type: Data.self)
        let image = await Task.detached {
            data.flatMap { UIImage.coverThumbnail(from: $0, maxPixels: Int(UIImage.coverMaxPixels)) }
        }.value
        guard !Task.isCancelled else { return }
        guard let image, let jpeg = image.coverJPEGData() else {
            couldNotReadPhoto = true
            return
        }
        newCover = image
        cover = .replace(jpeg)
    }
}
