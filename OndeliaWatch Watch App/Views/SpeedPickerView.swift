import LibraryModels
import SwiftUI

struct SpeedPickerView: View {
    let book: AudiobookModel
    @Environment(\.dismiss) private var dismiss

    private var audio: WatchAudioManager { .shared }

    var body: some View {
        List(PlaybackSpeed.choices(including: book.speed), id: \.self) { speed in
            Button {
                audio.setRate(speed, for: book)
                dismiss()
            } label: {
                HStack {
                    Text(verbatim: PlaybackSpeed.displayName(speed))
                    Spacer(minLength: 0)
                    if PlaybackSpeed.isSame(speed, book.speed) {
                        Image(systemName: "checkmark").font(.caption)
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .navigationTitle(Text(String(localized: "Speed")))
    }
}

#Preview {
    SpeedPickerView(book: AudiobookModel(title: "Preview", duration: 3600))
}
