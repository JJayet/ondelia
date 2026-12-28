import SwiftUI

/// What follows the playback position, and nothing around it.
///
/// The position moves four times a second while a book plays, and a view that reads it runs
/// again each time, with everything it lays out. This one is the reader instead: the screen it
/// is on takes no part in it.
struct AtPlayhead<Content: View>: View {
    @ViewBuilder let content: (TimeInterval) -> Content

    var body: some View { content(GlobalAudioManager.shared.getCurrentTime()) }
}
