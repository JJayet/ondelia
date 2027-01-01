import LibraryModels
import SwiftUI

/// The end of an audiobook, over the player: it is finished, it joins the others of the year, and the next one
/// comes up. With none to come, the Librarian offers to find it.
struct FinishView: View {
    let finish: BookFinish
    /// Where the player's cover is on the screen: this one leaves from there.
    let cover: CGRect
    let onClose: () -> Void

    /// The first half says that it is finished, the second what is next.
    @State private var isOver = false
    @State private var hasArrived = false
    @State var isStarting = false
    /// The seconds left before the next one starts by itself.
    @State var startsIn: Int?
    /// Why the next one could not start.
    @State var problem: String?
    @State private var count = ReadingStatistics.shared.stats.completedThisYear
    @AppStorage(LibrarianConversation.isOnKey) var isLibrarianOn = true
    @Environment(\.playerRouter) private var playerRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    private let audio = GlobalAudioManager.shared

    /// Long enough to put it off, or to choose another.
    private static let startsAfter = 10
    /// With these, reading the screen and reaching a button can take longer than any countdown: the next one waits.
    private static var waitsToBeAsked: Bool { UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning }
    private static let pileCover: CGFloat = 42

    var body: some View {
        // Read out here: under the bars, there is no safe area left to read.
        GeometryReader { screen(top: max($0.safeAreaInsets.top, 20), trailing: $0.safeAreaInsets.trailing) }
            .contentShape(Rectangle())
            .onTapGesture { moveOn() }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityIdentifier(AccessibilityIdentifiers.Player.finish)
            .task { await play() }
            .onChange(of: scenePhase) { _, phase in
                // Locked, or left for another app: it goes on as it does with the player closed.
                if phase == .background, finish.startsNext { start() }
            }
    }

    private func screen(top: CGFloat, trailing: CGFloat) -> some View {
        GeometryReader { geometry in
            let frame = geometry.frame(in: .global)
            // Open, a foldable has the covers on its left side and the words on its right one.
            let fold = FoldDivision.band(in: geometry)
            let place = Self.place(for: cover, in: frame, leftOf: fold)
            ZStack(alignment: .top) {
                backdrop
                FinishedPile(book: finish.book, count: count, isShown: isOver)
                    .padding(.top, top)
                    .offset(x: place.midX - frame.width / 2)
                nextCover(place, height: frame.height)
                finishedCover(place, pile: CGPoint(x: place.midX - 50, y: top + Self.pileCover / 2))
                Group {
                    if isOver { offer } else { news }
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: 440)
                .padding(.top, fold == nil ? place.maxY + 22 : 0)
                .frame(maxWidth: fold == nil ? nil : .infinity, maxHeight: fold == nil ? nil : .infinity)
                .padding(.leading, fold?.upperBound ?? 0)
                .padding(.trailing, fold == nil ? 0 : trailing)
            }
            .frame(width: frame.width, height: frame.height, alignment: .top)
        }
        .ignoresSafeArea()
    }

    /// The cover's own place on a phone, open or not. Larger screens have the middle for it, wherever the player's was.
    private static func place(for cover: CGRect, in frame: CGRect, leftOf fold: Range<CGFloat>?) -> CGRect {
        if fold != nil || frame.width < WideLayout.minimumWidth, cover.width > 120 {
            return cover.offsetBy(dx: -frame.minX, dy: -frame.minY)
        }
        if let fold {
            let side = min(330, frame.height * 0.6, fold.lowerBound - 96)
            return CGRect(x: (fold.lowerBound - side) / 2, y: (frame.height - side) / 2, width: side, height: side)
        }
        let side = min(330, frame.height * 0.36, frame.width - 96)
        return CGRect(x: (frame.width - side) / 2, y: max(frame.height * 0.14, 96), width: side, height: side)
    }

    // MARK: - What happens

