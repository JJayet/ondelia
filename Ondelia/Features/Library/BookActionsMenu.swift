import LibraryModels
import SwiftUI

/// Closures the library hosts for a book's actions: the alerts and sheets live on LibraryView.
struct BookActions {
    var edit: (AudiobookModel) -> Void
    var linkHardcover: (AudiobookModel) -> Void
    var addToCollection: (AudiobookModel) -> Void
    var linkServer: (AudiobookModel) -> Void
    var reset: (AudiobookModel) -> Void
    var delete: (AudiobookModel) -> Void
}

/// The menu items for one book, shared by the library context menus and the detail screen.
struct BookActionsMenu: View {
    let audiobook: AudiobookModel
    let actions: BookActions
    /// The size of its files, where there is room for it.
    var downloadBytes: Int64?

    var body: some View {
        if PlayQueue.shared.offers(audiobook, whilePlaying: GlobalAudioManager.shared.currentAudiobook) {
            Button {
                PlayQueue.shared.toggle(audiobook)
            } label: {
                if PlayQueue.shared.contains(audiobook) {
                    Label(NSLocalizedString("Remove from Queue", comment: "Remove from queue button"), systemImage: "text.badge.minus")
                } else {
                    Label(NSLocalizedString("Add to Queue", comment: "Add to queue button"), systemImage: "text.badge.plus")
                }
            }
        }

        Button {
            actions.edit(audiobook)
        } label: {
            Label(NSLocalizedString("Edit", comment: "Edit bookmark button"), systemImage: "pencil")
        }

        Button {
            ListenerState.shared.apply(audiobook.isFinished ? .unfinish : .finish, to: audiobook, from: .listener)
        } label: {
            if audiobook.isFinished {
                Label(NSLocalizedString("Mark as Unread", comment: "Mark as unread"), systemImage: "circle")
            } else {
                Label(NSLocalizedString("Mark as Read", comment: "Mark as read"), systemImage: "checkmark.circle")
            }
        }

        // Finished, unmarking it does the same.
        if audiobook.latestPosition > 0, !audiobook.isFinished {
            Button {
                actions.reset(audiobook)
            } label: {
                Label(
                    NSLocalizedString("Reset Progress", comment: "Book menu: send an audiobook back to its start"),
                    systemImage: "arrow.counterclockwise"
                )
            }
        }

        Button {
            actions.addToCollection(audiobook)
        } label: {
            Label(NSLocalizedString("Add to Collection", comment: "Collection picker title"), systemImage: "folder.badge.plus")
        }

        // Only a file on this device can be listened through, and only for credits the listener wants out of the way.
        if AudiobookManager.shared.hasFile(audiobook), CreditsSkipMode.current != .off {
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

        // A streamed book: download it, or cancel its download.
        let server = AudiobookShelfService.shared
        if let item = server.itemID(for: audiobook) {
            if let download = server.downloads[item] {
                AudiobookShelfPauseButton(item: item, isPaused: download.isPaused, showsTitle: true)
                Button(role: .destructive) {
                    server.cancelDownload(id: item)
                } label: {
                    Label(NSLocalizedString("Cancel Download", comment: "AudiobookShelf: cancel download button"), systemImage: "xmark")
                }
            } else if server.canStream(audiobook), !server.importing.contains(item) {
                Button {
                    server.download(audiobook)
                } label: {
                    Label(NSLocalizedString("Download", comment: "AudiobookShelf: download item button"), systemImage: "arrow.down.circle")
                }
            }
        }

        if HardcoverService.shared.isLinked && audiobook.hardcover == nil {
            Button {
                actions.linkHardcover(audiobook)
            } label: {
                Label(NSLocalizedString("Link to Hardcover", comment: "Hardcover link menu item"), systemImage: "link")
            }
        }

        // An imported audiobook that is also on the server: link the two so it shows once.
        if AudiobookShelfCatalog.shared.isActive, AudiobookShelfService.shared.itemID(for: audiobook) == nil {
            Button {
                actions.linkServer(audiobook)
            } label: {
                Label(NSLocalizedString("Link to Server Audiobook…", comment: "Server link menu item"), systemImage: "link.icloud")
            }
        }

        Divider()

        // A server audiobook with no audio here is hidden rather than deleted: deleting would
        // only bring it back as a server audiobook. One with audio here can drop the audio.
        let item = server.itemID(for: audiobook)
        let hasFile = AudiobookManager.shared.hasFile(audiobook)
        if item != nil, hasFile {
            Button(role: .destructive) {
                server.removeDownload(audiobook)
            } label: {
                let title = Label(NSLocalizedString("Remove Download", comment: "AudiobookShelf: delete a downloaded book's audio, keep it streamable"), systemImage: "icloud.and.arrow.down")
                // Nil in a menu, which draws a label and nothing beside it.
                if let downloadBytes {
                    HStack {
                        title
                        Text(downloadBytes.formatted(.byteCount(style: .file)))
                            .scaledFont(14)
                            .foregroundStyle(Color.primary.opacity(0.76))
                    }
                } else {
                    title
                }
            }
            .tint(.red)
        }
        if let item, !hasFile, let serverID = server.serverID(for: audiobook) {
            Button(role: .destructive) {
                AudiobookShelfHidden.shared.hide(.book, item, name: audiobook.title ?? "", on: serverID)
            } label: {
                Label(NSLocalizedString("Hide", comment: "Hide a server audiobook, series or author"), systemImage: "eye.slash")
            }
            .tint(.red)
        } else {
            Button(role: .destructive) {
                actions.delete(audiobook)
            } label: {
                // Beside Remove Download, plain "Delete" reads like the same thing: this one also
                // drops the entry, its position and bookmarks.
                if item != nil {
                    Label(NSLocalizedString("Delete from Library", comment: "Delete a downloaded server audiobook's entry, not only its audio"), systemImage: "trash")
                } else {
                    Label(NSLocalizedString("Delete", comment: "Delete button"), systemImage: "trash")
                }
            }
            // The destructive role reddens the title; the glyph still follows the app accent.
            .tint(.red)
        }
    }
}
