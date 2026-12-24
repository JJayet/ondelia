import SwiftUI

/// The sleep timer's choices, the same list wherever a moon is tapped.
struct SleepTimerMenu<Content: View>: View {
    @ViewBuilder let label: () -> Content
    @State private var choosesLength = false
    private let audioManager = GlobalAudioManager.shared

    var body: some View {
        Menu {
            if audioManager.sleepTimer != nil { runningItems }
            ForEach([5, 10, 15, 30, 45, 60], id: \.self) { minutes in
                Button(Self.title(minutes)) {
                    withHapticFeedback { audioManager.setSleepTimer(TimeInterval(minutes * 60)) }
                }
            }
            Button(NSLocalizedString("Other Length…", comment: "Sleep timer option: choose hours and minutes")) {
                choosesLength = true
            }
            Button(NSLocalizedString("End of chapter", comment: "Sleep timer option: stop at end of current chapter")) {
                withHapticFeedback { audioManager.setSleepTimerEndOfChapter() }
            }
            if audioManager.sleepTimer != nil {
                Button(NSLocalizedString("Cancel timer", comment: "Sleep timer cancel action"), role: .destructive) {
                    withHapticFeedback { audioManager.cancelSleepTimer() }
                }
            }
        } label: {
            label()
        }
        .sheet(isPresented: $choosesLength) { SleepTimerLengthView() }
    }

    /// More of the one running.
    @ViewBuilder private var runningItems: some View {
        Section {
            if audioManager.sleepChapterEnd != nil {
                Button {
                    withHapticFeedback { audioManager.extendSleepTimerByChapter() }
                } label: {
                    Label(
                        NSLocalizedString("One More Chapter", comment: "Sleep timer: stop one chapter later"),
                        systemImage: "plus"
                    )
                }
                .disabled(audioManager.chapterEndAfterSleep == nil)
            } else {
                ForEach([5, 15], id: \.self) { minutes in
                    Button {
                        withHapticFeedback { audioManager.extendSleepTimer(by: TimeInterval(minutes * 60)) }
                    } label: {
                        Label(
                            String(format: NSLocalizedString("Add %d minutes", comment: "Sleep timer: stop later"), minutes),
                            systemImage: "plus"
                        )
                    }
                }
            }
        }
    }

    private static func title(_ minutes: Int) -> String {
        switch minutes {
        case 5: NSLocalizedString("5 minutes", comment: "Sleep timer duration option")
        case 10: NSLocalizedString("10 minutes", comment: "Sleep timer duration option")
        case 15: NSLocalizedString("15 minutes", comment: "Sleep timer duration option")
        case 30: NSLocalizedString("30 minutes", comment: "Sleep timer duration option")
        case 45: NSLocalizedString("45 minutes", comment: "Sleep timer duration option")
        default: NSLocalizedString("60 minutes", comment: "Sleep timer duration option")
        }
    }
}

/// Any length up to twelve hours, on two wheels. Opens on the last one chosen.
struct SleepTimerLengthView: View {
    @State private var hours: Int
    @State private var minutes: Int
    @Environment(\.dismiss) private var dismiss

    init() {
        let total = Int(GlobalAudioManager.lastSleepTimerSeconds / 60)
        _hours = State(initialValue: min(total / 60, 11))
        _minutes = State(initialValue: total % 60)
    }

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                wheel(NSLocalizedString("Hours", comment: "Sleep timer length: hours wheel"), $hours, 0..<12, .hours)
                wheel(NSLocalizedString("Minutes", comment: "Sleep timer length: minutes wheel"), $minutes, 0..<60, .minutes)
            }
            .padding(.horizontal)
            .navigationTitle(NSLocalizedString("Sleep Timer", comment: "Sleep timer accessibility label"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) {
                        withHapticFeedback {
                            GlobalAudioManager.shared.setSleepTimer(TimeInterval((hours * 60 + minutes) * 60))
                        }
                        dismiss()
                    }
                    .disabled(hours == 0 && minutes == 0)
                }
            }
        }
        .presentationDetents([.height(320), .medium])
    }

    private func wheel(
        _ title: String, _ value: Binding<Int>, _ range: Range<Int>, _ unit: UnitDuration
    ) -> some View {
        Picker(title, selection: value) {
            ForEach(range, id: \.self) { amount in
                Text(
                    Measurement(value: Double(amount), unit: unit),
                    format: .measurement(width: .abbreviated, usage: .asProvided)
                )
                .tag(amount)
            }
        }
        .pickerStyle(.wheel)
    }
}
