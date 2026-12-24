import SwiftUI
import Testing
@testable import Isora

@MainActor
@Suite("Scaled font")
struct ScaledFontTests {
    private func size(_ text: some View, at typeSize: DynamicTypeSize) throws -> CGSize {
        try #require(ImageRenderer(content: text.dynamicTypeSize(typeSize)).uiImage).size
    }

    @Test("Text is drawn at the design's size, and larger when the listener asks for it")
    func followsTextSize() throws {
        let scaled = Text("Ondelia").scaledFont(15)
        let designed = try size(Text("Ondelia").font(.system(size: 15)), at: .large)
        #expect(try size(scaled, at: .large) == designed)
        #expect(try size(scaled, at: .accessibility3).height > designed.height)
    }
}
