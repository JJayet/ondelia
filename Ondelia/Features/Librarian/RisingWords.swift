import SwiftUI

/// A sentence whose words come up one after another. Laid out and read as any other text.
struct RisingWords: View {
    nonisolated static let step = 0.048

    let text: String
    let isEntering: Bool
    @State private var time: Double

    init(_ text: String, when isEntering: Bool) {
        (self.text, self.isEntering) = (text, isEntering)
        _time = State(initialValue: isEntering ? 0 : 60)
    }

    static func count(in text: String) -> Int { text.split(separator: " ").count }

    var body: some View {
        let length = Double(Self.count(in: text)) * Self.step + Renderer.length
        words
            .textRenderer(Renderer(time: time))
            .accessibilityLabel(text)
            .onAppear {
                guard isEntering else { return }
                FrameRate.shared.raise(for: length + 0.3)
                withAnimation(.linear(duration: length).delay(0.3)) { time = length }
            }
    }

    private var words: Text {
        text.split(separator: " ", omittingEmptySubsequences: false).enumerated().reduce(Text(verbatim: "")) { sentence, word in
            let next = Text(verbatim: (word.offset == 0 ? "" : " ") + word.element).customAttribute(Order(index: word.offset))
            return Text("\(sentence)\(next)")
        }
    }

    private struct Order: TextAttribute { let index: Int }

    private struct Renderer: TextRenderer {
        static let length = 0.8
        static let distance = 34.0
        var time: Double
        var animatableData: Double {
            get { time }
            set { time = newValue }
        }

        var displayPadding: EdgeInsets { EdgeInsets(top: 0, leading: 0, bottom: Self.distance, trailing: 0) }

        func draw(layout: Text.Layout, in context: inout GraphicsContext) {
            let spring = Spring(response: 0.62, dampingRatio: 0.9)
            for run in layout.joined() {
                let since = time - Double(run[Order.self]?.index ?? 0) * RisingWords.step
                guard since > 0 else { continue }
                var context = context
                context.opacity = min(since / 0.24, 1)
                context.translateBy(x: 0, y: since < Self.length ? Self.distance * (1 - spring.value(target: 1.0, time: since)) : 0)
                context.draw(run)
            }
        }
    }
}
