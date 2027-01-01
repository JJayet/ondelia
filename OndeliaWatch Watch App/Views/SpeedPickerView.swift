import LibraryModels
import SwiftUI

struct SpeedPickerView: View {
    let book: AudiobookModel
    @Environment(\.dismiss) private var dismiss

    private var audio: WatchAudioManager { .shared }

    var body: some View {
        List(PlaybackSpeed.choices(including: book.speed), id: \.self) { speed in
            let isChosen = PlaybackSpeed.isSame(speed, book.speed)
            Button {
                audio.setRate(speed, for: book)
                dismiss()
            } label: {
                HStack {
                    Text(verbatim: PlaybackSpeed.displayName(speed))
                    Spacer(minLength: 0)
                    if isChosen {
                        Image(systemName: "checkmark").font(.caption).accessibilityHidden(true)
                    }
                }
            }
            .accessibilityAddTraits(isChosen ? .isSelected : [])
        }
        .navigationTitle(Text(String(localized: "Speed")))
    }
}

#Preview {
    SpeedPickerView(book: AudiobookModel(title: "Preview", duration: 3600))
}