    private func play() async {
        // It is one of the year's from now on, where it was not before.
        let isNew = ReadingStatistics.shared.stats.finishes.last?.bookID == finish.book.id
        if isNew { count -= 1 }
        hasArrived = true
        AccessibilityNotification.ScreenChanged().post()
        try? await Task.sleep(for: .seconds(2.7))
        guard !Task.isCancelled else { return }
        moveOn()
        try? await Task.sleep(for: .milliseconds(430))
        if isNew { withAnimation(.snappy) { count = ReadingStatistics.shared.stats.completedThisYear } }
        // What was being read is gone: VoiceOver goes on from what took its place.
        if isOver, !Task.isCancelled { AccessibilityNotification.ScreenChanged().post() }
        guard finish.startsNext, finish.next != nil else { return }
        for left in stride(from: Self.startsAfter, to: 0, by: -1) {
            guard !isStarting, problem == nil else { return }
            guard !Self.waitsToBeAsked else {
                startsIn = nil
                return
            }
            withAnimation(.snappy) { startsIn = left }
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
        }
        start()
    }

    private func moveOn() {
        guard !isOver, finish.next != nil || isLibrarianOn else { return }
        FrameRate.shared.raise()
        withAnimation(reduceMotion ? .easeInOut(duration: 0.3) : Motion.view) { isOver = true }
    }

    func start() {
        guard let next = finish.next, !isStarting else { return }
        (isStarting, startsIn, problem) = (true, nil, nil)
        FrameRate.shared.raise()
        audio.play(next) {
            isStarting = false
            // Told here: the Library's own message would be under the player.
            let service = AudiobookShelfService.shared
            let message = service.problem?.message
                ?? NSLocalizedString("Couldn't Play", comment: "AudiobookShelf: streaming failed title")
            service.problem = nil
            withAnimation { problem = message }
            AccessibilityNotification.Announcement(message).post()
        }
    }

    func putOff() {
        // It waits in the player, where the Library shows it.
        if let next = finish.next?.book { audio.loadAudiobook(next) }
        audio.dropNext()
        onClose()
    }

    func askLibrarian() {
        LibrarianConversation.shared.startOver()
        audio.dropNext()
        if let playerRouter { playerRouter.openLibrarian() } else { onClose() }
    }

    // MARK: - The covers

    private var backdrop: some View {
        ZStack {
            BookBackdrop(audiobook: finish.book)
            Group {
                if let next = finish.next?.book { BookBackdrop(audiobook: next) } else { PageBackground() }
            }
            .opacity(isOver ? 1 : 0)
            .animation(.easeInOut(duration: 0.48), value: isOver)
        }
    }

    private func finishedCover(_ place: CGRect, pile: CGPoint) -> some View {
        CoverArtView(
            audiobook: finish.book, size: place.width,
            cornerRadius: isOver ? 10 * place.width / Self.pileCover : PlayerMorph.Side.player.coverCornerRadius
        )
        .keyframeAnimator(initialValue: 1.0, trigger: hasArrived && !reduceMotion) { cover, scale in
            cover.scaleEffect(scale)
        } keyframes: { _ in
            CubicKeyframe(1.075, duration: 0.2)
            CubicKeyframe(1, duration: 0.7)
        }
        .scaleEffect(isOver ? Self.pileCover / place.width : 1)
        .position(isOver ? pile : CGPoint(x: place.midX, y: place.midY))
        .accessibilityHidden(true)
    }

    private func nextCover(_ place: CGRect, height: CGFloat) -> some View {
        Group {
            if let next = finish.next {
                EntryCoverView(entry: next, size: place.width, cornerRadius: PlayerMorph.Side.player.coverCornerRadius)
            } else {
                LibrarianOrb(size: 128, breath: .calm)
            }
        }
        .scaleEffect(isOver || reduceMotion ? 1 : 0.8)
        .position(x: place.midX, y: isOver || reduceMotion ? place.midY : height + place.height / 2)
        .animation(reduceMotion ? nil : Motion.view.delay(0.17), value: isOver)
        .opacity(isOver ? 1 : 0)
        .accessibilityHidden(true)
    }
}
