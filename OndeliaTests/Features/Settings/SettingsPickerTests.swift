import SwiftUI
import Testing
import UIKit
@testable import Isora

@Suite("Settings picker row")
@MainActor
struct SettingsPickerTests {
    /// The height the row asks for on an iPhone, inside its card.
    private func height(title: String = "Credits", value: String, size: DynamicTypeSize = .large) -> CGFloat {
        let row = SettingsPicker(title: title, selection: .constant(value), choices: [value], name: { $0 })
            .environment(\.dynamicTypeSize, size)
        return UIHostingController(rootView: row).sizeThatFits(in: CGSize(width: 366, height: 2000)).height
    }

    @Test("A value too long for one line makes the row taller, not the text overflow")
    func longValue() {
        let short = height(value: "Skip")
        #expect(short >= 44)
        // Three lines or more, at 15 points each before any spacing.
        let long = height(
            value: "Skip the credits at the start and at the end of every audiobook, without asking first, every time"
        )
        #expect(long >= 30 + 3 * 15, "\(long)")
    }

    @Test("Large text puts the value under the title")
    func largeText() {
        #expect(height(value: "Skip", size: .xxLarge) >= height(value: "Skip") + 15)
    }
}
